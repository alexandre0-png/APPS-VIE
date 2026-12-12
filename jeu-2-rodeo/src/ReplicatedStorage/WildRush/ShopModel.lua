-- ShopModel : modele d'affichage de la boutique (logique PURE, testable sous Lune, aucun appel Roblox).
-- Transforme le catalogue (ShopCatalog) + la vue du serveur (Progress.view) en cartes : onglets, tri, etats, prix.
-- Regles : aucun hasard (ordre deterministe, contenu fixe affiche), aucun compte a rebours, aucun prix invente
-- (prix = PriceHint du catalogue, source Roblox). Le client ne decide jamais d'un achat : le serveur accorde sur recu.
local ShopCatalog, ShopPreview, Purchases, Access
if script and script.Parent then
	ShopCatalog = require(script.Parent:WaitForChild("ShopCatalog"))
	ShopPreview = require(script.Parent:WaitForChild("ShopPreview"))
	Purchases = require(script.Parent:WaitForChild("Purchases"))
	Access = require(script.Parent:WaitForChild("Access"))
else
	ShopCatalog = require("./ShopCatalog")
	ShopPreview = require("./ShopPreview")
	Purchases = require("./Purchases")
	Access = require("./Access")
end

local ShopModel = {}

-- Onglets (ordre d'affichage). Categories = categories du catalogue regroupees dans l'onglet.
ShopModel.Tabs = {
	{ Id = "skins", Label = "Skins", Categories = { "Animaux et skins" } },
	{ Id = "passes", Label = "Passes", Categories = { "VIP", "Game Pass", "Pass saisonnier" } },
	{ Id = "packs", Label = "Packs", Categories = { "Packs" } },
	{ Id = "coins", Label = "Pièces", Categories = { "Pièces" } },
	{ Id = "items", Label = "Objets", Categories = { "Objets cosmétiques" } },
}

-- Ile requise par produit (cle -> id d'ile de progression). Vide aujourd'hui : aucun produit n'est lie a une ile.
-- Un produit present ici est affiche « verrouille » (non achetable) tant que l'ile n'est pas ouverte (Access.isOpen).
ShopModel.IslandRequirement = {}

-- Ordre des etats pour le tri : achetable d'abord, puis possede, puis le reste.
local STATE_RANK = { available = 1, owned = 2, locked = 3, soon = 4, off_sale = 5, unavailable = 6 }
ShopModel.StateLabels = {
	available = "Acheter",
	owned = "Possédé",
	locked = "Verrouillé",
	soon = "Bientôt",
	off_sale = "Hors vente",
	unavailable = "Indisponible",
}

local function tabOfCategory(category)
	for _, tab in ipairs(ShopModel.Tabs) do
		if table.find(tab.Categories, category) then
			return tab.Id
		end
	end
	return "items"
end

function ShopModel.tabOf(product)
	return tabOfCategory(ShopCatalog.categoryOf(product))
end

-- Espace INSECABLE entre milliers (« 2 500 », U+00A0 : rendue par toutes les polices Roblox, jamais coupee en fin de ligne).
ShopModel.NBSP = "\u{00A0}"
function ShopModel.formatNumber(n)
	local s = tostring(math.floor(math.abs(tonumber(n) or 0)))
	local out = s:reverse():gsub("(%d%d%d)", "%1" .. ShopModel.NBSP:reverse()):reverse()
	if out:sub(1, #ShopModel.NBSP) == ShopModel.NBSP then
		out = out:sub(#ShopModel.NBSP + 1)
	end
	return ((tonumber(n) or 0) < 0 and "-" or "") .. out
end

-- Prix : { Kind = "robux" | "coins" | "none", Amount, Text }. Robux et pieces ne se melangent jamais.
function ShopModel.price(product)
	if type(product) == "table" and type(product.CoinPrice) == "number" then
		return {
			Kind = "coins",
			Amount = product.CoinPrice,
			Text = ShopModel.formatNumber(product.CoinPrice) .. ShopModel.NBSP .. "pièces",
		}
	end
	if type(product) == "table" and type(product.PriceHint) == "number" then
		return {
			Kind = "robux",
			Amount = product.PriceHint,
			Text = ShopModel.formatNumber(product.PriceHint) .. ShopModel.NBSP .. "R$", -- format unique « 99 R$ »
		}
	end
	return { Kind = "none", Amount = 0, Text = "Prix sur Roblox" }
end

-- Ce que l'article donne, en clair (contenu fixe).
function ShopModel.contents(product)
	local out = {}
	local g = product.Grant
	if g then
		if g.Coins then
			table.insert(out, ShopModel.formatNumber(g.Coins) .. " pièces")
		end
		if g.MuleDays then
			table.insert(
				out,
				g.MuleDays >= 36500 and "Mule de mission permanente" or (g.MuleDays .. " jours de Mule de mission")
			)
		end
		if g.Revive then
			table.insert(out, "1 Revive en course")
		end
	end
	for _, perk in ipairs(product.Perks or {}) do
		table.insert(out, perk)
	end
	return out
end

local function ownsAllSkins(product, progress)
	local ids = product.Grant and product.Grant.Skins
	if not ids then
		return false
	end
	local have = {}
	for _, id in ipairs(progress.Skins or {}) do
		have[id] = true
	end
	for _, id in ipairs(ids) do
		if not have[id] then
			return false
		end
	end
	return true
end

-- Etat d'un produit pour ce joueur. Renvoie (etat, raison).
function ShopModel.state(product, progress, opts)
	progress = type(progress) == "table" and progress or {}
	opts = opts or {}
	if product.Kind == "GamePass" then
		for _, key in ipairs(progress.OwnedPasses or {}) do
			if key == product.Key then
				return "owned"
			end
		end
	end
	if ownsAllSkins(product, progress) then
		return "owned"
	end
	if
		product.Grant
		and product.Grant.MuleDays
		and product.Grant.MuleDays >= 36500
		and progress.Board
		and progress.Board.MuleForever
	then
		return "owned"
	end
	if product.Sale == false then
		return "off_sale"
	end
	local req = (opts.IslandRequirement or ShopModel.IslandRequirement)[product.Key]
	if req and not Access.isOpen(req, progress) then
		return "locked", "ile"
	end
	if opts.forSale == false or not ShopCatalog.onSale(product) then
		-- ShopCatalog.onSale lit ForSale et Id : sans Id le produit n'est pas branche
		return "soon"
	end
	if product.OncePerPlayer then
		local offer = progress.Board and progress.Board.Packs and progress.Board.Packs[product.Key]
		if offer and offer.Eligible == false then
			return "unavailable", "fenetre_ou_deja_achete"
		end
	end
	return "available"
end

-- Cartes de la boutique. Tri deterministe : onglet, etat (achetable d'abord), prix croissant, ordre du catalogue.
function ShopModel.cards(progress, opts)
	local cards = {}
	for index, p in ipairs(ShopCatalog.Products) do
		local state, reason = ShopModel.state(p, progress, opts)
		local price = ShopModel.price(p)
		table.insert(cards, {
			Key = p.Key,
			Name = p.Name,
			Tab = ShopModel.tabOf(p),
			State = state,
			Reason = reason,
			StateLabel = ShopModel.StateLabels[state],
			CanBuy = state == "available",
			Price = price,
			Contents = ShopModel.contents(p),
			Preview = ShopPreview.describe(p),
			NeedsConfirm = true, -- toute demande d'achat passe par un ecran de confirmation
			Index = index,
		})
	end
	table.sort(cards, function(a, b)
		local ta, tb = ShopModel.tabIndex(a.Tab), ShopModel.tabIndex(b.Tab)
		if ta ~= tb then
			return ta < tb
		end
		if STATE_RANK[a.State] ~= STATE_RANK[b.State] then
			return STATE_RANK[a.State] < STATE_RANK[b.State]
		end
		if a.Price.Amount ~= b.Price.Amount then
			return a.Price.Amount < b.Price.Amount
		end
		return a.Index < b.Index
	end)
	return cards
end

function ShopModel.tabIndex(id)
	for i, tab in ipairs(ShopModel.Tabs) do
		if tab.Id == id then
			return i
		end
	end
	return #ShopModel.Tabs + 1
end

-- Cartes d'un onglet (onglet inconnu : liste vide).
function ShopModel.filter(cards, tabId)
	local out = {}
	for _, c in ipairs(cards) do
		if c.Tab == tabId then
			table.insert(out, c)
		end
	end
	return out
end

-- Onglets non vides, avec leur nombre d'articles.
function ShopModel.tabs(cards)
	local out = {}
	for _, tab in ipairs(ShopModel.Tabs) do
		local n = #ShopModel.filter(cards, tab.Id)
		if n > 0 then
			table.insert(out, { Id = tab.Id, Label = tab.Label, Count = n })
		end
	end
	return out
end

-- Grille adaptative : nombre de colonnes selon la largeur disponible (px), marge de 16 px de chaque cote.
ShopModel.MARGIN = 16
ShopModel.GAP = 12
ShopModel.MIN_CARD = 150
ShopModel.MAX_COLUMNS = 4
ShopModel.ROWS_PER_PAGE = 2

function ShopModel.columns(width)
	local usable = (tonumber(width) or 0) - ShopModel.MARGIN * 2
	local cols = math.floor((usable + ShopModel.GAP) / (ShopModel.MIN_CARD + ShopModel.GAP))
	return math.clamp(cols, 1, ShopModel.MAX_COLUMNS)
end

-- Largeur d'une carte (px) pour `cols` colonnes dans `width` px.
function ShopModel.cardWidth(width, cols)
	local usable = (tonumber(width) or 0) - ShopModel.MARGIN * 2 - ShopModel.GAP * (cols - 1)
	return math.max(1, math.floor(usable / cols))
end

function ShopModel.perPage(cols)
	return cols * ShopModel.ROWS_PER_PAGE
end

function ShopModel.pageCount(total, perPage)
	return math.max(1, math.ceil(total / math.max(1, perPage)))
end

-- Page `page` (bornee) : { Items, Page, Pages }. Seules ces cartes recoivent un ViewportFrame.
function ShopModel.page(cards, page, perPage)
	local pages = ShopModel.pageCount(#cards, perPage)
	local p = math.clamp(math.floor(tonumber(page) or 1), 1, pages)
	local items = {}
	for i = (p - 1) * perPage + 1, math.min(#cards, p * perPage) do
		table.insert(items, cards[i])
	end
	return { Items = items, Page = p, Pages = pages }
end

-- Texte de confirmation : contenu + prix, sans urgence ni pression.
function ShopModel.confirmText(card)
	local lines = { card.Name, card.Price.Text }
	for _, c in ipairs(card.Contents) do
		table.insert(lines, "- " .. c)
	end
	table.insert(lines, "Achat facultatif : Roblox te demandera de confirmer.")
	return table.concat(lines, "\n")
end

-- Cartes affichees : les articles « Bientôt », « Hors vente » et « Indisponible » seulement si showSoon (drapeau Launch
-- SOON_ITEMS) ; achetables, possedes et verrouilles (ile pas encore ouverte) restent toujours visibles.
local HIDDEN_STATES = { soon = true, off_sale = true, unavailable = true }
function ShopModel.visibleCards(cards, showSoon)
	if showSoon then
		return cards
	end
	local out = {}
	for _, c in ipairs(cards) do
		if not HIDDEN_STATES[c.State] then
			table.insert(out, c)
		end
	end
	return out
end

-- Demande d'achat : autorisee seulement pour une carte achetable. Le client ne fait que demander l'invite Roblox.
function ShopModel.canRequestPurchase(card)
	return type(card) == "table" and card.CanBuy == true
end

return ShopModel
