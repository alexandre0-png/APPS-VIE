-- Tests Lune des retours v103 (« Mets plus d'EXPLORATIONS pour passer les etapes ») :
-- cibles d'explorations relevees par niveau, exploration VALIDE (seuil de distance croissant par ile et par niveau),
-- bot qui joue les 25 niveaux avec les vraies tables (apparition tardive des especes comprise), sauvegardes conservees.
-- Chiffres et simulation : tools/economy_sim.py --section levels ; doc obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-RETOURS3-EXPLORATIONS.md.
local process = require("@lune/process")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local IslandProgress = require("../src/ReplicatedStorage/WildRush/IslandProgress")
local Objectives = require("../src/ReplicatedStorage/WildRush/Objectives")
local Tables = require("../src/ReplicatedStorage/WildRush/ProgressionTables")
local LevelRewards = require("../src/ReplicatedStorage/WildRush/LevelRewards")
local SpawnProgression = require("../src/ReplicatedStorage/WildRush/SpawnProgression")
local MissionCycle = require("../src/ReplicatedStorage/WildRush/MissionCycle")
local Islands = require("../src/ReplicatedStorage/WildRush/Islands")
local Dex = require("../src/ReplicatedStorage/WildRush/Dex")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local function explorationsOf(level): number
	for _, o in ipairs(level.Objectives) do
		if o.Kind == "Explorations" then
			return o.Target
		end
	end
	return 0
end

-- 1. Cibles : avant (tables v95) / apres (v103) ---------------------------------------------------------------------------
-- Cumuls par ile AVANT ce lot (IMPL-RETOURS-V95, section Progression) : reference figee ici pour mesurer la hausse.
local BEFORE = {
	Savanna = { 2, 5, 12, 35, 70 },
	Jungle = { 18, 40, 70, 105, 160 },
	Glacier = { 18, 40, 70, 110, 160 },
	Polar = { 20, 50, 85, 130, 190 },
	Antique = { 22, 55, 100, 150, 220 },
}
-- Cumuls APRES (economy_sim.LEVELS) : increments x1,1 au niveau 1 des iles 2-5, ~x1,5 / x1,55 / x1,75 / x1,8 aux niveaux
-- 2 / 3 / 4 / 5 ; Savane 1 inchange (intro rapide voulue).
local AFTER = {
	Savanna = { 2, 7, 18, 52, 112 },
	Jungle = { 20, 53, 100, 161, 260 },
	Glacier = { 20, 53, 100, 170, 260 },
	Polar = { 22, 67, 121, 200, 308 },
	Antique = { 24, 74, 144, 232, 358 },
}
local totalBefore, totalAfter = 0, 0
for _, id in ipairs(Islands.Order) do
	local t = Tables.Islands[id]
	local same, ratiosOk, l1Ok = true, true, true
	for i = 1, 5 do
		local now = explorationsOf(t.Levels[i])
		same = same and now == AFTER[id][i]
		local incNow = now - (i > 1 and explorationsOf(t.Levels[i - 1]) or 0)
		local incBefore = BEFORE[id][i] - (i > 1 and BEFORE[id][i - 1] or 0)
		local r = incNow / incBefore
		if i == 1 then
			-- niveau 1 : inchange en Savane, a peine plus long (x1 a x1,3) ailleurs
			l1Ok = (id == "Savanna" and incNow == 2) or (id ~= "Savanna" and r >= 1 and r <= 1.3)
		elseif r < 1.4 or r > 2.5 then
			ratiosOk = false -- niveaux 2 a 5 : nettement plus d'explorations (ordre x1,5 a x2,5)
		end
	end
	totalBefore += BEFORE[id][5]
	totalAfter += AFTER[id][5]
	check(id .. " : cibles d'explorations v103 (" .. table.concat(AFTER[id], "/") .. ")", same)
	check(id .. " : niveau 1 garde (Savane 2 explorations, autres iles x1 a x1,3)", l1Ok)
	check(id .. " : niveaux 2 a 5 relevees de x1,4 a x2,5 par niveau", ratiosOk)
end
check(
	"total : 800 -> 1 298 explorations comptees (x1,62 ; ~x1,8 en temps avec les courses trop courtes)",
	totalBefore == 800 and totalAfter == 1298
)

-- 2. Exploration valide : seuil croissant ------------------------------------------------------------------------------
-- croissant dans chaque ile, et d'une ile a la suivante a niveau egal (l'ile suivante repart un cran sous le niveau 5 de la
-- precedente : son niveau 1 reste une entree en matiere)
local monotone = true
for k, id in ipairs(Islands.Order) do
	for level = 1, 5 do
		local m = Tables.minExploreDistance(id, level)
		if level > 1 and m < Tables.minExploreDistance(id, level - 1) then
			monotone = false
		end
		if k > 1 and m < Tables.minExploreDistance(Islands.Order[k - 1], level) then
			monotone = false
		end
	end
end
check("seuil d'exploration croissant (niveaux d'une ile ; iles a niveau egal)", monotone)
check("Savane 1 : 150 m (intro : presque toute course compte)", Tables.minExploreDistance("Savanna", 1) == 150)
check(
	"Savane 5 = seuil des missions (300 m)",
	Tables.minExploreDistance("Savanna", 5) == MissionCycle.MIN_EXPLORE_DISTANCE
)
check(
	"Antique 5 : 500 m ; ile terminee (99) = niveau 5 ; niveau 0 = niveau 1",
	Tables.minExploreDistance("Antique", 5) == 500
		and Tables.minExploreDistance("Jungle", 99) == Tables.minExploreDistance("Jungle", 5)
		and Tables.minExploreDistance("Jungle", 0) == Tables.minExploreDistance("Jungle", 1)
)
check(
	"ile inconnue ou en sommeil : aucun filtrage (0 m)",
	Tables.minExploreDistance("Desert", 3) == 0 and Tables.minExploreDistance(nil, 1) == 0
)
check(
	"compte : 149 m non, 150 m oui (Savane 1) ; 5 s de course (40 m) jamais",
	not Tables.countsAsExploration("Savanna", 1, 149)
		and Tables.countsAsExploration("Savanna", 1, 150)
		and not Tables.countsAsExploration("Savanna", 1, 40)
		and not Tables.countsAsExploration("Antique", 5, 499)
)
check(
	"compte : distance invalide refusee (nil, NaN)",
	not Tables.countsAsExploration("Savanna", 1, nil) and not Tables.countsAsExploration("Savanna", 1, 0 / 0)
)
-- chaque objectif « course de X m » d'un niveau est au-dessus du seuil : il compte aussi comme exploration
local distOk = true
for _, id in ipairs(Islands.Order) do
	for i, level in ipairs(Tables.Islands[id].Levels) do
		for _, o in ipairs(level.Objectives) do
			if o.Kind == "RunDistance" and o.Min < Tables.minExploreDistance(id, i) then
				distOk = false
			end
		end
	end
end
check("objectifs de distance >= seuil d'exploration du niveau", distOk)

-- « course sans seconde chance » : meme seuil (MinDistance), sinon comportement d'avant
do
	local data = Profile.default()
	IslandProgress.recordRunEnd(data, "Jungle", { Distance = 120, MinDistance = 300 })
	local a = IslandProgress.read(data, "Jungle").RunMax.CleanRuns
	IslandProgress.recordRunEnd(data, "Jungle", { Distance = 320, MinDistance = 300 })
	local b = IslandProgress.read(data, "Jungle").RunMax.CleanRuns
	IslandProgress.recordRunEnd(data, "Jungle", { Distance = 50 })
	local c = IslandProgress.read(data, "Jungle").RunMax.CleanRuns
	check(
		"CleanRuns : 120 m < 300 m ne compte pas, 320 m compte, sans seuil = 1 m (avant)",
		a == 0 and b == 1 and c == 2
	)
	check("course courte : pieces et records gardes", IslandProgress.read(data, "Jungle").RunMax.Distance == 320)
end

-- 3. Bot : 25 niveaux avec les vraies tables ---------------------------------------------------------------------------
-- Joueur regulier : distances en boucle (une course ratee de 120 m sur 8), une capture d'espece nouvelle par course parmi
-- celles que SpawnProgression fait apparaitre a ce niveau et cette distance, une variante toutes les 4 courses, habitats
-- ameliores au niveau demande, boss tente des que le reste du niveau 5 est fait. Gain par course = moyenne economy_sim.
local PATTERN = { 120, 650, 1100, 1700, 2300, 3200, 4200, 900 }
local COINS = { Savanna = 146, Jungle = 508, Glacier = 630, Polar = 1547, Antique = 1849 }
local speciesOf = {}
for _, sp in ipairs(Dex.Species) do
	local id = Islands.ofZone(sp.Island)
	if id then
		speciesOf[id] = speciesOf[id] or {}
		table.insert(speciesOf[id], sp.Id)
	end
end

local function playIsland(id)
	local data = Profile.default()
	data.LevelClaimed = {}
	data.Seen, data.CapturedSpecies, data.Variants = {}, {}, {}
	local boss, runs, short = false, 0, 0
	local perLevel, countedPerLevel = { 0, 0, 0, 0, 0 }, { 0, 0, 0, 0, 0 }
	local habitat = {}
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
	while current() <= 5 and runs < 2000 do
		local level = current()
		runs += 1
		perLevel[level] += 1
		local d = PATTERN[(runs - 1) % #PATTERN + 1]
		-- especes : rencontre de tout ce qui apparait, capture d'UNE nouvelle espece
		local captured = false
		for _, name in ipairs(speciesOf[id]) do
			if SpawnProgression.available(name, d, level) then
				IslandProgress.markSeen(data, name)
				if not captured and not table.find(data.CapturedSpecies, name) then
					IslandProgress.recordCapture(data, id, name, 1, 0)
					captured = true
				end
			end
		end
		if runs % 4 == 0 and #data.CapturedSpecies > 0 then
			local name = data.CapturedSpecies[(math.floor(runs / 4) - 1) % #data.CapturedSpecies + 1]
			table.insert(data.Variants, name .. "_V" .. tostring(runs))
		end
		local min = Tables.minExploreDistance(id, level)
		IslandProgress.recordRunEnd(data, id, {
			Distance = d,
			DistinctAnimals = math.min(12, math.floor(d / 400) + 1),
			Swaps = math.floor(d / 300),
			Duration = math.floor(d / 40),
			Coins = COINS[id],
			MinDistance = min,
		})
		if Tables.countsAsExploration(id, level, d) then
			IslandProgress.recordExploration(data, id)
			countedPerLevel[level] += 1
		else
			short += 1
		end
		-- habitats demandes par le niveau courant (le bot paie ; IMPL-HABITATS-NIVEAUX : habitat nomme au niveau N, puis
		-- N ameliorations des habitats de l'ile, par l'amelioration la moins chere ; le financement est verifie par
		-- tests/habitatsniveaux.luau et economy_sim --section habitats)
		for _, o in ipairs(Tables.Islands[id].Levels[level].Objectives) do
			if o.Kind == "HabitatsAtLevel" then
				for _, name in ipairs(data.CapturedSpecies) do
					habitat[name] = math.max(habitat[name] or 1, o.Min)
				end
			elseif o.Kind == "HabitatLevel" and table.find(data.CapturedSpecies, o.Species) then
				habitat[o.Species] = math.max(habitat[o.Species] or 1, o.Target)
			end
		end
		for _, o in ipairs(Tables.Islands[id].Levels[level].Objectives) do
			if o.Kind == "HabitatUpgrades" then
				local function total()
					local n = 0
					for _, name in ipairs(data.CapturedSpecies) do
						if IslandProgress.islandOfSpecies(name) == id then
							n += (habitat[name] or 1) - 1
						end
					end
					return n
				end
				while total() < o.Target do
					local best, bestCost
					for _, name in ipairs(data.CapturedSpecies) do
						local lv = habitat[name] or 1
						local c = IslandProgress.islandOfSpecies(name) == id
							and lv < 9
							and Habitats.upgradeCost(name, lv + 1)
						if c and (bestCost == nil or c < bestCost) then
							best, bestCost = name, c
						end
					end
					if not best then
						break
					end
					habitat[best] = (habitat[best] or 1) + 1
				end
			end
		end
		if level == 5 and Objectives.doneExcept(Tables.Islands[id].Levels[5], ctx().state(), "BossDefeated") then
			boss = true -- tentative de boss reussie (economy_sim compte aussi les echecs)
		end
		LevelRewards.process(data, ctx())
	end
	return current() == 6, runs, perLevel, countedPerLevel, short, IslandProgress.read(data, id).Explorations
end

local botTotal = 0
for _, id in ipairs(Islands.Order) do
	local done, runs, perLevel, counted, short, expl = playIsland(id)
	botTotal += runs
	print(
		string.format(
			"  bot %s : %d courses (par niveau %s), %d trop courtes",
			id,
			runs,
			table.concat(perLevel, "/"),
			short
		)
	)
	check(id .. " : le bot finit les 5 niveaux (aucun objectif bloquant)", done)
	check(id .. " : les courses trop courtes ne comptent jamais", expl == runs - short)
	-- les explorations restent l'objectif qui fixe le rythme : le bot a besoin d'au moins l'increment de chaque niveau
	local paced = true
	for i = 1, 5 do
		local inc = AFTER[id][i] - (i > 1 and AFTER[id][i - 1] or 0)
		if counted[i] < inc - 1 then -- -1 : l'exploration qui valide peut basculer au niveau suivant
			paced = false
		end
	end
	check(id .. " : chaque niveau demande au moins ses explorations", paced)
	if id == "Savanna" then
		check("Savane : niveau 1 en 3 courses au plus (intro rapide)", perLevel[1] <= 3)
		check("Savane : niveaux 1 a 3 en moins de 25 courses", perLevel[1] + perLevel[2] + perLevel[3] <= 25)
	end
end
-- bot regulier : ~1 298 explorations + 1 course ratee sur 8 (~1 485) ; economy_sim (joueurs realistes) : ~1 510 courses
check(
	"bot : entre 1 400 et 1 600 courses pour les 25 niveaux (" .. botTotal .. ")",
	botTotal >= 1400 and botTotal <= 1600
)

-- 4. Sauvegardes ------------------------------------------------------------------------------------------------------
do
	-- joueur v95 : Savane 1 a 4 validees avec 35 explorations (ancienne cible du niveau 4, 52 maintenant)
	local data = { Coins = 0, LevelClaimed = { Savanna = { ["1"] = true, ["2"] = true, ["3"] = true, ["4"] = true } } }
	local st = {
		Explorations = 35,
		SpeciesCaptured = 8,
		SpeciesDiscovered = 9,
		BossDefeated = false,
		RunMax = {},
		RunCounts = { Distance = {}, Swaps = {} },
		HabitatLevels = {},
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
		"sauvegarde : niveaux deja valides gardes, rien repaye, rien retire",
		#g == 0 and data.Coins == 0 and LevelRewards.isClaimed(data, "Savanna", 4)
	)
	local have, target =
		Objectives.progress({ Kind = "Explorations", Target = explorationsOf(Tables.Savanna.Levels[5]) }, st)
	check("sauvegarde : niveau 5 en cours = 35/112 (compteur conserve)", have == 35 and target == 112)
	-- joueur en Jungle 2 avec 40 explorations (ancienne cible) : compteur garde, 40/53
	local h2, t2, d2 = Objectives.progress(Tables.Jungle.Levels[2].Objectives[1], { Explorations = 40 })
	check("sauvegarde : Jungle 2 en cours = 40/53, pas valide, rien perdu", h2 == 40 and t2 == 53 and not d2)
end

print(string.format("explorations : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
