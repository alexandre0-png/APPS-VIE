-- Tests Lune du cablage des iles de course 2 a 5 : Jungle (6 especes ajoutees), Desert, Canyon violet et Neige (17 especes
-- au total). Verifie que chaque espece a toutes ses entrees, que chaque ile a ses zones, niveaux, objectifs atteignables,
-- boss resolubles et deblocage chaine, et qu'aucune reference n'est orpheline. Sources des valeurs :
-- Jeu-2-Rodeo-PROPOSITION-JUNGLE-GAMEPLAY.md et Jeu-2-Rodeo-PROPOSITION-BIOMES.md.
-- Le repli procedural des modeles (ModelFactory, Instance Roblox) est teste dans tests/runtime.luau (scenario 9).
local process = require("@lune/process")
local Catalog = require("../src/ReplicatedStorage/WildRush/Catalog")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Variants = require("../src/ReplicatedStorage/WildRush/Variants")
local Dex = require("../src/ReplicatedStorage/WildRush/Dex")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local Levels = require("../src/ReplicatedStorage/WildRush/Levels")
local Hub = require("../src/ReplicatedStorage/WildRush/Hub")
local BossDefs = require("../src/ReplicatedStorage/WildRush/BossDefs")
local BossRoster = require("../src/ReplicatedStorage/WildRush/BossRoster")
local LionBoss = require("../src/ReplicatedStorage/WildRush/LionBoss")
local Tables = require("../src/ReplicatedStorage/WildRush/ProgressionTables")
local Objectives = require("../src/ReplicatedStorage/WildRush/Objectives")
local Access = require("../src/ReplicatedStorage/WildRush/Access")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local Segments = require("../src/ReplicatedStorage/WildRush/Segments")
local Spawner = require("../src/ReplicatedStorage/WildRush/Spawner")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")
local Theme = require("../src/ReplicatedStorage/WildRush/Theme")
local Capacity = require("../src/ReplicatedStorage/WildRush/Capacity")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local RACE = { "Savanna", "Jungle", "Desert", "PurpleCanyon", "Snow" }
local NEW_ISLANDS = { "Desert", "PurpleCanyon", "Snow" }

-- Valeurs validees : { Ile, Rarete, Speed, Capture, ZooPerMin, AngerTime, Capacite, ValeurCapacite, DureeCapacite, Color, RideHeight, Reward, Power, Behaviour }
local SPEC: { [string]: any } = {
	Hippo = { "Jungle", "Uncommon", 32, 3, 4, 15, "WaterCrossing", 1, nil, { 120, 120, 135 }, 5.0, 40, "Water", "wander" },
	Jaguar = { "Jungle", "Rare", 50, 4, 8, 10, "LeapSprint", 0.25, 3, { 190, 150, 70 }, 5.0, 60, "Sprint", "charge" },
	Parrot = { "Jungle", "Common", 36, 2, 2, 13, "LateralSpeed", 0.10, nil, { 60, 170, 80 }, 3.8, 25, "Jump", "wander" },
	Boar = { "Jungle", "Common", 40, 2, 3, 12, "BreakObstacle", 0.5, nil, { 90, 70, 55 }, 3.2, 25, "Strength", "charge" },
	Toucan = { "Jungle", "Common", 36, 2, 3, 13, "HighJump", 1.3, nil, { 30, 30, 30 }, 3.6, 30, "Jump", "wander" },
	Anaconda = { "Jungle", "Rare", 34, 4, 8, 14, "WaterCrossing", 1, nil, { 70, 110, 50 }, 2.0, 60, "Water", "wander" },
	Fennec = { "Desert", "Common", 46, 2, 2, 10, "LateralSpeed", 0.10, nil, { 225, 190, 130 }, 3.0, 25, "Sprint", "flee" },
	Jackal = { "Desert", "Common", 40, 2, 2, 10, "CoinBonus", 0.03, nil, { 170, 130, 90 }, 3.2, 25, "Strength", "wander" },
	Falcon = { "Desert", "Uncommon", 44, 3, 4, 13, "HighJump", 1.3, nil, { 120, 95, 70 }, 3.6, 40, "Jump", "wander" },
	Oryx = { "Desert", "Rare", 50, 4, 8, 14, "ChargeBreak", 0.5, nil, { 235, 225, 205 }, 4.8, 60, "Strength", "charge" },
	Puma = { "PurpleCanyon", "Rare", 52, 4, 8, 9, "StartBoost", 0.20, 3, { 170, 120, 90 }, 4.6, 60, "Sprint", "flee" },
	Bat = { "PurpleCanyon", "Uncommon", 38, 3, 4, 12, "HighJump", 1.3, nil, { 110, 70, 150 }, 3.4, 40, "Jump", "wander" },
	Monitor = { "PurpleCanyon", "Rare", 34, 4, 8, 15, "BreakObstacle", 0.5, nil, { 120, 140, 90 }, 2.2, 55, "Strength", "wander" },
	SnowPanther = { "Snow", "Epic", 52, 5, 12, 10, "LeapSprint", 0.30, 3, { 200, 205, 215 }, 4.8, 90, "Sprint", "flee" },
	Mouflon = { "Snow", "Uncommon", 40, 3, 4, 13, "HighJump", 1.3, nil, { 150, 110, 80 }, 3.6, 40, "Jump", "wander" },
	Marmot = { "Snow", "Common", 36, 2, 2, 9, "CoinBonus", 0.03, nil, { 150, 115, 80 }, 2.4, 25, "Jump", "flee" },
	Ptarmigan = { "Snow", "Common", 42, 2, 2, 11, "LateralSpeed", 0.10, nil, { 235, 235, 240 }, 3.0, 25, "Jump", "flee" },
}
local NEW_IDS: { string } = {}
for id in pairs(SPEC) do
	table.insert(NEW_IDS, id)
end
table.sort(NEW_IDS)
check("17 especes nouvelles (6 Jungle + 4 Desert + 3 Canyon violet + 4 Neige)", #NEW_IDS == 17)

local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

-- 1. Chaque espece a TOUTES ses entrees, avec les valeurs validees ------------------------------------------------------------------
local BEHAVIOURS = { wander = true, flee = true, charge = true, stay = true }
for _, id in ipairs(NEW_IDS) do
	local v = SPEC[id]
	local c = Catalog.get(id)
	check(id .. " : Catalog", c ~= nil)
	if c then
		check(
			id .. " : valeurs du Catalog (ile, rarete, vitesse, capture, zoo, colere)",
			c.Island == v[1] and c.Rarity == v[2] and c.Speed == v[3] and c.Capture == v[4] and c.ZooPerMin == v[5] and c.AngerTime == v[6]
		)
		check(id .. " : capacite du Catalog", c.CapacityId == v[7] and near(c.CapacityValue, v[8]) and c.CapacityDuration == v[9])
	end
	local a = AnimalConfig.Animals[id]
	check(id .. " : AnimalConfig", a ~= nil)
	if a then
		check(id .. " : zone et rarete lues dans le Catalog", a.Zone == v[1] and a.Rarity == v[2])
		check(
			id .. " : couleur, hauteur de selle, recompense, pouvoir, comportement",
			a.Color[1] == v[10][1] and a.Color[2] == v[10][2] and a.Color[3] == v[10][3] and near(a.RideHeight, v[11]) and a.Reward == v[12] and a.Power == v[13] and a.Behaviour == v[14]
		)
		check(id .. " : capacite valide", Capacity.valid(a))
		check(id .. " : comportement du schema", BEHAVIOURS[a.Behaviour] == true)
		-- espece a capacite de casse : Breaks vrai (sinon l'obstacle cassable la tue)
		check(id .. " : Breaks coherent avec la capacite", (Capacity.BREAK_KINDS[v[7]] == true) == (a.Breaks == true))
		-- plafonds d'economie existants
		check(id .. " : plafonds (Reward 25-110, ZooPerMin <= 14, vitesse <= 58, couleur 0-255)", a.Reward >= 25 and a.Reward <= 110 and a.ZooPerMin <= 14 and a.Speed <= 58 and a.Color[1] <= 255 and a.Color[2] <= 255 and a.Color[3] <= 255)
	end
	-- Variants : entree de base seule (comme les especes de la Savane v4)
	local list = Variants.List[id]
	check(id .. " : Variants (base seule, commune)", list ~= nil and #list == 1 and list[1].Key == "Base" and list[1].Rarity == "Common" and Variants.get(Variants.baseId(id)) ~= nil)
	check(id .. " : Variants.Species", table.find(Variants.Species, id) ~= nil)
	-- Dex et ZooData : meme ile, une espece = une ile ; classe du zoo = rarete du Catalog
	local d, z = Dex.speciesById(id), ZooData.SpeciesById[id]
	check(id .. " : Dex (meme ile)", d ~= nil and d.Island == v[1])
	check(id .. " : ZooData (meme ile, classe = rarete du Catalog)", z ~= nil and z.Island == v[1] and z.Class == v[2])
	check(id .. " : habitat du zoo connu et revenu plafonne", Habitats.isKnown(id) and Habitats.income(id, Habitats.MAX_LEVEL) <= Habitats.MAX_INCOME and Habitats.income(id, 1) > 0)
	-- Assets : modele optionnel (branche par la session principale) ; s'il est branche, identifiant numerique et hauteur
	-- definie ; sinon repli procedural (teste dans tests/runtime.luau, scenario 9)
	local model, height = Assets.Animals[id], Assets.AnimalHeight[id]
	check(id .. " : modele absent (repli) ou identifiant numerique avec hauteur", model == nil or (type(model) == "number" and type(height) == "number" and height > 0))
	check(id .. " : Rare ou Epique => capture >= 4", Catalog.Rarities[v[2]].Order < 3 or v[4] >= 4)
end
check("Variants : aucun nom ni identifiant en double", (function()
	local names, ids = {}, {}
	for _, list in pairs(Variants.List) do
		for _, variant in ipairs(list) do
			if names[variant.Name] or ids[variant.Id] then
				return false
			end
			names[variant.Name], ids[variant.Id] = true, true
		end
	end
	return true
end)())
check("Hippopotame : identifiant Dex conserve (Hippo), pas de doublon", Dex.speciesById("Hippo") ~= nil and Dex.speciesById("Hippopotamus") == nil and Dex.speciesById("Alligator") == nil)
check("Chameau : reste en Outback", Dex.speciesById("Camel").Island == "Outback" and Catalog.get("Camel") == nil)

-- 2. Iles : Catalog, Dex, ZooData, Zones --------------------------------------------------------------------------------------------
check(
	"ordre des iles de course : GameConfig.Zones = Catalog.Islands = ProgressionTables.Order",
	table.concat(GameConfig.Zones, ",") == table.concat(RACE, ",") and table.concat(Catalog.Islands, ",") == table.concat(RACE, ",") and table.concat(Tables.Order, ",") == table.concat(RACE, ",")
)
for i, island in ipairs(RACE) do
	check(island .. " : meme rang dans le Dex, ZooData et BossDefs", Dex.IslandOrder[i] == island and ZooData.Islands[i].Id == island and BossDefs.IslandOrder[i] == island)
	local inCatalog, inDex = {}, {}
	for _, s in ipairs(Catalog.byIsland(island)) do
		inCatalog[s.Id] = true
	end
	local same = true
	for _, s in ipairs(Dex.speciesOf(island)) do
		inDex[s.Id] = true
		if not inCatalog[s.Id] then
			same = false
		end
	end
	for id in pairs(inCatalog) do
		if not inDex[id] then
			same = false
		end
	end
	check(island .. " : especes du Catalog = especes du Dex (une espece = une ile)", same and next(inCatalog) ~= nil)
	check(island .. " : nom au Dex et a ZooData", Dex.Islands[island] ~= nil and ZooData.islandIndex(island) ~= nil)
end
check("Desert : nom du Hub repris (Canyon desertique)", Dex.Islands.Desert.Name == Hub.zoneById("Desert").Name and GameConfig.ZoneNames.Desert == Hub.zoneById("Desert").Name)
check("Neige distincte des Montagnes glacees (Glacier)", Dex.Islands.Snow ~= nil and Dex.Islands.Glacier ~= nil and Dex.speciesById("Yak").Island == "Glacier" and Dex.speciesById("Marmot").Island == "Snow")
check("Harfang des neiges et Renard arctique restent en Polar", Dex.speciesById("SnowOwl").Island == "Polar" and Dex.speciesById("ArcticFox").Island == "Polar")
check("revenus et couts de zoo : multiplicateurs croissants le long de l'ordre du Dex", (function()
	local lastIncome, lastCost = 0, 0
	for _, island in ipairs(ZooData.Islands) do
		if island.Income <= lastIncome or island.Cost <= lastCost then
			return false
		end
		lastIncome, lastCost = island.Income, island.Cost
	end
	return true
end)())

local function distance(a: { number }, b: { number }): number
	return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)
end
for _, island in ipairs(RACE) do
	check(island .. " : couleur de sol, nom, reglages d'ile", type(GameConfig.ZoneColors[island]) == "table" and #GameConfig.ZoneColors[island] == 3 and type(GameConfig.ZoneNames[island]) == "string" and GameConfig.IslandOverrides[island] ~= nil)
	local kinds, jumpable, breakable = 0, false, false
	local obstaclesOk = true
	for _, k in pairs(GameConfig.Obstacles[island] or {}) do
		kinds += 1
		jumpable = jumpable or k.Jumpable
		breakable = breakable or k.Breakable
		if k.W > GameConfig.LaneWidth - 2 or k.W <= 0 or k.D <= 0 or k.H <= 0 or #k.Color ~= 3 then
			obstaclesOk = false
		end
	end
	check(island .. " : obstacles (au moins un franchissable et un cassable, tenant dans un couloir)", kinds >= 2 and jumpable and breakable and obstaclesOk)
end

-- Palette : Desert = brique/ocre, Neige = blanc bleute, Canyon violet = lavande distincte du violet du guide
do
	local desertColors = { GameConfig.ZoneColors.Desert }
	for _, k in pairs(GameConfig.Obstacles.Desert) do
		table.insert(desertColors, k.Color)
	end
	local desertOk = true
	for _, c in ipairs(desertColors) do
		if distance(c, Theme.Palette.Brick) > 80 and distance(c, Theme.Palette.Ochre) > 80 then
			desertOk = false
		end
	end
	check("Desert : sol et obstacles dans la palette Brick / Ochre", desertOk)
	check("Desert : sol distinct de la savane", distance(GameConfig.ZoneColors.Desert, GameConfig.ZoneColors.Savanna) > 30)
	local snowColors = { GameConfig.ZoneColors.Snow }
	for _, k in pairs(GameConfig.Obstacles.Snow) do
		table.insert(snowColors, k.Color)
	end
	local snowOk = true
	for _, c in ipairs(snowColors) do
		if c[3] < c[1] or c[3] < 220 or c[1] < 140 then
			snowOk = false -- blanc bleute : bleu >= rouge, clair
		end
	end
	check("Neige : sol et obstacles blanc bleute", snowOk)
	local purple = { GameConfig.ZoneColors.PurpleCanyon }
	for _, k in pairs(GameConfig.Obstacles.PurpleCanyon) do
		table.insert(purple, k.Color)
	end
	for _, c in ipairs(BossDefs.Colors.PurpleCanyon) do
		table.insert(purple, c)
	end
	local lavender, distinct = true, true
	for _, c in ipairs(purple) do
		if not (c[3] > c[2] and c[1] > c[2]) then
			lavender = false -- teinte violette : rouge et bleu au-dessus du vert
		end
		if distance(c, Theme.Palette.GuidePurple) < 45 then
			distinct = false
		end
	end
	check("Canyon violet : teinte lavande / amethyste", lavender)
	check("Canyon violet : jamais la couleur du guide (GuidePurple) ni une teinte voisine", distinct)
end

-- 3. Zones de course : generateur de pistes, apparitions des animaux ---------------------------------------------------------------
do
	local cfg = GameConfig
	local seenZones: { [string]: boolean } = {}
	local validAll = true
	for seed = 1, 6 do
		local gen = Segments.newGenerator(seed * 101, AnimalConfig.Animals, cfg)
		local chain = {}
		for _ = 1, 60 do
			table.insert(chain, gen:Next())
		end
		local ok, message = Segments.validateChain(chain, cfg)
		if not ok then
			validAll = false
			print("  chaine invalide : " .. tostring(message))
		end
		for _, seg in ipairs(chain) do
			seenZones[seg.Zone] = true
			for _, o in ipairs(seg.Obstacles) do
				if cfg.Obstacles[seg.Zone][o.Kind] == nil then
					validAll = false
				end
			end
			for _, a in ipairs(seg.Animals) do
				if AnimalConfig.Animals[a.Name].Zone ~= seg.Zone then
					validAll = false
					print("  animal hors ile : " .. a.Name .. " en " .. seg.Zone)
				end
			end
		end
	end
	check("generateur : 5 zones parcourues, chaines valides, obstacles et animaux propres a chaque ile", validAll and seenZones.Savanna and seenZones.Jungle and seenZones.Desert and seenZones.PurpleCanyon and seenZones.Snow)
	-- apparitions : chaque espece de chaque ile apparait (au moins une fois sur 4 x 400 segments)
	for _, island in ipairs(RACE) do
		local seen: { [string]: boolean } = {}
		for seed = 1, 4 do
			for _, ap in ipairs(Spawner.plan(island, seed * 977, 400, AnimalConfig.Animals) or {}) do
				seen[ap.Species] = true
			end
		end
		local all = true
		for _, s in ipairs(Catalog.byIsland(island)) do
			if not seen[s.Id] then
				all = false
				print("  jamais apparue : " .. s.Id)
			end
		end
		check(island .. " : toutes ses especes apparaissent", all)
	end
end

-- 4. Hub (zoo-bateau) : zones Desert, Canyon violet, Neige -----------------------------------------------------------------------------
do
	local order = {}
	for _, zone in ipairs(Hub.Zones) do
		table.insert(order, zone.Id)
	end
	check("Hub : Desert, Canyon violet et Neige suivent la Jungle", order[2] == "Jungle" and order[3] == "Desert" and order[4] == "PurpleCanyon" and order[5] == "Snow")
	local monotone, known = true, true
	for i, zone in ipairs(Hub.Zones) do
		if i > 1 and (zone.Cost <= Hub.Zones[i - 1].Cost or zone.Upgrades <= Hub.Zones[i - 1].Upgrades) then
			monotone = false
		end
		for _, id in ipairs(zone.Species) do
			if AnimalConfig.Animals[id] == nil or Variants.get(Variants.baseId(id)) == nil then
				known = false
			end
			if table.find(RACE, zone.Id) and Catalog.get(id) ~= nil and (Catalog.get(id) :: any).Island ~= zone.Id then
				known = false
			end
		end
	end
	check("Hub : couts et ameliorations strictement croissants", monotone)
	check("Hub : chaque espece d'une zone a son AnimalConfig, sa variante de base, et son ile", known)
	check("Hub : les zones de course ont toutes leurs especes", #Hub.zoneById("Desert").Species == 4 and #Hub.zoneById("PurpleCanyon").Species == 3 and #Hub.zoneById("Snow").Species == 4)
	check("Hub : Canyon violet exige la zone Desert ouverte", Hub.status("PurpleCanyon", { "Savanna", "Jungle" }, 99999, 99).Reason == "previous_locked")
	check("Hub : Neige ouvrable apres le Canyon violet", Hub.status("Snow", { "Savanna", "Jungle", "Desert", "PurpleCanyon" }, 2400, 8).CanUnlock)
end

-- 5. Levels (identite des iles, ordre de deblocage des especes) ---------------------------------------------------------------------------
do
	local byId: { [string]: any } = {}
	for _, island in ipairs(Levels.Islands) do
		byId[island.Id] = island
	end
	for _, island in ipairs(RACE) do
		local def = byId[island]
		check(island .. " : Levels.Islands, 5 niveaux numerotes", def ~= nil and #def.Levels == 5 and def.Levels[5].Id == 5)
		local order = Levels.UnlockOrder[island] or {}
		local okOrder = #order >= 3 and #order <= 5
		local seen = {}
		for _, id in ipairs(order) do
			local s = Catalog.get(id)
			if s == nil or s.Island ~= island or seen[id] then
				okOrder = false
			end
			seen[id] = true
		end
		check(island .. " : ordre de deblocage = especes distinctes de l'ile", okOrder)
	end
	check("Levels.stats reste centre sur la Savane", Levels.Islands[1].Id == "Savanna")
end

-- 6. Progression : tables, objectifs atteignables avec l'etat disponible ---------------------------------------------------------------
-- Etat « maximal » construit comme Progress.levelStats : especes de l'ile decouvertes et capturees, variantes non Base de
-- l'ile disponibles, compteurs et meilleurs resultats du profil (RunMax : DistinctAnimals, Distance, Swaps, Survival, CleanRuns).
local function maxState(island: string, bossDone: boolean)
	local species = Catalog.byIsland(island)
	local variants = 0
	for _, s in ipairs(species) do
		variants += #Variants.List[s.Id] - 1
	end
	return {
		Explorations = 1000,
		SpeciesDiscovered = #species,
		SpeciesCaptured = #species,
		VariantsDiscovered = variants,
		CoinsEarned = 1e6,
		BossDefeated = bossDone,
		RunMax = { DistinctAnimals = #Catalog.Species, Distance = 1e5, Swaps = 100, Survival = 1000, CleanRuns = 100 },
	}
end
for _, island in ipairs(RACE) do
	local t = Tables.Islands[island]
	check(island .. " : table de progression presente, valide, 5 niveaux", t ~= nil and t.Id == island and #t.Levels == 5 and #Objectives.validateIsland(t) == 0)
	if t then
		local last = t.Levels[5]
		local bossOnlyAtEnd = last.Objectives[#last.Objectives].Kind == "BossDefeated"
		for i = 1, 4 do
			for _, o in ipairs(t.Levels[i].Objectives) do
				if o.Kind == "BossDefeated" then
					bossOnlyAtEnd = false
				end
			end
		end
		check(island .. " : le boss final est requis au niveau 5, et seulement la", bossOnlyAtEnd)
		local species = #Catalog.byIsland(island)
		local reachable = true
		for _, level in ipairs(t.Levels) do
			for _, o in ipairs(level.Objectives) do
				if (o.Kind == "SpeciesDiscovered" or o.Kind == "SpeciesCaptured") and o.Target > species then
					reachable = false
				end
				-- cible > 1 : impossible avec le seul etat latent RunMax (CleanRuns est un compteur cumule)
				if Objectives.PER_RUN[o.Kind] and o.Kind ~= "CleanRuns" and o.Target > 1 then
					reachable = false
				end
				if (o.Kind == "RunDistinctAnimals" or o.Kind == "RunDistinctSpecies") and o.Min > #Catalog.Species then
					reachable = false
				end
			end
		end
		check(island .. " : cibles atteignables (especes <= effectif de l'ile, objectifs par exploration plafonnes)", reachable)
		-- etat maximal sans le boss : chaque niveau est atteignable, le niveau 5 n'attend plus que le boss
		local full = maxState(island, false)
		local allButBoss = true
		for i = 1, 4 do
			if not Objectives.levelStatus(t.Levels[i], full).Done then
				allButBoss = false
				print("  niveau " .. i .. " inatteignable : " .. island)
			end
		end
		check(island .. " : niveaux 1 a 4 atteignables avec l'etat disponible", allButBoss)
		check(island .. " : niveau 5 : tout sauf le boss atteignable, boss obligatoire", Objectives.doneExcept(t.Levels[5], full, "BossDefeated") and not Objectives.levelStatus(t.Levels[5], full).Done and not Objectives.islandStatus(t, full).Complete)
		check(island .. " : avec le boss vaincu, l'ile est terminee", Objectives.islandStatus(t, maxState(island, true)).Complete)
		check(island .. " : depart = niveau 1 en cours (etat vierge)", Objectives.islandStatus(t, { RunMax = { DistinctAnimals = 0, Distance = 0, Swaps = 0 } }).Current == 1)
		-- pas de saut de niveau : sans espece de l'ile, le niveau 1 reste ferme
		local empty = maxState(island, false)
		empty.SpeciesDiscovered, empty.SpeciesCaptured = 0, 0
		check(island .. " : sans espece de l'ile, le niveau 1 n'est pas termine", not Objectives.levelStatus(t.Levels[1], empty).Done)
	end
end
check("Savane inchangee (5 niveaux, 3 explorations et 2 especes au niveau 1, boss au niveau 5)", #Tables.Savanna.Levels == 5 and Tables.Savanna.Levels[1].Objectives[1].Target == 3 and Tables.Savanna.Levels[1].Objectives[2].Target == 2 and Tables.Savanna.Levels[5].Objectives[3].Kind == "BossDefeated")
check("Jungle : 10 especes cibles atteintes (plus de plafonnement a 4)", Tables.Jungle.Levels[5].Objectives[2].Target == 10 and Tables.Jungle.Levels[5].Objectives[3].Target == 10)

-- Quotas des propositions (Desert = Neige ; Canyon violet : gabarit propre)
do
	local D, P, S = Tables.Desert, Tables.PurpleCanyon, Tables.Snow
	local function kinds(level): string
		local out = {}
		for _, o in ipairs(level.Objectives) do
			table.insert(out, o.Kind .. ":" .. tostring(o.Target) .. ":" .. tostring(o.Min))
		end
		return table.concat(out, ",")
	end
	for i = 1, 5 do
		check("Neige niveau " .. i .. " : memes quotas que le Desert", kinds(S.Levels[i]) == kinds(D.Levels[i]))
	end
	check("Desert : explorations 3, 6, 9, 14, 20", D.Levels[1].Objectives[1].Target == 3 and D.Levels[2].Objectives[1].Target == 6 and D.Levels[3].Objectives[1].Target == 9 and D.Levels[4].Objectives[1].Target == 14 and D.Levels[5].Objectives[1].Target == 20)
	check("Desert : decouvertes 2, 3, 4 puis captures 2, 3, 4", D.Levels[1].Objectives[2].Target == 2 and D.Levels[2].Objectives[2].Target == 3 and D.Levels[3].Objectives[2].Target == 4 and D.Levels[1].Objectives[3].Target == 2 and D.Levels[2].Objectives[3].Target == 3 and D.Levels[3].Objectives[3].Target == 4)
	check("Desert : 2, 3 puis 4 animaux differents dans une exploration", D.Levels[2].Objectives[4].Min == 2 and D.Levels[3].Objectives[4].Min == 3 and D.Levels[4].Objectives[2].Min == 4)
	check("Desert : exploration de 1500 m (cible plafonnee a 1 : etat latent)", D.Levels[4].Objectives[3].Kind == "RunDistance" and D.Levels[4].Objectives[3].Min == 1500 and D.Levels[4].Objectives[3].Target == 1)
	check("Canyon violet : niveau 1 = 3 explorations, 2 especes decouvertes", P.Levels[1].Objectives[1].Target == 3 and P.Levels[1].Objectives[2].Target == 2 and #P.Levels[1].Objectives == 2)
	check("Canyon violet : 3 especes decouvertes puis 3 capturees (effectif de l'ile)", P.Levels[2].Objectives[2].Target == 3 and P.Levels[3].Objectives[2].Target == 3)
	check("Canyon violet : 1500 m puis 2000 m, 3 explorations sans seconde chance", P.Levels[3].Objectives[4].Min == 1500 and P.Levels[4].Objectives[2].Min == 2000 and P.Levels[4].Objectives[3].Kind == "CleanRuns" and P.Levels[4].Objectives[3].Target == 3)
	check("Canyon violet : 14 puis 20 explorations", P.Levels[4].Objectives[1].Target == 14 and P.Levels[5].Objectives[1].Target == 20)
end

-- Objectifs « par exploration » : l'etat que le serveur ecrit (RunMax) les satisfait
do
	check("RunMax : survie de la Jungle (45 s) atteignable", Objectives.progress({ Kind = "RunSurvival", Min = 45, Target = 1 }, { RunMax = { Survival = 60 } }) == 1)
	check("RunMax : survie insuffisante", Objectives.progress({ Kind = "RunSurvival", Min = 45, Target = 1 }, { RunMax = { Survival = 44 } }) == 0)
	check(
		"RunMax : especes par exploration (repli sur les animaux montes)",
		Objectives.progress({ Kind = "RunDistinctSpecies", Min = 10, Target = 1 }, { RunMax = { DistinctAnimals = 10 } }) == 1
			and Objectives.progress({ Kind = "RunDistinctSpecies", Min = 10, Target = 1 }, { RunMax = { DistinctAnimals = 9 } }) == 0
	)
	check(
		"RunMax : explorations sans seconde chance comptees (cible 3)",
		Objectives.progress({ Kind = "CleanRuns", Target = 3 }, { RunMax = { CleanRuns = 3 } }) == 3 and Objectives.progress({ Kind = "CleanRuns", Target = 3 }, { RunMax = { CleanRuns = 2 } }) == 2
	)
	check("CleanRuns sans compteur ni historique : 0", Objectives.progress({ Kind = "CleanRuns", Target = 3 }, { RunMax = { DistinctAnimals = 4 } }) == 0)
	local p = Profile.sanitize({ RunMax = { DistinctAnimals = 4, Distance = 10, Swaps = 2, Survival = 70, CleanRuns = 5 } })
	check("Profile : RunMax additif (Survival, CleanRuns) conserve et borne", p.RunMax.Survival == 70 and p.RunMax.CleanRuns == 5 and Profile.sanitize({ RunMax = { Survival = -3, CleanRuns = "x" } }).RunMax.Survival == 0)
	check("Profile : ancienne sauvegarde sans les champs = zero", Profile.sanitize({ RunMax = { DistinctAnimals = 1 } }).RunMax.CleanRuns == 0 and Profile.sanitize({}).RunMax.Survival == 0)
	check("Profile : defaut et assainissement identiques", (function()
		local d = Profile.default().RunMax
		local s = Profile.sanitize(Profile.default()).RunMax
		return d.Survival == s.Survival and d.CleanRuns == s.CleanRuns and d.Swaps == s.Swaps
	end)())
end

-- 7. Boss : branches, resolubles, deblocage d'ile chaine --------------------------------------------------------------------------------
do
	local finals: { [string]: string } = { Savanna = "LionAncestral", Jungle = "AnacondaAncestral", Desert = "OryxAncestral", PurpleCanyon = "PumaAncestral", Snow = "SnowPantherAncestral" }
	local nextOf: { [string]: string } = { Savanna = "Jungle", Jungle = "Desert", Desert = "PurpleCanyon", PurpleCanyon = "Snow", Snow = "Glacier" }
	for _, island in ipairs(RACE) do
		check(island .. " : boss final " .. finals[island], BossRoster.final(island) == finals[island])
		local boss = LionBoss.BOSSES[finals[island]]
		check(island .. " : configuration de combat presente, ile et espece du Dex de l'ile", boss ~= nil and boss.Island == island and Dex.speciesById(boss.Species) ~= nil and (Dex.speciesById(boss.Species) :: any).Island == island and AnimalConfig.Animals[boss.Species] ~= nil)
		if boss then
			check(island .. " : le boss final ouvre l'ile suivante (" .. nextOf[island] .. ")", boss.Reward.Unlocks == nextOf[island])
			local list = BossRoster.list(island)
			check(island .. " : boss final de niveau 5", list[#list].Level == 5)
			-- resoluble : chaque epreuve demande une categorie qui a une monture de renfort
			local solvable = #boss.Phases >= 2 and boss.Hearts >= 3
			for _, phase in ipairs(boss.Phases) do
				for _, spec in ipairs(phase.Pattern) do
					if spec.Kind == "trial" then
						for _, need in ipairs(spec.Steps) do
							if LionBoss.REINFORCEMENT[need] == nil then
								solvable = false
							end
						end
					end
				end
			end
			check(island .. " : epreuves du boss resolubles (renfort pour chaque categorie)", solvable)
		end
	end
	check("Boss de la Jungle branches : Gorille alpha, Jaguar et Anaconda ancestraux (niveaux 3, 4, 5)", (function()
		local list = BossRoster.list("Jungle")
		return #list == 3 and list[1].Boss == "GorillaAlpha" and list[2].Boss == "JaguarAncestral" and list[3].Boss == "AnacondaAncestral" and list[1].Level == 3 and list[3].Level == 5
	end)())
	check(
		"Boss : Oryx, Puma et Panthere des neiges ancestraux (un seul boss par ile, niveau 5)",
		#BossRoster.list("Desert") == 1
			and #BossRoster.list("PurpleCanyon") == 1
			and #BossRoster.list("Snow") == 1
			and LionBoss.BOSSES.OryxAncestral.Name == "Oryx ancestral"
			and LionBoss.BOSSES.PumaAncestral.Name == "Puma ancestral"
			and LionBoss.BOSSES.SnowPantherAncestral.Name == "Panthère des neiges ancestrale"
	)
	check("Boss : couleurs de phase pour chaque ile de course", (function()
		for _, island in ipairs(NEW_ISLANDS) do
			if type(BossDefs.Colors[island]) ~= "table" or #BossDefs.Colors[island] < 2 then
				return false
			end
		end
		return true
	end)())

	-- Roster : le boss n'apparait que quand les objectifs du niveau 5 (hors boss) sont remplis
	local function trophyOf(id: string): string
		return LionBoss.BOSSES[id].Reward.Trophy
	end
	for _, island in ipairs(NEW_ISLANDS) do
		local final = finals[island]
		local none = BossRoster.next(island, function()
			return false
		end, trophyOf, {})
		local id, status = BossRoster.next(island, function(level)
			return level <= 5
		end, trophyOf, {})
		local rid, rstatus = BossRoster.next(island, function(level)
			return level <= 5
		end, trophyOf, { trophyOf(final) })
		check(island .. " : boss absent avant le niveau 5, nouveau ensuite, rejeu apres victoire", none == nil and id == final and status == "new" and rid == final and rstatus == "replay")
	end

	-- Deblocage chaine : chaque victoire finale ouvre exactement l'ile suivante (UnlockedIslands, jamais retire)
	local data = Profile.default()
	for _, island in ipairs({ "Jungle", "Desert", "PurpleCanyon", "Snow" }) do
		check(island .. " : fermee avant la victoire sur l'ile precedente", not Access.isOpen(island, data))
	end
	check("depart : seule la Savane est ouverte", table.concat(Access.zones(GameConfig, data), ",") == "Savanna")
	local opened = { "Savanna" }
	for _, island in ipairs(RACE) do
		local r = LionBoss.applyVictory(data, GameConfig, finals[island])
		local nextIsland = nextOf[island]
		check(island .. " : victoire finale = " .. nextIsland .. " ouvert", r.Unlocks == nextIsland and table.find(data.UnlockedIslands, nextIsland) ~= nil)
		if table.find(RACE, nextIsland) then
			table.insert(opened, nextIsland)
			check(nextIsland .. " : zone de course ouverte, zones = " .. table.concat(opened, ","), Access.isOpen(nextIsland, data) and table.concat(Access.zones(GameConfig, data), ",") == table.concat(opened, ","))
		end
	end
	check("Lion : drapeau JungleUnlocked conserve (sauvegardes existantes)", data.JungleUnlocked == true)
	check("sauvegarde ancienne (JungleUnlocked seul, sans UnlockedIslands) : Jungle ouverte, rien d'autre", (function()
		local old = { JungleUnlocked = true }
		return Access.isOpen("Jungle", old) and not Access.isOpen("Desert", old) and table.concat(Access.zones(GameConfig, old), ",") == "Savanna,Jungle"
	end)())
	check("donnees absentes : Savane seule", table.concat(Access.zones(GameConfig, nil), ",") == "Savanna")
	-- la course ne traverse que les zones ouvertes
	local cfg = Access.config(GameConfig, { JungleUnlocked = true, UnlockedIslands = { "Jungle", "Desert" } })
	check(
		"course : zones ouvertes seulement (cycle Savane, Jungle, Desert)",
		Segments.zoneAtIndex(0, cfg) == "Savanna"
			and Segments.zoneAtIndex(GameConfig.ZoneSegments, cfg) == "Jungle"
			and Segments.zoneAtIndex(2 * GameConfig.ZoneSegments, cfg) == "Desert"
			and Segments.zoneAtIndex(3 * GameConfig.ZoneSegments, cfg) == "Savanna"
	)
	-- trophees et iles ouvertes tiennent dans le profil
	local clean = Profile.sanitize(data)
	check("trophees et iles ouvertes conserves par l'assainissement", #clean.Trophies == 5 and #clean.UnlockedIslands == 5)
end

print(string.format("raceislands : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
