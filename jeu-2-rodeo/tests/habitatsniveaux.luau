-- Tests Lune : habitats et passages de niveau (Jeu-2-Rodeo-IMPL-HABITATS-NIVEAUX.md).
-- 1. courbe de cout allegee ; 2. objectifs « ameliorations d'habitats » et « habitat X au niveau N » ; 3. tables des 25
-- niveaux (explorations NON reduites, intro de la Savane legere) ; 4. bot des 25 niveaux qui paie habitats et zones avec
-- ses pieces (atteignabilite, goulot <= 15 %) ; 5. effets d'habitat branches avec plafonds (frolement, vol plane, actions
-- du niveau 7, niveau 6 par famille, effets retires jamais produits) ; 6. textes reformules ; 7. sauvegardes ; 8. libelles.
local process = require("@lune/process")
local fs = require("@lune/fs")
local ZooIncome = require("../src/ReplicatedStorage/WildRush/ZooIncome")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local ZooSave = require("../src/ReplicatedStorage/WildRush/ZooSave")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")
local Perks = require("../src/ReplicatedStorage/WildRush/HabitatPerks")
local PerkRuntime = require("../src/ReplicatedStorage/WildRush/PerkRuntime")
local Rules = require("../src/ReplicatedStorage/WildRush/Rules")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local Animals = require("../src/ReplicatedStorage/WildRush/AnimalConfig").Animals
local Objectives = require("../src/ReplicatedStorage/WildRush/Objectives")
local Tables = require("../src/ReplicatedStorage/WildRush/ProgressionTables")
local IslandProgress = require("../src/ReplicatedStorage/WildRush/IslandProgress")
local LevelRewards = require("../src/ReplicatedStorage/WildRush/LevelRewards")
local SpawnProgression = require("../src/ReplicatedStorage/WildRush/SpawnProgression")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local Islands = require("../src/ReplicatedStorage/WildRush/Islands")
local Dex = require("../src/ReplicatedStorage/WildRush/Dex")
local Hub = require("../src/ReplicatedStorage/WildRush/Hub")
local HubGuide = require("../src/ReplicatedStorage/WildRush/HubGuide")
local ZooUIModel = require("../src/ReplicatedStorage/WildRush/ZooUIModel")
local QuestModel = require("../src/StarterPlayer/StarterPlayerScripts/QuestModel")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- 1. COURBE DE COUT ---------------------------------------------------------------------------------------------------
local CF = { [2] = 1, [3] = 2, [4] = 3, [5] = 4.5, [6] = 6.5, [7] = 9, [8] = 13, [9] = 18 }
do
	local same, total = true, 0
	for l = 2, 9 do
		same = same and ZooIncome.COST_FACTOR[l] == CF[l]
		total += ZooIncome.COST_FACTOR[l]
	end
	check("COST_FACTOR = 1, 2, 3, 4,5, 6,5, 9, 13, 18", same)
	check("total x57 la base (au lieu de x103,5)", total == 57)
	local costs = {}
	for l = 2, 9 do
		table.insert(costs, Habitats.upgradeCost("Buffalo", l))
	end
	check(
		"Buffle (Commun, Savane) : 80,160,240,360,520,720,1040,1440",
		table.concat(costs, ",") == "80,160,240,360,520,720,1040,1440"
	)
	local sum = function(id)
		local s = 0
		for l = 2, 9 do
			s += Habitats.upgradeCost(id, l)
		end
		return s
	end
	check(
		"totaux 1 -> 9 : Commun 4 560, Rare 11 400, Epique 18 240",
		sum("Zebra") == 4560 and sum("Elephant") == 11400 and sum("Lion") == 18240
	)
	-- jamais plus cher qu'avant, cout strictement croissant pour chaque espece
	local OLD = { [2] = 1, [3] = 2, [4] = 3.5, [5] = 6, [6] = 10, [7] = 16, [8] = 25, [9] = 40 }
	local cheaper, increasing = true, true
	for _, sp in ipairs(ZooData.Species) do
		local prev = 0
		for l = 2, 9 do
			local c = ZooIncome.upgradeCost(sp.Id, l)
			local old = ZooIncome.UPGRADE_BASE[sp.Class] * (ZooIncome.COST_ISLAND[sp.Island] or 4) * OLD[l]
			if c > math.floor(old / 10 + 0.5) * 10 then
				cheaper = false
			end
			if c <= prev then
				increasing = false
			end
			prev = c
		end
	end
	check("117 especes : jamais plus cher qu'avant (niveaux 2-3 identiques, 4-9 moins chers)", cheaper)
	check("117 especes : cout strictement croissant du niveau 2 au niveau 9", increasing)
	check("Objectives.MAX_HABITAT_LEVEL = Habitats.MAX_LEVEL", Objectives.MAX_HABITAT_LEVEL == Habitats.MAX_LEVEL)
end

-- 2. OBJECTIFS D'HABITAT ----------------------------------------------------------------------------------------------
do
	local up = { Kind = "HabitatUpgrades", Target = 8 }
	local st = { HabitatLevels = { 3, 3, 2, 1, 1 } }
	local h, t, d = Objectives.progress(up, st)
	check("HabitatUpgrades : somme (niveau - 1) = 5/8", h == 5 and t == 8 and not d)
	st.HabitatLevels = { 3, 3, 2, 2, 2, 2 }
	h, _, d = Objectives.progress(up, st)
	check("HabitatUpgrades : 8/8 valide", h == 8 and d)
	h = Objectives.progress(up, { HabitatLevels = { 0 / 0, -5, 99, "x" } })
	check("HabitatUpgrades : valeurs invalides bornees (NaN ignore, -5 -> 0, 99 -> 8)", h == 8)
	h = Objectives.progress(up, {})
	check("HabitatUpgrades : etat sans habitats = 0", h == 0)
	local lv = { Kind = "HabitatLevel", Species = "Elephant", Target = 3 }
	h, t, d = Objectives.progress(lv, { HabitatBySpecies = { Elephant = 2, Buffalo = 9 } })
	check("HabitatLevel : niveau de l'espece seule (2/3)", h == 2 and t == 3 and not d)
	h, _, d = Objectives.progress(lv, { HabitatBySpecies = { Elephant = 5 } })
	check("HabitatLevel : au-dessus = valide, plafonne a la cible", h == 3 and d)
	h = Objectives.progress(lv, { HabitatBySpecies = {} })
	check("HabitatLevel : espece non capturee = 0", h == 0)
	h = Objectives.progress(lv, { HabitatBySpecies = { Elephant = 0 / 0 } })
	check("HabitatLevel : NaN = 0", h == 0)
	local errs = Objectives.validateIsland({
		Levels = {
			{ Objectives = { { Kind = "HabitatLevel", Target = 3 } } },
			{ Objectives = { { Kind = "HabitatLevel", Species = "Elephant", Target = 12 } } },
			{
				Objectives = {
					{ Kind = "HabitatLevel", Species = "Elephant", Target = 3 },
					{ Kind = "HabitatUpgrades", Target = 4 },
				},
			},
		},
	})
	check("validateIsland : HabitatLevel sans espece ou niveau > 9 refuse, le reste accepte", #errs == 2)
	local status = Objectives.levelStatus({ Objectives = { lv } }, { HabitatBySpecies = { Elephant = 1 } })
	check("levelStatus : l'espece est transmise a l'affichage", status.Items[1].Species == "Elephant")
	-- IslandProgress : seules les especes de l'ile comptent
	local data = Profile.default()
	local s2 = IslandProgress.state(data, "Savanna", false, { Buffalo = 3, Elephant = 2, Gorilla = 9 })
	local h2 = Objectives.progress({ Kind = "HabitatUpgrades", Target = 99 }, s2)
	check("IslandProgress : ameliorations de l'ile seulement (Gorille exclu) = 3", h2 == 3)
	check(
		"IslandProgress : HabitatBySpecies de l'ile",
		s2.HabitatBySpecies.Buffalo == 3 and s2.HabitatBySpecies.Gorilla == nil
	)
end

-- 3. TABLES DES 25 NIVEAUX --------------------------------------------------------------------------------------------
local function objectiveOf(level, kind)
	for _, o in ipairs(level.Objectives) do
		if o.Kind == kind then
			return o
		end
	end
	return nil
end
local EXPL_AFTER = { -- IMPL-RETOURS3-EXPLORATIONS : explorations NON reduites par ce lot (1 298 au total)
	Savanna = { 2, 7, 18, 52, 112 },
	Jungle = { 20, 53, 100, 161, 260 },
	Glacier = { 20, 53, 100, 170, 260 },
	Polar = { 22, 67, 121, 200, 308 },
	Antique = { 24, 74, 144, 232, 358 },
}
local SIGNATURE = { -- habitat nomme : niveau 2 et niveau 4 de chaque ile
	Savanna = { [2] = { "Buffalo", 2 }, [4] = { "Elephant", 3 } },
	Jungle = { [2] = { "Gorilla", 3 }, [4] = { "Hippo", 4 } },
	Glacier = { [2] = { "Goat", 3 }, [4] = { "Yak", 4 } },
	Polar = { [2] = { "Seal", 3 }, [4] = { "Walrus", 5 } },
	Antique = { [2] = { "Horse", 3 }, [4] = { "Tortoise", 5 } },
}
local UPGRADES5 = { Savanna = 20, Jungle = 26, Glacier = 26, Polar = 28, Antique = 30 }
do
	local total, exploOk, sigOk, monoOk, reachOk, upOk = 0, true, true, true, true, true
	for _, id in ipairs(Islands.Order) do
		local t = Tables.Islands[id]
		check(id .. " : table valide", #Objectives.validateIsland(t) == 0)
		local prev = 0
		for i = 1, 5 do
			local e = objectiveOf(t.Levels[i], "Explorations")
			exploOk = exploOk and e ~= nil and e.Target == EXPL_AFTER[id][i]
			total += (e and e.Target or 0) - (i > 1 and EXPL_AFTER[id][i - 1] or 0)
			local up = objectiveOf(t.Levels[i], "HabitatUpgrades")
			if up then
				monoOk = monoOk and up.Target >= prev
				prev = up.Target
			end
			local sig = SIGNATURE[id][i]
			local hl = objectiveOf(t.Levels[i], "HabitatLevel")
			if sig then
				sigOk = sigOk and hl ~= nil and hl.Species == sig[1] and hl.Target == sig[2]
				-- l'espece nommee est de l'ile et peut apparaitre a ce niveau (sinon l'objectif serait impossible)
				reachOk = reachOk
					and hl ~= nil
					and IslandProgress.islandOfSpecies(hl.Species) == id
					and SpawnProgression.discoverable(hl.Species, i)
			else
				sigOk = sigOk and hl == nil
			end
		end
		local up5 = objectiveOf(t.Levels[5], "HabitatUpgrades")
		upOk = upOk and up5 ~= nil and up5.Target == UPGRADES5[id]
	end
	check("explorations inchangees par ce lot (cibles v103)", exploOk)
	check("1 298 explorations au total (aucune baisse)", total == 1298)
	check("habitat nomme aux niveaux 2 et 4 de chaque ile (Buffle 2, Elephant 3, ...)", sigOk)
	check("habitat nomme : espece de l'ile, disponible a ce niveau (SpawnProgression)", reachOk)
	check("ameliorations demandees jamais en baisse d'un niveau a l'autre", monoOk)
	check("niveau 5 : 20 / 26 / 26 / 28 / 30 ameliorations", upOk)
	-- intro : Savane 1 a 3 demandent AU PLUS une amelioration simple (Buffle niveau 2, possede des le depart, 80 pieces)
	local needed = 0
	for i = 1, 3 do
		for _, o in ipairs(Tables.Savanna.Levels[i].Objectives) do
			if o.Kind == "HabitatUpgrades" then
				needed = math.max(needed, o.Target)
			elseif o.Kind == "HabitatLevel" then
				needed = math.max(needed, o.Target - 1)
				check("Savane 1-3 : l'habitat demande est le Buffle (espece de depart)", o.Species == "Buffalo")
			elseif o.Kind == "HabitatsAtLevel" then
				needed = math.max(needed, o.Target * (o.Min - 1))
			end
		end
	end
	check("Savane 1-3 : au plus UNE amelioration simple", needed == 1 and Habitats.upgradeCost("Buffalo", 2) == 80)
	check(
		"Savane 1 : aucun objectif d'habitat",
		objectiveOf(Tables.Savanna.Levels[1], "HabitatLevel") == nil
			and objectiveOf(Tables.Savanna.Levels[1], "HabitatUpgrades") == nil
	)
end

-- 4. BOT DES 25 NIVEAUX : habitats et zones payes avec ses propres pieces ---------------------------------------------
-- Meme joueur regulier que tests/explorations.luau (distances en boucle, une capture nouvelle par course parmi les especes
-- que SpawnProgression fait apparaitre), mais ses pieces sont COMPTEES : gain par course = 60 % de la moyenne economy_sim
-- (prudent : il depense aussi ailleurs), + recompenses de niveau ; il paie la zone de chaque ile (Hub) puis les
-- ameliorations demandees, seulement s'il a de quoi. Compare au meme bot qui paie sans compter.
local PATTERN = { 120, 650, 1100, 1700, 2300, 3200, 4200, 900 }
local COINS = { Savanna = 146, Jungle = 508, Glacier = 630, Polar = 1547, Antique = 1849 }
local SHARE = 0.6
local speciesOf = {}
for _, sp in ipairs(Dex.Species) do
	local id = Islands.ofZone(sp.Island)
	if id then
		speciesOf[id] = speciesOf[id] or {}
		table.insert(speciesOf[id], sp.Id)
	end
end
local zoneCost = {}
for _, z in ipairs(Hub.Zones) do
	zoneCost[z.Island or z.Id] = z.Cost
end

local function playAll(counted: boolean)
	local purse = 0
	local result = {}
	local prevId
	for _, id in ipairs(Islands.Order) do
		local data = Profile.default()
		data.LevelClaimed = {}
		data.Seen, data.CapturedSpecies, data.Variants = {}, {}, {}
		local habitat, boss, runs = {}, false, 0
		local spent = 0
		if counted and (zoneCost[id] or 0) > 0 then
			while purse < zoneCost[id] do -- il manque de quoi ouvrir la zone : il rejoue l'ile precedente
				purse += COINS[prevId] * SHARE
				runs += 1
			end
			purse -= zoneCost[id]
		end
		local function current()
			for i = 1, 5 do
				if not LevelRewards.isClaimed(data, id, i) then
					return i
				end
			end
			return 6
		end
		local function ctx()
			return {
				islands = { id },
				tables = Tables.Islands,
				state = function()
					return IslandProgress.state(data, id, boss, habitat)
				end,
			}
		end
		local function pay(name)
			local lv = habitat[name] or 1
			local c = Habitats.upgradeCost(name, lv + 1)
			if not c or (counted and purse < c) then
				return false
			end
			if counted then
				purse -= c
			end
			spent += c
			habitat[name] = lv + 1
			return true
		end
		local function owned(name)
			return table.find(data.CapturedSpecies, name) ~= nil
		end
		local function upgrades()
			local n = 0
			for name, lv in pairs(habitat) do
				if IslandProgress.islandOfSpecies(name) == id then
					n += lv - 1
				end
			end
			return n
		end
		local perLevel = { 0, 0, 0, 0, 0 }
		while current() <= 5 and runs < 4000 do
			local level = current()
			runs += 1
			perLevel[level] += 1
			local d = PATTERN[(runs - 1) % #PATTERN + 1]
			local captured = false
			for _, name in ipairs(speciesOf[id]) do
				if SpawnProgression.available(name, d, level) then
					IslandProgress.markSeen(data, name)
					if not captured and not owned(name) then
						IslandProgress.recordCapture(data, id, name, 1, 0)
						habitat[name] = habitat[name] or 1
						captured = true
					end
				end
			end
			if runs % 4 == 0 and #data.CapturedSpecies > 0 then
				local name = data.CapturedSpecies[(math.floor(runs / 4) - 1) % #data.CapturedSpecies + 1]
				table.insert(data.Variants, name .. "_V" .. tostring(runs))
			end
			IslandProgress.recordRunEnd(data, id, {
				Distance = d,
				DistinctAnimals = math.min(12, math.floor(d / 400) + 1),
				Swaps = math.floor(d / 300),
				Duration = math.floor(d / 40),
				Coins = COINS[id],
				MinDistance = Tables.minExploreDistance(id, level),
			})
			purse += COINS[id] * SHARE
			if Tables.countsAsExploration(id, level, d) then
				IslandProgress.recordExploration(data, id)
			end
			for _, o in ipairs(Tables.Islands[id].Levels[level].Objectives) do
				if o.Kind == "HabitatLevel" and owned(o.Species) then
					while (habitat[o.Species] or 1) < o.Target and pay(o.Species) do
					end
				end
			end
			for _, o in ipairs(Tables.Islands[id].Levels[level].Objectives) do
				if o.Kind == "HabitatUpgrades" then
					while upgrades() < o.Target do
						local best, bestCost
						for name, lv in pairs(habitat) do
							local c = IslandProgress.islandOfSpecies(name) == id
								and lv < 9
								and Habitats.upgradeCost(name, lv + 1)
							if c and (bestCost == nil or c < bestCost or (c == bestCost and name < best)) then
								best, bestCost = name, c
							end
						end
						if not best or not pay(best) then
							break
						end
					end
				end
			end
			if level == 5 and Objectives.doneExcept(Tables.Islands[id].Levels[5], ctx().state(), "BossDefeated") then
				boss = true
			end
			for _, g in ipairs(LevelRewards.process(data, ctx())) do
				purse += g.Coins
			end
		end
		result[id] = { Done = current() == 6, Runs = runs, Spent = spent, PerLevel = perLevel }
		prevId = id
	end
	return result
end

do
	local free = playAll(false)
	local paid = playAll(true)
	local totFree, totPaid, allDone, goulot = 0, 0, true, true
	for _, id in ipairs(Islands.Order) do
		local f, p = free[id], paid[id]
		totFree += f.Runs
		totPaid += p.Runs
		allDone = allDone and f.Done and p.Done
		local share = (p.Runs - f.Runs) / f.Runs
		goulot = goulot and share <= 0.15
		print(
			string.format(
				"  bot %s : %d courses (paye sans compter) / %d (avec ses pieces, +%.1f %%), habitats %d pieces",
				id,
				f.Runs,
				p.Runs,
				100 * share,
				p.Spent
			)
		)
	end
	check("bot : les 25 niveaux atteignables (habitats compris), avec ou sans compter ses pieces", allDone)
	check("bot : habitats et zones finances au rythme des courses (goulot <= 15 % par ile)", goulot)
	check(
		"bot : 1 400 a 1 750 courses pour les 25 niveaux (" .. totPaid .. ", ~70-88 h a 3 min)",
		totPaid >= 1400 and totPaid <= 1750
	)
	check("bot : Savane 2 demande l'habitat Buffle niveau 2 (80 pieces)", paid.Savanna.Spent >= 80)
	-- audit v106 : aucun niveau TRIVIAL (retours v95 R12 / v98 S4 « niveau 1 -> 2 trop vite ») : courses jouees par niveau
	local trivial, lines = {}, {}
	for _, id in ipairs(Islands.Order) do
		local pl = paid[id].PerLevel
		table.insert(lines, id .. " " .. table.concat(pl, "/"))
		for lv = 1, 5 do
			-- plancher : 2 courses au niveau 1 de la Savane (intro), 4 ensuite, et au moins 8 sur les iles suivantes
			local floor = id == "Savanna" and (lv == 1 and 2 or 4) or 8
			if pl[lv] < floor then
				table.insert(trivial, id .. lv .. "=" .. pl[lv])
			end
		end
	end
	print("  courses par niveau (avec ses pieces) : " .. table.concat(lines, " ; "))
	check("bot : aucun niveau trivial (" .. table.concat(trivial, ",") .. ")", #trivial == 0)
end

-- 5. EFFETS D'HABITAT BRANCHES ----------------------------------------------------------------------------------------
local function perkAt(id, level)
	return PerkRuntime.sanitize(id, Perks.effectsAt(id, level))
end
do
	-- SafeCollision (Autruche 5) : marge laterale bornee, a pleine vitesse seulement
	local o5, o4 = perkAt("Ostrich", 5), perkAt("Ostrich", 4)
	local top = Rules.speed(Animals.Ostrich.Speed, math.huge, GameConfig)
	check("frolement : Autruche niveau 5 a pleine vitesse = 0,35 stud", PerkRuntime.grazeWidth(o5, top, top) == 0.35)
	check("frolement : sous 85 % de la vitesse plafond = 0", PerkRuntime.grazeWidth(o5, top * 0.8, top) == 0)
	check("frolement : niveau 4 = 0", PerkRuntime.grazeWidth(o4, top, top) == 0)
	check(
		"frolement : entrees hostiles = 0",
		PerkRuntime.grazeWidth(o5, 0 / 0, top) == 0
			and PerkRuntime.grazeWidth(o5, top, 0) == 0
			and PerkRuntime.grazeWidth(nil, top, top) == 0
			and PerkRuntime.grazeWidth({ SafeCollision = "oui" }, top, top) == 0
	)
	check("hitCfg : marge nulle = config d'origine", PerkRuntime.hitCfg(GameConfig, 0) == GameConfig)
	local hc = PerkRuntime.hitCfg(GameConfig, 1e9)
	check(
		"hitCfg : marge hostile bornee a 0,35, longueur inchangee",
		math.abs(hc.Hitbox.BodyHalfWidth - (GameConfig.Hitbox.BodyHalfWidth - 0.35)) < 1e-9
			and hc.Hitbox.BodyHalfLength == GameConfig.Hitbox.BodyHalfLength
			and hc.Hitbox.Tolerance == GameConfig.Hitbox.Tolerance
			and hc.FieldHalf == GameConfig.FieldHalf
	)
	check(
		"hitCfg : mis en cache, config d'origine intacte",
		PerkRuntime.hitCfg(GameConfig, 0.35) == hc and GameConfig.Hitbox.BodyHalfWidth == 1.3
	)
	-- obstacle : choc franc toujours mortel ; frolement lateral pardonne
	local mount = Animals.Ostrich
	local obstacle = { X = 0, Z = 0, W = 2, D = 2, H = 3 }
	local edge = obstacle.W / 2
		+ GameConfig.Hitbox.BodyHalfWidth * Rules.bodyScale(mount, GameConfig)
		- GameConfig.Hitbox.Tolerance
		- 0.1
	check(
		"obstacle de face : mortel avec ou sans avantage",
		Rules.obstacleHit(0, 0, 0, obstacle, hc, mount) and Rules.obstacleHit(0, 0, 0, obstacle, GameConfig, mount)
	)
	check(
		"obstacle frole (0,1 stud de recouvrement lateral) : mortel sans avantage, pardonne avec",
		Rules.obstacleHit(edge, 0, 0, obstacle, GameConfig, mount)
			and not Rules.obstacleHit(edge, 0, 0, obstacle, hc, mount)
	)
	local deep = edge - 0.5
	check(
		"obstacle a 0,6 stud de recouvrement : mortel meme avec l'avantage (borne)",
		Rules.obstacleHit(deep, 0, 0, obstacle, hc, mount)
	)
	-- animal : impact central toujours mortel, longueur de la fenetre de choc inchangee
	local spec = { X = 0, Z = 0, Name = "Zebra" }
	check("animal de face : mortel avec l'avantage", Rules.animalHit(0, 0, mount, spec, Animals.Zebra, hc))
	local _, l0 = Rules.animalHitHalf(mount, Animals.Zebra, GameConfig)
	local _, l1 = Rules.animalHitHalf(mount, Animals.Zebra, hc)
	check("animal : fenetre de choc frontal inchangee", l0 == l1)
	local w0 = Rules.animalHitHalf(mount, Animals.Zebra, GameConfig)
	local w1 = Rules.animalHitHalf(mount, Animals.Zebra, hc)
	check("animal : marge laterale reduite mais coeur conserve (> 0,5 stud)", w1 < w0 and w1 > 0.5)
	-- les 3 causes de mort restent les seules et entieres : aucun avantage ne rend « invincible »
	local allBools = true
	for _, sp in ipairs(ZooData.Species) do
		local e = Perks.effectsAt(sp.Id, 9)
		if e.LowerPerches or e.SmashElephants or e.WaterSpeedBonus ~= 0 then
			allBools = false
			print("effet retire encore produit : " .. sp.Id)
		end
	end
	check("effets retires (perchoirs, ecraser les elephants, vitesse dans l'eau) produits par aucune espece", allBools)
	-- DiveSteady (Vautour 5) : vol plane x1,15 ; le niveau 6 (famille volante, x1,25) le depasse ; borne 1,5
	local v5, v6 = perkAt("Vulture", 5), perkAt("Vulture", 6)
	local lo5, lo6 = PerkRuntime.leapOpts(v5), PerkRuntime.leapOpts(v6)
	check(
		"vol plane : Vautour niveau 5 = x1,15",
		lo5 ~= nil and math.abs(lo5.DistanceMult - 1.15) < 1e-9 and lo5.RangeMult == 1
	)
	check("vol plane : niveau 6 = x1,25 (max, pas de cumul)", lo6 ~= nil and math.abs(lo6.DistanceMult - 1.25) < 1e-9)
	check("vol plane : Vautour niveau 4 = aucune option", PerkRuntime.leapOpts(perkAt("Vulture", 4)) == nil)
	check(
		"vol plane : borne par LIMITS.JumpDistanceMult",
		PerkRuntime.leapOpts({ DiveSteady = true, JumpDistanceMult = 99 }).DistanceMult == Perks.LIMITS.JumpDistanceMult
	)
	-- Vautour 2 : lasso cible (branche) ; Elephant 5 : charge bornee
	local tr = PerkRuntime.targetRangeMults({ Vulture = perkAt("Vulture", 2) })
	check("Vautour niveau 2 : lasso cible x1,2", tr ~= nil and math.abs(tr.Vulture - 1.2) < 1e-9)
	check(
		"Elephant niveau 5 : charge a l'atterrissage bornee (2 s), absente au niveau 4",
		PerkRuntime.chargeDuration(perkAt("Elephant", 5)) == 2
			and PerkRuntime.chargeDuration(perkAt("Elephant", 4)) == nil
	)
	-- niveau 7 : chaque action est declenchee par le serveur ; niveau 6 : avantage de famille ; niveaux fixes 4 / 8 / 9
	local wired, family, fixed = true, true, true
	local KIND_EFFECT = {
		Magnet = function(e)
			return e.AirMagnet == true
		end,
		Lasso = function(e)
			return e.LassoRangeMult == 1.25 and not e.LassoAirOnly
		end,
		AirLasso = function(e)
			return e.LassoRangeMult == 1.5 and e.LassoAirOnly == true
		end,
		Jump = function(e)
			return e.JumpDistanceMult == 1.25
		end,
		Smash = function(e)
			return e.SmashObstacles == true
		end,
	}
	for _, sp in ipairs(ZooData.Species) do
		local list = Perks.levels(sp.Id)
		local a = list[7].Effects.CoinBonusAction
		if not Perks.WIRED_ACTIONS[a] then
			wired = false
			print("niveau 7 non branche : " .. sp.Id .. " " .. tostring(a))
		end
		if not Perks.Exceptions[sp.Id] then
			local kind = Perks.FAMILY_LEVEL6[sp.Group]
			if not (kind and KIND_EFFECT[kind](list[6].Effects)) then
				family = false
				print("niveau 6 hors famille : " .. sp.Id)
			end
		end
		if
			list[4].Effects.TicketMult ~= 1.5
			or list[8].Effects.RareMult ~= 2
			or not (list[9].Effects.ExtraRareVariants == 1 or (list[9].Effects.CoinBonusPerRide or 0) > 0)
		then
			fixed = false
		end
	end
	check("niveau 7 : action declenchee en course pour les 117 especes", wired)
	check("niveau 6 : avantage de la famille (aimant, lasso, saut, casse) pour les especes generiques", family)
	check("niveaux communs 4 (+50 % billets), 8 (rares x2), 9 (variante rare ou pieces) presents", fixed)
	check(
		"11 familles couvertes par le niveau 6",
		(function()
			for g in pairs(ZooData.Groups) do
				if not Perks.FAMILY_LEVEL6[g] then
					return false
				end
			end
			return true
		end)()
	)
end

-- 6. TEXTES : reformules, sans la mention « tels quels » ---------------------------------------------------------------
do
	local src = fs.readFile("src/ReplicatedStorage/WildRush/HabitatPerks.lua")
	check(
		"HabitatPerks : plus de mention « tels quels » ni « reproduits »",
		not src:find("tels quels", 1, true) and not src:find("reproduit", 1, true)
	)
	local clean = true
	for _, sp in ipairs(ZooData.Species) do
		for _, e in ipairs(Perks.levels(sp.Id)) do
			for _, old in ipairs({
				"cavalcade",
				"s’énerve",
				"Obtiens",
				"percheront",
				"dans l'eau",
				"rivières",
				"piqué",
			}) do
				if e.Text:find(old, 1, true) then
					clean = false
					print("ancienne formulation : " .. sp.Id .. " " .. e.Level .. " : " .. e.Text)
				end
			end
		end
	end
	check("aucune ancienne formulation (cavalcade, s'énerve, Obtiens, perchoirs, eau, rivieres, pique)", clean)
end

-- 7. SAUVEGARDES --------------------------------------------------------------------------------------------------------
do
	-- un habitat deja au niveau 9 (paye a l'ancien prix) reste au niveau 9, rien n'est rembourse ni repaye
	local saved = {
		version = 1,
		habitats = {
			Buffalo = { level = 9, decor = {}, style = "safari" },
			Elephant = { level = 5, decor = {}, style = "safari" },
		},
		inventory = {},
		cash = 1234,
		lastTick = 1700000000,
		ticket = 0,
	}
	local state = ZooSave.deserialize(saved, 1700000000)
	check(
		"sauvegarde : niveaux acquis conserves (9 et 5)",
		state.habitats.Buffalo.level == 9 and state.habitats.Elephant.level == 5
	)
	check("sauvegarde : caisse du zoo intacte (aucun remboursement)", state.cash == 1234)
	local res = Habitats.upgrade(state, "Elephant", 10000)
	check(
		"amelioration suivante au nouveau prix (Elephant 5 -> 6 : 1 300)",
		res.ok and res.cost == 1300 and res.coins == 8700 and state.habitats.Elephant.level == 6
	)
	check("niveau 9 : plus d'amelioration (jamais refacture)", not Habitats.canUpgrade(state, "Buffalo", 1e9).ok)
	-- niveaux deja valides sous les anciennes regles (sans aucune amelioration) : restent valides, rien repaye
	local data = { Coins = 0, LevelClaimed = { Savanna = { ["1"] = true, ["2"] = true, ["3"] = true, ["4"] = true } } }
	local st = {
		Explorations = 60,
		SpeciesCaptured = 8,
		SpeciesDiscovered = 9,
		BossDefeated = false,
		RunMax = {},
		RunCounts = { Distance = {}, Swaps = {} },
		HabitatLevels = {},
		HabitatBySpecies = {},
		VariantsDiscovered = 0,
		CoinsEarned = 0,
	}
	local g = LevelRewards.process(data, {
		islands = { "Savanna" },
		tables = Tables.Islands,
		state = function()
			return st
		end,
	})
	check(
		"sauvegarde : Savane 1-4 validees sans habitat restent validees, rien verse ni retire",
		#g == 0
			and data.Coins == 0
			and LevelRewards.isClaimed(data, "Savanna", 2)
			and LevelRewards.isClaimed(data, "Savanna", 4)
	)
	-- profil sans les nouveaux champs (HabitatBySpecies absent) : aucun plantage, objectif a 0
	local h = Objectives.progress({ Kind = "HabitatLevel", Species = "Buffalo", Target = 2 }, { HabitatLevels = { 2 } })
	check("ancien etat sans HabitatBySpecies : 0, sans erreur", h == 0)
end

-- 8. LIBELLES (carte, fin de course, guide du bateau, fiche d'habitat) --------------------------------------------------
do
	local lv = { Kind = "HabitatLevel", Species = "Elephant", SpeciesName = "Éléphant", Target = 3, Have = 1 }
	local up = { Kind = "HabitatUpgrades", Target = 8, Have = 5 }
	check("QuestModel : habitat nomme", QuestModel.formatObjective(lv) == "Habitat Éléphant niveau 3 : 1/3")
	check("QuestModel : ameliorations", QuestModel.formatObjective(up) == "Améliorations d’habitats : 5/8")
	check("HubGuide : habitat nomme", HubGuide.shortObjective(lv) == "Habitat Éléphant au niveau 3 1/3")
	check("HubGuide : ameliorations", HubGuide.shortObjective(up) == "Améliore 8 fois tes habitats de l’île 5/8")
	check(
		"HubGuide : sans nom affiche, repli sur l'identifiant",
		HubGuide.shortObjective({ Kind = "HabitatLevel", Species = "Hippo", Target = 4 }):find("Hippo", 1, true) ~= nil
	)
	local tr = HubGuide.tracker(
		{ Level = { Objectives = { { Kind = "Explorations", Target = 5, Have = 5, Done = true }, up } } },
		{}
	)
	check(
		"HubGuide : objectif d'habitat = bouton Zoo",
		tr.Target == "Zoo" and tr.Text:find("Améliore", 1, true) ~= nil
	)
	local tr2 = HubGuide.tracker({ Level = { Objectives = { { Kind = "Explorations", Target = 5, Have = 1 } } } }, {})
	check("HubGuide : objectif de course = bouton Jouer (inchange)", tr2.Target == "Play")
	local objs = { up, lv }
	check(
		"ZooUIModel : fiche de l'Elephant = son objectif nomme",
		ZooUIModel.habitatGoal(objs, "Elephant") == "Objectif de l’île : niveau 3 (1/3)"
	)
	check(
		"ZooUIModel : autre espece de l'ile = ameliorations",
		ZooUIModel.habitatGoal(objs, "Zebra", "Savanna", IslandProgress.islandOfSpecies)
			== "Objectif de l’île : 5/8 améliorations d’habitats"
	)
	check(
		"ZooUIModel : espece d'une autre ile = rien",
		ZooUIModel.habitatGoal(objs, "Gorilla", "Savanna", IslandProgress.islandOfSpecies) == nil
	)
	check(
		"ZooUIModel : objectifs valides ou absents = rien",
		ZooUIModel.habitatGoal({ { Kind = "HabitatUpgrades", Target = 2, Have = 2, Done = true } }, "Zebra") == nil
			and ZooUIModel.habitatGoal(nil, "Zebra") == nil
	)
end

print(string.format("habitatsniveaux : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
