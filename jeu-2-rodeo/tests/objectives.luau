-- Tests Lune du moteur V6 (listes d'objectifs obligatoires) et de la table Jungle. Pas de Studio, pas de publication.
local process = require("@lune/process")
local Objectives = require("../src/ReplicatedStorage/WildRush/Objectives")
local Tables = require("../src/ReplicatedStorage/WildRush/ProgressionTables")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local J = Tables.Legacy.Jungle
local function state(t)
	local s = {
		Explorations = 0,
		SpeciesDiscovered = 0,
		SpeciesCaptured = 0,
		VariantsDiscovered = 0,
		CoinsEarned = 0,
		BossDefeated = false,
		Runs = {},
	}
	for k, v in pairs(t) do
		s[k] = v
	end
	return s
end

-- Table : valide, 5 niveaux, effectifs conformes a la spec
check("table Jungle valide", #Objectives.validateIsland(J) == 0)
check("Jungle : 5 niveaux", #J.Levels == 5)
check(
	"noms de niveaux pour les 5 iles de course",
	(function()
		for _, id in ipairs(Tables.Order) do
			for _, level in ipairs(Tables.Legacy[id].Levels) do
				if type(level.Name) ~= "string" or level.Name == "" then
					return false
				end
			end
		end
		return true
	end)()
)
local sizes = { 5, 6, 7, 8, 9 }
local sizesOk = true
for i, n in ipairs(sizes) do
	if #J.Levels[i].Objectives ~= n then
		sizesOk = false
	end
end
check("Jungle : nombre d'objectifs par niveau (5,6,7,8,9)", sizesOk)
check(
	"Jungle niveau 1 : 4 especes decouvertes et 750 pieces",
	J.Levels[1].Objectives[2].Kind == "SpeciesDiscovered"
		and J.Levels[1].Objectives[2].Target == 4
		and J.Levels[1].Objectives[5].Target == 750
)
check("Jungle niveau 5 : boss final requis", J.Levels[5].Objectives[9].Kind == "BossDefeated")
local JFull = Tables.buildJungle(false, false)
check(
	"Jungle (table complete, sans plafond) : 10 especes de l'ile (Anaconda inclus) dans les cibles",
	JFull.Levels[3].Objectives[2].Target == 10
		and JFull.Levels[4].Objectives[2].Target == 10
		and JFull.Levels[5].Objectives[2].Target == 10
		and JFull.Levels[5].Objectives[3].Target == 10
		and JFull.Levels[5].Objectives[2].Kind == "SpeciesDiscovered"
		and JFull.Levels[5].Objectives[4].Min == 10
)
check(
	"Jungle : aucune cible a 9 liee a l'ile",
	(function()
		for _, l in ipairs(J.Levels) do
			for _, o in ipairs(l.Objectives) do
				if
					(o.Kind == "SpeciesDiscovered" or o.Kind == "SpeciesCaptured" or o.Kind == "RunDistinctSpecies")
						and o.Target == 9
					or o.Min == 9
				then
					return false
				end
			end
		end
		return true
	end)()
)

-- Liste obligatoire : tous les objectifs, pas un seul
local L1 = J.Levels[1]
local base = state({
	Explorations = 5,
	SpeciesDiscovered = 4,
	SpeciesCaptured = 3,
	CoinsEarned = 750,
	Runs = { { Completed = true, DistinctAnimals = 4 } },
})
check("niveau 1 : tout valide = termine", Objectives.levelStatus(L1, base).Done)
local missingOne = state({
	Explorations = 5,
	SpeciesDiscovered = 4,
	SpeciesCaptured = 3,
	CoinsEarned = 750,
	Runs = { { Completed = true, DistinctAnimals = 3 } },
})
check("niveau 1 : un seul objectif manquant = pas termine", not Objectives.levelStatus(L1, missingOne).Done)
check(
	"niveau 1 : progression lisible (animaux 0/1)",
	(function()
		local st = Objectives.levelStatus(L1, missingOne)
		for _, it in ipairs(st.Items) do
			if it.Kind == "RunDistinctAnimals" then
				return it.Have == 0 and it.Target == 1 and not it.Done
			end
		end
		return false
	end)()
)

-- Explorations abandonnees : ne comptent pas comme terminees
check(
	"exploration abandonnee ne compte pas pour la distance",
	(function()
		local L = { Objectives = { { Kind = "RunDistance", Min = 1000, Target = 1 } } }
		return not Objectives.levelStatus(L, state({ Runs = { { Completed = false, Distance = 1500 } } })).Done
	end)()
)
check(
	"exploration terminee de 1000 m compte",
	(function()
		local L = { Objectives = { { Kind = "RunDistance", Min = 1000, Target = 1 } } }
		return Objectives.levelStatus(L, state({ Runs = { { Completed = true, Distance = 1000 } } })).Done
	end)()
)

-- Animaux differents dans UNE exploration (pas repartis sur plusieurs)
check(
	"chevaucher 4 animaux : 2 + 2 sur deux explorations ne suffit pas",
	(function()
		local L = { Objectives = { { Kind = "RunDistinctAnimals", Min = 4, Target = 1 } } }
		return not Objectives.levelStatus(L, state({ Runs = { { DistinctAnimals = 2 }, { DistinctAnimals = 2 } } })).Done
	end)()
)

-- Changements de monture : 5 explorations avec >= 7 (terminees)
check(
	"changements de monture : 4 explorations a 7 ne suffisent pas",
	(function()
		local L = { Objectives = { { Kind = "RunSwaps", Min = 7, Target = 5 } } }
		local runs = {}
		for _ = 1, 4 do
			table.insert(runs, { Completed = true, Swaps = 7 })
		end
		return not Objectives.levelStatus(L, state({ Runs = runs })).Done
	end)()
)

-- Seconde chance : 3 explorations terminees sans seconde chance
check(
	"explorations sans seconde chance : une avec seconde chance ne compte pas",
	(function()
		local L = { Objectives = { { Kind = "CleanRuns", Target = 3 } } }
		return not Objectives.levelStatus(
			L,
			state({ Runs = { { Completed = true }, { Completed = true }, { Completed = true, SecondChance = true } } })
		).Done
	end)()
)

-- Survie : 45 s sans perdre sa monture dans une exploration
check(
	"survie 45 s : 44 s ne suffit pas",
	(function()
		local L = { Objectives = { { Kind = "RunSurvival", Min = 45, Target = 1 } } }
		return not Objectives.levelStatus(L, state({ Runs = { { Survival = 44 } } })).Done
			and Objectives.levelStatus(L, state({ Runs = { { Survival = 45 } } })).Done
	end)()
)

-- Variante ne compte pas comme espece : compteurs separes
check(
	"variante : n'augmente pas les especes decouvertes",
	(function()
		local L = { Objectives = { { Kind = "SpeciesDiscovered", Target = 4 } } }
		return not Objectives.levelStatus(L, state({ SpeciesDiscovered = 3, VariantsDiscovered = 10 })).Done
	end)()
)

-- Pieces : cumul gagne
check(
	"pieces : seuil sur le cumul gagne",
	(function()
		local L = { Objectives = { { Kind = "CoinsEarned", Target = 750 } } }
		return Objectives.levelStatus(L, state({ CoinsEarned = 750 })).Done
			and not Objectives.levelStatus(L, state({ CoinsEarned = 749 })).Done
	end)()
)

-- Boss : condition distincte, battu obligatoire au niveau 5
check(
	"boss : battu requis au niveau 5",
	(function()
		local L5 = J.Levels[5]
		local all = state({
			Explorations = 40,
			SpeciesDiscovered = 10,
			SpeciesCaptured = 10,
			VariantsDiscovered = 5,
			CoinsEarned = 12000,
			Runs = {},
		})
		for _ = 1, 5 do
			table.insert(all.Runs, { Completed = true, Distance = 3000 })
		end
		for _ = 1, 3 do
			table.insert(all.Runs, { Completed = true, Swaps = 10 })
		end
		table.insert(all.Runs, { Distance = 0, DistinctSpecies = 10 })
		local s1 = Objectives.levelStatus(L5, all)
		all.BossDefeated = true
		local s2 = Objectives.levelStatus(L5, all)
		return not s1.Done and s2.Done
	end)()
)

-- Ile : niveau courant et fin d'ile
check(
	"ile : depart = niveau 1",
	Objectives.islandStatus(J, state({})).Current == 1 and not Objectives.islandStatus(J, state({})).Complete
)
check(
	"ile : tous les niveaux valides = ile terminee",
	(function()
		local big = state({
			Explorations = 99,
			SpeciesDiscovered = 99,
			SpeciesCaptured = 99,
			VariantsDiscovered = 99,
			CoinsEarned = 999999,
			BossDefeated = true,
			Runs = {},
		})
		for _ = 1, 30 do
			table.insert(big.Runs, {
				Completed = true,
				Distance = 9999,
				DistinctAnimals = 9,
				DistinctSpecies = 10,
				Swaps = 20,
				Survival = 999,
			})
		end
		return Objectives.islandStatus(J, big).Complete == true
	end)()
)

-- Validation : mauvaise table refusee
check(
	"validation : type inconnu detecte",
	#Objectives.validateIsland({ Levels = { { Objectives = { { Kind = "Inconnu", Target = 1 } } } } }) > 0
)
check(
	"validation : seuil Min manquant detecte",
	#Objectives.validateIsland({ Levels = { { Objectives = { { Kind = "RunDistance", Target = 1 } } } } }) > 0
)

-- Jungle plafonnee au catalogue et a l'etat disponible : toutes les cibles sont atteignables
do
	local modeled = Tables.modeledSpecies("Jungle")
	local ok, capOk = true, true
	for _, l in ipairs(J.Levels) do
		for _, o in ipairs(l.Objectives) do
			if (o.Kind == "SpeciesDiscovered" or o.Kind == "SpeciesCaptured") and o.Target > modeled then
				ok = false
			end
			if o.Kind == "RunDistinctSpecies" and o.Min > modeled then
				ok = false
			end
			if
				(
					o.Kind == "RunDistance"
					or o.Kind == "RunSwaps"
					or o.Kind == "RunSurvival"
					or o.Kind == "RunDistinctSpecies"
					or o.Kind == "RunDistinctAnimals"
				) and o.Target > 1
			then
				capOk = false
			end
		end
	end
	check("Jungle : modelise = 10 especes (catalogue)", modeled == 10)
	check("Jungle plafonnee : cibles d'especes <= catalogue", ok)
	check("Jungle plafonnee : objectifs par exploration atteignables avec RunMax (cible 1)", capOk)
	check("Jungle : table plafonnee valide", #Objectives.validateIsland(J) == 0)
	-- RunMax seul (sans historique) : RunDistance cible 1 satisfaite
	local rd = { Kind = "RunDistance", Min = 1000, Target = 1 }
	check(
		"RunMax : distance satisfaite sans historique",
		Objectives.progress(rd, { RunMax = { Distance = 1200 } }) == 1
	)
	-- cibles > 1 : satisfaites seulement avec l'historique des explorations
	local rd3 = { Kind = "RunDistance", Min = 1000, Target = 2 }
	local h = Objectives.progress(
		rd3,
		{ Runs = { { Completed = true, Distance = 1100 }, { Completed = true, Distance = 1500 } } }
	)
	check("historique : cible 2 comptee sur les explorations", h == 2)
end

-- Savane (table D1/D2/D3) et etat latent RunMax (meilleur resultat par exploration)
do
	local S = Tables.Legacy.Savanna
	check("savane : table valide", #Objectives.validateIsland(S) == 0)
	check("savane : 5 niveaux", #S.Levels == 5)
	check(
		"savane niveau 1 : 3 explorations et 2 especes",
		S.Levels[1].Objectives[1].Target == 3 and S.Levels[1].Objectives[2].Target == 2
	)
	check(
		"savane niveau 4 : especes decouvertes (cible plafonnee au catalogue par le repli)",
		S.Levels[4].Objectives[1].Target == math.min(10, Tables.modeledSavannaSpecies())
			and S.Levels[4].Objectives[1].Kind == "SpeciesDiscovered"
	)
	-- repli : sans plafond, la table garde les 10 especes de la spec ; avec plafond, aucune cible d'especes ne depasse le catalogue
	local full, capped = Tables.buildSavanna(false), Tables.buildSavanna(true)
	check(
		"repli : table complete = 10 especes (niveau 4 decouvertes, niveau 5 capturees)",
		full.Levels[4].Objectives[1].Target == 10
			and full.Levels[5].Objectives[2].Target == 10
			and full.Levels[4].Objectives[2].Target == 6
	)
	local maxTarget = 0
	for _, level in ipairs(capped.Levels) do
		for _, o in ipairs(level.Objectives) do
			if o.Kind == "SpeciesDiscovered" or o.Kind == "SpeciesCaptured" then
				maxTarget = math.max(maxTarget, o.Target)
			end
		end
	end
	check(
		"repli : aucune cible d'especes au-dela des especes modelisees",
		maxTarget <= Tables.modeledSavannaSpecies() and Tables.modeledSavannaSpecies() >= 5
	)
	check(
		"repli : les autres cibles restent inchangees",
		capped.Levels[1].Objectives[2].Target == 2
			and capped.Levels[5].Objectives[1].Target == 10
			and capped.Levels[4].Objectives[3].Kind == "RunDistinctAnimals"
	)
	check(
		"repli : plafond explicite de 10 = table complete",
		Tables.buildSavanna(true, 10).Levels[4].Objectives[2].Target == 6
	)
	check("repli : drapeau actif par defaut", Tables.CapSavannaToModeled == true)
	check(
		"savane niveau 5 : boss requis, pas de regle des 7 varietes",
		S.Levels[5].Objectives[3].Kind == "BossDefeated"
	)
	local latch = { Kind = "RunDistinctAnimals", Min = 4, Target = 1 }
	check(
		"RunMax : 3 animaux montes ne suffisent pas",
		not Objectives.levelStatus(
			{ Objectives = { latch } },
			state({ RunMax = { DistinctAnimals = 3, Distance = 0, Swaps = 0 } })
		).Done
	)
	check(
		"RunMax : 4 animaux montes = fait (latent, sans historique)",
		Objectives.levelStatus(
			{ Objectives = { latch } },
			state({ RunMax = { DistinctAnimals = 4, Distance = 0, Swaps = 0 } })
		).Done
	)
	check(
		"etoiles : 1 au tiers",
		Objectives.stars(2, 6) == 1
			and Objectives.stars(4, 6) == 2
			and Objectives.stars(6, 6) == 3
			and Objectives.stars(1, nil) == 0
	)
	local items = Objectives.levelStatus(S.Levels[1], state({ Explorations = 1 })).Items
	check("items : etoiles presentes", items[1].Stars == 1 and items[1].Have == 1)
end

print(("objectives : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
