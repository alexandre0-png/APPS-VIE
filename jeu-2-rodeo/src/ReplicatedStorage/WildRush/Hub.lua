-- Hub : zones du zoo-bateau (logique PURE, aucun service Roblox).
-- Les zones Glacier, Polar et Antique correspondent aux iles de progression 3 a 5 (Islands) ; le bateau et la course
-- s'ouvrent par deux chemins differents (pieces ici, boss de l'ile precedente en course).
-- Zones ouvertes dans l'ordre, avec un cout en pieces et un nombre d'ameliorations d'habitats a atteindre.
-- REGLE DES OBJECTIFS : une zone ne s'ouvre que si l'ile de course correspondante (Zone.Island) a ses 5 niveaux valides
-- (LevelClaimed), EN PLUS du cout et des ameliorations. Savane : ouverte d'office. Arctic et Aquatic (aucune espece, aucune
-- ile) sont « bientot » (Soon) : non achetables ; une sauvegarde qui les a deja ouvertes les garde (liste inchangee).
-- Le bateau gagne une enveloppe plus grande et un drapeau par zone ouverte (Hub.tier).

local Hub = {}

-- Couts en pieces (retour v95, R11 « on debloque trop facilement ») : x10 / x8,3 / x8,4 / x10 (400 / 1 200 / 1 900 / 2 400
-- avant). Dimensionnes sur le gain moyen d'une course (tools/economy_sim.py) : Jungle 4 000 = ~10 courses Savane
-- intermediaire (398) ou ~27 de debutant (146) ; Glacier 10 000 = ~16 courses Montagne (630) ; Polar 16 000 = ~21 courses
-- Neige (774) ; Antique 24 000 = ~26 courses Antique (921). La capture et les objectifs restent la voie normale : la zone
-- ne s'ouvre de toute facon qu'une fois les 5 niveaux de son ile valides (regle des objectifs ci-dessus).
Hub.Zones = {
	{
		Id = "Savanna",
		Island = "Savanna",
		Name = "Savane",
		Cost = 0,
		Upgrades = 0,
		Species = { "Buffalo", "Zebra", "Elephant", "Giraffe" },
	},
	{
		Id = "Jungle",
		Island = "Jungle",
		Name = "Jungle",
		Cost = 4000,
		Upgrades = 2,
		Species = { "Gorilla", "Crocodile", "Tiger", "Rhino" },
	},
	-- Zones 3 a 5 = iles 3 a 5 (Islands) : renommees PAR RANG au lot 3 (Desert -> Glacier, PurpleCanyon -> Polar,
	-- Snow -> Antique) ; cout, ameliorations et nombre d'enclos inchanges. Une zone deja achetee sous l'ancien nom reste
	-- achetee (Profile convertit HubZones par rang). Enclos du bateau : un echantillon des especes de l'ile.
	{
		Id = "Glacier",
		Island = "Glacier",
		Name = "Montagnes glacées",
		Cost = 10000,
		Upgrades = 5,
		Species = { "Goat", "Llama", "Fox", "Bear" },
	},
	{
		Id = "Polar",
		Island = "Polar",
		Name = "Terrains polaires",
		Cost = 16000,
		Upgrades = 7,
		Species = { "Seal", "ArcticFox", "Walrus" },
	},
	{
		Id = "Antique",
		Island = "Antique",
		Name = "Antique",
		Cost = 24000,
		Upgrades = 8,
		Species = { "Deer", "Horse", "Monkey", "Panda" },
	},
	{ Id = "Arctic", Name = "Toundra arctique", Cost = 30000, Upgrades = 9, Species = {}, Soon = true },
	{ Id = "Aquatic", Name = "Océan mystérieux", Cost = 70000, Upgrades = 14, Species = {}, Soon = true },
}

-- D9 : un seul habitat ouvert au premier lancement (le Buffle, monture de départ) ; les autres s'ouvrent à la capture.
Hub.StarterSpecies = { "Buffalo" }
-- Joueurs existants : ils gardent les 4 habitats d'origine (zone Savane), jamais retirés.
Hub.LegacyStarterSpecies = { "Buffalo", "Zebra", "Elephant", "Giraffe" }

-- Habitats d'office selon l'ancienneté : `data` = profil (Explorations, Captures, CoinsEarned, Zoo), `hasZooSave` = zoo déjà écrit.
function Hub.starterSpeciesFor(data, hasZooSave)
	local d = type(data) == "table" and data or {}
	local played = (d.Explorations or 0) > 0 or (d.Captures or 0) > 0 or (d.CoinsEarned or 0) > 0
	if hasZooSave == true or played or type(d.Zoo) == "table" and next(d.Zoo) ~= nil then
		return Hub.LegacyStarterSpecies
	end
	return Hub.StarterSpecies
end

-- Enclos visibles (refonte C1, retour v91) : 24 parcelles = 3 colonnes x 8 rangees sur un pont procedural qui s'allonge
-- avec les rangees (ZooDeck : meme grille, parcelles de 21 studs depuis T8). Plus d'annexe : le pont couvre toujours toutes les rangees.
-- Les positions sont purement visuelles (rien n'est sauvegarde par position).
-- T8 (enclos grands) : meme grille que ZooDeck, a l'echelle ZooDeck.DeckScale (1,4 : parcelles de 21, pas de 23,8).
Hub.MaxPens = 24
Hub.DeckScale = 1.4 -- = ZooDeck.DeckScale (tests/hub.luau verifie la grille complete)
Hub.PenColumns = { -17 * Hub.DeckScale, 0, 17 * Hub.DeckScale }
Hub.PenRows = {}
for r = 0, 7 do
	Hub.PenRows[r + 1] = r * (17 * Hub.DeckScale)
end
Hub.DeckRows = 8

-- Decalage (x, z) du centre de l'enclos i (1 a MaxPens) par rapport a l'origine de la coque.
function Hub.penOffset(i: number): (number, number)
	local idx = math.clamp(math.floor(i), 1, Hub.MaxPens) - 1
	return Hub.PenColumns[idx % #Hub.PenColumns + 1], Hub.PenRows[math.floor(idx / #Hub.PenColumns) + 1]
end

-- Enclos du bateau (Progress.hubLayout ; logique PURE). Une espece par enclos, dans l'ordre des zones ouvertes :
--   * espece capturee (habitat present) : enclos de l'animal ;
--   * espece pas encore capturee : enclos « ??? » SEULEMENT si elle est debloquable maintenant (discoverable(espece) :
--     elle peut apparaitre en course au niveau d'exploration actuel de son ile ; retour v95 R6 « trop d'enclos ??? ») ;
--     les autres restent cachees (elles apparaitront avec la progression).
-- habitats = { [espece] = { level } } ; discoverable = fonction(espece) -> bool (nil = tout debloquable, ancien affichage).
function Hub.penEntries(hubZones: any, habitats: any, discoverable: any): { any }
	local entries = {}
	local owned = type(habitats) == "table" and habitats or {}
	for _, zone in ipairs(Hub.Zones) do
		if Hub.isUnlocked(hubZones, zone.Id) then
			if #zone.Species == 0 then
				table.insert(entries, { Zone = zone.Id, Empty = true })
			end
			for _, species in ipairs(zone.Species) do
				local h = owned[species]
				if h ~= nil or discoverable == nil or discoverable(species) then
					table.insert(entries, {
						Zone = zone.Id,
						Species = species,
						Captured = h ~= nil,
						Level = h and h.level or 0,
					})
				end
			end
		end
	end
	return entries
end

-- Rangees d'annexe : toujours 0 depuis la refonte C1 (le pont procedural s'allonge ; fonction gardee pour compatibilite).
function Hub.annexRows(_n: number): number
	return 0
end

Hub.Reasons = {
	ok = "disponible",
	unlocked = "ouverte",
	previous_locked = "île précédente fermée",
	not_enough_coins = "pièces insuffisantes",
	upgrades_missing = "améliorations insuffisantes",
	objectives_missing = "objectifs de l’île non terminés",
	coming_soon = "bientôt",
	unknown_zone = "île inconnue",
}

function Hub.zoneById(id: any)
	for i, zone in ipairs(Hub.Zones) do
		if zone.Id == id then
			return zone, i
		end
	end
	return nil, nil
end

function Hub.isUnlocked(list: any, id: string): boolean
	return type(list) == "table" and table.find(list, id) ~= nil
end

-- Nombre d'ameliorations faites : chaque niveau au-dela du 1 compte pour une amelioration.
function Hub.upgradeCount(zoo: any): number
	local n = 0
	if type(zoo) == "table" and type(zoo.habitats) == "table" then
		for _, h in pairs(zoo.habitats) do
			if type(h) == "table" and type(h.level) == "number" and h.level > 1 then
				n += math.floor(h.level) - 1
			end
		end
	end
	return n
end

-- Les 5 niveaux de l'ile sont-ils valides ? `done` = { [ile] = true } (fourni par le serveur : drapeaux LevelClaimed).
-- La Savane (ile de depart) compte toujours comme terminee : sa zone est ouverte d'office.
local function islandDone(zone: any, done: any): boolean
	if zone.Island == nil or zone.Island == "Savanna" then
		return true
	end
	return type(done) == "table" and done[zone.Island] == true
end

-- Etat d'une zone pour l'interface : CanUnlock et Label (texte francais de la raison). `done` : iles aux 5 niveaux valides
-- (voir islandDone) ; absent = aucune ile terminee (jamais d'ouverture par defaut).
function Hub.status(id: any, list: any, coins: number, upgrades: number, done: any?)
	local zone, index = Hub.zoneById(id)
	if not zone then
		return {
			Id = id,
			Unlocked = false,
			CanUnlock = false,
			Reason = "unknown_zone",
			Label = Hub.Reasons.unknown_zone,
		}
	end
	local out = {
		Id = zone.Id,
		Name = zone.Name,
		Island = zone.Island,
		Cost = zone.Cost,
		Need = zone.Upgrades,
		Soon = zone.Soon == true,
		Unlocked = Hub.isUnlocked(list, zone.Id),
		CanUnlock = false,
	}
	if out.Unlocked then
		out.Reason = "unlocked"
	elseif zone.Soon then
		out.Reason = "coming_soon"
	elseif index > 1 and not Hub.isUnlocked(list, Hub.Zones[index - 1].Id) then
		out.Reason = "previous_locked"
	elseif not islandDone(zone, done) then
		out.Reason = "objectives_missing"
	elseif coins < zone.Cost then
		out.Reason = "not_enough_coins"
	elseif upgrades < zone.Upgrades then
		out.Reason = "upgrades_missing"
	else
		out.CanUnlock = true
		out.Reason = "ok"
	end
	out.Label = Hub.Reasons[out.Reason]
	if out.Reason == "objectives_missing" then
		out.Label = out.Label .. " : " .. zone.Name -- l'ile concernee
	end
	return out
end

function Hub.statusList(list: any, coins: number, upgrades: number, done: any?)
	local out = {}
	for _, zone in ipairs(Hub.Zones) do
		table.insert(out, Hub.status(zone.Id, list, coins, upgrades, done))
	end
	return out
end

-- Ouverture : retourne ok, raison, nouveau solde, nouvelle liste (l'entree n'est jamais modifiee).
function Hub.unlock(list: any, id: any, coins: number, upgrades: number, done: any?)
	local s = Hub.status(id, list, coins, upgrades, done)
	if not s.CanUnlock then
		return false, s.Reason, coins, list
	end
	local out = table.clone(list or {})
	table.insert(out, id)
	return true, "ok", coins - s.Cost, out
end

-- Rang du bateau = nombre de zones ouvertes (au moins 1).
function Hub.tier(list: any): number
	local n = 0
	for _, zone in ipairs(Hub.Zones) do
		if Hub.isUnlocked(list, zone.Id) then
			n += 1
		end
	end
	return math.max(n, 1)
end

function Hub.boatScale(tier: number): number
	return 1 + 0.12 * (math.clamp(tier, 1, #Hub.Zones) - 1)
end

-- Especes des zones ouvertes, dans l'ordre des zones.
function Hub.speciesOf(list: any): { string }
	local out = {}
	for _, zone in ipairs(Hub.Zones) do
		if Hub.isUnlocked(list, zone.Id) then
			for _, species in ipairs(zone.Species) do
				table.insert(out, species)
			end
		end
	end
	return out
end

return Hub
