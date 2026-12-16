-- AmbienceController (client) : applique l'ambiance publiée par le serveur (ReplicatedStorage.Ski_Ambience),
-- adaptée au profil qualité du joueur (attributs Ski_Quality / Ski_ReduceEffects posés par SettingsApply).
-- Les réglages de Lighting faits ici sont locaux au client (aucun effet sur les autres joueurs).
-- Post-traitements possédés : Lighting.Ski_Bloom / Ski_ColorCorrection / Ski_SunRays / Ski_DepthOfField (attribut
-- SkiAmbience) ; SettingsApply ne les modifie pas. Neige : un émetteur local qui suit la caméra (débit borné par
-- AmbienceCore.snowBudget). Ciel : Sky + Workspace.Terrain.Clouds. Nuit : NightLights (lampes, fenêtres, enseignes).
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.Ambiences)
local AmbienceCore = require(ReplicatedStorage.Shared.AmbienceCore)
local NightLights = require(script.Parent.NightLights)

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

-- Nuages : l'objet Clouds de Terrain (créé s'il manque). Cover/Density/Color/Enabled par ambiance.
local function applyClouds(clouds)
	local terrain = Workspace:FindFirstChildOfClass("Terrain")
	if not terrain then
		return
	end
	local inst = terrain:FindFirstChildOfClass("Clouds")
	if not inst then
		inst = Instance.new("Clouds")
		inst:SetAttribute("SkiAmbience", true)
		inst.Parent = terrain
	end
	setProps(inst, clouds)
end

-- Textures de ciel : appliquées seulement si l'utilisateur en a fourni (Config.SkyTextures) ; sinon les valeurs d'origine
-- du Sky (ciel Roblox par défaut ou celui du décor) sont mémorisées puis restaurées.
local skyDefaults: { [string]: any }? = nil
local function applySkyTextures(sky: any, textures: { [string]: string }?)
	if not skyDefaults then
		if not textures then
			return -- rien à restaurer tant qu'aucune texture n'a été posée
		end
		local saved = {}
		for _, field in AmbienceCore.SkyTextureFields do
			saved[field] = sky[field]
		end
		skyDefaults = saved
	end
	local defaults = skyDefaults :: { [string]: any }
	for _, field in AmbienceCore.SkyTextureFields do
		local value = if textures and textures[field] then textures[field] else defaults[field]
		if sky[field] ~= value then
			sky[field] = value
		end
	end
end

-- Neige : une plaque invisible au-dessus de la caméra, émetteur dirigé vers le bas, créé une seule fois.
-- Aucune allocation par frame : les propriétés ne sont réécrites que si la valeur change.
local snowPart: BasePart? = nil
local snowEmitter: ParticleEmitter? = nil
local snowRadius = 0
local snowActive = false
local lastSnow = { rate = -1, speed = -1, size = -1 }
local lastSnowState: any = nil -- dernière neige demandée : réappliquée si la plaque est recréée
local lastSnowRadius = 0
local applySnow: (any, number) -> ()
local function ensureSnow()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	if snowPart and snowPart.Parent == camera then
		return
	end
	if snowPart then
		snowPart:Destroy() -- ancienne caméra remplacée : pas de plaque orpheline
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
	emitter.Texture = Config.Snow.Texture -- texture intégrée au moteur
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Lifetime = NumberRange.new(Config.Snow.LifetimeMin, Config.Snow.LifetimeMax)
	emitter.SpreadAngle = Vector2.new(12, 12)
	emitter.LightEmission = 0.2
	emitter.LightInfluence = 1
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.1, 0.25),
		NumberSequenceKeypoint.new(0.85, 0.25),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Rate = 0
	emitter.Enabled = false
	emitter.Parent = part
	part.Parent = camera
	snowPart, snowEmitter = part, emitter
	snowRadius = 0
	lastSnow = { rate = -1, speed = -1, size = -1 }
	if lastSnowState then
		applySnow(lastSnowState, lastSnowRadius) -- plaque recréée (caméra remplacée) : mêmes réglages
	end
end

function applySnow(snow, radius: number)
	lastSnowState, lastSnowRadius = snow, radius
	ensureSnow()
	local emitter, part = snowEmitter, snowPart
	if not emitter or not part then
		return
	end
	if radius ~= snowRadius then
		snowRadius = radius
		part.Size = Vector3.new(radius * 2, 1, radius * 2)
	end
	if snow.rate ~= lastSnow.rate then
		lastSnow.rate = snow.rate
		local camera = Workspace.CurrentCamera
		if camera and snow.rate > 0 then
			part.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, Config.Snow.HeightAbove, 0)) -- évite une émission à l'origine
		end
		emitter.Rate = snow.rate
		emitter.Enabled = snow.rate > 0
	end
	snowActive = snow.rate > 0
	if snow.speed ~= lastSnow.speed then
		lastSnow.speed = snow.speed
		emitter.Speed = NumberRange.new(snow.speed * 0.8, snow.speed * 1.2)
	end
	if snow.size ~= lastSnow.size then
		lastSnow.size = snow.size
		emitter.Size = NumberSequence.new(snow.size)
	end
end

local function apply(state)
	setProps(Lighting, state.lighting)
	setProps(single("Atmosphere", "Ski_Atmosphere"), state.atmosphere)
	local sky = single("Sky", "Ski_Sky") :: any
	setProps(sky, state.sky)
	applySkyTextures(sky, state.skyTextures)
	applyClouds(state.clouds)
	for _, group in AmbienceCore.PostGroups do
		local post = state.post[group]
		local inst = owned(POST_CLASSES[group], POST_NAMES[group], Lighting) :: any
		inst.Enabled = post.enabled
		if post.enabled then
			setProps(inst, post.values)
		end
	end
	applySnow(state.snow, state.limits.snowRadius)
	NightLights.setLimits(state.limits.nightLightsMax, state.limits.nightEmissiveMax)
	NightLights.setLevel(state.lamps)
end

local function target()
	return AmbienceCore.resolve(
		Config,
		ReplicatedStorage:GetAttribute("Ski_Ambience"),
		player:GetAttribute("Ski_Quality"),
		player:GetAttribute("Ski_ReduceEffects") == true,
		player:GetAttribute("Ski_ParticleScale")
	)
end

NightLights.start()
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
player:GetAttributeChangedSignal("Ski_ParticleScale"):Connect(onSettings)

local snowOffset = Vector3.new(0, Config.Snow.HeightAbove, 0)
-- La plaque de neige suit la caméra (Heartbeat léger : une affectation de CFrame).
game:GetService("RunService").RenderStepped:Connect(function()
	local camera = Workspace.CurrentCamera
	-- inactif sans neige (les flocons déjà émis vivent dans le monde, pas dans la plaque)
	if snowActive and camera and AmbienceCore.snowNeedsRebuild(true, true, snowPart ~= nil and snowPart.Parent == camera) then
		ensureSnow() -- CurrentCamera remplacée : la plaque orpheline est détruite et recréée (une seule fois)
	end
	if snowActive and snowPart and camera then
		snowPart.CFrame = CFrame.new(camera.CFrame.Position + snowOffset)
	end
end)
