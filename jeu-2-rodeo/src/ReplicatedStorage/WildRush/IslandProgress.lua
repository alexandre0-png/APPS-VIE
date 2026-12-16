-- IslandProgress : compteurs de progression PAR ILE (logique pure, sans Roblox, testable sous Lune).
-- Etat dans le profil (champs additifs, voir Profile) :
--   IslandStats[ile] = { Explorations, Captures, BestRides, CoinsEarned, RunMax = { DistinctAnimals, Distance, Swaps,
--                        Survival, CleanRuns } }   compteurs et meilleurs resultats de CETTE ile
--   Seen            = especes RENCONTREES (vues a moins de SEEN_RANGE m), distinct des captures (decision D7)
--   CapturedSpecies = especes capturees
-- Les listes d'especes sont globales mais une espece n'appartient qu'a une ile (Dex) : les nombres par ile s'en deduisent.
-- Les compteurs GLOBAUX historiques (Explorations, CoinsEarned, RunMax...) restent tenus a jour par Progress (statistiques,
-- tutoriel, achats) mais ne servent plus aux objectifs.
local Profile
local Dex
local Islands
if script and script.Parent then
	Profile = require(script.Parent:WaitForChild("Profile"))
	Dex = require(script.Parent:WaitForChild("Dex"))
	Islands = require(script.Parent:WaitForChild("Islands"))
else
	Profile = require("./Profile")
	Dex = require("./Dex")
	Islands = require("./Islands")
end

local IslandProgress = {}

-- Distance (studs = metres) en dessous de laquelle une espece apparue est « rencontree » (regle 3 du cahier : 40 m).
IslandProgress.SEEN_RANGE = 40

-- Ile de PROGRESSION d'une espece (region du Dex convertie par Islands.ofZone : Olympe et Grande Muraille -> Antique ;
-- une region en sommeil ou future garde son id et ne compte pour aucune ile active), nil si inconnue.
function IslandProgress.islandOfSpecies(name: string): string?
	local sp = Dex.speciesById(name)
	return sp and Islands.ofZone(sp.Island) or nil
end

-- Entree d'une ile en LECTURE (valeurs a zero si l'ile n'a pas de compteurs) : ne cree rien.
function IslandProgress.read(data: any, island: string): any
	local stats = type(data) == "table" and type(data.IslandStats) == "table" and data.IslandStats[island] or nil
	return Profile.cleanIslandEntry(stats)
end

-- Entree d'une ile en ECRITURE (creee a zero au besoin). nil si la limite d'iles du profil est atteinte ou si
-- l'identifiant est invalide.
local function writable(data: any, island: any): any?
	if type(data) ~= "table" or type(island) ~= "string" or #island == 0 or #island > Profile.MAX_NAME_LENGTH then
		return nil
	end
	if type(data.IslandStats) ~= "table" then
		data.IslandStats = {}
	end
	local entry = data.IslandStats[island]
	if entry == nil then
		local count = 0
		for _ in pairs(data.IslandStats) do
			count += 1
		end
		if count >= Profile.MAX_ISLANDS then
			return nil
		end
		entry = Profile.cleanIslandEntry(nil)
		data.IslandStats[island] = entry
	end
	if type(entry.DistRuns) ~= "table" or type(entry.SwapRuns) ~= "table" then
		local clean = Profile.cleanIslandEntry(entry) -- entree creee avant le lot 4 : compteurs derives du meilleur resultat
		entry.DistRuns, entry.SwapRuns = clean.DistRuns, clean.SwapRuns
	end
	return entry
end

-- Marque une espece comme RENCONTREE. Retourne true seulement si elle vient d'etre ajoutee : au plus une fois par espece,
-- espece connue du Dex, liste bornee (Profile.MAX_LIST). Aucun effet sur Discovered / CapturedSpecies.
function IslandProgress.markSeen(data: any, name: any): boolean
	if type(data) ~= "table" or type(name) ~= "string" or Dex.speciesById(name) == nil then
		return false
	end
	if type(data.Seen) ~= "table" then
		data.Seen = {}
	end
	if table.find(data.Seen, name) or #data.Seen >= Profile.MAX_LIST then
		return false
	end
	table.insert(data.Seen, name)
	return true
end

-- Un animal vivant (spec.X, spec.Z) est-il a portee de vue du cavalier (x, z) ? Distance dans le plan, devant ou derriere.
function IslandProgress.inSeenRange(x: number, z: number, spec: any): boolean
	if type(spec) ~= "table" or type(spec.X) ~= "number" or type(spec.Z) ~= "number" then
		return false
	end
	local dx, dz = spec.X - x, spec.Z - z
	return dx * dx + dz * dz <= IslandProgress.SEEN_RANGE * IslandProgress.SEEN_RANGE
end

local function clampInt(value: any, max: number): number
	local n = type(value) == "number" and value == value and value or 0
	return math.max(0, math.min(math.floor(n), max))
end

-- Une exploration terminee sur `island` : compteur, pieces gagnees (ramassees + bonus de fin) et meilleurs resultats.
-- info : { Distance, DistinctAnimals, Swaps, Duration, Revived, Coins, MinDistance? }. Retourne true si enregistree.
-- MinDistance (v103, ProgressionTables.minExploreDistance) : une course plus courte ne compte pas comme « course sans
-- seconde chance » (CleanRuns), comme pour l'objectif Explorations ; absent = 1 m (comportement d'avant).
function IslandProgress.recordRunEnd(data: any, island: string, info: any): boolean
	local e = writable(data, island)
	if not e then
		return false
	end
	info = type(info) == "table" and info or {}
	e.CoinsEarned = math.min(e.CoinsEarned + clampInt(info.Coins, Profile.MAX_COINS), Profile.MAX_COINS)
	local rm = e.RunMax
	rm.DistinctAnimals = math.max(rm.DistinctAnimals, clampInt(info.DistinctAnimals, 1000))
	rm.Distance = math.max(rm.Distance, clampInt(info.Distance, Profile.MAX_DISTANCE))
	rm.Swaps = math.max(rm.Swaps, clampInt(info.Swaps, 1000))
	rm.Survival = math.max(rm.Survival, clampInt(info.Duration, 1000000))
	local cleanMin = math.max(1, type(info.MinDistance) == "number" and info.MinDistance or 1)
	if clampInt(info.Distance, Profile.MAX_DISTANCE) >= cleanMin and not info.Revived then
		rm.CleanRuns = math.min(rm.CleanRuns + 1, 1000000)
	end
	-- « N explorations d'au moins X m / K changements » (lot 4) : une exploration compte pour chaque seuil qu'elle atteint.
	local distance, swaps = clampInt(info.Distance, Profile.MAX_DISTANCE), clampInt(info.Swaps, 1000)
	for _, t in ipairs(Profile.RUN_DISTANCES) do
		if distance >= t then
			e.DistRuns[tostring(t)] = math.min((e.DistRuns[tostring(t)] or 0) + 1, 1000000)
		end
	end
	for _, t in ipairs(Profile.RUN_SWAPS) do
		if swaps >= t then
			e.SwapRuns[tostring(t)] = math.min((e.SwapRuns[tostring(t)] or 0) + 1, 1000000)
		end
	end
	return true
end

-- Compte l'exploration (a appeler une fois par exploration terminee, hors tutoriel).
function IslandProgress.recordExploration(data: any, island: string): boolean
	local e = writable(data, island)
	if not e then
		return false
	end
	e.Explorations = math.min(e.Explorations + 1, 1000000)
	return true
end

-- Une capture : compteur et pieces de l'ile de la course, espece capturee (liste globale, bornee) et rencontree.
function IslandProgress.recordCapture(data: any, island: string, name: any, rides: any, reward: any): boolean
	local e = writable(data, island)
	if not e then
		return false
	end
	e.Captures = math.min(e.Captures + 1, 1000000)
	e.BestRides = math.max(e.BestRides, clampInt(rides, 1000))
	e.CoinsEarned = math.min(e.CoinsEarned + clampInt(reward, Profile.MAX_COINS), Profile.MAX_COINS)
	if type(name) == "string" and Dex.speciesById(name) ~= nil then
		if type(data.CapturedSpecies) ~= "table" then
			data.CapturedSpecies = {}
		end
		if not table.find(data.CapturedSpecies, name) and #data.CapturedSpecies < Profile.MAX_LIST then
			table.insert(data.CapturedSpecies, name)
		end
		IslandProgress.markSeen(data, name) -- on ne capture que ce qu'on a rencontre
	end
	return true
end

-- Etat lu par Objectives pour l'ile `island` : seulement les compteurs de CETTE ile (rien n'est herite d'une autre ile).
-- habitatLevels (optionnel) : niveaux des habitats du zoo (toutes iles : { espece = niveau }) ; seuls ceux des especes de
-- CETTE ile servent a l'objectif « N habitats au niveau L ».
function IslandProgress.state(data: any, island: string, bossDefeated: boolean, habitatLevels: any?): any
	local seen, captured, variants = 0, 0, 0
	for _, name in ipairs(data.Seen or {}) do
		if IslandProgress.islandOfSpecies(name) == island then
			seen += 1
		end
	end
	for _, name in ipairs(data.CapturedSpecies or {}) do
		if IslandProgress.islandOfSpecies(name) == island then
			captured += 1
		end
	end
	for _, id in ipairs(data.Variants or {}) do
		local sp = string.match(id, "^(.-)_")
		if sp and IslandProgress.islandOfSpecies(sp) == island and not string.find(id, "_Base$") then
			variants += 1
		end
	end
	local habitats, bySpecies = {}, {}
	for species, level in pairs(type(habitatLevels) == "table" and habitatLevels or {}) do
		if type(level) == "number" and IslandProgress.islandOfSpecies(species) == island then
			table.insert(habitats, level)
			bySpecies[species] = level -- objectif « habitat de l'espece X au niveau N » (HabitatLevel)
		end
	end
	local e = IslandProgress.read(data, island)
	return {
		Explorations = e.Explorations,
		Captures = e.Captures,
		SpeciesDiscovered = seen, -- « decouvrir » = RENCONTRER (D7)
		SpeciesCaptured = captured,
		VariantsDiscovered = variants,
		CoinsEarned = e.CoinsEarned,
		BossDefeated = bossDefeated == true,
		RunMax = e.RunMax,
		RunCounts = { Distance = e.DistRuns, Swaps = e.SwapRuns },
		HabitatLevels = habitats, -- « N habitats au niveau L » et « N ameliorations d'habitats » (HabitatUpgrades)
		HabitatBySpecies = bySpecies,
	}
end

-- Resume pour l'interface (valeurs envoyees par le serveur) : compteurs de l'ile et effectif de ses especes.
function IslandProgress.summary(data: any, island: string, speciesTotal: number): any
	local st = IslandProgress.state(data, island, false)
	return {
		Island = island,
		Explorations = st.Explorations,
		Captures = st.Captures,
		Seen = st.SpeciesDiscovered,
		Captured = st.SpeciesCaptured,
		SpeciesTotal = speciesTotal,
		CoinsEarned = st.CoinsEarned,
	}
end

return IslandProgress
