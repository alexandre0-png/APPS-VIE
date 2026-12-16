-- AlbumModel : logique PURE de l'ALBUM (refonte C2, regle R42 : « un vrai album avec photos des animaux decouverts,
-- liste visible, vignettes ; un album vide n'est pas acceptable »). Aucune API Roblox (testable sous Lune).
-- Donnees : vue Progress du serveur (Discovered = especes capturees, Seen = especes rencontrees, Variants = variantes
-- possedees, Zoo = habitats). Les especes listees sont celles des 5 iles de progression (Islands.Order), dans l'ordre
-- du catalogue. Le client (AlbumUI) dessine une grille de vignettes : apercu 3D (ViewportFrame) pour une espece
-- capturee, silhouette sombre + « ? » sinon ; au plus MAX_VIEWPORTS apercus 3D par page (budget).
local Catalog, Islands, Variants
if script and script.Parent then
	Catalog = require(script.Parent:WaitForChild("Catalog"))
	Islands = require(script.Parent:WaitForChild("Islands"))
	Variants = require(script.Parent:WaitForChild("Variants"))
else
	Catalog = require("./Catalog")
	Islands = require("./Islands")
	Variants = require("./Variants")
end

local AlbumModel = {}

AlbumModel.MAX_VIEWPORTS = 12 -- apercus 3D actifs au plus par page (detruits a la fermeture et au changement de page)
AlbumModel.EMPTY_TEXT = "Aucun animal : va en course !"
AlbumModel.UNKNOWN_NAME = "?"
AlbumModel.ALL = "All"
-- Badge SIMPLE de rarete (retour v95 : « variantes trop exposees et mal comprises ») : seules Rare, Epique et
-- Legendaire portent un badge ; la legende explique d'ou elles viennent.
AlbumModel.RARITY_BADGES = {
	Rare = { Text = "Rare", Color = { 70, 140, 230 } },
	Epic = { Text = "Épique", Color = { 160, 90, 210 } },
	Legendary = { Text = "Légendaire", Color = { 240, 186, 52 } },
}
AlbumModel.LEGEND =
	"Variantes : même animal, autre couleur. Rare, Épique, Légendaire : plus tu cours loin, plus elles sortent."
local RANK = { Common = 1, Uncommon = 2, Rare = 3, Epic = 4, Legendary = 5 }

local function set(list)
	local out = {}
	for _, v in ipairs(type(list) == "table" and list or {}) do
		if type(v) == "string" then
			out[v] = true
		end
	end
	return out
end

-- Especes de l'album : celles des iles de progression, dans l'ordre du catalogue. Retourne une liste de
-- { Id, Name, Zone, Island, IslandName, Rarity, RarityName }.
function AlbumModel.species()
	local out = {}
	for _, sp in ipairs(Catalog.Species) do
		local island = Islands.ofZone(sp.Island)
		if Islands.isActive(island) and Variants.List[sp.Id] then -- iles en sommeil exclues (R44 : contenu simple)
			local rarity = Catalog.Rarities[sp.Rarity]
			table.insert(out, {
				Id = sp.Id,
				Name = sp.DisplayName,
				Zone = sp.Island,
				Island = island,
				IslandName = Islands.Names[island] or island,
				Rarity = sp.Rarity,
				RarityName = rarity and rarity.DisplayName or tostring(sp.Rarity),
			})
		end
	end
	return out
end

-- Fiches de l'album d'apres la vue Progress. Etat : "captured" (capturee : dans Discovered, ou une variante possedee,
-- ou un habitat au zoo), "seen" (rencontree seulement), "unknown". Une espece capturee porte ses variantes possedees,
-- son badge (variante rare / doree) et le niveau de son habitat.
function AlbumModel.entries(progress)
	local p = type(progress) == "table" and progress or {}
	local discovered = set(p.Discovered)
	local seen = set(p.Seen)
	local owned = set(p.Variants)
	local zoo = type(p.Zoo) == "table" and p.Zoo or {}
	-- retours v103 (U4) : iles ouvertes en course (vue Progress.OpenIslands). Une espece NON capturee d'une ile fermee est
	-- « locked » : silhouette « ? », aucun nom, aucune variante, et la fiche dit quelle ile debloquer. Sans la liste (vue
	-- ancienne) : comportement d'avant.
	local open = type(p.OpenIslands) == "table" and set(p.OpenIslands) or nil
	local out = {}
	for _, sp in ipairs(AlbumModel.species()) do
		local list = Variants.List[sp.Id] or {}
		local have, golden, extra = 0, false, 0
		local ownedList = {}
		for _, v in ipairs(list) do
			if owned[v.Id] then
				have += 1
				table.insert(ownedList, v)
				if v.Key ~= "Base" then
					extra += 1
				end
				if v.Key == "Dore" or v.Rarity == "Legendary" then
					golden = true
				end
			end
		end
		local habitat = type(zoo[sp.Id]) == "table" and zoo[sp.Id] or nil
		local captured = discovered[sp.Id] == true or have > 0 or habitat ~= nil
		local locked = not captured and open ~= nil and open[sp.Island] ~= true
		local state = captured and "captured" or (locked and "locked" or (seen[sp.Id] and "seen" or "unknown"))
		local main = list[1] and list[1].Colors.Main or { 160, 160, 160 }
		table.insert(out, {
			Id = sp.Id,
			Name = (state == "unknown" or state == "locked") and AlbumModel.UNKNOWN_NAME or sp.Name,
			RealName = sp.Name,
			Island = sp.Island,
			IslandName = sp.IslandName,
			Rarity = sp.Rarity,
			RarityName = sp.RarityName,
			State = state,
			Captured = captured,
			Locked = locked,
			VariantsOwned = math.max(have, captured and 1 or 0),
			VariantsTotal = math.max(#list, 1),
			Variants = ownedList,
			Golden = captured and golden,
			Badge = captured and (golden and "gold" or (extra > 0 and "variant" or nil)) or nil,
			TopRarity = captured and AlbumModel.topRarity(ownedList) or nil,
			HabitatLevel = habitat and (tonumber(habitat.Level) or 1) or 0,
			Color = main,
		})
	end
	return out
end

-- Rarete la plus haute d'une liste de variantes possedees (nil si vide).
function AlbumModel.topRarity(list)
	local best, rank = nil, 0
	for _, v in ipairs(type(list) == "table" and list or {}) do
		local r = RANK[v.Rarity] or 0
		if r > rank then
			best, rank = v.Rarity, r
		end
	end
	return best
end

-- Badge affiche pour une rarete (nil = pas de badge : Normale et Insolite).
function AlbumModel.badgeFor(rarity)
	return rarity and AlbumModel.RARITY_BADGES[rarity] or nil
end

-- Compteur unique de variantes d'une fiche (« Variantes 2/9 ») : jamais une entree par variante dans la grille.
function AlbumModel.variantCounter(entry)
	if type(entry) ~= "table" then
		return ""
	end
	return string.format("Variantes %d/%d", entry.Captured and entry.VariantsOwned or 0, entry.VariantsTotal or 1)
end

-- TOUTES les variantes d'une espece pour la fiche detaillee (retour v95 R9) : possedees en couleur, les autres en
-- silhouette « ? ». Ligne : { Id, Key, Name, Owned, Rarity, Badge, Colors, New }.
-- Enclos cliquables (D2c, D2d) : fresh = ensemble des ids possedes pas encore vus (VariantSeen) -> New ; une espece NON
-- capturee ne revele aucune rarete de variante (pastille de rarete retiree, silhouette « ? » seule).
function AlbumModel.variantRows(entry, fresh)
	if type(entry) ~= "table" then
		return {}
	end
	local isFresh = type(fresh) == "table" and fresh or {}
	-- U4 : aucune variante (rare, legendaire...) en vitrine pour une espece non possedee : la fiche n'a pas de bande
	if not entry.Captured then
		return {}
	end
	local owned = {}
	for _, v in ipairs(entry.Variants or {}) do
		owned[v.Id] = true
	end
	local out = {}
	for _, v in ipairs(Variants.List[entry.Id] or {}) do
		-- espece capturee sans variante listee (habitat seul) : la variante de base compte comme possedee
		local have = owned[v.Id] == true or (entry.Captured and v.Key == "Base" and #(entry.Variants or {}) == 0)
		table.insert(out, {
			Id = v.Id,
			Key = v.Key,
			Name = have and v.Name or AlbumModel.UNKNOWN_NAME,
			Owned = have,
			Rarity = v.Rarity,
			Badge = (have or entry.Captured == true) and AlbumModel.badgeFor(v.Rarity) or nil,
			Colors = v.Colors,
			Variant = v,
			New = have and isFresh[v.Id] == true,
		})
	end
	return out
end

-- Compteur « 12/40 découvertes » (especes capturees sur le total de l'album).
function AlbumModel.counter(entries)
	local have = 0
	for _, e in ipairs(entries) do
		if e.Captured then
			have += 1
		end
	end
	return have, #entries, string.format("%d/%d découvertes", have, #entries)
end

-- Filtres par ile : « Toutes » puis les 5 iles (nom, compte capture/total).
function AlbumModel.filters(entries)
	local out = { { Id = AlbumModel.ALL, Name = "Toutes", Have = 0, Total = 0 } }
	local byIsland = {}
	for _, id in ipairs(Islands.Order) do
		local f = { Id = id, Name = Islands.Names[id] or id, Have = 0, Total = 0 }
		byIsland[id] = f
		table.insert(out, f)
	end
	for _, e in ipairs(entries) do
		local f = byIsland[e.Island]
		for _, target in ipairs({ out[1], f }) do
			if target then
				target.Total += 1
				target.Have += e.Captured and 1 or 0
			end
		end
	end
	return out
end

-- Fiches d'une ile (ou toutes).
function AlbumModel.filter(entries, island)
	if island == nil or island == AlbumModel.ALL then
		return entries
	end
	local out = {}
	for _, e in ipairs(entries) do
		if e.Island == island then
			table.insert(out, e)
		end
	end
	return out
end

-- Page `page` (1..n) de `perPage` fiches. Retourne (fiches de la page, page bornee, nombre de pages).
function AlbumModel.page(entries, page, perPage)
	local per = math.max(1, math.floor(tonumber(perPage) or AlbumModel.MAX_VIEWPORTS))
	local pages = math.max(1, math.ceil(#entries / per))
	local p = math.clamp(math.floor(tonumber(page) or 1), 1, pages)
	local out = {}
	for i = (p - 1) * per + 1, math.min(#entries, p * per) do
		table.insert(out, entries[i])
	end
	return out, p, pages
end

-- Nombre d'apercus 3D d'une page : une espece capturee = un ViewportFrame ; jamais plus que MAX_VIEWPORTS.
function AlbumModel.viewportCount(pageEntries)
	local n = 0
	for _, e in ipairs(pageEntries) do
		if e.Captured then
			n += 1
		end
	end
	return math.min(n, AlbumModel.MAX_VIEWPORTS)
end

-- Grille de vignettes (pixels) : 3 a 6 colonnes selon la largeur, rangees completes, 11 vignettes par page au plus.
function AlbumModel.grid(width, height)
	local w = (type(width) == "number" and width == width and width > 0) and width or 360
	local h = (type(height) == "number" and height == height and height > 0) and height or 400
	local gap = 10
	local cols = math.clamp(math.floor((w + gap) / (110 + gap)), 3, 6)
	local cell = math.floor((w - (cols - 1) * gap) / cols)
	local cellH = cell + 26 -- vignette carree + nom dessous
	local rows = math.max(1, math.floor((h + gap) / (cellH + gap)))
	-- rangees completes, et une place gardee pour l'apercu de la fiche detaillee : grille <= MAX_VIEWPORTS - 1
	local maxRows = math.max(1, math.floor((AlbumModel.MAX_VIEWPORTS - 1) / cols))
	local perPage = cols * math.min(rows, maxRows)
	return { Columns = cols, Cell = cell, CellH = cellH, Gap = gap, PerPage = perPage }
end

-- Texte d'une espece d'une ile pas encore ouverte (U4).
function AlbumModel.lockedText(entry)
	return string.format(
		"Débloque l'île %s pour la rencontrer.",
		tostring(type(entry) == "table" and entry.IslandName or "?")
	)
end

-- Fiche detaillee (clic sur une vignette) : lignes de texte (nom, rarete, capture, habitat, variantes).
function AlbumModel.detail(entry)
	if type(entry) ~= "table" then
		return nil
	end
	if entry.Locked then
		return {
			Title = AlbumModel.UNKNOWN_NAME,
			Lines = {
				AlbumModel.lockedText(entry),
				"Île : " .. tostring(entry.IslandName),
			},
			Locked = true,
		}
	end
	if not entry.Captured then
		return {
			Title = entry.State == "seen" and entry.RealName or AlbumModel.UNKNOWN_NAME,
			Lines = {
				entry.State == "seen" and "Rencontré, pas encore capturé." or "Pas encore découvert.",
				"Île : " .. tostring(entry.IslandName),
				"Monte-le assez longtemps pour le capturer !",
			},
		}
	end
	local names = {}
	for _, v in ipairs(entry.Variants or {}) do
		table.insert(names, v.Name)
	end
	return {
		Title = entry.RealName,
		Lines = {
			"Rareté : " .. tostring(entry.RarityName),
			"Île : " .. tostring(entry.IslandName),
			string.format("Variantes capturées : %d/%d", entry.VariantsOwned, entry.VariantsTotal),
			entry.HabitatLevel > 0 and string.format("Habitat : niveau %d", entry.HabitatLevel)
				or "Habitat : pas encore",
		},
		Variants = names,
	}
end

return AlbumModel
