-- AmbienceController (client) : applique l'ambiance publiée par le serveur (ReplicatedStorage.Ski_Ambience),
-- adaptée au profil qualité du joueur (attributs Ski_Quality / Ski_ReduceEffects posés par SettingsApply).
-- Les réglages de Lighting faits ici sont locaux au client (aucun effet sur les autres joueurs).
-- Post-traitements possédés : Lighting.Ski_Bloom / Ski_ColorCorrection / Ski_SunRays / Ski_DepthOfField (attribut
-- SkiAmbience) ; SettingsApply ne les modifie pas. Neige : un émetteur local qui suit la caméra.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.Ambiences)
local AmbienceCore = require(ReplicatedStorage.Shared.AmbienceCore)

local player = Players.LocalPlayer

local POST_CLASSES = {
	bloom = "BloomEffect",
	colorCorrection = "ColorCorrectionEffect",
	sunRays = "SunRaysEffect",
	depthOfField = "DepthOfFieldEffect",
}
local POST_NAMES = {
	bloom = "Ski_Bloom",
	colorCorrection = "Ski_ColorCorrection",
	sunRays = "Ski_SunRays",
	depthOfField = "Ski_DepthOfField",
}

local function color(v): Color3
	return Color3.fromRGB(math.floor(v[1] + 0.5), math.floor(v[2] + 0.5), math.floor(v[3] + 0.5))
end

local function owned(className: string, name: string, parent: Instance): Instance
	local inst = parent:FindFirstChild(name)
	if inst and inst:IsA(className) then
		return inst
	end
	inst = Instance.new(className)
	inst.Name = name
	inst:SetAttribute("SkiAmbience", true)
	inst.Parent = parent
	return inst
end

-- Atmosphere / Sky : réutilise ceux du décor s'ils existent (un seul de chaque est pris en compte par le moteur).
local function single(className: string, name: string): Instance
	local existing = Lighting:FindFirstChildOfClass(className)
	if existing then
		return existing
	end
	return owned(className, name, Lighting)
end

local function setProps(inst: Instance, values: { [string]: any })
	for k, v in values do
		local value = if type(v) == "table" then color(v) else v
		local ok, err = pcall(function()
			(inst :: any)[k] = value
		end)
		if not ok then
			warn("[Ambience] " .. inst.ClassName .. "." .. k .. " : " .. tostring(err))
		end
	end
end

-- Neige : une plaque invisible au-dessus de la caméra, émetteur dirigé vers le bas.
local snowPart: BasePart? = nil
local snowEmitter: ParticleEmitter? = nil
local function ensureSnow()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	if snowPart and snowPart.Parent == camera then
		return
	end
	local part = Instance.new("Part")
	part.Name = "Ski_SnowCanopy"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Size = Vector3.new(140, 1, 140)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Snow"
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Lifetime = NumberRange.new(4, 6)
	emitter.SpreadAngle = Vector2.new(12, 12)
	emitter.LightEmission = 0.2
	emitter.LightInfluence = 1
	emitter.Rate = 0
	emitter.Parent = part
	part.Parent = camera
	snowPart, snowEmitter = part, emitter
end

local function applySnow(snow)
	ensureSnow()
	if not snowEmitter then
		return
	end
	snowEmitter.Rate = snow.rate
	snowEmitter.Enabled = snow.rate > 0
	snowEmitter.Speed = NumberRange.new(snow.speed * 0.8, snow.speed * 1.2)
	snowEmitter.Size = NumberSequence.new(snow.size)
end

local function apply(state)
	setProps(Lighting, state.lighting)
	setProps(single("Atmosphere", "Ski_Atmosphere"), state.atmosphere)
	local sky = single("Sky", "Ski_Sky") :: any
	setProps(sky, state.sky)
	pcall(function()
		sky.CelestialBodiesShown = state.sky.SunAngularSize > 0 or state.sky.MoonAngularSize > 0
	end)
	for _, group in AmbienceCore.PostGroups do
		local post = state.post[group]
		local inst = owned(POST_CLASSES[group], POST_NAMES[group], Lighting) :: any
		inst.Enabled = post.enabled
		if post.enabled then
			setProps(inst, post.values)
		end
	end
	applySnow(state.snow)
end

local function target()
	return AmbienceCore.resolve(Config, ReplicatedStorage:GetAttribute("Ski_Ambience"), player:GetAttribute("Ski_Quality"), player:GetAttribute("Ski_ReduceEffects") == true)
end

local shown = target() -- état affiché (sert de départ à la transition suivante)
apply(shown)

local transitionId = 0
local function transitionTo(goal, alreadyElapsed: number)
	transitionId += 1
	local myId = transitionId
	local from = shown
	local duration = Config.TransitionSeconds
	if duration <= 0 or alreadyElapsed >= duration then
		shown = goal
		apply(goal)
		return
	end
	task.spawn(function()
		local startClock = os.clock() - alreadyElapsed
		while myId == transitionId do
			local t = (os.clock() - startClock) / duration
			shown = AmbienceCore.blend(from, goal, t)
			apply(shown)
			if t >= 1 then
				break
			end
			task.wait(Config.TickSeconds)
		end
	end)
end

ReplicatedStorage:GetAttributeChangedSignal("Ski_Ambience"):Connect(function()
	local at = ReplicatedStorage:GetAttribute("Ski_AmbienceAt")
	local elapsed = if type(at) == "number" then math.max(0, Workspace:GetServerTimeNow() - at) else 0
	transitionTo(target(), elapsed)
end)

-- Changement de qualité ou d'accessibilité : bascule immédiate (pas de transition visible voulue).
local function onSettings()
	transitionTo(target(), math.huge)
end
player:GetAttributeChangedSignal("Ski_Quality"):Connect(onSettings)
player:GetAttributeChangedSignal("Ski_ReduceEffects"):Connect(onSettings)

-- La plaque de neige suit la caméra (Heartbeat léger : une affectation de CFrame).
game:GetService("RunService").RenderStepped:Connect(function()
	local camera = Workspace.CurrentCamera
	if snowPart and camera then
		snowPart.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, 40, 0))
	end
end)
