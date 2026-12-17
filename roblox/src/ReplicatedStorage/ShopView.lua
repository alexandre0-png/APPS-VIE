-- ModuleScript : ReplicatedStorage/Shared/ShopView (LOT 18 « boutique transparente » : logique d'AFFICHAGE pure, aucun service Roblox, testée par tests/lot18.luau)
-- Le client (Client.client.lua, L15.renderRobux / L15.renderEggChoice) ne fait que dessiner ce que ce module décide : textes des lignes, notes de la fiche,
-- écran des trois cartes (sélection, « Tu reçois : … », bouton « Confirmer · prix »). Aucun mot de hasard ni probabilité dans les textes produits (V.clean).
-- Tailles : toute cible tactile >= V.MIN_TARGET px (mobile), boutons sélectionnables à la manette (SelectionGroup sur la liste, côté client).
-- Style : pas de `+=`, pas de `continue`, pas de math.atan2 (compatibilité lupa).
local V = {}

V.MIN_TARGET = 44 -- px : plus petite cible tactile admise (recommandation mobile)
V.BUTTON = { w = 112, h = 44 } -- bouton d'action d'une ligne
V.SMALL = { w = 44, h = 44 } -- petit bouton secondaire d'une ligne
V.ROW_H = 64 -- hauteur d'une ligne (contient le bouton)
V.CHIP_H = 44 -- pastille de catégorie

-- Mots interdits dans un texte de boutique (en minuscules) : aucune promesse de probabilité, aucun tirage payant.
V.BANNED = { "\u{1F3B2}", "probabilit", "tirage", "tiré au sort", "tirée au sort", "tirés au sort", "tirées au sort", "au hasard", "chance de", "1 sur ", "aléatoire" }

-- Vrai si le texte ne contient aucun mot interdit (« aucun hasard » / « aucune part de hasard » restent permis : ils l'annoncent).
function V.clean(s)
	if type(s) ~= "string" then
		return true
	end
	local low = string.lower(s)
	for _, w in ipairs(V.BANNED) do
		if string.find(low, w, 1, true) then
			return false, w
		end
	end
	return true
end

local function priceText(price)
	return tostring(type(price) == "number" and price or 0) .. " R$"
end
V.priceText = priceText

V.LIST_FOOTER = "Contenu exact sur chaque fiche. Roblox confirme le prix avant tout paiement."
V.EMPTY = "Rien à afficher ici pour l'instant."
-- Refonte v3 : état « bientôt » d'une catégorie sans produit en vente (id manquant, saison pas commencée). (L'ancien bandeau doré « Boutique Robux »,
-- sans fonction, est supprimé : retour Studio.)
V.SOON_TITLE = "Bientôt disponible"
V.SOON_DESC = "De nouveaux produits arrivent dans cette catégorie."

-- Ligne de liste d'une offre (catégorie de la boutique).
function V.listRow(o, info, ownedLabel)
	local title = (type(info) == "table" and type(info.title) == "string") and info.title or tostring(o.key)
	local desc = (type(info) == "table" and type(info.def) == "string") and info.def or ""
	return { title = title, desc = desc, btn = o.owned and (ownedLabel or "✓ Possédé") or priceText(o.price), owned = o.owned == true }
end

-- Bouton principal d'une fiche.
function V.buyLabel(c)
	if c.owned then
		return "✓ Possédé"
	end
	return "Acheter · " .. priceText(c.price)
end

-- Notes d'une fiche (dans l'ordre d'affichage). c = Shop.card(...).
function V.cardNotes(c)
	local out = {}
	out[#out + 1] = tostring(c.detail or "")
	if type(c.odds) == "string" and c.odds ~= "" then
		out[#out + 1] = "Tu reçois :\n" .. c.odds
	end
	out[#out + 1] = "Contenu : " .. tostring(c.chance or "")
	out[#out + 1] = "Ce que l'achat ne fait pas : " .. tostring(c.notDo or "") .. "."
	out[#out + 1] = (c.limit == "aucune limite" and "Achat répétable." or ("Limite : " .. tostring(c.limit) .. ".")) .. " Prix : " .. priceText(c.price) .. ", confirmé par Roblox avant tout paiement."
	if type(c.seeAlso) == "table" and #c.seeAlso > 0 then
		out[#out + 1] = "Voir aussi : " .. table.concat(c.seeAlso, ", ")
	end
	return out
end

-- Écran de choix d'un œuf garanti. E = EggChoice, c = Shop.card(...) de l'œuf.
-- opts = { mode = "A" | "B", day = jour UTC, open = fenêtres ouvertes, pick = espèce touchée, battle = BattleData (stats) }.
-- Renvoie { mode, pick, header, modes = { {key, title, desc, on, btn} x2 }, cards = { {sp, emoji, tier, title, desc, picked, btn} }, confirm = nil | {label, receive, desc}, hint, notes }.
function V.eggChoice(Config, E, c, opts)
	opts = type(opts) == "table" and opts or {}
	local mode = (opts.mode == "A" or opts.mode == "B") and opts.mode or "B"
	local list = mode == "B" and E.trio(Config, c.key, opts.day, opts.open) or E.listA(Config, c.key, opts.open)
	local pick
	for _, sp in ipairs(list) do
		if sp == opts.pick then
			pick = sp
		end
	end
	local m = { mode = mode, pick = pick, cards = {}, notes = {} }
	m.header = tostring(c.title) .. " · " .. priceText(c.price) .. " · Œuf GARANTI : tu choisis la créature, tu reçois exactement celle-là."
	m.modes = {
		{ key = "B", title = "Trois créatures du jour", desc = "Trois fiches, renouvelées chaque jour à minuit UTC.", on = mode == "B" },
		{ key = "A", title = "Liste complète", desc = "Toutes les créatures de cette rareté.", on = mode == "A" },
	}
	for _, x in ipairs(m.modes) do
		x.btn = x.on and "Affiché" or "Voir"
	end
	for _, sp in ipairs(list) do
		local card = E.card(Config, sp, opts.battle)
		if card then
			m.cards[#m.cards + 1] = { sp = sp, emoji = card.emoji, tier = card.tier, title = card.name .. " · " .. card.tierName, desc = E.statsText(card), picked = pick == sp, btn = pick == sp and "✓ Choisie" or "Choisir" }
		end
	end
	if pick then
		m.confirm = { label = "Confirmer · " .. priceText(c.price), receive = "✓ " .. E.receiveText(Config, pick), desc = priceText(c.price) .. ", confirmé ensuite par Roblox.", key = c.key, mode = mode, speciesIdx = pick }
	else
		m.hint = "Touche « Choisir » sur une créature pour voir exactement ce que tu reçois."
	end
	m.notes[#m.notes + 1] = "Taille Normale, sans mutation, niveau 1 : la force en combat vient du niveau gagné en jouant."
	m.notes[#m.notes + 1] = "Ce que l'achat ne fait pas : " .. tostring(c.notDo or "") .. "."
	return m
end

-- Tous les textes visibles d'un modèle (pour vérifier V.clean d'un coup).
function V.texts(m)
	local out = {}
	local function add(s)
		if type(s) == "string" then
			out[#out + 1] = s
		end
	end
	add(m.header)
	add(m.hint)
	for _, x in ipairs(m.modes or {}) do
		add(x.title)
		add(x.desc)
		add(x.btn)
	end
	for _, x in ipairs(m.cards or {}) do
		add(x.title)
		add(x.desc)
		add(x.btn)
	end
	if m.confirm then
		add(m.confirm.label)
		add(m.confirm.receive)
		add(m.confirm.desc)
	end
	for _, s in ipairs(m.notes or {}) do
		add(s)
	end
	return out
end

---------------------------------------------------------------- Retour Studio (refonte v3) : boutique en CARTES
-- Une seule rangée de 4 onglets (texte seul, aucun emoji), contenu en grille de cartes 2 colonnes : icône, nom <= 20 caractères, prix en gros,
-- bouton « Acheter » de 44 px. Les catégories ne sont plus 8 gros boutons : ce sont des FILTRES discrets (puces), dans l'onglet Robux seulement.
-- « Passe de combat » n'est plus une catégorie (doublon de l'onglet Passe) : ses achats sont listés dans l'onglet Passe. Seule la présentation change :
-- ids, prix, reçus et Shop.catalog restent ceux de Config.SHOP.
V.TABS = { { "eggs", "Œufs" }, { "up", "Améliorer" }, { "robux", "Robux" }, { "pass", "Passe" } }
V.TABS_MAX = 4
V.PASS_CAT = "season" -- catégorie affichée dans l'onglet Passe (jamais comme filtre)
V.FILTER_LABEL = { eggs = "Créatures", luck = "Boosts", coins = "Pièces", base = "Base", combat = "Combat", packs = "Packs", cosmetics = "Apparences" }
V.FILTER = { h = 44, padX = 12, text = 14, maxChars = 10 } -- puce : zone d'appui 44 px, libellé <= 10 caractères
V.CARD = { cols = 2, h = 168, icon = 52, button = 44, nameMax = 20, nameText = 16, priceText = 22, gap = 8 }
-- Noms courts (<= 20 caractères) des fiches dont le titre est plus long ; les autres titres sont gardés (ou coupés par clip).
V.SHORT_TITLES = {
	BundleRoyalNoPass = "Coffre royal (seul)", CalendarCatchup = "Rattraper calendrier", GoldenBelt = "Pluie de pièces (v1)", PrivateBelt = "Ancien passe",
	ServerLuck = "Pluie pour tous", SeasonPremium = "Passe premium", SeasonPremiumPlus = "Passe premium +10", SeasonUpgradePlus = "Passe + (suite)",
	ProtDoor = "Porte +1 niveau", ProtEFence = "Clôture élec. +1", ProtGuard = "Garde +1 niveau", ProtLaser = "Laser +1 niveau",
}
-- Carte « Protections de la base » (filtre Base) : renvoie au comptoir des protections (pièces ou R$), sans doublon de leurs fiches.
V.PROTECT_CARD = { key = "protections", title = "Protections", price = "Pièces ou R$", btn = "Ouvrir", iconKey = "ui_bouclier" }

local function utf8len(s)
	local n = 0
	for _ in string.gmatch(s, "[\1-\127\194-\244][\128-\191]*") do
		n = n + 1
	end
	return n
end
V.len = utf8len
-- Texte coupé à n caractères (« … » compris).
function V.clip(s, n)
	if type(s) ~= "string" then
		return ""
	end
	if utf8len(s) <= n then
		return s
	end
	local out, i = {}, 0
	for ch in string.gmatch(s, "[\1-\127\194-\244][\128-\191]*") do
		i = i + 1
		if i < n then
			out[#out + 1] = ch
		end
	end
	return (string.gsub(table.concat(out), "%s+$", "")) .. "…"
end

-- Nom d'une carte (<= CARD.nameMax caractères).
function V.cardTitle(key, info)
	local short = V.SHORT_TITLES[key]
	if short then
		return V.clip(short, V.CARD.nameMax)
	end
	local title = (type(info) == "table" and type(info.title) == "string") and info.title or tostring(key)
	return V.clip(title, V.CARD.nameMax)
end

-- Filtres (puces) de l'onglet Robux, dans l'ordre des catégories, sans la catégorie du passe. categories = Config.SHOP_CATEGORIES.
function V.filters(categories)
	local out = {}
	for _, c in ipairs(type(categories) == "table" and categories or {}) do
		if c.key ~= V.PASS_CAT then
			out[#out + 1] = { key = c.key, label = V.clip(V.FILTER_LABEL[c.key] or tostring(c.title), V.FILTER.maxChars), icon = c.icon }
		end
	end
	return out
end
-- Filtre actif valide (repli : le premier). cat = panel.cat.
function V.filterOf(categories, cat)
	local list = V.filters(categories)
	for _, f in ipairs(list) do
		if f.key == cat then
			return cat
		end
	end
	return list[1] and list[1].key or nil
end

-- Modèle d'une carte de la grille. o = offre de Shop.visibleOffers, info = fiche ShopInfo. Le bouton ouvre la fiche (contenu exact, puis Roblox confirme) ;
-- déjà possédé : prix remplacé par « ✓ Possédé », bouton « Voir ».
function V.gridCard(o, info, ownedLabel)
	local owned = o.owned == true
	return {
		key = o.key,
		title = V.cardTitle(o.key, info),
		price = owned and ("✓ " .. (ownedLabel or "Possédé")) or priceText(o.price),
		btn = owned and "Voir" or "Acheter",
		owned = owned,
		iconKey = type(info) == "table" and info.icon or nil,
	}
end
-- Refonte des menus v4 (retour Studio du 2026-12-16) : en-tête de l'onglet Passe. Avant : une seule ligne « Passe de combat : Feu (Saison 1) · 45 jour(s)
-- restant(s) · palier … · XP du jour … (victoire PvE 20, …) » qui débordait sur les cartes. Maintenant : une carte de 2 lignes courtes + une barre de
-- progression (paliers atteints / paliers de la saison). v = vue du passe envoyée par le serveur (Season), tiers = nombre de paliers (Config.SEASON.tiers).
-- Retourne { title (<= HEAD_MAX), sub (<= HEAD_MAX), frac (0..1), right (jours restants, court) }.
V.HEAD_MAX = 34
local function num(x, d)
	return (type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge) and x or d
end
function V.seasonHead(v, tiers)
	local maxT = math.max(1, math.floor(num(tiers, 30)))
	if type(v) ~= "table" then
		return { title = "Passe de combat", sub = "Chargement…", frac = 0, right = "" }
	end
	local tier = math.max(0, math.min(maxT, math.floor(num(v.tier, 0))))
	local xp = math.max(0, math.floor(num(v.xp, 0)))
	if num(v.season, 0) <= 0 then
		return { title = "Passe de combat", sub = V.clip("Début le 1er déc. · " .. xp .. " XP gardés", V.HEAD_MAX), frac = 0, right = "Bientôt" }
	end
	-- nom court : « Passe de combat : Feu (Saison 1) » -> « Feu · Saison 1 »
	local sn = tostring(math.floor(num(v.season, 1)))
	local theme = type(v.theme) == "string" and v.theme ~= "" and v.theme or string.match(type(v.name) == "string" and v.name or "", ":%s*(.-)%s*%(Saison")
	local title = theme and (theme .. " · Saison " .. sn) or ("Saison " .. sn)
	local toNext = math.max(0, math.floor(num(v.xpToNext, 0)))
	local frac = tier / maxT -- barre : avancement dans la saison (paliers atteints / paliers)
	local sub = "Palier " .. tier .. "/" .. maxT .. (tier < maxT and (" · encore " .. toNext .. " XP") or " · max")
	local days = math.max(0, math.floor(num(v.daysLeft, 0)))
	return { title = V.clip(title, V.HEAD_MAX), sub = V.clip(sub, V.HEAD_MAX), frac = math.max(0, math.min(1, frac)), right = days .. " j" }
end
-- Ligne « XP du jour » (<= HEAD_MAX) : le détail des gains par activité n'est plus affiché en permanence (2 lignes au plus dans l'en-tête).
function V.seasonDay(v)
	if type(v) ~= "table" or num(v.season, 0) <= 0 then
		return ""
	end
	return V.clip("XP du jour " .. math.floor(num(v.dayXp, 0)) .. "/" .. math.floor(num(v.dailyCap, 0)), V.HEAD_MAX)
end

-- Retours Studio 4 : carte d'AMÉLIORATION (nid, maison, pet, protections... : Config.UPGRADES). Modèle pur, testé (tests/retours4_ui.luau).
-- u = entrée de Config.UPGRADES, level = niveau actuel (state.up[u.key]), coins = pièces du joueur, fmt = Config.fmt.
-- Retourne { title, levelText, desc, state = "buy" | "poor" | "max", cost, btn, missing, frac, pips }. Aucun emoji : le coût se dessine avec la médaille.
V.UPGRADE_CARD = { h = 92, bar = 6, pipsMax = 12 }
function V.upgradeCard(u, level, coins, fmt)
	fmt = type(fmt) == "function" and fmt or tostring
	local maxL = math.max(1, math.floor(num(u and u.max, 1)))
	local l = math.max(0, math.min(maxL, math.floor(num(level, 0))))
	local c = num(coins, 0)
	local title = V.clip(tostring(u and u.name or "?"), 22)
	local out = { title = title, levelText = "Niv. " .. l .. "/" .. maxL, frac = l / maxL, pips = maxL <= V.UPGRADE_CARD.pipsMax and maxL or 0, level = l, max = maxL }
	if l >= maxL then
		out.state, out.btn, out.desc, out.cost = "max", "MAX", "Niveau maximum atteint", nil
		return out
	end
	local okDesc, d = pcall(u.desc, l)
	out.desc = okDesc and type(d) == "string" and d or ""
	local okCost, cost = pcall(u.cost, l)
	cost = okCost and num(cost, 0) or 0
	out.cost = cost
	out.btn = fmt(cost)
	if c >= cost then
		out.state = "buy"
	else
		out.state = "poor"
		out.missing = "Il manque " .. fmt(cost - c)
	end
	return out
end

return V
