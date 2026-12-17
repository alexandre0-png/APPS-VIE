--!nocheck
-- Audit d'integration v106 (lots fusionnes en parallele : menus interieur, carte, enclos cliquables, boutons, calendrier,
-- coffre gratuit, animal de la semaine, habitats/niveaux, explorations, saut, obstacles, graphismes 2). Chaque lot a ses
-- propres tests ; ici, les INTERACTIONS et les conflits de fusion :
--   1. manette x carte x caisses : l'ecran « Recompenses » ouvert par-dessus la carte a son propre contexte PadNav
--      (avant : la selection restait sur une ile cachee derriere lui, A ouvrait une fiche, B fermait toute la carte) ;
--   2. enclos cliquables x bateau reconstruit : signature des enclos par identite (tostring(Instance) = son nom) ;
--   3. sauvegarde « v103 » (avant coffre gratuit, animal de la semaine, serie du calendrier, nouvelle courbe d'habitats) :
--      chargeable, coffre pret, serie a 0, niveaux d'habitat conserves, fusion monotone ;
--   4. regles de base (revive 40 m + 3 s, boss >= 1 500 m, aucune offre payante ouverte, DIAGNOSTICS) ;
--   5. requires et locales mortes retirees (budgets de locales racine).
local fs = require("@lune/fs")
local process = require("@lune/process")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")
local Retention = require("../src/ReplicatedStorage/WildRush/Retention")
local ReturnCalendar = require("../src/ReplicatedStorage/WildRush/ReturnCalendar")
local ZooSave = require("../src/ReplicatedStorage/WildRush/ZooSave")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")
local Revive = require("../src/ReplicatedStorage/WildRush/Revive")
local LionBoss = require("../src/ReplicatedStorage/WildRush/LionBoss")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")

local passed, failed = 0, 0
local function catalogData(text) -- champs verrouilles du catalogue (Key, Kind, PriceHint, Grant, Sale, Id, achat unique) : les textes (Name, Perks) sont libres
	local out = {}
	for line in (text .. "\n"):gmatch("([^\n]*)\n") do
		local t = line:match("^%s*(.-)%s*$")
		for _, f in ipairs({
			"Key =",
			"Kind =",
			"PriceHint =",
			"Grant =",
			"Sale =",
			"Id =",
			"OncePerPlayer =",
			"NewPlayerDays =",
		}) do
			if t:sub(1, #f) == f then
				table.insert(out, (t:gsub("%s*%-%-.*$", "")))
			end
		end
	end
	return table.concat(out, "\n")
end

local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function src(path)
	return fs.readFile("src/" .. path)
end

-- 1. MANETTE x CARTE x CAISSES ---------------------------------------------------------------------------------------
do
	local map = src("StarterPlayer/StarterPlayerScripts/MapUI.lua")
	local crate = src("StarterPlayer/StarterPlayerScripts/CrateUI.lua")
	local client = src("StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
	check(
		"carte : contexte manette « maprewards » quand l'ecran des caisses est ouvert",
		map:find('if self:RewardsOpen() then\n\t\treturn "maprewards"', 1, true) ~= nil
			and map:find("return self.rewards:PadTarget()", 1, true) ~= nil
	)
	check(
		"caisses : cible manette (premier OUVRIR, sinon FERMER)",
		crate:find("function CrateUI:PadTarget()", 1, true) ~= nil
	)
	check(
		"client : B ferme l'ecran des caisses (la carte reste)",
		client:find('context == "maprewards" then\n\t\t\t\t\tmapUI.rewards:Close()', 1, true) ~= nil
	)
	local esc = client:find("Escape and mapUI:RewardsOpen()", 1, true)
	local escSheet = client:find("Escape and mapUI:SheetOpen()", 1, true)
	local escAll = client:find("Escape and hubState.anyPanel()", 1, true)
	check(
		"client : Echap ferme d'abord les caisses, puis la fiche, puis la carte",
		esc ~= nil and escSheet ~= nil and escAll ~= nil and esc < escSheet and escSheet < escAll
	)
	-- resolve() : la carte rend son propre contexte (map / mapsheet / maprewards), avant le panneau generique
	check(
		"client : resolve() delegue le contexte a la carte",
		client:find("return mapUI:PadContext(), mapUI:PadTarget(), mapUI.screen", 1, true) ~= nil
	)
end

-- 2. ENCLOS CLIQUABLES x BATEAU RECONSTRUIT ---------------------------------------------------------------------------
do
	local pen = src("StarterPlayer/StarterPlayerScripts/PenSelect.lua")
	check(
		"PenSelect : signature des enclos par identite (plus tostring(Instance), qui rend le nom « Pen »)",
		pen:find("tostring(p) ..", 1, true) == nil and pen:find("self:_uid(p)", 1, true) ~= nil
	)
	check("PenSelect : numeros d'Instances en table faible (aucune fuite)", pen:find('__mode = "k"', 1, true) ~= nil)
end

-- 3. SAUVEGARDE v103 ---------------------------------------------------------------------------------------------------
do
	local now = 1_800_000_000
	-- profil v103 : ni FreeChestAt ni WeeklyPickClaimed (Retention arrive apres)
	local v103 = Profile.default()
	v103.FreeChestAt, v103.WeeklyPickClaimed = nil, nil
	v103.Coins = 4200
	v103.CapturedSpecies = { "Buffalo", "Zebra", "Elephant" }
	v103.Variants = { "Buffalo_Base", "Zebra_Base", "Elephant_Base" }
	local p = Profile.sanitize(v103)
	check(
		"v103 : champs plats absents -> 0 (FreeChestAt, WeeklyPickClaimed)",
		p.FreeChestAt == 0 and p.WeeklyPickClaimed == 0
	)
	check("v103 : coffre gratuit pret tout de suite", Retention.chestState(p.FreeChestAt, now).Ready == true)
	local receipt = Retention.claimChest(p, now, 1)
	check(
		"v103 : reclamation du coffre (montant fixe, FreeChestAt = maintenant)",
		receipt ~= nil and p.FreeChestAt == now and p.Coins == 4200 + Retention.chestCoins(1)
	)
	-- fusion : une ecriture tardive de la session v103 (sans FreeChestAt) ne fait pas renaitre le coffre
	local stored = Profile.sanitize(p)
	local late = Profile.default()
	late.FreeChestAt = nil
	local merged = SaveMerge.merge(Profile, late, stored)
	check("v103 : fusion monotone (FreeChestAt garde la reclamation)", merged ~= nil and merged.FreeChestAt == now)

	-- zoo v103 : calendrier sans serie (streak/lastDay/lastAt/best), habitats payes a l'ancienne courbe
	local zoo = ZooSave.serialize(ZooSave.deserialize(nil, now - 86400 * 3))
	zoo.calendar =
		{ start = now - 86400 * 3, cycle = 1, claimed = { ["1"] = true, ["2"] = true }, bought = {}, rewarded = {} }
	zoo.habitats = { Buffalo = { level = 7, decor = {}, style = "safari" }, Elephant = { level = 2, decor = {} } }
	local state, status = ZooSave.deserialize(zoo, now)
	check("v103 : zoo chargeable", ZooSave.canSave(status))
	local cal = ReturnCalendar.ensure(state)
	check(
		"v103 : serie du calendrier a 0, jours reclames gardes",
		cal.streak == 0 and cal.best == 0 and cal.lastDay == 0 and cal.claimed["1"] == true and cal.claimed["2"] == true
	)
	check(
		"v103 : niveaux d'habitat conserves (rien repris, rien rembourse)",
		state.habitats.Buffalo.level == 7 and state.habitats.Elephant.level == 2
	)
	check("v103 : amelioration suivante au prix de la nouvelle courbe", Habitats.upgradeCost("Buffalo", 8) ~= nil)
	local view = ReturnCalendar.view(state, now, 1)
	check("v103 : vue du calendrier calculable", type(view) == "table")
	-- fusion d'un zoo plus recent (serie a 2) avec la copie v103 stockee : claims unis, serie gardee
	local mine = ZooSave.deserialize(zoo, now)
	ReturnCalendar.ensure(mine)
	mine.calendar.streak, mine.calendar.lastAt, mine.calendar.lastDay = 2, now - 60, 3
	mine.calendar.claimed["3"] = true
	local out = ZooSave.merge(mine, zoo, now)
	check(
		"v103 : fusion du zoo (jours unis, serie de la session la plus recente)",
		out ~= nil and out.calendar.claimed["1"] and out.calendar.claimed["3"] and out.calendar.streak == 2
	)
end

-- 4. REGLES DE BASE ----------------------------------------------------------------------------------------------------
do
	check("revive : 40 m derriere ce qui a tue, 3 s de protection", Revive.BACK == 40 and Revive.PROTECT_SECONDS == 3)
	check("revive : jamais devant ce qui a tue", Revive.respawnZ(-1000, -990) >= -990 + 40)
	local minStart = math.huge
	for lv = 0, 6 do
		for _, mission in ipairs({ false, true }) do
			minStart = math.min(minStart, LionBoss.startDistance(GameConfig, mission, lv, true))
		end
	end
	check("boss : jamais avant 1 500 m (" .. tostring(minStart) .. ")", minStart >= 1500)
	check("aucune offre Robux du calendrier ouverte", ZooData.CalendarRobuxSale == false)
	check(
		"DIAGNOSTICS = false (sortie publique)",
		src("ReplicatedStorage/WildRush/Launch.lua"):find("DIAGNOSTICS = false", 1, true) ~= nil
	)
	local okGit, ref =
		pcall(process.exec, "git", { "show", "9e93032:jeu-2-rodeo/src/ReplicatedStorage/WildRush/ShopCatalog.lua" })
	if okGit and ref.ok then
		check(
			"ShopCatalog : Id, Kind, PriceHint, Grant et Sale identiques a 9e93032 (seuls les textes ont change)",
			catalogData(ref.stdout) == catalogData(src("ReplicatedStorage/WildRush/ShopCatalog.lua"))
		)
	else
		print("  (git indisponible : comparaison ShopCatalog / 9e93032 non faite)")
	end
end

-- 5. LOCALES ET REQUIRES MORTS -----------------------------------------------------------------------------------------
do
	check(
		"SceneryClient : plus de locales mortes (Players, L)",
		src("StarterPlayer/StarterPlayerScripts/SceneryClient.lua"):find(
			'local Players = game:GetService("Players")',
			1,
			true
		)
				== nil
			and src("StarterPlayer/StarterPlayerScripts/SceneryClient.lua"):find("local L = GameConfig", 1, true)
				== nil
	)
	check(
		"RideFX : plus de Players mort",
		src("StarterPlayer/StarterPlayerScripts/RideFX.lua"):find('local Players = game:GetService("Players")', 1, true)
			== nil
	)
	check(
		"ShopUI : plus de STATE_COLOR mort",
		src("StarterPlayer/StarterPlayerScripts/ShopUI.lua"):find("STATE_COLOR", 1, true) == nil
	)
	check(
		"MapAtlas : plus de setOf mort",
		src("ReplicatedStorage/WildRush/MapAtlas.lua"):find("local function setOf", 1, true) == nil
	)
end

print(string.format("auditv106 : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
