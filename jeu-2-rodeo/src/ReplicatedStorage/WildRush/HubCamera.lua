-- HubCamera : cadrage PUR de la camera du bateau (hub). Aucun service Roblox : des nombres et des tables { x, y, z }.
-- Cause du retour v76 « au hub on ne voit rien » : l'ancienne camera etait posee a un decalage FIXE et minuscule du
-- personnage (10 studs au-dessus, 18 derriere), en plein dans le bateau : au point d'apparition elle tombait DANS le ballon
-- (sphere de 46 studs centree 30 studs au-dessus de la coque : distance 22,2 < rayon 23), et ailleurs dans les enclos,
-- mats et voiles ; champ de vision 70. Resultat : de grandes formes brunes / dorees plein ecran.
-- Ici : vue de 3/4 a ~35 degres au-dessus de l'horizon, recul calcule pour montrer tout le bateau autour du cavalier
-- (cavalier au centre de l'ecran), puis VERIFICATION qu'aucune boite (pieces du bateau, falaises...) ne coupe le segment
-- cible -> camera ni ne contient la camera ; sinon on monte l'angle, on tourne un peu, puis on recule.
-- boxes = liste de boites alignees sur les axes { minX, minY, minZ, maxX, maxY, maxZ } (le client les tire des pieces du
-- bateau : boite englobante monde de chaque BasePart, voir HubCamera.boxFromPart) ; une piece en boule (le ballon du
-- bateau de repli) est une sphere { ball = true, x, y, z, r }.
-- S'il ne reste AUCUN angle libre (ex. : joueur juste sous le ballon du bateau de repli), frame rend l'angle qui a le moins
-- de pieces genantes et leur liste (Blockers) : le client les rend translucides localement (LocalTransparencyModifier).
-- NON VERIFIE hors Studio : l'impression reelle du cadrage (rendu jamais vu) ; le calcul d'occultation est teste (Lune).
local HubCamera = {}

HubCamera.PitchDeg = 35 -- elevation au-dessus de l'horizon
HubCamera.YawDeg = 0 -- 0 = camera du cote +Z, regard vers -Z (meme cap que la course)
HubCamera.Fov = 50
HubCamera.ViewRadius = 30 -- studs visibles autour du cavalier (demi-largeur minimale a l'ecran)
HubCamera.MinDistance = 60
HubCamera.MaxDistance = 220
HubCamera.LookUp = 2 -- point vise : un peu au-dessus des pieds (le cavalier/monture au centre)
HubCamera.Pad = 0.6 -- marge autour des boites pour le test d'occultation
HubCamera.PitchSteps = { 35, 42, 50, 58, 66, 74 }
HubCamera.YawSteps = { 0, 30, -30, 60, -60 }

local function finite(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

-- Distance qui montre au moins `radius` studs de chaque cote du cavalier en largeur ET en hauteur d'ecran.
function HubCamera.distanceFor(aspect: number, fovDeg: number, radius: number, maxDistance: number?): number
	aspect = math.max(finite(aspect, 1), 0.2)
	local t = math.tan(math.rad(finite(fovDeg, HubCamera.Fov)) / 2)
	local r = math.max(finite(radius, HubCamera.ViewRadius), 1)
	local byWidth = r / (t * aspect)
	local byHeight = r / t
	local cap = math.max(finite(maxDistance, HubCamera.MaxDistance), HubCamera.MinDistance)
	return math.clamp(math.max(byWidth, byHeight), HubCamera.MinDistance, cap)
end

-- Rayon de cadrage d'un ensemble de boites autour de la cible : moitie de la plus grande dimension horizontale du bateau,
-- bornee (un bateau geant ne fait pas reculer la camera a l'infini).
function HubCamera.radiusFor(boxes: any): number
	local minX, minZ, maxX, maxZ = math.huge, math.huge, -math.huge, -math.huge
	for _, b in ipairs(type(boxes) == "table" and boxes or {}) do
		if b.ball then
			minX, minZ = math.min(minX, b.x - b.r), math.min(minZ, b.z - b.r)
			maxX, maxZ = math.max(maxX, b.x + b.r), math.max(maxZ, b.z + b.r)
		else
			minX, minZ = math.min(minX, b[1]), math.min(minZ, b[3])
			maxX, maxZ = math.max(maxX, b[4]), math.max(maxZ, b[6])
		end
	end
	if minX == math.huge then
		return HubCamera.ViewRadius
	end
	local half = math.max(maxX - minX, maxZ - minZ) / 2
	return math.clamp(half * 0.75, 22, 48)
end

-- Le segment a -> b coupe-t-il la boite (agrandie de pad) ? Methode des dalles ; t dans [0, 1].
function HubCamera.segmentHitsBox(a, b, box, pad: number?): boolean
	local p = pad or 0
	local lo = { box[1] - p, box[2] - p, box[3] - p }
	local hi = { box[4] + p, box[5] + p, box[6] + p }
	local o = { a.x, a.y, a.z }
	local d = { b.x - a.x, b.y - a.y, b.z - a.z }
	local tmin, tmax = 0, 1
	for i = 1, 3 do
		if math.abs(d[i]) < 1e-9 then
			if o[i] < lo[i] or o[i] > hi[i] then
				return false
			end
		else
			local t1 = (lo[i] - o[i]) / d[i]
			local t2 = (hi[i] - o[i]) / d[i]
			if t1 > t2 then
				t1, t2 = t2, t1
			end
			tmin = math.max(tmin, t1)
			tmax = math.min(tmax, t2)
			if tmin > tmax then
				return false
			end
		end
	end
	return true
end

-- Le segment a -> b coupe-t-il la sphere (rayon agrandi de pad) ?
function HubCamera.segmentHitsBall(a, b, ball, pad: number?): boolean
	local r = ball.r + (pad or 0)
	local dx, dy, dz = b.x - a.x, b.y - a.y, b.z - a.z
	local fx, fy, fz = a.x - ball.x, a.y - ball.y, a.z - ball.z
	local len2 = dx * dx + dy * dy + dz * dz
	local t = 0
	if len2 > 1e-12 then
		t = math.clamp(-(fx * dx + fy * dy + fz * dz) / len2, 0, 1)
	end
	local px, py, pz = fx + dx * t, fy + dy * t, fz + dz * t
	return px * px + py * py + pz * pz <= r * r
end

local function hits(look, position, box, p)
	if box.ball then
		return HubCamera.segmentHitsBall(look, position, box, p)
	end
	return HubCamera.segmentHitsBox(look, position, box, p)
end

-- Indices des pieces qui bouchent la vue (segment cible -> camera). Une piece qui contient deja la cible (auvent, ballon
-- au-dessus du joueur) compte aussi : sa face tournee vers la camera cacherait le cavalier.
function HubCamera.blockers(look, position, boxes: any, pad: number?): { number }
	local p = pad or HubCamera.Pad
	local out = {}
	for i, box in ipairs(type(boxes) == "table" and boxes or {}) do
		if hits(look, position, box, p) then
			table.insert(out, i)
		end
	end
	return out
end

-- Premiere piece qui bouche la vue, ou nil.
function HubCamera.blocker(look, position, boxes: any, pad: number?)
	local list = HubCamera.blockers(look, position, boxes, pad)
	return list[1]
end

local function poseAt(look, distance: number, pitchDeg: number, yawDeg: number)
	local p, y = math.rad(pitchDeg), math.rad(yawDeg)
	local horiz = distance * math.cos(p)
	return {
		x = look.x + horiz * math.sin(y),
		y = look.y + distance * math.sin(p),
		z = look.z + horiz * math.cos(y),
	}
end

-- Cadrage complet. target = { x, y, z } (pieds / racine du cavalier) ; viewW, viewH en pixels.
-- Retour : { Position, Look, Fov, PitchDeg, YawDeg, Distance, Clear, Blockers } (Clear = aucune piece ne bouche la vue ;
-- sinon Blockers = indices des pieces genantes de l'angle retenu, le moins encombre).
function HubCamera.frame(target, boxes: any, viewW: number, viewH: number)
	local w, h = finite(viewW, 800), finite(viewH, 600)
	if w < 50 or h < 50 then
		w, h = 800, 600
	end
	local look = {
		x = finite(target and target.x, 0),
		y = finite(target and target.y, 0) + HubCamera.LookUp,
		z = finite(target and target.z, 0),
	}
	local fov = HubCamera.Fov
	local base = HubCamera.distanceFor(w / h, fov, HubCamera.radiusFor(boxes))
	local best = nil
	for _, extra in ipairs({ 1, 1.25, 1.5 }) do
		local d = math.min(base * extra, HubCamera.MaxDistance)
		for _, yaw in ipairs(HubCamera.YawSteps) do
			for _, pitch in ipairs(HubCamera.PitchSteps) do
				local pos = poseAt(look, d, pitch, HubCamera.YawDeg + yaw)
				local list = HubCamera.blockers(look, pos, boxes)
				if best == nil or #list < #best.Blockers then
					best = {
						Position = pos,
						Look = look,
						Fov = fov,
						PitchDeg = pitch,
						YawDeg = HubCamera.YawDeg + yaw,
						Distance = d,
						Clear = #list == 0,
						Blockers = list,
					}
					if best.Clear then
						return best
					end
				end
			end
		end
	end
	return best
end

-- VUE DU ZOO (retour v87 « on doit voir notre zoo TOUT LE TEMPS, sauf en course », reference : zoo vu de dessus-incline).
-- La camera ne suit plus le cavalier (fige et cache au hub) : elle cadre le CENTRE DES ENCLOS (center, envoye par le
-- serveur) a ~45 degres d'elevation, recul calcule pour montrer `span` studs de pont (plusieurs enclos), puis le meme
-- test d'occultation que frame (mats, cabine, ballon : on monte l'angle, on tourne un peu, sinon pieces translucides).
HubCamera.ZooPitchSteps = { 45, 50, 40, 56, 62 }
HubCamera.ZooYawSteps = { 0, 18, -18, 36, -36 }
HubCamera.ZooLookUp = 1.5 -- point vise au-dessus du pont (le pont lui-meme, agrandi de Pad, ne doit pas le contenir)
HubCamera.ZooFill = 0.42 -- demi-largeur visible = span * ZooFill (span 62 => ~26 studs de chaque cote)
-- Enclos grands (T8, Jeu-2-Rodeo-IMPL-ENCLOS-GRANDS.md) : le pont est 1,4 fois plus grand (ZooDeck.DeckScale) ; bornes du
-- cadrage du zoo agrandies (avant : rayon <= 60, recul <= 220) pour voir toutes les parcelles et la proue, telephone en
-- portrait compris. La camera de course (CameraRig) n'est pas touchee.
-- Ecran en portrait (largeur < hauteur) : la rangee la plus proche de la camera, vue en perspective, deborde sur les
-- cotes avec ZooFill ; un remplissage plus large garde le pont entier (rambardes comprises) a l'ecran.
HubCamera.ZooMaxRadius = 110
HubCamera.ZooMaxDistance = 320
HubCamera.ZooFillPortrait = 0.62

function HubCamera.zooRadius(span: number, aspect: number?): number
	local fill = finite(aspect, 1) < 1 and HubCamera.ZooFillPortrait or HubCamera.ZooFill
	return math.clamp(finite(span, 62) * fill, 22, HubCamera.ZooMaxRadius)
end

function HubCamera.frameZoo(center, span: number, boxes: any, viewW: number, viewH: number)
	local w, h = finite(viewW, 800), finite(viewH, 600)
	if w < 50 or h < 50 then
		w, h = 800, 600
	end
	local look = {
		x = finite(center and center.x, 0),
		y = finite(center and center.y, 0) + HubCamera.ZooLookUp,
		z = finite(center and center.z, 0),
	}
	local fov = HubCamera.Fov
	local base = HubCamera.distanceFor(w / h, fov, HubCamera.zooRadius(span, w / h), HubCamera.ZooMaxDistance)
	local best = nil
	for _, extra in ipairs({ 1, 1.2 }) do
		local d = math.min(base * extra, HubCamera.ZooMaxDistance)
		for _, yaw in ipairs(HubCamera.ZooYawSteps) do
			for _, pitch in ipairs(HubCamera.ZooPitchSteps) do
				local pos = poseAt(look, d, pitch, HubCamera.YawDeg + yaw)
				local list = HubCamera.blockers(look, pos, boxes)
				if best == nil or #list < #best.Blockers then
					best = {
						Position = pos,
						Look = look,
						Fov = fov,
						PitchDeg = pitch,
						YawDeg = HubCamera.YawDeg + yaw,
						Distance = d,
						Clear = #list == 0,
						Blockers = list,
					}
					if best.Clear then
						return best
					end
				end
			end
		end
	end
	return best
end

-- Boite englobante monde d'une piece orientee : centre (cx, cy, cz), demi-tailles (hx, hy, hz) et matrice de rotation
-- r = { r00, r01, r02, r10, r11, r12, r20, r21, r22 } (lignes, comme CFrame:GetComponents apres la position).
function HubCamera.boxFromPart(cx, cy, cz, hx, hy, hz, r)
	local ex = math.abs(r[1]) * hx + math.abs(r[2]) * hy + math.abs(r[3]) * hz
	local ey = math.abs(r[4]) * hx + math.abs(r[5]) * hy + math.abs(r[6]) * hz
	local ez = math.abs(r[7]) * hx + math.abs(r[8]) * hy + math.abs(r[9]) * hz
	return { cx - ex, cy - ey, cz - ez, cx + ex, cy + ey, cz + ez }
end

return HubCamera
