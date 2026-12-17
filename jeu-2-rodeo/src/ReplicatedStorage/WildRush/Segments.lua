-- Segments : generation deterministe de la piste par segments de SegmentLength studs (logique pure).
-- Repere piste : le joueur court vers -Z ; le segment i couvre Z de -i*L a -(i+1)*L ; X = centre de couloir.
-- Garantie : chaque rangee d'obstacles laisse un couloir libre (le "chemin"), qui ne bouge que de MaxLaneShift
-- couloir entre deux rangees ; l'ecart entre rangees (>= MinRowSpacing) laisse le temps de s'y deplacer.
-- Un segment est recycle (regenere avec le prochain index) quand il est derriere le joueur.

local Segments = {}

local Spawner
local TrackChunks
if script and script.Parent then
	Spawner = require(script.Parent:WaitForChild("Spawner"))
	TrackChunks = require(script.Parent:WaitForChild("TrackChunks"))
else
	Spawner = require("./Spawner")
	TrackChunks = require("./TrackChunks")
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
-- opts (optionnel, fluidite B) : { Known = { [espece] = true } } especes deja capturees (une seule espece nouvelle visible
-- a la fois, Spawner.CONFIG.NewSpacing) ; sans opts : aucun filtre.
function Segments.newGenerator(seed: number, animals, cfg, weights, opts)
	local self = setmetatable({}, Generator)
	self.known = type(opts) == "table" and type(opts.Known) == "table" and opts.Known or nil
	self.lastNew = nil -- distance de course de la derniere espece nouvelle posee
	self.newSpecies = nil -- et son espece
	self.tail = {} -- animaux de la fin du segment precedent { X, Total } (tranche de Spawner.CONFIG.Window m)
	self.weights = weights -- optionnel : { [espece] = multiplicateur } (bonus des habitats du zoo)
	self.cfg = cfg
	self.animals = animals
	self.seed = seed
	self.rng = Segments.newRng(seed)
	self.Index = 0
	self.lane = math.floor(cfg.LaneCount / 2) -- couloir central ; le depart (x = 0) est entre ce couloir et le suivant
	self.prevDist = 0
	self.prevX = 0
	self.kinds = {} -- [zone] = { Low = { noms sautables }, Tall = { noms non sautables } } (tries : determinisme)
	for zone, kinds in pairs(cfg.Obstacles) do
		local low, tall = {}, {}
		for name, k in pairs(kinds) do
			table.insert(k.Jumpable and low or tall, name)
		end
		table.sort(low)
		table.sort(tall)
		self.kinds[zone] = { Low = low, Tall = tall }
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
		Crates = {},
		Animals = {},
	}

	-- Rangees d'obstacles, style du BLOC tire dans le pool (TrackChunks) : obstacles decales en profondeur (RowJitter) et
	-- dans leur couloir (LateralJitter), petits amas (Cluster), grands ou bas (Tall) ; le couloir du chemin reste libre.
	local chunk = TrackChunks.pick(self.seed, index)
	seg.Chunk = chunk.Id
	blockChance = math.min(TrackChunks.MaxBlockChance, blockChance * chunk.Block)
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
			-- depart (refonte B) : la premiere rangee laisse libres les deux couloirs centraux (le cavalier part de x = 0)
			local startLane = index == 0 and rowNumber == 1 and math.abs(Segments.laneX(l, cfg)) < cfg.LaneWidth
			if l ~= lane and not startLane and blocked < maxBlocked and rng:Chance(blockChance) then
				blocked += 1
				local kinds = self.kinds[zone]
				local list = (rng:Chance(chunk.Tall) and #kinds.Tall > 0 or #kinds.Low == 0) and kinds.Tall or kinds.Low
				local kindName = list[rng:NextInteger(1, #list)]
				local k = cfg.Obstacles[zone][kindName]
				local jz = (rng:NextNumber() * 2 - 1) * TrackChunks.RowJitter
				local jx = (rng:NextNumber() * 2 - 1) * TrackChunks.LateralJitter
				local cx = Segments.laneX(l, cfg)
				table.insert(seg.Obstacles, {
					Kind = kindName,
					X = math.clamp(cx + jx, -(cfg.FieldHalf - k.W / 2), cfg.FieldHalf - k.W / 2),
					Z = row.Z + jz,
					W = k.W,
					D = k.D,
					H = k.H,
					Jumpable = k.Jumpable,
					Breakable = k.Breakable,
					Lane = l,
					Row = rowNumber,
				})
				-- amas : petit obstacle bas colle a cote, dans le meme couloir (jamais dans le couloir du chemin)
				if #kinds.Low > 0 and rng:Chance(chunk.Cluster) then
					local c = TrackChunks.Companion
					local side = jx >= 0 and -1 or 1
					local ox = cx + side * (cfg.LaneWidth / 2 - c.W / 2)
					local oz = row.Z + jz * 0.5 + (rng:NextNumber() * 2 - 1) * 2
					local low = kinds.Low[rng:NextInteger(1, #kinds.Low)]
					table.insert(seg.Obstacles, {
						Kind = low,
						X = math.clamp(ox, -(cfg.FieldHalf - c.W / 2), cfg.FieldHalf - c.W / 2),
						Z = oz,
						W = c.W,
						D = c.D,
						H = c.H,
						Jumpable = true,
						Breakable = cfg.Obstacles[zone][low].Breakable,
						Lane = l,
						Row = rowNumber,
						Companion = true,
					})
				end
			end
		end
		d += spacing + rng:NextInteger(0, 6) -- ecart irregulier entre rangees (jamais sous MinRowSpacing)
	end

	-- Points du chemin (depart = fin du segment precedent) : base des caisses d'argent et des emplacements d'animaux
	local points = { { d = self.prevDist, x = self.prevX } }
	for _, row in ipairs(seg.Rows) do
		table.insert(points, { d = row.Dist, x = Segments.laneX(row.PathLane, cfg) })
	end

	-- Caisses d'argent (D11) : une caisse au plus par intervalle entre deux rangees, posee sur le chemin ; seule source
	-- d'argent de la course. Valeur calculee au contact (Economy.crateValue), pas a la generation.
	local crateEdge = cfg.CrateEdgeMargin
	for i = 1, #points - 1 do
		local a, b = points[i], points[i + 1]
		if rng:Chance(math.min(1, cfg.CratesPerKm * (b.d - a.d) / 1000)) then
			local from = math.max(a.d + crateEdge, index == 0 and TrackChunks.StartClear or 4) -- zone de depart libre
			local to = math.min(b.d - crateEdge, L - 4)
			if to > from then
				local dd = from + rng:NextNumber() * (to - from)
				local t = (dd - a.d) / (b.d - a.d)
				table.insert(seg.Crates, { X = lerp(a.x, b.x, t), Z = -(startDist + dd), Y = cfg.CrateY, Zone = zone })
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
	local prevTail = {}
	for _, t in ipairs(self.tail) do
		table.insert(prevTail, { X = t.X, Dist = t.Total - startDist })
	end
	local tail = {}
	for _, ap in
		ipairs(Spawner.planSegment(zone, self.seed, index, self.animals, obstacles, {
			SegmentLength = L,
			LaneCount = cfg.LaneCount,
			LaneWidth = cfg.LaneWidth,
			MinCount = index == 0 and 1 or 0, -- depart : un animal a apprivoiser devant le joueur
			WeightMultipliers = self.weights,
			Levels = cfg.ExploreLevels, -- apparition progressive (SpawnProgression) ; nil = aucun filtrage par niveau
			StartDist = startDist,
			MaxWeight = 3, -- zoo x avantages d'habitat (PerkRuntime.MAX_WEIGHT) ; sans bonus, aucun effet
			Prev = prevTail, -- fluidite (B) : tranche de Window m et espacement a cheval sur deux segments
			Known = self.known,
			LastNew = self.lastNew,
			NewSpecies = self.newSpecies,
		}))
	do
		if ap.New and startDist + ap.Dist >= (self.lastNew or -math.huge) then
			self.lastNew = startDist + ap.Dist
			self.newSpecies = ap.Species
		end
		if ap.Dist > L - Spawner.CONFIG.Window then
			table.insert(tail, { X = ap.X or Segments.laneX(ap.Lane, cfg), Total = startDist + ap.Dist })
		end
		table.insert(seg.Animals, {
			Name = ap.Species,
			X = ap.X or Segments.laneX(ap.Lane, cfg),
			Z = -(startDist + ap.Dist),
			Lane = ap.Lane,
			Group = ap.Group,
			GroupSize = ap.GroupSize,
		})
	end

	-- Etat pour le segment suivant
	self.tail = tail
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
			local rowIndex = table.find(seg.Rows, row)
			for _, o in ipairs(seg.Obstacles) do
				local inRow = (o.Row ~= nil and o.Row == rowIndex) or (o.Row == nil and o.Z == row.Z)
				if inRow then
					if o.W > cfg.LaneWidth - 2 then
						return false, "obstacle trop large pour son couloir"
					end
					-- l'obstacle (decale) reste DANS son couloir : les couloirs libres le restent
					if math.abs(o.X - Segments.laneX(o.Lane, cfg)) + o.W / 2 > cfg.LaneWidth / 2 + 1e-6 then
						return false, "obstacle hors de son couloir"
					end
					if math.abs(o.Z - row.Z) > TrackChunks.RowBand then
						return false, "obstacle trop loin de sa rangee"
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
		for _, c in ipairs(seg.Crates) do
			for _, o in ipairs(seg.Obstacles) do
				if math.abs(c.X - o.X) < o.W / 2 and math.abs(c.Z - o.Z) < o.D / 2 then
					return false, "caisse dans un obstacle"
				end
			end
		end
	end
	return true, nil
end

return Segments
