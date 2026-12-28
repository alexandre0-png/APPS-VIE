-- Shared/UI/GuideModel : repère du débutant vers le tapis « Le Petit Pas ». Pur.
-- Suit un chemin à pied (polyligne Config/Village.beginnerRoute) : la flèche vise un point un peu plus loin sur le chemin, jamais le
-- tapis à travers les bâtiments ; la distance affichée est celle qui reste à marcher.

local GuideModel = {}

GuideModel.Lookahead = 45 -- studs : avance du point visé sur le chemin
GuideModel.NearStuds = 40 -- pied du tapis atteint (étape « rejoindre Le Petit Pas »)

-- points : { { x, z } } (au moins 2).
function GuideModel.new(points)
	local length = { 0 }
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		length[i] = length[i - 1] + math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
	end
	return { points = points, length = length, total = length[#points] }
end

local function at(route, s: number): (number, number)
	local pts, len = route.points, route.length
	s = math.clamp(s, 0, route.total)
	for i = 2, #pts do
		if s <= len[i] then
			local span = len[i] - len[i - 1]
			local u = if span > 0 then (s - len[i - 1]) / span else 0
			return pts[i - 1][1] + (pts[i][1] - pts[i - 1][1]) * u, pts[i - 1][2] + (pts[i][2] - pts[i - 1][2]) * u
		end
	end
	local last = pts[#pts]
	return last[1], last[2]
end

-- Retour : x, z du point visé, distance restante (studs : écart au chemin + reste du chemin).
function GuideModel.target(route, x: number, z: number): (number, number, number)
	local pts, len = route.points, route.length
	local best, bestS = math.huge, 0
	for i = 2, #pts do
		local ax, az, bx, bz = pts[i - 1][1], pts[i - 1][2], pts[i][1], pts[i][2]
		local dx, dz = bx - ax, bz - az
		local l2 = dx * dx + dz * dz
		local u = if l2 > 0 then math.clamp(((x - ax) * dx + (z - az) * dz) / l2, 0, 1) else 0
		local d = math.sqrt((x - (ax + dx * u)) ^ 2 + (z - (az + dz * u)) ^ 2)
		if d < best then
			best, bestS = d, len[i - 1] + (len[i] - len[i - 1]) * u
		end
	end
	local tx, tz = at(route, bestS + math.max(0, GuideModel.Lookahead - best))
	return tx, tz, best + route.total - bestS
end

-- Repère affiché ? c : { descents (descentes finies, nil = inconnu), guideStep (étape du tutoriel avant l'embarquement), boarded (déjà
-- monté ou parti cette fois), liftIdle, busy (course, bataille, concours, menu ouvert) }.
function GuideModel.wanted(c): boolean
	if c.busy or c.boarded or not c.liftIdle then
		return false
	end
	return c.guideStep == true or c.descents == 0
end

GuideModel.FinishedFraction = 0.85 -- part de la piste parcourue à partir de laquelle une descente non payée compte comme finie

-- DescentResult : descente finie ? Payée ou comptée par le serveur, sinon piste parcourue presque en entier (délai entre deux primes,
-- temps trop court). Une simple glissade de quelques mètres (« trop courte ») ne compte pas.
function GuideModel.finished(payload: any, trackLength: any): boolean
	if type(payload) ~= "table" or payload.kind ~= "descent" then
		return false
	end
	if payload.rewarded == true or payload.counted == true then
		return true
	end
	local distance = type(payload.recap) == "table" and payload.recap.distance
	return type(distance) == "number" and type(trackLength) == "number" and trackLength > 0 and distance >= trackLength * GuideModel.FinishedFraction
end

-- Nombre de descentes finies d'après le profil du serveur (progression) : succès « descents_50 », record d'au moins une piste, ou
-- compteur des premières descentes. Forme inattendue = 0.
function GuideModel.descents(progression: any): number
	if type(progression) ~= "table" then
		return 0
	end
	local n = 0
	local function take(v: any)
		if type(v) == "number" and v == v and v > n and v < math.huge then
			n = math.floor(v)
		end
	end
	take(progression.firstDescents)
	local ach = progression.ach
	if type(ach) == "table" then
		take(type(ach.progress) == "table" and ach.progress.descents_50)
		if type(ach.done) == "table" and ach.done.descents_50 == true then
			take(50)
		end
	end
	if type(progression.bests) == "table" then
		local bests = 0
		for key in progression.bests do
			if type(key) == "string" and string.sub(key, 1, 8) == "descent:" then
				bests += 1
			end
		end
		take(bests)
	end
	return n
end

return GuideModel
