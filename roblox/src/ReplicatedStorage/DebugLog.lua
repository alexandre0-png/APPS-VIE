-- ModuleScript : ReplicatedStorage/Shared/DebugLog
-- Journal de diagnostic (fenêtre Sortie) : les lignes d'information du démarrage ([Assets], [Textures], [Spawn], [Hub], [HubShop], [Builder],
-- [Riddle], [Raven]...) ne s'affichent qu'en Studio (RunService:IsStudio()) ou quand Config.DEBUG_LOG = true (serveur en ligne à diagnostiquer).
-- Les vrais problèmes (modèle refusé, budget dépassé, boucle de sauvetage...) restent des warn TOUJOURS affichés : ce module ne les touche pas.
-- La décision est calculée une fois (premier appel) puis mise en cache. Aucune erreur ne sort d'ici (tout sous pcall).
-- Tests : DebugLog.force(true | false | nil) impose le mode (le runtime factice force true pour garder les journaux observables).
local DebugLog = {}

local state = { forced = nil, cached = nil }

-- Décision PURE : drapeau de configuration OU Studio.
function DebugLog.decide(flag, studio)
	return flag == true or studio == true
end

local function inStudio()
	local ok, res = pcall(function()
		return game:GetService("RunService"):IsStudio()
	end)
	return ok and res == true
end

local function configFlag()
	local ok, res = pcall(function()
		return require(script.Parent:WaitForChild("Config", 10)).DEBUG_LOG
	end)
	return ok and res == true
end

function DebugLog.enabled()
	if state.forced ~= nil then
		return state.forced
	end
	if state.cached == nil then
		state.cached = DebugLog.decide(configFlag(), inStudio())
	end
	return state.cached
end

-- true / false : mode imposé ; nil : retour à la décision normale (recalculée au prochain appel).
function DebugLog.force(on)
	if on == nil then
		state.forced = nil
		state.cached = nil
	else
		state.forced = on == true
	end
end

-- print conditionnel (mêmes arguments que print).
function DebugLog.print(...)
	if DebugLog.enabled() then
		print(...)
	end
end

return DebugLog
