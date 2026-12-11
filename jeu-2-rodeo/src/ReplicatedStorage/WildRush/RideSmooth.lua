-- RideSmooth : lissage PUR (positions en nombres, sans Vector3) d'une pose repliquee a basse frequence.
-- Cause du saccade : le serveur ecrit CFrame/PivotTo a 60 Hz (Heartbeat) mais Roblox ne replique les pieces ancrees
-- qu'a ~20 Hz : le client voit des sauts de ~1.5 stud toutes les 50 ms. Le client detecte donc chaque NOUVELLE valeur serveur
-- (differente de ce qu'il a ecrit lui-meme), en deduit une vitesse, extrapole au plus MaxExtrap et rejoint la cible en douceur.
local RideSmooth = {}

RideSmooth.SnapDist = 40 -- studs : au-dela, teleportation (depart, reapparition) : pas de glissement
RideSmooth.MaxGap = 0.3 -- s : ecart maximal entre deux echantillons pour en tirer une vitesse
RideSmooth.MaxExtrap = 0.12 -- s : extrapolation maximale (2 pas de replication)
RideSmooth.Settle = 0.1 -- s : retour doux vers la derniere valeur serveur quand plus rien n'arrive
RideSmooth.Follow = 22 -- 1/s : raideur du suivi de la cible
RideSmooth.Lead = 0.04 -- s : avance donnee a la cible (compense le retard d'un filtre du premier ordre)
RideSmooth.Epsilon = 0.02 -- studs : tolerance de comparaison avec ce que le client a ecrit

function RideSmooth.new()
	return { Has = false }
end

local function dist(ax, ay, az, bx, by, bz)
	local dx, dy, dz = ax - bx, ay - by, az - bz
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

-- Lecture de la pose actuellement visible (x, y, z). Retourne true si c'est un NOUVEL echantillon serveur.
function RideSmooth.observe(s, x: number, y: number, z: number, now: number): boolean
	if x ~= x or y ~= y or z ~= z then
		return false
	end
	if not s.Has then
		s.Has = true
		s.Sx, s.Sy, s.Sz, s.St = x, y, z, now
		s.Vx, s.Vy, s.Vz = 0, 0, 0
		s.Dx, s.Dy, s.Dz = x, y, z
		s.Wx, s.Wy, s.Wz = x, y, z
		return true
	end
	if dist(x, y, z, s.Wx, s.Wy, s.Wz) <= RideSmooth.Epsilon then
		return false -- c'est ce que le client a ecrit : aucune nouvelle valeur serveur
	end
	if dist(x, y, z, s.Sx, s.Sy, s.Sz) <= RideSmooth.Epsilon then
		return false -- meme valeur serveur qu'avant
	end
	local dt = now - s.St
	if dist(x, y, z, s.Sx, s.Sy, s.Sz) > RideSmooth.SnapDist then
		s.Vx, s.Vy, s.Vz = 0, 0, 0
		s.Dx, s.Dy, s.Dz = x, y, z
	elseif dt >= 0.01 and dt <= RideSmooth.MaxGap then
		-- vitesse moyennee avec la precedente : filtre le bruit des intervalles irreguliers
		s.Vx = 0.5 * s.Vx + 0.5 * (x - s.Sx) / dt
		s.Vy = 0.5 * s.Vy + 0.5 * (y - s.Sy) / dt
		s.Vz = 0.5 * s.Vz + 0.5 * (z - s.Sz) / dt
	else
		s.Vx, s.Vy, s.Vz = 0, 0, 0
	end
	s.Sx, s.Sy, s.Sz, s.St = x, y, z, now
	return true
end

-- Pose a afficher a l'instant `now` (dt : duree de l'image). Retourne x, y, z et memorise ce qui est ecrit.
function RideSmooth.sample(s, now: number, dt: number): (number, number, number)
	if not s.Has then
		return 0, 0, 0
	end
	local e = math.max(now - s.St, 0)
	local ext = math.min(e + RideSmooth.Lead, RideSmooth.MaxExtrap)
	local fade = 1
	if e > RideSmooth.MaxExtrap then
		fade = math.max(0, 1 - (e - RideSmooth.MaxExtrap) / RideSmooth.Settle)
	end
	local tx = s.Sx + s.Vx * ext * fade
	local ty = s.Sy + s.Vy * ext * fade
	local tz = s.Sz + s.Vz * ext * fade
	local k = 1 - math.exp(-math.max(dt, 0) * RideSmooth.Follow)
	s.Dx += (tx - s.Dx) * k
	s.Dy += (ty - s.Dy) * k
	s.Dz += (tz - s.Dz) * k
	s.Wx, s.Wy, s.Wz = s.Dx, s.Dy, s.Dz
	return s.Dx, s.Dy, s.Dz
end

-- A appeler apres l'ecriture quand la position REELLEMENT ecrite differe de celle rendue par sample (ex. cavalier incline
-- sur sa monture) : sans cela, la lecture suivante serait prise pour une nouvelle valeur serveur.
function RideSmooth.mark(s, x: number, y: number, z: number)
	s.Wx, s.Wy, s.Wz = x, y, z
end

return RideSmooth
