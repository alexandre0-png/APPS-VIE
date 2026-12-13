--!nocheck
-- Tests du LOT 21 « échanges entre joueurs » : A. module pur Shared/Trade (éligibilité, offres, version et confirmations, délai anti « bait and switch », plan
-- et application atomiques, copies neuves, compteurs du profil, contrôles de départ, anti-rafale, textes) ; B. bout en bout avec le VRAI Main.server.lua,
-- le VRAI TradeSys et le VRAI Data.lua (runtime factice) : 2 joueurs-robots, demande, double confirmation, modification pendant l'attente, vente de l'objet
-- proposé, déconnexion en cours, duplication impossible, plafonds, PolicyService, âge du compte, combat, anti-rafale, sauvegarde et journal d'audit.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime } (tests/run.luau, tests/run_trade.py).
-- Style : pas de `+=`, pas de `continue`. État dans une table T (limite de 200 variables locales).
-- Limite : logique et runtime factice seulement ; rien n'est testé dans Roblox Studio (interface, réseau réel, DataStore réel, PolicyService réel).
return function(env)
	local check, suite, luau, fs, newRuntime = env.check, env.suite, env.luau, env.fs, env.newRuntime
	local T = {}
	local C3 = { Color3 = { fromRGB = function(r, g, b)
		return { R = r / 255, G = g / 255, B = b / 255 }
	end } }
	local Config = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Config.lua"), { debugName = "Config", environment = C3 })()
	local okB, Best = pcall(function()
		return luau.load(fs.readFile("roblox/src/ReplicatedStorage/Bestiary.lua"), { debugName = "Bestiary", environment = C3 })()
	end)
	if okB and type(Best) == "table" and type(Best.PETS) == "table" then
		Config.PETS, Config.BESTIARY = Best.PETS, Best -- comme en jeu (91 espèces, raretés 1 à 10)
	end
	local Trade = luau.load(fs.readFile("roblox/src/ReplicatedStorage/Trade.lua"), { debugName = "Trade" })()
	local TC = Trade.CONFIG
	-- espèces de test : une de rareté 1, une de rareté 3, une de rareté 9 (Exclusif)
	for i, def in ipairs(Config.PETS) do
		if def.tier == 1 and not T.sp1 then
			T.sp1 = i
		elseif def.tier == 3 and not T.sp3 then
			T.sp3 = i
		elseif def.tier == 9 and not T.sp9 then
			T.sp9 = i
		end
	end
	local function pet(sp, extra)
		local p = { k = "p", p = sp, s = 2, m = 1, x = 10 }
		for k, v in pairs(extra or {}) do
			p[k] = v
		end
		return p
	end
	local function egg(t, ends, extra)
		local e = { k = "e", t = t, ends = ends, shield = 0, og = "g" }
		for k, v in pairs(extra or {}) do
			e[k] = v
		end
		return e
	end
	local function prof(slots, coins)
		local d = { slots = {}, coins = coins or 0, equip = {}, battle = { team = {} } }
		for i = 1, 6 do
			d.slots[i] = slots[i] or false
		end
		return d
	end
	local NOW = 1700000000

	---------------------------------------------------------------- A1. Éligibilité
	suite("Lot 21 A : module pur Shared/Trade (règles d'échange)")
	check("Espèces de test trouvées (raretés 1, 3, 9)", T.sp1 ~= nil and T.sp3 ~= nil and T.sp9 ~= nil)
	do
		local ctx = { team = { [3] = true }, equip = { [4] = true }, now = NOW, paidOk = true }
		local function el(sl, i, c)
			local ok, why = Trade.eligible(Config, sl, i or 1, c or ctx)
			return ok and "ok" or why
		end
		check("Pet de rareté 1 libre : échangeable", el(pet(T.sp1)) == "ok")
		check("Pet Exclusif (rareté 9) : jamais", el(pet(T.sp9)) == "tier")
		check("Œuf Exclusif ou Divin : jamais", el(egg(9, NOW + 500)) == "tier" and el(egg(10, NOW + 500)) == "tier")
		check("Pet en forme 2 (évolution) : jamais", el(pet(T.sp1, { f = 2 })) == "evolved")
		check("Pet de l'équipe de combat : refusé", el(pet(T.sp1), 3) == "team")
		check("Pet qui suit le joueur : refusé", el(pet(T.sp1), 4) == "follow")
		check("Œuf payé en Robux sans créature garantie (contenu aléatoire payé) : jamais", el(egg(3, NOW + 500, { og = "r" })) == "paidRandom")
		check("Œuf payé à créature garantie : échangeable (aucun hasard)", el(egg(3, NOW + 500, { og = "r", fx = T.sp3 })) == "ok")
		check("Œuf payé à créature garantie mais politique d'échange payant fermée : refusé", el(egg(3, NOW + 500, { og = "r", fx = T.sp3 }), 1, { now = NOW, paidOk = false }) == "policy")
		check("Œuf qui éclot dans moins de 10 s : refusé", el(egg(2, NOW + 5)) == "hatching" and el(egg(2, NOW + 60)) == "ok")
		check("Emplacement vide ou contenu inconnu : refusé", el(false) == "empty" and el({ k = "x" }) == "invalid" and el(pet(99999)) == "invalid")
		local team, equip = Trade.locks({ battle = { team = { 2, 5 } }, equip = { 1 } })
		check("Trade.locks : équipe et suiveurs en ensembles", team[2] and team[5] and equip[1] and not team[1])
		-- audit 2 (B3) : œuf visé par un corbeau en vol : non proposable ; offre déjà posée retirée à la revalidation
		local rc = { team = {}, equip = {}, raven = { [2] = {} }, now = NOW, paidOk = true }
		check("Œuf visé par un corbeau en vol : refusé (raven) ; autre emplacement libre", el(egg(2, NOW + 600), 2, rc) == "raven" and el(egg(2, NOW + 600), 1, rc) == "ok" and Trade.WHY.raven ~= nil)
		local dR = prof({ pet(T.sp1), egg(2, NOW + 600) }, 0)
		local dO = prof({ pet(T.sp1) }, 0)
		local free = { team = {}, equip = {}, now = NOW, paidOk = true }
		local tr = Trade.new("tR", 1, 2, NOW)
		check("Offre d'un œuf non visé : acceptée", Trade.setOffer(Config, tr, 1, dR, { 2 }, 0, free, 6, NOW) == true)
		check("Corbeau lancé ensuite sur cet œuf : offre refusée et retirée à la revalidation", not Trade.setOffer(Config, Trade.new("tR2", 1, 2, NOW), 1, dR, { 2 }, 0, rc, 6, NOW) and Trade.revalidate(Config, tr, dR, dO, rc, free, NOW + 1) and #tr.side[1].items == 0)
		local srcM, srcS = fs.readFile("roblox/src/ServerScriptService/Main.server.lua"), fs.readFile("roblox/src/ServerScriptService/TradeSys.lua")
		check("Câblage : Main fournit ravenTargets (bySlot) et TradeSys le passe dans ctx.raven", srcM:find("ravenTargets = function(ss)", 1, true) ~= nil and srcM:find("function Lot7.ravenSlots(player)", 1, true) ~= nil and srcS:find("raven = type(raven) == \"table\"", 1, true) ~= nil)
	end

	---------------------------------------------------------------- A2. Offres, version, confirmations
	do
		local dA = prof({ pet(T.sp1), pet(T.sp3), egg(2, NOW + 600), pet(T.sp9) }, 1000)
		local dB = prof({ egg(3, NOW + 900), pet(T.sp1) }, 50)
		local cA, cB = { team = {}, equip = {}, now = NOW, paidOk = true }, { team = {}, equip = {}, now = NOW, paidOk = true }
		local t = Trade.new("t1", 1, 2, NOW)
		check("Nouvel échange : version 1, aucune confirmation", t.ver == 1 and t.state == "open" and not t.side[1].ok and Trade.sideOf(t, 2) == 2 and Trade.sideOf(t, 3) == nil)
		check("Offre : emplacement en double refusé", not Trade.setOffer(Config, t, 1, dA, { 1, 1 }, 0, cA, 6, NOW))
		check("Offre : plus de " .. TC.maxItems .. " objets refusée", not Trade.setOffer(Config, t, 1, dA, { 1, 2, 3, 5, 6 }, 0, cA, 6, NOW))
		check("Offre : indice hors base, non entier ou texte refusé", not Trade.setOffer(Config, t, 1, dA, { 7 }, 0, cA, 6, NOW) and not Trade.setOffer(Config, t, 1, dA, { 1.5 }, 0, cA, 6, NOW) and not Trade.setOffer(Config, t, 1, dA, { "1" }, 0, cA, 6, NOW))
		check("Offre : pet Exclusif refusé même glissé dans la liste", not Trade.setOffer(Config, t, 1, dA, { 1, 4 }, 0, cA, 6, NOW))
		local okC, codeC = Trade.setOffer(Config, t, 1, dA, { 1 }, TC.maxCoins + 1, cA, 6, NOW)
		check("Offre : pièces au-delà du plafond refusées", not okC and codeC == "coins")
		check("Offre : pièces au-delà du solde refusées ; pièces négatives ou décimales refusées", not Trade.setOffer(Config, t, 2, dB, { 1 }, 51, cB, 6, NOW) and not Trade.setOffer(Config, t, 2, dB, { 1 }, -1, cB, 6, NOW) and not Trade.setOffer(Config, t, 2, dB, { 1 }, 1.5, cB, 6, NOW))
		check("Offres refusées : rien n'a changé (version 1)", t.ver == 1 and #t.side[1].items == 0)
		check("Offre valide côté A (pet + 200 pièces)", Trade.setOffer(Config, t, 1, dA, { 2 }, 200, cA, 6, NOW) and t.ver == 2 and t.side[1].coins == 200)
		check("Offre valide côté B (œuf)", Trade.setOffer(Config, t, 2, dB, { 1 }, 0, cB, 6, NOW + 1) and t.ver == 3)
		local okW, codeW, leftW = Trade.confirm(t, 1, 3, NOW + 2)
		check("Confirmation trop tôt (délai anti « bait and switch ») refusée avec le temps restant", not okW and codeW == "wait" and leftW == 3)
		check("Confirmation d'une version périmée refusée", select(2, Trade.confirm(t, 1, 2, NOW + 10)) == "stale")
		local okA, _, bothA = Trade.confirm(t, 1, 3, NOW + 5)
		check("Confirmation de A après le délai : acceptée, pas encore les deux", okA and not bothA and t.side[1].ok)
		local _, same = Trade.setOffer(Config, t, 2, dB, { 1 }, 0, cB, 6, NOW + 6)
		check("Renvoyer la MÊME offre ne change rien (confirmation de A conservée)", same == "same" and t.side[1].ok and t.ver == 3)
		check("B modifie son offre : nouvelle version, confirmation de A ANNULÉE", Trade.setOffer(Config, t, 2, dB, { 1, 2 }, 0, cB, 6, NOW + 7) and t.ver == 4 and not t.side[1].ok and not t.side[2].ok)
		check("A doit attendre de nouveau le délai après la modification", select(2, Trade.confirm(t, 1, 4, NOW + 8)) == "wait")
		Trade.confirm(t, 1, 4, NOW + 11)
		local okB2, _, both = Trade.confirm(t, 2, 4, NOW + 11)
		check("Double confirmation : les deux côtés prêts", okB2 and both)
		check("Retirer sa confirmation", Trade.unconfirm(t, 2, NOW + 11) and not t.side[2].ok)
		Trade.confirm(t, 2, 4, NOW + 12)
		-- plan + application
		local refA2, refB1 = dA.slots[2], dB.slots[1]
		local plan = Trade.plan(Config, t, dA, dB, 6, 6, cA, cB)
		check("Plan : objets donnés et places d'arrivée calculées AVANT toute écriture", plan ~= nil and #plan.give[1] == 1 and #plan.give[2] == 2 and #plan.put[1] == 2 and #plan.put[2] == 1)
		check("Plan : aucune écriture (profils intacts)", dA.slots[2] == refA2 and dB.slots[1] == refB1 and dA.coins == 1000)
		local res = Trade.apply(Config, plan, dA, dB, NOW + 12)
		local gotEgg, gotPet = false, false
		for i = 1, 4 do
			local sl = dA.slots[i]
			if sl and sl.k == "e" and sl.t == 3 then
				gotEgg = sl ~= refB1
			end
			sl = dB.slots[i]
			if sl and sl.k == "p" and sl.p == T.sp3 then
				gotPet = sl ~= refA2 and sl.x == 10
			end
		end
		check("Application : A reçoit l'œuf, B reçoit le pet (XP gardée), copies NEUVES (aucune référence partagée)", gotEgg and gotPet)
		check("Application : pièces déplacées exactement (A -200, B +200)", dA.coins == 800 and dB.coins == 250)
		local nA, nB = 0, 0
		for i = 1, 6 do
			if dA.slots[i] then
				nA = nA + 1
			end
			if dB.slots[i] then
				nB = nB + 1
			end
		end
		check("Application : 6 objets avant, 6 objets après (rien de créé, rien de perdu)", nA + nB == 6 and #res.got[1] == 2 and #res.got[2] == 1)
		check("Résumé texte de ce qui est reçu", Trade.summary(Config, res.got[2], 200):find("200 pièces", 1, true) ~= nil)
	end

	---------------------------------------------------------------- A3. Revalidation, place, objets changés
	do
		local dA = prof({ pet(T.sp1), pet(T.sp1), pet(T.sp1), pet(T.sp1) }, 0)
		local dB = prof({ egg(2, NOW + 600), egg(2, NOW + 600), pet(T.sp1) }, 0)
		local c = { team = {}, equip = {}, now = NOW, paidOk = true }
		local t = Trade.new("t2", 1, 2, NOW)
		Trade.setOffer(Config, t, 1, dA, { 1 }, 0, c, 4, NOW)
		Trade.setOffer(Config, t, 2, dB, { 1, 2, 3 }, 0, c, 4, NOW)
		Trade.confirm(t, 1, t.ver, NOW + 5)
		Trade.confirm(t, 2, t.ver, NOW + 5)
		local plan, why = Trade.plan(Config, t, dA, dB, 4, 4, c, c)
		check("Plan : base pleine (4 places, 1 libérée, 3 à recevoir) : refusé « space », rien n'est écrit", plan == nil and why == "space" and dA.slots[1].k == "p")
		local t2 = Trade.new("t3", 1, 2, NOW)
		Trade.setOffer(Config, t2, 1, dA, { 2 }, 0, c, 4, NOW)
		Trade.setOffer(Config, t2, 2, dB, { 3 }, 0, c, 4, NOW)
		Trade.confirm(t2, 1, t2.ver, NOW + 5)
		Trade.confirm(t2, 2, t2.ver, NOW + 5)
		dA.slots[2] = pet(T.sp1) -- même contenu, AUTRE table (vendu puis rééclos, volé puis remplacé...)
		check("Plan : emplacement remplacé par une autre table identique : refusé « changed »", select(2, Trade.plan(Config, t2, dA, dB, 4, 4, c, c)) == "changed")
		check("Revalidation : l'objet remplacé est retiré de l'offre, nouvelle version, confirmations annulées", Trade.revalidate(Config, t2, dA, dB, c, c, NOW + 6) and #t2.side[1].items == 0 and not t2.side[2].ok)
		local t3 = Trade.new("t4", 1, 2, NOW)
		Trade.setOffer(Config, t3, 2, dB, { 3 }, 0, c, 4, NOW)
		dB.slots[3].x = 999 -- modifié EN PLACE (XP gagnée)
		check("Revalidation : contenu modifié en place (empreinte) retiré", Trade.revalidate(Config, t3, dA, dB, c, c, NOW) and #t3.side[2].items == 0)
		check("Revalidation : rien de changé = faux, version intacte", not Trade.revalidate(Config, t3, dA, dB, c, c, NOW) and t3.ver == 3)
		local t4 = Trade.new("t5", 1, 2, NOW)
		check("Plan sans confirmation des deux : refusé", select(2, Trade.plan(Config, t4, dA, dB, 4, 4, c, c)) == "changed")
		check("Confirmer un échange vide : refusé « empty »", select(2, Trade.confirm(t4, 1, 1, NOW + 9)) == "empty")
		local dC = prof({ pet(T.sp1) }, 100)
		local t5 = Trade.new("t6", 1, 2, NOW)
		Trade.setOffer(Config, t5, 1, dC, { 1 }, 100, c, 4, NOW)
		dC.coins = 40
		check("Revalidation : pièces devenues insuffisantes remises à 0", Trade.revalidate(Config, t5, dC, dB, c, c, NOW) and t5.side[1].coins == 0)
	end

	---------------------------------------------------------------- A4. Profil, contrôles, anti-rafale, textes
	do
		local st = Trade.sanitize({ day = "x", n = -3, last = 0 / 0 })
		check("sanitize : champ corrompu -> neuf ; idempotent", st.day == 0 and st.n == 0 and st.last == 0 and Trade.sanitize(Trade.sanitize({ day = 5, n = 2, last = 9 })).n == 2 and Trade.sanitize(nil).n == 0)
		Trade.markDone(st, NOW)
		Trade.markDone(st, NOW + 10)
		check("markDone : 2 échanges aujourd'hui, compteur remis à 0 le lendemain", Trade.todayCount(st, NOW + 20) == 2 and Trade.todayCount(st, NOW + 86400) == 0)
		local base = { uid = 1, accountAge = 30, playMinutes = 60, policy = true, st = Trade.sanitize(nil) }
		local function with(t)
			local c = {}
			for k, v in pairs(base) do
				c[k] = v
			end
			for k, v in pairs(t) do
				c[k] = v
			end
			return c
		end
		check("personCheck : tout bon -> nil", Trade.personCheck(base, NOW) == nil)
		check("personCheck : compte trop récent", Trade.personCheck(with({ accountAge = 2 }), NOW) == "age")
		check("personCheck : temps de jeu insuffisant", Trade.personCheck(with({ playMinutes = 3 }), NOW) == "play")
		check("personCheck : PolicyService inconnu -> attente ; refusé -> fermé", Trade.personCheck((function() local w = with({}) w.policy = nil return w end)(), NOW) == "pending" and Trade.personCheck(with({ policy = false }), NOW) == "policy")
		check("personCheck : occupé (combat, vol, éclosion)", Trade.personCheck(with({ busy = "combat" }), NOW) == "busy")
		check("personCheck : limite du jour", Trade.personCheck(with({ st = { day = math.floor(NOW / 86400), n = TC.dailyMax, last = 0 } }), NOW) == "daily")
		local cd, left = Trade.personCheck(with({ st = { day = 0, n = 0, last = NOW - 5 } }), NOW)
		check("personCheck : délai entre deux échanges (temps restant)", cd == "cooldown" and left == TC.cooldown - 5)
		check("pairCheck : soi-même refusé", Trade.pairCheck(base, base, 1, NOW) == "self")
		check("pairCheck : l'autre trop récent -> otherAge", Trade.pairCheck(base, with({ uid = 2, accountAge = 1 }), 1, NOW) == "otherAge")
		check("pairCheck : trop loin", Trade.pairCheck(base, with({ uid = 2 }), TC.range + 1, NOW) == "far")
		check("pairCheck : sauvegarde active d'un côté seulement -> refusé", Trade.pairCheck(base, with({ uid = 2, noSave = true }), 1, NOW) == "save")
		check("pairCheck : tout bon -> nil", Trade.pairCheck(base, with({ uid = 2 }), 3, NOW) == nil)
		local b = {}
		local n = 0
		for _ = 1, 40 do
			if Trade.take(b, 10) then
				n = n + 1
			end
		end
		check("Anti-rafale : " .. TC.bucket.cap .. " messages d'avance puis refus", n == TC.bucket.cap)
		check("Anti-rafale : le seau se remplit avec le temps (" .. TC.bucket.rate .. " par seconde)", Trade.take(b, 11) and Trade.take(b, 11) and Trade.take(b, 11) and not Trade.take(b, 11))
		check("Textes : nombre inséré, aucun %d qui traîne", Trade.message("daily", 10):find("10", 1, true) ~= nil and not Trade.message("daily"):find("%", 1, true) and Trade.message("nimporte") == Trade.MSG.cancel)
		check("Titre d'un œuf garanti et d'un pet", Trade.itemTitle(Config, { k = "e", t = 3, fx = T.sp3 }):find("garanti", 1, true) ~= nil and Trade.itemTitle(Config, { k = "p", p = T.sp1, s = 2, m = 1 }) == Config.PETS[T.sp1].name)
		local lbl, on = Trade.confirmLabel({ me = { items = { 1 }, ok = false }, them = { items = {}, ok = false }, wait = 4 }, 1)
		local lbl2, on2 = Trade.confirmLabel({ me = { items = { 1 }, ok = false }, them = { items = {}, ok = false }, wait = 4 }, 4.2)
		check("Bouton Confirmer : bloqué pendant le délai (compte à rebours), actif ensuite", not on and lbl:find("3 s", 1, true) ~= nil and on2 and lbl2 == "Confirmer")
		check("Aucun emoji de créature dans les textes du module", (function()
			for _, m in pairs(Trade.MSG) do
				if m:find("🐣", 1, true) or m:find("🐾", 1, true) or m:find("🦁", 1, true) then
					return false
				end
			end
			return true
		end)())
	end

	---------------------------------------------------------------- B. Bout en bout (vrai Main + TradeSys + Data)
	suite("Lot 21 B : échanges de bout en bout (vrai Main.server.lua, TradeSys, Data.lua ; 2 joueurs-robots)")
	T.RT = newRuntime({ fs = fs, luau = luau, placeId = Config.Game.Places.game })
	if not T.RT then
		return
	end
	local RT = T.RT
	RT.policy = { IsPaidItemTradingAllowed = true, ArePaidRandomItemsRestricted = false }
	local main = RT.buildTree("roblox/src", false)
	local Shared = RT.services.ReplicatedStorage:FindFirstChild("Shared")
	RT.task.spawn(function()
		RT.runScript(main)
	end)
	RT.step(1)
	local cfg = RT.require(Shared:FindFirstChild("Config"))
	local hooks = RT.require(RT.services.ServerScriptService:FindFirstChild("Builder")).lot7Hooks
	local RAction = RT.services.ReplicatedStorage:FindFirstChild("Remotes"):FindFirstChild("Action")
	local RTrade = RT.services.ReplicatedStorage:FindFirstChild("Remotes"):FindFirstChild("Trade")
	local function errs()
		return #RT.errors == 0 and "" or (" : " .. tostring(RT.errors[1]))
	end
	check("Démarrage sans erreur, RemoteEvent « Trade » créé" .. errs(), #RT.errors == 0 and RTrade ~= nil)
	local function act(p, a, arg, gap)
		RT.now = RT.now + (gap or 1.1)
		RT.fire(RAction, "OnServerEvent", p, a, arg)
		RT.step(0.2)
	end
	local function tr(p, arg, gap)
		act(p, "trade", arg, gap)
	end
	local function lastTrade(p, kind, from)
		for i = #RT.fired, from or 1, -1 do
			local f = RT.fired[i]
			if f[1] == "Trade" and f[2] == p and type(f[3]) == "table" and (kind == nil or f[3].k == kind) then
				return f[3].view or f[3]
			end
		end
		return nil
	end
	local function notified(p, frag, from)
		for i = #RT.fired, from or 1, -1 do
			local f = RT.fired[i]
			if f[1] == "Notify" and f[2] == p and type(f[3]) == "string" and f[3]:find(frag, 1, true) then
				return true
			end
		end
		return false
	end
	local function count(d)
		local n = 0
		for i = 1, cfg.SLOTS_MAX do
			if d.slots[i] then
				n = n + 1
			end
		end
		return n
	end
	local function setup(p, slots)
		local s = hooks.session(p)
		local d = s.data
		d.played, d.wg, d.hatched, d.coins = 99999, true, 10, 5000
		d.equip, d.battle.team = {}, {}
		for i = 1, cfg.SLOTS_MAX do
			d.slots[i] = slots[i] or false
		end
		s.graceUntil = 0
		return s
	end
	local function place(p, x, z)
		local r = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if r then
			rawget(r, "__props").Position = RT.vec(x, 5, z)
		end
	end
	local OT = function(sec)
		return 1700000000 + math.floor(RT.now) + sec
	end

	T.pA = RT.addPlayer("RobotA", 21001, { from = "hub", partyId = "T21", size = 3, late = false })
	T.pB = RT.addPlayer("RobotB", 21002, { from = "hub", partyId = "T21", size = 3, late = false })
	RT.step(3)
	T.sA = setup(T.pA, { pet(T.sp1), pet(T.sp3), egg(2, OT(5000)), pet(T.sp9) })
	T.sB = setup(T.pB, { egg(3, OT(5000)), pet(T.sp1) })
	place(T.pA, 0, 40)
	place(T.pB, 6, 40)
	check("Deux joueurs-robots en jeu, profils préparés" .. errs(), T.sA ~= nil and T.sB ~= nil and #RT.errors == 0)

	-- liste des joueurs proches
	T.f0 = #RT.fired + 1
	tr(T.pA, { op = "near" })
	T.near = lastTrade(T.pA, "near", T.f0)
	check("« near » : B listé, échange possible, compteur du jour 0 / " .. TC.dailyMax, T.near ~= nil and #T.near.list == 1 and T.near.list[1].u == 21002 and T.near.list[1].ok == true and T.near.today == 0)

	-- demande refusée puis acceptée
	T.f0 = #RT.fired + 1
	tr(T.pA, { op = "request", u = 21002 })
	T.inv = lastTrade(T.pB, "invite", T.f0)
	check("Demande : B reçoit l'invitation (nom de A, durée)", T.inv ~= nil and T.inv.u == 21001 and T.inv.name == "RobotA" and T.inv.ttl == TC.inviteTtl)
	tr(T.pB, { op = "decline", u = 21001 })
	check("Refus : A est prévenu", notified(T.pA, "refusé", T.f0))
	T.f0 = #RT.fired + 1
	tr(T.pA, { op = "request", u = 21002 }, 7)
	check("Redemander juste après un refus : bloqué (délai par cible)", lastTrade(T.pB, "invite", T.f0) == nil and notified(T.pA, "patiente", T.f0))
	RT.step(TC.targetCooldown)
	T.f0 = #RT.fired + 1
	tr(T.pA, { op = "request", u = 21002 })
	tr(T.pB, { op = "accept", u = 21001 })
	T.vA, T.vB = lastTrade(T.pA, "view", T.f0), lastTrade(T.pB, "view", T.f0)
	check("Acceptation : fenêtre ouverte des deux côtés (version 1, noms croisés)", T.vA ~= nil and T.vB ~= nil and T.vA.ver == 1 and T.vA.them.name == "RobotB" and T.vB.them.name == "RobotA")
	check("Vue : inventaire de A avec le pet Exclusif GRISÉ (« tier »)", (function()
		for _, row in ipairs(T.vA and T.vA.inv or {}) do
			if row.i == 4 then
				return row.ok == false and row.why == "tier"
			end
		end
		return false
	end)())
	T.f0 = #RT.fired + 1
	tr(T.pB, { op = "request", u = 21001 })
	check("Pendant un échange : nouvelle demande refusée", notified(T.pB, "déjà", T.f0))

	-- offres
	T.f0 = #RT.fired + 1
	tr(T.pA, { op = "offer", items = { 2, 4 }, coins = 0 })
	check("Offre contenant le pet Exclusif : refusée en entier (message), rien d'ajouté", notified(T.pA, "ne peut pas", T.f0) and (lastTrade(T.pA, "view", T.f0) or {}).ver == 1)
	tr(T.pA, { op = "offer", items = { 2 }, coins = 300 })
	tr(T.pB, { op = "offer", items = { 1 }, coins = 0 })
	T.vA = lastTrade(T.pA, "view")
	check("Offres valides : A voit son pet + 300 pièces et l'œuf de B", T.vA.me.items[1].k == "p" and T.vA.me.coins == 300 and T.vA.them.items[1].k == "e" and T.vA.them.items[1].t == 3)
	T.ver = T.vA.ver
	T.f0 = #RT.fired + 1
	tr(T.pA, { op = "confirm", v = T.ver }, 0.5)
	check("Confirmer aussitôt : refusé (délai anti « bait and switch »)", notified(T.pA, "confirmation possible", T.f0) and not lastTrade(T.pA, "view").me.ok)
	RT.step(TC.confirmDelay)
	tr(T.pA, { op = "confirm", v = T.ver })
	check("Après le délai : A confirmé", lastTrade(T.pA, "view").me.ok == true and lastTrade(T.pB, "view").them.ok == true)
	-- B modifie pendant que A attend
	tr(T.pB, { op = "offer", items = { 1 }, coins = 20 })
	T.vA = lastTrade(T.pA, "view")
	check("B modifie son offre pendant l'attente : confirmation de A ANNULÉE, nouvelle version", T.vA.me.ok == false and T.vA.ver > T.ver and T.vA.them.coins == 20)
	T.f0 = #RT.fired + 1
	tr(T.pA, { op = "confirm", v = T.ver })
	check("Confirmer l'ANCIENNE version : refusé (« l'offre a changé »)", notified(T.pA, "changé", T.f0) and not lastTrade(T.pA, "view").me.ok)
	-- A vend l'objet proposé pendant l'échange (bait and switch par la vente)
	T.ver = lastTrade(T.pA, "view").ver
	act(T.pA, "sell", 2)
	RT.step(1.2) -- tick de TradeSys
	T.vA = lastTrade(T.pA, "view")
	check("A vend le pet proposé : retiré de l'offre par le serveur, nouvelle version, B prévenu", #T.vA.me.items == 0 and T.vA.ver > T.ver and notified(T.pB, "Une offre a changé"))
	-- nouvelle offre puis double confirmation
	tr(T.pA, { op = "offer", items = { 1 }, coins = 300 })
	RT.step(TC.confirmDelay + 0.5)
	T.ver = lastTrade(T.pA, "view").ver
	T.refA1, T.refB1 = T.sA.data.slots[1], T.sB.data.slots[1]
	T.sA.data.coins, T.sB.data.coins = 5000, 5000
	T.coinsA, T.coinsB = 5000, 5000
	T.totalBefore = count(T.sA.data) + count(T.sB.data)
	tr(T.pA, { op = "confirm", v = T.ver })
	T.f0 = #RT.fired + 1
	tr(T.pB, { op = "confirm", v = T.ver })
	RT.step(1)
	T.doneA, T.doneB = lastTrade(T.pA, "done", T.f0), lastTrade(T.pB, "done", T.f0)
	check("Double confirmation : échange conclu des deux côtés" .. errs(), T.doneA ~= nil and T.doneB ~= nil)
	T.gotA, T.gotB = nil, nil
	for i = 1, cfg.SLOTS_MAX do
		local a, b = T.sA.data.slots[i], T.sB.data.slots[i]
		if a and a.k == "e" and a.t == 3 then
			T.gotA = a
		end
		if b and b.k == "p" and b.p == T.sp1 and b ~= T.sB.data.slots[2] then
			T.gotB = b
		end
	end
	check("A a l'œuf de B, B a le pet de A (posés dans les emplacements libérés, le plus petit d'abord)", T.gotA ~= nil and T.gotB ~= nil and T.sA.data.slots[1] == T.gotA and T.sB.data.slots[1] == T.gotB)
	check("Copies neuves : aucune table partagée entre les deux profils", T.gotA ~= T.refB1 and T.gotB ~= T.refA1)
	check("Pièces : A -300 +20, B +300 -20 ; nombre total d'objets inchangé", math.abs(T.sA.data.coins - (T.coinsA - 280)) <= hooks.income(T.sA) * 4 + 1 and math.abs(T.sB.data.coins - (T.coinsB + 280)) <= hooks.income(T.sB) * 4 + 1 and count(T.sA.data) + count(T.sB.data) == T.totalBefore)
	check("Compteurs du jour : 1 échange chacun", Trade.todayCount(T.sA.data.trade, 1700000000 + RT.now) == 1 and Trade.todayCount(T.sB.data.trade, 1700000000 + RT.now) == 1)
	T.ds = RT.dataStores["ChipeOeufs_v1"]
	T.recA, T.recB = T.ds and T.ds.data.P_21001, T.ds and T.ds.data.P_21002
	check("Double sauvegarde : les DEUX profils écrits avec l'échange (DataStore)", T.recA ~= nil and T.recB ~= nil and type(T.recA.v.slots[1]) == "table" and T.recA.v.slots[1].k == "e" and T.recB.v.slots[1].k == "p" and T.recA.v.trade.n == 1 and T.recB.v.trade.n == 1)
	RT.step(1)
	T.log = RT.dataStores["TradeLog_v1"]
	T.logList = T.log and T.log.data["D" .. math.floor((1700000000 + RT.now) / 86400)]
	check("Journal d'audit TradeLog_v1 : entrée « ok » avec les deux joueurs et les empreintes", type(T.logList) == "table" and (function()
		for _, e in ipairs(T.logList) do
			if e.r == "ok" and e.a == 21001 and e.b == 21002 and #e.ga == 1 and #e.gb == 1 and e.ca == 300 and e.cb == 20 then
				return true
			end
		end
		return false
	end)())
	-- duplication impossible : rejouer la confirmation, réoffrir
	T.f0 = #RT.fired + 1
	T.totalBefore = count(T.sA.data) + count(T.sB.data)
	tr(T.pA, { op = "confirm", v = T.ver })
	tr(T.pB, { op = "confirm", v = T.ver })
	tr(T.pA, { op = "offer", items = { 3 }, coins = 0 })
	check("Rejouer confirm / offer après l'échange : aucun effet (aucun « done », rien de créé)", lastTrade(T.pA, "done", T.f0) == nil and count(T.sA.data) + count(T.sB.data) == T.totalBefore)
	-- délai entre deux échanges
	T.f0 = #RT.fired + 1
	tr(T.pA, { op = "request", u = 21002 }, 7)
	check("Nouvel échange tout de suite : refusé (délai de " .. TC.cooldown .. " s)", lastTrade(T.pB, "invite", T.f0) == nil and notified(T.pA, "Patiente", T.f0))
	RT.step(TC.cooldown)

	-- déconnexion en cours d'échange
	T.f0 = #RT.fired + 1
	tr(T.pA, { op = "request", u = 21002 }, 7)
	tr(T.pB, { op = "accept", u = 21001 })
	tr(T.pA, { op = "offer", items = { 3 }, coins = 0 })
	tr(T.pB, { op = "offer", items = { 2 }, coins = 0 })
	RT.step(TC.confirmDelay + 0.5)
	T.ver = lastTrade(T.pA, "view").ver
	tr(T.pA, { op = "confirm", v = T.ver })
	T.snapA3, T.snapB2 = T.sA.data.slots[3], T.sB.data.slots[2]
	RT.removePlayer(T.pB)
	RT.step(3)
	check("Déconnexion de B en cours : A reçoit « closed », rien n'a bougé chez A", lastTrade(T.pA, "closed", T.f0) ~= nil and T.sA.data.slots[3] == T.snapA3)
	T.recB = T.ds.data.P_21002
	check("Déconnexion : profil de B sauvegardé SANS l'échange (son pet est toujours là)", T.recB ~= nil and type(T.recB.v.slots[2]) == "table" and T.recB.v.slots[2].k == "p" and T.recB.v.trade.n == 1)
	T.f0 = #RT.fired + 1
	tr(T.pA, { op = "confirm", v = T.ver })
	check("Confirmer après le départ de B : aucun effet", lastTrade(T.pA, "done", T.f0) == nil and T.sA.data.slots[3] == T.snapA3)

	-- retour de B ; plafonds et conditions
	T.pB = RT.addPlayer("RobotB", 21002, { from = "hub", partyId = "T21", size = 3, late = false })
	RT.step(3)
	T.sB = hooks.session(T.pB)
	T.sB.data.played, T.sB.data.wg = 99999, true
	place(T.pA, 0, 40)
	place(T.pB, 6, 40)
	T.sB.battle = { deadline = math.huge } -- combat factice (le minuteur de tour ne le touche pas)
	T.f0 = #RT.fired + 1
	tr(T.pA, { op = "request", u = 21002 }, 7)
	check("B en combat : demande refusée (« occupé »)", lastTrade(T.pB, "invite", T.f0) == nil and notified(T.pA, "occupé", T.f0))
	T.sB.battle = nil
	rawget(T.pB, "__props").AccountAge = 2
	T.f0 = #RT.fired + 1
	tr(T.pA, { op = "request", u = 21002 }, 7)
	check("Compte de B trop récent : demande refusée", lastTrade(T.pB, "invite", T.f0) == nil and notified(T.pA, "compte trop récent", T.f0))
	rawget(T.pB, "__props").AccountAge = 365
	place(T.pB, 200, 40)
	T.f0 = #RT.fired + 1
	tr(T.pA, { op = "request", u = 21002 }, 7)
	check("B trop loin : demande refusée", lastTrade(T.pB, "invite", T.f0) == nil and notified(T.pA, "Approche-toi", T.f0))
	place(T.pB, 6, 40)
	-- PolicyService fermé pour un 3e joueur
	RT.policy = { IsPaidItemTradingAllowed = false, ArePaidRandomItemsRestricted = true }
	T.pC = RT.addPlayer("RobotC", 21003, { from = "hub", partyId = "T21", size = 3, late = false })
	RT.step(3)
	setup(T.pC, { pet(T.sp1) })
	place(T.pC, 3, 44)
	T.f0 = #RT.fired + 1
	tr(T.pA, { op = "request", u = 21003 }, 7)
	check("PolicyService : échanges fermés pour C -> demande refusée", lastTrade(T.pC, "invite", T.f0) == nil and notified(T.pA, "pas disponibles pour ce joueur", T.f0))
	-- limite par jour
	T.sA.data.trade = { day = math.floor((1700000000 + RT.now) / 86400), n = TC.dailyMax, last = 0 }
	T.f0 = #RT.fired + 1
	tr(T.pA, { op = "request", u = 21002 }, 7)
	check("Limite par jour atteinte : demande refusée", lastTrade(T.pB, "invite", T.f0) == nil and notified(T.pA, "Limite atteinte", T.f0))
	T.sA.data.trade = { day = 0, n = 0, last = 0 }
	-- équipe de combat et éloignement en cours
	T.sA.data.slots[2] = pet(T.sp1)
	T.sA.data.battle.team = { 2 }
	T.f0 = #RT.fired + 1
	tr(T.pA, { op = "request", u = 21002 }, 7)
	tr(T.pB, { op = "accept", u = 21001 })
	tr(T.pA, { op = "offer", items = { 2 }, coins = 0 })
	check("Pet de l'équipe de combat : offre refusée", notified(T.pA, "ne peut pas", T.f0) and #lastTrade(T.pA, "view").me.items == 0)
	place(T.pB, 200, 40)
	RT.step(1.5)
	check("Joueurs éloignés pendant l'échange : annulé automatiquement", lastTrade(T.pA, "closed", T.f0) ~= nil and lastTrade(T.pB, "closed", T.f0) ~= nil)
	place(T.pB, 6, 40)

	-- audit 2 (B5) : sauvegarde après l'échange en panne -> entrée DISTINCTE { id, u, r = "saveFail" } dans le journal TradeLog_v1
	T.sA.data.battle.team = {}
	RT.step(TC.cooldown + 1)
	T.f0 = #RT.fired + 1
	tr(T.pA, { op = "request", u = 21002 }, 7)
	tr(T.pB, { op = "accept", u = 21001 })
	tr(T.pA, { op = "offer", items = { 2 }, coins = 0 })
	tr(T.pB, { op = "offer", items = {}, coins = 5 })
	RT.step(TC.confirmDelay + 0.5)
	T.ver = (lastTrade(T.pA, "view") or {}).ver
	RT.dataStoreFail, RT.dataStoreFailOnly = "panne simulée (audit 2 B5)", "ChipeOeufs_v1"
	T.f0 = #RT.fired + 1
	tr(T.pA, { op = "confirm", v = T.ver })
	tr(T.pB, { op = "confirm", v = T.ver })
	RT.step(30)
	RT.dataStoreFail, RT.dataStoreFailOnly = nil, nil
	RT.step(22)
	T.doneS = lastTrade(T.pA, "done", T.f0)
	T.logList = T.log and T.log.data["D" .. math.floor((1700000000 + RT.now) / 86400)]
	check("Sauvegarde en panne après un échange conclu : entrée « saveFail » distincte au journal d'audit" .. errs(), T.doneS ~= nil and type(T.logList) == "table" and (function()
		local okId
		for _, e in ipairs(T.logList) do
			if e.r == "ok" and e.a == 21001 and e.b == 21002 then
				okId = e.id
			end
		end
		for _, e in ipairs(T.logList) do
			if e.r == "saveFail" and e.id == okId and (e.u == 21001 or e.u == 21002) then
				return true
			end
		end
		return false
	end)())

	-- anti-rafale
	T.f0 = #RT.fired + 1
	for _ = 1, 30 do
		RT.now = RT.now + 0.09 -- au-dessus de l'anti-rafale global de Main (0,08 s), sous celui des échanges
		RT.fire(RAction, "OnServerEvent", T.pA, "trade", { op = "near" })
	end
	RT.step(0.2)
	T.nearCount = 0
	for i = T.f0, #RT.fired do
		local f = RT.fired[i]
		if f[1] == "Trade" and f[2] == T.pA and type(f[3]) == "table" and f[3].k == "near" then
			T.nearCount = T.nearCount + 1
		end
	end
	check("Anti-rafale : 30 demandes en 3 s -> une partie seulement traitée, message « Doucement »", T.nearCount < 30 and T.nearCount >= TC.bucket.cap and notified(T.pA, "Doucement", T.f0))
	-- arguments malformés
	T.e0 = #RT.errors
	for _, bad in ipairs({ "x", 5, { op = 5 }, { op = "offer", items = "a" }, { op = "offer", items = { 1 }, coins = "9e9" }, { op = "request", u = "21002" }, { op = "accept" }, { op = "confirm", v = {} }, { op = "nope" } }) do
		tr(T.pA, bad, 0.5)
	end
	check("Arguments malformés : aucune erreur serveur" .. errs(), #RT.errors == T.e0)
	check("Aucune erreur sur tout le parcours" .. errs(), #RT.errors == 0)
end
