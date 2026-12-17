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
	-- FLUIDITE (B, retour v114 « parfois trop d'especes a cote dans les courses ») : budget 8 -> 6 par segment (30 modeles
	-- pour 5 emplacements au lieu de 40) ; la regle « au plus WindowMax animaux par tranche de Window m » plafonne de toute
	-- facon un segment de 150 m a ~6 animaux. Cote client, AnimalAnimator n'anime que les plus proches (AnimLod).
	MaxPerSegment = 6,
	-- Densite revue a la baisse (-25 %) : 6 -> 4,5 au depart, 7,5 -> 5,5 en fin de rampe (animaux attendus par 150 m) ;
	-- refonte B (mesures des videos, ~4-5 animaux / 100 m) etait jugee trop chargee en jeu.
	DensityStart = 4.5,
	DensityEnd = 5.5,
	DensityRampSegments = 40,
	EdgeMargin = 12, -- studs libres en debut et fin de segment
	ObstacleClearance = 14, -- distance mini a un obstacle (ou rangee) du meme couloir : egale a GameConfig.AnimalClearance
	MinSpacing = 7, -- distance planaire mini entre deux animaux d'un meme segment (couloirs voisins : 8 studs)
	SameLaneSpacing = 12, -- audit final E5 : meme couloir => ecart >= longueur max d'un animal (AssetGauge : 11,5) + 0,5
	LaneWidth = 8, -- = GameConfig.LaneWidth (position X des couloirs pour MinSpacing)
	-- Refonte B (R4) : repartition des groupes (solitaire, paire, trio, groupe de 4) ; jamais tous en groupe
	-- FLUIDITE (B) : plus de trio ni de groupe de 4 (incompatibles avec WindowMax = 2) ; paires plus rares et plus lachees
	GroupMix = { 0.8, 0.2 }, -- tirage (seul, paire) ; mesure apres MaxGroup et placement : ~85 % de groupes seuls
	HerdMax = 2,
	HerdLateral = { 4, 7 }, -- decalage lateral d'un membre au precedent (studs) (avant 3-6)
	HerdDepth = { 8, 13 }, -- decalage en profondeur d'un membre au precedent (studs) (avant 6-12)
	HerdSpread = 13, -- ecart maxi en profondeur entre deux membres voisins (= HerdDepth[2])
	-- FLUIDITE (B) : deux animaux de groupes differents restent a InterSpacing studs au moins (~2 longueurs de corps, un
	-- tiers de la largeur du terrain de jeu 39) ; seuls les deux membres d'une paire peuvent etre plus proches (>= MinSpacing)
	InterSpacing = 13,
	-- au plus WindowMax animaux dans toute tranche de Window m de piste (toute la largeur : 39 studs <= 40), frontieres de
	-- segment comprises (geom.Prev : animaux de la fin du segment precedent)
	Window = 56, -- ~60 m (a 60, la « portee utile » de tests/equilibrage passait juste sous 60 %)
	WindowMax = 2,
	-- une seule espece NOUVELLE (jamais capturee : geom.Known) visible a la fois : deux apparitions d'especes nouvelles sont
	-- separees d'au moins NewSpacing m (> ~258 studs de sol visible devant, CameraRig) ; un animal d'espece nouvelle est seul
	NewSpacing = 280,
	-- chefs de groupe (phase stratifiee) : ecart en PROFONDEUR >= LongSpacing avec les autres groupes, pour etaler les
	-- animaux le long de la piste (deux solitaires cote a cote mangeaient la tranche de Window m et creusaient un trou)
	LongSpacing = 24,
	StartReach = 30, -- studs : premier animal de la course (segment 0) dans cette distance
	LongMin = 16, -- ecart en profondeur minimal entre deux groupes, toutes phases (jamais deux animaux de front)
	MinCross = 6, -- trio : aire mini (produit vectoriel) : jamais trois membres alignes
	XHalf = 19.5, -- position laterale des animaux : +-19,5 (corps + 6 studs en deca du decor de plaine ; WildMotion)
	XMargin = 4,
	BodyHalf = 2, -- demi-largeur d'un corps d'animal (obstacle du couloir voisin, corps alignes)
	GroupSpacing = 22, -- un nouveau groupe se pose a 22 studs au moins des animaux deja places (sauf repli)
	PlacementTries = 40, -- fluidite (B) : 24 -> 40 (tranche de Window m et InterSpacing plus exigeants)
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
	-- animaux de la fin du segment precedent (Dist negative, relative au debut de ce segment) : tranche et espacement
	local prev = {}
	for _, p in ipairs(type(geom.Prev) == "table" and geom.Prev or {}) do
		if type(p.X) == "number" and type(p.Dist) == "number" then
			table.insert(prev, { X = p.X, Dist = p.Dist, Group = -1 })
		end
	end
	-- au plus WindowMax animaux dans toute tranche de Window m : triplets tries d'etendue >= Window
	local function windowOk(dist): boolean
		local ds = { dist }
		for _, list in ipairs({ prev, placed }) do
			for _, a in ipairs(list) do
				if math.abs(a.Dist - dist) < CONFIG.Window + 0.2 then
					table.insert(ds, a.Dist)
				end
			end
		end
		if #ds <= CONFIG.WindowMax then
			return true
		end
		table.sort(ds)
		for i = 1, #ds - CONFIG.WindowMax do
			if ds[i + CONFIG.WindowMax] - ds[i] < CONFIG.Window + 0.2 then -- 0,2 : arrondi au dixieme de place()
				return false
			end
		end
		return true
	end
	local function free(x, dist, gap, group): boolean
		if math.abs(x) > xHalf or dist < margin or dist > L - margin or obstacleNear(x, dist) then
			return false
		end
		for _, list in ipairs({ prev, placed }) do
			for _, a in ipairs(list) do
				local dx, dz = a.X - x, a.Dist - dist
				local d2 = dx * dx + dz * dz
				if d2 < CONFIG.MinSpacing * CONFIG.MinSpacing or (gap and d2 < gap * gap) then
					return false
				end
				if a.Group ~= group and d2 < CONFIG.InterSpacing * CONFIG.InterSpacing then
					return false -- fluidite (B) : deux animaux de groupes differents jamais cote a cote
				end
				if a.Group ~= group and math.abs(dz) < (gap and CONFIG.LongSpacing or CONFIG.LongMin) then
					return false -- groupes etales en profondeur (jamais deux animaux de front)
				end
				if math.abs(dx) < CONFIG.BodyHalf * 2 and math.abs(dz) < CONFIG.SameLaneSpacing then
					return false -- corps alignes l'un derriere l'autre : ecart >= longueur max d'un animal (11,5)
				end
			end
		end
		return windowOk(dist)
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
	-- x deplace d'au moins un couloir de refX, du cote ou il penche (de l'autre cote si la piste s'arrete) ; fluidite (B) :
	-- l'ancien « x = -x » laissait deux groupes dans le couloir central (x ~ 0)
	local function awayFrom(x, refX)
		local side = x >= refX and 1 or -1
		local nx = refX + side * (CONFIG.LaneWidth + math.abs(x - refX))
		if math.abs(nx) > xHalf then
			nx = refX - side * (CONFIG.LaneWidth + math.abs(x - refX))
		end
		return math.clamp(nx, -xHalf, xHalf)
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
	-- fluidite (B) : une seule espece NOUVELLE visible a la fois (geom.Known = especes deja capturees ; sans table : aucun
	-- filtre). geom.NewSpecies / geom.LastNew : derniere espece nouvelle posee et sa distance de course. Tant qu'elle peut
	-- etre visible (< NewSpacing m), seules les especes connues ET cette espece-la sont tirees ; ensuite une autre espece
	-- nouvelle peut apparaitre (une fois). Une ile sans espece connue commence donc par UNE espece nouvelle, pas cinq.
	local known = type(geom.Known) == "table" and geom.Known or nil
	local curNew = type(geom.NewSpecies) == "string" and geom.NewSpecies or nil
	local newOk = known ~= nil
		and (type(geom.LastNew) ~= "number" or startDist + margin - geom.LastNew >= CONFIG.NewSpacing)
	local byKnown = nil
	local function rebuildKnown()
		byKnown = {}
		for r, list in pairs(by) do
			local ok = {}
			for _, name in ipairs(list) do
				if known[name] or name == curNew then
					table.insert(ok, name)
				end
			end
			if #ok > 0 then
				byKnown[r] = ok
			end
		end
		if next(byKnown) == nil then
			byKnown = nil
		end
	end
	if known then
		rebuildKnown()
	end
	local function pickSpeciesAt()
		local pool = (known and not newOk and byKnown) or by
		local rarity = pickRarityAt(rng, pool, not hasHigh, mid)
		if not rarity then
			return nil, nil, false
		end
		local species = pickBiased(rng, pool[rarity], geom.WeightMultipliers, geom.MaxWeight)
		local isNew = known ~= nil and not known[species]
		if isNew then
			newOk = false -- une espece nouvelle (meme celle d'avant) posee ici : pas d'autre espece nouvelle dans ce segment
		end
		if isNew and species ~= curNew then
			-- la prochaine AUTRE espece nouvelle attendra NewSpacing m ; changement d'ile sans espece connue (pool vide) :
			-- l'espece tiree devient la seule nouvelle de la suite (une seule de plus, au raccord des deux iles)
			newOk = false
			curNew = species
			rebuildKnown()
		end
		return species, rarity, isNew
	end
	-- groupes : taille tiree (GroupMix), bornee par l'espece (MaxGroup) et le reste du segment
	local groups, left = {}, n
	while left > 0 do
		local species, rarity, isNew = pickSpeciesAt()
		if not species then
			break
		end
		local size = math.min(Spawner.groupSize(rng:NextNumber()), SpawnProgression.entry(species).MaxGroup, left)
		if isNew then
			size = 1
		end
		if CONFIG.HighRarities[rarity] then
			size = 1 -- une seule apparition Epic / Legendary par segment, jamais en groupe
			hasHigh = true
		end
		table.insert(groups, { Species = species, Rarity = rarity, Size = size, New = isNew })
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
			if gi == 1 and startDist == 0 then
				-- depart (audit v97) : le premier animal reste a portee du canon (<= StartReach), meme avec des groupes etales
				hi = lo
				while hi < #freeD and freeD[hi + 1] <= CONFIG.StartReach do
					hi += 1
				end
			end
			local x = (rng:NextNumber() * 2 - 1) * xHalf
			if lastX and math.abs(x - lastX) < CONFIG.LaneWidth and try <= CONFIG.PlacementTries / 2 then
				x = awayFrom(x, lastX) -- jamais deux groupes dans le meme axe
			end
			local dist = freeD[rng:NextInteger(lo, hi)] + (rng:NextNumber() - 0.5) * 0.5
			if free(x, dist, gap, gi) then
				anchor = place(g.Species, g.Rarity, x, dist, gi)
				anchor.New = g.New or nil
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
					if not aligned and free(x, dist, nil, gi) then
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
		-- fluidite (B) : le dernier animal REEL du segment precedent (geom.Prev) borne le trou quand il est connu
		local lastPrev = -maxGap / 2
		for _, p in ipairs(prev) do
			lastPrev = math.max(lastPrev, p.Dist)
		end
		local ds = { lastPrev }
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
		for ci = 1, #cands, 2 do
			local d = cands[ci]
			if not windowOk(d) then
				continue -- fluidite (B) : position sans place dans sa tranche de Window m : candidate suivante
			end
			local nearX = nil -- animal le plus proche en profondeur : le comblement se pose de l'autre cote (couloirs varies)
			local nearD = math.huge
			for _, a in ipairs(placed) do
				if math.abs(a.Dist - d) < nearD then
					nearD, nearX = math.abs(a.Dist - d), a.X
				end
			end
			for xTry = 1, 12 do
				local x = (rng:NextNumber() * 2 - 1) * xHalf
				if nearX and xTry <= 6 and math.abs(x - nearX) < CONFIG.LaneWidth then
					x = awayFrom(x, nearX)
				end
				local gid = #groups + filled + 1
				if free(x, d, nil, gid) then
					local species, rarity, isNew = pickSpeciesAt()
					if species then
						if CONFIG.HighRarities[rarity] then
							hasHigh = true
						end
						local a = place(species, rarity, x, d, gid)
						a.GroupSize = 1
						a.GapFill = true
						a.New = isNew or nil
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
