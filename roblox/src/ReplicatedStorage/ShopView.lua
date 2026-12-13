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
V.BANNED = { "🎲", "probabilit", "tirage", "tiré au sort", "tirée au sort", "tirés au sort", "tirées au sort", "au hasard", "chance de", "1 sur ", "aléatoire" }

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

V.LIST_FOOTER = "Chaque fiche montre le contenu exact avant l'achat ; Roblox confirme le prix avant tout paiement. Aucun achat ne donne de force en combat ni de protection contre le vol."
V.EMPTY = "Rien à afficher ici pour l'instant."
-- Refonte v3 : boutique Robux évidente. En-tête de l'onglet, et état « bientôt » d'une catégorie sans produit en vente (id manquant, saison pas commencée).
V.ROBUX_HEAD = "R$  Boutique Robux"
V.SOON_TITLE = "Bientôt disponible"
V.SOON_DESC = "De nouveaux produits arrivent dans cette catégorie."

-- Ligne de liste d'une offre (catégorie de la boutique).
function V.listRow(o, info, ownedLabel)
	local title = (type(info) == "table" and type(info.title) == "string") and info.title or tostring(o.key)
	local desc = (type(info) == "table" and type(info.def) == "string") and info.def or ""
	return { title = title, desc = desc, btn = o.owned and (ownedLabel or "✅ Possédé") or priceText(o.price), owned = o.owned == true }
end

-- Bouton principal d'une fiche.
function V.buyLabel(c)
	if c.owned then
		return "✅ Possédé"
	end
	return "Acheter · " .. priceText(c.price)
end

-- Notes d'une fiche (dans l'ordre d'affichage). c = Shop.card(...).
function V.cardNotes(c)
	local out = {}
	out[#out + 1] = "📋 " .. tostring(c.detail or "")
	if type(c.odds) == "string" and c.odds ~= "" then
		out[#out + 1] = "📦 Tu reçois :\n" .. c.odds
	end
	out[#out + 1] = "✅ Contenu : " .. tostring(c.chance or "")
	out[#out + 1] = "🚫 Ce que l'achat ne fait pas : " .. tostring(c.notDo or "") .. "."
	out[#out + 1] = "🔁 " .. (c.limit == "aucune limite" and "Achat répétable." or ("Limite : " .. tostring(c.limit) .. ".")) .. " Prix : " .. priceText(c.price) .. ", confirmé par Roblox avant tout paiement."
	if type(c.seeAlso) == "table" and #c.seeAlso > 0 then
		out[#out + 1] = "👀 Voir aussi : " .. table.concat(c.seeAlso, ", ")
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
	m.header = "🥚 " .. tostring(c.title) .. " · " .. priceText(c.price) .. " · Œuf GARANTI : tu choisis la créature, tu reçois exactement celle-là."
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
			m.cards[#m.cards + 1] = { sp = sp, emoji = card.emoji, tier = card.tier, title = card.name .. " · " .. card.tierName, desc = E.statsText(card), picked = pick == sp, btn = pick == sp and "✅ Choisie" or "Choisir" }
		end
	end
	if pick then
		m.confirm = { label = "Confirmer · " .. priceText(c.price), receive = "✅ " .. E.receiveText(Config, pick), desc = priceText(c.price) .. ", confirmé ensuite par Roblox.", key = c.key, mode = mode, speciesIdx = pick }
	else
		m.hint = "👆 Touche « Choisir » sur une créature pour voir exactement ce que tu reçois."
	end
	m.notes[#m.notes + 1] = "📋 Taille Normale, sans mutation, niveau 1 : la force en combat vient du niveau gagné en jouant."
	m.notes[#m.notes + 1] = "🚫 Ce que l'achat ne fait pas : " .. tostring(c.notDo or "") .. "."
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

return V
