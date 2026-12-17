-- Profile : schéma versionné des données joueur WILD RUSH (logique pure, sans Roblox).
-- Version 2 = schéma actuel. Version 1 = prototype (Coins, Discovered, BestDistance, ZoneUnlocked, sans champ Version).
-- Toutes les valeurs sont décidées par le serveur : aucun champ n'est modifiable par le client.
-- Iles (lot 3) : UnlockedIslands, HubZones et les cles d'IslandStats sont convertis PAR RANG vers le nouvel ordre
-- (Desert -> Glacier, PurpleCanyon -> Polar, Snow -> Antique ; voir Islands). Les anciens identifiants restent (archives,
-- les listes ne retrecissent jamais) ; la conversion est idempotente.
local Islands
if script and script.Parent then
	Islands = require(script.Parent:WaitForChild("Islands"))
else
	Islands = require("./Islands")
end

local Profile = {}

Profile.VERSION = 2
Profile.MAX_COINS = 1e12
Profile.MAX_DISTANCE = 1e7
Profile.MAX_LIST = 128 -- >= nombre d'especes du Dex (115)
Profile.MAX_VARIANTS = 256 -- >= 1,5 x les variantes du catalogue (134) : aucune capture perdue (audit D6)
Profile.MAX_NAME_LENGTH = 32
Profile.MAX_GEMS = 1e5 -- champ historique : borne de lecture d'un ancien solde de gemmes avant conversion
Profile.GEM_TO_COINS = 100 -- D5 : 1 gemme = 100 pieces (identique a Economy.GEM_TO_COINS)
Profile.MAX_WRITE_ID = 64
Profile.MAX_ISLANDS = 16 -- iles suivies dans IslandStats (iles de progression d'Islands, anciennes iles en archives)
Profile.LEGACY_ISLANDS = { "Savanna", "Jungle" } -- iles dont la progression globale ancienne est conservee a la migration
Profile.BLOB_MAX_DEPTH = 4
Profile.BLOB_MAX_KEYS = 64
Profile.BLOB_MAX_STRING = 64
Profile.STARTER_ANIMAL = "Buffalo"
Profile.STARTER_ZONE = "Savanna"
Profile.MAX_TIME = 9e9 -- horodatage Unix borne (annee 2255) : MuleUntil, FirstSeen
Profile.MAX_CHALLENGES = 8 -- defis quotidiens suivis dans le profil
Profile.TUTORIAL_DONE = 14 -- valeur de Tutorial.Step quand le tutoriel est termine (egale a Guide.FINISHED)
Profile.TUTORIAL_MINI = "Mini" -- drapeau du tutoriel minimal (egal a Guide.MINI_FLAG) : sans lui, une etape < 14 = ancien tutoriel

-- Tous les champs du profil sont écrits uniquement par le serveur.
Profile.SERVER_ONLY = {
	Version = true,
	Coins = true,
	Discovered = true,
	BestDistance = true,
	ZoneUnlocked = true,
	Gems = true,
	Variants = true,
	HubZones = true,
	Visits = true,
	Bosses = true,
	Explorations = true,
	Captures = true,
	BestRides = true,
	Zoo = true,
	Missions = true,
	CoinsEarned = true,
	CapturedSpecies = true,
	Seen = true,
	IslandStats = true,
	LevelClaimed = true,
	LevelMigrated = true,
	BossPending = true,
	LevelCrates = true,
	RunMax = true,
	XP = true,
	RunMissions = true,
	ZonesReached = true,
	Album = true,
	Receipts = true,
	Revives = true,
	JungleUnlocked = true,
	Trophies = true,
	ExclusiveAnimals = true,
	Skins = true,
	EquippedSkins = true,
	StartMount = true,
	ZooNameCredits = true,
	UnlockedIslands = true,
	GuideDone = true,
	Tutorial = true,
	BossReplay = true,
	WriteId = true,
	MuleUntil = true,
	FirstSeen = true,
	Challenges = true,
	OneTimePacks = true,
	FreeChestAt = true, -- coffre gratuit (Retention) : heure serveur de la derniere reclamation
	WeeklyPickClaimed = true, -- animal de la semaine (Retention) : numero de semaine UTC deja payee
}

local function deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in pairs(value) do
		copy[k] = deepCopy(v)
	end
	return copy
end

-- Nombre fini (pas NaN, pas inf) ; sinon nil.
local function finite(value)
	if type(value) ~= "number" then
		return nil
	end
	if value ~= value or value == math.huge or value == -math.huge then
		return nil
	end
	return value
end

-- Entier borné dans [0, max]. Invalide (NaN, texte, négatif) => fallback. +inf => max.
local function boundedInt(value, max, fallback)
	if type(value) == "number" and value == math.huge then
		return max
	end
	local n = finite(value)
	if n == nil or n < 0 then
		return fallback
	end
	n = math.floor(n)
	if n > max then
		return max
	end
	return n
end

-- Liste de noms uniques, non vides, bornée ; ordre conservé ; force la présence de `required`.
-- Compteur des victoires rejouees remunerees du jour : { Day = jour UTC (entier), Count = nombre (0 a 1000) }.
local function cleanReplay(value)
	if type(value) ~= "table" then
		return { Day = 0, Count = 0 }
	end
	local day = type(value.Day) == "number" and math.floor(value.Day) or 0
	local count = type(value.Count) == "number" and math.floor(value.Count) or 0
	return { Day = math.max(0, math.min(day, 1e7)), Count = math.max(0, math.min(count, 1000)) }
end

local function cleanNames(value, required, max)
	max = max or Profile.MAX_LIST
	local out = {}
	local seen = {}
	local function add(name)
		if type(name) == "string" and #name > 0 and #name <= Profile.MAX_NAME_LENGTH and not seen[name] then
			if #out < max then
				seen[name] = true
				table.insert(out, name)
			end
		end
	end
	if type(value) == "table" then
		-- lecture par index 1..n puis tri stable : ignore les clés non numériques
		local n = 0
		for k in pairs(value) do
			if type(k) == "number" and k >= 1 and k == math.floor(k) and k > n then
				n = k
			end
		end
		if n > 1000 then
			n = 1000
		end
		for i = 1, n do
			add(value[i])
		end
	end
	if required ~= nil and not seen[required] then
		if #out >= max then
			table.remove(out)
		end
		table.insert(out, 1, required)
	end
	return out
end

-- Donnee imbriquee (Zoo, Missions) : copie bornee (profondeur, nombre de cles, longueur des textes), sans valeur
-- non serialisable (NaN, inf, fonctions, tables cycliques). La validation semantique est faite par Zoo/Missions au chargement.
local function cleanBlob(value, depth)
	local t = type(value)
	if t == "number" then
		return finite(value)
	elseif t == "boolean" then
		return value
	elseif t == "string" then
		return #value <= Profile.BLOB_MAX_STRING and value or nil
	elseif t == "table" and depth < Profile.BLOB_MAX_DEPTH then
		local out, count = {}, 0
		for k, v in pairs(value) do
			local kt = type(k)
			if (kt == "string" and #k <= Profile.MAX_NAME_LENGTH) or (kt == "number" and finite(k) ~= nil) then
				if count >= Profile.BLOB_MAX_KEYS then
					break
				end
				local cleaned = cleanBlob(v, depth + 1)
				if cleaned ~= nil then
					out[k] = cleaned
					count += 1
				end
			end
		end
		return out
	end
	return nil
end

function Profile.cleanBlob(value)
	if type(value) ~= "table" then
		return nil
	end
	return cleanBlob(value, 1)
end

function Profile.default()
	return {
		Version = Profile.VERSION,
		Coins = 0,
		Discovered = { Profile.STARTER_ANIMAL },
		BestDistance = 0,
		ZoneUnlocked = { Profile.STARTER_ZONE },
		Gems = 0, -- champ historique, toujours 0 (D5)
		GemsConverted = true,
		Variants = { Profile.STARTER_ANIMAL .. "_Base" },
		HubZones = { Profile.STARTER_ZONE },
		Visits = 0,
		Bosses = 0,
		JungleUnlocked = false,
		Trophies = {},
		ExclusiveAnimals = {},
		UnlockedIslands = {},
		GuideDone = {},
		Tutorial = { Step = 1, Flags = { Profile.TUTORIAL_MINI }, Replays = 0, Species = "" },
		BossReplay = { Day = 0, Count = 0 },
		MuleUntil = 0,
		FirstSeen = 0,
		Challenges = { Day = 0, Progress = {}, Claimed = {} },
		OneTimePacks = {},
		FreeChestAt = 0, -- coffre gratuit (Retention) : 0 = jamais reclame (pret tout de suite)
		WeeklyPickClaimed = 0, -- animal de la semaine (Retention) : numero de semaine UTC du dernier bonus
		Explorations = 0,
		Captures = 0,
		BestRides = 0,
		CoinsEarned = 0,
		CapturedSpecies = {},
		Seen = { Profile.STARTER_ANIMAL }, -- especes RENCONTREES (distinct de Discovered/CapturedSpecies = captures)
		IslandStats = {}, -- compteurs de progression PAR ILE (voir Profile.cleanIslandEntry)
		LevelClaimed = {}, -- niveaux valides ET recompenses : LevelClaimed[ile]["1".."5"] = true (jamais deux fois)
		LevelMigrated = {}, -- niveaux marques par la migration SANS versement (sous-ensemble de LevelClaimed) : jamais de caisse promise
		BossPending = 0, -- pieces de boss gagnees pendant un gel du verrou, versees a la reprise ou a la prochaine connexion (delta, jamais deux fois)
		LevelCrates = {}, -- caisses de niveau gagnees, en attente d'ouverture : { ["Palier@Ile"] = nombre } (lot 6)
		RunMax = { DistinctAnimals = 0, Distance = 0, Swaps = 0, Survival = 0, CleanRuns = 0 },
		XP = 0,
		RunMissions = {},
		ZonesReached = {},
		Album = {},
		Receipts = {},
		Revives = 0,
		Skins = {},
		EquippedSkins = {},
		StartMount = "", -- variante choisie avant le depart du canon (validee a chaque course : possedee, sinon buffle)
		ZooNameCredits = 0,
	}
end

-- Assainit un profil (copie, ne modifie pas l'entrée). Idempotent. Ne touche pas à Version.
-- Compteurs par cle texte (missions en partie) : entiers bornes, 64 cles au plus.
local function cleanCounts(value)
	local out, n = {}, 0
	if type(value) == "table" then
		for k, v in pairs(value) do
			if type(k) == "string" and #k > 0 and #k <= Profile.MAX_NAME_LENGTH and n < 64 then
				out[k] = boundedInt(v, 1000000, 0)
				n += 1
			end
		end
	end
	return out
end

-- Meilleurs resultats par exploration (memes champs que le RunMax global du profil).
local function cleanRunMax(value)
	local rm = type(value) == "table" and value or {}
	return {
		DistinctAnimals = boundedInt(rm.DistinctAnimals, 1000, 0),
		Distance = boundedInt(rm.Distance, Profile.MAX_DISTANCE, 0),
		Swaps = boundedInt(rm.Swaps, 1000, 0),
		Survival = boundedInt(rm.Survival, 1000000, 0),
		CleanRuns = boundedInt(rm.CleanRuns, 1000000, 0),
	}
end

-- Compteurs « N explorations d'au moins X m / K changements de monture » (lot 4) : seuils FIXES (cles texte, JSON sur), nombre
-- d'explorations qui ont atteint chaque seuil. Un profil sans ces compteurs (ancien) part du meilleur resultat connu : si son
-- meilleur depasse un seuil, au moins 1 exploration l'a atteint (aucun recul, aucun gain).
Profile.RUN_DISTANCES = { 300, 500, 1000, 1500, 2000, 2500, 3000, 3500, 4000 } -- 300 et 500 : objectifs d'intro (v95)
Profile.RUN_SWAPS = { 7, 8, 9, 10 }
function Profile.cleanRunCounts(value, thresholds, best)
	local raw = type(value) == "table" and value or {}
	local out = {}
	for _, t in ipairs(thresholds) do
		local n = boundedInt(raw[tostring(t)], 1000000, 0)
		if n == 0 and type(best) == "number" and best >= t then
			n = 1
		end
		out[tostring(t)] = n
	end
	-- audit v97 : une exploration qui a atteint un seuil a aussi atteint tous les seuils plus bas (seuils croissants) ;
	-- un ancien profil (v93) sans les nouveaux seuils 300 / 500 m herite donc du compteur de 1 000 m (jamais de recul)
	for i = #thresholds - 1, 1, -1 do
		local lo, hi = tostring(thresholds[i]), tostring(thresholds[i + 1])
		if thresholds[i] < thresholds[i + 1] and out[lo] < out[hi] then
			out[lo] = out[hi]
		end
	end
	return out
end

-- Compteurs d'UNE ile : explorations terminees, captures, pieces gagnees, meilleur nombre d'especes montees apres une
-- capture, et meilleurs resultats par exploration. Entiers bornes, jamais negatifs.
function Profile.cleanIslandEntry(value)
	local raw = type(value) == "table" and value or {}
	local runMax = cleanRunMax(raw.RunMax)
	return {
		Explorations = boundedInt(raw.Explorations, 1000000, 0),
		Captures = boundedInt(raw.Captures, 1000000, 0),
		BestRides = boundedInt(raw.BestRides, 1000, 0),
		CoinsEarned = boundedInt(raw.CoinsEarned, Profile.MAX_COINS, 0),
		RunMax = runMax,
		DistRuns = Profile.cleanRunCounts(raw.DistRuns, Profile.RUN_DISTANCES, runMax.Distance),
		SwapRuns = Profile.cleanRunCounts(raw.SwapRuns, Profile.RUN_SWAPS, runMax.Swaps),
	}
end

local function entryIsEmpty(e)
	return e.Explorations == 0
		and e.Captures == 0
		and e.BestRides == 0
		and e.CoinsEarned == 0
		and e.RunMax.DistinctAnimals == 0
		and e.RunMax.Distance == 0
		and e.RunMax.Swaps == 0
		and e.RunMax.Survival == 0
		and e.RunMax.CleanRuns == 0
end

-- Migration des anciens profils (sans IslandStats) : les compteurs GLOBAUX deviennent ceux de la Savane et, si elle est
-- ouverte, de la Jungle (leur progression est conservee). Les autres iles partent de zero : aucune progression gratuite.
local function legacyIslandStats(src)
	local out = {}
	local entry = Profile.cleanIslandEntry({
		Explorations = src.Explorations,
		Captures = src.Captures,
		BestRides = src.BestRides,
		CoinsEarned = src.CoinsEarned,
		RunMax = src.RunMax,
	})
	if entryIsEmpty(entry) then
		return out
	end
	local jungleOpen = src.JungleUnlocked == true
		or (type(src.UnlockedIslands) == "table" and table.find(src.UnlockedIslands, "Jungle") ~= nil)
	for i, island in ipairs(Profile.LEGACY_ISLANDS) do
		if i == 1 or jungleOpen then
			out[island] = Profile.cleanIslandEntry(entry)
		end
	end
	return out
end

-- Compteurs par ile : { [ile] = entree }, 16 iles au plus (ordre alphabetique, stable). `src` = profil complet, utilise
-- seulement pour migrer un profil qui n'a pas encore le champ.
function Profile.cleanIslandStats(value, src)
	if type(value) ~= "table" then
		return legacyIslandStats(type(src) == "table" and src or {})
	end
	local names = {}
	for k in pairs(value) do
		if type(k) == "string" and #k > 0 and #k <= Profile.MAX_NAME_LENGTH then
			table.insert(names, k)
		end
	end
	table.sort(names)
	local out = {}
	for i = 1, math.min(#names, Profile.MAX_ISLANDS) do
		out[names[i]] = Profile.cleanIslandEntry(value[names[i]])
	end
	return out
end

-- Niveaux de progression valides et recompenses versees (lot 4) : LevelClaimed[ile]["1".."5"] = true. Cles texte (JSON sur) ;
-- 16 iles au plus, niveaux 1 a 9. nil si le champ est absent (ancien profil : migre une fois par LevelRewards.migrate, qui
-- n'a aucune recompense a verser pour les niveaux deja valides). Jamais retire : SaveMerge fait l'union.
Profile.MAX_LEVEL = 9
function Profile.cleanLevelClaimed(value)
	if type(value) ~= "table" then
		return nil
	end
	local names = {}
	for k, v in pairs(value) do
		if type(k) == "string" and #k > 0 and #k <= Profile.MAX_NAME_LENGTH and type(v) == "table" then
			table.insert(names, k)
		end
	end
	table.sort(names)
	local out = {}
	for i = 1, math.min(#names, Profile.MAX_ISLANDS) do
		local levels = {}
		for lk, lv in pairs(value[names[i]]) do
			local n = tonumber(lk)
			if lv == true and n and n == math.floor(n) and n >= 1 and n <= Profile.MAX_LEVEL then
				levels[tostring(n)] = true
			end
		end
		out[names[i]] = levels
	end
	return out
end

-- Caisses de niveau gagnees, pas encore ouvertes : { [cle] = nombre }. Cle = "Palier@Ile" (LevelCrates.key) ou, pour une
-- ancienne sauvegarde (lot 4), le palier seul. Cles texte de 24 caracteres au plus, 24 au plus (3 paliers x 5 iles = 15, plus les anciennes cles de palier seul).
function Profile.cleanLevelCrates(value)
	local out, n = {}, 0
	if type(value) == "table" then
		local names = {}
		for k in pairs(value) do
			if type(k) == "string" and #k > 0 and #k <= 24 then
				table.insert(names, k)
			end
		end
		table.sort(names)
		for _, k in ipairs(names) do
			local count = boundedInt(value[k], 100000, 0)
			if count > 0 and n < 24 then -- un compteur a zero n'est pas conserve (absent = 0)
				out[k] = count
				n += 1
			end
		end
	end
	return out
end

-- Especes rencontrees. Un profil sans le champ (ancien) demarre avec ses especes decouvertes et capturees : rien n'est perdu.
function Profile.cleanSeen(value, src)
	if type(value) == "table" then
		return cleanNames(value, Profile.STARTER_ANIMAL)
	end
	local legacy = {}
	for _, field in ipairs({ "Discovered", "CapturedSpecies" }) do
		for _, name in ipairs(cleanNames(type(src) == "table" and src[field] or nil, nil)) do
			table.insert(legacy, name)
		end
	end
	return cleanNames(legacy, Profile.STARTER_ANIMAL)
end

-- Album de photos : entrees { Species, Distance, At }, 50 au plus (les plus recentes gardees).
Profile.MAX_ALBUM = 50
function Profile.cleanAlbum(value)
	local out = {}
	if type(value) == "table" then
		for i = 1, math.min(#value, 500) do
			local e = value[i]
			if
				type(e) == "table"
				and type(e.Species) == "string"
				and #e.Species > 0
				and #e.Species <= Profile.MAX_NAME_LENGTH
			then
				table.insert(out, {
					Species = e.Species,
					Distance = boundedInt(e.Distance, Profile.MAX_DISTANCE, 0),
					At = boundedInt(e.At, 4e9, 0),
				})
			end
		end
	end
	while #out > Profile.MAX_ALBUM do
		table.remove(out, 1)
	end
	return out
end

-- Defis quotidiens : { Day = jour UTC, Progress = { [id] = compteur }, Claimed = { [id] = true } }, 8 ids au plus.
function Profile.cleanChallenges(value)
	local out = { Day = 0, Progress = {}, Claimed = {} }
	if type(value) ~= "table" then
		return out
	end
	out.Day = boundedInt(value.Day, 1e7, 0)
	local n = 0
	for k, v in pairs(type(value.Progress) == "table" and value.Progress or {}) do
		if type(k) == "string" and #k > 0 and #k <= Profile.MAX_NAME_LENGTH and n < Profile.MAX_CHALLENGES then
			out.Progress[k] = boundedInt(v, 1000000, 0)
			n += 1
		end
	end
	n = 0
	for k, v in pairs(type(value.Claimed) == "table" and value.Claimed or {}) do
		if
			type(k) == "string"
			and #k > 0
			and #k <= Profile.MAX_NAME_LENGTH
			and v == true
			and n < Profile.MAX_CHALLENGES
		then
			out.Claimed[k] = true
			n += 1
		end
	end
	return out
end

-- Recus d'achat deja accordes : identifiants texte uniques, 1000 au plus (les plus recents gardes).
function Profile.cleanReceipts(value)
	local out, seen = {}, {}
	if type(value) == "table" then
		for i = 1, math.min(#value, 5000) do
			local id = value[i]
			if type(id) == "string" and #id > 0 and #id <= 64 and not seen[id] then
				seen[id] = true
				table.insert(out, id)
			end
		end
	end
	while #out > 1000 do
		table.remove(out, 1)
	end
	return out
end

-- Skins possedes : identifiants texte uniques, 32 au plus (la validite semantique est controlee par Skins a l'equipement).
function Profile.cleanSkins(value)
	return cleanNames(value, nil, 32)
end

-- Equipement : { [espece] = identifiant de skin }, 16 entrees au plus.
function Profile.cleanEquipped(value)
	local out, n = {}, 0
	if type(value) == "table" then
		for species, id in pairs(value) do
			if
				type(species) == "string"
				and #species > 0
				and #species <= Profile.MAX_NAME_LENGTH
				and type(id) == "string"
				and #id > 0
				and #id <= Profile.MAX_NAME_LENGTH
				and n < 16
			then
				out[species] = id
				n += 1
			end
		end
	end
	return out
end

-- Tutoriel (additif) : { Step = 1..14 (14 = termine), Flags = { noms }, Replays = n, Species = "..." }.
-- Un ancien profil sans ce champ qui montre une progression (course, capture, pieces gagnees, record, ancien guide) a
-- deja joue : tutoriel termine. Un profil sans progression recommence a l'etape 1. L'etape ne recule jamais (SaveMerge).
local function hasLegacyProgress(src)
	return (type(src.Explorations) == "number" and src.Explorations > 0)
		or (type(src.Captures) == "number" and src.Captures > 0)
		or (type(src.CoinsEarned) == "number" and src.CoinsEarned > 0)
		or (type(src.BestDistance) == "number" and src.BestDistance > 0)
		or (type(src.GuideDone) == "table" and #src.GuideDone > 0)
end

function Profile.cleanTutorial(value, src)
	local raw = type(value) == "table" and value or {}
	local flags = cleanNames(raw.Flags, nil, 8)
	local step = boundedInt(raw.Step, Profile.TUTORIAL_DONE, nil)
	if step == nil or step < 1 then
		-- pas d'etat : ancien profil avec progression = termine ; nouveau profil = tutoriel minimal (drapeau « Mini »)
		if hasLegacyProgress(type(src) == "table" and src or {}) then
			step = Profile.TUTORIAL_DONE
		else
			step = 1
			if not table.find(flags, Profile.TUTORIAL_MINI) and #flags < 8 then
				table.insert(flags, Profile.TUTORIAL_MINI)
			end
		end
	elseif step < Profile.TUTORIAL_DONE and (step > 3 or not table.find(flags, Profile.TUTORIAL_MINI)) then
		step = Profile.TUTORIAL_DONE -- MIGRATION : ancien tutoriel (13 etapes) en cours = termine, jamais bloque
	end
	return {
		Step = step,
		Flags = flags,
		Replays = boundedInt(raw.Replays, 1000, 0),
		Species = (type(raw.Species) == "string" and #raw.Species <= Profile.MAX_NAME_LENGTH) and raw.Species or "",
	}
end

function Profile.sanitize(data)
	local src = type(data) == "table" and data or {}
	local discovered = cleanNames(src.Discovered, Profile.STARTER_ANIMAL)
	local variants = cleanNames(src.Variants, Profile.STARTER_ANIMAL .. "_Base", Profile.MAX_VARIANTS)
	-- profils anterieurs aux variantes : chaque espece deja decouverte donne sa variante de base
	local haveVariant = {}
	for _, id in ipairs(variants) do
		haveVariant[id] = true
	end
	for _, species in ipairs(discovered) do
		local id = species .. "_Base"
		if not haveVariant[id] and #variants < Profile.MAX_VARIANTS and #id <= Profile.MAX_NAME_LENGTH then
			haveVariant[id] = true
			table.insert(variants, id)
		end
	end
	return {
		Version = Profile.VERSION,
		Coins = math.min(
			boundedInt(src.Coins, Profile.MAX_COINS, 0)
				+ boundedInt(src.Gems, Profile.MAX_GEMS, 0) * Profile.GEM_TO_COINS,
			Profile.MAX_COINS
		),
		Discovered = discovered,
		BestDistance = boundedInt(src.BestDistance, Profile.MAX_DISTANCE, 0),
		ZoneUnlocked = cleanNames(src.ZoneUnlocked, Profile.STARTER_ZONE),
		-- D5 (lot 8) : les gemmes n'existent plus. Tout solde restant est converti en pieces (1 gemme = 100 pieces) a chaque
		-- assainissement (idempotent : le solde est remis a 0), y compris une ecriture tardive d'un ancien serveur.
		Gems = 0,
		GemsConverted = true,
		Variants = variants,
		HubZones = Islands.convertList(cleanNames(src.HubZones, Profile.STARTER_ZONE, 16), 16),
		Visits = boundedInt(src.Visits, 1000000, 0),
		Bosses = boundedInt(src.Bosses, 1000000, 0),
		JungleUnlocked = src.JungleUnlocked == true,
		Trophies = cleanNames(src.Trophies, nil, 32),
		ExclusiveAnimals = cleanNames(src.ExclusiveAnimals, nil, 32),
		UnlockedIslands = Islands.convertList(cleanNames(src.UnlockedIslands, nil, 16), 16),
		GuideDone = cleanNames(src.GuideDone, nil, 8),
		Tutorial = Profile.cleanTutorial(src.Tutorial, src),
		BossReplay = cleanReplay(src.BossReplay),
		-- champs additifs (Mule de mission, pack premier rodeo, defis quotidiens) ; l'ancien MissionsRefreshAt est ignore a la lecture (migration silencieuse)
		MuleUntil = boundedInt(src.MuleUntil, Profile.MAX_TIME, 0),
		FirstSeen = boundedInt(src.FirstSeen, Profile.MAX_TIME, 0),
		Challenges = Profile.cleanChallenges(src.Challenges),
		OneTimePacks = cleanNames(src.OneTimePacks, nil, 8),
		-- champs plats additifs (retention : coffre gratuit, animal de la semaine) ; absents des anciens profils = 0
		FreeChestAt = boundedInt(src.FreeChestAt, Profile.MAX_TIME, 0),
		WeeklyPickClaimed = boundedInt(src.WeeklyPickClaimed, 1e7, 0),
		Explorations = boundedInt(src.Explorations, 1000000, 0),
		Captures = boundedInt(src.Captures, 1000000, 0),
		BestRides = boundedInt(src.BestRides, 1000, 0),
		CoinsEarned = boundedInt(src.CoinsEarned, Profile.MAX_COINS, 0),
		CapturedSpecies = cleanNames(src.CapturedSpecies, nil, Profile.MAX_LIST),
		Seen = Profile.cleanSeen(src.Seen, src),
		IslandStats = Profile.cleanIslandStats(Islands.convertStats(src.IslandStats), src),
		LevelClaimed = Profile.cleanLevelClaimed(src.LevelClaimed),
		LevelMigrated = Profile.cleanLevelClaimed(src.LevelMigrated) or {},
		BossPending = boundedInt(src.BossPending, Profile.MAX_COINS, 0),
		LevelCrates = Profile.cleanLevelCrates(src.LevelCrates),
		XP = boundedInt(src.XP, 1e12, 0),
		RunMissions = cleanCounts(src.RunMissions),
		ZonesReached = cleanNames(src.ZonesReached, nil, 64),
		Album = Profile.cleanAlbum(src.Album),
		Receipts = Profile.cleanReceipts(src.Receipts),
		Revives = boundedInt(src.Revives, 1000, 0),
		Skins = Profile.cleanSkins(src.Skins),
		EquippedSkins = Profile.cleanEquipped(src.EquippedSkins),
		StartMount = (type(src.StartMount) == "string" and #src.StartMount <= 48) and src.StartMount or "",
		ZooNameCredits = boundedInt(src.ZooNameCredits, 1000, 0),
		RunMax = {
			DistinctAnimals = boundedInt(type(src.RunMax) == "table" and src.RunMax.DistinctAnimals or nil, 1000, 0),
			Distance = boundedInt(type(src.RunMax) == "table" and src.RunMax.Distance or nil, Profile.MAX_DISTANCE, 0),
			Swaps = boundedInt(type(src.RunMax) == "table" and src.RunMax.Swaps or nil, 1000, 0),
			-- champs additifs (iles de course 2 a 5) : meilleure duree d'une exploration (s) et explorations sans seconde chance
			Survival = boundedInt(type(src.RunMax) == "table" and src.RunMax.Survival or nil, 1000000, 0),
			CleanRuns = boundedInt(type(src.RunMax) == "table" and src.RunMax.CleanRuns or nil, 1000000, 0),
		},
		Zoo = Profile.cleanBlob(src.Zoo),
		Missions = Profile.cleanBlob(src.Missions),
		-- jeton de la derniere ecriture (additif, absent des anciens profils) : evite de rejouer un delta deja applique
		WriteId = type(src.WriteId) == "string" and #src.WriteId <= Profile.MAX_WRITE_ID and src.WriteId or nil,
	}
end

-- Migration. Retourne (profil, statut) :
--   "new"      : data nil/non table -> profil par défaut
--   "migrated" : v1 (ou sans version) -> v2, champs valides conservés
--   "current"  : déjà v2 (assaini, même résultat si rappelé)
--   "future"   : version plus récente : copie INTACTE, à ne pas sauvegarder (voir Profile.canSave)
function Profile.migrate(data)
	if type(data) ~= "table" then
		return Profile.default(), "new"
	end
	local version = data.Version
	if version == nil then
		return Profile.sanitize(data), "migrated"
	end
	local v = finite(version)
	if v == nil or v < 1 then
		-- version illisible : traitée comme un prototype, les champs valides sont conservés
		return Profile.sanitize(data), "migrated"
	end
	if v > Profile.VERSION then
		return deepCopy(data), "future"
	end
	if v < Profile.VERSION then
		return Profile.sanitize(data), "migrated"
	end
	return Profile.sanitize(data), "current"
end

-- Un profil de version future ne doit jamais être réécrit par ce code.
function Profile.canSave(status)
	return status == "new" or status == "migrated" or status == "current"
end

function Profile.diff(old, new)
	local changed = {}
	local function same(a, b)
		if type(a) ~= type(b) then
			return false
		end
		if type(a) ~= "table" then
			return a == b
		end
		for k, v in pairs(a) do
			if not same(v, b[k]) then
				return false
			end
		end
		for k in pairs(b) do
			if a[k] == nil then
				return false
			end
		end
		return true
	end
	local names = {}
	for k in pairs(Profile.SERVER_ONLY) do
		table.insert(names, k)
	end
	table.sort(names)
	for _, k in ipairs(names) do
		if not same(old and old[k], new and new[k]) then
			table.insert(changed, k)
		end
	end
	return changed
end

-- Champs d'une charge utile client qui visent le profil : tous sont refusés (le client ne décide de rien).
function Profile.clientForbiddenFields(payload)
	local bad = {}
	if type(payload) == "table" then
		for k in pairs(payload) do
			if type(k) == "string" and Profile.SERVER_ONLY[k] then
				table.insert(bad, k)
			end
		end
		table.sort(bad)
	end
	return bad
end

-- Contrôle d'une transition serveur : Discovered/ZoneUnlocked ne rétrécissent pas,
-- BestDistance ne baisse pas, Version inchangée, Coins dans les bornes.
-- Retourne (ok, raisons).
function Profile.validateTransition(old, new)
	local reasons = {}
	if type(old) ~= "table" or type(new) ~= "table" then
		return false, { "profil absent" }
	end
	if new.Version ~= old.Version then
		table.insert(reasons, "Version modifiée")
	end
	if finite(new.Coins) == nil or new.Coins < 0 or new.Coins > Profile.MAX_COINS then
		table.insert(reasons, "Coins hors bornes")
	end
	if new.Gems ~= nil and (finite(new.Gems) == nil or new.Gems < 0 or new.Gems > Profile.MAX_GEMS) then
		table.insert(reasons, "Gems hors bornes")
	end
	if finite(new.BestDistance) == nil or new.BestDistance < (old.BestDistance or 0) then
		table.insert(reasons, "BestDistance en baisse ou invalide")
	end
	for _, field in ipairs({
		"Discovered",
		"ZoneUnlocked",
		"Variants",
		"HubZones",
		"Trophies",
		"ExclusiveAnimals",
		"Skins",
		"UnlockedIslands",
		"Seen",
	}) do
		local have = {}
		for _, v in ipairs(type(new[field]) == "table" and new[field] or {}) do
			have[v] = true
		end
		for _, v in ipairs(type(old[field]) == "table" and old[field] or {}) do
			if not have[v] then
				table.insert(reasons, field .. " a perdu " .. tostring(v))
			end
		end
	end
	-- niveaux deja valides : jamais retires (le drapeau est aussi la garantie « jamais deux fois »)
	if type(old.LevelClaimed) == "table" then
		for island, levels in pairs(old.LevelClaimed) do
			for level in pairs(type(levels) == "table" and levels or {}) do
				local have = type(new.LevelClaimed) == "table" and new.LevelClaimed[island]
				if type(have) ~= "table" or have[level] ~= true then
					table.insert(reasons, "LevelClaimed a perdu " .. tostring(island) .. " " .. tostring(level))
				end
			end
		end
	end
	if old.JungleUnlocked == true and new.JungleUnlocked ~= true then
		table.insert(reasons, "JungleUnlocked retire")
	end
	return #reasons == 0, reasons
end

return Profile
