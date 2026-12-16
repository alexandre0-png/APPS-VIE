-- SaveMerge : fusion monotone entre le profil en memoire et celui deja stocke (logique pure, utilisee dans UpdateAsync).
-- Garantit qu'une ecriture tardive ou concurrente (autre serveur, sauvegarde en retard) ne fait jamais perdre :
-- un record de distance, une espece decouverte ou une zone debloquee. Les pieces viennent du serveur courant.

-- Profile est injecte. MissionCycle (logique pure) est requis pour fusionner les missions du jour et de la semaine.
local MissionCycle
if script and script.Parent then
	MissionCycle = require(script.Parent:WaitForChild("MissionCycle"))
else
	MissionCycle = require("./MissionCycle")
end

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

-- Profile : module Profile. mine : profil de la session ; stored : valeur lue dans le DataStore (ou nil).
-- Retourne (profil a ecrire) ou (nil, raison) si l'ecriture doit etre annulee.
-- D2 : valeurs depensables au chargement (base). La fusion ajoute au stocke ce que la session a gagne ou depense
-- depuis ce chargement, au lieu d'ecraser le stocke par la valeur de la session.
-- Lot 8 (D5) : plus de gemmes. Un ancien solde est converti en pieces par Profile.sanitize a chaque lecture, donc la base
-- (SaveMerge.baseOf, prise apres conversion) et le stocke relu (Profile.migrate) portent la meme conversion : pas de recomptage.
-- BossPending (pieces de boss gagnees pendant un gel du verrou) : meme delta (+ a la mise en attente, - au versement), ecrit
-- dans la MEME ecriture que le credit de Coins : la reprise ne peut donc pas payer deux fois.
local SPENDABLE = { "Coins", "Revives", "ZooNameCredits", "BossPending" }
local CAPS = { Coins = 1e12, Revives = 1000, ZooNameCredits = 1000, BossPending = 1e12 } -- memes plafonds que Profile.sanitize
-- Caisses de niveau (lot 6) : meme principe par DELTA, cle par cle ({ ["Palier@Ile"] = nombre }), car une ouverture les
-- decremente : le maximum ressusciterait une caisse ouverte.
local function copyCounts(src)
	local out = {}
	if type(src) == "table" then
		for k, v in pairs(src) do
			if type(k) == "string" and type(v) == "number" and v > 0 then
				out[k] = math.floor(v)
			end
		end
	end
	return out
end

function SaveMerge.baseOf(data)
	local base = {}
	for _, f in ipairs(SPENDABLE) do
		base[f] = math.max(0, math.floor(tonumber(data[f]) or 0))
	end
	base.LevelCrates = copyCounts(data.LevelCrates)
	return base
end

-- Apres une ecriture reussie : la session reprend le resultat fusionne + ce qu'elle a gagne/depense pendant l'ecriture,
-- et la base devient ce qui est reellement stocke (sinon le delta serait recompte a chaque sauvegarde).
function SaveMerge.rebase(data, snapshot, merged)
	for _, f in ipairs(SPENDABLE) do
		local sinceSnapshot = (tonumber(data[f]) or 0) - (tonumber(snapshot[f]) or 0)
		data[f] = math.max(0, (merged[f] or 0) + sinceSnapshot)
	end
	local live, snap, stored =
		copyCounts(data.LevelCrates), copyCounts(snapshot.LevelCrates), copyCounts(merged.LevelCrates)
	local keys = {}
	for _, source in ipairs({ live, snap, stored }) do
		for k in pairs(source) do
			keys[k] = true
		end
	end
	local rebased = {}
	for k in pairs(keys) do
		local n = math.max(0, (stored[k] or 0) + (live[k] or 0) - (snap[k] or 0))
		if n > 0 then
			rebased[k] = math.min(n, 100000)
		end
	end
	data.LevelCrates = rebased
	data._Base = SaveMerge.baseOf(merged)
end

-- Compteurs par ile : maximum champ par champ (aucun compteur ne recule), meilleurs resultats par exploration compris ;
-- 16 iles au plus (celles de la session d'abord, puis du stocke).
local ISLAND_COUNTERS = { "Explorations", "Captures", "BestRides", "CoinsEarned" }
local ISLAND_RUNMAX = { "DistinctAnimals", "Distance", "Swaps", "Survival", "CleanRuns" }
local function mergeIslandStats(Profile, mine, stored)
	local out, order = {}, {}
	local function note(list)
		local names = {}
		for name in pairs(list) do
			table.insert(names, name)
		end
		table.sort(names)
		for _, name in ipairs(names) do
			if out[name] == nil and #order < Profile.MAX_ISLANDS then
				out[name] = Profile.cleanIslandEntry(nil)
				table.insert(order, name)
			end
		end
	end
	note(mine)
	note(stored)
	for _, name in ipairs(order) do
		local a, b = mine[name] or {}, stored[name] or {}
		local e = out[name]
		for _, field in ipairs(ISLAND_COUNTERS) do
			e[field] = math.max(a[field] or 0, b[field] or 0)
		end
		for _, field in ipairs(ISLAND_RUNMAX) do
			e.RunMax[field] = math.max((a.RunMax and a.RunMax[field]) or 0, (b.RunMax and b.RunMax[field]) or 0)
		end
		for _, t in ipairs(Profile.RUN_DISTANCES) do
			local k = tostring(t)
			e.DistRuns[k] = math.max((a.DistRuns and a.DistRuns[k]) or 0, (b.DistRuns and b.DistRuns[k]) or 0)
		end
		for _, t in ipairs(Profile.RUN_SWAPS) do
			local k = tostring(t)
			e.SwapRuns[k] = math.max((a.SwapRuns and a.SwapRuns[k]) or 0, (b.SwapRuns and b.SwapRuns[k]) or 0)
		end
	end
	return out
end

-- Niveaux valides : union (OU) par ile et par niveau. Un drapeau n'est jamais retire : une session en retard (ou un autre
-- serveur) ne peut ni faire reverser une recompense deja versee, ni en perdre la trace. nil + nil = nil (profil non migre).
local function mergeLevelClaimed(Profile, mine, stored)
	if type(mine) ~= "table" and type(stored) ~= "table" then
		return nil
	end
	local out = {}
	for _, source in ipairs({ type(mine) == "table" and mine or {}, type(stored) == "table" and stored or {} }) do
		for island, levels in pairs(source) do
			if type(levels) == "table" then
				out[island] = out[island] or {}
				for level, v in pairs(levels) do
					if v == true then
						out[island][level] = true
					end
				end
			end
		end
	end
	return Profile.cleanLevelClaimed(out)
end

-- Caisses de niveau en attente. Avec une base (session chargee par DataService) : DELTA par cle, comme SPENDABLE
-- (stocke + gagne - ouvert depuis le chargement), pour qu'une caisse ouverte ne revienne pas. Sans base (profil non charge
-- par DataService) : maximum par cle, exact tant qu'aucune ouverture n'a eu lieu.
local function mergeLevelCrates(Profile, mine, stored, base)
	local out = {}
	if type(base) == "table" then
		local m, s, b = copyCounts(mine), copyCounts(stored), copyCounts(base)
		local keys = {}
		for _, source in ipairs({ m, s, b }) do
			for k in pairs(source) do
				keys[k] = true
			end
		end
		for k in pairs(keys) do
			out[k] = math.max(0, (s[k] or 0) + (m[k] or 0) - (b[k] or 0))
		end
		return Profile.cleanLevelCrates(out)
	end
	for _, source in ipairs({ type(mine) == "table" and mine or {}, type(stored) == "table" and stored or {} }) do
		for tier, n in pairs(source) do
			if type(n) == "number" then
				out[tier] = math.max(out[tier] or 0, n)
			end
		end
	end
	return Profile.cleanLevelCrates(out)
end

function SaveMerge.merge(Profile, mine, stored)
	local base = type(mine) == "table" and mine._Base or nil
	local snapshot = Profile.sanitize(mine)
	local writeId = type(mine) == "table"
			and type(mine._WriteId) == "string"
			and #mine._WriteId <= Profile.MAX_WRITE_ID
			and mine._WriteId
		or nil
	if stored == nil then
		snapshot.WriteId = writeId
		return snapshot, nil
	end
	local current, status = Profile.migrate(stored)
	if not Profile.canSave(status) then
		return nil, "version_superieure"
	end
	-- Jeton d'ecriture : si le stocke porte deja celui de cet instantane, l'ecriture a ete validee puis l'appel a leve
	-- une erreur (reessai) : le delta est deja applique, on ne le rejoue pas.
	if writeId and current.WriteId == writeId then
		return current, nil
	end
	snapshot.WriteId = writeId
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
	if base then
		for _, f in ipairs(SPENDABLE) do
			local delta = math.floor(tonumber(mine[f]) or 0) - math.floor(tonumber(base[f]) or 0)
			snapshot[f] = math.min(math.max(0, (current[f] or 0) + delta), CAPS[f])
		end
	end
	snapshot.GuideDone = union(Profile, snapshot.GuideDone or {}, current.GuideDone or {}, 8)
	-- Tutoriel : l'etape ne recule jamais (maximum), drapeaux en union, espece de la lecon : la plus ancienne connue.
	local tutMine, tutStored = snapshot.Tutorial, current.Tutorial
	if tutMine and tutStored then
		tutMine.Step = math.max(tutMine.Step, tutStored.Step)
		tutMine.Flags = union(Profile, tutMine.Flags or {}, tutStored.Flags or {}, 8)
		tutMine.Replays = math.max(tutMine.Replays or 0, tutStored.Replays or 0)
		if (tutMine.Species or "") == "" then
			tutMine.Species = tutStored.Species or ""
		end
	end
	-- Compteur de rejouees du jour : meme jour -> plus grand compte ; sinon le jour le plus recent.
	local mine, stored = snapshot.BossReplay or { Day = 0, Count = 0 }, current.BossReplay or { Day = 0, Count = 0 }
	if mine.Day == stored.Day then
		snapshot.BossReplay = { Day = mine.Day, Count = math.max(mine.Count, stored.Count) }
	elseif stored.Day > mine.Day then
		snapshot.BossReplay = { Day = stored.Day, Count = stored.Count }
	end
	-- Mule de mission : la date de fin la plus tardive l'emporte (un achat n'est jamais perdu) ; premiere connexion :
	-- la plus ancienne connue (0 = inconnue) ; packs a achat unique : union ; compte a rebours : le plus tardif.
	snapshot.MuleUntil = math.max(snapshot.MuleUntil or 0, current.MuleUntil or 0)
	local firstMine, firstStored = snapshot.FirstSeen or 0, current.FirstSeen or 0
	if firstMine == 0 or (firstStored > 0 and firstStored < firstMine) then
		snapshot.FirstSeen = firstStored
	end
	snapshot.OneTimePacks = union(Profile, snapshot.OneTimePacks or {}, current.OneTimePacks or {}, 8)
	-- Retention (champs plats) : coffre gratuit = reclamation la plus RECENTE (maximum : jamais de coffre ressuscite par une
	-- ecriture tardive) ; animal de la semaine = semaine payee la plus recente (maximum : jamais deux bonus la meme semaine).
	snapshot.FreeChestAt = math.max(snapshot.FreeChestAt or 0, current.FreeChestAt or 0)
	snapshot.WeeklyPickClaimed = math.max(snapshot.WeeklyPickClaimed or 0, current.WeeklyPickClaimed or 0)
	-- Missions (lot 7) : succes reclames = union, progression = maximum ; quotidiennes / hebdomadaires : la cle de jour ou de
	-- semaine la plus recente l'emporte, a cle egale reclamations en union (jamais deux versements).
	local msMine, msStored = snapshot.Missions, current.Missions
	if type(msMine) == "table" and type(msStored) == "table" then
		for id, v in pairs(type(msStored.progress) == "table" and msStored.progress or {}) do
			if type(msMine.progress) == "table" and type(v) == "number" then
				msMine.progress[id] = math.max(msMine.progress[id] or 0, v)
			end
		end
		for id, v in pairs(type(msStored.claimed) == "table" and msStored.claimed or {}) do
			if type(msMine.claimed) == "table" and v == true then
				msMine.claimed[id] = true
			end
		end
		if type(msMine.cycle) == "table" and type(msStored.cycle) == "table" then
			pcall(MissionCycle.merge, msMine.cycle, msStored.cycle)
		end
	end
	-- Defis quotidiens : meme jour -> meilleure progression et reclamations cumulees ; sinon le jour le plus recent.
	local chMine, chStored = snapshot.Challenges or { Day = 0, Progress = {}, Claimed = {} }, current.Challenges
	if chStored and chStored.Day == chMine.Day then
		for id, n in pairs(chStored.Progress or {}) do
			chMine.Progress[id] = math.max(chMine.Progress[id] or 0, n)
		end
		for id in pairs(chStored.Claimed or {}) do
			chMine.Claimed[id] = true
		end
	elseif chStored and chStored.Day > chMine.Day then
		chMine = chStored
	end
	snapshot.Challenges = chMine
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
	-- Credits (Revives, ZooNameCredits) : la SESSION fait foi, on garde la valeur de `mine` telle quelle (un credit achete
	-- n'est pas ecrase par l'ancienne valeur stockee, un credit consomme n'est pas ressuscite).
	snapshot.RunMissions = snapshot.RunMissions or {}
	for id, n in pairs(current.RunMissions or {}) do
		snapshot.RunMissions[id] = math.max(snapshot.RunMissions[id] or 0, n)
	end
	snapshot.CapturedSpecies = union(Profile, snapshot.CapturedSpecies or {}, current.CapturedSpecies or {})
	-- Especes rencontrees (Seen) : union ; compteurs par ile : maximum par champ (fusion monotone entre serveurs).
	snapshot.Seen = union(Profile, snapshot.Seen or {}, current.Seen or {})
	snapshot.IslandStats = mergeIslandStats(Profile, snapshot.IslandStats or {}, current.IslandStats or {})
	snapshot.LevelClaimed = mergeLevelClaimed(Profile, snapshot.LevelClaimed, current.LevelClaimed)
	snapshot.LevelMigrated = mergeLevelClaimed(Profile, snapshot.LevelMigrated, current.LevelMigrated) or {}
	snapshot.LevelCrates =
		mergeLevelCrates(Profile, snapshot.LevelCrates, current.LevelCrates, base and base.LevelCrates)
	snapshot.RunMax = snapshot.RunMax or {}
	for _, field in ipairs({ "DistinctAnimals", "Distance", "Swaps", "Survival", "CleanRuns" }) do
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
	return snapshot, nil
end

return SaveMerge
