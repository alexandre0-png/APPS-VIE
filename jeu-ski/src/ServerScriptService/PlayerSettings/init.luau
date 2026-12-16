-- PlayerSettings (serveur) : persistance des réglages joueur et de l'état du tutoriel (remotes SetSetting,
-- SetTutorialState). Validation dans SettingsCore ; écriture via PlayerData.update (sections settings, progression).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Names = require(ReplicatedStorage.Remotes.Definitions).Names
local SettingsCore = require(script.SettingsCore)

local PlayerSettings = {}

local DEFAULT_TUTORIAL_STEPS = 12 -- borne du schéma de la remote si Config.UI est absent

-- Config.UI vient de la session Interface ; absent = réglages refusés (journalisé), rien d'autre ne casse.
local function loadUiConfig()
	local node = ReplicatedStorage.Config:FindFirstChild("UI")
	if not node then
		return nil
	end
	local ok, ui = pcall(require, node)
	return if ok and type(ui) == "table" then ui else nil
end

function PlayerSettings.init(deps)
	local PlayerData = deps.playerData
	local router = deps.router
	local ui = loadUiConfig()
	local spec = ui and ui.Settings and ui.Settings.Spec
	local maxSteps = (ui and ui.Tutorial and ui.Tutorial.Steps and #ui.Tutorial.Steps) or DEFAULT_TUTORIAL_STEPS
	if not spec then
		warn("[PlayerSettings] Config.UI.Settings absent : SetSetting refusé jusqu'à l'intégration de l'Interface")
	end

	router.on(Names.SetSetting, function(player, key, n)
		local value, why = SettingsCore.decode(spec, key, n)
		if value == nil then
			warn(string.format("[PlayerSettings] %s : SetSetting(%s) refusé : %s", player.Name, key, tostring(why)))
			return
		end
		PlayerData.update(player, "settings", function(settings)
			settings[key] = value
		end)
	end)

	router.on(Names.SetTutorialState, function(player, status, index)
		local state = SettingsCore.tutorialState(status, index, maxSteps)
		if not state then
			return
		end
		PlayerData.update(player, "progression", function(progression)
			progression.tutorial = state
		end)
		-- Prime de tutoriel (Économie) : décidée et dédupliquée côté serveur par Progression.onTutorialState.
		if deps.onTutorialState then
			deps.onTutorialState(player, state.status)
		end
	end)
end

return PlayerSettings
