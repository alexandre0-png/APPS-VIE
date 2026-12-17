-- ModuleScript : ReplicatedStorage/Shared/GuardAI
-- IA des gardiens par états (mission vol/gardiens, audit C §B, décision utilisateur : « ils suivent et poursuivent les joueurs, pas seulement l'axe X ») :
--   patrol (points de passage en 2D, pauses, regard qui balaie) -> alert (s'arrête, se tourne, enquête) -> chase (poursuite avec avance sur le voleur)
--   -> intercept (les AUTRES gardiens du territoire coupent la route du voleur poursuivi : Config.INTERCEPT) -> lostChase (recherche : va à la dernière
--   position, balaie à 360°, continue de chercher des cibles) -> return (retour à la zone de patrouille).
-- Aucun angle mort : en plus du cône de vue et de l'ouïe (Guard.perceive), un « flair » repère tout joueur à moins de `near` studs, dans toutes les
-- directions, même immobile. L'alarme d'un piège ne rend plus aveugle (recherche active au lieu de « perte de cible » sans balayage).
-- PUR (aucun service Roblox, positions = nombres) : testé hors de Roblox (tests/volgardes.luau). Guard.lua reste la boîte à outils de base
-- (cône, ouïe, rotation, disque, blocage, dégâts) : ses fonctions et ses tests sont inchangés.
-- Style projet : pas de `+=`, pas de `continue`, pas de math.atan2.
local GuardAI = {}

local sqrt = math.sqrt

local function len(x, z)
	return sqrt(x * x + z * z)
end

local function num(v, d)
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return d
	end
	return v
end

-- Réglage par rival (1 Gus, 2 Mara, 3 Zed) d'une liste de Config.INTERCEPT (repli : `d`).
function GuardAI.pick(list, rival, d)
	if type(list) ~= "table" then
		return d
	end
	local v = list[rival]
	if v == nil then
		return d
	end
	return v
end

-- Perception complète : Guard.perceive (cône, ouïe) + flair à 360° (`near` studs, immobile compris). Retourne { sees, hears, dist, near }.
function GuardAI.perceive(Guard, g, t, rv, cfg, near)
	local p = Guard.perceive(g, t, rv, cfg)
	local close = p.dist <= num(near, 0)
	if close then
		p.sees = true
	end
	p.near = close
	return p
end

-- Patrouille 2D : points de passage dans le rectangle [cx +- halfX] x [cz +- depth], pauses de idleMin à idleMax s (regard qui balaie), deux points
-- successifs à au moins minLeg x (plus grande demi-dimension) l'un de l'autre. pt (modifiée en place) = { mode, gx, gz, idle, scan }.
-- r1, r2 dans [0, 1). Retourne (mode, gx, gz) : « walk » vers (gx, gz) ou « idle ». Garanties testées : but dans le rectangle, pause bornée.
function GuardAI.patrol2D(pt, dt, x, z, cx, cz, halfX, depth, r1, r2, cfg)
	halfX, depth = math.max(0, num(halfX, 0)), math.max(0, num(depth, 0))
	local minLeg = (cfg.minLeg or 0.4) * math.max(halfX, depth) * 2
	if pt.mode ~= "walk" and pt.mode ~= "idle" then
		pt.mode, pt.gx, pt.gz, pt.idle, pt.scan = "walk", nil, nil, 0, 0
	end
	local function newGoal()
		local gx = cx - halfX + num(r1, 0.5) * 2 * halfX
		local gz = cz - depth + num(r2, 0.5) * 2 * depth
		if len(gx - x, gz - z) < minLeg then -- trop près : point opposé (par rapport au poste), toujours dans le rectangle
			gx, gz = cx - (gx - cx), cz - (gz - cz)
			if len(gx - x, gz - z) < minLeg then
				gx = (x > cx) and (cx - halfX) or (cx + halfX)
				gz = (z > cz) and (cz - depth) or (cz + depth)
			end
		end
		return math.max(cx - halfX, math.min(cx + halfX, gx)), math.max(cz - depth, math.min(cz + depth, gz))
	end
	if pt.mode == "idle" then
		pt.idle = pt.idle - dt
		pt.scan = (pt.scan or 0) + dt
		if pt.idle <= 0 then
			pt.mode, pt.scan = "walk", 0
			pt.gx, pt.gz = newGoal()
		end
		return pt.mode, pt.gx, pt.gz
	end
	if type(pt.gx) ~= "number" or type(pt.gz) ~= "number" or math.abs(pt.gx - cx) > halfX + 1e-6 or math.abs(pt.gz - cz) > depth + 1e-6 then
		pt.gx, pt.gz = newGoal()
	end
	if len(pt.gx - x, pt.gz - z) <= (cfg.arrive or 0.6) then
		pt.mode = "idle"
		pt.idle = (cfg.idleMin or 1.5) + num(r1, 0.5) * ((cfg.idleMax or 3) - (cfg.idleMin or 1.5))
		pt.scan = 0
	end
	return pt.mode, pt.gx, pt.gz
end

-- Point du rectangle de patrouille le plus proche de (x, z) : « à la maison » quand le gardien y est.
function GuardAI.home(x, z, cx, cz, halfX, depth)
	return math.max(cx - halfX, math.min(cx + halfX, x)), math.max(cz - depth, math.min(cz + depth, z))
end

-- Profondeur de patrouille utilisable : la plus grande valeur <= depth (pas de 0,5 stud) telle que les 4 coins du rectangle [cx +- halfX] x [cz +- d]
-- restent dans le disque (tx, tz, R). 0 si même le segment ne tient pas.
function GuardAI.fitDepth(cx, cz, halfX, depth, tx, tz, R)
	local d = math.max(0, num(depth, 0))
	while d > 0 do
		local ok = true
		for _, sx in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				if len(cx + sx * halfX - tx, cz + sz * d - tz) > R then
					ok = false
				end
			end
		end
		if ok then
			return d
		end
		d = d - 0.5
	end
	return 0
end

-- Machine à états. st = { state, timer, lost } ; p = { sees, hears, dist, atHome, atGoal } ; cfg = { alertDelay, alertMax, loseDelay, giveUpDist,
-- searchTime, interceptMax }. Retourne (nouvel état, événement) ; événements : "alert", "spotted", "lost", "calm".
--   patrol    : voit ou entend -> alert
--   alert     : voit alertDelay s -> chase ; bruit seul : méfiant ; rien pendant alertMax s -> return
--   chase     : trop loin (giveUpDist) -> return ; ne perçoit plus -> lostChase (recherche)
--   intercept : voit ou entend -> chase ; arrivé au point de coupure ou interceptMax s écoulées -> lostChase
--   lostChase : retrouve la cible -> chase ; après searchTime s -> return (la recherche balaie à 360° : jamais aveugle)
--   return    : voit -> alert ; à la maison -> patrol
function GuardAI.nextState(st, dt, p, cfg)
	local s, timer, lost = st.state, st.timer or 0, st.lost or 0
	local event = nil
	if s == "patrol" then
		if p.sees or p.hears then
			s, timer, event = "alert", 0, "alert"
		end
	elseif s == "alert" then
		if p.sees then
			timer = timer + dt
			if timer >= cfg.alertDelay then
				s, timer, lost, event = "chase", 0, 0, "spotted"
			end
		elseif p.hears then
			timer = math.max(0, timer - dt * 0.25)
		else
			timer = timer + dt
			if timer >= cfg.alertMax then
				s, timer, event = "return", 0, "calm"
			end
		end
	elseif s == "chase" then
		if p.dist > cfg.giveUpDist then
			s, lost, event = "return", 0, "lost"
		elseif p.sees or p.hears then
			lost = 0
		else
			s, lost = "lostChase", 0
		end
	elseif s == "intercept" then
		if p.sees or p.hears then
			s, timer, lost, event = "chase", 0, 0, "spotted"
		else
			timer = timer + dt
			if p.atGoal or timer >= (cfg.interceptMax or 4) then
				s, timer, lost = "lostChase", 0, 0
			end
		end
	elseif s == "lostChase" then
		if p.sees or p.hears then
			s, lost, event = "chase", 0, "spotted"
		else
			lost = lost + dt
			if lost >= (cfg.searchTime or cfg.loseDelay) then
				s, lost, event = "return", 0, "lost"
			end
		end
	else -- return
		if p.sees then
			s, timer, event = "alert", 0, "alert"
		elseif p.atHome then
			s, timer, event = "patrol", 0, "calm"
		end
	end
	return { state = s, timer = timer, lost = lost }, event
end

-- Passage en interception (nouvelle table d'état).
function GuardAI.intercept(_st)
	return { state = "intercept", timer = 0, lost = 0 }
end

-- Recherche active (alarme d'un piège, perte de vue) : nouvelle table d'état.
function GuardAI.search(_st)
	return { state = "lostChase", timer = 0, lost = 0 }
end

-- Point de coupure : position du voleur dans `lead` s (vitesse vx, vz), ramenée dans le disque (cx, cz, R). Un voleur immobile : sa position.
function GuardAI.interceptPoint(tx, tz, vx, vz, lead, cx, cz, R)
	local px, pz = num(tx, 0) + num(vx, 0) * num(lead, 0), num(tz, 0) + num(vz, 0) * num(lead, 0)
	local dx, dz = px - cx, pz - cz
	local d = len(dx, dz)
	if d > R and d > 1e-9 then
		px, pz = cx + dx / d * R, cz + dz / d * R
	end
	return px, pz
end

-- Vitesse de poursuite adaptée au voleur : max(base, min(cap, k x vitesse de marche)). k <= 0 : vitesse de base (Gus).
function GuardAI.chaseSpeed(base, walkSpeed, k, cap)
	base = num(base, 0)
	if num(k, 0) <= 0 then
		return base
	end
	return math.max(base, math.min(num(cap, base), num(k, 0) * num(walkSpeed, 0)))
end

-- Rayon de laisse : rayon du disque, + `leash` studs en poursuite ou en interception.
function GuardAI.leashRadius(clampR, state, leash)
	if state == "chase" or state == "intercept" then
		return clampR + math.max(0, num(leash, 0))
	end
	return clampR
end

-- Aides d'une poursuite : les `max` gardiens du MÊME territoire les plus proches de la cible, hors poursuite ou interception, hors `chaser`.
-- list = { { id, terr, state, x, z } } ; retourne une liste d'id (ordre : du plus proche au plus loin). Pur et déterministe.
function GuardAI.helpers(list, terr, chaser, tx, tz, max)
	local cands = {}
	for _, g in ipairs(list) do
		if g.terr == terr and g.id ~= chaser and g.state ~= "chase" and g.state ~= "intercept" then
			cands[#cands + 1] = { id = g.id, d = len(g.x - tx, g.z - tz) }
		end
	end
	table.sort(cands, function(a, b)
		if a.d == b.d then
			return tostring(a.id) < tostring(b.id)
		end
		return a.d < b.d
	end)
	local out = {}
	for i = 1, math.min(#cands, math.max(0, math.floor(num(max, 0)))) do
		out[#out + 1] = cands[i].id
	end
	return out
end

-- Regard de recherche : tour complet en `period` s (aucune direction oubliée). Retourne un vecteur unitaire (fx, fz).
function GuardAI.sweep(t, period)
	local a = num(t, 0) / math.max(0.5, num(period, 3)) * math.pi * 2
	return math.cos(a), math.sin(a)
end

-- Retours Studio 4 (2026-12-17) : gardiens MOINS PRÉVISIBLES sans tricher. Chaque gardien reçoit une « personnalité » déterministe (même gardien = même
-- caractère d'un serveur à l'autre) : avance de visée (x0,75 à x1,25 de Config.INTERCEPT.lead) et période du regard de recherche (2,4 à 3,6 s). Rien ne
-- touche la vitesse, la vue, l'ouïe ni les dégâts (Config.guardStats reste la seule source) : la difficulté ne monte jamais par triche.
function GuardAI.personality(index, rival)
	local s = (math.floor(num(index, 1)) * 7919 + math.floor(num(rival, 1)) * 104729) % 2147483647
	if s <= 0 then
		s = 1
	end
	s = (s * 48271) % 2147483647
	local a = s / 2147483647
	s = (s * 48271) % 2147483647
	local b = s / 2147483647
	return { lead = 0.75 + 0.5 * a, sweep = 2.4 + 1.2 * b }
end

-- Recherche après une perte de vue : au lieu de la seule dernière position vue, le gardien va là où le voleur DEVAIT être `horizon` s plus tard
-- (dernière position + dernière vitesse vue x horizon, horizon borné à 2 s), ramené dans le disque (cx, cz, R) de son territoire.
function GuardAI.searchGoal(lx, lz, vx, vz, horizon, cx, cz, R)
	local h = math.max(0, math.min(2, num(horizon, 0)))
	return GuardAI.interceptPoint(num(lx, 0), num(lz, 0), num(vx, 0), num(vz, 0), h, num(cx, 0), num(cz, 0), math.max(0, num(R, 0)))
end

return GuardAI
