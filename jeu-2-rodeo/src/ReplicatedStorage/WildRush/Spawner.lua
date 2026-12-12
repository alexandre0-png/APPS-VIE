-- Spawner : placement aleatoire des animaux a chaque partie (logique pure, sans Roblox).
-- plan(islandId, runSeed, segmentCount, catalog, obstacles?) -> liste d'apparitions
--   { Species, Rarity, Segment (0-based), Lane (1..LaneCount), Dist (studs dans le segment), TotalDist (studs depuis le depart) }
-- catalog : { [espece] = { Zone = "Savanna", Rarity = "Common" | "Uncommon" | "Rare" | "Epic" | "Legendary" } } (AnimalConfig.Animals convient).
-- obstacles : liste { Segment, Lane, Dist } ; aucune apparition a moins de ObstacleClearance studs d'un obstacle du meme couloir.
-- v87 (retour Studio « pas assez d'animaux, parfois tous regroupes ») : densite x2 a x4 (2,5 -> 6,5 par segment de 150 studs,
-- soit un animal tous les ~23-60 m), petits troupeaux de 2 a 4 de la meme espece, et REPARTITION : chaque groupe tire sa
-- distance dans sa propre tranche du segment (echantillonnage stratifie + jitter), change de couloir d'un groupe a l'autre,
-- et deux animaux restent a MinSpacing studs l'un de l'autre au moins. Budget : MaxPerSegment (x 5 segments vivants).
-- Le rng est injecte (Park-Miller 48271 mod 2^31-1) : meme graine => meme plan.

local Spawner = {}

local CONFIG = {
	RarityOrder = { "Common", "Uncommon", "Rare", "Epic", "Legendary" },
	-- Poids en % (somme 100) : cahier de progression.
	RarityWeights = { Common = 60, Uncommon = 25, Rare = 10, Epic = 4, Legendary = 1 },
	HighRarities = { Epic = true, Legendary = true }, -- au plus une apparition de ces raretes par segment
	SegmentLength = 150,
	LaneCount = 6,
	MaxPerSegment = 8, -- budget serveur : 8 x 5 emplacements de piste (Segments.ringSize, Track.Update) = 40 modeles ;
	-- cote client, AnimalAnimator n'anime que les 30 plus proches du cavalier (AnimLod.MaxActive)
	DensityStart = 2.5, -- animaux attendus par segment au depart (v87 : x5 ; 0,5 avant)
	DensityEnd = 6.5, -- animaux attendus par segment apres DensityRampSegments (v87 : x2,6 ; 2,5 avant)
	DensityRampSegments = 40,
	EdgeMargin = 12, -- studs libres en debut et fin de segment
	ObstacleClearance = 14, -- distance mini a un obstacle (ou rangee) du meme couloir : egale a GameConfig.AnimalClearance
	MinSpacing = 7, -- distance planaire mini entre deux animaux d'un meme segment (couloirs voisins : 8 studs)
	SameLaneSpacing = 12, -- audit final E5 : meme couloir => ecart >= longueur max d'un animal (AssetGauge : 11,5) + 0,5
	LaneWidth = 8, -- = GameConfig.LaneWidth (position X des couloirs pour MinSpacing)
	HerdChance = 0.4, -- chance qu'un groupe soit un petit troupeau...
	HerdMin = 2, -- ... de HerdMin a HerdMax animaux de la meme espece
	HerdMax = 4,
	HerdSpread = 10, -- ecart en distance d'un membre du troupeau a son chef (studs)
	GroupSpacing = 22, -- un nouveau groupe se pose a 22 studs au moins des animaux deja places (sauf repli)
	PlacementTries = 24,
}
Spawner.CONFIG = CONFIG

local MOD = 2147483647

-- Park-Miller (minstd 48271). Produit exact sous 2^53 : identique Roblox/Lune.
function Spawner.newRng(seed: number)
	local state = math.floor(math.abs(seed)) % MOD
	if state == 0 then
		state = 1
	end
	local rng = {}
	local function raw(): number
		state = (state * 48271) % MOD
		return (state - 1) / (MOD - 1) -- [0, 1)
	end
	for _ = 1, 3 do
		raw()
	end
	function rng:NextNumber(): number
		return raw()
	end
	function rng:NextInteger(a: number, b: number): number
		return a + math.floor(raw() * (b - a + 1))
	end
	return rng
end

-- Rarete correspondant a un tirage roll dans [0, 1) (poids de CONFIG).
function Spawner.rarityOf(roll: number): string
	local acc = 0
	local total = 0
	for _, r in ipairs(CONFIG.RarityOrder) do
		total += CONFIG.RarityWeights[r]
	end
	for _, r in ipairs(CONFIG.RarityOrder) do
		acc += CONFIG.RarityWeights[r] / total
		if roll < acc then
			return r
		end
	end
	return CONFIG.RarityOrder[#CONFIG.RarityOrder]
end

-- Especes de l'ile, groupees par rarete et triees (ordre stable => determinisme).
local function speciesByRarity(islandId: string, catalog)
	local by, count = {}, 0
	for name, a in pairs(catalog) do
		if a.Zone == islandId and CONFIG.RarityWeights[a.Rarity] ~= nil then
			by[a.Rarity] = by[a.Rarity] or {}
			table.insert(by[a.Rarity], name)
			count += 1
		end
	end
	for _, list in pairs(by) do
		table.sort(list)
	end
	return by, count
end

-- Tirage pondere parmi les raretes disponibles (et autorisees) ; nil si aucune.
local function pickRarity(rng, by, allowHigh: boolean)
	local total = 0
	for _, r in ipairs(CONFIG.RarityOrder) do
		if by[r] and (allowHigh or not CONFIG.HighRarities[r]) then
			total += CONFIG.RarityWeights[r]
		end
	end
	if total <= 0 then
		return nil
	end
	local x, acc, last = rng:NextNumber() * total, 0, nil
	for _, r in ipairs(CONFIG.RarityOrder) do
		if by[r] and (allowHigh or not CONFIG.HighRarities[r]) then
			acc += CONFIG.RarityWeights[r]
			last = r
			if x < acc then
				return r
			end
		end
	end
	return last
end

-- Nombre attendu d'animaux au segment i (croissant, borne).
function Spawner.density(segment: number): number
	local t = math.min(1, math.max(0, segment) / CONFIG.DensityRampSegments)
	return CONFIG.DensityStart + (CONFIG.DensityEnd - CONFIG.DensityStart) * t
end

local function laneX(lane: number, laneCount: number, width: number): number
	return (lane - (laneCount + 1) / 2) * width
end

local function blocked(obstacles, animals, segment, lane, dist, laneCount, width): boolean
	for _, o in ipairs(obstacles) do
		if o.Segment == segment and o.Lane == lane and math.abs(o.Dist - dist) < CONFIG.ObstacleClearance then
			return true
		end
	end
	local x = laneX(lane, laneCount, width)
	for _, a in ipairs(animals) do
		local dx, dz = laneX(a.Lane, laneCount, width) - x, a.Dist - dist
		if dx * dx + dz * dz < CONFIG.MinSpacing * CONFIG.MinSpacing then
			return true
		end
		if a.Lane == lane and math.abs(dz) < CONFIG.SameLaneSpacing then
			return true -- deux animaux de 11,5 studs dans le meme couloir ne se chevauchent jamais
		end
	end
	return false
end

-- Choix d'une espece dans la liste d'une rarete. Sans multiplicateurs (cas normal), tirage uniforme IDENTIQUE a l'ancien
-- (meme consommation du rng : les plans existants ne changent pas). Avec multiplicateurs { [espece] = poids >= 1 }, tirage pondere ;
-- les poids sont bornes a [1, maxWeight] (2 par defaut ; 3 avec les avantages d'habitat, voir PerkRuntime.MAX_WEIGHT) :
-- un bonus de zoo augmente une chance, il ne garantit jamais une apparition.
function Spawner.pickSpecies(rng, list, multipliers, maxWeight)
	local ceiling = (type(maxWeight) == "number" and maxWeight == maxWeight) and math.max(maxWeight, 1) or 2
	local weighted = false
	if type(multipliers) == "table" then
		for _, name in ipairs(list) do
			local m = multipliers[name]
			if type(m) == "number" and m > 1 then
				weighted = true
			end
		end
	end
	if not weighted then
		return list[rng:NextInteger(1, #list)]
	end
	local total, weights = 0, {}
	for i, name in ipairs(list) do
		local m = multipliers[name]
		local w = (type(m) == "number" and m == m) and math.min(math.max(m, 1), ceiling) or 1
		weights[i] = w
		total += w
	end
	local x = rng:NextNumber() * total
	for i, name in ipairs(list) do
		x -= weights[i]
		if x < 0 then
			return name
		end
	end
	return list[#list]
end

-- Graine propre a chaque segment : le generateur de piste est infini et peut produire les segments dans n'importe quel ordre.
local function segmentSeed(runSeed: number, seg: number): number
	return (math.floor(runSeed) % MOD) * 1000003 + seg * 7919 + 1
end

-- Apparitions d'un segment. obstacles : { Segment, Lane, Dist } (seuls ceux de ce segment comptent).
-- geom (optionnel) : { SegmentLength, LaneCount, MinCount } ; MinCount force un minimum (segment de depart). Liste vide si l'ile n'a aucune espece.
function Spawner.planSegment(islandId: string, runSeed: number, seg: number, catalog, obstacles, geom)
	local by, count = speciesByRarity(islandId, catalog)
	if count == 0 then
		return {}
	end
	geom = geom or {}
	local L = geom.SegmentLength or CONFIG.SegmentLength
	local laneCount = geom.LaneCount or CONFIG.LaneCount
	local margin = CONFIG.EdgeMargin
	local rng = Spawner.newRng(segmentSeed(runSeed, seg))
	local expected = Spawner.density(seg)
	local n = math.floor(expected)
	if rng:NextNumber() < expected - n then
		n += 1
	end
	n = math.max(n, geom.MinCount or 0)
	n = math.min(n, CONFIG.MaxPerSegment)
	local placed, hasHigh = {}, false
	local width = geom.LaneWidth or CONFIG.LaneWidth
	local obs = obstacles or {}
	local function place(species, rarity, lane, dist, gap): boolean
		dist = math.floor(dist * 10 + 0.5) / 10
		if lane < 1 or lane > laneCount or dist < margin or dist > L - margin then
			return false
		end
		if blocked(obs, placed, seg, lane, dist, laneCount, width) then
			return false
		end
		if gap then
			local x = laneX(lane, laneCount, width)
			for _, a in ipairs(placed) do
				local dx, dz = laneX(a.Lane, laneCount, width) - x, a.Dist - dist
				if dx * dx + dz * dz < gap * gap then
					return false
				end
			end
		end
		table.insert(placed, {
			Species = species,
			Rarity = rarity,
			Segment = seg,
			Lane = lane,
			Dist = dist,
			TotalDist = seg * L + dist,
		})
		return true
	end
	-- groupes (isoles ou petits troupeaux), puis une tranche de distance par groupe (stratification)
	local groups, left = {}, n
	while left > 0 do
		local size = 1
		-- un troupeau ne prend jamais TOUS les animaux du segment : au moins deux groupes, donc deux tranches distinctes
		local cap = math.min(CONFIG.HerdMax, left - (#groups == 0 and 1 or 0))
		if cap >= CONFIG.HerdMin and rng:NextNumber() < CONFIG.HerdChance then
			size = rng:NextInteger(CONFIG.HerdMin, cap)
		end
		table.insert(groups, size)
		left -= size
	end
	-- espace LIBRE du segment (distances ou au moins un couloir est loin de tout obstacle), echantillonne tous les 0,5 stud :
	-- chaque groupe tire sa distance dans sa propre tranche de cet espace (stratification), donc jamais tous au meme endroit
	-- meme quand les rangees d'obstacles ne laissent que des bandes etroites.
	local free = {}
	for k = 0, math.floor((L - 2 * margin) * 2) do
		local d = margin + k * 0.5
		for lane = 1, laneCount do
			local ok = true
			for _, o in ipairs(obs) do
				if o.Segment == seg and o.Lane == lane and math.abs(o.Dist - d) < CONFIG.ObstacleClearance then
					ok = false
					break
				end
			end
			if ok then
				table.insert(free, d)
				break
			end
		end
	end
	if #free == 0 then
		return placed
	end
	local lastLane = nil
	for gi, size in ipairs(groups) do
		local rarity = pickRarity(rng, by, not hasHigh)
		if rarity then
			local species = Spawner.pickSpecies(rng, by[rarity], geom.WeightMultipliers, geom.MaxWeight)
			if CONFIG.HighRarities[rarity] then
				size = 1 -- une seule apparition Epic / Legendary par segment, jamais en troupeau
			end
			-- chef du groupe : dans sa tranche (jitter), sur un autre couloir que le groupe precedent ; repli : tout le segment
			local anchorLane, anchorDist = nil, nil
			for try = 1, CONFIG.PlacementTries do
				local lane = rng:NextInteger(1, laneCount)
				if lane == lastLane and laneCount > 1 then
					lane = lane % laneCount + 1
				end
				local lo, hi, gap = 1, #free, nil
				if try <= CONFIG.PlacementTries * 0.75 then
					lo = math.floor((gi - 1) * #free / #groups) + 1
					hi = math.max(lo, math.floor(gi * #free / #groups))
					gap = CONFIG.GroupSpacing
				end
				local dist = free[rng:NextInteger(lo, hi)] + (rng:NextNumber() - 0.5) * 0.5
				if place(species, rarity, lane, dist, gap) then
					anchorLane, anchorDist = lane, placed[#placed].Dist
					break
				end
			end
			if anchorLane then
				lastLane = anchorLane
				if CONFIG.HighRarities[rarity] then
					hasHigh = true
				end
				-- membres du troupeau : couloirs voisins, a HerdSpread studs au plus du chef
				for _ = 2, size do
					for _ = 1, CONFIG.PlacementTries do
						local lane = anchorLane + rng:NextInteger(-1, 1)
						local dist = anchorDist + (rng:NextNumber() * 2 - 1) * CONFIG.HerdSpread
						if place(species, rarity, lane, dist) then
							break
						end
					end
				end
			end
		end
	end
	return placed
end

-- Renvoie (plan, nil) ou (nil, message d'erreur) si l'ile n'a aucune espece ou si les entrees sont invalides.
function Spawner.plan(islandId: string, runSeed: number, segmentCount: number, catalog, obstacles)
	if
		type(islandId) ~= "string"
		or type(runSeed) ~= "number"
		or type(segmentCount) ~= "number"
		or type(catalog) ~= "table"
	then
		return nil, "arguments invalides"
	end
	if segmentCount < 0 or segmentCount ~= math.floor(segmentCount) then
		return nil, "segmentCount invalide"
	end
	local _, count = speciesByRarity(islandId, catalog)
	if count == 0 then
		return nil, "aucune espece pour l'ile " .. islandId
	end
	local plan = {}
	for seg = 0, segmentCount - 1 do
		for _, a in ipairs(Spawner.planSegment(islandId, runSeed, seg, catalog, obstacles)) do
			table.insert(plan, a)
		end
	end
	return plan, nil
end

return Spawner
