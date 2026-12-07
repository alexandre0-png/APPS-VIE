-- SaveWait : sauvegarde « quand le verrou est libre » (logique pure, horloge et attente injectees).
-- DataService.save renvoie false quand une ecriture est deja en cours (Saving) : ce false ne veut PAS dire echec.
-- Ici on attend la fin de l'ecriture en cours (duree bornee), puis on sauvegarde ; false = vraie impossibilite.

local SaveWait = {}

SaveWait.DEFAULT_TIMEOUT = 5
SaveWait.STEP = 0.1

-- opts : isSaving() -> boolean, save() -> boolean, wait(seconds), clock() -> seconds, timeout (defaut 5 s)
function SaveWait.saveWhenFree(opts)
	local timeout = opts.timeout or SaveWait.DEFAULT_TIMEOUT
	local deadline = opts.clock() + timeout
	while opts.isSaving() do
		if opts.clock() >= deadline then
			return false -- verrou jamais libere dans le delai : le credit sera rendu par l'appelant
		end
		opts.wait(SaveWait.STEP)
	end
	return opts.save() == true -- aucun yield entre le test du verrou et save : pas de course
end

-- Profil de test (mode test Studio, NoSave) : aucun store, y compris le store separe du zoo, ne doit etre ecrit.
function SaveWait.writesForbidden(profile)
	return type(profile) == "table" and profile.NoSave == true
end

return SaveWait
