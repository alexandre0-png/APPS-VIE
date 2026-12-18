--!nocheck
-- HABITATS P3 (Jeu-2-Rodeo-IMPL-HABITATS-P3.md, plan P3 de Jeu-2-Rodeo-RECHERCHE-HABITATS-NIVEAUX.md) :
--  1. jeton d'amelioration gratuit (niveaux 2 et 4 de chaque ile) : attribution, plafond niveau 4, une utilisation,
--     ile du jeton, annulation exacte, sauvegarde (anciennes sauvegardes, fusion monotone), action serveur pure, puis
--     serveur reel (faux runtime) : remote ZooAction « useToken », cadence, verrou de session, ecriture puis confirmation
--     avec annulation si l'ecriture echoue ;
--  2. decor exclusif de fin d'ile (niveau 5) : un par ile, livre une seule fois, ancien profil rattrape a la connexion,
--     visible sur le pont (DeckDecor) ;
--  3. stades visuels d'enclos (niveaux 1, 4, 7, 9) : budgets, centre libre, hors zone des animaux, modeles approuves
--     conformes au manifeste, repli procedural, BoatFactory (faux serveur) : pose, idempotence, mise a jour incrementale.
-- La mise en page (bandeau des jetons, bouton « Utiliser un jeton ») est auditee sur 6 tailles d'ecran dans
-- tests/menusinterieur.luau (360x640, 390x844, 844x390, 768x1024, 1920x1080, console).
-- RENDU JAMAIS VU : aucun modele n'est charge ici ; lisibilite et placement reels a verifier dans Studio.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local W = "../src/ReplicatedStorage/WildRush/"
local ZooState = require(W .. "ZooState")
local ZooSave = require(W .. "ZooSave")
local ZooActions = require(W .. "ZooActions")
local ZooData = require(W .. "ZooData")
local ZooDeck = require(W .. "ZooDeck")
local ZooHerd = require(W .. "ZooHerd")
local ZooUIModel = require(W .. "ZooUIModel")
local Habitats = require(W .. "Habitats")
local LevelRewards = require(W .. "LevelRewards")
local DeckDecor = require(W .. "DeckDecor")
local Islands = require(W .. "Islands")
local Assets = require(W .. "Assets")
local FakeServer = require("./lib/fakeserver")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local T0 = 1700000000
local function zoo(levels)
	local s = ZooState.new(T0)
	for id, lv in pairs(levels or {}) do
		Habitats.unlock(s, id)
		s.habitats[id].level = lv
	end
	return s
end
local function claimed(spec)
	local data = { LevelClaimed = {} }
	for island, levels in pairs(spec) do
		data.LevelClaimed[island] = {}
		for _, lv in ipairs(levels) do
			data.LevelClaimed[island][tostring(lv)] = true
		end
	end
	return data
end

-- 1. JETON : ATTRIBUTION -----------------------------------------------------------------------------------------------
do
	local okLevels = true
	for _, island in ipairs(Islands.Order) do
		for lv = 1, 5 do
			local r = LevelRewards.reward(island, lv)
			okLevels = okLevels
				and r ~= nil
				and r.Token == (lv == 2 or lv == 4)
				and r.Decor == (lv == 5 and ("IslandDone_" .. island) or nil)
				and r.Coins == math.floor(LevelRewards.BASE_COINS[lv] * LevelRewards.islandMult(island) + 1e-6)
		end
	end
	check("recompense de niveau : jeton aux niveaux 2 et 4, decor au niveau 5, pieces inchangees (5 iles)", okLevels)
	local g = LevelRewards.zooGrants(claimed({ Savanna = { 1, 2, 3, 4, 5 }, Jungle = { 1, 2 } }))
	local keys = {}
	for _, t in ipairs(g.Tokens) do
		table.insert(keys, t.Island .. "@" .. t.Level)
	end
	check(
		"zooGrants : Savane 2 et 4, Jungle 2 ; decor de la Savane seulement",
		table.concat(keys, ",") == "Savanna@2,Savanna@4,Jungle@2"
			and #g.Decors == 1
			and g.Decors[1] == "IslandDone_Savanna"
	)
	check(
		"zooGrants : profil sans drapeau = rien",
		#LevelRewards.zooGrants({}).Tokens == 0 and #LevelRewards.zooGrants(nil).Decors == 0
	)
	-- niveaux migres (valides sans versement) : comptent aussi (rattrapage)
	local mig = claimed({ Jungle = { 1, 2, 3, 4 } })
	mig.LevelMigrated = { Jungle = { ["2"] = true, ["4"] = true } }
	check("zooGrants : niveaux migres rattrapes (2 jetons)", #LevelRewards.zooGrants(mig).Tokens == 2)

	local s = zoo({ Buffalo = 1 })
	check("nouveau zoo : 0 jeton", s.UpgradeTokens == 0 and #ZooState.tokenKeys(s) == 0)
	check("grantToken Savane 2 : livre", ZooState.grantToken(s, "Savanna", 2) == true and s.UpgradeTokens == 1)
	check(
		"grantToken Savane 2 deux fois : jamais deux jetons",
		ZooState.grantToken(s, "Savanna", 2) == false and s.UpgradeTokens == 1
	)
	check(
		"grantToken niveau 3 / 5 : refuse",
		ZooState.grantToken(s, "Savanna", 3) == false and ZooState.grantToken(s, "Savanna", 5) == false
	)
	check(
		"grantToken ile inconnue / en sommeil : refuse",
		ZooState.grantToken(s, "Desert", 2) == false and ZooState.grantToken(s, "Atlantide", 4) == false
	)
	check("grantToken etat absurde : sans erreur", ZooState.grantToken(nil, "Savanna", 2) == false)
	check(
		"cle de jeton hostile : refusee",
		ZooState.parseTokenKey("Savanna@2x") == nil
			and ZooState.parseTokenKey(string.rep("a", 40) .. "@2") == nil
			and ZooState.parseTokenKey(42) == nil
	)
end

-- 2. JETON : UTILISATION -----------------------------------------------------------------------------------------------
do
	local s = zoo({ Buffalo = 1, Zebra = 3, Elephant = 4, Gorilla = 1 })
	ZooState.grantToken(s, "Savanna", 2)
	ZooState.grantToken(s, "Savanna", 4)
	ZooState.grantToken(s, "Jungle", 2)
	check("3 jetons disponibles", s.UpgradeTokens == 3)
	local r = ZooState.useToken(s, "Buffalo")
	check("jeton : Buffle 1 -> 2, aucun cout", r.ok and r.level == 2 and s.habitats.Buffalo.level == 2)
	check(
		"jeton consomme : celui de la Savane (Savanna@2)",
		r.receipt.key == "Savanna@2" and s.tokenUsed["Savanna@2"] == true and s.UpgradeTokens == 2
	)
	check(
		"habitat au niveau 4 : refuse (plafond)",
		not ZooState.useToken(s, "Elephant").ok and ZooState.useToken(s, "Elephant").reason == "token_max_level"
	)
	local z = ZooState.useToken(s, "Zebra")
	check("habitat 3 -> 4 : accepte (jusqu'au niveau 4)", z.ok and s.habitats.Zebra.level == 4)
	check(
		"Zebre au niveau 4 : un autre jeton ne le monte jamais au niveau 5",
		ZooState.canUseToken(s, "Zebra") == false
	)
	check(
		"plus de jeton de la Savane : Buffle refuse (no_token)",
		ZooState.useToken(s, "Buffalo").reason == "no_token" and s.habitats.Buffalo.level == 2
	)
	check(
		"le jeton de la Jungle reste pour la Jungle",
		ZooState.tokenKeys(s, "Jungle")[1] == "Jungle@2" and #ZooState.tokenKeys(s, "Savanna") == 0
	)
	check(
		"jeton de la Jungle : Gorille 1 -> 2",
		ZooState.useToken(s, "Gorilla").ok and s.habitats.Gorilla.level == 2 and s.UpgradeTokens == 0
	)
	check(
		"espece inconnue / habitat verrouille : refuse",
		ZooState.useToken(s, "Licorne").reason == "unknown_species" and ZooState.useToken(s, "Lion").reason == "locked"
	)
	-- un jeton reutilise apres usage : impossible (meme cle)
	ZooState.grantToken(s, "Savanna", 2)
	check("cle deja utilisee : relivrer ne rend rien", s.UpgradeTokens == 0)
	-- jamais au-dela du niveau 4 avec n'importe quelle suite
	local big = zoo({ Buffalo = 1 })
	for _, island in ipairs(Islands.Order) do
		ZooState.grantToken(big, island, 2)
		ZooState.grantToken(big, island, 4)
	end
	for _ = 1, 10 do
		ZooState.useToken(big, "Buffalo")
	end
	check(
		"10 jetons sur un habitat : plafonne au niveau 4 (2 jetons de la Savane utilises)",
		big.habitats.Buffalo.level == 3 and big.UpgradeTokens == 8
	)
	-- annulation exacte
	local u = zoo({ Buffalo = 2 })
	ZooState.grantToken(u, "Savanna", 4)
	local before = ZooSave.serialize(u)
	local res = ZooState.useToken(u, "Buffalo")
	ZooState.undoToken(u, res.receipt)
	local after = ZooSave.serialize(u)
	check(
		"annulation : jeton rendu, niveau d'avant, etat identique",
		u.habitats.Buffalo.level == 2
			and u.UpgradeTokens == 1
			and serde.encode("json", before) == serde.encode("json", after)
	)
	check("annulation sans recu : sans effet", ZooState.undoToken(u, nil) == false and u.UpgradeTokens == 1)
	-- niveau change entre-temps (achat apres le jeton) : le niveau n'est pas ramene sous l'achat
	local r2 = ZooState.useToken(u, "Buffalo")
	u.habitats.Buffalo.level += 1
	ZooState.undoToken(u, r2.receipt)
	check(
		"annulation apres un autre changement : niveau garde, jeton rendu",
		u.habitats.Buffalo.level == 4 and u.UpgradeTokens == 1
	)
end

-- 3. ACTION SERVEUR PURE (ZooActions) ----------------------------------------------------------------------------------
do
	local s = zoo({ Buffalo = 1 })
	ZooState.grantToken(s, "Savanna", 2)
	local ctx = { coins = 500, now = T0 + 10, rng = ZooState.rng(1) }
	local r = ZooActions.handle(
		s,
		{ action = "useToken", species = "Buffalo", level = 9, key = "Jungle@4", cost = -1e9 },
		ctx
	)
	check(
		"useToken : niveau +1, solde inchange, champs du client ignores",
		r.ok and r.level == 2 and r.coins == 500 and r.cost == 0 and s.habitats.Buffalo.level == 2
	)
	check("useToken : recu d'annulation pour le serveur", type(r.receipt) == "table" and r.receipt.key == "Savanna@2")
	local again = ZooActions.handle(s, { action = "useToken", species = "Buffalo" }, ctx)
	check("useToken deux fois : refuse (no_token)", not again.ok and again.reason == "no_token" and again.coins == 500)
	local s2 = zoo({ Buffalo = 1 })
	ZooState.grantToken(s2, "Savanna", 2)
	local bad = ZooActions.handle(s2, { action = "useToken", species = "Buffalo" }, { coins = 0, now = nil })
	check(
		"horloge serveur invalide : refuse, jeton intact",
		not bad.ok and bad.reason == "bad_time" and s2.UpgradeTokens == 1 and s2.habitats.Buffalo.level == 1
	)
	check("useToken liste des actions connues", table.find(ZooActions.Known, "useToken") ~= nil)
	local v = ZooActions.view(s2, { now = T0 })
	check(
		"vue : Tokens.Total = 1, Savane = 1, plafond 4",
		v.Tokens.Total == 1 and v.Tokens.ByIsland.Savanna == 1 and v.Tokens.MaxLevel == 4
	)
	check("vue : Buffle utilisable (TokenOk)", v.Habitats.Buffalo.TokenOk == true)
	local d = ZooUIModel.habitatDetail(v, "Buffalo", 0)
	check(
		"modele : bouton « Utiliser un jeton (niveau 2) »",
		d.TokenOk == true and d.TokenText == "Utiliser un jeton (niveau 2)"
	)
	check(
		"modele : bandeau « 1 jeton d'amélioration (jusqu'au niveau 4) »",
		ZooUIModel.tokenBand(v).Text == "1 jeton d’amélioration (jusqu’au niveau 4)"
	)
	check(
		"modele : sans jeton, ni bandeau ni bouton",
		ZooUIModel.tokenBand(ZooActions.view(zoo({ Buffalo = 1 }), { now = T0 })) == nil
			and not ZooUIModel.habitatDetail(ZooActions.view(zoo({ Buffalo = 1 }), { now = T0 }), "Buffalo", 0).TokenOk
	)
	local v4 = ZooActions.view(
		(function()
			local x = zoo({ Buffalo = 4 })
			ZooState.grantToken(x, "Savanna", 2)
			return x
		end)(),
		{ now = T0 }
	)
	check(
		"modele : habitat au niveau 4 => pas de bouton",
		v4.Habitats.Buffalo.TokenOk == false and not ZooUIModel.habitatDetail(v4, "Buffalo", 0).TokenOk
	)
	check(
		"message : jeton utilise",
		ZooUIModel.resultText({ Ok = true, Action = "useToken", Level = 3 })
			== "Jeton utilisé : habitat au niveau 3 !"
	)
	check(
		"message : refus lisibles",
		ZooUIModel.resultText({ Ok = false, Reason = "token_max_level" }):find("niveau 4", 1, true) ~= nil
			and ZooUIModel.resultText({ Ok = false, Reason = "no_token" }):find("jeton", 1, true) ~= nil
	)
end

-- 4. SAUVEGARDE ----------------------------------------------------------------------------------------------------------
do
	local s = zoo({ Buffalo = 1 })
	ZooState.grantToken(s, "Savanna", 2)
	ZooState.grantToken(s, "Savanna", 4)
	ZooState.useToken(s, "Buffalo")
	local raw = ZooSave.serialize(s)
	local back, status = ZooSave.deserialize(raw, T0 + 5)
	check(
		"aller-retour : 1 jeton disponible, 1 utilise, statut courant",
		status == "current" and back.UpgradeTokens == 1 and back.tokenUsed["Savanna@2"] == true
	)
	local old = ZooSave.serialize(zoo({ Buffalo = 3 }))
	old.tokenGrants, old.tokenUsed, old.UpgradeTokens = nil, nil, nil
	local oldState, oldStatus = ZooSave.deserialize(old, T0)
	check(
		"ancienne sauvegarde sans jeton : chargee, 0 jeton, niveau garde",
		oldStatus == "current" and oldState.UpgradeTokens == 0 and oldState.habitats.Buffalo.level == 3
	)
	local hostile = ZooSave.serialize(zoo({ Buffalo = 1 }))
	hostile.UpgradeTokens = 99
	hostile.tokenGrants =
		{ ["Savanna@2"] = true, ["Savanna@3"] = true, ["Mars@2"] = true, [5] = true, ["Jungle@4"] = "oui" }
	local hs = ZooSave.deserialize(hostile, T0)
	check(
		"sauvegarde modifiee : compteur recalcule (99 ignore), cles invalides retirees",
		hs.UpgradeTokens == 1 and hs.tokenGrants["Savanna@3"] == nil and hs.tokenGrants["Mars@2"] == nil
	)
	-- fusion : une ecriture en retard ne rend jamais un jeton depense ; un jeton livre n'est jamais perdu
	local stale = zoo({ Buffalo = 1 })
	ZooState.grantToken(stale, "Savanna", 2)
	local staleRaw = ZooSave.serialize(stale) -- stocke : 1 jeton disponible
	local mine = zoo({ Buffalo = 1 })
	ZooState.grantToken(mine, "Savanna", 2)
	ZooState.useToken(mine, "Buffalo") -- session : jeton depense
	local merged = ZooSave.deserialize(ZooSave.merge(mine, staleRaw, T0 + 9), T0 + 9)
	check(
		"fusion : jeton depense jamais rendu (0 disponible, niveau 2)",
		merged.UpgradeTokens == 0 and merged.habitats.Buffalo.level == 2
	)
	local newer = zoo({ Buffalo = 1 })
	ZooState.grantToken(newer, "Jungle", 4)
	local m2 = ZooSave.deserialize(ZooSave.merge(zoo({ Buffalo = 1 }), ZooSave.serialize(newer), T0 + 9), T0 + 9)
	check("fusion : jeton livre ailleurs garde (union)", m2.UpgradeTokens == 1 and m2.tokenGrants["Jungle@4"] == true)
	-- decor de fin d'ile : drapeau (bonusGrants) garde par la fusion, jamais deux exemplaires
	local d1 = zoo({ Buffalo = 1 })
	ZooState.grantBonus(d1, "IslandDone_Savanna")
	local d2 = zoo({ Buffalo = 1 })
	local m3 = ZooSave.deserialize(ZooSave.merge(d2, ZooSave.serialize(d1), T0 + 9), T0 + 9)
	check(
		"fusion : decor de fin d'ile garde, drapeau garde",
		m3.inventory.deco_island_savanna == 1 and m3.bonusGrants.IslandDone_Savanna == true
	)
	check(
		"fusion : relivrer apres fusion = rien",
		ZooState.grantBonus(m3, "IslandDone_Savanna") == false and m3.inventory.deco_island_savanna == 1
	)
end

-- 5. DECOR DE FIN D'ILE (donnees, pont) --------------------------------------------------------------------------------
do
	local okData = true
	local ids = {}
	for _, island in ipairs(Islands.Order) do
		local key = LevelRewards.islandDecorKey(island)
		local id = ZooData.BonusDecor[key]
		local d = id and ZooData.DecorationById[id]
		okData = okData and d ~= nil and d.Exclusive == key and d.Price == 0 and d.Attract == 0 and not d.Robux
		okData = okData and DeckDecor.Map[id] ~= nil and DeckDecor.eligible(id)
		if id then
			table.insert(ids, id)
		end
	end
	check("5 decors de fin d'ile : exclusifs, gratuits, cosmetiques, montrables sur le pont", okData and #ids == 5)
	local distinct = {}
	for _, id in ipairs(ids) do
		local e = DeckDecor.Map[id]
		distinct[e.G .. "/" .. e.K] = true
	end
	local n = 0
	for _ in pairs(distinct) do
		n += 1
	end
	check("un modele approuve different par ile", n == 5)
	-- tous les exclusifs possedes : tous visibles sur le pont (4 grandes places + petites)
	local s = zoo({ Buffalo = 1 })
	for key in pairs(ZooData.BonusDecor) do
		ZooState.grantBonus(s, key)
	end
	local plan, used = DeckDecor.plan(s, 3)
	local shown = {}
	for _, it in ipairs(plan) do
		shown[it.Id] = true
	end
	local all = true
	for _, id in pairs(ZooData.BonusDecor) do
		all = all and shown[id] == true
	end
	check(
		"pont : les 7 decors exclusifs visibles ensemble, budget tenu (" .. used .. ")",
		all and used <= ZooDeck.DeckDecorBudget
	)
	-- livraison unique
	local s2 = zoo({ Buffalo = 1 })
	check(
		"livraison du decor de la Jungle",
		ZooState.grantBonus(s2, "IslandDone_Jungle") and s2.inventory.deco_island_jungle == 1
	)
	check(
		"deuxieme livraison : rien",
		not ZooState.grantBonus(s2, "IslandDone_Jungle") and s2.inventory.deco_island_jungle == 1
	)
	local back = ZooSave.deserialize(ZooSave.serialize(s2), T0)
	check(
		"apres rechargement : toujours un seul, drapeau garde",
		back.inventory.deco_island_jungle == 1 and not ZooState.grantBonus(back, "IslandDone_Jungle")
	)
end

-- 6. SERVEUR REEL (faux runtime) : livraison, remote useToken, cadence, verrou, echec d'ecriture -------------------------
do
	local w = FakeServer.new({ zooPaused = false })
	local DataService = w.module("Services/DataService")
	local ZooService = w.module("Services/ZooService")
	local Progress = w.module("Services/Progress")
	local p = w.join(9811, "Jeton")
	w.advance(3)
	local data = DataService.data(p)
	local state = ZooService.get(p)
	check("serveur : profil et zoo prets", data ~= nil and state ~= nil and ZooService.isReady(p))
	if data and state then
		Habitats.unlock(state, "Buffalo")
		state.habitats.Buffalo.level = 1
		data.LevelClaimed = data.LevelClaimed or {}
		data.LevelClaimed.Savanna = data.LevelClaimed.Savanna or {}
		data.LevelClaimed.Savanna["1"] = true
		data.LevelClaimed.Savanna["2"] = true
		Progress.checkLevels(p)
		check(
			"serveur : niveau 2 valide => 1 jeton au zoo",
			state.UpgradeTokens == 1 and state.tokenGrants["Savanna@2"] == true
		)
		Progress.checkLevels(p)
		check("serveur : verification repetee => toujours 1 jeton", state.UpgradeTokens == 1)
		-- verrou de session non confirme : rien n'est consomme
		local real = DataService.canCredit
		DataService.canCredit = function()
			return false
		end
		w.advance(1.2)
		w.fire(w.Remotes.ZooAction, p, { action = "useToken", species = "Buffalo" })
		w.advance(0.3)
		local res = w.events(p, "ZooResult")
		local last = res[#res] and res[#res][3]
		check(
			"serveur : verrou de session => gel (credits_paused), jeton et niveau intacts",
			last
				and last.Action == "useToken"
				and last.Reason == "credits_paused"
				and state.UpgradeTokens == 1
				and state.habitats.Buffalo.level == 1
		)
		-- livraison gelee aussi
		data.LevelClaimed.Savanna["3"] = true
		data.LevelClaimed.Savanna["4"] = true
		Progress.checkLevels(p)
		check("serveur : jeton du niveau 4 pas livre pendant le gel", state.UpgradeTokens == 1)
		DataService.canCredit = real
		Progress.checkLevels(p)
		check("serveur : reprise du verrou => jeton du niveau 4 livre", state.UpgradeTokens == 2)
		-- utilisation acceptee, puis cadence
		w.advance(1.2)
		w.fire(w.Remotes.ZooAction, p, { action = "useToken", species = "Buffalo", level = 9 })
		w.advance(0.2)
		w.fire(w.Remotes.ZooAction, p, { action = "useToken", species = "Buffalo" })
		w.advance(0.5)
		res = w.events(p, "ZooResult")
		local okOne, busy = nil, nil
		for _, e in ipairs(res) do
			if e[3].Action == "useToken" and e[3].Ok then
				okOne = e[3]
			elseif e[3].Action == "useToken" and e[3].Reason == "busy" then
				busy = e[3]
			end
		end
		check(
			"serveur : jeton utilise (niveau 2, pas 9)",
			okOne ~= nil and okOne.Level == 2 and state.habitats.Buffalo.level == 2
		)
		check(
			"serveur : deuxieme demande trop rapide => refusee (busy), un seul jeton consomme",
			busy ~= nil and state.UpgradeTokens == 1
		)
		local key = "Zoo_" .. p.UserId
		local stored
		for _, t in pairs(w.dsData) do
			if t[key] then
				stored = t[key]
			end
		end
		check(
			"serveur : jeton consomme ECRIT dans la sauvegarde du zoo",
			stored ~= nil and stored.tokenUsed and stored.tokenUsed["Savanna@2"] == true
		)
		-- echec d'ecriture : annulation exacte
		w.advance(1.2)
		w.setDsFail(true)
		w.fire(w.Remotes.ZooAction, p, { action = "useToken", species = "Buffalo" })
		w.advance(40)
		w.setDsFail(false)
		res = w.events(p, "ZooResult")
		last = res[#res] and res[#res][3]
		check(
			"serveur : ecriture en echec => save_failed, jeton rendu, niveau d'avant",
			last and last.Reason == "save_failed" and state.UpgradeTokens == 1 and state.habitats.Buffalo.level == 2
		)
		-- habitat au niveau 4 : refus serveur
		state.habitats.Buffalo.level = 4
		w.advance(1.2)
		w.fire(w.Remotes.ZooAction, p, { action = "useToken", species = "Buffalo" })
		w.advance(0.5)
		res = w.events(p, "ZooResult")
		last = res[#res] and res[#res][3]
		check(
			"serveur : habitat au niveau 4 => refuse, jeton garde",
			last and last.Reason == "token_max_level" and state.habitats.Buffalo.level == 4 and state.UpgradeTokens == 1
		)
		-- decor du niveau 5 : une seule livraison
		data.LevelClaimed.Savanna["5"] = true
		Progress.checkLevels(p)
		Progress.checkLevels(p)
		check(
			"serveur : decor de la Savane livre une fois",
			state.inventory.deco_island_savanna == 1 and state.bonusGrants.IslandDone_Savanna == true
		)
	end
	check("serveur : aucune erreur de thread", w.threadErrors() == 0)
end

-- 6b. ANCIEN PROFIL : niveau 5 deja valide avant la mise a jour => decor livre a la connexion suivante, une seule fois ---
do
	local w = FakeServer.new({ zooPaused = false })
	local DataService = w.module("Services/DataService")
	local ZooService = w.module("Services/ZooService")
	local p = w.join(9812, "Ancien")
	w.advance(3)
	local data = DataService.data(p)
	if data then
		-- profil d'avant P3 : niveaux deja valides, zoo sans decor ni jeton (ecrit tel quel)
		data.LevelClaimed = { Savanna = { ["1"] = true, ["2"] = true, ["3"] = true, ["4"] = true, ["5"] = true } }
		DataService.markDirty(p)
		local st = ZooService.get(p)
		st.inventory.deco_island_savanna = nil
		st.bonusGrants = {}
		st.tokenGrants, st.tokenUsed = {}, {}
		ZooState.refreshTokens(st)
		w.leave(p)
		w.advance(5)
		local p2 = w.join(9812, "Ancien")
		w.advance(4)
		local st2 = ZooService.get(p2)
		check(
			"ancien profil : decor de fin d'ile livre a la connexion",
			st2 ~= nil and st2.inventory.deco_island_savanna == 1
		)
		check("ancien profil : jetons des niveaux 2 et 4 rattrapes", st2 ~= nil and st2.UpgradeTokens == 2)
		w.leave(p2)
		w.advance(5)
		local p3 = w.join(9812, "Ancien")
		w.advance(4)
		local st3 = ZooService.get(p3)
		check(
			"connexion suivante : toujours un seul decor, 2 jetons",
			st3 ~= nil and st3.inventory.deco_island_savanna == 1 and st3.UpgradeTokens == 2
		)
	else
		check("ancien profil : profil charge", false)
	end
	check("ancien profil : aucune erreur de thread", w.threadErrors() == 0)
end

-- 7. STADES VISUELS D'ENCLOS (pur) -------------------------------------------------------------------------------------
local ids = serde.decode("json", fs.readFile("art/out/decor/ids_decor.json"))
local manifest = serde.decode("json", fs.readFile("art/out/decor/manifest_decor.json"))
local pens = serde.decode("json", fs.readFile("art/out/decor/manifest_pens.json"))
local byId = {}
for name, r in pairs(ids) do
	if r.moderation == "Approved" and r.assetId then
		byId[tonumber(r.assetId)] = name
	end
end
local function rectsOverlap(a, b, m)
	return math.abs(a.x - b.x) < a.hx + b.hx + (m or 0) and math.abs(a.z - b.z) < a.hz + b.hz + (m or 0)
end
do
	local want = { 0, 1, 1, 1, 2, 2, 2, 3, 3, 4 }
	local okStage = true
	for lv = 0, 9 do
		okStage = okStage and ZooDeck.penStage(lv) == want[lv + 1]
	end
	check(
		"stades : 0 sans animal ; 1 (niv. 1-3), 2 (4-6), 3 (7-8), 4 (9)",
		okStage and ZooDeck.penStage(12) == 4 and ZooDeck.penStage(0 / 0) == 0
	)
	check("stade 1 : rien d'ajoute", #ZooDeck.penStagePlan(2, true, 1.3) == 0 and ZooDeck.stageParts(3) == 0)
	-- modeles approuves conformes au manifeste, emprise reelle <= emprise declaree, repli <= pieces et dans l'emprise
	local okModels, okFallback = true, true
	for st = 2, 4 do
		for _, it in ipairs(ZooDeck.StageItems[st]) do
			if it.G then
				local id = Assets[it.G] and Assets[it.G][it.K]
				local m = id and byId[id] and manifest[byId[id]]
				local sx, sy = m and (m.max[1] - m.min[1]), m and (m.max[2] - m.min[2])
				local k = m and it.T / m.height
				okModels = okModels
					and m ~= nil
					and m.parts == it.Parts
					and sx * k / 2 <= it.Half[1] + 1e-6
					and sy * k / 2 <= it.Half[2] + 1e-6
				if not okModels then
					print("  modele de stade non conforme : " .. tostring(it.G) .. "." .. tostring(it.K))
				end
			end
			local fb = ZooDeck.stageFallback({ x = 0, z = 0, y = 0, T = it.T, Half = it.Half, Sh = it.Sh })
			local box = { math.huge, math.huge, -math.huge, -math.huge }
			for _, sp in ipairs(fb) do
				box[1], box[2] = math.min(box[1], sp.P[1] - sp.S[1] / 2), math.min(box[2], sp.P[3] - sp.S[3] / 2)
				box[3], box[4] = math.max(box[3], sp.P[1] + sp.S[1] / 2), math.max(box[4], sp.P[3] + sp.S[3] / 2)
			end
			okFallback = okFallback
				and #fb >= 1
				and #fb <= it.Parts
				and box[1] >= -it.Half[1] - 1e-6
				and box[3] <= it.Half[1] + 1e-6
				and box[2] >= -it.Half[2] - 1e-6
				and box[4] <= it.Half[2] + 1e-6
		end
	end
	check("stades : modeles approuves (Props / Decor), pieces et emprise = manifeste", okModels)
	check("stades : repli procedural dans l'emprise, jamais plus de pieces que le modele", okFallback)
	-- budgets : diorama le plus lourd de son apparence + panneau + stade <= PenBudget ; procedural (sans foin ni fanion) + stade
	local maxByTier = { 0, 0, 0 }
	for name, v in pairs(pens) do
		local tier = tonumber(string.match(name, "^pen_%a+_(%d)$"))
		if tier then
			maxByTier[tier] = math.max(maxByTier[tier], v.parts)
		end
	end
	local okBudget, worst = true, 0
	for lv = 1, 9 do
		local entry = { Zone = "Savanna", Species = "Buffalo", Captured = true, Level = lv }
		local sign = #ZooDeck.penArtPlan(entry)
		local art = maxByTier[Assets.penTier(lv)] + sign + ZooDeck.stageParts(lv)
		local proc = #ZooDeck.penPlan(entry, true) + ZooDeck.stageParts(lv)
		worst = math.max(worst, art, proc)
		okBudget = okBudget
			and art <= ZooDeck.PenBudget
			and proc <= ZooDeck.PenBudget
			and ZooDeck.stageParts(lv) <= ZooDeck.StageBudget[ZooDeck.penStage(lv)]
	end
	check(
		"budget : chaque niveau (diorama ou procedural) + stade <= PenBudget 38 (pire " .. worst .. ")",
		okBudget and ZooDeck.PenBudget == 38
	)
	check(
		"budget total inchange : partBudget(24) = " .. ZooDeck.partBudget(24) .. " <= 1200",
		ZooDeck.partBudget(24) <= 1200
	)
	check(
		"penPlan(entry, true) : ni foin, rocher, buisson, ni fanion ; penPlan(entry) inchange",
		(function()
			local e = { Zone = "Jungle", Species = "Tiger", Captured = true, Level = 9 }
			local staged, plain = {}, {}
			for _, sp in ipairs(ZooDeck.penPlan(e, true)) do
				staged[sp.N] = true
			end
			for _, sp in ipairs(ZooDeck.penPlan(e)) do
				plain[sp.N] = true
			end
			return not staged.Hay
				and not staged.Flag
				and not staged.Bush
				and staged.ShelterWall
				and plain.Hay
				and plain.Flag
		end)()
	)
	-- placement : dans la cloture, hors du centre libre, hors de la zone des animaux, sans chevauchement (echelle +-3 %)
	local okPlace, why = true, ""
	for _, f in ipairs({ 0.97, 1, 1.03 }) do
		local scale = ZooDeck.PenSize / ZooDeck.PenArt.Span * f
		for lv = 4, 9 do
			local items = ZooDeck.penStagePlan(lv, true, scale)
			local region = ZooDeck.penArtRegion(scale, lv)
			local fence = ZooDeck.PenArt.Fence * scale
			local free = ZooDeck.PenArt.Free * scale
			for i, it in ipairs(items) do
				local r = { x = it.x, z = it.z, hx = it.Half[1], hz = it.Half[2] }
				local inFence = math.abs(it.x) + r.hx <= fence and math.abs(it.z) + r.hz <= fence
				local dx = math.max(math.abs(it.x) - r.hx, 0)
				local dz = math.max(math.abs(it.z) - r.hz, 0)
				local outFree = math.sqrt(dx * dx + dz * dz) >= free
				local outRegion = not rectsOverlap(r, { x = region.cx, z = region.cz, hx = region.hx, hz = region.hz })
				local onFloor = math.abs(it.y - ZooDeck.PenArt.Top * scale) < 1e-9
				if not (inFence and outFree and outRegion and onFloor and it.z < 0) then
					okPlace, why = false, string.format("diorama niv.%d %s", lv, it.N)
				end
				for j = i + 1, #items do
					if
						rectsOverlap(
							r,
							{ x = items[j].x, z = items[j].z, hx = items[j].Half[1], hz = items[j].Half[2] },
							0.1
						)
					then
						okPlace, why = false, "chevauchement " .. it.N
					end
				end
			end
		end
	end
	for lv = 4, 9 do
		local items = ZooDeck.penStagePlan(lv, false)
		local region = ZooDeck.wanderRect(lv, 0)
		-- elements du plan procedural a eviter : abri, mare, troncs et feuillages des arbres
		local obstacles = {}
		for _, sp in
			ipairs(ZooDeck.penPlan({ Zone = "Savanna", Species = "Buffalo", Captured = true, Level = lv }, true))
		do
			if sp.N:find("Shelter") or sp.N == "Trunk" or sp.N == "Leaves" or sp.N == "PondRim" then
				table.insert(obstacles, { x = sp.P[1], z = sp.P[3], hx = sp.S[1] / 2, hz = sp.S[3] / 2, N = sp.N })
			end
		end
		for _, it in ipairs(items) do
			local r = { x = it.x, z = it.z, hx = it.Half[1], hz = it.Half[2] }
			local H = ZooDeck.PenHalf - 0.2
			if math.abs(it.x) + r.hx > H or math.abs(it.z) + r.hz > H then
				okPlace, why = false, "procedural hors cloture " .. it.N
			end
			if rectsOverlap(r, { x = region.cx, z = region.cz, hx = region.hx, hz = region.hz }) then
				okPlace, why = false, "procedural dans la zone de l'animal " .. it.N
			end
			local dx, dz = math.max(math.abs(it.x) - r.hx, 0), math.max(math.abs(it.z) - r.hz, 0)
			if math.sqrt(dx * dx + dz * dz) < ZooDeck.PenArt.Free * ZooDeck.PenSize / ZooDeck.PenArt.Span then
				okPlace, why = false, "procedural dans le centre libre " .. it.N
			end
			for _, o in ipairs(obstacles) do
				-- les feuillages sont en hauteur (>= 3 studs) : seuls les elements plus hauts qu'eux comptent
				if (o.N ~= "Leaves" or it.T + 0.6 > 3) and rectsOverlap(r, o, 0.05) then
					okPlace, why = false, "procedural sur " .. o.N .. " : " .. it.N
				end
			end
		end
	end
	check(
		"placement : dans la cloture, hors centre libre (r 2,6 m) et zone des animaux, sans chevauchement ("
			.. why
			.. ")",
		okPlace
	)
	-- zone des animaux du diorama : la bande arriere est retiree des le stade 2 ; les cellules du troupeau l'evitent
	local scale = ZooDeck.PenSize / ZooDeck.PenArt.Span
	local full, cut = ZooDeck.penArtRegion(scale, 3), ZooDeck.penArtRegion(scale, 9)
	check(
		"zone des animaux : complete aux stades 0-1, bande arriere retiree des le stade 2",
		full.cz == 0
			and cut.hz < full.hz
			and cut.cz > 0
			and math.abs((cut.cz - cut.hz) - (full.cz - full.hz) - ZooDeck.StageBand) < 1e-9
	)
	local okHerd = true
	for k = 1, 6 do
		local plan = ZooHerd.layout(k, 1.2, cut)
		for _, cell in ipairs(plan.Cells) do
			for _, it in ipairs(ZooDeck.penStagePlan(9, true, scale)) do
				-- corps : cellule entiere (centre +- promenade + rayon reduit)
				local body =
					{ x = cell.x, z = cell.z, hx = cell.hx + 1.2 * plan.Scale, hz = cell.hz + 1.2 * plan.Scale }
				if rectsOverlap(body, { x = it.x, z = it.z, hx = it.Half[1], hz = it.Half[2] }) then
					okHerd = false
				end
			end
		end
	end
	check("troupeau (1 a 6 animaux) : aucun corps sur un element de stade", okHerd)
end

-- 8. STADES : BOATFACTORY (faux serveur) -------------------------------------------------------------------------------
local function newWorld(available)
	local w = FakeServer.new()
	local AssetLoader = w.module("Services/AssetLoader")
	local BoatFactory = w.module("Services/BoatFactory")
	local Inst = w.Instance
	local known = {}
	for _, set in pairs(Assets.PenBiome) do
		for _, id in ipairs(set) do
			known[id] = true
		end
	end
	for st = 2, 4 do
		for _, it in ipairs(ZooDeck.StageItems[st]) do
			if it.G then
				known[Assets[it.G][it.K]] = true
			end
		end
	end
	AssetLoader.clone = function(id)
		if not available or not known[id] then
			return nil
		end
		local m = Inst.new("Model")
		local p = Inst.new("Part")
		p.Name = "Corps"
		p.Size = roblox.Vector3.new(1, 1, 1)
		p.CFrame = roblox.CFrame.new(0, 0.5, 0)
		p.CanCollide, p.CanQuery, p.CanTouch = true, true, true
		p.Parent = m
		m:SetAttribute("FakeId", id)
		local pivot = roblox.CFrame.new(0, 0, 0)
		rawset(m, "PivotTo", function(self, cf)
			for _, d in ipairs(self:GetDescendants()) do
				if d:IsA("BasePart") then
					d.CFrame = cf * (pivot:Inverse() * d.CFrame)
				end
			end
			pivot = cf
		end)
		rawset(m, "GetPivot", function()
			return pivot
		end)
		return m
	end
	AssetLoader.guard = function(model, family, opts)
		if not model then
			return nil, { Reason = "absent" }
		end
		local p = model:GetChildren()[1]
		local t = opts and opts.Target or 1
		p.Size = family == "Structure" and roblox.Vector3.new(t, t * 0.4, t * 0.98)
			or roblox.Vector3.new(t * 0.3, t, t * 0.1)
		p.CFrame = roblox.CFrame.new(0, p.Size.Y / 2, 0)
		return model, { Reason = "ok" }
	end
	BoatFactory.scaleAnimal = function()
		return true
	end
	return BoatFactory
end
local function pensOf(boat)
	local out = {}
	for _, c in ipairs(boat:GetChildren()) do
		if c.Name == "Pen" then
			out[c:GetAttribute("Slot")] = c
		end
	end
	return out
end
local function stagesIn(pen)
	local n, folder = 0, nil
	for _, c in ipairs(pen:GetChildren()) do
		if c.Name == "Stage" then
			n += 1
			folder = c
		end
	end
	return n, folder
end
local function recount(boat)
	local n = 0
	local scene = {
		BoatHull = true,
		LaunchCannon = true,
		Sky = true,
		Pen = true,
		DeckProps = true,
		Backdrop = true,
		DeckDecor = true,
	}
	for _, child in ipairs(boat:GetChildren()) do
		if scene[child.Name] then
			for _, d in ipairs(child:GetDescendants()) do
				if d:IsA("BasePart") then
					n += 1
				end
			end
		end
	end
	return n
end
local function ghost(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and (d.CanCollide or d.CanQuery or d.CanTouch) then
			return false
		end
	end
	return true
end
local origin = roblox.Vector3.new(0, 160, 0)
local function entries(lvBuffalo, lvZebra)
	return {
		{ Zone = "Savanna", Species = "Buffalo", Captured = true, Level = lvBuffalo },
		{ Zone = "Savanna", Species = "Zebra", Captured = true, Level = lvZebra },
		{ Zone = "Savanna", Species = "Lion", Captured = false, Level = 0 },
	}
end
do
	local BoatFactory = newWorld(true)
	local boat = BoatFactory.build(origin, 2, entries(5, 9))
	local pens = pensOf(boat)
	local nB, stB = stagesIn(pens[1])
	local nZ, stZ = stagesIn(pens[2])
	check(
		"diorama niv. 5 : stade 2 (pancarte + 2 touffes)",
		pens[1]:GetAttribute("PenSource") == "blender"
			and nB == 1
			and stB:GetAttribute("Stage") == 2
			and #stB:GetChildren() == 3
	)
	check(
		"diorama niv. 9 : stade 4 (lanterne + fleurs)",
		nZ == 1
			and stZ:GetAttribute("Stage") == 4
			and stZ:FindFirstChild("StageLantern") ~= nil
			and stZ:FindFirstChild("StageFlowers") ~= nil
	)
	check(
		"stade : modeles approuves poses (pancarte, lanterne), fleurs procedurales",
		stB:FindFirstChild("StageSign"):GetAttribute("Source") == "blender"
			and stZ:FindFirstChild("StageFlowers"):GetAttribute("Source") == "procedural"
	)
	check("parcelle ??? : aucun stade", stagesIn(pens[3]) == 0)
	check("stades : decor pur (ni collision, ni requete, ni contact)", ghost(stB) and ghost(stZ))
	check(
		"PartCount = pieces reelles (stades compris) <= budget",
		boat:GetAttribute("PartCount") == recount(boat)
			and boat:GetAttribute("PartCount") <= boat:GetAttribute("PartBudget")
	)
	local okPen = true
	for _, pen in pairs(pens) do
		local n = 0
		for _, d in ipairs(pen:GetDescendants()) do
			if d:IsA("BasePart") then
				n += 1
			end
		end
		okPen = okPen and n <= ZooDeck.PenBudget
	end
	check("chaque enclos (diorama factice + panneau + stade) <= PenBudget", okPen)
	-- position reelle : dans la cloture arriere, sur le sol du diorama
	local okPos = true
	local cx, cz = ZooDeck.penCenter(2)
	local scale = pens[2]:GetAttribute("PenScale")
	for _, d in ipairs(stZ:GetDescendants()) do
		if d:IsA("BasePart") then
			local rz = d.Position.Z - (origin.Z + cz)
			okPos = okPos and rz < -ZooDeck.PenArt.Free * scale and math.abs(rz) <= ZooDeck.PenArt.Fence * scale + 0.2
		end
	end
	check("stade pose dans la bande arriere du diorama (hors centre libre)", okPos and scale ~= nil)
	-- idempotence : meme plan => meme stade
	local boat2 = BoatFactory.build(origin, 2, entries(5, 9))
	check(
		"reconstruction idempotente : memes stades, memes pieces",
		boat2:GetAttribute("PartCount") == boat:GetAttribute("PartCount")
			and select(2, stagesIn(pensOf(boat2)[2])):GetAttribute("Stage") == 4
	)
	-- mise a jour incrementale
	check(
		"sync sans changement : true, rien de refait",
		BoatFactory.syncPenLevels(boat, { Entries = entries(5, 9) }) == true
			and select(2, stagesIn(pensOf(boat)[2])) == stZ
	)
	check(
		"niv. 5 -> 6 (meme apparence) : sur place",
		BoatFactory.syncPenLevels(boat, { Entries = entries(6, 9) }) == true
			and pens[1]:GetAttribute("Level") == 6
			and select(2, stagesIn(pens[1])) == stB
	)
	local label = pens[1]:FindFirstChild("PenLabel")
	check(
		"panneau mis a jour (Nv.6)",
		label ~= nil and label:FindFirstChildOfClass("TextLabel").Text:find("Niv. 6", 1, true) ~= nil
	)
	local beforeCount = boat:GetAttribute("PartCount")
	check(
		"niv. 6 -> 7 (apparence du diorama changee) : reconstruction demandee, rien modifie",
		BoatFactory.syncPenLevels(boat, { Entries = entries(7, 9) }) == false
			and pens[1]:GetAttribute("Level") == 6
			and boat:GetAttribute("PartCount") == beforeCount
	)
	local boat8 = BoatFactory.build(origin, 2, entries(8, 9))
	local p8 = pensOf(boat8)[1]
	check(
		"niv. 8 : stade 3 (jeune arbre + rocher)",
		select(2, stagesIn(p8)):GetAttribute("Stage") == 3
			and select(2, stagesIn(p8)):FindFirstChild("StageTree") ~= nil
	)
	check(
		"niv. 8 -> 9 : sur place, stade 4",
		BoatFactory.syncPenLevels(boat8, { Entries = entries(9, 9) }) == true
			and select(2, stagesIn(p8)):GetAttribute("Stage") == 4
	)
	check(
		"niv. 8 -> 9 : un seul « Stage » (ancien detruit), PartCount ajuste",
		stagesIn(p8) == 1 and boat8:GetAttribute("PartCount") == recount(boat8)
	)
	check(
		"parcelles changees (espece) : reconstruction demandee",
		BoatFactory.syncPenLevels(boat8, { Entries = { entries(9, 9)[2], entries(9, 9)[1], entries(9, 9)[3] } })
			== false
	)
	check(
		"plan absent / bateau absent : false, sans erreur",
		BoatFactory.syncPenLevels(boat8, nil) == false and BoatFactory.syncPenLevels(nil, { Entries = {} }) == false
	)
	for _ = 1, 3 do
		BoatFactory.syncPenLevels(boat8, { Entries = entries(9, 9) })
	end
	check(
		"syncs repetes : aucune fuite (un seul Stage, pieces stables)",
		stagesIn(p8) == 1 and boat8:GetAttribute("PartCount") == recount(boat8)
	)
end
do
	-- sans modele : enclos procedural + stade procedural, foin et fanion remplaces
	local BoatFactory = newWorld(false)
	local boat = BoatFactory.build(origin, 2, entries(9, 4))
	local pens = pensOf(boat)
	local _, st = stagesIn(pens[1])
	local allProc = st ~= nil
	for _, c in ipairs(st and st:GetChildren() or {}) do
		allProc = allProc and c:GetAttribute("Source") == "procedural"
	end
	check("sans modele : stade 4 en repli procedural", pens[1]:GetAttribute("PenSource") == "procedural" and allProc)
	check(
		"sans modele : pas de fanion ni foin procedural (remplaces par le stade)",
		pens[1]:FindFirstChild("Flag") == nil and pens[1]:FindFirstChild("Hay") == nil
	)
	local n = 0
	for _, d in ipairs(pens[1]:GetDescendants()) do
		if d:IsA("BasePart") then
			n += 1
		end
	end
	check("sans modele : enclos niv. 9 + stade <= PenBudget (" .. n .. ")", n <= ZooDeck.PenBudget)
	check(
		"procedural niv. 4 -> 5 : sur place",
		BoatFactory.syncPenLevels(boat, { Entries = entries(9, 5) }) == true and pens[2]:GetAttribute("Level") == 5
	)
	check(
		"procedural niv. 5 -> 7 (plan change) : reconstruction demandee",
		BoatFactory.syncPenLevels(boat, { Entries = entries(9, 7) }) == false
	)
end

-- 9. SOURCES -------------------------------------------------------------------------------------------------------------
do
	local svc = fs.readFile("src/ServerScriptService/Services/ZooService.lua")
	local prog = fs.readFile("src/ServerScriptService/Services/Progress.lua")
	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	local shop = fs.readFile("src/ReplicatedStorage/WildRush/ShopCatalog.lua")
	check(
		"serveur : useToken dans CREDIT_ACTIONS (verrou de session)",
		svc:find("returnClaim = true, useToken = true", 1, true) ~= nil
	)
	check(
		"serveur : jeton ecrit avant confirmation, annulation exacte",
		svc:find("ZooState.undoToken(rec.State, result.receipt)", 1, true) ~= nil
	)
	check(
		"serveur : Progress.checkLevels livre les recompenses du zoo",
		prog:find("ZooService.syncLevelRewards(player)", 1, true) ~= nil
	)
	check(
		"serveur : amelioration / jeton => mise a jour incrementale des enclos",
		server:find('markHubDirty(player, "levels")', 1, true) ~= nil
			and server:find("BoatFactory.syncPenLevels", 1, true) ~= nil
	)
	check(
		"aucun produit Robux ni prix ajoute (catalogue sans jeton)",
		shop:find("Token", 1, true) == nil and shop:find("jeton", 1, true) == nil
	)
	check(
		"aucun tirage : ZooState.useToken n'utilise pas rng",
		not fs.readFile("src/ReplicatedStorage/WildRush/ZooState.lua"):match("function ZooState.useToken.-rng.-end\n")
	)
end

print(string.format("habitatsp3 : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	error("habitatsp3 : echecs")
end
