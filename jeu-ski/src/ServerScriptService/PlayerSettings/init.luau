-- PlayerSettings (serveur) : persistance des réglages joueur et de l'état du tutoriel (remotes SetSetting,
-- SetTutorialState). Validation dans SettingsCore ; écriture via PlayerData.update (sections settings, progression).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Names = require(ReplicatedStorage.Remotes.Definitions).Names
local SettingsCore = require(script.SettingsCore)

local PlayerSettings = {}
PlayerSettings.rejected = 0 -- demandes refusées (clé inconnue, valeur invalide, transition de tutoriel interdite)

function PlayerSettings.stats()
	return { rejected = PlayerSettings.rejected }
end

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
		-- Liste blanche (Config.UI.Settings.Spec) : une clé inconnue ou une valeur invalide est rejetée en silence et
		-- comptée ; la clé fournie par le client n'est jamais journalisée (pas d'injection dans les logs).
		local value = SettingsCore.decode(spec, key, n)
		if value == nil then
			PlayerSettings.rejected += 1
			return
		end
		PlayerData.update(player, "settings", function(settings)
			settings[key] = value
		end)
	end)

	router.on(Names.SetTutorialState, function(player, status, index)
		-- État monotone : jamais de retour en arrière, avancée par étapes (SettingsCore.advanceTutorial).
		local accepted = nil
		PlayerData.update(player, "progression", function(progression)
			accepted = SettingsCore.advanceTutorial(progression.tutorial, status, index, maxSteps)
			if accepted then
				progression.tutorial = accepted
			end
		end)
		if not accepted then
			PlayerSettings.rejected += 1
			return
		end
		-- Prime de tutoriel (Économie) : décidée et dédupliquée côté serveur par Progression.onTutorialState
		-- (exige en plus une action réelle observée côté serveur).
		if deps.onTutorialState then
			deps.onTutorialState(player, accepted.status)
		end
	end)
end

return PlayerSettings
