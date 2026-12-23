--!strict
-- SignBuilder : crée les panneaux (piste, danger, virage, limite) à partir de SignPlan, et des panneaux libres (village).
-- Textes : `Label` en français + attribut `LabelKey` (Config/Locale, session Interface). NON TESTÉ DANS STUDIO.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local TrackKit = require(Shared:WaitForChild("TrackKit")) :: any
local SignPlan = require(script.Parent:WaitForChild("SignPlan")) :: any

local SignBuilder = {}

local function localizedLabel(parent: Instance, text: string, key: string?, position: UDim2, size: UDim2, font: Enum.Font, color: Color3, prefix: string?)
	local label = Instance.new("TextLabel")
	label.Position = position
	label.Size = size
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = font
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.6
	if key then
		label:SetAttribute("LabelKey", key) -- traduit côté client (World/SignLocalizer)
		if prefix then
			label:SetAttribute("LabelPrefix", prefix)
		end
	end
	label.Parent = parent
end

local DIFFICULTY_COLOR: { [string]: Color3 } = {
	green = Color3.fromRGB(40, 160, 80),
	blue = Color3.fromRGB(40, 100, 220),
	red = Color3.fromRGB(210, 50, 50),
	black = Color3.fromRGB(25, 25, 25),
	freeride = Color3.fromRGB(240, 130, 30),
	snowpark = Color3.fromRGB(40, 200, 190),
}
local KIND_COLOR: { [string]: Color3 } = {
	finish = Color3.fromRGB(200, 40, 40),
	hazard = Color3.fromRGB(245, 190, 0),
	turn = Color3.fromRGB(35, 35, 40),
	limit = Color3.fromRGB(255, 120, 0),
	info = Color3.fromRGB(50, 70, 110),
}

-- Panneau générique : poteau + planche avec texte (SurfaceGui), face avant vers `facing` (point regardé).
function SignBuilder.make(parent: Instance, name: string, pos: Vector3, facing: Vector3, text: string, sub: string?, color: Color3, textColor: Color3?, textKey: string?, prefix: string?): Model
	local model = Instance.new("Model")
	model.Name = name
	local post = Instance.new("Part")
	post.Name = "Post"
	post.Anchored = true
	post.CanCollide = false
	post.CanQuery = false
	post.CanTouch = false
	post.Size = Vector3.new(0.5, 6, 0.5)
	post.CFrame = CFrame.new(pos + Vector3.new(0, 3, 0))
	post.Color = Color3.fromRGB(90, 90, 96)
	post.Material = Enum.Material.Metal
	post.Parent = model
	local board = Instance.new("Part")
	board.Name = "Board"
	board.Anchored = true
	board.CanCollide = false
	board.CanQuery = false
	board.CanTouch = false
	board.Size = Vector3.new(6, 3.4, 0.3)
	board.CFrame = CFrame.lookAt(pos + Vector3.new(0, 6.2, 0), Vector3.new(facing.X, pos.Y + 6.2, facing.Z))
	board.Color = color
	board.Material = Enum.Material.SmoothPlastic
	board.Parent = model
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.MaxDistance = 220
	gui.Parent = board
	localizedLabel(gui, text, textKey, UDim2.fromScale(0, 0), UDim2.fromScale(1, if sub then 0.62 else 1), Enum.Font.GothamBold, textColor or Color3.new(1, 1, 1), prefix)
	if sub then
		localizedLabel(gui, sub, nil, UDim2.fromScale(0, 0.62), UDim2.fromScale(1, 0.38), Enum.Font.Gotham, textColor or Color3.new(1, 1, 1), nil)
	end
	model.PrimaryPart = board
	model.Parent = parent
	return model
end

-- Panneau de piste : repère procédural (poteau + planche) remplaçable par Sign_Trail_<difficulté> (DecorSwap), plaque de texte invisible
-- portant le texte sur les DEUX faces (le sens de la façade du modèle importé reste à confirmer dans Studio). Poteau orienté pour que
-- le +Z du repère regarde vers `facing` : après le lacet de 180° de DecorFit.placement, la façade du modèle regarde l'amont.
function SignBuilder.makeTrail(parent: Instance, name: string, pos: Vector3, facing: Vector3, modelName: string, text: string, textKey: string?, prefix: string?, sub: string, color: Color3): Model
	local plate = SignPlan.PLATE
	local model = Instance.new("Model")
	model.Name = name
	local lookAway = Vector3.new(pos.X * 2 - facing.X, pos.Y, pos.Z * 2 - facing.Z)
	local post = Instance.new("Part")
	post.Name = "Post"
	post.Anchored = true
	post.CanCollide = false
	post.CanQuery = false
	post.CanTouch = false
	post.Size = Vector3.new(0.5, 7.8, 0.5)
	post.CFrame = CFrame.lookAt(pos + Vector3.new(0, 3.9, 0), lookAway + Vector3.new(0, 3.9, 0))
	post.Color = Color3.fromRGB(138, 106, 74)
	post.Material = Enum.Material.Wood
	post:SetAttribute("ModelName", modelName)
	post:SetAttribute("SwapDestroy", true)
	post:SetAttribute("SwapHides", "Board")
	post:SetAttribute("SwapPlate", "TextPlate")
	post:SetAttribute("SwapPlateThickness", plate.thickness)
	game:GetService("CollectionService"):AddTag(post, "DecorPlaceholder")
	post.Parent = model
	local look = CFrame.lookAt(pos + Vector3.new(0, plate.centerY, 0), Vector3.new(facing.X, pos.Y + plate.centerY, facing.Z))
	local board = Instance.new("Part")
	board.Name = "Board"
	board.Anchored = true
	board.CanCollide = false
	board.CanQuery = false
	board.CanTouch = false
	board.Size = Vector3.new(3.58, 3, 0.1)
	board.CFrame = look
	board.Color = color
	board.Material = Enum.Material.SmoothPlastic
	board.Parent = model
	local tp = Instance.new("Part")
	tp.Name = "TextPlate"
	tp.Anchored = true
	tp.CanCollide = false
	tp.CanQuery = false
	tp.CanTouch = false
	tp.CastShadow = false
	tp.Transparency = 1
	tp.Size = Vector3.new(plate.width, plate.height, 0.12)
	tp.CFrame = look
	tp.Parent = model
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local gui = Instance.new("SurfaceGui")
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 60
		gui.MaxDistance = 160
		gui.LightInfluence = 0.4
		gui.Parent = tp
		localizedLabel(gui, text, textKey, UDim2.fromScale(0.04, 0.08), UDim2.fromScale(0.92, 0.58), Enum.Font.GothamBold, Color3.new(1, 1, 1), prefix)
		localizedLabel(gui, sub, nil, UDim2.fromScale(0.04, 0.68), UDim2.fromScale(0.92, 0.26), Enum.Font.Gotham, Color3.new(1, 1, 1), nil)
	end
	model.PrimaryPart = board
	model.Parent = parent
	return model
end

-- Panneaux d'une piste : un Model par tronçon n'est pas nécessaire (peu de panneaux) ; regroupés dans `Signs` (Atomic).
function SignBuilder.buildTrack(prep: any, root: Folder)
	local group = Instance.new("Model")
	group.Name = "Signs"
	group.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	local track = prep.track
	for _, sign in ipairs(SignPlan.forTrack(prep, TrackKit)) do
		local w = TrackKit.worldPoint(prep, sign.s, sign.lateral)
		local ground = TrackKit.heightAt(prep, w.x, w.z)
		local p = TrackKit.pointAt(prep, sign.s)
		local pos = Vector3.new(w.x, ground, w.z)
		local upstream = pos - Vector3.new(p.tx, 0, p.tz) * 10 -- la face avant regarde vers l'amont
		local color = if sign.kind == "trail" then DIFFICULTY_COLOR[track.difficulty] else KIND_COLOR[sign.kind]
		local prefix = if sign.glyph then sign.glyph .. " " else nil
		local text = (prefix or "") .. sign.label
		local sub = if sign.kind == "trail" then ("%d m"):format(math.floor(track.length * 0.28)) else nil
		local trailModel = if sign.kind == "trail" then SignPlan.trailModel(track.difficulty) else nil
		local model
		if trailModel then
			model = SignBuilder.makeTrail(group, sign.id, pos, upstream, trailModel, text, sign.labelKey, prefix, sub or "", color)
		else
			model = SignBuilder.make(group, sign.id, pos, upstream, text, sub, color, if sign.kind == "hazard" then Color3.new(0, 0, 0) else nil, sign.labelKey, prefix)
		end
		model:SetAttribute("TrackId", track.id)
		model:SetAttribute("Kind", sign.kind)
		model:SetAttribute("LabelKey", sign.labelKey)
		CollectionService:AddTag(model, "LocalizedSign")
	end
	group.Parent = root
end

-- Filets de protection (Net_Fence_8, 8 × 4) le long des zones de rochers : deux rangées au bord de piste, au plus 14 panneaux par zone.
function SignBuilder.buildNets(prep: any, root: Folder)
	local track = prep.track
	local group
	for _, z in ipairs(track.zones) do
		if z.kind == "rocks" then
			group = group or Instance.new("Model")
			group.Name = "Nets"
			local side = if (z.lat0 + z.lat1) / 2 >= 0 then 1 else -1
			local count = 0
			local s = z.s0
			while s + 8 <= z.s1 and count < 14 do
				local w = TrackKit.worldPoint(prep, s + 4, if side > 0 then z.lat0 - 2 else z.lat1 + 2)
				local p = TrackKit.pointAt(prep, s + 4)
				local gy = TrackKit.heightAt(prep, w.x, w.z)
				local net = Instance.new("Part")
				net.Name = "Net"
				net.Anchored = true
				net.CanCollide = false
				net.CanQuery = false
				net.CanTouch = false
				net.Size = Vector3.new(8, 4, 0.3)
				net.CFrame = CFrame.lookAt(Vector3.new(w.x, gy + 2, w.z), Vector3.new(w.x + p.tx, gy + 2, w.z + p.tz))
				net.Color = Color3.fromRGB(255, 120, 0)
				net.Material = Enum.Material.Fabric
				net.Transparency = 0.25
				net:SetAttribute("ModelName", "Net_Fence_8")
				net:SetAttribute("SwapDestroy", true) -- le modèle remplace le repère (pas de pièce doublée)
				CollectionService:AddTag(net, "DecorPlaceholder")
				net.Parent = group
				count += 1
				s += 8
			end
		end
	end
	if group then
		group.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		group.Parent = root
	end
end

-- Lampadaires de remplacement des pistes éclairées : lumière DÉSACTIVÉE (attribut Night = false) ; le futur cycle jour/nuit
-- active les lampes taguées `NightLamp`. Au plus ~16 lumières par piste (budget perf).
function SignBuilder.buildLamps(prep: any, root: Folder)
	local group = Instance.new("Model")
	group.Name = "Lamps"
	group.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	for i, l in ipairs(SignPlan.lamps(prep, 40)) do
		local w = TrackKit.worldPoint(prep, l.s, l.lateral)
		local ground = TrackKit.heightAt(prep, w.x, w.z)
		local post = Instance.new("Part")
		post.Name = "Lamp_" .. i
		post.Anchored = true
		post.CanCollide = false
		post.CanQuery = false
		post.CanTouch = false
		post.Size = Vector3.new(0.6, 14, 0.6)
		post.CFrame = CFrame.new(w.x, ground + 7, w.z)
		post.Color = Color3.fromRGB(70, 70, 76)
		post.Material = Enum.Material.Metal
		post:SetAttribute("ModelName", "Lamp_Night")
		CollectionService:AddTag(post, "DecorPlaceholder")
		local bulb = Instance.new("PointLight")
		bulb.Range = 30
		bulb.Brightness = 1.5
		bulb.Color = Color3.fromRGB(255, 226, 170)
		bulb.Shadows = false
		bulb.Enabled = false
		bulb.Parent = post
		CollectionService:AddTag(post, "NightLamp")
		post.Parent = group
	end
	group.Parent = root
end

-- Traces de ski (lot 1 photoréalisme) : fines bandes sombres le long du damage, posées sur le sol réel, regroupées en un Model Atomic.
function SignBuilder.buildMarks(prep: any, root: Folder)
	local MarkPlan = require(script.Parent:WaitForChild("MarkPlan")) :: any
	local group = Instance.new("Model")
	group.Name = "SkiMarks"
	group.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	for _, line in ipairs(MarkPlan.lines(prep)) do
		local prev: Vector3? = nil
		for _, pt in ipairs(line.points) do
			local w = TrackKit.worldPoint(prep, pt[1], pt[2])
			local pos = Vector3.new(w.x, TrackKit.heightAt(prep, w.x, w.z) + 0.05, w.z)
			if prev then
				local mid = (prev + pos) / 2
				local seg = Instance.new("Part")
				seg.Name = "SkiMark"
				seg.Anchored = true
				seg.CanCollide = false
				seg.CanQuery = false
				seg.CanTouch = false
				seg.CastShadow = false
				seg.Size = Vector3.new(0.35, 0.08, (pos - prev).Magnitude + 0.1)
				seg.CFrame = CFrame.lookAt(mid, pos)
				seg.Color = Color3.fromRGB(196, 207, 222)
				seg.Material = Enum.Material.Snow
				seg.Transparency = 0.25
				seg.Parent = group
			end
			prev = pos
		end
	end
	group.Parent = root
end

SignBuilder.KIND_COLOR = KIND_COLOR
return SignBuilder
