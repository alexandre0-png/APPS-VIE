-- RideSmooth : lissage PUR (positions en nombres, sans Vector3) d'une pose repliquee a basse frequence.
-- Cause du saccade : le serveur ecrit CFrame/PivotTo a 60 Hz (Heartbeat) mais Roblox ne replique les pieces ancrees
-- qu'a ~20 Hz : le client voit des sauts de ~1.5 stud toutes les 50 ms. Le client detecte donc chaque NOUVELLE valeur serveur
-- (differente de ce qu'il a ecrit lui-meme), en deduit une vitesse, extrapole au plus MaxExtrap et rejoint la cible en douceur.
-- Vitesse : pente des MOINDRES CARRES sur les echantillons des Window dernieres secondes (et non plus sur les deux derniers) :
-- les dates d'ARRIVEE des paquets ont une gigue de +-20 ms sur 50 ms ; une pente sur deux points variait de +-40 % et chaque
-- paquet deplacait la cible extrapolee (une des causes du tremblement de camera, voir CameraStabilizer).
-- Source UNIQUE de pose lissee : RideFX place monture et cavalier a partir de cette pose, et la camera la suit (Focus).
local RideSmooth = {}

RideSmooth.SnapDist = 40 -- studs : au-dela, teleportation (depart, reapparition) : pas de glissement
RideSmooth.MaxGap = 0.3 -- s : ecart maximal entre deux echantillons pour en tirer une vitesse
RideSmooth.MaxExtrap = 0.12 -- s : extrapolation maximale (2 pas de replication)
RideSmooth.Settle = 0.1 -- s : retour doux vers la derniere valeur serveur quand plus rien n'arrive
RideSmooth.Follow = 22 -- 1/s : raideur du suivi de la cible
RideSmooth.Lead = 0.04 -- s : avance donnee a la cible (compense le retard d'un filtre du premier ordre)
RideSmooth.Epsilon = 0.02 -- studs : tolerance de comparaison avec ce que le client a ecrit
RideSmooth.Window = 0.3 -- s : fenetre de la pente des moindres carres
RideSmooth.MaxSamples = 8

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
		s.Buf = nil
	elseif dt > RideSmooth.MaxGap or dt < 0 then
		s.Vx, s.Vy, s.Vz = 0, 0, 0
		s.Buf = nil
	end
	s.Sx, s.Sy, s.Sz, s.St = x, y, z, now
	-- fenetre glissante d'echantillons, pente des moindres carres (au moins 2 points distants de 10 ms)
	local buf = s.Buf or {}
	s.Buf = buf
	table.insert(buf, { now, x, y, z })
	while #buf > RideSmooth.MaxSamples or (#buf > 2 and now - buf[1][1] > RideSmooth.Window) do
		table.remove(buf, 1)
	end
	local n = #buf
	if n >= 2 and now - buf[1][1] >= 0.01 then
		local mt, mx, my, mz = 0, 0, 0, 0
		for _, e in ipairs(buf) do
			mt += e[1]
			mx += e[2]
			my += e[3]
			mz += e[4]
		end
		mt, mx, my, mz = mt / n, mx / n, my / n, mz / n
		local stt, stx, sty, stz = 0, 0, 0, 0
		for _, e in ipairs(buf) do
			local dtt = e[1] - mt
			stt += dtt * dtt
			stx += dtt * (e[2] - mx)
			sty += dtt * (e[3] - my)
			stz += dtt * (e[4] - mz)
		end
		if stt > 1e-6 then
			-- arret ou demi-tour (fin d'un changement de couloir) : la pente des deux derniers points l'emporte si elle est
			-- de signe oppose ou nettement plus faible ; sinon la monture continuerait sur sa lancee (depassement visible)
			local a, b = buf[n - 1], buf[n]
			local span = b[1] - a[1]
			local function guard(v, d)
				if span < 0.01 then
					return v
				end
				local v2 = d / span
				if v * v2 <= 0 then
					return 0
				elseif math.abs(v2) < 0.5 * math.abs(v) then
					return v2
				end
				return v
			end
			s.Vx = guard(stx / stt, b[2] - a[2])
			s.Vy = guard(sty / stt, b[3] - a[3])
			s.Vz = guard(stz / stt, b[4] - a[4])
		end
	end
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

-- DECALAGE entre deux poses repliquees d'un meme objet logique (monture sous le cavalier) : la monture est affichee a
-- (pose lissee de la racine + decalage), une seule source de verite. Mediane des 3 dernieres mesures (un paquet de monture
-- arrive une image apres celui de la racine ne cree plus de saut d'une image), puis lissage exponentiel (OffsetRate).
RideSmooth.OffsetRate = 12 -- 1/s

function RideSmooth.newOffset()
	return { Hist = {}, X = nil }
end

local function median3(a, b, c)
	return math.max(math.min(a, b), math.min(math.max(a, b), c))
end

function RideSmooth.offset(o, ox: number, oy: number, oz: number, dt: number): (number, number, number)
	if ox ~= ox or oy ~= oy or oz ~= oz then
		return o.X or 0, o.Y or 0, o.Z or 0
	end
	local h = o.Hist
	table.insert(h, { ox, oy, oz })
	if #h > 3 then
		table.remove(h, 1)
	end
	if #h == 3 then
		ox = median3(h[1][1], h[2][1], h[3][1])
		oy = median3(h[1][2], h[2][2], h[3][2])
		oz = median3(h[1][3], h[2][3], h[3][3])
	end
	if o.X == nil or math.abs(ox - o.X) + math.abs(oy - o.Y) + math.abs(oz - o.Z) > RideSmooth.SnapDist then
		o.X, o.Y, o.Z = ox, oy, oz
	else
		local k = 1 - math.exp(-math.max(dt, 0) * RideSmooth.OffsetRate)
		o.X += (ox - o.X) * k
		o.Y += (oy - o.Y) * k
		o.Z += (oz - o.Z) * k
	end
	return o.X, o.Y, o.Z
end

return RideSmooth
