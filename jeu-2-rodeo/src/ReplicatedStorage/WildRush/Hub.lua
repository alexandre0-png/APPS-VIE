-- Hub : zones du zoo-bateau (logique PURE, aucun service Roblox).
-- Les zones Glacier, Polar et Antique correspondent aux iles de progression 3 a 5 (Islands) ; le bateau et la course
-- s'ouvrent par deux chemins differents (pieces ici, boss de l'ile precedente en course).
-- Zones ouvertes dans l'ordre, avec un cout en pieces et un nombre d'ameliorations d'habitats a atteindre.
-- REGLE DES OBJECTIFS : une zone ne s'ouvre que si l'ile de course correspondante (Zone.Island) a ses 5 niveaux valides
-- (LevelClaimed), EN PLUS du cout et des ameliorations. Savane : ouverte d'office. Arctic et Aquatic (aucune espece, aucune
-- ile) sont « bientot » (Soon) : non achetables ; une sauvegarde qui les a deja ouvertes les garde (liste inchangee).
-- Le bateau gagne une enveloppe plus grande et un drapeau par zone ouverte (Hub.tier).

local Hub = {}

local Dex, Islands, SpawnProgression
if script and script.Parent then
	Dex = require(script.Parent:WaitForChild("Dex"))
	Islands = require(script.Parent:WaitForChild("Islands"))
	SpawnProgression = require(script.Parent:WaitForChild("SpawnProgression"))
else
	Dex = require("./Dex")
	Islands = require("./Islands")
	SpawnProgression = require("./SpawnProgression")
end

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

-- Enclos du bateau (Progress.hubLayout ; logique PURE). Une espece par enclos. Regle (enclos manquants, retour v116
-- « le jeu bloque a 3 enclos : j'en ai 4 et l'autruche n'apparait pas » ; Jeu-2-Rodeo-IMPL-ENCLOS-MANQUANTS.md) :
--   * CHAQUE espece capturee (habitat present, espece connue du Dex) a son enclos, SANS exception : quelle que soit sa
--     zone (ouverte ou non), qu'elle figure ou non dans l'echantillon Hub.Zones[].Species, et quel que soit le niveau
--     d'ile (avant : seules les 4 especes de l'echantillon d'une zone ouverte avaient un enclos — l'Autruche, absente de
--     l'echantillon Savane, n'en avait jamais — et la liste etait coupee a Levels.penSlots, 3 au niveau 1) ;
--   * enclos « ??? » (espece pas encore capturee) EN PLUS, seulement s'il reste des places : au plus
--     max(0, slots - especes capturees) (slots = Levels.penSlots en Savane, 24 ensuite), pour les especes d'une zone
--     ouverte qui sont debloquables maintenant (discoverable(espece) ; retour v95 R6), dans l'ordre d'apparition ;
--   * ordre d'affichage stable : ile (ordre des zones), puis ordre d'apparition en course (SpawnProgression : niveau,
--     distance), puis le Dex ; un « ??? » capture garde donc sa place. Les parcelles libres ne sont que le reliquat de la
--     derniere rangee (BoatFactory).
-- habitats = { [espece] = { level } } ; discoverable = fonction(espece) -> bool (nil = toutes les especes des zones
-- ouvertes) ; slots = nombre d'enclos vises (nil = sans limite pour les « ??? »).
local rankOf = nil
local function ranks()
	if rankOf then
		return rankOf
	end
	rankOf = {}
	local dexIndex = {}
	for i, sp in ipairs(Dex.Species) do
		dexIndex[sp.Id] = i
	end
	for zi, zone in ipairs(Hub.Zones) do
		for i, species in ipairs(Hub.islandSpecies(zone.Island)) do
			rankOf[species] = rankOf[species] or zi * 1000 + i
		end
	end
	for _, sp in ipairs(Dex.Species) do
		rankOf[sp.Id] = rankOf[sp.Id] or 100000 + dexIndex[sp.Id] -- regions en sommeil, iles futures : a la fin
	end
	return rankOf
end

-- Especes d'une ile de course (Dex ; Olympe et Grande Muraille = Antique), hors regions en sommeil, dans l'ordre
-- d'apparition en course (SpawnProgression : niveau d'exploration, distance, puis ordre du Dex).
local islandCache = {}
function Hub.islandSpecies(island: any): { string }
	if type(island) ~= "string" then
		return {}
	end
	if islandCache[island] then
		return islandCache[island]
	end
	local list = {}
	for i, sp in ipairs(Dex.Species) do
		local e = SpawnProgression.entry(sp.Id)
		if Islands.ofZone(sp.Island) == island and not e.Dormant then
			table.insert(list, { Id = sp.Id, L = e.MinLevel or 1, D = e.MinDist or 0, I = i })
		end
	end
	table.sort(list, function(a, b)
		if a.L ~= b.L then
			return a.L < b.L
		end
		if a.D ~= b.D then
			return a.D < b.D
		end
		return a.I < b.I
	end)
	local out = {}
	for _, it in ipairs(list) do
		table.insert(out, it.Id)
	end
	islandCache[island] = out
	return out
end

-- Zone du bateau d'une espece (= son ile de course : style et biome de l'enclos) ; nil si l'espece est inconnue.
function Hub.zoneOfSpecies(species: any): string?
	local sp = type(species) == "string" and Dex.speciesById(species) or nil
	return sp and Islands.ofZone(sp.Island) or nil
end

function Hub.penEntries(hubZones: any, habitats: any, discoverable: any, slots: number?): { any }
	local rank = ranks()
	local owned = type(habitats) == "table" and habitats or {}
	local entries = {}
	for species, h in pairs(owned) do
		if type(species) == "string" and rank[species] ~= nil then
			table.insert(entries, {
				Zone = Hub.zoneOfSpecies(species),
				Species = species,
				Captured = true,
				Level = type(h) == "table" and h.level or 0,
				Rank = rank[species],
			})
		end
	end
	local room = math.huge
	if type(slots) == "number" and slots == slots then
		room = math.max(0, math.floor(slots) - #entries)
	end
	for zi, zone in ipairs(Hub.Zones) do
		if room <= 0 then
			break
		end
		if Hub.isUnlocked(hubZones, zone.Id) then
			if #zone.Species == 0 then
				table.insert(entries, { Zone = zone.Id, Empty = true, Rank = zi * 1000 + 999 })
				room -= 1
			end
			for _, species in ipairs(Hub.islandSpecies(zone.Island)) do
				if room <= 0 then
					break
				end
				if owned[species] == nil and (discoverable == nil or discoverable(species)) then
					table.insert(
						entries,
						{ Zone = zone.Id, Species = species, Captured = false, Level = 0, Rank = rank[species] }
					)
					room -= 1
				end
			end
		end
	end
	table.sort(entries, function(a, b)
		if a.Rank ~= b.Rank then
			return a.Rank < b.Rank
		end
		return tostring(a.Species) < tostring(b.Species)
	end)
	return entries
end

-- Au-dela de 24 enclos (54 especes capturables) : PONTS successifs (pages) sur la meme coque de 24 parcelles, jamais plus
-- de pieces que partBudget(24). Une page montre 23 enclos puis une parcelle « PONT p/n » (Nav) a toucher pour passer au
-- pont suivant (PenSelect -> HubEnter(page) -> bateau reconstruit). Jusqu'a 24 enclos : une seule page, aucune parcelle
-- de navigation. Retour : enclos de la page, page (1..pages), pages.
Hub.PagePens = Hub.MaxPens - 1
function Hub.deckPage(entries: any, page: any): ({ any }, number, number)
	local list = type(entries) == "table" and entries or {}
	if #list <= Hub.MaxPens then
		return list, 1, 1
	end
	local pages = math.ceil(#list / Hub.PagePens)
	local p = (type(page) == "number" and page == page) and math.clamp(math.floor(page), 1, pages) or 1
	local out = {}
	for i = (p - 1) * Hub.PagePens + 1, math.min(p * Hub.PagePens, #list) do
		table.insert(out, list[i])
	end
	table.insert(out, { Empty = true, Nav = { Page = p, Pages = pages, Next = p % pages + 1 } })
	return out, p, pages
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
