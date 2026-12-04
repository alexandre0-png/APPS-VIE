-- SaveMerge : fusion monotone entre le profil en memoire et celui deja stocke (logique pure, utilisee dans UpdateAsync).
-- Garantit qu'une ecriture tardive ou concurrente (autre serveur, sauvegarde en retard) ne fait jamais perdre :
-- un record de distance, une espece decouverte ou une zone debloquee. Les pieces viennent du serveur courant.

-- Profile est injecte (aucun require : testable sous Lune comme sous Roblox).

local SaveMerge = {}

local function union(Profile, primary, secondary)
	local out, seen = {}, {}
	for _, name in ipairs(primary) do
		seen[name] = true
		table.insert(out, name)
	end
	for _, name in ipairs(secondary) do
		if not seen[name] and #out < Profile.MAX_LIST then
			seen[name] = true
			table.insert(out, name)
		end
	end
	return out
end

-- Profile : module Profile. mine : profil de la session ; stored : valeur lue dans le DataStore (ou nil).
-- Retourne (profil a ecrire) ou (nil, raison) si l'ecriture doit etre annulee.
function SaveMerge.merge(Profile, mine, stored)
	local snapshot = Profile.sanitize(mine)
	if stored == nil then
		return snapshot, nil
	end
	local current, status = Profile.migrate(stored)
	if not Profile.canSave(status) then
		return nil, "version_superieure"
	end
	snapshot.BestDistance = math.max(snapshot.BestDistance, current.BestDistance)
	snapshot.Discovered = union(Profile, snapshot.Discovered, current.Discovered)
	snapshot.ZoneUnlocked = union(Profile, snapshot.ZoneUnlocked, current.ZoneUnlocked)
	return snapshot, nil
end

return SaveMerge
