-- Tests Lune du lot 4 : 25 niveaux V2, recompenses de niveau (LevelClaimed), migration des sauvegardes.
local process = require("@lune/process")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")
local IslandProgress = require("../src/ReplicatedStorage/WildRush/IslandProgress")
local Objectives = require("../src/ReplicatedStorage/WildRush/Objectives")
local Tables = require("../src/ReplicatedStorage/WildRush/ProgressionTables")
local LevelRewards = require("../src/ReplicatedStorage/WildRush/LevelRewards")
local Islands = require("../src/ReplicatedStorage/WildRush/Islands")
local Dex = require("../src/ReplicatedStorage/WildRush/Dex")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- 1. Tables : 25 niveaux, valides, monotones, atteignables -----------------------------------------------------------------
local speciesCount = {}
for _, sp in ipairs(Dex.Species) do
	local id = Islands.ofZone(sp.Island)
	speciesCount[id] = (speciesCount[id] or 0) + 1
end
local total = 0
for _, id in ipairs(Islands.Order) do
	local t = Tables.Islands[id]
	check(id .. " : table V2 (5 niveaux numerotes)", t ~= nil and #t.Levels == 5 and t.Levels[5].Id == 5)
	total += #t.Levels
	check(id .. " : table valide", #Objectives.validateIsland(t) == 0)
	-- monotonie : une meme sorte d'objectif ne baisse jamais d'un niveau au suivant (cible, puis seuil)
	local last = {}
	local monotone, thresholdsOk, boss = true, true, 0
	for i, level in ipairs(t.Levels) do
		for _, o in ipairs(level.Objectives) do
			local key = o.Kind .. ":" .. tostring(o.Min or 0)
			local prev = last[o.Kind]
			if prev and (o.Target < prev.Target and (o.Min or 0) <= prev.Min) then
				monotone = false
			end
			last[o.Kind] = { Target = o.Target, Min = o.Min or 0 }
			if o.Kind == "RunDistance" and not table.find(Profile.RUN_DISTANCES, o.Min) then
				thresholdsOk = false
			end
			if o.Kind == "RunSwaps" and not table.find(Profile.RUN_SWAPS, o.Min) then
				thresholdsOk = false
			end
			if o.Kind == "SpeciesDiscovered" or o.Kind == "SpeciesCaptured" then
				if o.Target > (speciesCount[id] or 0) then
					monotone = false
				end
			end
			if o.Kind == "BossDefeated" then
				boss += 1
				check(id .. " : boss uniquement au niveau 5", i == 5)
			end
		end
	end
	check(id .. " : objectifs monotones (jamais plus faciles au niveau suivant) et especes atteignables", monotone)
	check(id .. " : seuils par exploration pris en charge par le profil", thresholdsOk)
	check(id .. " : un seul boss, au niveau 5", boss == 1)
	check(
		id .. " : nombre d’explorations croissant",
		(function()
			local prev = 0
			for _, level in ipairs(t.Levels) do
				for _, o in ipairs(level.Objectives) do
					if o.Kind == "Explorations" then
						if o.Target <= prev then
							return false
						end
						prev = o.Target
					end
				end
			end
			return prev > 0
		end)()
	)
end
check("25 niveaux au total", total == 25)
check(
	"noms de niveau presents",
	Tables.Savanna.Levels[1].Name == "Découverte" and Tables.Antique.Levels[5].Name == "L’hydre ancestrale"
)
-- quelques valeurs du document (section 3)
check(
	-- v103 (« plus d'explorations ») : Savane 2 = 7 explorations cumulees (5 de plus que le niveau 1 au lieu de 3, x1,67)
	-- IMPL-HABITATS-NIVEAUX : l'objectif « 1 habitat au niveau 2 » devient « habitat Buffle au niveau 2 » (le Buffle est
	-- possede des le depart : meme amelioration simple, mais nommee comme dans le jeu de reference)
	"Savane 2 : 7 explorations, habitat Buffle niveau 2 (tables v103 + habitats)",
	(function()
		local ok1, ok2 = false, false
		for _, o in ipairs(Tables.Savanna.Levels[2].Objectives) do
			ok1 = ok1 or (o.Kind == "Explorations" and o.Target == 7)
			ok2 = ok2 or (o.Kind == "HabitatLevel" and o.Target == 2 and o.Species == "Buffalo")
		end
		return ok1 and ok2
	end)()
)
check(
	-- v103 : Antique 5 = 358 explorations cumulees (increments 24/50/70/88/126 au lieu de 22/33/45/50/70) ; pieces inchangees
	"Antique 5 : 358 explorations, 255 000 pieces (tables v103 : explorations relevees, pieces inchangees)",
	(function()
		local a, b = false, false
		for _, o in ipairs(Tables.Antique.Levels[5].Objectives) do
			a = a or (o.Kind == "Explorations" and o.Target == 358)
			b = b or (o.Kind == "CoinsEarned" and o.Target == 255000)
		end
		return a and b
	end)()
)
check(
	"anciennes tables gardees pour la migration",
	Tables.Legacy.Savanna.Levels[1].Objectives[1].Target == 3 and Tables.Legacy.Antique ~= nil
)
check(
	"table recreee a chaque appel (pas de partage)",
	Tables.buildV2("Jungle") ~= Tables.Jungle and Tables.buildV2("Atlantis") == nil
)

-- 2. Recompenses : valeurs et monotonie ------------------------------------------------------------------------------------
check(
	"Savane : 150 / 250 / 400 / 600 / 1500",
	(function()
		local want = { 150, 250, 400, 600, 1500 }
		for i = 1, 5 do
			if LevelRewards.reward("Savanna", i).Coins ~= want[i] then
				return false
			end
		end
		return true
	end)()
)
check(
	"Jungle niveau 1 = 210, Montagne 1 = 285, Antique 5 = 4800",
	LevelRewards.reward("Jungle", 1).Coins == 210
		and LevelRewards.reward("Glacier", 1).Coins == 285
		and LevelRewards.reward("Antique", 5).Coins == 4800
)
check(
	"recompenses croissantes par niveau et par ile",
	(function()
		local lastIsland = 0
		for _, id in ipairs(Islands.Order) do
			local prev = 0
			for i = 1, 5 do
				local c = LevelRewards.reward(id, i).Coins
				if c <= prev then
					return false
				end
				prev = c
			end
			if LevelRewards.reward(id, 1).Coins <= lastIsland then
				return false
			end
			lastIsland = LevelRewards.reward(id, 1).Coins
		end
		return true
	end)()
)
check(
	"caisses : aucune, Amelioree, Rare, Rare, Legendaire",
	(function()
		local want = { nil, "Amelioree", "Rare", "Rare", "Legendaire" }
		for i = 1, 5 do
			if LevelRewards.reward("Polar", i).Crate ~= want[i] then
				return false
			end
		end
		return true
	end)()
)
check(
	"recompense : niveau ou ile invalide = nil",
	LevelRewards.reward("Atlantis", 1) == nil
		and LevelRewards.reward("Savanna", 6) == nil
		and LevelRewards.reward("Savanna", 1.5) == nil
		and LevelRewards.reward("Desert", 1) == nil
)

-- 3. Anti double recompense ------------------------------------------------------------------------------------------------
do
	local data = { Coins = 10 }
	local r = LevelRewards.claim(data, "Jungle", 2)
	check(
		"claim : verse une fois",
		r ~= nil and r.Coins == 350 and data.Coins == 360 and data.LevelCrates["Amelioree@Jungle"] == 1
	)
	check(
		"claim : drapeau LevelClaimed[ile][niveau]",
		LevelRewards.isClaimed(data, "Jungle", 2)
			and data.LevelClaimed.Jungle["2"] == true
			and not LevelRewards.isClaimed(data, "Jungle", 3)
	)
	check(
		"claim : deuxieme appel = rien",
		LevelRewards.claim(data, "Jungle", 2) == nil and data.Coins == 360 and data.LevelCrates["Amelioree@Jungle"] == 1
	)
	for _ = 1, 20 do
		LevelRewards.claim(data, "Jungle", 2)
	end
	check("claim : 20 appels de plus, toujours rien", data.Coins == 360)
	check(
		"claim : niveau invalide ignore",
		LevelRewards.claim(data, "Jungle", 0) == nil
			and LevelRewards.claim(data, "Desert", 1) == nil
			and LevelRewards.claim(nil, "Jungle", 1) == nil
			and data.Coins == 360
	)
	local rich = { Coins = Profile.MAX_COINS - 1 }
	LevelRewards.claim(rich, "Savanna", 5)
	check("claim : pieces plafonnees", rich.Coins == Profile.MAX_COINS)
end

-- process : etat serveur simule ----------------------------------------------------------------------------------------------
local function fullStateOf(data, island, boss, habitats)
	return IslandProgress.state(data, island, boss, habitats)
end
do
	local data = Profile.default()
	data.LevelClaimed = {}
	-- Savane (tables v95 : intro courte) : 2 explorations, 2 captures, une course de 300 m -> niveau 1 seulement
	local st = {
		Explorations = 2,
		SpeciesCaptured = 2,
		SpeciesDiscovered = 2,
		VariantsDiscovered = 0,
		CoinsEarned = 0,
		BossDefeated = false,
		RunMax = {},
		RunCounts = { Distance = { ["300"] = 1 }, Swaps = {} },
		HabitatLevels = {},
	}
	local function ctx()
		return {
			islands = { "Savanna", "Jungle" },
			tables = Tables.Islands,
			state = function(island)
				return island == "Savanna" and st or { Explorations = 0, RunMax = {}, HabitatLevels = {} }
			end,
		}
	end
	local g = LevelRewards.process(data, ctx())
	check("process : niveau 1 verse (150)", #g == 1 and g[1].Level == 1 and data.Coins == 150)
	check("process : idempotent (rappel = rien)", #LevelRewards.process(data, ctx()) == 0 and data.Coins == 150)
	st.Explorations, st.SpeciesDiscovered, st.SpeciesCaptured = 7, 4, 3 -- v103 : Savane 2 = 7 explorations (5 avant)
	st.RunCounts.Distance["500"] = 1
	g = LevelRewards.process(data, ctx())
	check("process : niveau 2 refuse sans habitat niveau 2", #g == 0 and data.Coins == 150)
	-- IMPL-HABITATS-NIVEAUX : habitat Buffle niveau 2 (nomme) ; les listes de niveaux restent pour HabitatUpgrades
	st.HabitatLevels = { 2 }
	st.HabitatBySpecies = { Buffalo = 2 }
	g = LevelRewards.process(data, ctx())
	check(
		"process : niveau 2 verse (250 + caisse Amelioree)",
		#g == 1 and g[1].Level == 2 and data.Coins == 400 and data.LevelCrates["Amelioree@Savanna"] == 1
	)
	-- niveaux enchaines : tout est valide d'un coup, dans l'ordre, une fois chacun
	st.Explorations, st.SpeciesCaptured, st.SpeciesDiscovered = 52, 8, 9 -- v103 : Savane 4 = 52 explorations (35 avant)
	st.RunMax = { DistinctAnimals = 5, CleanRuns = 5 }
	st.RunCounts.Distance["1000"] = 4
	st.VariantsDiscovered = 1
	-- IMPL-HABITATS-NIVEAUX : Savane 4 = habitat Elephant niveau 3 + 8 ameliorations (Buffle 3, Elephant 3, Zebre 3,
	-- Girafe 2, Autruche 2 : 2 + 2 + 2 + 1 + 1 = 8) ; avant : 2 habitats au niveau 2
	st.HabitatLevels = { 3, 3, 3, 2, 2 }
	st.HabitatBySpecies = { Buffalo = 3, Elephant = 3, Zebra = 3, Giraffe = 2, Ostrich = 2 }
	st.BossDefeated = false
	g = LevelRewards.process(data, ctx())
	check(
		"process : niveaux 3 et 4 verses d'un coup",
		#g == 2 and g[1].Level == 3 and g[2].Level == 4 and data.Coins == 400 + 400 + 600
	)
	st.Explorations, st.SpeciesCaptured, st.SpeciesDiscovered = 112, 9, 10 -- v103 : Savane 5 = 112 explorations (70 avant)
	st.RunMax.DistinctAnimals = 6
	st.RunCounts.Distance["1500"] = 3
	st.VariantsDiscovered, st.CoinsEarned = 3, 12000
	-- IMPL-HABITATS-NIVEAUX : Savane 5 = 20 ameliorations d'habitats (19 ici : refuse, puis 20 : accepte hors boss)
	st.HabitatLevels = { 4, 4, 4, 3, 3, 3, 2, 2, 2, 1 } -- 3+3+3+2+2+2+1+1+1 = 18
	check(
		"Savane 5 : incomplet (hors boss) sous 20 ameliorations",
		not Objectives.doneExcept(Tables.Savanna.Levels[5], st, "BossDefeated")
	)
	st.HabitatLevels = { 4, 4, 4, 3, 3, 3, 3, 3, 2, 1 } -- 20
	check(
		"Savane 5 : complet (hors boss) a 20 ameliorations",
		Objectives.doneExcept(Tables.Savanna.Levels[5], st, "BossDefeated")
	)
	check("process : le niveau 5 attend le boss", #LevelRewards.process(data, ctx()) == 0 and data.Coins == 1400)
	st.BossDefeated = true
	g = LevelRewards.process(data, ctx())
	check(
		"process : boss vaincu = niveau 5 (1500 + caisse Legendaire), puis Jungle non commencee",
		#g == 1
			and g[1].Level == 5
			and g[1].Final
			and data.Coins == 2900
			and data.LevelCrates["Legendaire@Savanna"] == 1
	)
	check("process : plus rien ensuite", #LevelRewards.process(data, ctx()) == 0 and data.Coins == 2900)
	-- un niveau ne se paie pas si un precedent n'est pas valide (ordre)
	local d2 = { Coins = 0, LevelClaimed = {} }
	local st2 = {
		Explorations = 99,
		SpeciesCaptured = 10,
		SpeciesDiscovered = 10,
		BossDefeated = true,
		RunMax = { DistinctAnimals = 9, Distance = 5000 },
		RunCounts = { Distance = { ["300"] = 99, ["500"] = 99, ["1000"] = 99, ["1500"] = 99 }, Swaps = {} },
		HabitatLevels = {},
		VariantsDiscovered = 0,
		CoinsEarned = 0,
	}
	local g2 = LevelRewards.process(d2, {
		islands = { "Savanna" },
		tables = Tables.Islands,
		state = function()
			return st2
		end,
	})
	check(
		"process : niveau 2 bloque (habitat) = niveaux 3 a 5 non verses",
		#g2 == 1 and g2[1].Level == 1 and d2.Coins == 150
	)
end

-- 4. Compteurs par exploration (RunDistance x N, RunSwaps x N) ---------------------------------------------------------------
do
	local data = Profile.default()
	for i = 1, 5 do
		IslandProgress.recordRunEnd(
			data,
			"Jungle",
			{ Distance = 2000 + i, Swaps = 8, Duration = 30, DistinctAnimals = 3, Coins = 10 }
		)
	end
	IslandProgress.recordRunEnd(
		data,
		"Jungle",
		{ Distance = 900, Swaps = 2, Duration = 10, DistinctAnimals = 1, Coins = 0 }
	)
	local e = IslandProgress.read(data, "Jungle")
	check(
		"compteurs : 6 explorations, 5 d'au moins 2000 m, 0 de 2500 m",
		e.DistRuns["2000"] == 5 and e.DistRuns["1000"] == 5 and e.DistRuns["2500"] == 0
	)
	check(
		"compteurs : 5 explorations avec 7 et 8 changements, aucune avec 9",
		e.SwapRuns["7"] == 5 and e.SwapRuns["8"] == 5 and e.SwapRuns["9"] == 0
	)
	local state = IslandProgress.state(data, "Jungle", false, nil)
	local obj5 = { Kind = "RunDistance", Min = 2000, Target = 5 }
	check(
		"objectif « 5 explorations de 2000 m » rempli par 5 explorations",
		select(3, Objectives.progress(obj5, state))
	)
	check(
		"objectif « 5 explorations de 2500 m » non rempli",
		not select(3, Objectives.progress({ Kind = "RunDistance", Min = 2500, Target = 5 }, state))
	)
	check(
		"objectif « 3 explorations de 8 changements » rempli",
		select(3, Objectives.progress({ Kind = "RunSwaps", Min = 8, Target = 3 }, state))
	)
	local clean = Profile.sanitize(data)
	check(
		"profil assaini : compteurs conserves",
		clean.IslandStats.Jungle.DistRuns["2000"] == 5 and clean.IslandStats.Jungle.SwapRuns["8"] == 5
	)
	-- ancien profil sans compteurs : derives du meilleur resultat (1 exploration), jamais d'invention
	local old =
		Profile.sanitize({ IslandStats = { Jungle = { Explorations = 9, RunMax = { Distance = 2600, Swaps = 8 } } } })
	check(
		"ancien profil : au moins 1 exploration des seuils deja atteints, 0 au-dela",
		old.IslandStats.Jungle.DistRuns["2500"] == 1
			and old.IslandStats.Jungle.DistRuns["3000"] == 0
			and old.IslandStats.Jungle.SwapRuns["8"] == 1
			and old.IslandStats.Jungle.SwapRuns["9"] == 0
	)
	-- habitats
	local hs = { Kind = "HabitatsAtLevel", Min = 3, Target = 2 }
	local ds = IslandProgress.state(data, "Jungle", false, { Gorilla = 3, Hippo = 4, Buffalo = 9, Tiger = 2 })
	check(
		"habitats : seuls ceux de l'ile au niveau demande comptent (Buffle de Savane exclu)",
		(function()
			local have = Objectives.progress(hs, ds)
			return have == 2
		end)()
	)
end

-- 5. Migration ---------------------------------------------------------------------------------------------------------------
do
	local old = Profile.sanitize({
		Version = 2,
		Coins = 123,
		Explorations = 12,
		Discovered = { "Buffalo", "Zebra", "Elephant", "Giraffe", "Lion", "Ostrich" },
		CapturedSpecies = { "Buffalo", "Zebra", "Elephant", "Giraffe", "Lion", "Ostrich" },
		RunMax = { DistinctAnimals = 4, Distance = 0, Swaps = 0 },
	})
	check("ancienne sauvegarde : LevelClaimed absent (a migrer)", old.LevelClaimed == nil)
	check(
		"nouveau profil : LevelClaimed vide (rien a migrer)",
		Profile.default().LevelClaimed ~= nil and next(Profile.default().LevelClaimed) == nil
	)
	local ctx = {
		islands = Islands.Order,
		legacy = Tables.Legacy,
		state = function(island)
			return IslandProgress.state(old, island, false, nil)
		end,
		cleared = function()
			return false
		end,
	}
	local coins = old.Coins
	check("migration : executee", LevelRewards.migrate(old, ctx) == true)
	-- ancienne regle : savane niveau 1 (3 expl., 2 especes), 2 (5, 4), 3 (5 decouvertes, 3 captures) valides, niveau 4 non
	check(
		"migration : niveaux deja valides gardes (Savane 1 a 3)",
		LevelRewards.isClaimed(old, "Savanna", 1)
			and LevelRewards.isClaimed(old, "Savanna", 2)
			and LevelRewards.isClaimed(old, "Savanna", 3)
	)
	check(
		"migration : niveau non valide non marque, autres iles vides",
		not LevelRewards.isClaimed(old, "Savanna", 4) and not LevelRewards.isClaimed(old, "Jungle", 1)
	)
	check(
		"migration : AUCUNE recompense (pieces et caisses inchangees)",
		old.Coins == coins and next(old.LevelCrates) == nil
	)
	check("migration : une seule fois", LevelRewards.migrate(old, ctx) == false)
	-- apres migration, le niveau suivant se gagne normalement, les anciens ne repaient pas
	local g = LevelRewards.process(old, {
		islands = { "Savanna" },
		tables = Tables.Islands,
		state = function()
			return {
				Explorations = 12,
				SpeciesDiscovered = 6,
				SpeciesCaptured = 6,
				RunMax = { DistinctAnimals = 4 },
				HabitatLevels = {},
			}
		end,
	})
	check("apres migration : les niveaux migres ne repaient pas", #g == 0 and old.Coins == coins)
	-- ile terminee (boss vaincu) : tous les niveaux valides, sans recompense
	local done = { Coins = 0 }
	LevelRewards.migrate(done, {
		islands = Islands.Order,
		legacy = Tables.Legacy,
		state = function()
			return { RunMax = {} }
		end,
		cleared = function(island)
			return island == "Jungle"
		end,
	})
	check(
		"migration : ile terminee = 5 niveaux valides, sans pieces",
		LevelRewards.isClaimed(done, "Jungle", 5)
			and LevelRewards.isClaimed(done, "Jungle", 1)
			and not LevelRewards.isClaimed(done, "Glacier", 1)
			and done.Coins == 0
	)
end

-- 6. Sauvegarde : assainissement et fusion monotone -----------------------------------------------------------------------------
do
	local mine = Profile.sanitize({
		LevelClaimed = { Savanna = { ["1"] = true, ["2"] = true }, Jungle = { ["1"] = true } },
		LevelCrates = { Rare = 2 },
	})
	check(
		"profil : LevelClaimed conserve",
		mine.LevelClaimed.Savanna["2"] == true and mine.LevelClaimed.Jungle["1"] == true and mine.LevelCrates.Rare == 2
	)
	local hostile = Profile.sanitize({
		LevelClaimed = { Savanna = { ["1"] = true, ["99"] = true, ["x"] = true, ["3"] = "oui" }, [""] = {}, Bad = 5 },
		LevelCrates = { Rare = -4, [""] = 1 },
	})
	check(
		"profil : donnees hostiles assainies",
		hostile.LevelClaimed.Savanna["1"] == true
			and hostile.LevelClaimed.Savanna["99"] == nil
			and hostile.LevelClaimed.Savanna["x"] == nil
			and hostile.LevelClaimed.Savanna["3"] == nil
			and hostile.LevelClaimed.Bad == nil
			and hostile.LevelCrates.Rare == nil
	)
	local stored = Profile.sanitize({
		LevelClaimed = { Savanna = { ["1"] = true, ["3"] = true }, Polar = { ["1"] = true } },
		LevelCrates = { Rare = 1, Legendaire = 1 },
	})
	local merged = SaveMerge.merge(Profile, mine, stored)
	check(
		"fusion : union des niveaux valides (jamais retires)",
		merged.LevelClaimed.Savanna["1"]
			and merged.LevelClaimed.Savanna["2"]
			and merged.LevelClaimed.Savanna["3"]
			and merged.LevelClaimed.Jungle["1"]
			and merged.LevelClaimed.Polar["1"]
	)
	check("fusion : caisses = maximum par palier", merged.LevelCrates.Rare == 2 and merged.LevelCrates.Legendaire == 1)
	local fresh = Profile.sanitize({})
	local merged2 = SaveMerge.merge(Profile, fresh, stored)
	check(
		"fusion : session non migree + stocke migre = les drapeaux du stocke survivent",
		merged2.LevelClaimed ~= nil and merged2.LevelClaimed.Savanna["3"] == true
	)
	local merged3 = SaveMerge.merge(Profile, fresh, Profile.sanitize({}))
	check("fusion : deux profils non migres restent non migres", merged3.LevelClaimed == nil)
	local ok, reasons = Profile.validateTransition(stored, mine)
	check("transition : un niveau valide qui disparait est refuse", not ok and #reasons >= 1)
	check("transition : pas de perte = valide", (Profile.validateTransition(mine, merged)))
	-- compteurs de fusion
	local a = Profile.sanitize({ IslandStats = { Jungle = { Explorations = 3, DistRuns = { ["1000"] = 2 } } } })
	local b =
		Profile.sanitize({ IslandStats = { Jungle = { Explorations = 5, DistRuns = { ["1000"] = 1, ["1500"] = 4 } } } })
	local m = SaveMerge.merge(Profile, a, b)
	-- audit v97 : compteurs monotones a l'assainissement (4 explorations >= 1 500 m ont aussi atteint 1 000 m) : b vaut
	-- donc 1000 = 4 ; la fusion reste le maximum par seuil (max(2, 4) = 4)
	check(
		"fusion : DistRuns = maximum par seuil",
		m.IslandStats.Jungle.DistRuns["1000"] == 4
			and m.IslandStats.Jungle.DistRuns["1500"] == 4
			and m.IslandStats.Jungle.Explorations == 5
	)
end

print(string.format("levelsv2 : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
