--!nocheck
-- Tests permanents de l'IA TACTIQUE des combats (retours Studio 4, 2026-12-17) : Battle.aiOptions / Battle.smartAction / Battle.rollout / Battle.adaptLead /
-- Battle.towerAI. Vérifie l'équité (aucune triche : le tirage des dégâts st.rnd n'est jamais lu ni consommé par l'IA, l'état du combat n'est pas modifié par
-- la réflexion, aucune action invalide), l'absence d'erreurs absurdes (soin à PV pleins, garde inutile, valse des changements), le déterminisme (rejouable
-- côté serveur), et la DIFFICULTÉ MESURÉE par simulation (taux de victoire d'un joueur « historique » par palier de la tour et par niveau d'IA).
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime } (tests/run.luau ou tests/run_ia_combat.py).
-- Style : pas de `+=`, pas de `continue`, pas de math.random (graines fixes), état partagé dans la table T. Ne remplace pas un playtest Studio.
return function(env)
	local check, suite, luau, fs = env.check, env.suite, env.luau, env.fs
	local T = {}
	local color = {
		fromRGB = function(r, g, b)
			return { R = r / 255, G = g / 255, B = b / 255 }
		end,
	}
	local function load(path, name, environment)
		return luau.load(fs.readFile(path), { debugName = name, environment = environment })()
	end
	-- vrais modules frères (78 espèces, niveaux) comme dans Roblox : la mesure porte sur les vraies équipes de la tour
	local Bestiary = load("roblox/src/ReplicatedStorage/Bestiary.lua", "Bestiary", { Color3 = color })
	local PetXp = load("roblox/src/ReplicatedStorage/PetXp.lua", "PetXp")
	local sib = {
		script = { Parent = {
			WaitForChild = function(_, n)
				return n
			end,
		} },
		require = function(n)
			return ({ Bestiary = Bestiary, PetXp = PetXp })[n]
		end,
	}
	local Config = load("roblox/src/ReplicatedStorage/Config.lua", "Config", { Color3 = color, script = sib.script, require = sib.require })
	local Battle = load("roblox/src/ReplicatedStorage/Battle.lua", "Battle", sib)

	local function snapshot(st)
		local parts = { tostring(st.turn), tostring(st.over), tostring(st.rnd) }
		for i = 1, 2 do
			local sd = st.sides[i]
			parts[#parts + 1] = "a" .. sd.active
			for _, u in ipairs(sd.units) do
				parts[#parts + 1] = table.concat({ u.hp, u.charge, u.stun, u.guard, u.focus }, ",")
			end
		end
		return table.concat(parts, "|")
	end
	local function logKey(st)
		local p = {}
		for _, e in ipairs(st.log) do
			p[#p + 1] = tostring(e.t) .. ":" .. tostring(e.side) .. ":" .. tostring(e.dmg or e.amount or e.to or "")
		end
		return table.concat(p, ";")
	end
	-- combat complet : camp 1 = IA historique (modèle de joueur prudent), camp 2 = IA tactique (si opts) ; renvoie l'état final et les observations
	-- joueur simulé « humain » : l'IA historique (prudente), mais 30 % de choix différents (spécial dès qu'il est prêt, attaque simple, changement au
	-- hasard), tirés d'un générateur propre (Park-Miller) : l'IA tactique ne peut donc PAS prédire exactement le joueur (sinon la mesure serait faussée)
	local function player(st, g)
		g.s = (g.s * 48271) % 2147483647
		local r = g.s / 2147483647
		local base = Battle.aiAction(st, 1)
		if r >= 0.3 then
			return base
		end
		local sd = st.sides[1]
		local u = sd.units[sd.active]
		if r < 0.12 and u.charge >= Battle.CHARGE_MAX then
			return { kind = "skill" }
		elseif r < 0.24 then
			return { kind = "attack" }
		end
		for i, o in ipairs(sd.units) do
			if i ~= sd.active and o.hp > 0 then
				return { kind = "swap", to = i }
			end
		end
		return base
	end
	local function play(seed, A, B, opts, watch)
		local st = Battle.new(seed, A, B, opts)
		local g = { s = (seed % 2147483646) + 1 }
		while not st.over do
			local before = snapshot(st)
			local act = st.ai and Battle.smartAction(st, 2) or nil
			if watch then
				watch(st, act, before)
			end
			Battle.turn(st, player(st, g), act)
		end
		return st
	end

	---------------------------------------------------------------- 1. Équité et déterminisme
	suite("IA tactique : équité (aucune triche), déterminisme, actions valides")
	T.A, T.B = Battle.towerTeam(Config, 12), Battle.towerTeam(Config, 12)
	T.st = Battle.new(9001, T.A, T.B, { ai = { skill = 0.9 } })
	T.before = snapshot(T.st)
	T.act = Battle.smartAction(T.st, 2)
	check("La réflexion de l'IA ne modifie pas le combat (PV, charges, tirage st.rnd identiques)", snapshot(T.st) == T.before)
	check("L'action choisie est valide", type(T.act) == "table" and Battle.validate(T.st, 2, T.act) == nil)
	T.rnd0 = T.st.rnd
	T.n1 = Battle.aiNoise(T.st, 2, 5)
	check("Le bruit d'IA est déterministe et ne consomme pas le tirage des dégâts", T.st.rnd == T.rnd0 and T.n1 == Battle.aiNoise(T.st, 2, 5) and T.n1 >= 0 and T.n1 < 1)
	T.s1 = play(4242, Battle.towerTeam(Config, 20), Battle.towerTeam(Config, 20), { ai = Battle.towerAI(20) })
	T.s2 = play(4242, Battle.towerTeam(Config, 20), Battle.towerTeam(Config, 20), { ai = Battle.towerAI(20) })
	check("Même graine, mêmes équipes, même IA : combat identique (rejouable côté serveur)", logKey(T.s1) == logKey(T.s2) and T.s1.winner == T.s2.winner)
	T.legacy = Battle.new(1, Battle.towerTeam(Config, 3), Battle.towerTeam(Config, 3))
	check("Sans option, aucun réglage d'IA : comportement historique inchangé (Battle.run, duels)", T.legacy.ai == nil)
	check("Réglages serveur bornés : PvP et PNJ définis, skill dans [0, 1]", type(Battle.AI_PVP) == "table" and type(Battle.AI_NPC) == "table"
		and Battle.AI_PVP.skill >= 0 and Battle.AI_PVP.skill <= 1 and Battle.AI_NPC.skill >= 0 and Battle.AI_NPC.skill <= 1)

	---------------------------------------------------------------- 2. Pas d'erreurs absurdes (sur 120 combats variés)
	suite("IA tactique : pas d'erreurs absurdes (soin à PV pleins, garde inutile, valse des changements, action invalide)")
	T.bad = { invalid = 0, heal = 0, guard = 0, swap = 0, decisions = 0, timeouts = 0 }
	T.lastSwap = {}
	for n = 1, 120 do
		local f = 1 + (n * 7) % 45
		local st = play(7000 + n, Battle.towerTeam(Config, f), Battle.towerTeam(Config, 1 + (n * 11) % 45), { ai = { skill = (n % 5) / 4 } }, function(st, act)
			if not act then
				return
			end
			T.bad.decisions = T.bad.decisions + 1
			if Battle.validate(st, 2, act) ~= nil then
				T.bad.invalid = T.bad.invalid + 1
			end
			local u = st.sides[2].units[st.sides[2].active]
			local foe = st.sides[1].units[st.sides[1].active]
			if act.kind == "skill" and u.skill == "heal" and u.hp >= u.maxHp * 0.8 then
				T.bad.heal = T.bad.heal + 1
			end
			if act.kind == "skill" and u.skill == "guard" and (foe.stun or 0) > 0 then
				T.bad.guard = T.bad.guard + 1
			end
			if act.kind == "swap" then
				local last = T.lastSwap[n]
				if last and st.turn - last <= Battle.AI.swapCooldown then
					T.bad.swap = T.bad.swap + 1
				end
				T.lastSwap[n] = st.turn
			end
		end)
		if st.log[#st.log] and st.log[#st.log].t == "timeout" then
			T.bad.timeouts = T.bad.timeouts + 1
		end
	end
	check("Aucune action invalide (" .. T.bad.decisions .. " décisions)", T.bad.decisions > 500 and T.bad.invalid == 0)
	check("Jamais de soin à 80 % des PV ou plus", T.bad.heal == 0)
	check("Jamais de garde face à un adversaire étourdi", T.bad.guard == 0)
	check("Jamais deux changements volontaires rapprochés (pas de valse des pets)", T.bad.swap == 0)
	check("Aucun combat ne s'éternise (0 fin au tour limite)", T.bad.timeouts == 0)
	-- options : un soin n'est jamais proposé positivement à PV pleins ; un spécial qui gaspille un K.O. assuré est pénalisé
	T.u = Battle.rawUnit({ p = 1, type = "Eau", skill = "heal", tier = 5, level = 5 })
	T.v = Battle.rawUnit({ p = 2, type = "Feu", skill = "focus", tier = 5, level = 5 })
	T.u.charge = Battle.CHARGE_MAX
	T.stH = Battle.new(5, { T.v }, { T.u }, { ai = { skill = 1 } })
	T.opts = Battle.aiOptions(T.stH, 2, 1)
	T.healScore = nil
	for _, o in ipairs(T.opts) do
		if o.action.kind == "skill" then
			T.healScore = o.score
		end
	end
	check("Soin à PV pleins noté négatif (jamais retenu)", T.healScore ~= nil and T.healScore < -0.5)

	---------------------------------------------------------------- 3. Difficulté mesurée
	suite("IA tactique : difficulté mesurée par simulation (miroirs et paliers de la tour)")
	local function rate(opts, n0, seed0, tierOf)
		local w = 0
		for n = 1, n0 do
			local f = tierOf(n)
			local st = play(seed0 + n, Battle.towerTeam(Config, f), Battle.towerTeam(Config, f), opts)
			if st.winner == 2 then
				w = w + 1
			end
		end
		return w / n0
	end
	local function mirror(n)
		return 1 + (n * 13) % 45
	end
	T.rLegacy = rate(nil, 160, 30000, mirror)
	T.rLow = rate({ ai = { skill = 0 } }, 160, 30000, mirror)
	T.rHigh = rate({ ai = { skill = 0.95, adapt = true } }, 160, 30000, mirror)
	print(string.format("    miroirs (camp IA) : historique %.0f %%, tactique 0 %.0f %%, tactique 0,95 %.0f %%", T.rLegacy * 100, T.rLow * 100, T.rHigh * 100))
	check("IA de niveau 0 comparable à l'historique (écart < 12 points)", math.abs(T.rLow - T.rLegacy) < 0.12)
	check("IA de haut niveau nettement meilleure que l'historique (+5 points au moins)", T.rHigh >= T.rLegacy + 0.05)
	check("IA de haut niveau jamais imbattable (le joueur gagne encore >= 25 % en miroir)", T.rHigh <= 0.75)
	-- tour : difficulté croissante par palier, sans mur
	T.prev, T.mono = -1, true
	for f = 1, 45 do
		local s = Battle.towerAI(f).skill
		if f % 5 ~= 0 and s + 1e-9 < T.prev then
			T.mono = false
		end
		if f % 5 ~= 0 then
			T.prev = s
		end
		if s < 0 or s > 0.95 then
			T.mono = false
		end
	end
	check("Difficulté de la tour croissante d'étage en étage (boss un cran au-dessus), plafonnée à 0,95", T.mono and Battle.towerAI(45).skill > Battle.towerAI(1).skill
		and Battle.towerAI(10).skill > Battle.towerAI(9).skill)
	-- paliers : joueur historique avec l'équipe du palier (miroir, cas le plus dur pour lui) contre l'IA du palier, comparé à l'adversaire historique
	T.bands, T.base = {}, {}
	for band = 1, 3 do
		local lo = ({ 1, 21, 41 })[band]
		local w, wl, n0 = 0, 0, 0
		for f = lo, lo + 4 do
			for k = 1, 16 do
				local st = play(f * 1000 + k, Battle.towerTeam(Config, f), Battle.towerTeam(Config, f), { ai = Battle.towerAI(f) })
				local sl = play(f * 1000 + k, Battle.towerTeam(Config, f), Battle.towerTeam(Config, f), nil)
				n0 = n0 + 1
				w = w + (st.winner == 1 and 1 or 0)
				wl = wl + (sl.winner == 1 and 1 or 0)
			end
		end
		T.bands[band], T.base[band] = w / n0, wl / n0
	end
	print(string.format("    tour, victoires du joueur (IA du palier / IA historique) : étages 1-5 %.0f/%.0f %%, 21-25 %.0f/%.0f %%, 41-45 %.0f/%.0f %%",
		T.bands[1] * 100, T.base[1] * 100, T.bands[2] * 100, T.base[2] * 100, T.bands[3] * 100, T.base[3] * 100))
	check("Bas de tour proche de l'historique (au plus 12 points de moins aux étages 1-5)", T.bands[1] >= T.base[1] - 0.12)
	check("Difficulté croissante : l'écart avec l'historique se creuse en haut de tour", (T.base[3] - T.bands[3]) >= (T.base[1] - T.bands[1]) - 0.05)
	check("Jamais un mur : le joueur historique gagne encore >= 20 % aux étages 41-45, en miroir", T.bands[3] >= 0.2)
end
