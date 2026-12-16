--!nocheck
-- RÉTENTION (2026-12-16) : test PERMANENT de la mission « retenir le joueur Roblox ».
-- 1) Divins #75 (printemps) et #76 (été) exclusifs à leur fenêtre d'événement : textes (Agenda, calendrier) alignés sur la règle.
-- 2) Défi des espèces du jour (ReplicatedStorage/DailyDex) : rareté atteignable, jamais au-dessus de la meilleure rareté du joueur (courbe figée intacte),
--    rotation par jour, espèces non découvertes d'abord, garantie (au plus 5 œufs), récompense existante, état assaini (rétrocompatible), affichage sûr.
-- 3) Mesures AnalyticsService (ServerScriptService/Telemetry) : liste fermée, suffixes fermés, entonnoir Retention, départ avant 10 min, jour de retour,
--    rien depuis Studio ; 16 métriques historiques inchangées.
-- 4) Ouverture d'œuf du calendrier (StarterPlayerScripts/CalendarOpenFx) : déclenchement par l'état serveur seulement, durée courte, annulation propre.
-- 5) Notification de retour (ServerScriptService/ReturnNotice) : logique pure et textes, AUCUN envoi.
-- 6) Intégration serveur (lecture du source) : serveur autoritaire, aucune action client nouvelle, sauvegarde rétrocompatible.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs }. Style : pas de `+=`, pas de `continue`. Ne remplace pas un playtest Studio.
return function(env)
	local check, suite, fs, luau = env.check, env.suite, env.fs, env.luau
	local function load(path, name, environment)
		return luau.load(fs.readFile(path), { debugName = name, environment = environment })()
	end
	local function has(s, w)
		return type(s) == "string" and string.find(s, w, 1, true) ~= nil
	end
	local color = {
		fromRGB = function(r, g, b)
			return { R = r / 255, G = g / 255, B = b / 255 }
		end,
	}
	local Bestiary = load("roblox/src/ReplicatedStorage/Bestiary.lua", "Bestiary", { Color3 = color })
	local Config = load("roblox/src/ReplicatedStorage/Config.lua", "Config", {
		Color3 = color,
		script = { Parent = {
			WaitForChild = function(_, n)
				return n
			end,
		} },
		require = function(n)
			if n == "Bestiary" then
				return Bestiary
			end
			error("require inattendu : " .. tostring(n))
		end,
	})
	local Rules = load("roblox/src/ServerScriptService/Rules.lua", "Rules").new(Config)
	local Rewards = load("roblox/src/ReplicatedStorage/Rewards.lua", "Rewards")
	local SD = load("roblox/src/ReplicatedStorage/SeasonData.lua", "SeasonData")
	local Agenda = load("roblox/src/ReplicatedStorage/Agenda.lua", "Agenda")
	local DD = load("roblox/src/ReplicatedStorage/DailyDex.lua", "DailyDex")
	local Tm = load("roblox/src/ServerScriptService/Telemetry.lua", "Telemetry")
	local RN = load("roblox/src/ServerScriptService/ReturnNotice.lua", "ReturnNotice")
	local main = fs.readFile("roblox/src/ServerScriptService/Main.server.lua")
	local data = fs.readFile("roblox/src/ServerScriptService/Data.lua")
	local DAY = 86400

	---------------------------------------------------------------- 1. Divins d'événement
	suite("Rétention (1) : Divins #75 / #76 exclusifs à leur événement (décision déléguée par le propriétaire)")
	check(
		"#75 Séraphin-lion = spring, #76 Dragon céleste = summer (fenêtres Config.EVENTS_CAL), hors du Grand Index (86 espèces)",
		Config.PETS[75].event == "spring"
			and Config.PETS[76].event == "summer"
			and Config.EVENTS_CAL[1].species == 75
			and Config.EVENTS_CAL[1].id == "spring"
			and Config.EVENTS_CAL[2].species == 76
			and Config.EVENTS_CAL[2].id == "summer"
			and Config.indexTotal() == 86
	)
	local function agendaAt(ts, id)
		for _, e in ipairs(Agenda.build(Config, Rewards, SD, ts, {})) do
			if e.id == "limited_" .. id then
				return e.desc
			end
		end
		return nil
	end
	local spring = agendaAt(1774440000, "spring") -- 25 mars 2026
	local hallo = agendaAt(1792929600, "halloween") -- 25 oct. 2026
	check(
		"Agenda : printemps « Espèce exclusive : Séraphin-lion (œuf Divin, seulement pendant l'événement) » ; Halloween garde « (plumes d'événement) »",
		has(spring, "Espèce exclusive : Séraphin-lion (œuf Divin, seulement pendant l'événement).") and has(hallo, "(plumes d'événement).") and not has(spring, "plumes")
	)
	local okD = true
	for _, open in ipairs({ {}, { spring = true }, { summer = true }, { halloween = true, noel = true, saison1 = true } }) do
		okD = okD and Config.tierOpen(10, open) and Config.EGG_PRICE[10] == 1080000000000
	end
	check("Œuf Divin de la boutique : toujours ouvert (4 Divins toute l'année), prix fixe 1,08 T inchangé", okD and #Config.speciesPool(10, nil) == 4)

	---------------------------------------------------------------- 2. Défi des espèces du jour
	suite("Rétention (2) : défi des espèces du jour (DailyDex)")
	local C = DD.cfg(Config)
	check(
		"Configuration : 3 espèces, garantie 5 œufs, budget 10 min de revenu, après 6 min de jeu (après l'Épique offert à 270 s)",
		C.picks == 3 and C.guarantee == 5 and C.budgetSeconds == 600 and C.minPlayed == 360 and C.minPlayed > Config.FIRST_EPIC.atPlayed
	)
	-- rareté cible : jamais >= meilleure rareté, toujours payable avec 10 min de revenu (ou Commun), toujours une rareté du Grand Index
	local tierOk, why = true, ""
	for top = 0, 10 do
		for _, inc in ipairs({ 0, 1, 5, 50, 500, 5e3, 5e4, 5e5, 5e6, 5e7, 5e8, 5e9 }) do
			local t = DD.tierFor(Config, top, inc)
			local price = Config.EGG_PRICE[t]
			if t < 1 or (top >= 2 and t >= top) or (t > 1 and price > inc * C.budgetSeconds) or #DD.pool(Config, t) < 3 or t > C.maxTier then
				tierOk, why = false, why .. " top" .. top .. "/inc" .. inc .. "->" .. t
			end
		end
	end
	check("Rareté cible : < meilleure rareté découverte, œuf <= 10 min de revenu, >= 3 espèces du Grand Index, au plus Secret (132 cas)" .. why, tierOk)
	check(
		"Exemples : débutant (top Commun) -> Commun ; Épique découvert + 5/s -> Peu commun ; Légendaire + 50/s -> Épique ; Divin riche -> Secret",
		DD.tierFor(Config, 1, 3) == 1 and DD.tierFor(Config, 4, 5) == 2 and DD.tierFor(Config, 5, 50) == 4 and DD.tierFor(Config, 10, 1e9) == 8 and DD.tierFor(Config, 0 / 0, nil) == 1
	)
	local dex = { ["1"] = { n = 1 }, ["2"] = { n = 1 } }
	local a1, a2 = DD.pick(Config, 20803, 1, dex), DD.pick(Config, 20803, 1, dex)
	local poolOk = #a1 == 3 and a1[1] == a2[1] and a1[2] == a2[2] and a1[3] == a2[3] and a1[1] ~= a1[2] and a1[2] ~= a1[3] and a1[1] ~= a1[3]
	for _, i in ipairs(a1) do
		poolOk = poolOk and Config.PETS[i].tier == 1 and Config.indexSpecies(i) and dex[tostring(i)] == nil
	end
	local differ = 0
	for d = 20803, 20830 do
		local x = DD.pick(Config, d, 3, {})
		local y = DD.pick(Config, d + 1, 3, {})
		if x[1] ~= y[1] or x[2] ~= y[2] or x[3] ~= y[3] then
			differ = differ + 1
		end
	end
	check(
		"Tirage : déterministe (même jour = mêmes espèces), 3 distinctes de la bonne rareté, non découvertes d'abord ; change d'un jour à l'autre (" .. differ .. "/28)",
		poolOk and differ >= 24
	)
	local allKnown = {}
	for i = 1, #Config.PETS do
		allKnown[tostring(i)] = { n = 1 }
	end
	check("Grand Index complet : le défi reste possible (3 espèces déjà connues)", #DD.pick(Config, 20803, 4, allKnown) == 3)
	-- cycle de vie
	local st = DD.new(Config, 20803, 5, 50, dex)
	local same, ch1 = DD.ensure(Config, st, 20803, 5, 50, dex)
	local nxt, ch2 = DD.ensure(Config, st, 20804, 5, 50, dex)
	check(
		"ensure : même jour = même défi (non changé) ; jour suivant = nouveau défi (g = 0, en cours) ; jour invalide = rien",
		same == st and ch1 == false and ch2 == true and nxt.d == 20804 and nxt.g == 0 and nxt.st == 0 and select(2, DD.ensure(Config, st, 0 / 0, 5, 50, dex)) == false
	)
	local s1 = DD.new(Config, 20803, 5, 50, dex)
	local wrongTier = nil
	for i, p in ipairs(Config.PETS) do
		if p.tier < s1.t and not wrongTier then
			wrongTier = i
		end
	end
	local rLow = DD.onHatch(Config, s1, 20803, wrongTier)
	local rYest = DD.onHatch(Config, s1, 20802, s1.s[1])
	local rHit = DD.onHatch(Config, s1, 20803, s1.s[2])
	local rAfter = DD.onHatch(Config, s1, 20803, s1.s[1])
	check(
		"onHatch : rareté inférieure = rien ; autre jour = rien ; espèce cible = « done » (une fois) ; après réussite = rien",
		rLow == nil and rYest == nil and rHit == "done" and s1.st == 2 and s1.how == "species" and rAfter == nil
	)
	local s2 = DD.new(Config, 20803, 5, 50, dex)
	local other = nil
	for i, p in ipairs(Config.PETS) do
		local tgt = false
		for _, j in ipairs(s2.s) do
			tgt = tgt or j == i
		end
		if p.tier == s2.t and not tgt and not other then
			other = i
		end
	end
	local seq = {}
	for k = 1, 5 do
		seq[k] = DD.onHatch(Config, s2, 20803, other)
	end
	check(
		"Garantie : 4 éclosions de la rareté cible sans espèce cible = « prog », la 5e = « done » (jamais plus de 5 œufs)",
		seq[1] == "prog" and seq[4] == "prog" and seq[5] == "done" and s2.how == "guarantee" and s2.g == 5
	)
	local s3 = DD.new(Config, 20803, 5, 50, dex)
	check("Espèce d'événement (#72) : ne compte pas pour la garantie", DD.onHatch(Config, s3, 20803, 72) == nil and s3.g == 0)
	-- Monte-Carlo : œufs de la rareté cible (vrai tirage Rules.rollPet) jusqu'à la réussite
	local seed = 20261216
	local function pm()
		seed = (seed * 48271) % 2147483647
		return (seed - 1) / 2147483646
	end
	local mcOk, worst, sum, runs = true, 0, 0, 0
	for t = 1, 8 do
		if #DD.pool(Config, t) >= 3 then
			for r = 1, 300 do
				local sx = { d = 1, t = t, s = DD.pick(Config, r, t, {}), g = 0, st = 0 }
				local eggs = 0
				while sx.st == 0 and eggs < 50 do
					eggs = eggs + 1
					local pet = Rules.rollPet(t, 0, false, pm, false, nil)
					DD.onHatch(Config, sx, 1, pet.p)
				end
				worst = math.max(worst, eggs)
				sum = sum + eggs
				runs = runs + 1
				mcOk = mcOk and sx.st == 2
			end
		end
	end
	local hatchOk = true
	for t = 1, C.maxTier do
		hatchOk = hatchOk and C.guarantee * Config.HATCH[t] / 4 <= 1200 -- 5 éclosions sur 4 emplacements de départ : <= 20 min
	end
	check(
		"Atteignable dans la session : au plus "
			.. C.guarantee
			.. " œufs (pire "
			.. worst
			.. ", moyenne "
			.. string.format("%.1f", sum / math.max(runs, 1))
			.. " sur "
			.. runs
			.. " défis), 5 éclosions <= 20 min sur 4 emplacements",
		mcOk and worst <= C.guarantee and sum / runs < 4.6 and hatchOk
	)
	-- récompense : existante, jamais au-dessus de la meilleure rareté
	local rw = DD.reward(Config, { t = 3 }, 100)
	local rw0 = DD.reward(Config, { t = 1 }, 0)
	local curveOk = true
	for top = 2, 10 do
		for _, inc in ipairs({ 1, 100, 1e4, 1e6, 1e8, 1e10 }) do
			local t = DD.tierFor(Config, top, inc)
			curveOk = curveOk and DD.reward(Config, { t = t }, inc).egg < top
		end
	end
	check(
		"Récompense : pièces d'une mission (150 s de revenu, plancher QUEST_FLOOR) + 1 œuf de la rareté cible, toujours < meilleure rareté (courbe figée intacte)",
		rw.coins == 15000 and rw.egg == 3 and rw0.coins == Config.QUEST_FLOOR and rw0.egg == 1 and curveOk
	)
	check(
		"Éligibilité : pas pendant le tutoriel, pas avant 6 min de jeu",
		DD.eligible(Config, 400, false) and not DD.eligible(Config, 400, true) and not DD.eligible(Config, 100, false) and not DD.eligible(Config, 0 / 0, false)
	)
	-- sauvegarde rétrocompatible
	local good = DD.new(Config, 20803, 5, 50, dex)
	local sg = DD.sanitize(Config, good)
	local sg2 = DD.sanitize(Config, sg)
	check(
		"sanitize : absent / invalide = nil (défi neuf) ; état valide conservé, idempotent",
		DD.sanitize(Config, nil) == nil
			and DD.sanitize(Config, "x") == nil
			and DD.sanitize(Config, { d = 1 }) == nil
			and DD.sanitize(Config, { d = -5, t = 2, s = {} }) == nil
			and sg.d == good.d
			and sg.t == good.t
			and #sg.s == 3
			and sg2.s[3] == sg.s[3]
			and sg.st == 0
	)
	local junk = DD.sanitize(Config, { d = 20803.7, t = 3, s = { 72, 1, 9999, "x", good.s[1], good.s[1] }, g = 99, st = 7 })
	check(
		"sanitize : espèces d'événement, d'une autre rareté, inconnues ou en double retirées ; g plafonnée à 5 ; st inconnu = en cours",
		junk ~= nil
			and junk.d == 20803
			and junk.g == 5
			and junk.st == 0
			and (function()
				for _, i in ipairs(junk.s) do
					if Config.PETS[i].tier ~= 3 or not Config.indexSpecies(i) then
						return false
					end
				end
				return #junk.s <= 1
			end)()
	)
	-- affichage
	local v = DD.view(Config, DD.new(Config, 20803, 5, 50, dex), 20803, dex, function(i)
		return "pet_" .. i
	end)
	local vDone = DD.view(Config, { d = 20803, t = 2, s = { 11 }, g = 0, st = 2 }, 20803, dex, nil)
	check(
		"view : 3 vignettes « ??? » pour les non découvertes, consigne, garantie 0/5, nouvelles espèces annoncées ; réussi : texte de fin ; autre jour = nil",
		v
			and #v.species == 3
			and v.species[1].name == "???"
			and v.species[1].iconKey ~= nil
			and has(v.guaranteeText, "0/5")
			and has(v.newText, "Grand Index")
			and not v.done
			and vDone.done
			and vDone.guaranteeText == ""
			and has(vDone.text, "demain")
			and DD.view(Config, { d = 1, t = 2, s = {}, g = 0, st = 0 }, 2, dex) == nil
	)
	local glyphOk = true
	for _, txt in ipairs({ v.title, v.text, v.guaranteeText, v.newText, vDone.title, vDone.text }) do
		glyphOk = glyphOk and not txt:find("[\240-\244]") -- aucun emoji (4 octets) : le filtre de glyphes sûrs ne retire rien
	end
	check("Textes du défi sans emoji (le filtre de glyphes ne laisse aucun carré vide)", glyphOk)

	---------------------------------------------------------------- 3. Mesures
	suite("Rétention (3) : mesures AnalyticsService (serveur, sans donnée personnelle)")
	local nM = 0
	for _ in pairs(Tm.METRICS) do
		nM = nM + 1
	end
	local calls, clock = {}, 0
	local svc = setmetatable({}, {
		__index = function(_, method)
			return function(_, player, ...)
				calls[#calls + 1] = { m = method, args = { ... } }
			end
		end,
	})
	local T = Tm.new(svc, function()
		return clock
	end)
	local pl = {}
	local okE = T.retention(pl, "first_epic", 365.7)
	local okBadSfx = T.retention(pl, "first_epic", 1, "_x")
	local okUnknown = T.retention(pl, "nimporte", 1)
	local okRet = T.retention(pl, "return_day", 3, "_d3")
	local okRetBad = T.retention(pl, "return_day", 3, "_d99")
	local okTut = T.retention(pl, "tutorial_end", 200, "_done")
	for k = 1, 5 do
		clock = k
		T.step()
	end
	local names = {}
	for _, c in ipairs(calls) do
		names[#names + 1] = c.m .. ":" .. tostring(c.args[1])
	end
	local joined = table.concat(names, ",")
	check(
		"retention : noms et suffixes fermés (inconnus refusés) ; étapes Retention 2 puis 1 en entonnoir ; 1 événement / s (" .. joined .. ")",
		okE
			and not okBadSfx
			and not okUnknown
			and okRet
			and not okRetBad
			and okTut
			and #calls == 5
			and calls[1].m == "LogCustomEvent"
			and calls[1].args[1] == "first_epic"
			and calls[1].args[2] == 365
			and calls[2].m == "LogFunnelStepEvent"
			and calls[2].args[1] == "Retention"
			and calls[2].args[3] == 2
			and calls[3].args[1] == "return_day_d3"
			and calls[5].args[1] == "Retention"
			and calls[5].args[3] == 1
	)
	check("16 métriques historiques inchangées ; 6 mesures de rétention à part ; entonnoir Retention en 3 étapes", nM == 16 and (function()
		local n = 0
		for _ in pairs(Tm.RETENTION) do
			n = n + 1
		end
		return n == 6
	end)() and Tm.RETENTION_FUNNEL.tutorial_end == 1 and Tm.RETENTION_FUNNEL.first_epic == 2 and Tm.RETENTION_FUNNEL.first_legendary == 3)
	local b1, s1x = Tm.returnBucket(100, 101)
	local b2, s2x = Tm.returnBucket(100, 110)
	local b3, s3x = Tm.returnBucket(100, 120)
	local b4, s4x = Tm.returnBucket(100, 200)
	check(
		"Jour de retour : _d1.._d7, _d8_13, _d14_29, _d30p ; même jour, avant ou invalide = rien",
		b1 == 1
			and s1x == "_d1"
			and b2 == 10
			and s2x == "_d8_13"
			and b3 == 20
			and s3x == "_d14_29"
			and b4 == 100
			and s4x == "_d30p"
			and Tm.returnBucket(100, 100) == nil
			and Tm.returnBucket(100, 99) == nil
			and Tm.returnBucket(0, 5) == nil
			and Tm.returnBucket("a", 5) == nil
	)
	check("Départ avant 10 min : < 600 s de jeu cumulé", Tm.earlyLeave(0) and Tm.earlyLeave(599) and not Tm.earlyLeave(600) and not Tm.earlyLeave(0 / 0) and not Tm.earlyLeave(nil))
	local calls2 = {}
	local T2 = Tm.new({
		LogCustomEvent = function(_, _, name)
			calls2[#calls2 + 1] = name
		end,
	})
	T2.log(pl, "hatch_tier", 1, "_r1")
	T2.retention(pl, "early_leave", 120, "_tut")
	T2.log(pl, "session_length", 120)
	T2.flush(pl, 2)
	local T3 = Tm.new({
		LogCustomEvent = function(_, _, name)
			calls2[#calls2 + 1] = "T3:" .. name
		end,
	})
	T3.log(pl, "hatch_tier", 1, "_r1")
	T3.log(pl, "session_length", 120)
	T3.flush(pl)
	check(
		"Départ : flush(joueur, 2) envoie early_leave puis la durée de session ; flush par défaut = la durée seule (inchangé)",
		calls2[1] == "early_leave_tut" and calls2[2] == "session_length" and calls2[3] == "T3:session_length" and #calls2 == 3 and T2.dropped == 1
	)
	check("Studio : aucun service passé à Telemetry (mesures désactivées hors Roblox publié)", has(main, 'if not game:GetService("RunService"):IsStudio() then -- 2026-12-16'))
	check(
		"Main : fin du tutoriel (terminé x2, arrêté), 1er Épique, 1er Légendaire (une fois : firstOfTier), départ avant 10 min, jour de retour (une fois par jour)",
		has(main, 'tele.retention(s.player, "tutorial_end", d.played, "_done")')
			and has(main, 'tele.retention(s.player, "tutorial_end", s.data.played, "_done")')
			and has(main, 'tele.retention(s.player, "tutorial_end", s.data.played, "_skip")')
			and has(main, 'tele.retention(s.player, "first_epic", d.played)')
			and has(main, 'tele.retention(s.player, "first_legendary", d.played)')
			and has(main, 'tele.retention(player, "early_leave", s.data.played')
			and has(main, "tele.flush(player, early and 2 or 1)")
			and has(main, 'tele.retention(player, "return_day", days, sfx)')
			and has(main, "if d.lastSeen ~= today then")
	)
	local tel = fs.readFile("roblox/src/ServerScriptService/Telemetry.lua")
	check("Aucune donnée personnelle : ni UserId, ni Name, ni DisplayName dans Telemetry", not has(tel, "UserId") and not has(tel, ".Name") and not has(tel, "DisplayName"))

	---------------------------------------------------------------- 4. Ouverture d'œuf du calendrier
	suite("Rétention (4) : ouverture d'œuf au jour du calendrier récupéré (client)")
	local FX = load("roblox/src/StarterPlayerScripts/CalendarOpenFx.lua", "CalendarOpenFx")
	local st30 = string.rep("f", 30)
	local function sts(s)
		return s .. string.sub(st30, #s + 1)
	end
	check(
		"Déclenchement : un jour passé à « c » dans le MÊME cycle ; rien au premier état, à un nouveau cycle ou sans changement",
		FX.dayClaimed({ states = sts("ct"), cycle = 1 }, { states = sts("cc"), cycle = 1 }) == 2
			and FX.dayClaimed({ states = sts("cm"), cycle = 1 }, { states = sts("cc"), cycle = 1 }) == 2
			and FX.dayClaimed(nil, { states = sts("cc"), cycle = 1 }) == nil
			and FX.dayClaimed({ states = sts("ct"), cycle = 1 }, { states = sts("c"), cycle = 2 }) == nil
			and FX.dayClaimed({ states = sts("ct"), cycle = 1 }, { states = sts("ct"), cycle = 1 }) == nil
	)
	local c3, c30, c4 = FX.caption(Config, 3), FX.caption(Config, 30), FX.caption(Config, 4)
	check(
		"Légende : jour 3 = « œuf Légendaire » (couleur de rareté) ; jour 30 = œuf surprise ; jour sans œuf = « Jour 4 récupéré ! »",
		c3.tier == 5
			and has(c3.title, "œuf Légendaire")
			and has(c30.title, "surprise")
			and c30.tier ~= nil
			and c4.tier == nil
			and c4.title == "Jour 4 récupéré !"
			and FX.caption(Config, "x").title ~= nil
	)
	check("Durée courte (<= 2,2 s), étapes ordonnées", FX.total() <= 2.2 and FX.total() >= 1.2 and FX.plan()[1].name == "pop" and FX.plan()[#FX.plan()].name == "fade")
	local fxs = fs.readFile("roblox/src/StarterPlayerScripts/CalendarOpenFx.lua")
	check(
		"Annulation propre : tweens annulés, connexions coupées, interface détruite, une seule à la fois, rien après annulation ; aucun asset externe",
		has(fxs, "tw:Cancel()")
			and has(fxs, "c:Disconnect()")
			and has(fxs, "root:Destroy()")
			and has(fxs, "if active then")
			and has(fxs, "if not h.done then")
			and has(fxs, "Destroying:Connect")
			and not has(fxs, "rbxassetid")
			and not has(fxs, "FireServer")
	)
	local cli = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	check(
		"Client : déclenché par l'état SERVEUR (RState), jamais par le clic ; carte du défi dans le calendrier et les missions",
		has(cli, "L15.CalendarOpenFx.dayClaimed(prevCal, snap.cal)") and has(cli, "}, model, events, daily) or nil") and has(cli, "L15.CalendarUi.dailyCard({")
	)

	---------------------------------------------------------------- 5. Notification de retour (préparée, jamais envoyée)
	suite("Rétention (5) : notification de retour (logique pure et textes, aucun envoi)")
	local H = 3600
	local left = 1800000000
	local info = { now = left + 20 * H, leftAt = left, lastSentAt = 0, calDay = 3, eggsReady = true, dailyNew = true }
	local p1 = RN.pick(Config, info)
	info.calDay = 4
	local p2 = RN.pick(Config, info)
	info.calDay = nil
	local p3 = RN.pick(Config, info)
	check(
		"Une seule raison, la plus forte : œuf Légendaire du jour 3 > jour du calendrier > œufs éclos > défi du jour",
		p1 and p1.key == "calPrize" and has(p1.text, "Légendaire") and p2 and p2.key == "calDay" and p3 and p3.key == "eggs"
	)
	check(
		"Jamais avant 18 h d'absence, au plus une toutes les 22 h, plus rien après 14 jours ; entrées invalides = rien",
		RN.pick(Config, { now = left + 10 * H, leftAt = left, dailyNew = true }) == nil
			and RN.pick(Config, { now = left + 20 * H, leftAt = left, lastSentAt = left + 5 * H, dailyNew = true }) == nil
			and RN.pick(Config, { now = left + 15 * DAY, leftAt = left, dailyNew = true }) == nil
			and RN.pick(Config, nil) == nil
			and RN.earliest(nil, 0) == nil
			and RN.pick(Config, { now = left + 30 * H, leftAt = left, lastSentAt = left + 5 * H, dailyNew = true }).key == "daily"
	)
	local lenOk = true
	for _, k in ipairs(RN.ORDER) do
		local t = RN.text(k, { day = 30, tier = "Légendaire", event = "Printemps en fleurs", species = "Séraphin-lion" })
		lenOk = lenOk and t ~= nil and utf8.len(t) <= 80 and not t:find("[\240-\244]") and not has(t, "http")
	end
	check("Textes courts (<= 80 caractères), sans emoji ni lien", lenOk)
	check(
		"Aucun envoi : module non branché (Main ne le requiert pas), aucun appel réseau ni service",
		not has(main, "ReturnNotice") and not has(fs.readFile("roblox/src/ServerScriptService/ReturnNotice.lua"), "GetService")
	)

	---------------------------------------------------------------- 6. Intégration serveur
	suite("Rétention (6) : intégration serveur (lecture du source)")
	check(
		"Défi : créé par le serveur (slowTick, jour UTC du serveur, revenu et dex du serveur), compté à l'éclosion, AUCUNE action client nouvelle",
		has(main, "K8.ddTick(s) -- 2026-12-16")
			and has(main, "K8.ddHatch(s, p.p) -- 2026-12-16")
			and has(main, "K8.DailyDex.ensure(Config, d.dd, os.time() // 86400, Config.dexTopTier(d.dex), income(s), d.dex)")
			and has(main, "K8.DailyDex.eligible(Config, d.played, K8.introBusy(s))")
			and not has(main, "actions.dd")
			and not has(main, "actions.daily" .. "Dex")
	)
	check(
		"Défi : récompense rangée base puis sac (jamais perdue : sinon pièces), une notification à la réussite, pas de notification à l'arrivée",
		has(main, 'L15.storeEggs(s, { rw.egg }, "g")')
			and has(main, 'giveEgg(s, rw.egg, "g")')
			and has(main, "if os.clock() - (s.joinClock or os.clock()) > 60 then")
			and has(main, "Défi du jour réussi : +")
	)
	check(
		"Sauvegarde : champ dd assaini (absent = nil), sans changement de version ; envoyé au client tel quel (lecture seule)",
		has(data, "d.dd = Act.DailyDex.sanitize(Config, saved.dd)") and has(main, "dd = d.dd, -- 2026-12-16")
	)
end
