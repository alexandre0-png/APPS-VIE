-- Segments : generation deterministe de la piste par segments de SegmentLength studs (logique pure).
-- Repere piste : le joueur court vers -Z ; le segment i couvre Z de -i*L a -(i+1)*L ; X = centre de couloir.
-- Garantie : chaque rangee d'obstacles laisse un couloir libre (le "chemin"), qui ne bouge que de MaxLaneShift
-- couloir entre deux rangees ; l'ecart entre rangees (>= MinRowSpacing) laisse le temps de s'y deplacer.
-- Un segment est recycle (regenere avec le prochain index) quand il est derriere le joueur.

local Segments = {}

local Spawner
if script and script.Parent then
	Spawner = require(script.Parent:WaitForChild("Spawner"))
else
	Spawner = require("./Spawner")
end

-- PRNG deterministe (LCG, arithmetique exacte sous 2^53) : meme graine => meme piste, Roblox comme Lune.
function Segments.newRng(seed: number)
	local state = math.floor(math.abs(seed)) % 4294967296
	local rng = {}
	local function raw(): number
		state = (state * 1664525 + 1013904223) % 4294967296
		return state / 4294967296
	end
	for _ = 1, 4 do
		raw()
	end
	function rng:NextNumber(): number
		return raw()
	end
	function rng:NextInteger(a: number, b: number): number
		return a + math.floor(raw() * (b - a + 1))
	end
	function rng:Chance(p: number): boolean
		return raw() < p
	end
	return rng
end

-- Parametres d'une ile : valeurs de cfg, remplacees par cfg.IslandOverrides[zone] (meme generateur pour toutes les iles).
function Segments.islandParams(cfg, zone: string)
	local out = setmetatable({}, { __index = cfg })
	for k, v in pairs((cfg.IslandOverrides or {})[zone] or {}) do
		rawset(out, k, v)
	end
	return out
end

function Segments.difficulty(index: number, cfg): number
	return math.min(1, math.max(0, index) / cfg.DifficultyRampSegments)
end

function Segments.zoneAtIndex(index: number, cfg): string
	local n = #cfg.Zones
	return cfg.Zones[(math.floor(index / cfg.ZoneSegments) % n) + 1]
end

function Segments.indexAt(z: number, cfg): number
	return math.max(0, math.floor(-z / cfg.SegmentLength))
end

function Segments.zoneAt(z: number, cfg): string
	return Segments.zoneAtIndex(Segments.indexAt(z, cfg), cfg)
end

function Segments.laneX(lane: number, cfg): number
	return (lane - (cfg.LaneCount + 1) / 2) * cfg.LaneWidth
end

-- Segment derriere le joueur : a recycler.
function Segments.isStale(segIndex: number, curIndex: number, cfg): boolean
	return segIndex < curIndex - cfg.SegmentsBehind
end

-- Nombre de segments a generer pour couvrir curIndex + SegmentsAhead, sachant que nextIndex est le prochain a creer.
function Segments.needed(curIndex: number, nextIndex: number, cfg): number
	return math.max(0, curIndex + cfg.SegmentsAhead - nextIndex + 1)
end

-- Nombre de segments simultanement vivants (anneau recycle).
function Segments.ringSize(cfg): number
	return cfg.SegmentsAhead + cfg.SegmentsBehind + 1
end

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local Generator = {}
Generator.__index = Generator

-- animals : AnimalConfig.Animals. Etat : prochain index, couloir du chemin, derniere position du chemin.
function Segments.newGenerator(seed: number, animals, cfg, weights)
	local self = setmetatable({}, Generator)
	self.weights = weights -- optionnel : { [espece] = multiplicateur } (bonus des habitats du zoo)
	self.cfg = cfg
	self.animals = animals
	self.seed = seed
	self.rng = Segments.newRng(seed)
	self.Index = 0
	self.lane = math.floor(cfg.LaneCount / 2) -- couloir central ; le depart (x = 0) est entre ce couloir et le suivant
	self.prevDist = 0
	self.prevX = 0
	self.kinds = {}
	for zone, kinds in pairs(cfg.Obstacles) do
		local names = {}
		for name in pairs(kinds) do
			table.insert(names, name)
		end
		table.sort(names)
		self.kinds[zone] = names
	end
	return self
end

function Generator:Next()
	local cfg, rng = self.cfg, self.rng
	local index = self.Index
	self.Index += 1
	local L = cfg.SegmentLength
	local diff = Segments.difficulty(index, cfg)
	local zone = Segments.zoneAtIndex(index, cfg)
	local startDist = index * L
	local P = Segments.islandParams(cfg, zone)
	local spacing = math.max(P.MinRowSpacing, math.floor(lerp(P.RowSpacingEasy, P.RowSpacingHard, diff) + 0.5))
	local blockChance = lerp(P.BlockChanceEasy, P.BlockChanceHard, diff)
	local maxBlocked = cfg.LaneCount - cfg.MinFreeLanes

	local seg = {
		Index = index,
		Zone = zone,
		Difficulty = diff,
		StartZ = -startDist,
		EndZ = -(startDist + L),
		Rows = {},
		Obstacles = {},
		Coins = {},
		Animals = {},
	}

	-- Rangees d'obstacles
	local d = index == 0 and cfg.FirstRowStart or cfg.RowStart
	local rowNumber = 0
	while d <= L - cfg.RowEndMargin do
		rowNumber += 1
		local lane = math.clamp(self.lane + rng:NextInteger(-cfg.MaxLaneShift, cfg.MaxLaneShift), 1, cfg.LaneCount)
		self.lane = lane
		local row = { Z = -(startDist + d), Dist = d, PathLane = lane }
		table.insert(seg.Rows, row)
		local blocked = 0
		for l = 1, cfg.LaneCount do
			if l ~= lane and blocked < maxBlocked and rng:Chance(blockChance) then
				blocked += 1
				local kindName = self.kinds[zone][rng:NextInteger(1, #self.kinds[zone])]
				local k = cfg.Obstacles[zone][kindName]
				table.insert(seg.Obstacles, {
					Kind = kindName,
					X = Segments.laneX(l, cfg),
					Z = row.Z,
					W = k.W,
					D = k.D,
					H = k.H,
					Jumpable = k.Jumpable,
					Breakable = k.Breakable,
					Lane = l,
					Row = rowNumber,
				})
			end
		end
		d += spacing
	end

	-- Points du chemin (depart = fin du segment precedent) : base des pieces et des emplacements d'animaux
	local points = { { d = self.prevDist, x = self.prevX } }
	for _, row in ipairs(seg.Rows) do
		table.insert(points, { d = row.Dist, x = Segments.laneX(row.PathLane, cfg) })
	end

	-- Pieces : le long du chemin entre deux points, sur une marge des rangees
	local coinEdge = cfg.CoinEdgeMargin
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		if rng:Chance(cfg.CoinChance) then
			-- petit groupe de pieces au sol, place a un endroit du chemin (pas de ligne continue ni de pieces en l'air)
			local from = math.max(a.d + coinEdge, 4)
			local to = math.min(b.d - coinEdge, L - 4)
			local count = rng:NextInteger(cfg.CoinGroupMin, cfg.CoinGroupMax)
			local span = (count - 1) * cfg.CoinSpacing
			if to - from >= span then
				local dd = from + rng:NextNumber() * (to - from - span)
				for _ = 1, count do
					local t = (dd - a.d) / (b.d - a.d)
					table.insert(seg.Coins, { X = lerp(a.x, b.x, t), Z = -(startDist + dd), Y = cfg.CoinY })
					dd += cfg.CoinSpacing
				end
			end
		end
	end

	-- Animaux : apparitions planifiees par Spawner ; les rangees d'obstacles comptent dans toutes leurs voies
	local obstacles = {}
	for _, row in ipairs(seg.Rows) do
		for lane = 1, cfg.LaneCount do
			table.insert(obstacles, { Segment = index, Lane = lane, Dist = row.Dist })
		end
	end
	for _, ap in
		ipairs(Spawner.planSegment(zone, self.seed, index, self.animals, obstacles, {
			SegmentLength = L,
			LaneCount = cfg.LaneCount,
			MinCount = index == 0 and 1 or 0, -- depart : un animal a apprivoiser devant le joueur
			WeightMultipliers = self.weights,
			MaxWeight = 3, -- zoo x avantages d'habitat (PerkRuntime.MAX_WEIGHT) ; sans bonus, aucun effet
		}))
	do
		table.insert(seg.Animals, {
			Name = ap.Species,
			X = Segments.laneX(ap.Lane, cfg),
			Z = -(startDist + ap.Dist),
			Lane = ap.Lane,
		})
	end

	-- Etat pour le segment suivant
	local last = points[#points]
	self.prevDist = last.d - L
	self.prevX = last.x
	return seg
end

-- Validation independante du generateur : aucune configuration impossible.
-- chain : tableau de segments consecutifs depuis l'index 0. Retourne (ok, message).
function Segments.validateChain(chain, cfg): (boolean, string?)
	local reach = {}
	reach[math.floor(cfg.LaneCount / 2)] = true
	reach[math.floor(cfg.LaneCount / 2) + 1] = true
	local lastZ = nil
	local allRows = {}
	for _, seg in ipairs(chain) do
		for _, row in ipairs(seg.Rows) do
			table.insert(allRows, row.Z)
			if lastZ and lastZ - row.Z < cfg.MinRowSpacing then
				return false, string.format("segment %d : rangees trop proches (%.1f)", seg.Index, lastZ - row.Z)
			end
			lastZ = row.Z
			local blocked = {}
			local blockedCount = 0
			for _, o in ipairs(seg.Obstacles) do
				if o.Z == row.Z then
					if o.W > cfg.LaneWidth - 2 then
						return false, "obstacle trop large pour son couloir"
					end
					if o.X ~= Segments.laneX(o.Lane, cfg) then
						return false, "obstacle hors du centre de son couloir"
					end
					if not blocked[o.Lane] then
						blocked[o.Lane] = true
						blockedCount += 1
					end
				end
			end
			if cfg.LaneCount - blockedCount < cfg.MinFreeLanes then
				return false, string.format("segment %d : pas assez de couloirs libres", seg.Index)
			end
			local nextReach = {}
			local any = false
			for lane = 1, cfg.LaneCount do
				if not blocked[lane] then
					for r in pairs(reach) do
						if math.abs(r - lane) <= cfg.MaxLaneShift then
							nextReach[lane] = true
							any = true
							break
						end
					end
				end
			end
			if not any then
				return false, string.format("segment %d : aucun couloir libre atteignable", seg.Index)
			end
			reach = nextReach
		end
	end
	for _, seg in ipairs(chain) do
		for _, a in ipairs(seg.Animals) do
			for _, z in ipairs(allRows) do
				if math.abs(a.Z - z) < cfg.AnimalClearance then
					return false, "animal trop pres d'une rangee"
				end
			end
		end
		for _, c in ipairs(seg.Coins) do
			for _, o in ipairs(seg.Obstacles) do
				if math.abs(c.X - o.X) < o.W / 2 and math.abs(c.Z - o.Z) < o.D / 2 then
					return false, "piece dans un obstacle"
				end
			end
		end
	end
	return true, nil
end

return Segments
