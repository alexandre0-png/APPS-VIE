-- BiomeLighting : eclairage propre a chaque biome, applique COTE CLIENT.
-- En course : le profil de la zone sous le joueur (LightingProfiles) est approche en douceur (4 s) : Lighting
-- (ClockTime, Brightness, Ambient, OutdoorAmbient, ombres douces), Atmosphere, ColorCorrection, Bloom, Sky.
-- Au hub : retour a l'eclairage d'origine du lieu (releve au demarrage ; profil Hub de repli).
-- Mobile : pas de Bloom (Atmosphere + ColorCorrection seulement). Technology (Future / ShadowMap) : propriete du lieu,
-- non modifiable par script. Les valeurs sont des points de depart a regler a l'oeil dans Studio.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local Scenery = require(WildRush:WaitForChild("Scenery"))
local LightingProfiles = require(WildRush:WaitForChild("LightingProfiles"))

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
	return p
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

local function setTarget(zone)
	if zone == state.Zone and state.Target then
		return
	end
	state.Zone = zone
	state.Target = targetFor(zone)
	state.Moving = LightingProfiles.TransitionSeconds * 1.6
end

local function step(dt)
	if not state.Lighting then
		return
	end
	if state.Mode == "run" then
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
	state.Mobile = Scenery.isMobile(UserInputService.TouchEnabled, UserInputService.KeyboardEnabled)
	local okService, lighting = pcall(function()
		return game:GetService("Lighting")
	end)
	if not okService or not lighting then
		return -- pas de service Lighting : aucune action, jamais d'erreur
	end
	state.Lighting = lighting
	state.HubProfile = snapshotHub(lighting)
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
