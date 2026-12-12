-- DangerMarker : logique PURE (aucune API Roblox, testable sous Lune) des marqueurs de danger « ! » rouges.
-- Entree : le cavalier { x, z, vx, vz, height? } et des menaces { id, x, z, vx?, vz?, r, h? } (positions MONDE en studs,
-- vitesses en studs/s ; le client les deduit des positions deja repliquees, aucune donnee serveur en plus).
-- Une menace est « imminente » si, a vitesses constantes, la distance cavalier-menace passe sous (r + rayon du joueur +
-- marge) dans les HORIZON secondes (1,5 s). Elle est classee par cote (gauche, droite, devant, derriere) d'apres la
-- direction d'ou elle arrive ; UN SEUL marqueur par cote (le plus urgent). Un marqueur reste LINGER s apres la derniere
-- detection (anti-scintillement), puis disparait. Le sens de la course est -Z (CameraRig) : droite ecran = +X.
-- NON VERIFIE hors Studio : le rendu (DangerFX) ; seule cette logique est testee.
local DangerMarker = {}

DangerMarker.Horizon = 1.5 -- secondes avant l'impact
DangerMarker.Range = 46 -- studs : les menaces plus loin ne sont meme pas evaluees
DangerMarker.MaxCandidates = 40 -- budget : au plus 40 menaces evaluees par balayage (les plus proches)
DangerMarker.PlayerRadius = 2 -- = GameConfig.PlayerRadius
DangerMarker.Margin = 0.8
DangerMarker.Linger = 0.3
DangerMarker.FrontDeg = 35 -- |angle| < 35 degres : « devant » ; > 145 : « derriere »
DangerMarker.Sides = { "left", "right", "front", "back" }
DangerMarker.MaxMarkers = #DangerMarker.Sides -- budget de rendu : un par cote
DangerMarker.ScanHz = 12 -- frequence conseillee du balayage cote client

local function finite(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

-- Cap du cavalier (vecteur unitaire x, z) : sa vitesse si elle est nette, sinon tout droit (-Z).
function DangerMarker.heading(vx: number, vz: number): (number, number)
	local sp = math.sqrt(vx * vx + vz * vz)
	if sp < 1 then
		return 0, -1
	end
	return vx / sp, vz / sp
end

-- Cote d'ou arrive la menace, d'apres sa position relative (rx, rz) et le cap (fx, fz).
function DangerMarker.sideOf(rx: number, rz: number, fx: number, fz: number): string
	local fwd = rx * fx + rz * fz
	local lat = rx * -fz + rz * fx -- composante sur le vecteur « droite » (-fz, fx)
	local deg = math.deg(math.atan2(lat, fwd))
	if math.abs(deg) <= DangerMarker.FrontDeg then
		return "front"
	elseif math.abs(deg) >= 180 - DangerMarker.FrontDeg then
		return "back"
	elseif deg > 0 then
		return "right"
	end
	return "left"
end

-- Temps avant contact (s) a vitesses constantes, ou nil. Deja en contact : 0.
function DangerMarker.timeToHit(px: number, pz: number, vx: number, vz: number, radius: number): number?
	local c = px * px + pz * pz - radius * radius
	if c <= 0 then
		return 0
	end
	local a = vx * vx + vz * vz
	if a < 1e-6 then
		return nil
	end
	local b = 2 * (px * vx + pz * vz)
	local disc = b * b - 4 * a * c
	if disc < 0 then
		return nil
	end
	local t = (-b - math.sqrt(disc)) / (2 * a)
	if t < 0 then
		return nil -- s'eloigne (ou deja depasse)
	end
	return t
end

-- Evalue les menaces : retourne { [cote] = { Id, Ttc, Side, Dx, Dz } } (le plus urgent de chaque cote) et le nombre evalue.
function DangerMarker.evaluate(rider: any, threats: any, cfg: any?)
	cfg = cfg or DangerMarker
	local rx, rz = finite(rider and rider.x, 0), finite(rider and rider.z, 0)
	local rvx, rvz = finite(rider and rider.vx, 0), finite(rider and rider.vz, 0)
	local rh = finite(rider and rider.height, 0)
	local fx, fz = DangerMarker.heading(rvx, rvz)
	local range2 = cfg.Range * cfg.Range
	-- 1. pre-filtre : les plus proches d'abord, au plus MaxCandidates
	local near = {}
	for _, t in ipairs(threats or {}) do
		local dx, dz = finite(t.x, 1e9) - rx, finite(t.z, 1e9) - rz
		local d2 = dx * dx + dz * dz
		if d2 <= range2 then
			near[#near + 1] = { t = t, d2 = d2, dx = dx, dz = dz }
		end
	end
	table.sort(near, function(a, b)
		return a.d2 < b.d2
	end)
	local evaluated = math.min(#near, cfg.MaxCandidates)
	local out = {}
	for i = 1, evaluated do
		local e = near[i]
		local t = e.t
		local h = t.h
		-- un obstacle plus bas que le cavalier (en saut) ne le touchera pas
		if not (type(h) == "number" and rh >= h + 0.5) then
			local radius = finite(t.r, 1.5) + cfg.PlayerRadius + cfg.Margin
			local ttc = DangerMarker.timeToHit(e.dx, e.dz, finite(t.vx, 0) - rvx, finite(t.vz, 0) - rvz, radius)
			if ttc and ttc <= cfg.Horizon then
				local side = DangerMarker.sideOf(e.dx, e.dz, fx, fz)
				local best = out[side]
				if not best or ttc < best.Ttc then
					out[side] = { Id = t.id, Ttc = ttc, Side = side, Dx = e.dx, Dz = e.dz }
				end
			end
		end
	end
	return out, evaluated
end

function DangerMarker.newState()
	return { Sides = {} }
end

-- Met a jour l'etat avec le resultat d'evaluate : retourne { [cote] = { Id, Ttc, Urgency (0..1), Dx, Dz } } des marqueurs
-- a afficher a l'instant now (detection recente < Linger). Un marqueur dont le danger est passe disparait.
function DangerMarker.step(state: any, now: number, found: any, cfg: any?)
	cfg = cfg or DangerMarker
	local active = {}
	for _, side in ipairs(DangerMarker.Sides) do
		local hit = found and found[side]
		local slot = state.Sides[side]
		if hit then
			slot = { Id = hit.Id, Ttc = hit.Ttc, Dx = hit.Dx, Dz = hit.Dz, Seen = now }
			state.Sides[side] = slot
		elseif slot and now - slot.Seen > cfg.Linger then
			state.Sides[side] = nil
			slot = nil
		end
		if slot then
			local ttc = hit and hit.Ttc or math.max(slot.Ttc - (now - slot.Seen), 0)
			active[side] = {
				Id = slot.Id,
				Ttc = ttc,
				Urgency = math.clamp(1 - ttc / cfg.Horizon, 0, 1),
				Dx = slot.Dx,
				Dz = slot.Dz,
			}
		end
	end
	return active
end

-- Pulsation : echelle du marqueur (plus rapide et plus ample quand l'impact approche).
function DangerMarker.pulse(now: number, urgency: number): number
	local u = math.clamp(finite(urgency, 0), 0, 1)
	local freq = 6 + 8 * u
	return 1 + (0.12 + 0.12 * u) * math.sin(now * freq * math.pi)
end

-- Rotation Roblox (degres, sens horaire, y vers le bas) d'une fleche qui pointe vers (dx, dy) a l'ecran ; 0 = vers la droite.
function DangerMarker.screenAngle(dx: number, dy: number): number
	if finite(dx, 0) == 0 and finite(dy, 0) == 0 then
		return 0
	end
	return math.deg(math.atan2(dy, dx))
end

-- Direction ecran de repli quand la projection est impossible : droite = +X monde -> droite ecran, avant (-Z) -> haut.
function DangerMarker.fallbackScreenDir(dx: number, dz: number): (number, number)
	local n = math.sqrt(dx * dx + dz * dz)
	if n < 1e-6 then
		return 0, -1
	end
	return dx / n, dz / n
end

return DangerMarker
