-- SaveMerge : fusion monotone entre le profil en memoire et celui deja stocke (logique pure, utilisee dans UpdateAsync).
-- Garantit qu'une ecriture tardive ou concurrente (autre serveur, sauvegarde en retard) ne fait jamais perdre :
-- un record de distance, une espece decouverte ou une zone debloquee. Les pieces viennent du serveur courant.

-- Profile est injecte (aucun require : testable sous Lune comme sous Roblox).

local SaveMerge = {}

local function union(Profile, primary, secondary, max)
	max = max or Profile.MAX_LIST
	local out, seen = {}, {}
	for _, name in ipairs(primary) do
		seen[name] = true
		table.insert(out, name)
	end
	for _, name in ipairs(secondary) do
		if not seen[name] and #out < max then
			seen[name] = true
			table.insert(out, name)
		end
	end
	return out
end

-- Champs fusionnes en delta et leur borne maximale.
function SaveMerge.DELTA_FIELDS(Profile)
	return { Coins = Profile.MAX_COINS, Revives = 1000, ZooNameCredits = 1000 }
end

-- Valeurs de reference a memoriser par joueur (chargement, puis apres chaque ecriture reussie).
function SaveMerge.baseline(data)
	return { Coins = data.Coins or 0, Revives = data.Revives or 0, ZooNameCredits = data.ZooNameCredits or 0 }
end

-- Profile : module Profile. mine : profil de la session ; stored : valeur lue dans le DataStore (ou nil).
-- Retourne (profil a ecrire) ou (nil, raison) si l'ecriture doit etre annulee.
-- loaded (optionnel) : valeurs de Coins/Revives/ZooNameCredits au chargement (ou a la derniere sauvegarde reussie) ;
-- si fourni, ces trois champs sont fusionnes en delta : stocke + (session - loaded), borne [0, max].
-- stamp (optionnel) : identifiant unique de cette sauvegarde (identique sur tous ses reessais). Si le stocke le contient
-- deja (UpdateAsync commit mais appel en timeout), le delta est deja applique : il n'est PAS rejoue. Le stocke garde
-- les derniers marqueurs (SaveStamps) pour survivre a une ecriture intermediaire d'un autre serveur.
SaveMerge.MAX_STAMPS = 16

local function readStamps(stored)
	local out = {}
	local list = type(stored) == "table" and stored.SaveStamps
	if type(list) == "table" then
		for _, s in ipairs(list) do
			if type(s) == "string" and #s <= 64 and #out < SaveMerge.MAX_STAMPS then
				table.insert(out, s)
			end
		end
	end
	return out
end

local function withStamps(result, stamps, stamp)
	if stamp ~= nil then
		table.insert(stamps, stamp)
		while #stamps > SaveMerge.MAX_STAMPS do
			table.remove(stamps, 1)
		end
	end
	if #stamps > 0 then
		result.SaveStamps = stamps
	end
	return result
end

-- Sauvegardes echouees en attente : liste {stamp, baseline} (la plus ancienne en tete), bornee. Une sauvegarde dont les
-- essais ont tous echoue a pu etre commitee quand meme (timeout) ; la suivante retrouve son marqueur dans le stocke et
-- prend la baseline de CE snapshot comme `loaded` pour ne pas rejouer son delta.
SaveMerge.MAX_PENDING = 8

function SaveMerge.addPending(pending, stamp, baseline)
	table.insert(pending, { stamp = stamp, baseline = baseline })
	while #pending > SaveMerge.MAX_PENDING do
		table.remove(pending, 1)
	end
	return pending
end

-- Baseline a utiliser : celle de la paire en attente la plus recente dont le marqueur est dans le stocke, sinon `loaded`.
function SaveMerge.resolveLoaded(stored, pending, loaded)
	if type(pending) == "table" and #pending > 0 then
		local stamps = readStamps(stored)
		for i = #pending, 1, -1 do
			local pair = pending[i]
			if table.find(stamps, pair.stamp) ~= nil then
				return pair.baseline
			end
		end
	end
	return loaded
end

function SaveMerge.merge(Profile, mine, stored, loaded, stamp)
	local snapshot = Profile.sanitize(mine)
	if stored == nil then
		return withStamps(snapshot, {}, stamp), nil
	end
	local stamps = readStamps(stored)
	local alreadyApplied = stamp ~= nil and table.find(stamps, stamp) ~= nil
	if alreadyApplied then
		stamp = nil -- deja present : pas de doublon de marqueur
	end
	local current, status = Profile.migrate(stored)
	if not Profile.canSave(status) then
		return nil, "version_superieure"
	end
	snapshot.BestDistance = math.max(snapshot.BestDistance, current.BestDistance)
	snapshot.Discovered = union(Profile, snapshot.Discovered, current.Discovered)
	snapshot.ZoneUnlocked = union(Profile, snapshot.ZoneUnlocked, current.ZoneUnlocked)
	snapshot.Variants = union(Profile, snapshot.Variants, current.Variants or {}, Profile.MAX_VARIANTS)
	snapshot.HubZones = union(Profile, snapshot.HubZones, current.HubZones or {}, 16)
	snapshot.Visits = math.max(snapshot.Visits or 0, current.Visits or 0)
	snapshot.Bosses = math.max(snapshot.Bosses or 0, current.Bosses or 0)
	-- Lion ancestral : jungle, trophees et animaux exclusifs ne reculent jamais (union, drapeau par OU).
	snapshot.JungleUnlocked = snapshot.JungleUnlocked == true or current.JungleUnlocked == true
	snapshot.Trophies = union(Profile, snapshot.Trophies or {}, current.Trophies or {}, 32)
	snapshot.ExclusiveAnimals = union(Profile, snapshot.ExclusiveAnimals or {}, current.ExclusiveAnimals or {}, 32)
	snapshot.UnlockedIslands = union(Profile, snapshot.UnlockedIslands or {}, current.UnlockedIslands or {}, 16)
	snapshot.GuideDone = union(Profile, snapshot.GuideDone or {}, current.GuideDone or {}, 8)
	-- Compteur de rejouees du jour : meme jour -> plus grand compte ; sinon le jour le plus recent.
	local myReplay = snapshot.BossReplay or { Day = 0, Count = 0 }
	local theirReplay = current.BossReplay or { Day = 0, Count = 0 }
	if myReplay.Day == theirReplay.Day then
		snapshot.BossReplay = { Day = myReplay.Day, Count = math.max(myReplay.Count, theirReplay.Count) }
	elseif theirReplay.Day > myReplay.Day then
		snapshot.BossReplay = { Day = theirReplay.Day, Count = theirReplay.Count }
	end
	snapshot.Explorations = math.max(snapshot.Explorations or 0, current.Explorations or 0)
	snapshot.Captures = math.max(snapshot.Captures or 0, current.Captures or 0)
	snapshot.BestRides = math.max(snapshot.BestRides or 0, current.BestRides or 0)
	-- Progression savane : pieces cumulees et especes capturees ne reculent jamais ; meilleurs resultats par exploration.
	snapshot.CoinsEarned = math.max(snapshot.CoinsEarned or 0, current.CoinsEarned or 0)
	snapshot.XP = math.max(snapshot.XP or 0, current.XP or 0)
	snapshot.ZonesReached = union(Profile, snapshot.ZonesReached or {}, current.ZonesReached or {}, 64)
	-- Album : union des photos (cle date|espece|distance), les plus recentes gardees. Une suppression n'est pas
	-- propagee par la fusion : une photo supprimee peut reapparaitre si une ecriture concurrente la contient encore.
	local albumSeen, album = {}, {}
	for _, source in ipairs({ snapshot.Album or {}, current.Album or {} }) do
		for _, e in ipairs(source) do
			local key = tostring(e.At) .. "|" .. tostring(e.Species) .. "|" .. tostring(e.Distance)
			if not albumSeen[key] then
				albumSeen[key] = true
				table.insert(album, e)
			end
		end
	end
	table.sort(album, function(a, b)
		return a.At < b.At
	end)
	while #album > Profile.MAX_ALBUM do
		table.remove(album, 1)
	end
	snapshot.Album = album
	snapshot.Receipts = union(Profile, snapshot.Receipts or {}, current.Receipts or {}, 1000)
	-- Droits cosmetiques achetes : jamais perdus (union). L'equipement de la session courante fait foi, completé par le stocke.
	snapshot.Skins = union(Profile, snapshot.Skins or {}, current.Skins or {}, 32)
	snapshot.EquippedSkins = snapshot.EquippedSkins or {}
	for species, id in pairs(current.EquippedSkins or {}) do
		if snapshot.EquippedSkins[species] == nil then
			snapshot.EquippedSkins[species] = id
		end
	end
	-- Pieces, Revives, ZooNameCredits : delta depuis le chargement (stocke + (session - loaded)) au lieu de « dernier
	-- ecrivain gagne » : un gain ou une depense d'un autre serveur n'est ni ecrase ni ressuscite. Sans `loaded`
	-- (appel historique), la valeur de la session fait foi.
	if type(loaded) == "table" then
		for field, max in pairs(SaveMerge.DELTA_FIELDS(Profile)) do
			local base = loaded[field]
			if type(base) == "number" and base == base then
				local theirs = tonumber(current[field]) or 0
				if theirs ~= theirs then
					theirs = 0
				end
				local value = theirs + ((snapshot[field] or 0) - base)
				if alreadyApplied then
					value = theirs -- delta deja commit par un essai precedent : ne pas le rejouer
				end
				snapshot[field] = math.floor(math.clamp(value, 0, max))
			end
		end
	end
	snapshot.RunMissions = snapshot.RunMissions or {}
	for id, n in pairs(current.RunMissions or {}) do
		snapshot.RunMissions[id] = math.max(snapshot.RunMissions[id] or 0, n)
	end
	snapshot.CapturedSpecies = union(Profile, snapshot.CapturedSpecies or {}, current.CapturedSpecies or {})
	snapshot.RunMax = snapshot.RunMax or {}
	for _, field in ipairs({ "DistinctAnimals", "Distance", "Swaps" }) do
		local a = (snapshot.RunMax and snapshot.RunMax[field]) or 0
		local b = (current.RunMax and current.RunMax[field]) or 0
		snapshot.RunMax[field] = math.max(a, b)
	end
	-- Zoo : un habitat deja debloque n'est jamais perdu ; en cas de doublon, la session courante l'emporte.
	local storedHabitats = type(current.Zoo) == "table"
		and type(current.Zoo.habitats) == "table"
		and current.Zoo.habitats
	if storedHabitats then
		local zoo = snapshot.Zoo or { version = 1, habitats = {} }
		zoo.habitats = type(zoo.habitats) == "table" and zoo.habitats or {}
		for species, habitat in pairs(storedHabitats) do
			if zoo.habitats[species] == nil then
				zoo.habitats[species] = habitat
			end
		end
		snapshot.Zoo = zoo
	end
	return withStamps(snapshot, stamps, stamp), nil
end

return SaveMerge
