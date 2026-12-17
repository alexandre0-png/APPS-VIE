-- SceneryClient : construit le decor du parcours COTE CLIENT (rien n'est replique) a partir du plan pur Scenery.lua.
-- Decor v3 : plaine large entre deux falaises en strates (Canyon.lua), sol craquele, arbres voxel ; materiau lisse par defaut
-- (aplats pastel), materiau par objet si le plan en donne un (neige des sommets, glace polaire).
-- - segments cur-Scenery.Behind .. cur+Scenery.Ahead (fenetre du decor), construits progressivement
--   (<= PerFrame pieces par image) et rendus au pool derriere le joueur (jamais Destroy en course) ;
-- - budgets de pieces : 600 (PC, v95) / 180 (mobile), culling par distance, horizon (anneau de montagnes) qui suit le
--   joueur, lointain v95 (plaine basse et collines au-dela des falaises, ancrees et recyclees : Scenery.farLands) ;
-- - modeles approuves (Assets.Decor, Props et Tiles via Scenery.assetFor, copies par le serveur dans ReplicatedStorage.WildRushDecor) quand ils sont legers
--   et presents, sinon formes procedurales low poly colorees (aucun crash si absents).
-- Entrees : attributs du joueur poses par Track (RunSeed, RunZones, TrackOriginX, RunCourseEnd = mur transversal de la
-- course de tutoriel) ; mode "run" / "hub" (WildRushClient).
-- Graphismes 2 : sol en degrade (chemin de galop, bandes de bord, dalles), aretes des strates, oiseaux d'ambiance en vol
-- (Scenery.birdPose, PC) et herbes qui bougent (Scenery.swayAngles, PC : DeviceProfile.QUALITY.High.GrassSway).
-- Aucune regle de jeu : le decor est sans collision (CanCollide / CanQuery / CanTouch = false). Les falaises « bloquent »
-- par construction : leur pied est toujours au-dela de la borne laterale du serveur (FieldHalf, Behaviour.bounds).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local Segments = require(WildRush:WaitForChild("Segments"))
local Scenery = require(WildRush:WaitForChild("Scenery"))
local AssetGauge = require(WildRush:WaitForChild("AssetGauge"))
local Launch = require(WildRush:WaitForChild("Launch"))
local DeviceProfile = require(WildRush:WaitForChild("DeviceProfile"))

local SceneryClient = {}

local RAD = math.pi / 180
local MANAGE_INTERVAL = 0.2
local CULL_INTERVAL = 0.5
local HORIZON_COLOR_SECONDS = 4

local state = {
	Started = false,
	Mode = "hub",
	Player = nil,
	Folder = nil,
	Quality = "High",
	Budget = Scenery.Budgets.High,
	Seed = nil,
	OriginX = 0,
	Zones = nil,
	CloseAt = nil,
	Segs = {}, -- [index] = { Items = { { Item, Parts = {}, Built, Queued, Cost } } }
	Queue = {},
	QueueHead = 1,
	Alive = 0,
	Pool = { Block = {}, Ball = {}, Cyl = {} },
	AssetPool = {},
	Manage = 0,
	Cull = 0,
	Attr = 0,
	Horizon = nil, -- { Items = { { CF = , Parts = { { Part, Pos, Size, Rot, Color } } } }, Cost = n }
	HorizonColors = nil,
	HorizonZone = nil,
	Far = nil, -- { Items = { { Item, Parts = { { Part, Shape, Local, Key } }, Z } }, Cost = n } : lointain v95
	Birds = nil, -- graphismes 2 : { Items = { { Left = Part, Right = Part } }, Cost = n } : oiseaux d'ambiance (PC)
	Conn = nil,
	AssetInfo = {},
	SwayOn = false, -- graphismes 2 : herbes qui bougent (DeviceProfile.QUALITY[q].GrassSway)
	Sway = {}, -- [entry] = true : touffes construites a animer
	SwayClock = 0,
	SwayTick = 0,
}

-- PIECES ---------------------------------------------------------------------------------------------------------------

local function newPart(shape)
	local part = Instance.new("Part")
	part.Name = "Decor"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if shape == "Ball" then
		local mesh = Instance.new("SpecialMesh")
		mesh.Name = "Shape"
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = part
	elseif shape == "Cyl" then
		part.Shape = Enum.PartType.Cylinder
	end
	return part
end

local function acquire(shape)
	local pool = state.Pool[shape]
	local part = table.remove(pool)
	if not part then
		part = newPart(shape)
	end
	return part
end

local function release(shape, part)
	part.Parent = nil
	table.insert(state.Pool[shape], part)
end

local function rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end

local MATERIALS = {}
local function materialFor(name)
	if not name then
		return Enum.Material.SmoothPlastic
	end
	local m = MATERIALS[name]
	if m == nil then
		local ok, value = pcall(function()
			return Enum.Material[name]
		end)
		m = ok and value or Enum.Material.SmoothPlastic
		MATERIALS[name] = m
	end
	return m
end

local function placePart(part, data, origin, color, cast)
	part.Size = Vector3.new(data.Size[1], data.Size[2], data.Size[3])
	part.CFrame = CFrame.new(origin + Vector3.new(data.Pos[1], data.Pos[2], data.Pos[3]))
		* CFrame.Angles(0, data.Yaw, 0)
		* CFrame.Angles(data.Rot[1] * RAD, data.Rot[2] * RAD, data.Rot[3] * RAD)
	part.Color = color
	part.CastShadow = cast
	if data.Color == "Water" then
		part.Transparency = 0.12
	else
		part.Transparency = 0
	end
end

-- MODELES APPROUVES ---------------------------------------------------------------------------------------------------------

local function assetTemplate(key)
	local info = state.AssetInfo[key]
	if info ~= nil then
		return info or nil
	end
	local folder = ReplicatedStorage:FindFirstChild("WildRushDecor")
	local model = folder and folder:FindFirstChild(key)
	if not model then
		return nil -- pas encore copie par le serveur : on reessaiera au prochain objet
	end
	local count = 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			count += 1
		end
	end
	if model:IsA("BasePart") then
		count += 1
	end
	if count == 0 or count > Scenery.MaxAssetParts then
		state.AssetInfo[key] = false -- trop lourd pour de l'instanciation en masse : toujours procedural
		return nil
	end
	state.AssetInfo[key] = { Model = model, Parts = count }
	return state.AssetInfo[key]
end

local function buildAsset(item, kind, key, origin)
	if state.Quality ~= "High" then
		return nil
	end
	local info = assetTemplate(key)
	if not info or state.Alive + info.Parts > state.Budget.Parts then
		return nil
	end
	local pool = state.AssetPool[key]
	local model = pool and table.remove(pool)
	if not model then
		local ok, copy = pcall(function()
			return info.Model:Clone()
		end)
		if not ok or not copy then
			return nil
		end
		model = copy
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				d.CastShadow = false
			end
		end
	end
	local ok = pcall(function()
		-- garde-fou unique (AssetGauge, famille Decor) : pivot centre-bas, echelle relative vers la hauteur de la recette,
		-- emprise bornee (Scenery.assetMaxFoot). Un modele plat ou mal proportionne (hauteur minuscule => facteur d'echelle
		-- enorme) ne devient jamais une piece geante : il repasse en forme procedurale pour toujours (un warn par modele)
		local fits = AssetGauge.guard(model, "Decor", {
			Id = key,
			Target = Scenery.assetTarget(kind, item.Scale),
			MaxLen = Scenery.assetMaxFoot(kind, item.Scale),
		}, { CFrame = CFrame, Enum = Enum, warn = warn, print = print, Diag = Launch.on("DIAGNOSTICS") })
		if not fits then
			error("modele hors gabarit")
		end
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.CastShadow = false
			end
		end
		local pivot = model:GetPivot()
		local box, size = model:GetBoundingBox()
		local localCenter = pivot:PointToObjectSpace(box.Position)
		model:PivotTo(
			CFrame.new(origin + Vector3.new(item.X, item.Y - Scenery.assetSink(kind, item.Scale) + size.Y / 2, item.Z))
				* CFrame.Angles(0, item.Rot, 0)
				* CFrame.new(-localCenter)
		)
		model.Parent = state.Folder
	end)
	if not ok then
		pcall(function()
			model:Destroy()
		end)
		state.AssetInfo[key] = false -- plus jamais ce modele : forme procedurale
		return nil
	end
	return { Model = model, Key = key, Cost = info.Parts }
end

-- OBJETS --------------------------------------------------------------------------------------------------------------------

local function originVector()
	return Vector3.new(state.OriginX, 0, 0)
end

local function buildItem(entry)
	local item = entry.Item
	local kind = Scenery.Kinds[item.Kind]
	local origin = originVector()
	entry.Parts = {}
	entry.Cost = 0
	-- modele approuve (Assets.Decor / Props / Tiles selon le biome) ; nil => recette procedurale
	local assetKey = Scenery.assetFor(item.Zone, item.Kind)
	if assetKey then
		local asset = buildAsset(item, kind, assetKey, origin)
		if asset then
			entry.Asset = asset
			entry.Cost = asset.Cost
			state.Alive += asset.Cost
			entry.Built = true
			if state.SwayOn and kind.Sway then
				entry.SwayPivot = CFrame.new(origin + Vector3.new(item.X, item.Y, item.Z))
				entry.SwayBase = asset.Model:GetPivot()
				state.Sway[entry] = true
			end
			return
		end
	end
	-- ombres : arbres, rochers et falaises (PC) ; jamais les dalles de sol ni les details minuscules
	local cast = state.Quality == "High" and item.Plane >= 2 and item.Kind ~= "Vine"
	local material = materialFor(item.Material)
	for _, data in ipairs(Scenery.parts(item)) do
		local part = acquire(data.Shape)
		placePart(part, data, origin, rgb(Scenery.partColor(item.Zone, data.Color, item.Shade)), cast)
		part.Material = material
		part.Parent = state.Folder
		table.insert(entry.Parts, { Part = part, Shape = data.Shape })
	end
	entry.Cost = #entry.Parts
	state.Alive += entry.Cost
	entry.Built = true
	if state.SwayOn and kind.Sway then
		entry.SwayPivot = CFrame.new(origin + Vector3.new(item.X, item.Y, item.Z))
		for _, p in ipairs(entry.Parts) do
			p.Base = p.Part.CFrame
		end
		state.Sway[entry] = true
	end
end

local function unbuildItem(entry)
	if not entry.Built then
		return
	end
	state.Sway[entry] = nil
	entry.SwayPivot, entry.SwayBase = nil, nil
	if entry.Asset then
		entry.Asset.Model.Parent = nil
		state.AssetPool[entry.Asset.Key] = state.AssetPool[entry.Asset.Key] or {}
		table.insert(state.AssetPool[entry.Asset.Key], entry.Asset.Model)
		entry.Asset = nil
	end
	for _, p in ipairs(entry.Parts) do
		release(p.Shape, p.Part)
	end
	entry.Parts = {}
	state.Alive -= entry.Cost
	entry.Cost = 0
	entry.Built = false
end

local function enqueue(entry)
	if not entry.Queued and not entry.Built then
		entry.Queued = true
		table.insert(state.Queue, entry)
	end
end

local function dropSegment(index)
	local seg = state.Segs[index]
	if not seg then
		return
	end
	for _, entry in ipairs(seg.Items) do
		entry.Dead = true
		unbuildItem(entry)
	end
	state.Segs[index] = nil
end

local function clearAll()
	for index in pairs(table.clone(state.Segs)) do
		dropSegment(index)
	end
	state.Queue, state.QueueHead = {}, 1
	state.Alive = (state.Horizon and state.Horizon.Cost or 0)
		+ (state.Far and state.Far.Cost or 0)
		+ (state.Birds and state.Birds.Cost or 0)
end

local function clearHorizon()
	local h = state.Horizon
	if h then
		for _, m in ipairs(h.Items) do
			for _, p in ipairs(m.Parts) do
				release(p.Shape, p.Part)
			end
		end
		state.Alive -= h.Cost
		state.Horizon = nil
	end
	state.HorizonColors = nil
	state.HorizonZone = nil
	local far = state.Far
	if far then
		for _, m in ipairs(far.Items) do
			for _, p in ipairs(m.Parts) do
				release(p.Shape, p.Part)
			end
		end
		state.Alive -= far.Cost
		state.Far = nil
	end
	local birds = state.Birds
	if birds then
		for _, b in ipairs(birds.Items) do
			release("Block", b.Left)
			release("Block", b.Right)
		end
		state.Alive -= birds.Cost
		state.Birds = nil
	end
end

-- HORIZON ----------------------------------------------------------------------------------------------------------------------

local HORIZON_KEYS = { "Far", "Far2", "Cap" }

local function buildHorizon()
	clearHorizon()
	local list = Scenery.horizon(state.Seed, state.Quality)
	local h = { Items = {}, Cost = 0 }
	for _, m in ipairs(list) do
		local item = {
			Kind = m.Kind,
			Plane = 4,
			Zone = "Savanna",
			X = 0,
			Y = 0,
			Z = 0,
			Rot = 0,
			Scale = m.Scale,
			Shade = m.Shade,
		}
		local entry = { Angle = m.Angle, Dist = m.Dist, Rot = m.Rot, Parts = {}, Shade = m.Shade }
		for _, data in ipairs(Scenery.parts(item)) do
			local part = acquire(data.Shape)
			part.Size = Vector3.new(data.Size[1], data.Size[2], data.Size[3])
			part.CastShadow = false
			part.Parent = state.Folder
			table.insert(entry.Parts, {
				Part = part,
				Shape = data.Shape,
				Local = CFrame.new(data.Pos[1], data.Pos[2], data.Pos[3])
					* CFrame.Angles(data.Rot[1] * RAD, data.Rot[2] * RAD, data.Rot[3] * RAD),
				Key = data.Color,
			})
			h.Cost += 1
		end
		table.insert(h.Items, entry)
	end
	state.Horizon = h
	state.Alive += h.Cost
	-- lointain (v95) : dalles de plaine basse et collines, posees a leur premiere mise a jour (updateFar)
	local far = { Items = {}, Cost = 0 }
	for _, it in ipairs(Scenery.farLands(state.Seed, state.Quality)) do
		local item = {
			Kind = it.Kind,
			X = 0,
			Y = it.Y,
			Z = 0,
			Top = (it.Y or 0) + (it.H or 0) / 2,
			W = it.W,
			H = it.H,
			D = it.D,
			Rot = it.Rot,
			Scale = it.Scale,
		}
		local entry = { Item = it, Parts = {}, Z = nil }
		for _, data in ipairs(Scenery.parts(item)) do
			local part = acquire(data.Shape)
			part.Size = Vector3.new(data.Size[1], data.Size[2], data.Size[3])
			part.CastShadow = false
			part.Transparency = 0
			part.Material = Enum.Material.SmoothPlastic
			table.insert(entry.Parts, {
				Part = part,
				Shape = data.Shape,
				Local = CFrame.new(data.Pos[1], data.Pos[2], data.Pos[3])
					* CFrame.Angles(0, data.Yaw, 0)
					* CFrame.Angles(data.Rot[1] * RAD, data.Rot[2] * RAD, data.Rot[3] * RAD),
				Key = data.Color,
			})
			far.Cost += 1
		end
		table.insert(far.Items, entry)
	end
	state.Far = far
	state.Alive += far.Cost
	-- oiseaux d'ambiance en vol (graphismes 2, PC : Budgets.High.Birds) : deux ailes plates sombres par oiseau
	local nBirds = state.Budget.Birds or 0
	if nBirds > 0 then
		local B = Scenery.Birds
		local birds = { Items = {}, Cost = 0 }
		for _ = 1, nBirds do
			local wings = {}
			for _, side in ipairs({ "Left", "Right" }) do
				local part = acquire("Block")
				part.Size = Vector3.new(B.Span, B.Thick, B.Chord)
				part.CastShadow = false
				part.Transparency = 0
				part.Material = Enum.Material.SmoothPlastic
				part.Parent = state.Folder
				wings[side] = part
				birds.Cost += 1
			end
			table.insert(birds.Items, wings)
		end
		state.Birds = birds
		state.Alive += birds.Cost
	end
end

-- Oiseaux : pose relative au cavalier (Scenery.birdPose : toujours au-dessus des falaises), ailes battant autour du corps.
local function updateBirds(pos, zone)
	local birds = state.Birds
	if not birds then
		return
	end
	local B = Scenery.Birds
	local t = os.clock()
	-- fluidite (C) : couleur reecrite seulement au changement de zone (avant : 6 ecritures de Color a chaque image)
	local recolor = birds.Zone ~= zone
	local color = recolor and rgb(Scenery.partColor(zone, "Bird", 1)) or nil
	birds.Zone = zone
	for i, wings in ipairs(birds.Items) do
		local pose = Scenery.birdPose(state.Seed or 0, i, t)
		local body = CFrame.new(pos.X + pose.X, pose.Y, pos.Z + pose.Z) * CFrame.Angles(0, pose.Yaw, 0)
		wings.Left.CFrame = body * CFrame.Angles(0, 0, -pose.Flap) * CFrame.new(-B.Span / 2, 0, 0)
		wings.Right.CFrame = body * CFrame.Angles(0, 0, pose.Flap) * CFrame.new(B.Span / 2, 0, 0)
		if recolor then
			wings.Left.Color = color
			wings.Right.Color = color
		end
	end
end

-- Herbes qui bougent (graphismes 2, PC) : inclinaison douce autour du pied de chaque touffe proche (Scenery.swayAngles),
-- a Scenery.Sway.Hz, au plus Sway.Limit touffes par passe ; aucune collision, aucune regle de jeu.
local function updateSway(dt, pos)
	if not state.SwayOn then
		return
	end
	local S = Scenery.Sway
	state.SwayClock += dt
	state.SwayTick += dt
	if state.SwayTick < 1 / S.Hz then
		return
	end
	state.SwayTick = 0
	local t = state.SwayClock
	local n = 0
	for entry in pairs(state.Sway) do
		if n >= S.Limit then
			break
		end
		local item = entry.Item
		-- fluidite (C) : seulement les touffes DANS LE CHAMP (devant le cavalier jusqu'a Reach, derriere jusqu'a Behind)
		local ahead = pos.Z - item.Z
		if entry.SwayPivot and ahead <= S.Reach and ahead >= -S.Behind then
			n += 1
			local ax, az = Scenery.swayAngles(t, item.X, item.Z)
			local pivot = entry.SwayPivot
			local tilt = pivot * CFrame.Angles(ax, 0, az) * pivot:Inverse()
			if entry.Asset and entry.SwayBase then
				entry.Asset.Model:PivotTo(tilt * entry.SwayBase)
			else
				for _, p in ipairs(entry.Parts) do
					if p.Base then
						p.Part.CFrame = tilt * p.Base
					end
				end
			end
		end
	end
end

-- Lointain : chaque objet garde sa place dans le monde ; il n'est deplace (et recolore selon la zone) que lorsqu'il sort de
-- la fenetre autour du joueur (Scenery.wrapZ), donc presque jamais : aucun cout par image.
local function updateFar(pos)
	local far = state.Far
	if not far then
		return
	end
	for _, m in ipairs(far.Items) do
		local it = m.Item
		local z = Scenery.wrapZ(it.Base, pos.Z, it.Ahead, it.Period)
		if not m.Z or math.abs(z - m.Z) > 1 then
			m.Z = z
			local zone = Scenery.zoneAtZ(z, state.Zones, GameConfig)
			local base = CFrame.new(state.OriginX + it.X, 0, z)
			for _, p in ipairs(m.Parts) do
				p.Part.CFrame = base * p.Local
				p.Part.Color = rgb(Scenery.farColor(zone, p.Key, it.Shade))
				if p.Part.Parent ~= state.Folder then
					p.Part.Parent = state.Folder
				end
			end
		end
	end
end

local function horizonTarget(zone)
	local out = {}
	for _, key in ipairs(HORIZON_KEYS) do
		out[key] = Scenery.partColor(zone, key, 1)
	end
	return out
end

local function updateHorizon(dt, pos, zone)
	local h = state.Horizon
	if not h then
		return
	end
	local target = horizonTarget(zone)
	if not state.HorizonColors then
		state.HorizonColors = target -- premiere pose : pas de fondu
	else
		local k = math.clamp(dt / HORIZON_COLOR_SECONDS * 3, 0, 1)
		for _, key in ipairs(HORIZON_KEYS) do
			local cur, tgt = state.HorizonColors[key], target[key]
			cur[1] += (tgt[1] - cur[1]) * k
			cur[2] += (tgt[2] - cur[2]) * k
			cur[3] += (tgt[3] - cur[3]) * k
		end
	end
	for _, m in ipairs(h.Items) do
		local base = CFrame.new(pos.X + math.sin(m.Angle) * m.Dist, 0, pos.Z - math.cos(m.Angle) * m.Dist)
			* CFrame.Angles(0, m.Rot, 0)
		for _, p in ipairs(m.Parts) do
			p.Part.CFrame = base * p.Local
			local c = state.HorizonColors[p.Key] or state.HorizonColors.Far
			p.Part.Color = Color3.fromRGB(
				math.clamp(c[1] * m.Shade, 0, 255),
				math.clamp(c[2] * m.Shade, 0, 255),
				math.clamp(c[3] * m.Shade, 0, 255)
			)
		end
	end
end

-- BOUCLE ---------------------------------------------------------------------------------------------------------------------------

local function rootPosition()
	local character = state.Player and state.Player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return root and root.Position or nil
end

local function wantItem(entry, z)
	return math.abs(entry.Item.Z - z) <= state.Budget.Cull + (entry.Item.Rz or 0)
end

local function refreshSegments(z)
	local cur = Segments.indexAt(z, GameConfig)
	local lo, hi = Scenery.liveRange(cur, GameConfig)
	for index in pairs(table.clone(state.Segs)) do
		if index < lo or index > hi then
			dropSegment(index)
		end
	end
	for index = lo, hi do
		if not state.Segs[index] then
			local plan = Scenery.segmentPlan(
				state.Seed,
				index,
				GameConfig,
				{ Quality = state.Quality, Zones = state.Zones, CloseAt = state.CloseAt }
			)
			local seg = { Items = {} }
			for _, item in ipairs(plan) do
				table.insert(seg.Items, { Item = item, Parts = {}, Built = false, Queued = false, Cost = 0 })
			end
			state.Segs[index] = seg
		end
	end
	-- distance : tout ce qui est a portee et pas encore construit part en file ; le reste est rendu au pool
	for _, seg in pairs(state.Segs) do
		for _, entry in ipairs(seg.Items) do
			if wantItem(entry, z) then
				enqueue(entry)
			elseif entry.Built then
				unbuildItem(entry)
			end
		end
	end
end

local function drain()
	local created = 0
	local queue = state.Queue
	while state.QueueHead <= #queue and created < state.Budget.PerFrame do
		local entry = queue[state.QueueHead]
		queue[state.QueueHead] = false
		state.QueueHead += 1
		entry.Queued = false
		if not entry.Dead and not entry.Built then
			local cost = Scenery.partsOf(entry.Item)
			if state.Alive + cost <= state.Budget.Parts then
				buildItem(entry)
				created += entry.Cost
			end
		end
	end
	if state.QueueHead > #queue then
		state.Queue, state.QueueHead = {}, 1
	end
end

local function step(dt)
	if state.Mode ~= "run" then
		return
	end
	local player = state.Player
	state.Attr += dt
	if state.Attr >= 0.25 or not state.Seed then
		state.Attr = 0
		local seed = player:GetAttribute("RunSeed")
		local originX = player:GetAttribute("TrackOriginX") or 0
		local closeAt = player:GetAttribute("RunCourseEnd")
		if type(closeAt) ~= "number" or closeAt <= 0 then
			closeAt = nil
		end
		if type(seed) ~= "number" then
			return
		end
		if seed ~= state.Seed or originX ~= state.OriginX or closeAt ~= state.CloseAt then
			clearAll()
			clearHorizon()
			state.Seed, state.OriginX, state.CloseAt = seed, originX, closeAt
			state.Zones = Scenery.parseZones(player:GetAttribute("RunZones"))
			state.Manage, state.Cull = MANAGE_INTERVAL, CULL_INTERVAL
			buildHorizon()
		end
	end
	if not state.Seed then
		return
	end
	local pos = rootPosition()
	if not pos then
		return
	end
	local z = pos.Z
	state.Manage += dt
	state.Cull += dt
	if state.Manage >= MANAGE_INTERVAL then
		state.Manage = 0
		if state.Cull >= CULL_INTERVAL then
			state.Cull = 0
		end
		refreshSegments(z)
	end
	drain()
	local zone = Scenery.zoneAtZ(z, state.Zones, GameConfig)
	updateHorizon(dt, pos, zone)
	updateFar(pos)
	updateBirds(pos, zone)
	updateSway(dt, pos)
end

-- API ----------------------------------------------------------------------------------------------------------------------------------

function SceneryClient.start(player)
	if state.Started then
		return
	end
	state.Started = true
	state.Player = player
	-- selecteur unique d'appareil : telephone / tablette = budget Low (180 pieces), PC / console = High (600)
	local profile = DeviceProfile.fromServices(UserInputService, nil, workspace.CurrentCamera)
	state.Quality = profile.Settings.Scenery
	state.Budget = Scenery.Budgets[state.Quality]
	state.SwayOn = profile.Settings.GrassSway == true and state.Quality == "High" -- jamais sur mobile
	local folder = Instance.new("Folder")
	folder.Name = "WildRushScenery"
	folder.Parent = workspace
	state.Folder = folder
	state.Conn = RunService.Heartbeat:Connect(function(dt)
		local ok, err = pcall(step, dt)
		if not ok then
			warn("[WildRush] scenographie :", err)
			state.Mode = "hub" -- on coupe le decor plutot que de spammer l'erreur
			pcall(function()
				clearAll()
				clearHorizon()
				state.Seed = nil
			end)
		end
	end)
end

-- "run" : decor actif ; "hub" : decor retire (le bateau du zoo a son propre environnement).
function SceneryClient.setMode(mode)
	if mode == state.Mode then
		return
	end
	state.Mode = mode
	if mode ~= "run" then
		clearAll()
		clearHorizon()
		state.Seed = nil
	else
		state.Attr = 1
	end
end

function SceneryClient.stats()
	local items, built, segs = 0, 0, 0
	for _, seg in pairs(state.Segs) do
		segs += 1
		for _, entry in ipairs(seg.Items) do
			items += 1
			if entry.Built then
				built += 1
			end
		end
	end
	return {
		Mode = state.Mode,
		Quality = state.Quality,
		Seed = state.Seed,
		Parts = state.Alive,
		Items = items,
		Built = built,
		Segments = segs,
		Budget = state.Budget.Parts,
		Horizon = (state.Horizon and state.Horizon.Cost or 0)
			+ (state.Far and state.Far.Cost or 0)
			+ (state.Birds and state.Birds.Cost or 0),
		Sway = (function()
			local n = 0
			for _ in pairs(state.Sway) do
				n += 1
			end
			return n
		end)(),
	}
end

return SceneryClient
