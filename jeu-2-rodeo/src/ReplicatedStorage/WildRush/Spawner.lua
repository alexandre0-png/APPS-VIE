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

local SpawnProgression
local Islands
if script and script.Parent then
	SpawnProgression = require(script.Parent:WaitForChild("SpawnProgression"))
	Islands = require(script.Parent:WaitForChild("Islands"))
else
	SpawnProgression = require("./SpawnProgression")
	Islands = require("./Islands")
end

local CONFIG = {
	RarityOrder = { "Common", "Uncommon", "Rare", "Epic", "Legendary" },
	-- Poids en % (somme 100) : cahier de progression.
	RarityWeights = { Common = 60, Uncommon = 25, Rare = 10, Epic = 4, Legendary = 1 },
	HighRarities = { Epic = true, Legendary = true }, -- au plus une apparition de ces raretes par segment
	SegmentLength = 150,
	LaneCount = 6,
	MaxPerSegment = 8, -- budget serveur : 8 x 5 emplacements de piste (Segments.ringSize, Track.Update) = 40 modeles ;
	-- cote client, AnimalAnimator n'anime que les 30 plus proches du cavalier (AnimLod.MaxActive)
	-- Refonte B (mesures des videos : ~4-5 animaux par 100 m) : 6 -> 7,5 par segment de 150 studs (= m)
	DensityStart = 6,
	DensityEnd = 7.5,
	DensityRampSegments = 40,
	EdgeMargin = 12, -- studs libres en debut et fin de segment
	ObstacleClearance = 14, -- distance mini a un obstacle (ou rangee) du meme couloir : egale a GameConfig.AnimalClearance
	MinSpacing = 7, -- distance planaire mini entre deux animaux d'un meme segment (couloirs voisins : 8 studs)
	SameLaneSpacing = 12, -- audit final E5 : meme couloir => ecart >= longueur max d'un animal (AssetGauge : 11,5) + 0,5
	LaneWidth = 8, -- = GameConfig.LaneWidth (position X des couloirs pour MinSpacing)
	-- Refonte B (R4) : repartition des groupes (solitaire, paire, trio, groupe de 4) ; jamais tous en groupe
	GroupMix = { 0.3, 0.38, 0.21, 0.11 }, -- tirage ; mesure apres MaxGroup et placement : ~45/35/15/5
	HerdMax = 4,
	HerdLateral = { 3, 6 }, -- decalage lateral d'un membre au precedent (studs)
	HerdDepth = { 6, 12 }, -- decalage en profondeur d'un membre au precedent (studs)
	HerdSpread = 12, -- ecart maxi en profondeur entre deux membres voisins (= HerdDepth[2])
	MinCross = 6, -- trio : aire mini (produit vectoriel) : jamais trois membres alignes
	XHalf = 19.5, -- position laterale des animaux : +-19,5 (corps + 6 studs en deca du decor de plaine ; WildMotion)
	XMargin = 4,
	BodyHalf = 2, -- demi-largeur d'un corps d'animal (obstacle du couloir voisin, corps alignes)
	GroupSpacing = 22, -- un nouveau groupe se pose a 22 studs au moins des animaux deja places (sauf repli)
	PlacementTries = 24,
	-- audit v97 : ecart maxi (en profondeur) entre deux animaux consecutifs, frontieres de segment comprises (un animal a
	-- moins de MaxGap/2 du debut et de la fin du segment). Simulation 200 graines, Savane niveau 1 (densite x0,8) : avant,
	-- 11 % des ecarts depassaient 60 studs (pire 192) ; un animal solitaire est ajoute au milieu d'un trou (budget
	-- MaxPerSegment respecte), APRES le placement normal : les animaux deja planifies ne bougent pas.
	MaxGap = 55,
	GapFillMax = 4, -- au plus 4 animaux de comblement par segment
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

-- Tirage de rarete avec le bonus de distance (R24 : SpawnProgression.rareFactor).
local function pickRarityAt(rng, by, allowHigh: boolean, distance: number)
	local total = 0
	for _, r in ipairs(CONFIG.RarityOrder) do
		if by[r] and (allowHigh or not CONFIG.HighRarities[r]) then
			total += CONFIG.RarityWeights[r] * SpawnProgression.rareFactor(r, distance)
		end
	end
	if total <= 0 then
		return nil
	end
	local x, last = rng:NextNumber() * total, nil
	for _, r in ipairs(CONFIG.RarityOrder) do
		if by[r] and (allowHigh or not CONFIG.HighRarities[r]) then
			x -= CONFIG.RarityWeights[r] * SpawnProgression.rareFactor(r, distance)
			last = r
			if x < 0 then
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

-- Taille d'un groupe tiree selon GroupMix (45 % seul, 35 % paire, 15 % trio, 5 % groupe de 4).
function Spawner.groupSize(roll: number): number
	local acc = 0
	for size, p in ipairs(CONFIG.GroupMix) do
		acc += p
		if roll < acc then
			return size
		end
	end
	return #CONFIG.GroupMix
end

local function nearestLane(x: number, laneCount: number, width: number): number
	return math.clamp(math.floor(x / width + (laneCount + 1) / 2 + 0.5), 1, laneCount)
end

-- Espece ponderee : Bias de SpawnProgression x multiplicateur de zoo (borne [1, maxWeight]). Sans multiplicateur et avec des
-- Bias tous egaux a 1, tirage uniforme identique a pickSpecies.
local function pickBiased(rng, list, multipliers, maxWeight)
	local ceiling = (type(maxWeight) == "number" and maxWeight == maxWeight) and math.max(maxWeight, 1) or 2
	local total, weights = 0, {}
	for i, name in ipairs(list) do
		local w = SpawnProgression.entry(name).Bias
		local m = type(multipliers) == "table" and multipliers[name] or nil
		if type(m) == "number" and m == m then
			w *= math.min(math.max(m, 1), ceiling)
		end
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

-- Apparitions d'un segment. obstacles : { Segment, Lane, Dist } (seuls ceux de ce segment comptent).
-- geom (optionnel) : { SegmentLength, LaneCount, LaneWidth, MinCount, WeightMultipliers, MaxWeight, Levels, StartDist }.
--   Levels = { [ile] = niveau d'exploration } (SpawnProgression) ; nil = aucun filtrage par niveau (outils, tests).
--   StartDist = distance de course du debut du segment (defaut : seg x SegmentLength).
-- Refonte B (R4, R5) : groupes SOLITAIRES surtout (GroupMix), paires / trios / groupes de 4 laches (decalage lateral 3-6,
-- profondeur 6-12, jamais alignes), position laterale CONTINUE (X), >= MinSpacing studs entre deux corps : chaque animal
-- possede une zone d'accroche propre (aucun animal masque par un autre).
function Spawner.planSegment(islandId: string, runSeed: number, seg: number, catalog, obstacles, geom)
	geom = geom or {}
	local L = geom.SegmentLength or CONFIG.SegmentLength
	local startDist = geom.StartDist or seg * L
	local level = SpawnProgression.levelOf(geom.Levels, Islands.ofZone(islandId))
	local allBy, count = speciesByRarity(islandId, catalog)
	if count == 0 then
		return {}
	end
	-- apparition progressive (R1) : especes disponibles a mi-segment pour ce niveau d'exploration
	local by = {}
	local mid = startDist + L / 2
	for r, list in pairs(allBy) do
		local ok = SpawnProgression.filter(list, mid, level)
		if #ok > 0 then
			by[r] = ok
		end
	end
	local laneCount = geom.LaneCount or CONFIG.LaneCount
	local margin = CONFIG.EdgeMargin
	local rng = Spawner.newRng(segmentSeed(runSeed, seg))
	-- debut de progression (R6 v95) : moins d'animaux aux niveaux 1-2 (1 sans table de niveaux : outils, tests)
	local expected = Spawner.density(seg) * (geom.Levels and SpawnProgression.densityFactor(level) or 1)
	local n = math.floor(expected)
	if rng:NextNumber() < expected - n then
		n += 1
	end
	n = math.max(n, geom.MinCount or 0)
	n = math.min(n, CONFIG.MaxPerSegment)
	local placed, hasHigh = {}, false
	local width = geom.LaneWidth or CONFIG.LaneWidth
	local xHalf = math.min(CONFIG.XHalf, laneCount * width / 2 - CONFIG.XMargin)
	local obs = obstacles or {}
	local function obstacleNear(x, dist): boolean
		for _, o in ipairs(obs) do
			if
				o.Segment == seg
				and math.abs(laneX(o.Lane, laneCount, width) - x) < width / 2 + CONFIG.BodyHalf
				and math.abs(o.Dist - dist) < CONFIG.ObstacleClearance
			then
				return true
			end
		end
		return false
	end
	local function free(x, dist, gap): boolean
		if math.abs(x) > xHalf or dist < margin or dist > L - margin or obstacleNear(x, dist) then
			return false
		end
		for _, a in ipairs(placed) do
			local dx, dz = a.X - x, a.Dist - dist
			local d2 = dx * dx + dz * dz
			if d2 < CONFIG.MinSpacing * CONFIG.MinSpacing or (gap and d2 < gap * gap) then
				return false
			end
			if math.abs(dx) < CONFIG.BodyHalf * 2 and math.abs(dz) < CONFIG.SameLaneSpacing then
				return false -- corps alignes l'un derriere l'autre : ecart >= longueur max d'un animal (11,5)
			end
		end
		return true
	end
	local function place(species, rarity, x, dist, group)
		x = math.floor(x * 10 + 0.5) / 10
		dist = math.floor(dist * 10 + 0.5) / 10
		local a = {
			Species = species,
			Rarity = rarity,
			Segment = seg,
			Lane = nearestLane(x, laneCount, width),
			X = x,
			Dist = dist,
			TotalDist = seg * L + dist,
			Group = group,
		}
		table.insert(placed, a)
		return a
	end
	-- espace LIBRE du segment (distances ou au moins un couloir est loin de tout obstacle), echantillonne tous les 0,5 stud
	local freeD = {}
	for k = 0, math.floor((L - 2 * margin) * 2) do
		local d = margin + k * 0.5
		for lane = 1, laneCount do
			if not obstacleNear(laneX(lane, laneCount, width), d) then
				table.insert(freeD, d)
				break
			end
		end
	end
	if #freeD == 0 or next(by) == nil then
		return placed
	end
	-- groupes : taille tiree (GroupMix), bornee par l'espece (MaxGroup) et le reste du segment
	local groups, left = {}, n
	while left > 0 do
		local rarity = pickRarityAt(rng, by, not hasHigh, mid)
		if not rarity then
			break
		end
		local species = pickBiased(rng, by[rarity], geom.WeightMultipliers, geom.MaxWeight)
		local size = math.min(Spawner.groupSize(rng:NextNumber()), SpawnProgression.entry(species).MaxGroup, left)
		if CONFIG.HighRarities[rarity] then
			size = 1 -- une seule apparition Epic / Legendary par segment, jamais en groupe
			hasHigh = true
		end
		table.insert(groups, { Species = species, Rarity = rarity, Size = size })
		left -= size
	end
	local lastX = nil
	for gi, g in ipairs(groups) do
		-- chef du groupe : dans sa tranche de distance (stratification + jitter), loin du groupe precedent en X
		local anchor = nil
		for try = 1, CONFIG.PlacementTries do
			local lo, hi, gap = 1, #freeD, nil
			if try <= CONFIG.PlacementTries * 0.75 then
				lo = math.floor((gi - 1) * #freeD / #groups) + 1
				hi = math.max(lo, math.floor(gi * #freeD / #groups))
				gap = CONFIG.GroupSpacing
			end
			local x = (rng:NextNumber() * 2 - 1) * xHalf
			if lastX and math.abs(x - lastX) < CONFIG.LaneWidth and try <= CONFIG.PlacementTries / 2 then
				x = -x -- jamais deux groupes dans le meme axe
			end
			local dist = freeD[rng:NextInteger(lo, hi)] + (rng:NextNumber() - 0.5) * 0.5
			if free(x, dist, gap) then
				anchor = place(g.Species, g.Rarity, x, dist, gi)
				break
			end
		end
		if anchor then
			lastX = anchor.X
			local members = { anchor }
			-- membres : decalage lateral 3-6 et profondeur 6-12 par rapport au precedent, jamais alignes
			for _ = 2, g.Size do
				local prev = members[#members]
				for _ = 1, CONFIG.PlacementTries do
					local side = rng:NextNumber() < 0.5 and -1 or 1
					local lat = CONFIG.HerdLateral[1]
						+ rng:NextNumber() * (CONFIG.HerdLateral[2] - CONFIG.HerdLateral[1])
					local dep = CONFIG.HerdDepth[1] + rng:NextNumber() * (CONFIG.HerdDepth[2] - CONFIG.HerdDepth[1])
					local dirZ = rng:NextNumber() < 0.75 and 1 or -1
					local x, dist = prev.X + side * lat, prev.Dist + dirZ * dep
					local aligned = false
					if #members >= 2 then
						local p0 = members[#members - 1]
						local cross = (prev.X - p0.X) * (dist - p0.Dist) - (prev.Dist - p0.Dist) * (x - p0.X)
						aligned = math.abs(cross) < CONFIG.MinCross
					end
					if not aligned and free(x, dist) then
						table.insert(members, place(g.Species, g.Rarity, x, dist, gi))
						break
					end
				end
			end
			for _, m in ipairs(members) do
				m.GroupSize = #members
			end
		end
	end
	-- comblement des trous (audit v97) : toujours un animal atterrissable a moins de MaxGap devant le precedent
	local maxGap = geom.MaxGap or CONFIG.MaxGap
	local filled = 0
	while maxGap and #placed < CONFIG.MaxPerSegment and filled < CONFIG.GapFillMax do
		local ds = { -maxGap / 2 }
		for _, a in ipairs(placed) do
			table.insert(ds, a.Dist)
		end
		table.insert(ds, L + maxGap / 2)
		table.sort(ds)
		local ga, gb = nil, nil
		for i = 2, #ds do
			if ds[i] - ds[i - 1] > maxGap and (not ga or ds[i] - ds[i - 1] > gb - ga) then
				ga, gb = ds[i - 1], ds[i]
			end
		end
		if not ga then
			break
		end
		-- positions libres du trou, de la plus centrale a la plus excentree
		local mid0, cands = (ga + gb) / 2, {}
		for _, d in ipairs(freeD) do
			if d > ga + CONFIG.MinSpacing and d < gb - CONFIG.MinSpacing then
				table.insert(cands, d)
			end
		end
		table.sort(cands, function(p, q)
			return math.abs(p - mid0) < math.abs(q - mid0)
		end)
		local done = false
		for ci = 1, math.min(#cands, 40), 4 do
			local d = cands[ci]
			for _ = 1, 6 do
				local x = (rng:NextNumber() * 2 - 1) * xHalf
				if free(x, d) then
					local rarity = pickRarityAt(rng, by, not hasHigh, mid)
					if rarity then
						local species = pickBiased(rng, by[rarity], geom.WeightMultipliers, geom.MaxWeight)
						if CONFIG.HighRarities[rarity] then
							hasHigh = true
						end
						local a = place(species, rarity, x, d, #groups + filled + 1)
						a.GroupSize = 1
						a.GapFill = true
						done = true
					end
					break
				end
			end
			if done then
				break
			end
		end
		if not done then
			break
		end
		filled += 1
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
