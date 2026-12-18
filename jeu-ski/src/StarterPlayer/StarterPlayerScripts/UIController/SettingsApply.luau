-- UIController/SettingsApply : traduit les paramètres en effets réels côté client.
--  - volumes -> SoundGroups de SoundService (Music, Effects, Ambience, Voice, Announcer) ; l'Audio route ses sons dedans ;
--  - qualité 1..4, réduction d'effets, sensibilité, assistance, réduction de mouvements de caméra -> attributs du joueur
--    local (Ski_*), lus par Glisse/Caméra/Effets sans dépendance directe ; qualité de rendu et post-traitements appliqués ici.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Settings = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("Settings"))
local UI = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UI"))

local Apply = {}

local originalPostEnabled = {} -- [PostEffect] = état d'origine (ne jamais activer ce que le décor a désactivé)

local function soundGroup(name: string): SoundGroup
	local group = SoundService:FindFirstChild(name)
	if group and group:IsA("SoundGroup") then
		return group
	end
	local created = Instance.new("SoundGroup")
	created.Name = name
	created.Parent = SoundService
	return created
end

local function applyPostEffects(enabled: boolean)
	local function handle(container: Instance)
		for _, child in container:GetChildren() do
			-- les post-traitements de l'ambiance (attribut SkiAmbience) sont gérés par AmbienceController selon Ski_Quality
			if child:IsA("PostEffect") and child:GetAttribute("SkiAmbience") ~= true then
				if originalPostEnabled[child] == nil then
					originalPostEnabled[child] = child.Enabled
				end
				child.Enabled = enabled and originalPostEnabled[child]
			end
		end
	end
	handle(Lighting)
	local camera = workspace.CurrentCamera
	if camera then
		handle(camera)
	end
end

function Apply.all(values: { [string]: any })
	local player = Players.LocalPlayer
	for key, groupName in UI.Settings.SoundGroups do
		soundGroup(groupName).Volume = values[key]
	end
	player:SetAttribute("Ski_CameraSensitivity", values.camera_sensitivity)
	player:SetAttribute("Ski_Assist", values.assist)
	player:SetAttribute("Ski_ReduceEffects", values.reduce_effects)
	player:SetAttribute("Ski_ReduceCameraMotion", values.reduce_camera_motion)
	player:SetAttribute("Ski_TurnAssist", values.turn_assist == true) -- lu par Glisse (aide au virage)
	player:SetAttribute("Ski_CameraShake", values.camera_shake ~= false) -- lu par Glisse (secousses de caméra)
	player:SetAttribute("Ski_Quality", values.graphics_quality)
	player:SetAttribute("Ski_WeatherFrost", values.weather_frost ~= false) -- lu par Ambience/AmbienceController (givre d'écran)
	player:SetAttribute("Ski_ParticleScale", Settings.particleScale(UI, values))

	local profile = UI.Quality[values.graphics_quality]
	if profile then
		pcall(function()
			settings().Rendering.QualityLevel = Enum.QualityLevel[string.format("Level%02d", profile.renderLevel)]
		end)
		Lighting.GlobalShadows = profile.shadows
	end
	applyPostEffects(Settings.postEffectsEnabled(UI, values))
end

return Apply
