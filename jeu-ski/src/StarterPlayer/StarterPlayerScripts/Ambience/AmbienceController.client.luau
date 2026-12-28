-- AmbienceController (client) : applique l'ambiance publiée par le serveur (ReplicatedStorage.Ski_Ambience),
-- adaptée au profil qualité du joueur (attributs Ski_Quality / Ski_ReduceEffects posés par SettingsApply).
-- Les réglages de Lighting faits ici sont locaux au client (aucun effet sur les autres joueurs).
-- Post-traitements possédés : Lighting.Ski_Bloom / Ski_ColorCorrection / Ski_SunRays / Ski_DepthOfField (attribut
-- SkiAmbience) ; SettingsApply ne les modifie pas. Neige : un émetteur local qui suit la caméra (débit borné par
-- AmbienceCore.snowBudget). Ciel : Sky + Workspace.Terrain.Clouds. Nuit : NightLights (lampes, fenêtres, enseignes).
-- Météo vivante : la météo (AmbienceCore.weatherAt, déterministe sur l'heure serveur) module neige, vent, brouillard,
-- nuages ; un raycast vers le haut (<= 4 Hz) coupe la neige à l'intérieur, un raycast vers le bas donne la brume basse.
-- FrostOverlay (givre d'écran) et AmbienceAudio (boucles de vent / montagne / nuit) sont pilotés par le même cycle.
-- Aucune remote : tout se déduit de Ski_Ambience, de l'heure serveur et des réglages locaux.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Ambiences"))
local AmbienceCore = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AmbienceCore"))
local NightLights = require(script.Parent:WaitForChild("NightLights"))
local FrostOverlay = require(script.Parent:WaitForChild("FrostOverlay"))
local AmbienceAudio = require(script.Parent:WaitForChild("AmbienceAudio"))
local CollectionService = game:GetService("CollectionService")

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

-- Dernières valeurs écrites par instance : une propriété n'est réécrite que si elle change (render() tourne à 4-15 Hz).
local appliedProps: { [Instance]: { [string]: any } } = setmetatable({}, { __mode = "k" }) :: any
local function writeProp(inst: Instance, k: string, value: any)
	local ok, err = pcall(function()
		(inst :: any)[k] = value
	end)
	if not ok then
		warn("[Ambience] " .. inst.ClassName .. "." .. k .. " : " .. tostring(err))
	end
end

local function setProps(inst: Instance, values: { [string]: any })
	local cache = appliedProps[inst]
	if not cache then
		cache = {}
		appliedProps[inst] = cache
	end
	for k, v in values do
		local value = if type(v) == "table" then color(v) else v
		if cache[k] ~= value then
			cache[k] = value
			writeProp(inst, k, value)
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
local lastSnowWind: any = nil
local snowOffset = Vector3.new(0, Config.Snow.HeightAbove, 0)
local lastWind = { x = 0, z = 0 }
local applySnow: (any, number, any) -> ()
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
		applySnow(lastSnowState, lastSnowRadius, lastSnowWind) -- plaque recréée (caméra remplacée) : mêmes réglages
	end
end

function applySnow(snow, radius: number, weather: any)
	lastSnowState, lastSnowRadius, lastSnowWind = snow, radius, weather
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
	-- vent : accélération horizontale des flocons et plaque décalée vers l'amont ; réécrit seulement si le vent change
	local wx, wz = AmbienceCore.windVector(weather and weather.windIntensity, weather and weather.windDirection, Config.Wind.MaxAccel)
	if math.abs(wx - lastWind.x) > 0.2 or math.abs(wz - lastWind.z) > 0.2 then
		lastWind.x, lastWind.z = wx, wz
		emitter.Acceleration = Vector3.new(wx, 0, wz)
		local k = Config.Wind.CanopyShift / math.max(Config.Wind.MaxAccel, 1e-3)
		snowOffset = Vector3.new(-wx * k, Config.Snow.HeightAbove, -wz * k)
	end
	if snow.speed ~= lastSnow.speed then
		lastSnow.speed = snow.speed
		emitter.Speed = NumberRange.new(snow.speed * 0.8, snow.speed * 1.2)
	end
	if snow.size ~= lastSnow.size then
		lastSnow.size = snow.size
		emitter.Size = NumberSequence.new(snow.size)
	end
end

-- Lacet du ciel photo (Config.SkyYawDegrees) : aligne le halo solaire peint dans les faces sur le soleil du moteur. Sans effet sur
-- le ciel par défaut. pcall : SkyboxOrientation est récent, son absence ne doit pas casser l'ambiance.
local skyYawApplied: number? = nil
local skyYawTarget: any = nil
local function applySkyYaw(sky: any, textured: boolean)
	local yaw = if textured then Config.SkyYawDegrees or 0 else 0
	if yaw ~= skyYawApplied or sky ~= skyYawTarget then
		local ok = pcall(function()
			sky.SkyboxOrientation = Vector3.new(0, yaw, 0)
		end)
		if ok then
			skyYawApplied, skyYawTarget = yaw, sky
		end
	end
end

local function apply(state)
	setProps(Lighting, state.lighting)
	setProps(single("Atmosphere", "Ski_Atmosphere"), state.atmosphere)
	local sky = single("Sky", "Ski_Sky") :: any
	setProps(sky, state.sky)
	applySkyTextures(sky, state.skyTextures)
	applySkyYaw(sky, state.skyTextures ~= nil)
	applyClouds(state.clouds)
	for _, group in AmbienceCore.PostGroups do
		local post = state.post[group]
		local inst = owned(POST_CLASSES[group], POST_NAMES[group], Lighting) :: any
		inst.Enabled = post.enabled and Workspace:GetAttribute("PerfTrial") ~= "posteffets" -- mesure guidée (PerfSys)
		if post.enabled then
			setProps(inst, post.values)
		end
	end
	applySnow(state.snow, state.limits.snowRadius, state.weather)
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

-- Météo lissée, environnement local (intérieur, brume basse) et état affiché ------------------------------------------
local shown = target() -- ambiance de base affichée (sert de départ à la transition suivante)
local lastGoalId = shown.id
local weather = AmbienceCore.weatherAt(Config, shown.id, Workspace:GetServerTimeNow())
local env = { interior = 0, mist = 0 }
local interiorState = { covered = false, streak = 0 }
local transitioning = false

-- état final = ambiance de base + météo + environnement local ; `shown` n'est jamais modifié
local function render()
	local final = AmbienceCore.applyWeather(Config, shown, weather, env, Workspace:GetServerTimeNow())
	apply(final)
	return final
end

local transitionId = 0
-- Transition de `from` (état affiché par défaut) vers `goal`, déjà avancée de alreadyElapsed secondes ; la durée est celle de
-- l'événement (lever / coucher plus lents) sauf si elle est imposée (reprise à l'arrivée).
local function transitionTo(goal, alreadyElapsed: number, fromState: any?, forcedDuration: number?)
	transitionId += 1
	local myId = transitionId
	local from = fromState or shown
	local duration = forcedDuration or AmbienceCore.transitionSeconds(Config, lastGoalId, goal.id)
	lastGoalId = goal.id
	if duration <= 0 or alreadyElapsed >= duration then
		shown = goal
		transitioning = false
		render()
		return
	end
	transitioning = true
	task.spawn(function()
		local startClock = os.clock() - alreadyElapsed
		while myId == transitionId do
			local t = (os.clock() - startClock) / duration
			shown = AmbienceCore.blend(from, goal, t)
			render()
			if t >= 1 then
				transitioning = false
				break
			end
			task.wait(Config.TickSeconds)
		end
	end)
end

NightLights.start()
-- Arrivée ou reconnexion en pleine transition : on reprend là où en sont les autres joueurs (état mélangé de la rotation),
-- sans flash ni saut. Une ambiance imposée par le serveur (override) s'applique directement.
do
	local resume = AmbienceCore.resume(Config, ReplicatedStorage:GetAttribute("Ski_Ambience"), Workspace:GetServerTimeNow())
	if resume.prevId then
		local prev = AmbienceCore.resolve(Config, resume.prevId, player:GetAttribute("Ski_Quality"), player:GetAttribute("Ski_ReduceEffects") == true, player:GetAttribute("Ski_ParticleScale"))
		shown = AmbienceCore.blend(prev, shown, resume.elapsed / resume.duration)
		render()
		transitionTo(target(), resume.elapsed, prev, resume.duration)
	else
		render()
	end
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

-- Cycle météo à basse fréquence (profil weatherHz) : météo, intérieur, brume basse, givre, sons -------------------------------
local UP = Vector3.new(0, Config.Interior.RayLength, 0)
local DOWN = Vector3.new(0, -Config.LowFog.RayLength, 0)
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true
-- pas de RespectCanCollide : castSolid décide lui-même (les zones Interior invisibles ou non solides doivent rester détectables)
local filterCamera: Instance? = nil
local filterCharacter: Instance? = nil
local lastRay = -1e9

local function refreshFilter(camera: Camera)
	local character = player.Character
	if camera ~= filterCamera or character ~= filterCharacter then
		filterCamera, filterCharacter = camera, character
		rayParams.FilterDescendantsInstances = { camera, character } -- une table seulement quand la caméra ou le personnage change
	end
end

local function isTagged(inst: Instance): boolean
	local node: Instance? = inst
	for _ = 1, 10 do -- pièce, modèle de gare, dossier : le tag peut être sur un ancêtre (gares du décor remplacé)
		if not node or node == Workspace then
			break
		end
		if CollectionService:HasTag(node, Config.Interior.Tag) then
			return true
		end
		node = node.Parent
	end
	return false
end

-- Rayon qui traverse ce qui n'est pas solide (CanCollide faux, transparence >= 0.9), sauf les pièces taguées Interior (zones
-- parfois invisibles). Au plus Interior.MaxCasts tirs. Renvoie la distance totale jusqu'à la première pièce retenue et son tag.
local function castSolid(origin: Vector3, direction: Vector3): (number?, boolean)
	local pos, remaining = origin, direction
	local total = 0
	for _ = 1, Config.Interior.MaxCasts do
		local hit = Workspace:Raycast(pos, remaining, rayParams)
		if not hit then
			return nil, false
		end
		local inst = hit.Instance
		local tagged = isTagged(inst)
		if tagged or (inst.CanCollide and inst.Transparency < 0.9) or inst:IsA("Terrain") then
			return total + hit.Distance, tagged
		end
		-- pièce traversée : on repart juste derrière
		local length = remaining.Magnitude
		local step = hit.Distance + 0.05
		if step >= length then
			return nil, false
		end
		local unit = remaining.Unit
		pos += unit * step
		remaining = unit * (length - step)
		total += step
	end
	return nil, false
end

-- Lectures de raycast (<= Interior.Hz) : toit au-dessus, sol sous la caméra (zone taguée) et hauteur au-dessus du sol (brume basse).
local function sampleEnvironment(camera: Camera): (boolean, number?)
	refreshFilter(camera)
	local origin = camera.CFrame.Position
	local roofDistance, roofTagged = castSolid(origin, UP)
	local floorDistance, floorTagged = castSolid(origin, DOWN)
	return AmbienceCore.interiorCovered(Config, roofDistance, roofTagged, if floorTagged then floorDistance else nil), floorDistance
end

local lastTick = os.clock()
task.spawn(function()
	while true do
		local profile = shown.limits
		local now = os.clock()
		local dt = math.min(now - lastTick, 2)
		lastTick = now
		local serverNow = Workspace:GetServerTimeNow()
		-- tempête et halo : phase publiée par le serveur (Ski_Storm / Ski_StormAt / Ski_StormUntil), intensité calculée ici
		local phase = ReplicatedStorage:GetAttribute("Ski_Storm")
		local stormAt, stormUntil = ReplicatedStorage:GetAttribute("Ski_StormAt"), ReplicatedStorage:GetAttribute("Ski_StormUntil")
		local storm, halo = 0, 0
		if type(phase) == "string" and type(stormAt) == "number" and type(stormUntil) == "number" then
			storm = AmbienceCore.stormLevel(Config, phase, serverNow, stormAt, stormUntil)
			halo = AmbienceCore.haloLevel(Config, phase, serverNow, stormUntil)
		end
		weather = AmbienceCore.smoothWeather(weather, AmbienceCore.weatherAt(Config, shown.id, serverNow, storm, halo), dt, Config.Weather.SmoothSeconds)
		local camera = Workspace.CurrentCamera
		if camera and now - lastRay >= 1 / Config.Interior.Hz then
			lastRay = now
			local covered, height = sampleEnvironment(camera)
			AmbienceCore.interiorUpdate(interiorState, covered, Config.Interior.Confirm)
			env.mist = AmbienceCore.stepToward(env.mist, AmbienceCore.lowFogFactor(Config, height), dt / 2)
		end
		env.interior = AmbienceCore.stepToward(env.interior, if interiorState.covered then 1 else 0, dt / Config.Interior.FadeSeconds)
		-- pendant une transition, la boucle de transition rend déjà (15 Hz)
		local final = if transitioning then AmbienceCore.applyWeather(Config, shown, weather, env, serverNow) else render()
		-- givre d'écran : neige x vent, coupé par qualité 1, « réduire les effets » et le réglage weather_frost
		local frostOn = profile.frost and player:GetAttribute("Ski_ReduceEffects") ~= true and player:GetAttribute("Ski_WeatherFrost") ~= false
		FrostOverlay.update(
			if frostOn then AmbienceCore.frostLevel(Config, final.snow.rate, profile.snowMaxParticles / Config.Snow.LifetimeMax, weather.windIntensity, env.interior) else 0,
			dt,
			frostOn
		)
		AmbienceAudio.update(shown.id, weather, env.interior, profile.soundLayers, dt)
		task.wait(1 / math.clamp(profile.weatherHz, 0.5, 4))
	end
end)
