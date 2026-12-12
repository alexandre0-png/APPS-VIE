-- Correctifs de securite : Game Pass sans octroi provisoire, recus sans annulation ambigue, exploration minimale,
-- seconde chance remboursee, migration des niveaux sans paiement retroactif, messages sans caisse de niveau.
local process = require("@lune/process")
local fs = require("@lune/fs")
local PassVerify = require("../src/ServerScriptService/Services/PassVerify")
local Purchases = require("../src/ReplicatedStorage/WildRush/Purchases")
local ShopCatalog = require("../src/ReplicatedStorage/WildRush/ShopCatalog")
local MissionCycle = require("../src/ReplicatedStorage/WildRush/MissionCycle")
local Revive = require("../src/ReplicatedStorage/WildRush/Revive")
local LevelRewards = require("../src/ReplicatedStorage/WildRush/LevelRewards")
local Tables = require("../src/ReplicatedStorage/WildRush/ProgressionTables")
local IslandProgress = require("../src/ReplicatedStorage/WildRush/IslandProgress")
local Islands = require("../src/ReplicatedStorage/WildRush/Islands")
local MapModel = require("../src/StarterPlayer/StarterPlayerScripts/MapModel")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- 1. Game Pass : rien n'est accorde sans UserOwnsGamePassAsync == true --------------------------------------------------
local function pass(answers: { any }, extra: any)
	local ctx: any = { t = 0, reads = 0, confirmed = 0, revoked = 0 }
	local e: any = extra or {}
	local outcome = PassVerify.runRetrying({
		rounds = e.rounds,
		delays = { 3, 10 },
		pause = 120,
		wait = function(s)
			ctx.t += s
		end,
		check = function()
			ctx.reads += 1
			local a = answers[math.min(ctx.reads, #answers)]
			if a == "error" then
				return false, nil
			end
			return true, a
		end,
		isGone = function()
			return false
		end,
		isConfirmed = function()
			return false
		end,
		onConfirm = function()
			ctx.confirmed += 1
		end,
	})
	return outcome, ctx
end
do
	local o, c = pass({ false })
	check("pass : evenement forge (possession fausse) : rien accorde", o == "revoked" and c.confirmed == 0)
	o, c = pass({ "error" }, { rounds = 3 })
	check(
		"pass : service muet : rien accorde, reessaye plus tard (3 series)",
		o == "unknown" and c.confirmed == 0 and c.reads == 6
	)
	o, c = pass({ "error", "error", true })
	check("pass : reponse vraie a la 2e serie : accorde une seule fois", o == "confirmed" and c.confirmed == 1)
	check("pass : pause de 120 s entre deux series", c.t >= 120)
	check("pass : declenchement autorise la premiere fois", PassVerify.allowTrigger(nil, 5) == true)
	check(
		"pass : declenchements rapproches refuses",
		PassVerify.allowTrigger(100, 100 + PassVerify.MIN_GAP - 1) == false
	)
	check("pass : declenchement espace accepte", PassVerify.allowTrigger(100, 100 + PassVerify.MIN_GAP) == true)
	local src = fs.readFile("src/ServerScriptService/Services/ZooService.lua")
	local a = string.find(src, "PromptGamePassPurchaseFinished:Connect", 1, true) or 0
	local b = string.find(src, "onConfirm = function", a, true) or 0
	local c2 = string.find(src, "-- Bonus de variantes", a, true) or 0
	check(
		"pass : aucun octroi avant la confirmation (ZooService)",
		a > 0 and b > a and not string.find(string.sub(src, a, b), "rec.DoubleZoo = true", 1, true)
	)
	check("pass : octroi dans onConfirm", string.find(string.sub(src, b, c2), "rec.DoubleZoo = true", 1, true) ~= nil)
	check(
		"pass : delai minimal branche",
		string.find(string.sub(src, a, c2), "PassVerify.allowTrigger", 1, true) ~= nil
	)
end

-- 3. Recus : erreur de sauvegarde ambigue = aucun undo ; doublon = ecrit avant PurchaseGranted ----------------------------
do
	local fake = { Key = "SecPack", Kind = "DeveloperProduct", Name = "t", Id = 990777, Grant = { Coins = 500 } }
	table.insert(ShopCatalog.Products, fake)
	local d = { Coins = 10, Receipts = {} }
	local saves, granted, mode = 0, 0, "throw"
	local deps = {
		dataOf = function(id)
			return id == 7 and d or nil
		end,
		save = function()
			saves += 1
			if mode == "throw" then
				error("DataStore 500 (ambigu)")
			end
			return mode == "ok"
		end,
		onGranted = function()
			granted += 1
		end,
	}
	local rc = { PurchaseId = "sec-1", ProductId = 990777, PlayerId = 7 }
	local r = Purchases.process(rc, deps)
	check("recu : save en erreur ambigue : NotProcessedYet sans exception", r == "NotProcessedYet")
	check("recu : grant et recu gardes en memoire (pas d'undo)", d.Coins == 510 and #d.Receipts == 1 and granted == 0)
	mode = "false"
	local before = saves
	r = Purchases.process(rc, deps)
	check(
		"recu rejoue : doublon avec save en echec = NotProcessedYet, aucun nouveau credit",
		r == "NotProcessedYet" and saves == before + 1 and d.Coins == 510 and #d.Receipts == 1
	)
	mode = "ok"
	before = saves
	r = Purchases.process(rc, deps)
	check("recu rejoue : doublon sauvegarde AVANT PurchaseGranted", r == "PurchaseGranted" and saves == before + 1)
	check(
		"recu : un seul credit, un seul recu, rappel une seule fois",
		d.Coins == 510 and #d.Receipts == 1 and granted == 1
	)
	r = Purchases.process(rc, deps)
	check(
		"recu : rejeu ulterieur : accorde, aucun second rappel ni credit",
		r == "PurchaseGranted" and d.Coins == 510 and granted == 1
	)
	local saved0 = saves
	local d2 = { Coins = 0, Receipts = {} }
	deps.dataOf = function()
		return d2
	end
	check(
		"recu : achat sans livraison impossible (save ok = credit + recu)",
		Purchases.process({ PurchaseId = "sec-2", ProductId = 990777, PlayerId = 7 }, deps) == "PurchaseGranted"
			and d2.Coins == 500
			and #d2.Receipts == 1
			and saves == saved0 + 1
	)
	for i, p in ipairs(ShopCatalog.Products) do
		if p == fake then
			table.remove(ShopCatalog.Products, i)
			break
		end
	end
end

-- 4. Exploration minimale pour les missions « Terminer N explorations » -----------------------------------------------------
do
	check("exploration : valeur 300 m", MissionCycle.MIN_EXPLORE_DISTANCE == 300)
	check(
		"exploration : 1 m, 299 m ne comptent pas",
		not MissionCycle.countsAsExploration(1) and not MissionCycle.countsAsExploration(299)
	)
	check(
		"exploration : 300 m et plus comptent",
		MissionCycle.countsAsExploration(300) and MissionCycle.countsAsExploration(1500)
	)
	check(
		"exploration : valeur invalide refusee",
		not MissionCycle.countsAsExploration(nil) and not MissionCycle.countsAsExploration(0 / 0)
	)
	local src = fs.readFile("src/ServerScriptService/Services/Progress.lua")
	check(
		"exploration : Progress filtre finish_run par la distance minimale",
		string.find(src, "if MissionCycle.countsAsExploration(info.Distance) then", 1, true) ~= nil
			and string.find(
					src,
					'if info.Distance >= 1 then\n\t\tProgress.event(player, { type = "finish_run"',
					1,
					true
				)
				== nil
	)
end

-- 5. Seconde chance en pieces : remboursement si la reapparition echoue --------------------------------------------------------
do
	local d = { Coins = 1000, Revives = 0 }
	local calls = 0
	local ok, cost = Revive.buyAndRevive(d, 0, 0, "Savanna", function()
		calls += 1
		error("reviveRun a plante")
	end)
	check("revive pieces : reviveRun en erreur : refuse, sans exception", ok == false and calls == 1)
	check("revive pieces : debit rembourse (delta inverse)", d.Coins == 1000)
	local d2 = { Coins = 1000, Revives = 0 }
	local ok2, cost2 = Revive.buyAndRevive(d2, 0, 0, "Savanna", function() end)
	check("revive pieces : succes = debit unique", ok2 == true and d2.Coins == 1000 - cost2 and cost2 > 0)
	local d3 = { Coins = 0, Revives = 0 }
	local called = false
	local ok3 = Revive.buyAndRevive(d3, 0, 0, "Savanna", function()
		called = true
	end)
	check(
		"revive pieces : solde insuffisant : pas de reapparition, pas de debit",
		ok3 == false and not called and d3.Coins == 0
	)
	local d4 = { Coins = 1000, Revives = 0 }
	Revive.buyAndRevive(d4, 0, 0, "Savanna", function()
		d4.Coins += 25 -- gain survenu pendant la reapparition
		error("boom")
	end)
	check("revive pieces : remboursement par delta (gain concurrent conserve)", d4.Coins == 1025)
end

-- 6. Migration des niveaux : jamais de versement avant la migration, zoo evolutif pris en compte -------------------------------
do
	local old = { Coins = 100, Explorations = 12 } -- ancienne sauvegarde : LevelClaimed absent
	local ctx = {
		islands = { "Savanna" },
		tables = Tables.Islands,
		state = function()
			return {
				Explorations = 99,
				SpeciesDiscovered = 99,
				SpeciesCaptured = 99,
				RunMax = { DistinctAnimals = 99, Distance = 99999, Swaps = 99 },
				HabitatLevels = {},
			}
		end,
	}
	check("niveaux : profil non migre = aucun versement", #LevelRewards.process(old, ctx) == 0 and old.Coins == 100)
	-- le zoo evolutif porte les habitats : la migration les voit et marque les niveaux sans rien payer
	local evolved = { Coins = 100 }
	local habitats = { Buffalo = 4, Zebra = 4, Elephant = 4, Giraffe = 4, Lion = 4, Ostrich = 4 }
	LevelRewards.migrate(evolved, {
		islands = Islands.Order,
		legacy = Tables.Legacy,
		state = function(island)
			return IslandProgress.state(evolved, island, false, habitats)
		end,
		cleared = function()
			return false
		end,
	})
	check("niveaux : migration apres le zoo : aucune piece versee", evolved.Coins == 100)
	local paid = LevelRewards.process(evolved, {
		islands = { "Savanna" },
		tables = Tables.Islands,
		state = function(island)
			return IslandProgress.state(evolved, island, false, habitats)
		end,
	})
	check("niveaux : apres migration, aucun versement avec le meme etat", #paid == 0 and evolved.Coins == 100)
	local srv = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	local at = string.find(srv, "pcall(ZooService.attach, player)", 1, true) or 0
	local fin = string.find(srv, "Progress.finishAttach(player)", 1, true) or 0
	check("niveaux : finishAttach appele apres ZooService.attach", at > 0 and fin > at)
	local prog = fs.readFile("src/ServerScriptService/Services/Progress.lua")
	local pa = string.find(prog, "function Progress.attach", 1, true) or 0
	local pb = string.find(prog, "function Progress.finishAttach", 1, true) or 0
	check(
		"niveaux : Progress.attach ne migre plus",
		pb > pa and string.find(string.sub(prog, pa, pb), "LevelRewards.migrate", 1, true) == nil
	)
end

-- 7 et 8. Messages : caisse de niveau (lot 6 : elle s'ouvre, donc elle est annoncee), points de saison ---------------------------------------------------------------
do
	check(
		"carte : recompense de niveau avec mention de la caisse (lot 6)",
		MapModel.rewardLine({ Level = 2, Coins = 250, Crate = "Rare" }) == "Récompense du niveau : +250 pièces + caisse Rare (à ouvrir)"
	)
	check(
		"carte : points de saison au lieu d'XP",
		MapModel.rewardLine({ Coins = 50, XP = 20, PerMission = true }, { Season = true })
			== "Récompense d'exploration : +50 pièces · +20 points de saison par mission en partie"
	)
	check(
		"carte : points de saison masques sans SEASON_COUNTER (audit G10 : seulement les pieces)",
		MapModel.rewardLine({ Coins = 50, XP = 20, PerMission = true }, { Season = false })
			== "Récompense d'exploration : +50 pièces par mission en partie"
	)
	check(
		"carte : par defaut, la ligne suit le drapeau SEASON_COUNTER",
		(MapModel.rewardLine({ Coins = 50, XP = 20 }):find("saison", 1, true) ~= nil)
			== (require("../src/ReplicatedStorage/WildRush/Launch").on("SEASON_COUNTER"))
	)
	local prog = fs.readFile("src/ServerScriptService/Services/Progress.lua")
	check(
		"message de niveau : la caisse est annoncee ET le serveur sait l'ouvrir (lot 6)",
		string.find(prog, "+ caisse ", 1, true) ~= nil and string.find(prog, "function Progress.openCrate", 1, true) ~= nil
	)
	local g = { Coins = 0, LevelCrates = {}, LevelClaimed = {} }
	LevelRewards.claim(g, "Savanna", 2)
	check("compteur de caisses conserve en donnees", g.LevelCrates["Amelioree@Savanna"] == 1)
	check(
		"client : libelle seasonLabel",
		string.find(
			fs.readFile("src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua"),
			"gemsLabel",
			1,
			true
		) == nil
	)
end

print(string.format("securityfix : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
