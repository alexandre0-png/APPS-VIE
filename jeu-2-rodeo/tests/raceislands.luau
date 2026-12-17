-- Tests Lune des iles de progression (lot 3 « iles », decision D1 validee) : Savane, Jungle, Montagnes glacees (Glacier),
-- Terrains polaires (Polar), Antique (Olympe + Grande Muraille). Desert, Canyon violet et Montagnes enneigees EN SOMMEIL.
-- Verifie : chaque ile active a zone(s), especes, niveaux, boss ; deblocage chaine ; aucune reference orpheline ; especes
-- originelles du Dex (pas de Guepard fantome, Anaconda geant, Yeti ; Crocodile sans Alligator) ; conversion des
-- sauvegardes par rang (Desert -> Glacier, PurpleCanyon -> Polar, Snow -> Antique) sur des profils types.
-- Attendus modifies par rapport a la version « Desert / Canyon violet / Neige » : voir obsidian-studio/Jeux/IMPL-LOT3-ILES.md.
-- Le repli procedural des modeles (ModelFactory, Instance Roblox) est teste dans tests/runtime.luau (scenario 9).
local process = require("@lune/process")
local Islands = require("../src/ReplicatedStorage/WildRush/Islands")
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
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")
local IslandProgress = require("../src/ReplicatedStorage/WildRush/IslandProgress")
local Segments = require("../src/ReplicatedStorage/WildRush/Segments")
local Spawner = require("../src/ReplicatedStorage/WildRush/Spawner")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")
local Capacity = require("../src/ReplicatedStorage/WildRush/Capacity")
local Scenery = require("../src/ReplicatedStorage/WildRush/Scenery")
local LightingProfiles = require("../src/ReplicatedStorage/WildRush/LightingProfiles")
local Economy = require("../src/ReplicatedStorage/WildRush/Economy")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local ISLANDS = { "Savanna", "Jungle", "Glacier", "Polar", "Antique" }
local ZONES = { "Savanna", "Jungle", "Glacier", "Polar", "Olympus", "GreatWall" }
local DORMANT = { "Desert", "PurpleCanyon", "Snow" }

-- 1. Liste unique des iles ------------------------------------------------------------------------------------------------
check(
	"Islands.Order = Savane, Jungle, Glacier, Polar, Antique",
	table.concat(Islands.Order, ",") == table.concat(ISLANDS, ",")
)
check(
	"une seule liste : ProgressionTables.Order, BossDefs.IslandOrder, GameConfig.Islands = Islands.Order",
	Tables.Order == Islands.Order and BossDefs.IslandOrder == Islands.Order and GameConfig.Islands == Islands.Order
)
check(
	"zones de course : GameConfig.Zones = Catalog.Islands = Islands.allZones()",
	table.concat(GameConfig.Zones, ",") == table.concat(ZONES, ",")
		and table.concat(Catalog.Islands, ",") == table.concat(ZONES, ",")
)
check(
	"sommeil : Desert, Canyon violet, Neige (GameConfig, Catalog, Islands)",
	table.concat(GameConfig.DormantZones, ",") == table.concat(DORMANT, ",")
		and table.concat(Catalog.DormantIslands, ",") == table.concat(DORMANT, ",")
)
check(
	"Antique = Olympe + Grande Muraille",
	table.concat(Islands.zonesOf("Antique"), ",") == "Olympus,GreatWall"
		and Islands.ofZone("Olympus") == "Antique"
		and Islands.ofZone("GreatWall") == "Antique"
)
check(
	"ofZone : zone en sommeil ou future = elle-meme (aucune ile active)",
	Islands.ofZone("Desert") == "Desert" and Islands.ofZone("Outback") == "Outback" and not Islands.isActive("Desert")
)
check(
	"chaine : next",
	Islands.next("Savanna") == "Jungle"
		and Islands.next("Jungle") == "Glacier"
		and Islands.next("Glacier") == "Polar"
		and Islands.next("Polar") == "Antique"
		and Islands.next("Antique") == nil
		and Islands.next("Desert") == nil
)
for i, zone in ipairs(ZONES) do
	check(zone .. " : meme rang dans le Dex et ZooData", Dex.IslandOrder[i] == zone and ZooData.Islands[i].Id == zone)
end
for i, zone in ipairs(DORMANT) do
	check(
		zone .. " : region en sommeil conservee au Dex et a ZooData (apres les zones actives)",
		Dex.IslandOrder[#ZONES + i] == zone and ZooData.Islands[#ZONES + i].Id == zone
	)
end
check(
	"noms : Montagnes glacees, Terrains polaires, Antique",
	GameConfig.ZoneNames.Glacier == "Montagnes glacées"
		and GameConfig.ZoneNames.Polar == "Terrains polaires"
		and GameConfig.ZoneNames.Antique == "Antique"
		and Dex.Islands.Glacier.Name == "Montagnes glacées"
		and Dex.Islands.Polar.Name == "Terrains polaires"
)
check(
	"revenus de zoo croissants le long des zones actives (valeurs ZooData inchangees)",
	(function()
		local last = 0
		for _, zone in ipairs(ZONES) do
			local _, isl = ZooData.islandIndex(zone)
			if isl.Income <= last then
				return false
			end
			last = isl.Income
		end
		return true
	end)()
)
check(
	"Economy (inchange) : multiplicateur croissant par ile",
	Economy.zoneMult("Savanna") < Economy.zoneMult("Jungle")
		and Economy.zoneMult("Jungle") < Economy.zoneMult("Glacier")
		and Economy.zoneMult("Glacier") < Economy.zoneMult("Polar")
		and Economy.zoneMult("Polar") < Economy.zoneMult("Olympus")
		and Economy.zoneMult("Olympus") == Economy.zoneMult("GreatWall")
)

-- 2. Especes : originelles du Dex, toutes leurs entrees -------------------------------------------------------------------
-- Raretes du document economie V2, section 10.2 (l'Aigle passe Epique : boss final de la Montagne).
local RARITY: { [string]: string } = {
	Goat = "Common",
	Llama = "Common",
	Fox = "Common",
	Wolf = "Uncommon",
	Yak = "Uncommon",
	Moose = "Uncommon",
	Bear = "Rare",
	Lynx = "Rare",
	Eagle = "Epic",
	Bison = "Uncommon", -- atelier felins (hors tableau 10.2 : espece ajoutee, modele du lot « animaux autres »)
	Seal = "Common",
	ArcticFox = "Common",
	Reindeer = "Common",
	Hare = "Common",
	KingPenguin = "Uncommon",
	Walrus = "Uncommon",
	MuskOx = "Uncommon",
	EmperorPenguin = "Rare",
	SnowOwl = "Rare",
	PolarBear = "Epic",
	Deer = "Common",
	Horse = "Common",
	Monkey = "Common",
	Rooster = "Common",
	Tortoise = "Uncommon",
	Crane = "Uncommon",
	Pangolin = "Uncommon",
	Panda = "Rare",
	Minotaur = "Epic",
	Kirin = "Epic",
	Hydra = "Legendary",
	ChineseDragon = "Legendary",
	Camel = "Common", -- atelier felins (hors tableau 10.2)
}
local BEHAVIOURS = { wander = true, flee = true, charge = true, stay = true }
local function allSpeciesOk(id: string, zone: string)
	local c = Catalog.get(id)
	local a = AnimalConfig.Animals[id]
	local d, z = Dex.speciesById(id), ZooData.SpeciesById[id]
	check(id .. " : Catalog (region du Dex)", c ~= nil and c.Island == zone)
	check(
		id .. " : AnimalConfig (zone, couleur, selle, pouvoir, comportement)",
		a ~= nil
			and a.Zone == zone
			and #a.Color == 3
			and a.RideHeight >= 2
			and a.RideHeight < 12
			and type(a.Power) == "string"
			and BEHAVIOURS[a.Behaviour] == true
	)
	if a and c then
		check(
			id .. " : capacite valide et Breaks coherent",
			Capacity.valid(a) and (Capacity.BREAK_KINDS[c.CapacityId] == true) == (a.Breaks == true)
		)
		check(id .. " : plafonds (ZooPerMin <= 14, vitesse <= 58)", a.ZooPerMin <= 14 and a.Speed <= 58)
		check(id .. " : Rare et au-dela => capture >= 4", Catalog.Rarities[c.Rarity].Order < 3 or c.Capture >= 4)
	end
	check(
		id .. " : Variants (entree de base commune)",
		Variants.get(Variants.baseId(id)) ~= nil
			and Variants.List[id][1].Rarity == "Common"
			and table.find(Variants.Species, id) ~= nil
	)
	check(
		id .. " : Dex et ZooData (meme region, classe du zoo = rarete du Catalog)",
		d ~= nil and d.Island == zone and z ~= nil and z.Island == zone and c ~= nil and z.Class == c.Rarity
	)
	check(id .. " : habitat connu", Habitats.isKnown(id) and Habitats.income(id, 1) > 0)
	local model, height = Assets.Animals[id], Assets.AnimalHeight[id]
	check(
		id .. " : modele absent (repli procedural) ou identifiant numerique avec hauteur",
		model == nil or (type(model) == "number" and type(height) == "number")
	)
end
local originals = 0
for _, zone in ipairs({ "Glacier", "Polar", "Olympus", "GreatWall" }) do
	for _, s in ipairs(Dex.speciesOf(zone)) do
		originals += 1
		allSpeciesOk(s.Id, zone)
		check(
			s.Id .. " : rarete du tableau 10.2",
			Catalog.get(s.Id) ~= nil and (Catalog.get(s.Id) :: any).Rarity == RARITY[s.Id]
		)
	end
end
check(
	"33 especes cablees : 31 originelles (Glacier 9, Polar 10, Olympe 4, Grande Muraille 8) + Bison et Chameau",
	originals == 33
)
for _, zone in ipairs({ "Savanna", "Jungle" }) do
	for _, s in ipairs(Dex.speciesOf(zone)) do
		allSpeciesOk(s.Id, zone)
	end
end
check(
	"aucune espece interdite : Guepard fantome, Anaconda geant, Yeti, Alligator",
	(function()
		for _, s in ipairs(Catalog.Species) do
			local n = string.lower(s.DisplayName)
			if
				s.Id == "Yeti"
				or s.Id == "Alligator"
				or string.find(n, "fant", 1, true)
				or string.find(n, "géant", 1, true) and s.Id == "Anaconda"
			then
				return false
			end
		end
		return Catalog.get("Yeti") == nil
			and AnimalConfig.Animals.Yeti == nil
			and Dex.speciesById("Yeti") == nil
			and Dex.speciesById("Alligator") == nil
	end)()
)
check(
	"Yeti reste une creature speciale (hors especes, hors course)",
	Dex.Specials[1].Id == "Yeti" and Catalog.get("Yeti") == nil
)
check(
	"Crocodile distinct (Jungle), pas d'Alligator",
	Catalog.get("Crocodile") ~= nil
		and (Catalog.get("Crocodile") :: any).Island == "Jungle"
		and Catalog.get("Alligator") == nil
)
check(
	"Variants : aucun nom ni identifiant en double",
	(function()
		local names, ids = {}, {}
		for _, list in pairs(Variants.List) do
			for _, v in ipairs(list) do
				if names[v.Name] or ids[v.Id] then
					return false
				end
				names[v.Name], ids[v.Id] = true, true
			end
		end
		return true
	end)()
)
check("Catalog valide", #Catalog.validate() == 0)
for _, zone in ipairs(ZONES) do
	local inCatalog, same = {}, true
	for _, s in ipairs(Catalog.byIsland(zone)) do
		inCatalog[s.Id] = true
	end
	local n = 0
	for _, s in ipairs(Dex.speciesOf(zone)) do
		n += 1
		if not inCatalog[s.Id] then
			same = false
		end
		inCatalog[s.Id] = nil
	end
	check(
		zone .. " : especes du Catalog = especes du Dex (une espece = une region)",
		same and next(inCatalog) == nil and n > 0
	)
end
-- sommeil : donnees conservees
for _, zone in ipairs(DORMANT) do
	local list = Catalog.byIsland(zone)
	local kept = #list > 0
	for _, s in ipairs(list) do
		if
			AnimalConfig.Animals[s.Id] == nil
			or Variants.get(Variants.baseId(s.Id)) == nil
			or ZooData.SpeciesById[s.Id] == nil
			or not Habitats.isKnown(s.Id)
		then
			kept = false
		end
	end
	check(zone .. " : en sommeil, especes conservees (Catalog, AnimalConfig, Variants, ZooData, habitats)", kept)
	check(
		zone .. " : decor et eclairage conserves",
		Scenery.Biomes[zone] ~= nil and LightingProfiles.forZone(zone) ~= nil and GameConfig.Obstacles[zone] ~= nil
	)
	check(zone .. " : hors des zones de course", table.find(GameConfig.Zones, zone) == nil)
end

-- 3. Zones de course : donnees, palette, decor, eclairage -------------------------------------------------------------------
local function distance(a: { number }, b: { number }): number
	return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)
end
for _, zone in ipairs(ZONES) do
	check(
		zone .. " : couleur de sol, materiau, nom, reglages d’ile",
		type(GameConfig.ZoneColors[zone]) == "table"
			and type(GameConfig.ZoneMaterials[zone]) == "string"
			and type(GameConfig.ZoneNames[zone]) == "string"
			and GameConfig.IslandOverrides[zone] ~= nil
	)
	local kinds, jumpable, breakable, ok = 0, false, false, true
	for _, k in pairs(GameConfig.Obstacles[zone] or {}) do
		kinds += 1
		jumpable = jumpable or k.Jumpable
		breakable = breakable or k.Breakable
		if k.W > GameConfig.LaneWidth - 2 or k.W <= 0 or k.D <= 0 or k.H <= 0 or #k.Color ~= 3 then
			ok = false
		end
	end
	check(
		zone .. " : obstacles (un franchissable, un cassable, tenant dans un couloir)",
		kinds >= 2 and jumpable and breakable and ok
	)
	check(
		zone .. " : biome de decor (sol = ZoneColors) et profil d’eclairage",
		Scenery.Biomes[zone] ~= nil
			and distance(Scenery.Biomes[zone].Ground.Base, GameConfig.ZoneColors[zone]) == 0
			and LightingProfiles.forZone(zone) ~= nil
	)
end
do
	local g, p = GameConfig.ZoneColors.Glacier, GameConfig.ZoneColors.Polar
	check("Glacier : sol froid (bleu >= rouge), distinct du blanc polaire", g[3] >= g[1] and distance(g, p) > 30)
	check("Polar : blanc bleute (biome Neige repris)", p[3] >= p[2] and p[2] >= p[1] and p[1] > 180)
	local o = GameConfig.ZoneColors.Olympus
	check("Olympe : marbre creme (clair, chaud)", o[1] > 200 and o[1] >= o[3])
	check(
		"Grande Muraille : tour laquee rouge",
		(function()
			local t = GameConfig.Obstacles.GreatWall.Watchtower.Color
			return t[1] > t[2] + 60 and t[1] > t[3] + 60
		end)()
	)
	check(
		"Polar : decor de la Neige repris (congeres, pics de glace)",
		(function()
			local found = {}
			for _, list in ipairs({ Scenery.Biomes.Polar.Plane1, Scenery.Biomes.Polar.Plane2 }) do
				for _, e in ipairs(list) do
					found[e[1]] = true
				end
			end
			return found.Snowdrift and found.IceSpike
		end)()
	)
	check(
		"Olympe : colonnes et portiques ; Grande Muraille : portes et gradins",
		(function()
			local o2, g3 = {}, {}
			for _, e in ipairs(Scenery.Biomes.Olympus.Plane2) do
				o2[e[1]] = true
			end
			for _, e in ipairs(Scenery.Biomes.GreatWall.Plane3) do
				g3[e[1]] = true
			end
			return o2.Pillar and o2.Arch and g3.Mesa
		end)()
	)
end

-- 4. Generateur de pistes et pools d'apparition --------------------------------------------------------------------------------
do
	local allOpen = Access.config(
		GameConfig,
		{ JungleUnlocked = true, UnlockedIslands = { "Jungle", "Glacier", "Polar", "Antique" } }
	)
	check("toutes les iles ouvertes : 6 zones de course", table.concat(allOpen.Zones, ",") == table.concat(ZONES, ","))
	local seenZones, validAll, dormantSeen = {}, true, false
	for seed = 1, 6 do
		local gen = Segments.newGenerator(seed * 101, AnimalConfig.Animals, allOpen)
		local chain = {}
		for _ = 1, 70 do
			table.insert(chain, gen:Next())
		end
		local ok, message = Segments.validateChain(chain, allOpen)
		if not ok then
			validAll = false
			print("  chaine invalide : " .. tostring(message))
		end
		for _, seg in ipairs(chain) do
			seenZones[seg.Zone] = true
			for _, o in ipairs(seg.Obstacles) do
				if GameConfig.Obstacles[seg.Zone][o.Kind] == nil then
					validAll = false
				end
			end
			for _, a in ipairs(seg.Animals) do
				local z = AnimalConfig.Animals[a.Name].Zone
				if z ~= seg.Zone then
					validAll = false
					print("  animal hors zone : " .. a.Name .. " en " .. seg.Zone)
				end
				if table.find(DORMANT, z) then
					dormantSeen = true
				end
			end
		end
	end
	local allSeen = true
	for _, z in ipairs(ZONES) do
		allSeen = allSeen and seenZones[z] == true
	end
	check(
		"generateur : 6 zones parcourues, chaines valides, obstacles et animaux propres a chaque zone",
		validAll and allSeen
	)
	check("sommeil : aucune espece de Desert, Canyon violet, Neige dans les pools de course", not dormantSeen)
	for _, zone in ipairs(ZONES) do
		local seen = {}
		for seed = 1, 6 do
			for _, ap in ipairs(Spawner.plan(zone, seed * 977, 600, AnimalConfig.Animals) or {}) do
				seen[ap.Species] = true
			end
		end
		local all = true
		for _, s in ipairs(Catalog.byIsland(zone)) do
			if not seen[s.Id] then
				all = false
				print("  jamais apparue : " .. s.Id)
			end
		end
		check(zone .. " : toutes ses especes apparaissent", all)
	end
end

-- 5. Hub, Levels ---------------------------------------------------------------------------------------------------------------
do
	local order = {}
	for _, zone in ipairs(Hub.Zones) do
		table.insert(order, zone.Id)
	end
	check(
		"Hub : zones 1 a 5 = iles de progression (renommees par rang)",
		table.concat({ table.unpack(order, 1, 5) }, ",") == table.concat(ISLANDS, ",")
	)
	check(
		"Hub : plus aucune zone en sommeil",
		Hub.zoneById("Desert") == nil and Hub.zoneById("PurpleCanyon") == nil and Hub.zoneById("Snow") == nil
	)
	local known, monotone = true, true
	for i, zone in ipairs(Hub.Zones) do
		if i > 1 and (zone.Cost <= Hub.Zones[i - 1].Cost or zone.Upgrades <= Hub.Zones[i - 1].Upgrades) then
			monotone = false
		end
		for _, id in ipairs(zone.Species) do
			local c = Catalog.get(id)
			if AnimalConfig.Animals[id] == nil or c == nil or Islands.ofZone(c.Island) ~= zone.Id then
				known = false
			end
		end
	end
	check("Hub : chaque espece d'une zone est de l'ile de la zone", known)
	check(
		"Hub : couts et ameliorations strictement croissants (couts v95 : x8 a x10)",
		monotone
			and Hub.zoneById("Glacier").Cost == 10000
			and Hub.zoneById("Polar").Cost == 16000
			and Hub.zoneById("Antique").Cost == 24000
	)
	check(
		"Hub : enclos par zone inchanges (4, 3, 4)",
		#Hub.zoneById("Glacier").Species == 4
			and #Hub.zoneById("Polar").Species == 3
			and #Hub.zoneById("Antique").Species == 4
	)
	local byId = {}
	for _, island in ipairs(Levels.Islands) do
		byId[island.Id] = island
	end
	for _, island in ipairs(ISLANDS) do
		local def = byId[island]
		check(island .. " : Levels.Islands, 5 niveaux", def ~= nil and #def.Levels == 5 and def.Levels[5].Id == 5)
		local okOrder, seen = #(Levels.UnlockOrder[island] or {}) >= 3, {}
		for _, id in ipairs(Levels.UnlockOrder[island] or {}) do
			local c = Catalog.get(id)
			if c == nil or Islands.ofZone(c.Island) ~= island or seen[id] then
				okOrder = false
			end
			seen[id] = true
		end
		check(island .. " : ordre de deblocage = especes distinctes de l’ile", okOrder)
	end
end

-- 6. Tables de progression ------------------------------------------------------------------------------------------------------
local function speciesOfIsland(island: string)
	local out = {}
	for _, zone in ipairs(Islands.zonesOf(island)) do
		for _, s in ipairs(Catalog.byIsland(zone)) do
			table.insert(out, s)
		end
	end
	return out
end
local function maxState(island: string, bossDone: boolean)
	local species = speciesOfIsland(island)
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
check(
	"Antique : 13 especes (Olympe + Grande Muraille, Chameau compris), modelisees",
	#speciesOfIsland("Antique") == 13 and Tables.modeledSpecies("Antique") == 13
)
for _, island in ipairs(ISLANDS) do
	local t = Tables.Legacy[island]
	check(
		island .. " : table presente, valide, 5 niveaux",
		t ~= nil and t.Id == island and #t.Levels == 5 and #Objectives.validateIsland(t) == 0
	)
	if t then
		local last, bossOnlyAtEnd = t.Levels[5], true
		bossOnlyAtEnd = last.Objectives[#last.Objectives].Kind == "BossDefeated"
		for i = 1, 4 do
			for _, o in ipairs(t.Levels[i].Objectives) do
				if o.Kind == "BossDefeated" then
					bossOnlyAtEnd = false
				end
			end
		end
		check(island .. " : boss final requis au niveau 5, et seulement la", bossOnlyAtEnd)
		local n, reachable = #speciesOfIsland(island), true
		for _, level in ipairs(t.Levels) do
			check(island .. " niveau " .. level.Id .. " : nom", type(level.Name) == "string" and #level.Name > 0)
			for _, o in ipairs(level.Objectives) do
				if (o.Kind == "SpeciesDiscovered" or o.Kind == "SpeciesCaptured") and o.Target > n then
					reachable = false
				end
				if Objectives.PER_RUN[o.Kind] and o.Kind ~= "CleanRuns" and o.Target > 1 then
					reachable = false
				end
			end
		end
		check(island .. " : cibles atteignables avec l’etat disponible", reachable)
		local full = maxState(island, false)
		local allButBoss = true
		for i = 1, 4 do
			allButBoss = allButBoss and Objectives.levelStatus(t.Levels[i], full).Done
		end
		check(island .. " : niveaux 1 a 4 atteignables", allButBoss)
		check(
			island .. " : niveau 5 = tout sauf le boss, boss obligatoire",
			Objectives.doneExcept(t.Levels[5], full, "BossDefeated") and not Objectives.islandStatus(t, full).Complete
		)
		check(island .. " : boss vaincu => ile terminee", Objectives.islandStatus(t, maxState(island, true)).Complete)
		local empty = maxState(island, false)
		empty.SpeciesDiscovered, empty.SpeciesCaptured = 0, 0
		check(
			island .. " : sans espece de l’ile, niveau 1 non termine",
			not Objectives.levelStatus(t.Levels[1], empty).Done
		)
	end
end
check(
	"tables des iles en sommeil retirees de la chaine",
	Tables.Islands.Desert == nil and Tables.Islands.PurpleCanyon == nil and Tables.Islands.Snow == nil
)
-- conversion par rang des quotas : Glacier = ancien Desert, Polar = ancien Canyon violet, Antique = ancienne Neige (= Desert)
do
	local function kinds(level): string
		local out = {}
		for _, o in ipairs(level.Objectives) do
			table.insert(out, o.Kind .. ":" .. tostring(o.Target) .. ":" .. tostring(o.Min))
		end
		return table.concat(out, ",")
	end
	local G, P, A = Tables.Legacy.Glacier, Tables.Legacy.Polar, Tables.Legacy.Antique
	for i = 1, 5 do
		check(
			"Antique niveau " .. i .. " : memes quotas que Glacier (rang 5 = ancienne Neige = ancien Desert)",
			kinds(A.Levels[i]) == kinds(G.Levels[i])
		)
	end
	check(
		"Glacier : explorations 3, 6, 9, 14, 20 (quotas de l'ancienne ile 3)",
		G.Levels[1].Objectives[1].Target == 3
			and G.Levels[4].Objectives[1].Target == 14
			and G.Levels[5].Objectives[1].Target == 20
	)
	check(
		"Polar : 1500 m puis 2000 m, 3 explorations sans seconde chance (ancienne ile 4)",
		P.Levels[3].Objectives[4].Min == 1500
			and P.Levels[4].Objectives[2].Min == 2000
			and P.Levels[4].Objectives[3].Kind == "CleanRuns"
	)
	check(
		"noms de niveau du document V2",
		G.Levels[1].Name == "Contreforts"
			and P.Levels[5].Name == "L’ours polaire ancestral"
			and A.Levels[5].Name == "L’hydre ancestrale"
	)
end

-- 7. Boss : un boss final par ile, deblocage chaine, Antique = boss final ------------------------------------------------------
local FINALS = {
	Savanna = "LionAncestral",
	Jungle = "AnacondaAncestral",
	Glacier = "EagleAncestral",
	Polar = "PolarBearAncestral",
	Antique = "HydraAncestral",
}
local function trophyOf(id: string): string
	return LionBoss.BOSSES[id].Reward.Trophy
end
for _, island in ipairs(ISLANDS) do
	check(island .. " : boss final " .. FINALS[island], BossRoster.final(island) == FINALS[island])
	local boss = LionBoss.BOSSES[FINALS[island]]
	check(
		island .. " : boss final configure, espece du Dex de l’ile, monture connue",
		boss ~= nil
			and boss.Island == island
			and Dex.speciesById(boss.Species) ~= nil
			and Islands.ofZone((Dex.speciesById(boss.Species) :: any).Island) == island
			and AnimalConfig.Animals[boss.Species] ~= nil
	)
	local list = BossRoster.list(island)
	check(
		island .. " : 3 boss aux niveaux 3, 4, 5 (final au niveau 5)",
		#list == 3 and list[1].Level == 3 and list[3].Level == 5
	)
	if boss then
		check(island .. " : le boss final ouvre l’ile suivante", boss.Reward.Unlocks == Islands.next(island))
		local solvable = true
		for _, phase in ipairs(boss.Phases) do
			for _, spec in ipairs(phase.Pattern) do
				if spec.Kind == "trial" then
					for _, need in ipairs(spec.Steps) do
						solvable = solvable and LionBoss.REINFORCEMENT[need] ~= nil
					end
				end
			end
		end
		check(island .. " : epreuves resolubles (renfort pour chaque categorie)", solvable)
	end
	if island ~= "Savanna" then
		local final = FINALS[island]
		local none = BossRoster.next(island, function()
			return false
		end, trophyOf, {})
		local allTrophies = {}
		for _, e in ipairs(list) do
			table.insert(allTrophies, trophyOf(e.Boss))
		end
		local rid, rstatus = BossRoster.next(island, function(level)
			return level <= 5
		end, trophyOf, allTrophies)
		check(
			island .. " : aucun boss avant les niveaux, rejeu du final apres toutes les victoires",
			none == nil and rid == final and rstatus == "replay"
		)
	end
end
check(
	"Antique : boss final du jeu (Hydre ancestrale), n'ouvre rien",
	LionBoss.BOSSES.HydraAncestral.Reward.Unlocks == nil and LionBoss.BOSSES.HydraAncestral.Name == "Hydre ancestrale"
)
check(
	"Antique : Minotaure alpha (Olympe) et Kirin ancestral (Grande Muraille) aux niveaux 3 et 4",
	LionBoss.BOSSES.MinotaurAlpha.Species == "Minotaur" and LionBoss.BOSSES.KirinAncestral.Species == "Kirin"
)
check(
	"sommeil : Oryx, Puma, Panthere des neiges ancestraux conserves, n'ouvrent plus rien",
	LionBoss.BOSSES.OryxAncestral ~= nil
		and LionBoss.BOSSES.PumaAncestral ~= nil
		and LionBoss.BOSSES.SnowPantherAncestral ~= nil
		and LionBoss.BOSSES.OryxAncestral.Reward.Unlocks == nil
		and LionBoss.BOSSES.SnowPantherAncestral.Reward.Unlocks == nil
)
do
	local data = Profile.default()
	for _, island in ipairs({ "Jungle", "Glacier", "Polar", "Antique", "Olympus", "GreatWall", "Desert" }) do
		check(island .. " : fermee au depart", not Access.isOpen(island, data))
	end
	check("depart : seule la Savane", table.concat(Access.zones(GameConfig, data), ",") == "Savanna")
	local opened = { "Savanna" }
	for _, island in ipairs(ISLANDS) do
		local r = LionBoss.applyVictory(data, GameConfig, FINALS[island])
		local nextIsland = Islands.next(island)
		check(island .. " : victoire finale => " .. tostring(nextIsland), r.Unlocks == nextIsland)
		if nextIsland then
			for _, z in ipairs(Islands.zonesOf(nextIsland)) do
				table.insert(opened, z)
			end
			check(
				nextIsland .. " : zones ouvertes = " .. table.concat(opened, ","),
				Access.isOpen(nextIsland, data)
					and table.concat(Access.zones(GameConfig, data), ",") == table.concat(opened, ",")
			)
		end
	end
	check(
		"Antique ouverte : Olympe et Grande Muraille en course",
		Access.isOpen("Olympus", data) and Access.isOpen("GreatWall", data)
	)
	check(
		"trophees et iles conserves par l'assainissement",
		#Profile.sanitize(data).Trophies == 5 and #Profile.sanitize(data).UnlockedIslands == 4
	)
	local cfg = Access.config(GameConfig, { JungleUnlocked = true, UnlockedIslands = { "Jungle", "Glacier" } })
	check(
		"course : zones ouvertes seulement (Savane, Jungle, Glacier, puis Savane)",
		Segments.zoneAtIndex(0, cfg) == "Savanna"
			and Segments.zoneAtIndex(GameConfig.ZoneSegments, cfg) == "Jungle"
			and Segments.zoneAtIndex(2 * GameConfig.ZoneSegments, cfg) == "Glacier"
			and Segments.zoneAtIndex(3 * GameConfig.ZoneSegments, cfg) == "Savanna"
	)
end

-- 8. CONVERSION DES SAUVEGARDES PAR RANG (profils types) ----------------------------------------------------------------------
local function entry(n: number)
	return {
		Explorations = n,
		Captures = n,
		BestRides = 3,
		CoinsEarned = n * 100,
		RunMax = { DistinctAnimals = 4, Distance = n * 50, Swaps = 2, Survival = 30, CleanRuns = 1 },
	}
end
local function has(list, v): boolean
	return table.find(list or {}, v) ~= nil
end
-- Profil A : nouveau joueur
do
	local p = Profile.sanitize(Profile.default())
	check(
		"A nouveau : aucune ile ouverte, aucune conversion",
		#p.UnlockedIslands == 0 and table.concat(Access.zones(GameConfig, p), ",") == "Savanna"
	)
end
-- Profil B : Savane terminee (Lion), Jungle en cours
do
	local raw = {
		Version = 2,
		JungleUnlocked = true,
		UnlockedIslands = { "Jungle" },
		Trophies = { "LionAncestral" },
		IslandStats = { Savanna = entry(20), Jungle = entry(5) },
	}
	local p = Profile.sanitize(raw)
	check(
		"B Jungle : inchange (Jungle ouverte, rien d'autre)",
		table.concat(p.UnlockedIslands, ",") == "Jungle"
			and table.concat(Access.zones(GameConfig, p), ",") == "Savanna,Jungle"
			and p.IslandStats.Glacier == nil
	)
end
-- Profil C : Anaconda vaincu (ancienne ile 3 Desert ouverte et entamee)
do
	local raw = {
		Version = 2,
		JungleUnlocked = true,
		UnlockedIslands = { "Jungle", "Desert" },
		Trophies = { "LionAncestral", "AnacondaAncestral" },
		HubZones = { "Savanna", "Jungle", "Desert" },
		IslandStats = { Savanna = entry(20), Jungle = entry(40), Desert = entry(7) },
		CapturedSpecies = { "Buffalo", "Fennec", "Jackal" },
		Variants = { "Buffalo_Base", "Fennec_Base", "Jackal_Base" },
	}
	local p = Profile.sanitize(raw)
	check(
		"C : Desert garde (archives), Glacier ajoute (rang 3)",
		has(p.UnlockedIslands, "Desert") and has(p.UnlockedIslands, "Glacier")
	)
	check(
		"C : aucun gain gratuit (ni Polar ni Antique)",
		not has(p.UnlockedIslands, "Polar") and not has(p.UnlockedIslands, "Antique")
	)
	check(
		"C : zones de course = Savane, Jungle, Glacier (Desert en sommeil)",
		table.concat(Access.zones(GameConfig, p), ",") == "Savanna,Jungle,Glacier" and not Access.isOpen("Desert", p)
	)
	check(
		"C : compteurs Desert -> Glacier (memes valeurs, archive gardee)",
		p.IslandStats.Glacier ~= nil
			and p.IslandStats.Glacier.Explorations == 7
			and p.IslandStats.Glacier.CoinsEarned == 700
			and p.IslandStats.Desert.Explorations == 7
	)
	check(
		"C : Jungle et Savane inchangees",
		p.IslandStats.Jungle.Explorations == 40 and p.IslandStats.Savanna.Explorations == 20
	)
	check(
		"C : zone du bateau Desert -> Glacier (rang du bateau inchange)",
		has(p.HubZones, "Glacier")
			and has(p.HubZones, "Desert")
			and Hub.tier(p.HubZones) == Hub.tier({ "Savanna", "Jungle", "Desert" }) + 1
			and Hub.tier(p.HubZones) == 3
	)
	check(
		"C : especes et variantes du Desert conservees",
		has(p.CapturedSpecies, "Fennec") and has(p.Variants, "Jackal_Base")
	)
	check(
		"C : especes du Desert ne comptent pour aucune ile active",
		IslandProgress.state(p, "Glacier", false).SpeciesCaptured == 0
			and IslandProgress.islandOfSpecies("Fennec") == "Desert"
	)
	check(
		"C : conversion idempotente",
		(function()
			local q = Profile.sanitize(p)
			return #q.UnlockedIslands == #p.UnlockedIslands
				and #q.HubZones == #p.HubZones
				and q.IslandStats.Glacier.Explorations == 7
		end)()
	)
	local ok =
		Profile.validateTransition(Profile.sanitize({ Version = 2, UnlockedIslands = { "Jungle", "Desert" } }), p)
	check("C : transition valide (aucune liste ne retrecit)", ok)
	check(
		"C : rien n'est gagne en trophee ou animal",
		#p.Trophies == 2 and not Islands.legacyCleared("Glacier", p.Trophies)
	)
end
-- Profil D : ancien joueur avance (les 3 anciennes iles ouvertes, Oryx et Puma vaincus, Neige en cours)
do
	local raw = {
		Version = 2,
		JungleUnlocked = true,
		UnlockedIslands = { "Jungle", "Desert", "PurpleCanyon", "Snow" },
		Trophies = { "LionAncestral", "AnacondaAncestral", "OryxAncestral", "PumaAncestral" },
		ExclusiveAnimals = { "LionAncestral", "AnacondaAncestral", "OryxAncestral", "PumaAncestral" },
		IslandStats = { Desert = entry(25), PurpleCanyon = entry(22), Snow = entry(3) },
	}
	local p = Profile.sanitize(raw)
	check(
		"D : Glacier, Polar, Antique ouverts (rangs 3, 4, 5)",
		has(p.UnlockedIslands, "Glacier") and has(p.UnlockedIslands, "Polar") and has(p.UnlockedIslands, "Antique")
	)
	check("D : 6 zones de course", table.concat(Access.zones(GameConfig, p), ",") == table.concat(ZONES, ","))
	check(
		"D : compteurs par rang (Glacier 25, Polar 22, Antique 3)",
		p.IslandStats.Glacier.Explorations == 25
			and p.IslandStats.Polar.Explorations == 22
			and p.IslandStats.Antique.Explorations == 3
	)
	check(
		"D : iles 3 et 4 terminees par rang (Oryx, Puma), Antique non",
		Islands.legacyCleared("Glacier", p.Trophies)
			and Islands.legacyCleared("Polar", p.Trophies)
			and not Islands.legacyCleared("Antique", p.Trophies)
	)
	check(
		"D : trophees et animaux exclusifs anciens conserves, aucun nouveau",
		#p.Trophies == 4 and #p.ExclusiveAnimals == 4 and not has(p.Trophies, "EagleAncestral")
	)
end
-- Profil E : profil deja partiellement converti (Glacier joue ET archive Desert) : maximum par champ, jamais d'addition
do
	local raw = {
		Version = 2,
		UnlockedIslands = { "Jungle", "Desert", "Glacier" },
		IslandStats = { Desert = entry(10), Glacier = { Explorations = 4, Captures = 30, CoinsEarned = 50 } },
	}
	local p = Profile.sanitize(raw)
	check(
		"E : maximum par champ (10 explorations, 30 captures), pas de somme",
		p.IslandStats.Glacier.Explorations == 10
			and p.IslandStats.Glacier.Captures == 30
			and p.IslandStats.Glacier.CoinsEarned == 1000
	)
	check(
		"E : Glacier present une seule fois",
		(function()
			local n = 0
			for _, v in ipairs(p.UnlockedIslands) do
				if v == "Glacier" then
					n += 1
				end
			end
			return n == 1
		end)()
	)
end
-- Profil F : sauvegarde stockee ancienne + session courante convertie : la fusion garde tout
do
	local stored = {
		Version = 2,
		JungleUnlocked = true,
		UnlockedIslands = { "Jungle", "Desert" },
		IslandStats = { Desert = entry(9) },
	}
	local mine = Profile.sanitize(stored)
	mine.IslandStats.Glacier.Explorations = 12 -- le joueur a joue sur Glacier depuis
	local merged = SaveMerge.merge(Profile, mine, stored)
	check(
		"F : fusion : Desert et Glacier gardes, compteur Glacier = 12",
		merged ~= nil
			and has(merged.UnlockedIslands, "Desert")
			and has(merged.UnlockedIslands, "Glacier")
			and merged.IslandStats.Glacier.Explorations == 12
	)
end
-- Access robuste sur une donnee brute non assainie (ancien id seul)
check(
	"Access : ancien deblocage brut (Snow) => Antique ouverte",
	Access.isOpen("Antique", { UnlockedIslands = { "Snow" } })
		and Access.isOpen("Olympus", { UnlockedIslands = { "Snow" } })
		and not Access.isOpen("Snow", { UnlockedIslands = { "Snow" } })
)
-- Compteurs d'especes de l'Antique : les deux regions comptent
do
	local d = Profile.default()
	IslandProgress.markSeen(d, "Deer")
	IslandProgress.markSeen(d, "Panda")
	IslandProgress.recordCapture(d, "Antique", "Horse", 2, 30)
	local st = IslandProgress.state(d, "Antique", false)
	check(
		"Antique : Olympe et Grande Muraille comptent (3 rencontrees, 1 capturee)",
		st.SpeciesDiscovered == 3 and st.SpeciesCaptured == 1 and st.Captures == 1
	)
end

print(string.format("raceislands : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
