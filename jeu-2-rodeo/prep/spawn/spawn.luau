-- Tests Lune autonomes du placement aleatoire des animaux : lune run jeu-2-rodeo/prep/spawn/spawn
local process = require("@lune/process")
local Spawner = require("./Spawner")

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

print(("Spawner : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
