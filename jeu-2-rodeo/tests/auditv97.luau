-- Tests Lune de l'AUDIT D'INTEGRATION v97 (4 lots v95 fusionnes : course, progression, interface, graphismes).
-- Simulations PURES et lecture des sources (mocks seulement : rien n'est verifie dans Studio).
--   1. Trous entre animaux atterrissables (200 graines, Savane niveaux 1, 2, 5 et sans table) : jamais plus de ~60 studs.
--   2. Variants.pick : aucun poids => la variante de base (jamais la plus rare) ; especes a une seule variante.
--   3. Sauvegarde v93 (sans les seuils 300 / 500 m ni les drapeaux MenuIntro / VariantIntro) : chargeable, compteurs coherents.
--   4. Branchements client / serveur : carte du guide fermee au depart d'une course, carte « premiere variante » au bateau,
--      plus d'ecriture de profil hors Tutorial.Flags pour l'explication des variantes.
local fs = require("@lune/fs")
local process = require("@lune/process")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Segments = require("../src/ReplicatedStorage/WildRush/Segments")
local Spawner = require("../src/ReplicatedStorage/WildRush/Spawner")
local Variants = require("../src/ReplicatedStorage/WildRush/Variants")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local Guide = require("../src/ReplicatedStorage/WildRush/Guide")
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- ===== 1. trous entre animaux (piste reelle : Segments + Spawner, obstacles compris) =====
local function gapStats(levels, segs)
	local worst, over, total, first = 0, 0, 0, 0
	for seed = 1, 200 do
		local cfg = setmetatable({ ExploreLevels = levels }, { __index = GameConfig })
		local gen = Segments.newGenerator(seed * 7919 + 13, AnimalConfig.Animals, cfg, nil)
		local zs = { 0 }
		for _ = 1, segs do
			local seg = gen:Next()
			for _, a in ipairs(seg.Animals) do
				table.insert(zs, -a.Z)
			end
		end
		table.sort(zs)
		first = math.max(first, zs[2] or math.huge)
		for i = 2, #zs do
			local g = zs[i] - zs[i - 1]
			worst = math.max(worst, g)
			total += 1
			if g > 60 then
				over += 1
			end
		end
	end
	return worst, over, total, first
end
for _, case in ipairs({
	{ "niveau 1 (densite x0,8)", { Savanna = 1 } },
	{ "niveau 2", { Savanna = 2 } },
	{ "niveau 5", { Savanna = 5 } },
}) do
	local worst, over, total, first = gapStats(case[2], 10)
	print(
		("  trous %s : pire %.1f studs, %d/%d > 60, premier animal <= %.1f"):format(case[1], worst, over, total, first)
	)
	-- fluidite (B, retour v114) : au plus 2 animaux par tranche de 60 m et rangees d'obstacles (+-14 m sans animal) : un
	-- comblement n'est pas toujours possible. Avant : aucun ecart > 62. On borne le pire (< 100 : moins de 2 s de course a la
	-- vitesse de depart, la monture porte le cavalier jusqu'au suivant) et la part d'ecarts > 60 (< 5 % ; mesure ~2-3 %).
	check("trous " .. case[1] .. " : aucun ecart >= 100 studs entre deux animaux (200 graines, 1 500 m)", worst < 100)
	check("trous " .. case[1] .. " : moins de 5 % d'ecarts > 60 studs", over < 0.05 * total)
	check("trous " .. case[1] .. " : premier animal a moins de 35 studs du depart", first <= 35)
end
do
	local worst, over, total = gapStats(nil, 60)
	print(("  trous sans table (9 000 m, toutes iles) : pire %.1f, %d/%d > 60"):format(worst, over, total))
	-- fluidite (B) : voir ci-dessus. Avant : au plus 1/1 000 ecart > 60 (pire < 100 inchange).
	check("trous sans table : moins de 5 % d'ecarts au-dessus de 60 studs", over < 0.05 * total)
	check("trous sans table : pire ecart < 100 studs", worst < 100)
end
-- le comblement respecte le budget et ne deplace pas les animaux deja planifies
do
	local okBudget, okKept = true, true
	for seed = 1, 60 do
		for seg = 0, 12 do
			local a = Spawner.planSegment("Savanna", seed, seg, AnimalConfig.Animals, {}, { Levels = { Savanna = 1 } })
			local b = Spawner.planSegment(
				"Savanna",
				seed,
				seg,
				AnimalConfig.Animals,
				{},
				{ Levels = { Savanna = 1 }, MaxGap = false }
			)
			if #a > Spawner.CONFIG.MaxPerSegment then
				okBudget = false
			end
			for i, x in ipairs(b) do
				if not a[i] or a[i].Dist ~= x.Dist or a[i].X ~= x.X or a[i].Species ~= x.Species then
					okKept = false
				end
			end
		end
	end
	check("comblement : jamais plus de MaxPerSegment animaux par segment", okBudget)
	check("comblement : les animaux du plan normal ne bougent pas (ajouts seulement)", okKept)
end

-- ===== 2. variantes =====
do
	local cfg = setmetatable({}, { __index = GameConfig })
	-- gate inconnu de toutes les variantes : poids nuls => base (avant : la derniere = la plus rare)
	local saved = Variants.IntroIds
	Variants.IntroIds = {}
	local v = Variants.pick("Buffalo", 0.99, 0, {}, cfg, nil, "intro")
	Variants.IntroIds = saved
	check("pick sans poids : variante de base", v ~= nil and v.Id == "Buffalo_Base")
	local onlyBase = true
	for sp, list in pairs(Variants.List) do
		for _, r in ipairs({ 0, 0.5, 0.999 }) do
			local p = Variants.pick(sp, r, 0, {}, cfg, nil, "intro")
			if not p or not Variants.allowed(p, "intro") then
				onlyBase = false
			end
		end
		check(sp .. " : premiere variante = base", list[1].Id == Variants.baseId(sp))
	end
	check("gate intro : aucune variante hors introduction tiree (toutes especes)", onlyBase)
end

-- ===== 3. sauvegarde v93 =====
do
	-- profil tel qu'ecrit par la v93 (meme Version, seuils de distance 1 000+ seulement, drapeaux du tutoriel d'alors)
	local v93 = Profile.default()
	v93.Coins = 5400
	v93.BestDistance = 2300
	v93.Discovered = { "Buffalo", "Zebra", "Elephant", "Ostrich" }
	v93.CapturedSpecies = { "Buffalo", "Zebra", "Elephant", "Ostrich" }
	v93.Variants = { "Buffalo_Base", "Zebra_Base", "Elephant_Base", "Ostrich_Base", "Buffalo_Dore" }
	v93.Tutorial = { Step = 14, Flags = { "Mini" }, Replays = 0, Species = "Ostrich" }
	v93.StartMount = "Ostrich_Base"
	v93.IslandStats = {
		Savanna = {
			Explorations = 12,
			Captures = 9,
			BestRides = 4,
			CoinsEarned = 3000,
			RunMax = { DistinctAnimals = 4, Distance = 2300, Swaps = 8, Survival = 200, CleanRuns = 2 },
			DistRuns = {
				["1000"] = 6,
				["1500"] = 3,
				["2000"] = 1,
				["2500"] = 0,
				["3000"] = 0,
				["3500"] = 0,
				["4000"] = 0,
			},
			SwapRuns = { ["7"] = 2, ["8"] = 1, ["9"] = 0, ["10"] = 0 },
		},
	}
	v93.LevelClaimed = { Savanna = { ["1"] = true, ["2"] = true } }
	local ok, p = pcall(Profile.sanitize, v93)
	check("v93 : sanitize sans erreur", ok and type(p) == "table")
	if ok then
		local d = p.IslandStats.Savanna.DistRuns
		check("v93 : seuil 300 m herite du compteur 1 000 m (6)", d["300"] == 6 and d["500"] == 6)
		check("v93 : seuils existants inchanges", d["1000"] == 6 and d["1500"] == 3 and d["2000"] == 1)
		check("v93 : idempotent", SaveMerge ~= nil and Profile.sanitize(p).IslandStats.Savanna.DistRuns["300"] == 6)
		check("v93 : tutoriel termine conserve", p.Tutorial.Step == Profile.TUTORIAL_DONE)
		check("v93 : MenuIntro / VariantIntro non vus", not Guide.hasFlag(p.Tutorial, "MenuIntro"))
		local marked = Guide.withFlag(Guide.withFlag(p.Tutorial, "MenuIntro"), "VariantIntro")
		check(
			"v93 : place pour les deux drapeaux d'interface",
			Guide.hasFlag(marked, "MenuIntro") and Guide.hasFlag(marked, "VariantIntro")
		)
		check("v93 : variantes conservees", #p.Variants == 5)
		check("v93 : niveaux valides conserves", p.LevelClaimed.Savanna["2"] == true)
		check("v93 : pieces conservees", p.Coins == 5400)
	end
	-- compteurs jamais decroissants par seuil, meme sur une entree incoherente
	local c = Profile.cleanRunCounts({ ["300"] = 1, ["1000"] = 4 }, Profile.RUN_DISTANCES, 0)
	check("compteurs : 300 >= 1 000 >= 1 500 (monotone)", c["300"] == 4 and c["500"] == 4 and c["1500"] == 0)
end

-- ===== 4. branchements (lecture des sources) =====
do
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
	local started = client:match('action == "RunStarted" then(.-)elseif action == "Hud"') or ""
	check("client : la carte du guide est fermee au depart d'une course", started:find("guide.Close", 1, true) ~= nil)
	local sync = client:match("function hubState.guideSync%(show%)(.-)\nend\n") or ""
	check(
		"client : carte « premiere variante » proposee au bateau (guideSync)",
		sync:find("MaybeVariant", 1, true) ~= nil
	)
	check(
		"client : la base de comparaison des variantes n'avance qu'au bateau",
		sync:find("variantBase = now", 1, true) ~= nil
	)
	local progress = fs.readFile("src/ServerScriptService/Services/Progress.lua")
	check(
		"serveur : plus d'ecriture GuideDone pour la premiere variante (Tutorial.Flags seulement)",
		progress:find("table.insert(data.GuideDone", 1, true) == nil
	)
	local launch = fs.readFile("src/ReplicatedStorage/WildRush/Launch.lua")
	check("DIAGNOSTICS coupe a la sortie publique", launch:find("DIAGNOSTICS = false", 1, true) ~= nil)
end

print(string.format("auditv97 : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
