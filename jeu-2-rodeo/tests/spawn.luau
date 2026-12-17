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
-- refonte B : densite cible 4-5 animaux / 100 m (6 -> 7,5 par segment), croissante
check(("densite croissante (%d tot debut < %d tot fin)"):format(early, late), late > early)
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
	cfgJ.IslandOverrides = { Savanna = {}, Jungle = { RowSpacingEasy = 50, RowSpacingHard = 50 } }
	local gen = Segments.newGenerator(4242, AnimalConfig.Animals, cfgJ)
	local chain = {}
	for _ = 1, 14 do
		table.insert(chain, gen:Next())
	end
	local jungle, savanna = chain[11], chain[2]
	check(
		"ile Jungle : espacement de rangees surcharge (50)",
		jungle.Zone == "Jungle"
			and #jungle.Rows >= 2
			and jungle.Rows[2].Dist - jungle.Rows[1].Dist >= 50
			and jungle.Rows[2].Dist - jungle.Rows[1].Dist <= 56 -- ecart irregulier (+0..6, refonte B)
	)
	check(
		"ile Savane : espacement de base inchange (>= MinRowSpacing)",
		savanna.Zone == "Savanna"
			and #savanna.Rows >= 2
			and savanna.Rows[2].Dist - savanna.Rows[1].Dist >= GameConfig.MinRowSpacing
	)
	local pj = Segments.islandParams(cfgJ, "Jungle")
	check(
		"islandParams : valeur surchargee et valeur de base",
		pj.RowSpacingEasy == 50 and pj.LaneCount == GameConfig.LaneCount
	)
	check(
		"islandParams : sans surcharge = base",
		Segments.islandParams(GameConfig, "Savanna").RowSpacingEasy == GameConfig.RowSpacingEasy
	)
end

-- v87 (retour Studio « pas assez d'animaux, et parfois tous regroupes ») : DENSITE et DISPERSION sur la vraie piste
-- (GameConfig : rangees d'obstacles reelles), 50 graines x 40 segments.
do
	local C = Spawner.CONFIG
	local OLD_START, OLD_END = 0.5, 2.5 -- densites d'avant v87 (animaux attendus par segment)
	check("densite : depart >= 4 x l'ancienne", Spawner.density(0) >= 4 * OLD_START)
	check("densite : fin >= 2 x l'ancienne", Spawner.density(C.DensityRampSegments) >= 2 * OLD_END)
	check(
		"budget d'instances : MaxPerSegment x segments vivants <= 40 modeles",
		C.MaxPerSegment * Segments.ringSize(GameConfig) <= 40
	)
	check("espacement minimal configure (>= 6 studs)", C.MinSpacing >= 6 and C.LaneWidth == GameConfig.LaneWidth)
	local early, earlySegs, late, lateSegs = 0, 0, 0, 0
	local spreadOk, minDistOk, laneOk, clusterOk, herds = true, true, true, true, 0
	local worstStd, worstMin, worstMsg = math.huge, math.huge, ""
	for seed = 1, 50 do
		local gen = Segments.newGenerator(seed * 7703 + 11, AnimalConfig.Animals, GameConfig)
		for _ = 1, 40 do
			local seg = gen:Next()
			local list = seg.Animals
			local n = #list
			if seg.Index < 10 then
				early += n
				earlySegs += 1
			elseif seg.Index >= 30 then
				late += n
				lateSegs += 1
			end
			-- distance minimale entre deux animaux du segment
			for i = 1, n do
				for j = i + 1, n do
					local d = math.sqrt((list[i].X - list[j].X) ^ 2 + (list[i].Z - list[j].Z) ^ 2)
					if d < worstMin then
						worstMin = d
					end
					if d < C.MinSpacing - 1e-6 then
						minDistOk = false
					end
					if list[i].Name == list[j].Name and d <= C.HerdSpread + GameConfig.LaneWidth + 1 then
						herds += 1
					end
				end
			end
			if n >= 3 then
				-- jamais tous au meme endroit
				-- (ecart-type de la position 2D : distance quadratique moyenne au centre du groupe d'animaux)
				local mx, mz = 0, 0
				for _, a in ipairs(list) do
					mx += a.X
					mz += a.Z
				end
				mx /= n
				mz /= n
				local var = 0
				for _, a in ipairs(list) do
					var += (a.X - mx) ^ 2 + (a.Z - mz) ^ 2
				end
				local std = math.sqrt(var / n)
				if std < worstStd then
					worstStd = std
					worstMsg = string.format("graine %d segment %d (%d animaux)", seed, seg.Index, n)
				end
				if std < 10 then
					spreadOk = false
				end
				local lanes = {}
				local distinct = 0
				for _, a in ipairs(list) do
					if not lanes[a.Lane] then
						lanes[a.Lane] = true
						distinct += 1
					end
				end
				-- fluidite (B) : au plus 2 animaux par tranche de C.Window (~60) m, donc 3 animaux d'un segment s'etalent toujours
				-- sur >= Window m en profondeur ; un meme couloir n'est un regroupement que si cette etendue est plus courte
				local zmin, zmax = math.huge, -math.huge
				for _, a in ipairs(list) do
					zmin, zmax = math.min(zmin, a.Z), math.max(zmax, a.Z)
				end
				if distinct < 2 and zmax - zmin < C.Window then
					laneOk = false
				end
				-- au plus un troupeau (HerdMax) entasse : voisins a moins de 12 studs (le pire seulement si deux groupes se frolent)
				for _, a in ipairs(list) do
					local near = 0
					for _, b in ipairs(list) do
						if math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2) < 12 then
							near += 1
						end
					end
					if near > C.HerdMax + 1 then
						clusterOk = false
					end
				end
			end
		end
	end
	local earlyAvg, lateAvg = early / earlySegs, late / lateSegs
	check(string.format("densite reelle : debut %.2f animaux / segment (>= 2, ancien ~0,7)", earlyAvg), earlyAvg >= 2)
	-- fluidite (B, retour v114 « trop d'especes a cote ») : densite revue a la baisse ; la regle « au plus 2 animaux par
	-- tranche de 60 m » plafonne un segment de 150 m a ~4 animaux en pratique (rangees d'obstacles comprises). Avant : 4 a 8.
	check(
		string.format("densite reelle : fin %.2f animaux / segment (3,3 a 5, soit un animal tous les 30-45 m)", lateAvg),
		lateAvg >= 3.3 and lateAvg <= 5
	)
	check(
		string.format(
			"dispersion : ecart-type de la position >= 10 studs des 3 animaux (pire %.1f, %s)",
			worstStd,
			worstMsg
		),
		spreadOk
	)
	check(
		string.format("dispersion : distance minimale entre deux animaux >= MinSpacing (pire %.1f)", worstMin),
		minDistOk
	)
	check("dispersion : 3 animaux d'un segment dans 2 couloirs au moins, ou etales sur >= Window m", laneOk)
	check("dispersion : jamais plus d'un troupeau entasse (voisins a moins de 12 studs)", clusterOk)
	check("petits troupeaux : des animaux de la meme espece cote a cote apparaissent (" .. herds .. ")", herds > 50)
end

-- L'animal de depart garanti reste : le segment 0 a toujours au moins un animal, sur 200 graines
do
	local ok = true
	for seed = 1, 200 do
		local gen = Segments.newGenerator(seed * 31 + 3, AnimalConfig.Animals, GameConfig)
		if #gen:Next().Animals < 1 then
			ok = false
		end
	end
	check("segment de depart : toujours au moins un animal (200 graines)", ok)
end

print(("Spawner : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
