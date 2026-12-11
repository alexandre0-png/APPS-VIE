-- Tests Lune du placement aleatoire des animaux (Spawner + integration au generateur de piste).
-- Lancer via tools/run_tests.sh (tests/spawn.luau)
local process = require("@lune/process")
local Spawner = require("../src/ReplicatedStorage/WildRush/Spawner")
local Segments = require("../src/ReplicatedStorage/WildRush/Segments")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local catalog = {
	Buffle = { Zone = "Savanna", Rarity = "Common" },
	Zebre = { Zone = "Savanna", Rarity = "Common" },
	Girafe = { Zone = "Savanna", Rarity = "Uncommon" },
	Elephant = { Zone = "Savanna", Rarity = "Rare" },
	Lion = { Zone = "Savanna", Rarity = "Epic" },
	Roi = { Zone = "Savanna", Rarity = "Legendary" },
	Gorille = { Zone = "Jungle", Rarity = "Common" },
	Tigre = { Zone = "Jungle", Rarity = "Rare" },
}

-- Repartition des raretes (100 000 tirages)
do
	local rng = Spawner.newRng(12345)
	local counts, N = {}, 100000
	for _ = 1, N do
		local r = Spawner.rarityOf(rng:NextNumber())
		counts[r] = (counts[r] or 0) + 1
	end
	local expected = { Common = 60, Uncommon = 25, Rare = 10, Epic = 4, Legendary = 1 }
	for r, pct in pairs(expected) do
		local got = (counts[r] or 0) / N * 100
		check(("rarete %s : %.2f%% ~ %d%%"):format(r, got, pct), math.abs(got - pct) <= 1)
	end
	check("rarityOf bornes", Spawner.rarityOf(0) == "Common" and Spawner.rarityOf(0.9999999) == "Legendary")
end

-- Meme graine => meme plan ; graines differentes => plans differents
local function signature(plan)
	local parts = {}
	for _, s in ipairs(plan) do
		table.insert(parts, ("%s@%d/%d/%.1f"):format(s.Species, s.Segment, s.Lane, s.Dist))
	end
	return table.concat(parts, "|")
end
local obstacles = {}
for seg = 0, 59 do
	for lane = 1, 5 do
		table.insert(obstacles, { Segment = seg, Lane = lane, Dist = 40 + lane * 10 })
	end
end
local planA = Spawner.plan("Savanna", 777, 60, catalog, obstacles)
local planA2 = Spawner.plan("Savanna", 777, 60, catalog, obstacles)
check("plan non vide", planA ~= nil and #planA > 0)
check("meme graine = meme plan", signature(planA) == signature(planA2))
local distinct, prev = 0, signature(planA)
for seed = 1, 20 do
	local p = Spawner.plan("Savanna", seed, 60, catalog, obstacles)
	if signature(p) ~= prev then
		distinct += 1
	end
	prev = signature(p)
end
check("graines differentes = placements differents", distinct == 20)

-- Contraintes sur de nombreuses graines
local islandOk, obstacleOk, highOk, capOk, laneOk = true, true, true, true, true
local early, late = 0, 0
for seed = 1, 300 do
	local plan = Spawner.plan("Savanna", seed * 7919, 60, catalog, obstacles)
	local perSeg, highPerSeg = {}, {}
	for _, s in ipairs(plan) do
		if catalog[s.Species].Zone ~= "Savanna" then
			islandOk = false
		end
		for _, o in ipairs(obstacles) do
			if
				o.Segment == s.Segment
				and o.Lane == s.Lane
				and math.abs(o.Dist - s.Dist) < Spawner.CONFIG.ObstacleClearance
			then
				obstacleOk = false
			end
		end
		perSeg[s.Segment] = (perSeg[s.Segment] or 0) + 1
		if s.Rarity == "Epic" or s.Rarity == "Legendary" then
			highPerSeg[s.Segment] = (highPerSeg[s.Segment] or 0) + 1
		end
		if s.Lane < 1 or s.Lane > Spawner.CONFIG.LaneCount then
			laneOk = false
		end
		if s.Segment < 10 then
			early += 1
		elseif s.Segment >= 50 then
			late += 1
		end
	end
	for _, n in pairs(perSeg) do
		if n > Spawner.CONFIG.MaxPerSegment then
			capOk = false
		end
	end
	for _, n in pairs(highPerSeg) do
		if n > 1 then
			highOk = false
		end
	end
end
check("aucune espece hors ile", islandOk)
check("aucun animal sur obstacle", obstacleOk)
check("jamais deux Epic/Legendary dans un segment", highOk)
check("au plus MaxPerSegment par segment", capOk)
check("couloirs valides", laneOk)
check(("densite croissante (%d tot debut < %d tot fin)"):format(early, late), late > early * 2)
check("densite monotone", Spawner.density(0) < Spawner.density(20) and Spawner.density(20) < Spawner.density(40))

-- Ile sans espece / arguments invalides : refus propre
local p, err = Spawner.plan("Neige", 1, 10, catalog)
check("ile sans espece refusee", p == nil and type(err) == "string")
p, err = Spawner.plan("Savanna", 1, 10, {})
check("catalogue vide refuse", p == nil and type(err) == "string")
p, err = Spawner.plan("Savanna", 1, -3, catalog)
check("segmentCount negatif refuse", p == nil and type(err) == "string")
p = Spawner.plan("Savanna", 1, 0, catalog)
check("0 segment = plan vide", p ~= nil and #p == 0)

-- Ile sans Epic/Legendary : fonctionne (Jungle)
p = Spawner.plan("Jungle", 5, 40, catalog)
local jungleOk = p ~= nil and #p > 0
for _, s in ipairs(p or {}) do
	if catalog[s.Species].Zone ~= "Jungle" then
		jungleOk = false
	end
end
check("ile partielle (Jungle)", jungleOk)

-- Integration : piste reelle (AnimalConfig + GameConfig)
local function chainOf(seed: number, n: number)
	local gen = Segments.newGenerator(seed, AnimalConfig.Animals, GameConfig)
	local chain = {}
	for _ = 1, n do
		table.insert(chain, gen:Next())
	end
	return chain
end

local function animalSig(chain)
	local parts = {}
	for _, seg in ipairs(chain) do
		for _, a in ipairs(seg.Animals) do
			table.insert(parts, ("%s@%.1f/%.1f"):format(a.Name, a.Z, a.X))
		end
	end
	return table.concat(parts, "|")
end

local totalAnimals, validOk, zoneOk, nameOk, laneOk = 0, true, true, true, true
local validMsg = ""
for seed = 1, 150 do
	local chain = chainOf(seed * 104729 + 5, 60)
	local ok, msg = Segments.validateChain(chain, GameConfig)
	if not ok then
		validOk = false
		validMsg = msg or ""
	end
	for _, seg in ipairs(chain) do
		for _, a in ipairs(seg.Animals) do
			totalAnimals += 1
			local def = AnimalConfig.Animals[a.Name]
			if not def then
				nameOk = false
			elseif def.Zone ~= seg.Zone then
				zoneOk = false
			end
			if a.Lane < 1 or a.Lane > GameConfig.LaneCount then
				laneOk = false
			end
		end
	end
end
check("piste valide (validateChain) sur 150 graines", validOk)
if not validOk then
	print("  validateChain : " .. validMsg)
end
check("noms d'animaux connus de AnimalConfig", nameOk)
check("animaux de la zone du segment", zoneOk)
check("couloirs d'animaux valides", laneOk)
check(("animaux poses sur la piste (%d)"):format(totalAnimals), totalAnimals > 500)

local chainA, chainA2, chainB = chainOf(31337, 40), chainOf(31337, 40), chainOf(31338, 40)
check("meme graine de piste => memes animaux", animalSig(chainA) == animalSig(chainA2))
check("course suivante (graine voisine) => animaux ailleurs", animalSig(chainA) ~= animalSig(chainB))

-- planSegment est independant de l'ordre de generation
local obs = {}
local p1 = Spawner.planSegment("Savanna", 99, 7, AnimalConfig.Animals, obs)
local p2 = Spawner.planSegment("Savanna", 99, 7, AnimalConfig.Animals, obs)
check("planSegment deterministe", #p1 == #p2 and (#p1 == 0 or p1[1].Dist == p2[1].Dist))
check("planSegment ile sans espece = vide", #Spawner.planSegment("Neige", 1, 0, AnimalConfig.Animals, {}) == 0)

-- Generateur unique parametre par ile : surcharge de Jungle prise en compte, Savane inchangee
do
	local cfgJ = {}
	for k, v in pairs(GameConfig) do
		cfgJ[k] = v
	end
	cfgJ.IslandOverrides = { Savanna = {}, Jungle = { RowSpacingEasy = 40, RowSpacingHard = 40 } }
	local gen = Segments.newGenerator(4242, AnimalConfig.Animals, cfgJ)
	local chain = {}
	for _ = 1, 14 do
		table.insert(chain, gen:Next())
	end
	local jungle, savanna = chain[11], chain[2]
	check(
		"ile Jungle : espacement de rangees surcharge (40)",
		jungle.Zone == "Jungle" and #jungle.Rows >= 2 and jungle.Rows[2].Dist - jungle.Rows[1].Dist == 40
	)
	check(
		"ile Savane : espacement de base inchange (>= 36)",
		savanna.Zone == "Savanna"
			and #savanna.Rows >= 2
			and savanna.Rows[2].Dist - savanna.Rows[1].Dist >= GameConfig.MinRowSpacing
	)
	local pj = Segments.islandParams(cfgJ, "Jungle")
	check(
		"islandParams : valeur surchargee et valeur de base",
		pj.RowSpacingEasy == 40 and pj.LaneCount == GameConfig.LaneCount
	)
	check(
		"islandParams : sans surcharge = base",
		Segments.islandParams(GameConfig, "Savanna").RowSpacingEasy == GameConfig.RowSpacingEasy
	)
end

print(("Spawner : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
