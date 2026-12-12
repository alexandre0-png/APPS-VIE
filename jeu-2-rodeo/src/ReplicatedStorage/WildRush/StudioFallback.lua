-- StudioFallback : mode test Studio sans acces aux API (logique PURE, aucun service Roblox).
-- Dans Roblox Studio, « Activer l'acces Studio aux services API » est coupe par defaut : DataStore:GetAsync leve
-- StudioAccessToApisNotAllowed et le profil ne peut pas etre lu. Pour pouvoir tester le jeu quand meme, DataService cree
-- alors un profil TEMPORAIRE en memoire (valeurs par defaut, drapeau Ephemeral) qui n'est JAMAIS ecrit dans un DataStore.
-- Regle de securite : ce mode n'existe QUE si RunService:IsStudio() renvoie exactement true. Sur un vrai serveur, un
-- chargement en echec reste « Failed » (credits refuses, rien d'ecrit) : voir DataService.load.
local StudioFallback = {}

StudioFallback.BANNER = "Mode test Studio : rien n'est sauvegardé"

-- Message d'erreur d'un acces API Studio refuse ?
function StudioFallback.isApiDenied(err)
	local text = string.lower(tostring(err))
	return string.find(text, "studioaccesstoapisnotallowed", 1, true) ~= nil
		or string.find(text, "studio access to apis is not allowed", 1, true) ~= nil
end

-- Sommes-nous dans Studio ? Seul `true` compte : un service absent, une methode manquante ou une erreur = non.
function StudioFallback.isStudio(runService)
	if runService == nil then
		return false
	end
	local ok, value = pcall(function()
		return runService:IsStudio()
	end)
	return ok and value == true
end

-- Faut-il remplacer un profil dont la LECTURE a echoue par un profil temporaire ? Studio uniquement.
-- Les autres echecs (session active ailleurs, version superieure) ne passent jamais par ici.
function StudioFallback.shouldUse(runService)
	return StudioFallback.isStudio(runService)
end

-- Transforme le profil de session en profil temporaire : defauts normaux, jamais ecrit, utilisable pour le gameplay.
-- `profile` : { Data, Status, Loaded, Failed, Dirty, Saving, Reason }.
function StudioFallback.apply(profile)
	profile.Failed = false
	profile.Reason = nil
	profile.Ephemeral = true
	profile.NoSave = true -- DataService.save refuse deja ce drapeau ; Ephemeral est teste aussi en parallele
	profile.Dirty = false
	profile.Status = "new"
	return profile
end

-- Ce profil peut-il etre ecrit dans un DataStore ? Jamais en echec, jamais de test, jamais temporaire.
function StudioFallback.canWrite(profile)
	return profile ~= nil
		and profile.Loaded == true
		and profile.Failed ~= true
		and profile.NoSave ~= true
		and profile.Ephemeral ~= true
end

return StudioFallback
