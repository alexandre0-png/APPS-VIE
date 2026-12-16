-- BiomeLighting : eclairage propre a chaque biome, applique COTE CLIENT.
-- En course : le profil de la zone sous le joueur (LightingProfiles) est approche en douceur (4 s) : Lighting
-- (ClockTime, Brightness, Ambient, OutdoorAmbient, ombres douces), Atmosphere, ColorCorrection, Bloom, Sky.
-- Au hub : retour a l'eclairage d'origine du lieu (releve au demarrage ; profil Hub de repli).
-- Mobile : pas de Bloom (Atmosphere + ColorCorrection seulement). Technology (Future / ShadowMap) : propriete du lieu,
-- non modifiable par script. Les valeurs sont des points de depart a regler a l'oeil dans Studio.
-- v95 (R10) : teinte solaire (ColorShift_Top/Bottom), exposition, SunRays discrets (PC), nuages Terrain.Clouds (PC) et
-- FX d'ambiance de l'ile en course (IslandFx : pollen, feuilles, neige, petales) : UN emetteur de particules au-dessus du
-- cavalier, debit plafonne (mobile : debit reduit, IslandFx.Budgets). Rien n'est replique, aucune regle de jeu.
-- Graphismes 2 : soleil par ile (Lighting.GeographicLatitude, Sky.SunAngularSize : LightingProfiles Sun), grading modere ;
-- au hub, latitude et taille du soleil d'origine du lieu (relevees au demarrage).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local Scenery = require(WildRush:WaitForChild("Scenery"))
local LightingProfiles = require(WildRush:WaitForChild("LightingProfiles"))
local IslandFx = require(WildRush:WaitForChild("IslandFx"))
local DeviceProfile = require(WildRush:WaitForChild("DeviceProfile"))

local BiomeLighting = {}

local state = {
	Started = false,
	Mode = "hub",
	Player = nil,
	Mobile = false,
	Lighting = nil,
	Atmosphere = nil,
	Correction = nil,
	Bloom = nil,
	Sky = nil,
	SunRays = nil,
	Clouds = nil,
	Fx = nil, -- { Anchor = Part, Emitter = ParticleEmitter, Zone = nom } : FX d'ambiance de l'ile
	HubProfile = nil,
	Current = nil,
	Target = nil,
	Zone = nil,
	Moving = 0, -- secondes restantes de transition active
	Poll = 0,
	Conn = nil,
}

local function set(obj, prop, value)
	pcall(function()
		obj[prop] = value
	end)
end

local function color(c)
	return Color3.new(c[1] / 255, c[2] / 255, c[3] / 255)
end

local function toRgb(c3)
	if typeof(c3) ~= "Color3" then
		return nil
	end
	return { c3.R * 255, c3.G * 255, c3.B * 255 }
end

local function findOrCreate(lighting, class, name)
	local found = lighting:FindFirstChildOfClass(class)
	if found then
		return found, false
	end
	local obj = Instance.new(class)
	obj.Name = name
	obj.Parent = lighting
	return obj, true
end

-- Eclairage d'origine du lieu : base = profil Hub, remplace par les valeurs lisibles (nombres / couleurs) du lieu.
local function snapshotHub(lighting)
	local p = LightingProfiles.deepCopy(LightingProfiles.Hub)
	local function number(prop, key)
		local ok, v = pcall(function()
			return lighting[prop]
		end)
		if ok and type(v) == "number" then
			p[key] = v
		end
	end
	number("ClockTime", "ClockTime")
	number("Brightness", "Brightness")
	local okA, a = pcall(function()
		return lighting.Ambient
	end)
	local okO, o = pcall(function()
		return lighting.OutdoorAmbient
	end)
	if okA and toRgb(a) then
		p.Ambient = toRgb(a)
	end
	if okO and toRgb(o) then
		p.OutdoorAmbient = toRgb(o)
	end
	number("ExposureCompensation", "Exposure")
	local okL, lat = pcall(function()
		return lighting.GeographicLatitude
	end)
	local sky = lighting:FindFirstChildOfClass("Sky")
	local okS, size = pcall(function()
		return sky and sky.SunAngularSize
	end)
	p.Sun = {
		Latitude = (okL and type(lat) == "number") and lat or p.Sun.Latitude,
		Size = (okS and type(size) == "number") and size or p.Sun.Size,
	}
	for prop, key in pairs({ ColorShift_Top = "ColorShiftTop", ColorShift_Bottom = "ColorShiftBottom" }) do
		local ok, c = pcall(function()
			return lighting[prop]
		end)
		if ok and toRgb(c) then
			p[key] = toRgb(c)
		end
	end
	return p
end

-- Nuages de la carte (Terrain.Clouds) : repris s'ils existent ; leurs reglages d'origine deviennent ceux du hub.
local function snapshotClouds(p)
	local okT, terrain = pcall(function()
		return workspace:FindFirstChildOfClass("Terrain")
	end)
	if not okT or not terrain then
		return nil
	end
	local clouds = terrain:FindFirstChildOfClass("Clouds")
	if clouds then
		pcall(function()
			p.Clouds = {
				Cover = clouds.Enabled and clouds.Cover or 0,
				Density = clouds.Density,
				Color = toRgb(clouds.Color) or { 255, 255, 255 },
			}
		end)
		return clouds
	end
	local ok, created = pcall(function()
		local c = Instance.new("Clouds")
		c.Name = "WildRushClouds"
		c.Enabled = false
		c.Parent = terrain
		return c
	end)
	return ok and created or nil
end

local function apply(p)
	local lighting = state.Lighting
	if not lighting then
		return
	end
	set(lighting, "ClockTime", p.ClockTime)
	set(lighting, "Brightness", p.Brightness)
	set(lighting, "Ambient", color(p.Ambient))
	set(lighting, "OutdoorAmbient", color(p.OutdoorAmbient))
	set(lighting, "ShadowSoftness", p.ShadowSoftness)
	set(lighting, "EnvironmentDiffuseScale", p.EnvDiffuse)
	set(lighting, "EnvironmentSpecularScale", p.EnvSpecular)
	if p.ColorShiftTop then
		set(lighting, "ColorShift_Top", color(p.ColorShiftTop))
	end
	if p.ColorShiftBottom then
		set(lighting, "ColorShift_Bottom", color(p.ColorShiftBottom))
	end
	if type(p.Exposure) == "number" then
		set(lighting, "ExposureCompensation", p.Exposure)
	end
	if p.Sun then
		set(lighting, "GeographicLatitude", p.Sun.Latitude)
		if state.Sky then
			set(state.Sky, "SunAngularSize", p.Sun.Size)
		end
	end
	local rays = state.SunRays
	if rays and p.SunRays then
		set(rays, "Intensity", p.SunRays.Intensity)
		set(rays, "Spread", p.SunRays.Spread)
		set(rays, "Enabled", p.SunRays.Intensity > 0.001)
	end
	local clouds = state.Clouds
	if clouds and p.Clouds then
		set(clouds, "Cover", p.Clouds.Cover)
		set(clouds, "Density", p.Clouds.Density)
		set(clouds, "Color", color(p.Clouds.Color))
		set(clouds, "Enabled", p.Clouds.Cover > 0.01)
	end
	local atm = state.Atmosphere
	if atm then
		set(atm, "Density", p.Atmosphere.Density)
		set(atm, "Offset", p.Atmosphere.Offset)
		set(atm, "Color", color(p.Atmosphere.Color))
		set(atm, "Decay", color(p.Atmosphere.Decay))
		set(atm, "Haze", p.Atmosphere.Haze)
		set(atm, "Glare", p.Atmosphere.Glare)
	end
	local cc = state.Correction
	if cc then
		set(cc, "TintColor", color(p.ColorCorrection.Tint))
		set(cc, "Saturation", p.ColorCorrection.Saturation)
		set(cc, "Contrast", p.ColorCorrection.Contrast)
		set(cc, "Brightness", p.ColorCorrection.Brightness)
	end
	local bloom = state.Bloom
	if bloom then
		set(bloom, "Intensity", p.Bloom.Intensity)
		set(bloom, "Size", p.Bloom.Size)
		set(bloom, "Threshold", p.Bloom.Threshold)
		set(bloom, "Enabled", p.Bloom.Intensity > 0.001)
	end
end

local function targetFor(zone)
	local profile = zone and LightingProfiles.forZone(zone)
	if not profile then
		return LightingProfiles.forQuality(state.HubProfile, state.Mobile)
	end
	-- en course : brume, Bloom et correction plafonnes (LightingProfiles.forRun) : la scene n'est jamais voilee
	return LightingProfiles.forRun(LightingProfiles.forQuality(profile, state.Mobile))
end

-- FX D'AMBIANCE DE L'ILE ---------------------------------------------------------------------------------------------------
-- Un seul emetteur (pollen, feuilles, neige, petales selon IslandFx) sur une plaque invisible au-dessus et devant le
-- cavalier ; particules dans le monde (elles restent derriere quand il avance). Sans les types Roblox de sequences
-- (banc d'essai), rien n'est cree.
local function fxSupported()
	return typeof(NumberSequence) ~= "nil" and typeof(ColorSequence) ~= "nil" and typeof(NumberRange) ~= "nil"
end

local function fxOff()
	local fx = state.Fx
	if fx and fx.Emitter then
		set(fx.Emitter, "Enabled", false)
	end
end

local function fxFor(zone)
	local quality = state.Mobile and "Low" or "High"
	local w = zone and IslandFx.weatherFor(zone, quality)
	if not w or not fxSupported() then
		fxOff()
		return
	end
	local fx = state.Fx
	if not fx then
		local anchor = Instance.new("Part")
		anchor.Name = "WildRushIslandFx"
		anchor.Anchored = true
		anchor.CanCollide = false
		anchor.CanQuery = false
		anchor.CanTouch = false
		anchor.CastShadow = false
		anchor.Transparency = 1
		anchor.Size = Vector3.new(IslandFx.Area[1], 1, IslandFx.Area[2])
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "Ambience"
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.LockedToPart = false
		emitter.Enabled = false
		emitter.Parent = anchor
		anchor.Parent = workspace
		fx = { Anchor = anchor, Emitter = emitter, Zone = nil }
		state.Fx = fx
	end
	if fx.Zone ~= zone then
		fx.Zone = zone
		local e = fx.Emitter
		set(e, "Texture", w.Texture)
		set(e, "Rate", w.Rate)
		set(e, "Lifetime", NumberRange.new(w.Lifetime[1], w.Lifetime[2]))
		set(e, "Speed", NumberRange.new(w.Speed[1], w.Speed[2]))
		set(e, "SpreadAngle", Vector2.new(w.Spread, w.Spread))
		set(e, "Acceleration", Vector3.new(w.Drift, -w.Fall, 0))
		set(e, "Drag", 0.6)
		set(e, "Rotation", NumberRange.new(0, 360))
		set(e, "RotSpeed", NumberRange.new(-w.Spin, w.Spin))
		set(e, "Size", NumberSequence.new(w.Size))
		set(e, "LightEmission", w.Light)
		set(e, "LightInfluence", 1 - w.Light)
		set(e, "Color", ColorSequence.new(color(w.Color), color(w.Color2)))
		set(
			e,
			"Transparency",
			NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.15, w.Alpha),
				NumberSequenceKeypoint.new(0.8, w.Alpha),
				NumberSequenceKeypoint.new(1, 1),
			})
		)
	end
	set(fx.Emitter, "Enabled", true)
end

local function fxFollow(root)
	local fx = state.Fx
	if not fx or not root or fx.Zone == nil then
		return
	end
	local p = root.Position
	fx.Anchor.CFrame = CFrame.new(p.X, p.Y + IslandFx.Height, p.Z - IslandFx.Ahead)
end

local function setTarget(zone)
	if zone == state.Zone and state.Target then
		return
	end
	state.Zone = zone
	state.Target = targetFor(zone)
	pcall(fxFor, state.Mode == "run" and zone or nil)
	state.Moving = LightingProfiles.TransitionSeconds * 1.6
end

local function step(dt)
	if not state.Lighting then
		return
	end
	if state.Mode == "run" then
		local character = state.Player and state.Player.Character
		pcall(fxFollow, character and character:FindFirstChild("HumanoidRootPart"))
		state.Poll += dt
		if state.Poll >= 0.25 then
			state.Poll = 0
			local player = state.Player
			local character = player and player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			local zones = Scenery.parseZones(player and player:GetAttribute("RunZones"))
			-- sans racine (reapparition) : zone du depart plutot que l'eclairage du hub
			setTarget(Scenery.zoneAtZ(root and root.Position.Z or 0, zones, GameConfig))
		end
	else
		setTarget(nil)
	end
	if state.Moving > 0 then
		state.Moving -= dt
		if state.Moving <= 0 then
			state.Current = LightingProfiles.deepCopy(state.Target) -- fin de transition : valeurs exactes
		else
			state.Current = LightingProfiles.step(state.Current, state.Target, dt)
		end
		apply(state.Current)
	end
end

function BiomeLighting.start(player)
	if state.Started then
		return
	end
	state.Started = true
	state.Player = player
	state.Mobile = DeviceProfile.fromServices(UserInputService, nil, nil).Quality == "Low" -- selecteur unique
	local okService, lighting = pcall(function()
		return game:GetService("Lighting")
	end)
	if not okService or not lighting then
		return -- pas de service Lighting : aucune action, jamais d'erreur
	end
	state.Lighting = lighting
	state.HubProfile = snapshotHub(lighting)
	if not state.Mobile then
		-- nuages et rayons de soleil : PC seulement (repli mobile : LightingProfiles.forQuality les coupe aussi)
		state.Clouds = snapshotClouds(state.HubProfile)
		local okR, rays = pcall(function()
			local r = lighting:FindFirstChild("WildRushSunRays") or Instance.new("SunRaysEffect")
			r.Name = "WildRushSunRays"
			r.Enabled = false
			r.Parent = lighting
			return r
		end)
		state.SunRays = okR and rays or nil
	end
	state.Atmosphere = findOrCreate(lighting, "Atmosphere", "WildRushAtmosphere")
	state.Correction = findOrCreate(lighting, "ColorCorrectionEffect", "WildRushColor")
	if not state.Mobile then
		state.Bloom = findOrCreate(lighting, "BloomEffect", "WildRushBloom")
	else
		local existing = lighting:FindFirstChildOfClass("BloomEffect")
		if existing then
			set(existing, "Enabled", false)
		end
	end
	local sky, created = findOrCreate(lighting, "Sky", "WildRushSky")
	if created then
		set(sky, "StarCount", 0) -- ni etoiles ni lune : le soleil suit ClockTime
	end
	state.Sky = sky
	state.Current = targetFor(nil)
	state.Target = state.Current
	state.Zone = nil
	apply(state.Current)
	state.Conn = RunService.Heartbeat:Connect(function(dt)
		local ok, err = pcall(step, dt)
		if not ok then
			warn("[WildRush] eclairage :", err)
		end
	end)
end

-- "run" : eclairage du biome ; "hub" : eclairage d'origine du lieu.
function BiomeLighting.setMode(mode)
	state.Mode = mode
	state.Poll = 1
	if mode ~= "run" then
		pcall(fxOff)
		if state.Fx then
			state.Fx.Zone = nil
		end
		state.Zone = nil -- retour en course : l'emetteur de l'ile est reconfigure
		state.Target = nil
	end
	if mode == "run" and state.Current then
		-- depart de course : la brume et le Bloom du hub sont coupes TOUT DE SUITE (le reste suit la transition douce)
		state.Current = LightingProfiles.forRun(state.Current)
		pcall(apply, state.Current)
	end
end

function BiomeLighting.zone()
	return state.Zone
end

function BiomeLighting.current()
	return state.Current
end

function BiomeLighting.isMobile()
	return state.Mobile
end

return BiomeLighting
