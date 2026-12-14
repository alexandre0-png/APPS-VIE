-- ModuleScript : ReplicatedStorage/Shared/AssetReportUi
-- Diagnostic des modèles Blender (Config.Debug.AssetReport). Retour Studio (refonte v3) : plus AUCUNE étiquette à l'écran (l'ancien compteur
-- « Blender N/M » en bas à gauche est supprimé, hub et partie, même en Studio). Le rapport du serveur (StringValue « AssetReport » dans
-- ReplicatedStorage) est seulement imprimé dans l'Output par lignes « [Assets] », et SEULEMENT si DebugLog.enabled() (Studio ou Config.DEBUG_LOG).
-- Tout sous pcall, jamais d'erreur ; aucune ScreenGui créée.
local AssetReportUi = {}

-- Décision PURE : le rapport s'imprime si Config.Debug.AssetReport est vrai ET si le journal de diagnostic est actif (Studio ou Config.DEBUG_LOG).
function AssetReportUi.shouldPrint(Config, debugEnabled)
	return type(Config) == "table" and type(Config.Debug) == "table" and Config.Debug.AssetReport == true and debugEnabled == true
end

-- Ligne de résumé imprimée avant le rapport détaillé (Output seulement, jamais à l'écran).
function AssetReportUi.summary(loaded, requested)
	if type(loaded) ~= "number" or type(requested) ~= "number" then
		return "[Assets] modèles : rapport indisponible"
	end
	return ("[Assets] modèles chargés : %d/%d"):format(loaded, requested)
end

-- Ne crée aucune interface : imprime le rapport dans l'Output (Studio / DEBUG_LOG). Retourne true si l'impression est programmée.
function AssetReportUi.start(Config, _player, ReplicatedStorage, _UserInputService)
	local okLog, DebugLog = pcall(function()
		return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DebugLog", 10))
	end)
	local debugOn = okLog and type(DebugLog) == "table" and DebugLog.enabled() == true
	if not AssetReportUi.shouldPrint(Config, debugOn) then
		return nil
	end
	task.spawn(function()
		local rv = ReplicatedStorage:WaitForChild("AssetReport", 120)
		if not rv then
			return
		end
		pcall(function()
			if DebugLog.enabled() then
				print(AssetReportUi.summary(rv:GetAttribute("Loaded"), rv:GetAttribute("Requested")))
				for line in rv.Value:gmatch("[^\n]+") do
					print(line) -- rapport dans la console client (Studio ou Config.DEBUG_LOG)
				end
			end
		end)
	end)
	return true
end

return AssetReportUi
