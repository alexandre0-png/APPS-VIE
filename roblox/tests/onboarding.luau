--!nocheck
-- Tests du TUTORIEL UNIFIÉ (lot 17 refondu : séquence unique de 7 étapes, rejouable, mémorisée par joueur) : partie PURE (Onboarding.lua : états, transitions, textes, garde-fous, migration idempotente)
-- puis intégration avec le VRAI Main.server.lua + Data.lua dans le runtime factice (séquence réelle, « Passer », rebirth, reconnexion, profil v13 existant).
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime } (voir run_onboarding.py). Style : pas de `+=`, pas de `continue`, état dans une table.
return function(env)
	local check, suite, fs, luau, newRuntime = env.check, env.suite, env.fs, env.luau, env.newRuntime
	local T = {}
	local Onboarding = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Onboarding.lua"), { debugName = "Onboarding" })()
	local Cfg0 = luau.load(
		fs.readFile("roblox/src/ReplicatedStorage/Config.lua"),
		{ debugName = "Config", environment = { Color3 = {
			fromRGB = function(r, g, b)
				return { R = r / 255, G = g / 255, B = b / 255 }
			end,
		} } }
	)()
	local function deep(a, b)
		if type(a) ~= type(b) then
			return false
		end
		if type(a) ~= "table" then
			return a == b
		end
		for k, v in pairs(a) do
			if not deep(v, b[k]) then
				return false
			end
		end
		for k in pairs(b) do
			if a[k] == nil then
				return false
			end
		end
		return true
	end
	local function has(s, w)
		return string.find(s, w, 1, true) ~= nil
	end

	---------------------------------------------------------------- 1. Contenu de la séquence
	suite("Tutoriel unifié : séquence fixe de 7 étapes, textes, configuration")
	local O = Onboarding.new(Cfg0.ONBOARDING)
	check(
		"Config.ONBOARDING présent (enabled, stepSeconds = 45, minDwell, earnGoal, houseLevel >= 2)",
		type(Cfg0.ONBOARDING) == "table" and Cfg0.ONBOARDING.enabled == true and Cfg0.ONBOARDING.stepSeconds == 45 and Cfg0.ONBOARDING.houseLevel >= 2
	)
	T.ids = {}
	for i, st in ipairs(O.STEPS) do
		T.ids[i] = st.id
	end
	check(
		"Exactement 7 étapes dans l'ordre chiper / œuf / éclosion / Collection / maison / économie / arène (" .. table.concat(T.ids, ",") .. ")",
		O.TOTAL == 7 and table.concat(T.ids, ",") == "harvest,egg,hatch,dex,house,economy,arena"
	)
	T.bad = {}
	for i, st in ipairs(O.STEPS) do
		if type(st.text) ~= "string" or #st.text < 10 or type(st.hint) ~= "string" or #st.hint < 10 or st.text == st.hint or #st.text > 160 or #st.hint > 160 then
			T.bad[#T.bad + 1] = i
		end
		if st.kind ~= "tick" and st.kind ~= "earn" and st.kind ~= "arena" and st.kind ~= "seen" then
			T.bad[#T.bad + 1] = "kind" .. i
		end
	end
	check("Chaque étape a un texte et une aide distincts (10 à 160 octets) et un type d'événement connu (" .. table.concat(T.bad, ",") .. ")", #T.bad == 0)
	check("Une seule séquence : Onboarding.SEEN ne valide que l'étape dex ; durée visée par étape <= 45 s", Onboarding.SEEN.dex == "dex" and next(Onboarding.SEEN, "dex") == nil and O.cfg.stepSeconds <= 45)
	check(
		"Config absente ou corrompue : valeurs par défaut sûres",
		(function()
			local a, b, c = Onboarding.new(nil), Onboarding.new({ stepSeconds = -3, earnGoal = 0 / 0, houseLevel = 1, minDwell = "x" }), Onboarding.new("zzz")
			return a.cfg.stepSeconds == 45 and b.cfg.stepSeconds == 45 and b.cfg.earnGoal == 10 and b.cfg.houseLevel == 2 and b.cfg.minDwell == 3 and c.cfg.earnGoal == 10
		end)()
	)

	---------------------------------------------------------------- 2. Transitions et garde-fous
	suite("Tutoriel unifié : transitions, une étape ne se valide que par l'action réelle attendue")
	local st = O.default()
	check(
		"Séquence neuve : étape 1 active, v2, vue 1/7 avec flèche vers l'enclos sauvage",
		O.status(st) == "active" and st.step == 1 and st.v == 2 and st.done == 0 and O.view(st, 100).index == 1 and O.view(st, 100).total == 7 and O.view(st, 100).target == "wild" and O.view(st, 100).id == "harvest"
	)
	check(
		"Étape 1 (chiper) : le premier événement démarre l'étape (at posé) sans valider même avec le fait vrai",
		(function()
			local ok, why = O.event(st, "tick", { stolen = 1 }, 1000)
			return ok == false and why == "dwell" and st.at == 1000 and st.step == 1
		end)()
	)
	check(
		"Étape 1 : faits faux (stolen 0, texte, NaN, négatif, table, near seul) ne valident pas",
		(function()
			local bad = { { stolen = 0 }, { stolen = "1" }, { stolen = 0 / 0 }, { stolen = -5 }, { stolen = {} }, {}, { near = true, hatched = 9, level = 9 } }
			for _, f in ipairs(bad) do
				if O.event(st, "tick", f, 1100) then
					return false
				end
			end
			return st.step == 1 and select(2, O.event(st, "tick", "texte", 1100)) == "bad_arg" and select(2, O.event(st, "tick", nil, 1100)) == "bad_arg"
		end)()
	)
	check(
		"Étape 1 : pas de validation avant minDwell (2 s), validation à 3 s",
		(function()
			local ok1 = O.event(st, "tick", { stolen = 1 }, 1002)
			local ok2, info = O.event(st, "tick", { stolen = 1 }, 1003)
			return ok1 == false and ok2 == true and info == "step" and st.step == 2 and st.at == 1003
		end)()
	)
	check(
		"Étape 2 (œuf à la base) : événements d'un autre type (earn, arena, seen) ignorés ; loin de la base rien",
		(function()
			local a, ra = O.event(st, "earn", 50, 1100)
			local b, rb = O.event(st, "arena", nil, 1100)
			local c, rc = O.event(st, "seen", "dex", 1100, { hatched = 3 })
			local d = O.event(st, "tick", { near = false, stolen = 3 }, 1100)
			return a == false and ra == "wrong_step" and b == false and rb == "wrong_step" and c == false and rc == "wrong_step" and d == false and st.step == 2
		end)()
	)
	check("Étape 2 -> 3 : dans la base", O.event(st, "tick", { near = true }, 1100) == true and st.step == 3)
	check(
		"Étape 3 (éclosion) : hatched 0 / texte / NaN ne valident pas ; hatched 1 valide",
		(function()
			for _, f in ipairs({ { hatched = 0 }, { hatched = "1" }, { hatched = 0 / 0 }, { hatched = -5 }, { near = true } }) do
				if O.event(st, "tick", f, 1200) then
					return false
				end
			end
			return O.event(st, "tick", { hatched = 1 }, 1200) == true and st.step == 4
		end)()
	)
	check(
		"Étape 4 (Collection) : un `tick` même avec tous les faits vrais ne valide pas ; accusé inconnu ou sans fait serveur refusé",
		(function()
			local a, ra = O.event(st, "tick", { near = true, hatched = 9, level = 9, stolen = 9 }, 1300)
			local b, rb = O.event(st, "seen", "shop", 1300, { hatched = 9 })
			local c, rc = O.event(st, "seen", { "dex" }, 1300, { hatched = 9 })
			local d, rd = O.event(st, "seen", "dex", 1304, nil)
			local e, re = O.event(st, "seen", "dex", 1304, { hatched = 0 })
			return a == false and ra == "wrong_step" and b == false and rb == "bad_arg" and c == false and rc == "bad_arg" and d == false and rd == "unmet" and e == false and re == "unmet" and st.step == 4
		end)()
	)
	check(
		"Étape 4 -> 5 : accusé « dex » + éclosion vue par le serveur, après le délai d'affichage",
		(function()
			local early = O.event(st, "seen", "dex", 1201, { hatched = 1 })
			local ok = O.event(st, "seen", "dex", 1203, { hatched = 1 })
			return early == false and ok == true and st.step == 5
		end)()
	)
	check(
		"Étape 5 (maison) : niveau 1 ne valide pas, niveau 2 valide après le délai",
		(function()
			local a = O.event(st, "tick", { level = 1, hatched = 5, near = true }, 1204)
			local b = O.event(st, "tick", { level = 2 }, 1204)
			local c = O.event(st, "tick", { level = 2 }, 1206)
			return a == false and b == false and c == true and st.step == 6
		end)()
	)
	check(
		"Étape 6 (économie) : montants invalides (0, négatif, NaN, texte, infini) ne comptent pas ; `tick` ne valide pas",
		(function()
			for _, v in ipairs({ 0, -5, 0 / 0, "5", math.huge, -math.huge }) do
				local ok, why = O.event(st, "earn", v, 1400)
				if ok or why ~= "bad_arg" then
					return false
				end
			end
			local ok2, why2 = O.event(st, "tick", { near = true, hatched = 9, level = 9 }, 1400)
			return st.prog == 0 and st.step == 6 and ok2 == false and why2 == "wrong_step"
		end)()
	)
	check(
		"Étape 6 : le revenu s'additionne (goal 10), la vue montre prog / goal ; valide à 10 (gros montant saturé)",
		(function()
			O.event(st, "earn", 4, 1401)
			local v = O.view(st, 1401)
			local okA = st.prog == 4 and v.prog == 4 and v.goal == 10 and v.id == "economy"
			local ok = O.event(st, "earn", 1e9, 1410)
			return okA and ok == true and st.step == 7 and st.prog == 0
		end)()
	)
	check(
		"Étape 7 (arène) : seul `arena` valide ; fin = terminé, done = 1",
		(function()
			local a = O.event(st, "tick", { near = true, hatched = 3, level = 8, stolen = 3 }, 1411)
			local b = O.event(st, "earn", 100, 1411)
			local c, why = O.event(st, "arena", nil, 1411)
			local d, info = O.event(st, "arena", nil, 1415)
			return a == false and b == false and c == false and why == "dwell" and d == true and info == "done" and O.status(st) == "done" and st.step == 8 and st.done == 1
		end)()
	)
	check(
		"Terminée : plus aucun événement ne la modifie, plus de vue, ne repart pas toute seule",
		(function()
			local before = { step = st.step, at = st.at, prog = st.prog, done = st.done }
			for _, k in ipairs({ "tick", "earn", "arena", "seen" }) do
				local ok, why = O.event(st, k, { near = true, hatched = 1, level = 9 }, 5000)
				if ok or why ~= "inactive" then
					return false
				end
			end
			O.resume(st, 9999)
			return st.step == before.step and st.at == before.at and st.prog == before.prog and st.done == before.done and O.view(st, 9999) == nil and O.active(st) == false and O.skip(st) == false
		end)()
	)
	check(
		"Aucun saut d'étape : événements dans le désordre n'avancent que d'une étape à la fois",
		(function()
			local s2 = O.default()
			s2.at = 1
			local advanced = 0
			local seq = { { "arena" }, { "earn", 99 }, { "seen", "dex", { hatched = 1 } }, { "tick", { near = true, hatched = 1, level = 9, stolen = 1 } }, { "arena" }, { "earn", 99 } }
			for _, e in ipairs(seq) do
				if O.event(s2, e[1], e[2], 100, e[3]) then
					advanced = advanced + 1
				end
			end
			return advanced == 1 and s2.step == 2
		end)()
	)
	check(
		"Horloge invalide (nil, NaN, négatif, infini, texte) : rien ne bouge",
		(function()
			local s2 = O.default()
			s2.at = 5
			for _, n in ipairs({ -1, 0 / 0, math.huge }) do
				local ok, why = O.event(s2, "tick", { stolen = 1 }, n)
				if ok or why ~= "bad_now" then
					return false
				end
			end
			return not O.event(s2, "tick", { stolen = 1 }, nil) and not O.event(s2, "tick", { stolen = 1 }, "9") and s2.step == 1
		end)()
	)
	check(
		"Texte d'aide : après stepSeconds (45 s) sans progrès la vue passe au texte d'aide, sans valider",
		(function()
			local s2 = O.default()
			s2.at = 1000
			local n1, n2 = O.view(s2, 1045), O.view(s2, 1046)
			return n1.stalled == false and n1.text == O.STEPS[1].text and n2.stalled == true and n2.text == O.STEPS[1].hint and s2.step == 1
		end)()
	)
	check(
		"enabled = false : rien n'est actif, rien n'est modifié, vue nil, rejeu refusé",
		(function()
			local Off = Onboarding.new({ enabled = false })
			local s2 = Off.default()
			local ok, why = Off.event(s2, "tick", { stolen = 1 }, 100)
			local fin = { v = 2, step = 8, at = 0, prog = 0, skip = false, done = 1 }
			return Off.active(s2) == false and ok == false and why == "inactive" and Off.view(s2, 100) == nil and s2.step == 1 and s2.at == 0 and Off.skip(s2) == false and Off.replay(fin) == false and fin.step == 8
		end)()
	)
	check(
		"Reprise (resume) : l'étape repart de maintenant, aucun texte d'aide juste après une absence",
		(function()
			local s2 = O.default()
			s2.at = 10
			O.resume(s2, 100000)
			local v = O.view(s2, 100001)
			return s2.at == 100000 and v.stalled == false
		end)()
	)
	check(
		"Faits transmis jamais modifiés par l'événement",
		(function()
			local f = { near = true, hatched = 1, level = 2, stolen = 1 }
			local s2 = O.default()
			O.event(s2, "tick", f, 10)
			return deep(f, { near = true, hatched = 1, level = 2, stolen = 1 })
		end)()
	)

	---------------------------------------------------------------- 2b. Passer et rejouer
	suite("Tutoriel unifié : Passer (définitif) et Rejouer (seulement quand terminé ou passé, mémorisé par joueur)")
	check(
		"Passer : définitif, la vue disparaît, plus d'événement ; double appel sans effet ; done compte 1",
		(function()
			local s2 = O.default()
			s2.step = 3
			local a = O.skip(s2)
			local b = O.skip(s2)
			local ok, why = O.event(s2, "earn", 100, 100)
			return a == true and b == false and O.status(s2) == "skipped" and O.view(s2, 5) == nil and ok == false and why == "inactive" and s2.step == 3 and s2.done == 1
		end)()
	)
	check(
		"Rejouer : refusé pendant le tutoriel (état intact), accepté après Passer : repart à l'étape 1, skip levé, done conservé",
		(function()
			local s2 = O.default()
			s2.step = 4
			local refused = O.replay(s2)
			local intact = s2.step == 4 and s2.skip == false
			O.skip(s2)
			local ok = O.replay(s2)
			return refused == false and intact and ok == true and s2.step == 1 and s2.at == 0 and s2.prog == 0 and s2.skip == false and s2.done == 1 and O.status(s2) == "active"
		end)()
	)
	check(
		"Rejouer après une fin normale : done passe à 2 à la deuxième fin ; rejeu d'un état terminé corrompu sans erreur",
		(function()
			local s2 = O.default()
			s2.step, s2.at, s2.done = 7, 1, 0
			O.event(s2, "arena", nil, 100)
			local d1 = s2.done
			O.replay(s2)
			s2.step, s2.at = 7, 1
			O.event(s2, "arena", nil, 100)
			local weird = { step = 99, done = "x" }
			local okW = O.replay(weird)
			return d1 == 1 and s2.done == 2 and okW == true and weird.step == 1 and weird.done == 0 and O.replay(nil) == false and O.replay("x") == false
		end)()
	)

	---------------------------------------------------------------- 3. Migration idempotente
	suite("Tutoriel unifié : migration depuis le profil v13 et depuis l'ancienne séquence v1, idempotente, sans jamais réinitialiser un profil existant")
	T.new1 = O.migrate(nil)
	check("Profil absent : séquence neuve", deep(T.new1, O.default()))
	check("Profil v13 neuf (0 éclosion, 10 s de jeu, sans onb) : séquence neuve", deep(O.migrate({ ver = 13, hatched = 0, played = 10 }), O.default()))
	check(
		"Profil v13 existant (12 éclosions) sans onb : terminé (legacy), jamais rejoué",
		(function()
			local r = O.migrate({ ver = 13, hatched = 12, played = 9000, coins = 5 })
			return r.step == 8 and O.status(r) == "done" and not O.active(r)
		end)()
	)
	check("Profil v13 avec beaucoup de jeu mais 0 éclosion : terminé (pas de tutoriel pour un vétéran)", O.status(O.migrate({ hatched = 0, played = 100000 })) == "done")
	check("Profil sans éclosion mais joué moins de 120 s : séquence neuve ; 120 s pile : terminé", O.status(O.migrate({ played = 119 })) == "active" and O.status(O.migrate({ played = 120 })) == "done")
	check("Valeurs corrompues (hatched / played texte, NaN) : traitées comme 0, pas d'erreur", O.status(O.migrate({ hatched = "x", played = 0 / 0 })) == "active" and O.status(O.migrate("zzz")) == "active")
	check(
		"onb v2 présent : assaini seulement (étape, prog, done gardés), jamais réinitialisé",
		(function()
			local r = O.migrate({ hatched = 0, onb = { v = 2, step = 4, at = 777, prog = 3, skip = false, done = 2 } })
			return r.step == 4 and r.at == 777 and r.prog == 3 and r.skip == false and r.v == 2 and r.done == 2
		end)()
	)
	check(
		"onb v1 (5 étapes) converti par identifiant : gift -> œuf, hatch -> éclosion, income -> économie, house -> maison, arène -> arène",
		(function()
			local m = {}
			for old = 1, 5 do
				m[old] = O.migrate({ hatched = 0, played = 0, onb = { v = 1, step = old, at = 50, prog = 4, skip = false } })
			end
			return m[1].step == 2 and m[2].step == 3 and m[3].step == 6 and m[4].step == 5 and m[5].step == 7 and m[3].prog == 4 and m[3].at == 50 and m[1].v == 2 and m[1].done == 0
		end)()
	)
	check(
		"onb v1 terminé ou passé : reste terminé / passé (jamais rejoué tout seul) ; sans champ v : traité comme v1",
		(function()
			local a = O.migrate({ hatched = 0, played = 0, onb = { v = 1, step = 6 } })
			local b = O.migrate({ hatched = 0, played = 0, onb = { v = 1, step = 2, skip = true } })
			local c = O.migrate({ hatched = 0, played = 0, onb = { step = 3 } })
			return O.status(a) == "done" and a.step == 8 and O.status(b) == "skipped" and b.step == 3 and c.step == 6
		end)()
	)
	check(
		"onb corrompu (champs hors bornes, NaN, textes) : valeurs neuves par champ, jamais d'erreur",
		(function()
			local r = O.migrate({ onb = { v = 2, step = 99, at = -5, prog = 1 / 0, skip = "oui", done = -3 } })
			local r2 = O.migrate({ onb = { v = 2, step = "x", at = 0 / 0, prog = {}, skip = 1, done = 0 / 0 } })
			return r.step == 8 and r.at == 0 and r.prog == 0 and r.skip == false and r.done == 0 and r2.step == 1 and r2.at == 0 and r2.prog == 0 and r2.skip == false and r2.done == 0
		end)()
	)
	check("onb non-table (nombre, texte) : retombe sur la règle du profil sans onb", O.status(O.migrate({ hatched = 50, onb = 5 })) == "done" and O.status(O.migrate({ hatched = 0, played = 0, onb = "x" })) == "active")
	check(
		"Idempotence : migrate(migrate(x)) == migrate(x) pour 12 profils variés (v1, v2, corrompus)",
		(function()
			local samples = {
				{},
				{ hatched = 3 },
				{ played = 5 },
				{ onb = { v = 2, step = 3, at = 50, prog = 2, done = 1 } },
				{ onb = { v = 1, step = 3, at = 50, prog = 2 } },
				{ onb = { step = 9 } },
				{ onb = { v = 1, step = 2, skip = true } },
				{ hatched = 0, onb = { v = 2, step = -4 } },
				{ onb = 3 },
				{ hatched = 7, played = 1e9 },
				{ onb = { v = 2, step = 1.7, prog = 3.5, at = 12.9 } },
				{ hatched = -3, played = -1 },
			}
			for _, sample in ipairs(samples) do
				local a = O.migrate(sample)
				local b = O.migrate({ hatched = sample.hatched, played = sample.played, onb = a })
				if not deep(a, b) then
					return false
				end
			end
			return true
		end)()
	)
	check(
		"La migration ne modifie jamais le profil reçu",
		(function()
			local p = { hatched = 0, played = 3, coins = 12, onb = { v = 1, step = 2, at = 5, prog = 1, skip = false, extra = 1 } }
			local before = { hatched = 0, played = 3, coins = 12, onb = { v = 1, step = 2, at = 5, prog = 1, skip = false, extra = 1 } }
			O.migrate(p)
			return deep(p, before)
		end)()
	)
	check(
		"Sanitize : copie neuve, entiers pour step, at, done, prog borné, version posée à 2",
		(function()
			local raw = { step = 3.9, at = 12.6, prog = 5.5, skip = true, done = 2.8, junk = 1 }
			local r = O.sanitize(raw)
			return r ~= raw and r.step == 3 and r.at == 12 and r.prog == 5.5 and r.skip == true and r.done == 2 and r.junk == nil and r.v == 2 and O.sanitize(nil) == nil and O.sanitize(5) == nil
		end)()
	)

	---------------------------------------------------------------- 4. Intégration (vrai Main + Data)
	suite("Tutoriel unifié : intégration (vrai Main.server.lua + Data.lua) : séquence réelle, Passer, Rejouer, rebirth, reconnexion, profils v13 et v1")
	T.RT = newRuntime({ fs = fs, luau = luau, placeId = Cfg0.Game.Places.game })
	if not T.RT then
		return
	end
	local RT = T.RT
	local main = RT.buildTree("roblox/src", false)
	local Shared = RT.services.ReplicatedStorage:FindFirstChild("Shared")
	RT.task.spawn(function()
		RT.runScript(main)
	end)
	RT.step(1)
	local cfg = RT.require(Shared:FindFirstChild("Config"))
	local hooks = RT.require(RT.services.ServerScriptService:FindFirstChild("Builder")).lot7Hooks
	local ds = RT.dataStores["ChipeOeufs_v1"]
	local RAction = RT.services.ReplicatedStorage:FindFirstChild("Remotes"):FindFirstChild("Action")
	local function errs()
		return #RT.errors == 0 and "" or (" : " .. tostring(RT.errors[1]))
	end
	local function act(p, a, arg)
		RT.now = RT.now + 1.1
		RT.fire(RAction, "OnServerEvent", p, a, arg)
		RT.step(0.2)
	end
	local function lastState(p)
		for i = #RT.fired, 1, -1 do
			local f = RT.fired[i]
			if f[1] == "State" and f[2] == p and type(f[3]) == "table" then
				return f[3]
			end
		end
		return nil
	end
	local function toBase(p)
		local s = hooks.session(p)
		local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if s and r and s.plot then
			rawget(r, "__props").Position = RT.vec(s.plot.cf.X, 4, s.plot.cf.Z)
		end
	end
	local function toFar(p)
		local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if r then
			rawget(r, "__props").Position = RT.vec(300, 4, 300)
		end
	end

	T.p = RT.addPlayer("OnbA", 17001, { from = "hub", partyId = "L17A", size = 5, late = false })
	RT.step(3)
	T.s = hooks.session(T.p)
	T.d = T.s and T.s.data
	check(
		"Profil neuf : onb = étape 1 active, version 2, done 0, pas de skip" .. errs(),
		T.d ~= nil and type(T.d.onb) == "table" and T.d.onb.step == 1 and T.d.onb.v == 2 and T.d.onb.skip == false and T.d.onb.done == 0 and T.d.ver == 14
	)
	T.st0 = lastState(T.p)
	check(
		"Le snapshot envoyé contient onb (étape 1/7, texte, cible wild)",
		T.st0 ~= nil and type(T.st0.onb) == "table" and T.st0.onb.index == 1 and T.st0.onb.total == 7 and T.st0.onb.target == "wild" and T.st0.onb.id == "harvest" and has(T.st0.onb.text, "œuf")
	)
	-- Étape 1 : aucun œuf chipé -> l'étape reste, même dans la base
	toBase(T.p)
	RT.step(8)
	check("Étape 1 : aucun œuf chipé (stolen 0) : l'étape ne se valide pas, même dans la base" .. errs(), T.d.onb.step == 1 and T.d.stolen == 0)
	-- Un client ne peut rien forcer : actions inventées, onbSeen hors étape, onbReplay pendant le tutoriel
	for _, a in ipairs({ "onbAdvance", "onbStep", "onb", "onbDone", "tutorialDone" }) do
		act(T.p, a, { step = 6, done = true })
	end
	act(T.p, "onbSeen", "dex")
	act(T.p, "onbReplay")
	check("Actions inventées / onbSeen hors étape / onbReplay en cours : aucun effet" .. errs(), T.d.onb.step == 1 and T.d.onb.skip == false and T.d.onb.done == 0)
	T.d.stolen = 1 -- fait lu côté serveur (le vol réel est testé ailleurs)
	RT.step(4)
	check("Étape 1 -> 2 : validée par le profil (stolen >= 1)" .. errs(), T.d.onb.step >= 2)
	toBase(T.p)
	RT.step(6)
	check("Étape 2 -> 3 : dans la base, lu côté serveur" .. errs(), T.d.onb.step >= 3)
	-- Étape 3 : éclosion de l'œuf de départ
	RT.step(15)
	toBase(T.p)
	RT.step(6)
	check("Étape 3 -> 4 : après l'éclosion réelle (hatched >= 1)" .. errs(), T.d.hatched >= 1 and T.d.onb.step >= 4)
	-- Étape 4 : Collection : accusé validé seulement à l'étape dex
	T.guard = 0
	while T.d.onb.step < 4 and T.guard < 20 do
		RT.step(1)
		T.guard = T.guard + 1
	end
	RT.step(4)
	act(T.p, "onbSeen", "shop")
	act(T.p, "onbSeen", { "dex" })
	act(T.p, "onbSeen", string.rep("x", 40))
	check("Étape 4 : accusés inconnus, table, trop longs : aucun effet" .. errs(), T.d.onb.step == 4)
	act(T.p, "onbSeen", "dex")
	check("Étape 4 -> 5 : accusé « dex » valide (éclosion revérifiée par le serveur)" .. errs(), T.d.onb.step == 5)
	-- Étape 5 : la maison
	RT.step(8)
	check("Étape 5 : niveau de maison 1 : reste à l'étape 5" .. errs(), T.d.onb.step == 5 and (T.s.baseLevel or 1) == 1)
	T.s.baseLevel = 2 -- fait lu côté serveur par le tick (simule la montée de niveau)
	RT.step(4)
	check("Étape 5 -> 6 : maison niveau 2" .. errs(), T.d.onb.step == 6)
	-- Étape 6 : économie (revenu réel, joueur actif)
	T.guard = 0
	while T.d.onb.step == 6 and T.guard < 40 do
		act(T.p, "sync")
		RT.step(2)
		T.guard = T.guard + 1
	end
	check("Étape 6 -> 7 : après 10 pièces de revenu réellement versées" .. errs(), T.d.onb.step == 7 and T.guard < 40)
	-- Étape 7 : arène
	T.d.newbieOff, T.s.graceUntil = true, 0
	T.d.slots[1] = { k = "p", p = 1, s = 2, m = 1 }
	act(T.p, "towerStart", 1) -- équipe vide : combat refusé, étape non validée
	check("Étape 7 : combat refusé (équipe vide) : étape non validée" .. errs(), T.d.onb.step == 7)
	act(T.p, "setTeam", { 1 })
	RT.step(3)
	act(T.p, "towerStart", 1)
	RT.step(1)
	check("Étape 7 -> terminé : combat de tour accepté avec une équipe ; done = 1" .. errs(), T.d.onb.step == 8 and O.status(T.d.onb) == "done" and T.d.onb.done == 1)
	T.stF = lastState(T.p)
	check("Terminé : le snapshot n'a plus d'onb (nil)" .. errs(), T.stF ~= nil and T.stF.onb == nil)

	-- Rejouer depuis le bouton : repart de l'étape 1, mémorisé (done conservé), pas de double rejeu rapide
	act(T.p, "onbReplay")
	check("Rejouer : la séquence repart de l'étape 1, done conservé, snapshot avec onb 1/7" .. errs(), T.d.onb.step == 1 and T.d.onb.done == 1 and T.d.onb.skip == false and lastState(T.p).onb ~= nil and lastState(T.p).onb.index == 1)
	act(T.p, "onbReplay")
	check("Rejouer pendant le tutoriel : sans effet" .. errs(), T.d.onb.step == 1)

	-- Rebirth : onb reporté
	T.d.onb = { v = 2, step = 8, at = 0, prog = 0, skip = false, done = 2 }
	T.d.coins = 1e15
	act(T.p, "rebirth")
	RT.step(1)
	T.d2 = hooks.session(T.p).data
	check("Renaissance : onb terminé reporté (done compris), le tutoriel ne repart pas" .. errs(), T.d2.rb >= 1 and T.d2.onb ~= nil and T.d2.onb.step == 8 and T.d2.onb.done == 2 and lastState(T.p).onb == nil)

	-- Sauvegarde / reconnexion : un tutoriel terminé ne se rejoue pas
	RT.removePlayer(T.p)
	RT.step(3)
	T.p = RT.addPlayer("OnbA", 17001, { from = "hub", partyId = "L17A", size = 5, late = false })
	RT.step(3)
	T.d3 = hooks.session(T.p).data
	check("Reconnexion : onb terminé relu du DataStore, toujours terminé" .. errs(), T.d3.onb.step == 8 and lastState(T.p).onb == nil)

	-- « Passer » : serveur, persistant ; puis rejeu possible
	T.q = RT.addPlayer("OnbB", 17002, { from = "hub", partyId = "L17A", size = 5, late = false })
	RT.step(3)
	T.sq = hooks.session(T.q)
	check("Joueur B neuf : séquence active" .. errs(), T.sq.data.onb.step == 1 and lastState(T.q).onb ~= nil)
	act(T.q, "onbSkip", "n'importe quoi")
	check("Passer : le serveur termine le tutoriel (skip = true, done = 1) et le snapshot n'a plus d'onb" .. errs(), T.sq.data.onb.skip == true and T.sq.data.onb.done == 1 and lastState(T.q).onb == nil)
	toBase(T.q)
	T.sq.data.stolen = 5
	RT.step(20)
	check("Après Passer : aucune avancée ni réactivation" .. errs(), T.sq.data.onb.skip == true and T.sq.data.onb.step == 1 and lastState(T.q).onb == nil)
	RT.removePlayer(T.q)
	RT.step(3)
	T.q = RT.addPlayer("OnbB", 17002, { from = "hub", partyId = "L17A", size = 5, late = false })
	RT.step(3)
	check("Reconnexion après Passer : toujours passé, jamais rejoué tout seul" .. errs(), hooks.session(T.q).data.onb.skip == true and lastState(T.q).onb == nil)
	act(T.q, "onbReplay")
	check("Rejouer après Passer : repart de l'étape 1, skip levé" .. errs(), hooks.session(T.q).data.onb.skip == false and hooks.session(T.q).data.onb.step == 1 and lastState(T.q).onb ~= nil)

	-- Profil v13 existant sans onb : jamais de tutoriel, rien d'autre modifié
	ds.data.P_17003 = { v = { ver = 13, coins = 4321, starter = true, played = 9000, hatched = 12, eggBag = { 3 }, up = { food = 2 } } }
	T.r = RT.addPlayer("OnbC", 17003, { from = "hub", partyId = "L17A", size = 5, late = false })
	RT.step(3)
	T.sr = hooks.session(T.r)
	check("Profil v13 existant sans onb : onb terminé (legacy), snapshot sans onb, migré en v14" .. errs(), T.sr.data.onb.step == 8 and T.sr.data.ver == 14 and lastState(T.r).onb == nil)
	check(
		"Profil v13 existant : pièces, sac, améliorations, éclosions intacts" .. errs(),
		T.sr.data.coins >= 4321 and #T.sr.data.eggBag == 1 and T.sr.data.up.food == 2 and T.sr.data.hatched == 12 and T.sr.data.once.StarterPack == true
	)
	ds.data.P_17004 = { v = { ver = 13, coins = 0, played = 5, hatched = 0 } }
	T.u = RT.addPlayer("OnbD", 17004, { from = "hub", partyId = "L17A", size = 5, late = false })
	RT.step(3)
	check("Profil v13 sans éclosion et quasi sans jeu : reçoit la séquence (étape 1)" .. errs(), hooks.session(T.u).data.onb.step == 1 and lastState(T.u).onb ~= nil)
	-- Profil avec un onb v1 à l'étape 3 (revenu) : converti vers l'étape économie (6), prog gardé
	ds.data.P_17005 = { v = { ver = 13, coins = 10, played = 300, hatched = 1, onb = { v = 1, step = 3, at = 5, prog = 4, skip = false } } }
	T.w = RT.addPlayer("OnbE", 17005, { from = "hub", partyId = "L17A", size = 5, late = false })
	RT.step(3)
	T.sw = hooks.session(T.w)
	check("Profil avec onb v1 à l'étape « revenu » : converti en v2 à l'étape économie (prog gardé), jamais remis à l'étape 1" .. errs(), T.sw.data.onb.v == 2 and T.sw.data.onb.step >= 6 and T.sw.data.onb.step <= 7 and T.sw.data.onb.prog >= 4)
	check("Aucune erreur serveur pendant toute la séquence" .. errs(), #RT.errors == 0)

	-- Télémétrie : une étape franchie = un événement « onboarding » de nom fermé (Telemetry.ONBOARDING)
	T.tele = luau.load(fs.readFile("roblox/src/ServerScriptService/Telemetry.lua"), { debugName = "Telemetry" })()
	T.main = fs.readFile("roblox/src/ServerScriptService/Main.server.lua")
	T.okNames, T.seen = true, {}
	for _, n in ipairs({ "tut_step2", "tut_step3", "tut_step4", "tut_step5", "tut_step6", "tut_step7", "tut_done", "tut_skip", "tut_replay" }) do
		local v = T.tele.ONBOARDING[n]
		if type(v) ~= "number" or T.seen[v] then
			T.okNames = false
		end
		T.seen[v or -1] = true
	end
	check("Télémétrie : les 9 noms du tutoriel (étapes 2 à 7, fin, passer, rejouer) sont déclarés avec des numéros distincts" .. errs(), T.okNames and T.tele.ONBOARDING.join == 1 and T.tele.ONBOARDING.tut_skip == 10)
	check(
		"Télémétrie : Main émet tut_step<n> / tut_done / tut_skip / tut_replay, jamais sur un fait client",
		T.main:find('tele.event(s.player, "onboarding", "tut_step" .. tostring(d.onb.step))', 1, true) ~= nil
			and T.main:find('tele.event(s.player, "onboarding", "tut_done")', 1, true) ~= nil
			and T.main:find('tele.event(s.player, "onboarding", "tut_skip")', 1, true) ~= nil
			and T.main:find('tele.event(s.player, "onboarding", "tut_replay")', 1, true) ~= nil
			and Cfg0.ONBOARDING.minDwell >= 1
	)
	-- Client : UNE seule source de guidage ; bouton de rejeu ; accusé de Collection
	T.client = fs.readFile("roblox/src/StarterPlayerScripts/Client.client.lua")
	check("Client : ni Config.tutorial ni Config.nextHint ne guident plus le HUD (une seule séquence)", not T.client:find("Config.tutorial(", 1, true) and not T.client:find("Config.nextHint(", 1, true))
	check("Client : bouton « Rejouer le tutoriel » (onbReplay) et accusé de Collection (onbSeen) envoyés au serveur", T.client:find('RAction:FireServer("onbReplay")', 1, true) ~= nil and T.client:find('RAction:FireServer("onbSeen", "dex")', 1, true) ~= nil)
end
