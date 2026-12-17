-- ModuleScript : ReplicatedStorage/UiStyle (graphismes 6 : style d'interface commun). Données et calculs PURS, sans service Roblox ni Color3 :
-- rayons des coins, ombre légère, polices, tailles de texte, espacements, palette (triplets RGB 0-255) et couples texte / fond dont le contraste WCAG
-- doit rester >= 4,5:1 (vérifié par les tests). Les panneaux (boutique, calendrier, bestiaire, bonus, kiosque, menu : tous dans le même cadre de
-- Client.client.lua) lisent ces constantes ; leur logique et leurs remotes ne changent pas. Icônes : une seule famille, celle du lot 27 (Config.ICONS).
-- Style : compatible lupa (affectations composées et saut de boucle évités), gardes de type avant comparaison.
local UiStyle = {}

-- Coins arrondis (px).
UiStyle.RADIUS = { panel = 18, card = 14, button = 10, icon = 12, chip = 8, pill = 26 }

-- Ombre légère portée sous les cartes et le cadre des panneaux : bandes décalées (bas et droite), noires, très transparentes.
UiStyle.SHADOW = { offset = 4, transparency = 0.72, color = { 0, 0, 0 } }

-- Polices (noms d'Enum.Font) : titres, texte courant, descriptions.
UiStyle.FONTS = { title = "GothamBlack", body = "GothamBold", desc = "Gotham" }

-- Tailles de texte (px), du plus grand au plus petit.
UiStyle.TEXT = { title = 22, heading = 18, tab = 14, rowTitle = 15, button = 14, body = 13, desc = 12, small = 11 }

-- Espacements (px).
UiStyle.SPACING = { xs = 4, sm = 6, md = 10, lg = 16 }

-- Bordures.
UiStyle.STROKE = { panel = 2, button = 2, glossy = 3 }

-- Palette commune (RGB 0-255). Refonte des menus v4 (retour Studio du 2026-12-16) : fond sombre PROFOND (bleu nuit) au lieu du vert, cartes plus
-- claires que le fond (card, cardHi), liseré doux (line) ; chaque catégorie de menu a sa couleur d'accent (UiStyle.ACCENT). Mêmes clés qu'avant.
UiStyle.COLORS = {
	bg = { 14, 17, 34 },
	panel = { 32, 38, 70 },
	pill = { 9, 11, 24 },
	card = { 26, 31, 60 },
	cardHi = { 42, 50, 92 },
	line = { 78, 90, 140 },
	yellow = { 255, 205, 72 },
	text = { 242, 244, 255 },
	muted = { 168, 178, 214 },
	red = { 255, 107, 107 },
	green = { 96, 226, 140 },
	dis = { 58, 63, 88 },
	dark = { 26, 20, 6 },
	disText = { 200, 204, 224 },
}

-- Couples (texte, fond) réellement utilisés par les panneaux : contraste >= MIN_CONTRAST exigé.
UiStyle.MIN_CONTRAST = 4.5
UiStyle.PAIRS = {
	{ "text", "bg" }, { "text", "panel" }, { "text", "pill" }, { "text", "dis" }, { "text", "card" }, { "text", "cardHi" },
	{ "muted", "bg" }, { "muted", "panel" }, { "muted", "pill" }, { "muted", "card" }, { "muted", "cardHi" },
	{ "yellow", "bg" }, { "yellow", "panel" }, { "yellow", "pill" }, { "yellow", "card" },
	{ "green", "bg" }, { "green", "panel" }, { "green", "pill" }, { "green", "card" },
	{ "dark", "yellow" }, { "dark", "green" }, { "dark", "red" },
	{ "disText", "dis" },
}

local function isRgb(c)
	return type(c) == "table" and type(c[1]) == "number" and type(c[2]) == "number" and type(c[3]) == "number"
end

-- Luminance relative WCAG d'un triplet RGB 0-255.
function UiStyle.luminance(c)
	if not isRgb(c) then
		return 0
	end
	local function lin(v)
		local x = math.min(255, math.max(0, v)) / 255
		if x <= 0.03928 then
			return x / 12.92
		end
		return ((x + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * lin(c[1]) + 0.7152 * lin(c[2]) + 0.0722 * lin(c[3])
end

-- Rapport de contraste WCAG (1 à 21) entre deux triplets.
function UiStyle.contrast(a, b)
	local la, lb = UiStyle.luminance(a), UiStyle.luminance(b)
	return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05)
end

-- Couples sous le seuil : liste { fg, bg, ratio } (vide = conforme).
function UiStyle.failingPairs()
	local bad = {}
	for _, p in ipairs(UiStyle.PAIRS) do
		local fg, bg = UiStyle.COLORS[p[1]], UiStyle.COLORS[p[2]]
		local r = (isRgb(fg) and isRgb(bg)) and UiStyle.contrast(fg, bg) or 0
		if r < UiStyle.MIN_CONTRAST then
			bad[#bad + 1] = { p[1], p[2], r }
		end
	end
	return bad
end

-- Palette convertie (Color3 injecté : Color3.fromRGB). Retourne { nom = Color3 }.
function UiStyle.palette(Color3)
	local out = {}
	for k, c in pairs(UiStyle.COLORS) do
		out[k] = Color3.fromRGB(c[1], c[2], c[3])
	end
	return out
end

-- Police d'un rôle (Enum injecté) : Enum.Font[nom], repli GothamBold.
function UiStyle.font(Enum, role)
	local name = UiStyle.FONTS[role] or UiStyle.FONTS.body
	local ok, f = pcall(function()
		return Enum.Font[name]
	end)
	if ok and f then
		return f
	end
	return Enum.Font.GothamBold
end

-- Famille d'icônes unique : une clé n'est acceptée que si elle appartient à Config.ICONS (lot 27). Retourne la clé ou nil (l'appelant garde son emoji).
function UiStyle.icon(Config, key)
	if type(key) == "string" and type(Config) == "table" and type(Config.ICONS) == "table" and Config.ICONS[key] ~= nil then
		return key
	end
	return nil
end

-- Description de l'ombre d'un cadre (bandes à poser comme enfants, hors de la surface du cadre) : liste { position = {sx, ox, sy, oy}, size = {sx, ox, sy, oy} }.
-- kind = "panel" (bas et droite) ou "card" (bas seulement : la liste verticale laisse SPACING.sm entre deux cartes).
function UiStyle.shadowStrips(kind)
	local o = UiStyle.SHADOW.offset
	local strips = { { position = { 0, o, 1, 0 }, size = { 1, -o, 0, o } } }
	if kind == "panel" then
		strips[2] = { position = { 1, 0, 0, o }, size = { 0, o, 1, 0 } }
	end
	return strips
end

-- Polish UI : texte ajusté à sa boîte (TextScaled borné). Un TextScaled seul grossit sans limite dans une grande boîte et rapetisse jusqu'à
-- l'illisible dans une petite : on borne toujours entre MIN et la taille voulue. Instance injectée (Instance.new) : le module reste sans service.
UiStyle.FIT_MIN = 9
function UiStyle.fit(Instance, label, maxSize, minSize)
	if label == nil or type(Instance) ~= "table" and type(Instance) ~= "userdata" then
		return label
	end
	local maxS = (type(maxSize) == "number" and maxSize > 0) and maxSize or UiStyle.TEXT.body
	local minS = (type(minSize) == "number" and minSize > 0) and math.min(minSize, maxS) or math.min(UiStyle.FIT_MIN, maxS)
	label.TextScaled = true
	local c = label:FindFirstChildOfClass("UITextSizeConstraint")
	if c == nil then
		c = Instance.new("UITextSizeConstraint")
		c.Parent = label
	end
	c.MaxTextSize = math.floor(maxS)
	c.MinTextSize = math.floor(minS)
	return label
end

-- Polish UI : une seule fenêtre modale à la fois. Chaque fenêtre (menu principal, protections, échanges, évolution, arène, Mère Poule) annonce son
-- ouverture par un attribut LOCAL du joueur (jamais répliqué au serveur) ; les autres se ferment en le voyant changer. Aucun module ne connaît les autres.
UiStyle.MODAL_ATTR = "UiModal"
function UiStyle.claimModal(player, name)
	if player == nil or type(name) ~= "string" or name == "" then
		return false
	end
	local ok = pcall(function()
		player:SetAttribute(UiStyle.MODAL_ATTR, name)
	end)
	return ok
end
-- La fenêtre `name` se ferme (onOther(nouveauNom)) dès qu'une AUTRE fenêtre s'ouvre. Retourne la connexion (ou nil).
function UiStyle.watchModal(player, name, onOther)
	if player == nil or type(name) ~= "string" or type(onOther) ~= "function" then
		return nil
	end
	local ok, conn = pcall(function()
		return player:GetAttributeChangedSignal(UiStyle.MODAL_ATTR):Connect(function()
			local v = player:GetAttribute(UiStyle.MODAL_ATTR)
			if type(v) == "string" and v ~= name then
				pcall(onOther, v)
			end
		end)
	end)
	return ok and conn or nil
end
-- Refonte v3 : la fenêtre `name` se ferme : l'attribut est remis à "" s'il la désignait encore (les étiquettes 3D réapparaissent, voir Client).
function UiStyle.releaseModal(player, name)
	if player == nil or type(name) ~= "string" then
		return false
	end
	local ok = pcall(function()
		if player:GetAttribute(UiStyle.MODAL_ATTR) == name then
			player:SetAttribute(UiStyle.MODAL_ATTR, "")
		end
	end)
	return ok
end
-- Fenêtres qui annoncent aussi leur fermeture (releaseModal) : tant que l'une d'elles est ouverte, les étiquettes 3D sont masquées.
UiStyle.RELEASING = { panel = true, protections = true }

---------------------------------------------------------------- Refonte v3 (audit/REFONTE_V3_REFERENCES.md) : règles chiffrées, PURES et testées
-- Plafonds de texte (px) : aucun texte d'interface au-dessus de TEXT_MAX ; titres de fenêtre <= TITLE_MAX ; plancher de lecture TEXT_MIN.
UiStyle.TEXT_MAX, UiStyle.TITLE_MAX, UiStyle.TEXT_MIN = 32, 28, 12
UiStyle.CLOSE = 44 -- croix de fermeture : zone d'appui 44 x 44 px
UiStyle.TARGET = 44 -- plus petite cible tactile
UiStyle.MARGIN = 16 -- marge interne commune des panneaux

-- Taille de texte bornée : [TEXT_MIN, max] (max par défaut TEXT_MAX). Entrée invalide : TEXT_MIN.
function UiStyle.capSize(size, max)
	local hi = (type(max) == "number" and max > 0) and math.min(max, UiStyle.TEXT_MAX) or UiStyle.TEXT_MAX
	if type(size) ~= "number" or size ~= size then
		return UiStyle.TEXT_MIN
	end
	return math.max(math.min(UiStyle.TEXT_MIN, hi), math.min(hi, math.floor(size)))
end

-- Texte coupé à n caractères UTF-8 (« … » compris). Sert aux titres de missions (<= 24) et de fenêtres.
function UiStyle.clip(s, n)
	if type(s) ~= "string" then
		return ""
	end
	local max = (type(n) == "number" and n >= 2) and math.floor(n) or 24
	local chars = {}
	for ch in string.gmatch(s, "[\1-\127\194-\244][\128-\191]*") do
		chars[#chars + 1] = ch
	end
	if #chars <= max then
		return s
	end
	local out = {}
	for i = 1, max - 1 do
		out[i] = chars[i]
	end
	return (string.gsub(table.concat(out), "%s+$", "")) .. "…"
end
-- Nombre de caractères UTF-8 d'un texte.
function UiStyle.len(s)
	if type(s) ~= "string" then
		return 0
	end
	local n = 0
	for _ in string.gmatch(s, "[\1-\127\194-\244][\128-\191]*") do
		n = n + 1
	end
	return n
end

-- Fenêtre modale : <= 70 % x 80 % de l'écran sur bureau, <= 92 % x 88 % sur téléphone (touch). Vrai si (w, h) tient dans (vw, vh).
UiStyle.MODAL = { desk = { 0.7, 0.8 }, phone = { 0.92, 0.88 } }
function UiStyle.modalMax(vw, vh, touch)
	local f = touch and UiStyle.MODAL.phone or UiStyle.MODAL.desk
	return math.floor(vw * f[1]), math.floor(vh * f[2])
end
function UiStyle.modalFits(w, h, vw, vh, touch)
	if type(w) ~= "number" or type(h) ~= "number" or type(vw) ~= "number" or type(vh) ~= "number" then
		return false
	end
	local mw, mh = UiStyle.modalMax(vw, vh, touch)
	return w <= mw + 1e-6 and h <= mh + 1e-6
end

-- Bandeau de zone : <= 6 % de la hauteur (64 px max), <= 40 % de la largeur, 2,0 s (0,25 + 1,5 + 0,25), une fois par zone et par session,
-- jamais pendant une cinématique, un tutoriel, un autre bandeau ou une fenêtre ouverte. Texte du titre seul (pas de sous-titre).
UiStyle.BANNER = { hFrac = 0.06, hMax = 64, hMin = 28, wFrac = 0.4, wMax = 420, fadeIn = 0.25, hold = 1.5, fadeOut = 0.25, top = 8 }
function UiStyle.bannerDuration()
	local B = UiStyle.BANNER
	return B.fadeIn + B.hold + B.fadeOut
end
-- Rectangle { w, h, text } du bandeau (px réels) pour un écran vw x vh. text = taille du titre (<= TITLE_MAX et <= 60 % de la hauteur du bandeau).
function UiStyle.bannerRect(vw, vh)
	local B = UiStyle.BANNER
	local w = (type(vw) == "number" and vw > 0) and vw or 900
	local hh = (type(vh) == "number" and vh > 0) and vh or 520
	local h = math.floor(math.min(B.hMax, hh * B.hFrac))
	local width = math.floor(math.min(B.wMax, w * B.wFrac))
	local txt = math.max(10, math.min(UiStyle.TITLE_MAX, math.floor(h * 0.6)))
	return { w = width, h = h, text = txt }
end
-- Mémoire de session (une table vide au départ). Retourne (afficher ?, raison). ctx = { cine, tutorial, banner, modal } (booléens).
-- Une zone vue pendant une cinématique compte comme présentée (la cinématique montre déjà son nom) : elle ne revient pas ensuite.
function UiStyle.bannerShould(seen, zone, ctx)
	if type(seen) ~= "table" or zone == nil then
		return false, "invalid"
	end
	if seen[zone] then
		return false, "seen"
	end
	ctx = type(ctx) == "table" and ctx or {}
	if ctx.cine then
		seen[zone] = true
		return false, "cine"
	end
	if ctx.tutorial then
		return false, "tutorial"
	end
	if ctx.banner then
		return false, "banner"
	end
	if ctx.modal then
		return false, "modal"
	end
	seen[zone] = true
	return true, nil
end

-- Notifications : UNE visible à la fois, file d'attente de 3 au plus, messages identiques fusionnés (« (x3) », ou « +N » additionnés),
-- 2,5 s (3,5 s avec action), priorité alerte (3) > rare (2) > info (1) ; une info qui attend plus de 5 s expire.
UiStyle.TOAST = { visible = 1, queue = 3, seconds = 2.5, actionSeconds = 3.5, infoTtl = 5, wFrac = 0.35, wPhone = 0.6, hMax = 56 }
function UiStyle.toastQueue()
	return { list = {} }
end
local function plusParts(msg)
	local n, rest = string.match(msg, "^%+(%d+)%s+(.+)$")
	if n then
		return tonumber(n), rest
	end
	return nil, nil
end
-- Texte affiché d'une entrée (fusion comprise).
function UiStyle.toastText(e)
	if type(e) ~= "table" then
		return ""
	end
	if e.sum then
		return "+" .. tostring(e.sum) .. " " .. tostring(e.rest)
	end
	if (e.count or 1) > 1 then
		return tostring(e.msg) .. " (x" .. tostring(e.count) .. ")"
	end
	return tostring(e.msg)
end
-- Ajoute un message. prio : 1 info, 2 rare, 3 alerte. Retourne "merged" | "queued" | "dropped".
function UiStyle.toastPush(q, msg, now, prio, extra)
	if type(q) ~= "table" or type(q.list) ~= "table" or type(msg) ~= "string" or msg == "" then
		return "dropped"
	end
	local p = (type(prio) == "number" and prio >= 1 and prio <= 3) and math.floor(prio) or 1
	local t = type(now) == "number" and now or 0
	local n, rest = plusParts(msg)
	for _, e in ipairs(q.list) do
		if e.msg == msg or (n and e.rest == rest and e.sum) then
			if n and e.sum then
				e.sum = e.sum + n
			else
				e.count = (e.count or 1) + 1
			end
			e.prio = math.max(e.prio, p)
			return "merged"
		end
	end
	local entry = { msg = msg, prio = p, at = t, count = 1, extra = extra, sum = n, rest = rest }
	if #q.list >= UiStyle.TOAST.queue then
		-- file pleine : la plus ancienne des moins prioritaires cède sa place, sauf si le nouveau message est encore moins prioritaire
		local worst, wi = nil, nil
		for i, e in ipairs(q.list) do
			if worst == nil or e.prio < worst.prio then
				worst, wi = e, i
			end
		end
		if worst == nil or worst.prio > p then
			return "dropped"
		end
		table.remove(q.list, wi)
	end
	q.list[#q.list + 1] = entry
	return "queued"
end
-- Prochain message à afficher (retiré de la file) : priorité la plus haute, puis le plus ancien ; les infos trop anciennes sont jetées. nil si vide.
function UiStyle.toastNext(q, now)
	if type(q) ~= "table" or type(q.list) ~= "table" then
		return nil
	end
	local t = type(now) == "number" and now or 0
	local keep = {}
	for _, e in ipairs(q.list) do
		if not (e.prio <= 1 and t - e.at > UiStyle.TOAST.infoTtl) then
			keep[#keep + 1] = e
		end
	end
	q.list = keep
	local best, bi = nil, nil
	for i, e in ipairs(keep) do
		if best == nil or e.prio > best.prio then
			best, bi = e, i
		end
	end
	if bi then
		table.remove(q.list, bi)
	end
	return best
end

-- Rail du menu principal : 6 boutons visibles au plus (icône + 1 mot <= 10 caractères), le reste dans « Plus ».
UiStyle.RAIL_MAX, UiStyle.RAIL_WORD = 6, 10
-- Retour Studio : icônes en IMAGE (iconKey, Config.ICONS) ; `icon` = repli texte sûr (plus aucun emoji : ils s'affichaient en « ▯ »).
UiStyle.RAIL = {
	{ key = "shop", icon = "", word = "Boutique", iconKey = "r_coffre" },
	{ key = "robux", icon = "R$", word = "Robux" },
	{ key = "dex", icon = "", word = "Pets", iconKey = "PetChien_v2" },
	{ key = "quests", icon = "", word = "Missions", iconKey = "r_parchemin_xp" },
	{ key = "combat", icon = "", word = "Combat", iconKey = "ui_epee" },
	{ key = "more", icon = "", word = "Plus", iconKey = "ui_etoile" },
}
-- Entrées rangées dans « Plus » (jamais sur le rail).
-- Retour Studio (calendrier visuel) : tuile « Calendrier » qui ouvre directement Bonus > Calendrier (panel / tab), avec sa propre pastille « récompense à prendre ».
UiStyle.MORE_HUB = {
	{ key = "bonus", icon = "", word = "Bonus", iconKey = "r_cadeau" },
	{ key = "cal", icon = "", word = "Calendrier", iconKey = "r_calendrier", panel = "bonus", tab = "cal" },
	{ key = "top", icon = "", word = "Top", iconKey = "ui_trophee" },
}
-- Vrai si un rail respecte la règle (<= RAIL_MAX, mots <= RAIL_WORD caractères, sans espace, clés uniques, « more » présent).
function UiStyle.railOk(rail)
	if type(rail) ~= "table" or #rail == 0 or #rail > UiStyle.RAIL_MAX then
		return false
	end
	local seen, more = {}, false
	for _, r in ipairs(rail) do
		if type(r.key) ~= "string" or seen[r.key] or type(r.word) ~= "string" or UiStyle.len(r.word) > UiStyle.RAIL_WORD or string.find(r.word, " ", 1, true) then
			return false
		end
		seen[r.key] = true
		if r.key == "more" then
			more = true
		end
	end
	return more
end

---------------------------------------------------------------- Retour Studio (refonte v3) : glyphes sûrs seulement
-- Les polices Roblox (Gotham) ne connaissent pas beaucoup d'emojis et de symboles (🪙, 🧰, 🗝, ⚔️, ✦, runes...) : ils s'affichaient en carré vide « ▯ ».
-- Règle : un texte d'interface ne contient que des lettres (latin, accents français), chiffres, ponctuation et ✓ ✕ › ‹. UiStyle.safeText convertit
-- quelques symboles utiles (flèches -> › ‹, ✅ -> ✓, ①..③ -> 1..3, runes -> lettres) et RETIRE le reste ; UiStyle.guardGlyphs l'applique à
-- toutes les étiquettes et boutons d'un arbre (PlayerGui, workspace), à la création et à chaque changement de texte (les TextBox ne sont pas touchées).
UiStyle.SAFE_EXTRA = { 0x2039, 0x203A, 0x2713, 0x2715, 0x20AC, 0x2009, 0x202F } -- ‹ › ✓ ✕ € espaces fines
UiStyle.GLYPH_MAP = {
	[0x2192] = "›", [0x27A1] = "›", [0x25B6] = "›", [0x25B8] = "›", [0x25BA] = "›", [0x23E9] = "»", [0x23ED] = "»",
	[0x2190] = "‹", [0x25C0] = "‹", [0x21A9] = "‹", [0x2B05] = "‹",
	[0x2705] = "✓", [0x2714] = "✓", [0x2611] = "✓",
	[0x274C] = "X", [0x2716] = "X", [0x2715] = "X", -- ✕ vu en « ▯ » dans Studio (bouton de fermeture) : remplacé par X
	[0x2605] = "*", [0x2606] = "*",
	[0x2460] = "1", [0x2461] = "2", [0x2462] = "3", [0x2463] = "4", [0x2464] = "5",
	[0x25CF] = "•", [0x25B2] = "", [0x25BC] = "", -- retours Studio n° 4 : « ▲ / ▼ » ne deviennent plus « + / - » (« -12 + ») : retirés (le texte voisin le dit)
		 [0x2212] = "-", [0x221E] = "max", [0x1D49] = "e", [0x2795] = "+",
	[0x16A0] = "F", [0x16A2] = "U", [0x16A6] = "T", [0x16A8] = "A", [0x16B1] = "R", [0x16B2] = "K", [0x16B7] = "G", [0x16B9] = "W",
	[0x16C1] = "I", [0x16C3] = "J", [0x16C7] = "E", [0x16C9] = "Z",
}
local SAFE_SET = {}
for _, cp in ipairs(UiStyle.SAFE_EXTRA) do
	SAFE_SET[cp] = true
end
-- Vrai si le point de code s'affiche avec les polices du jeu.
function UiStyle.glyphSafe(cp)
	if type(cp) ~= "number" then
		return false
	end
	if cp < 0x80 then
		return true -- ASCII (lettres, chiffres, ponctuation, retours à la ligne)
	end
	if cp >= 0xA0 and cp <= 0x17F then
		return true -- Latin-1 et Latin étendu A : é è à ç œ « » · ° × ...
	end
	if cp >= 0x2010 and cp <= 0x2027 then
		return true -- tirets, apostrophes et guillemets typographiques, puce, points de suspension
	end
	return SAFE_SET[cp] == true
end
-- Premier glyphe interdit d'un texte (chaîne UTF-8) ou nil si tout est sûr. Texte invalide : « ? ».
function UiStyle.badGlyph(s)
	if type(s) ~= "string" or not string.find(s, "[\128-\255]") then
		return nil
	end
	local bad = nil
	local ok = pcall(function()
		for _, cp in utf8.codes(s) do
			if bad == nil and not UiStyle.glyphSafe(cp) then
				bad = utf8.char(cp)
			end
		end
	end)
	if not ok then
		return "?"
	end
	return bad
end
-- Retours Studio n° 4 (« émoticônes ») : un emoji de MONNAIE collé à un nombre devient un MOT, au lieu de disparaître en laissant un nombre nu
-- (« 📜 +2 · 🪶 +3 · ⚔️ +1 » s'affichait « +2 · +3 · +1 ») : « 🪙 500 » et « 500 🪙 » -> « 500 pièces », « 🪶 +3 » -> « +3 plumes », « 📜 +2 » ->
-- « +2 parchemins », « ⚔️ +1 » -> « +1 jetons » (⚔ seulement avec un signe « + » : ailleurs il précède un nom). Si un mot suit déjà le nombre
-- (« 🪙 5 min de revenus », « ⚔️ 3 jeton(s) »), l'emoji est seulement retiré. Le reste du texte est inchangé.
UiStyle.UNIT_WORDS = { [0x1FA99] = { word = "pièces", suffix = true }, [0x1FAB6] = { word = "plumes" }, [0x1F4DC] = { word = "parchemins" }, [0x2694] = { word = "jetons", plusOnly = true } }
local function isLetterCp(cp)
	return type(cp) == "number" and ((cp >= 65 and cp <= 90) or (cp >= 97 and cp <= 122) or (cp >= 0xC0 and cp <= 0x17F and cp ~= 0xD7 and cp ~= 0xF7))
end
function UiStyle.unitWords(s)
	if type(s) ~= "string" or not string.find(s, "[\226\240]") then
		return s
	end
	local cps = {}
	local ok = pcall(function()
		for _, cp in utf8.codes(s) do
			cps[#cps + 1] = cp
		end
	end)
	if not ok then
		return s
	end
	local any = false
	for _, cp in ipairs(cps) do
		if UiStyle.UNIT_WORDS[cp] then
			any = true
		end
	end
	if not any then
		return s
	end
	local out = {}
	local i, n = 1, #cps
	while i <= n do
		local cp = cps[i]
		local u = UiStyle.UNIT_WORDS[cp]
		if not u then
			out[#out + 1] = utf8.char(cp)
			i = i + 1
		else
			local j = i + 1
			while j <= n and (cps[j] == 0xFE0F or cps[j] == 0x200D) do
				j = j + 1
			end
			local k = j
			while k <= n and cps[k] == 32 do
				k = k + 1
			end
			local numStart, sign = k, false
			if k <= n and (cps[k] == 43 or cps[k] == 45) then
				sign = cps[k] == 43
				k = k + 1
			end
			local digits = k
			while k <= n and ((cps[k] >= 48 and cps[k] <= 57) or ((cps[k] == 46 or cps[k] == 44) and k > digits and k < n and cps[k + 1] >= 48 and cps[k + 1] <= 57)) do
				k = k + 1
			end
			local hasNum = k > digits
			while hasNum and k <= n and ((cps[k] >= 65 and cps[k] <= 90) or cps[k] == 97) and k - digits <= 12 do -- suffixes de Config.fmt : K, M, B, T, Qa...
				k = k + 1
			end
			local m = k
			while m <= n and cps[m] == 32 do
				m = m + 1
			end
			local wordFollows = m <= n and isLetterCp(cps[m])
			if hasNum and not wordFollows and (sign or not u.plusOnly) then
				for x = numStart, k - 1 do
					out[#out + 1] = utf8.char(cps[x])
				end
				out[#out + 1] = " " .. u.word
				i = k
			else
				-- emoji seul : forme suffixe (« 500 🪙 » -> « 500 pièces ») si un nombre le précède
				local prev = table.concat(out)
				if u.suffix and string.find(prev, "%d[%a]*%s*$") then
					out = { (string.gsub(prev, "%s*$", "")) .. " " .. u.word }
				end
				i = j
				local tail = out[#out]
				if tail == nil or string.find(tail, "%s$") then
					while i <= n and cps[i] == 32 do -- emoji retiré en début de texte ou après une espace : pas d'espace double
						i = i + 1
					end
				end
			end
		end
	end
	return (string.gsub(table.concat(out), "  +", " "))
end

-- Texte affichable : symboles utiles convertis (GLYPH_MAP), glyphes inconnus retirés, espaces en trop resserrés. Texte déjà sûr : rendu tel quel.
function UiStyle.safeText(s)
	if type(s) ~= "string" or not string.find(s, "[\128-\255]") then
		return s
	end
	s = UiStyle.unitWords(s)
	local work = UiStyle.badGlyph(s) ~= nil
	if not work then
		pcall(function()
			for _, cp in utf8.codes(s) do
				if UiStyle.GLYPH_MAP[cp] then
					work = true -- glyphe « sûr » mais remplacé quand même (✕ vu en « ▯ » dans Studio)
				end
			end
		end)
	end
	if not work then
		return s
	end
	local out = {}
	local ok = pcall(function()
		for _, cp in utf8.codes(s) do
			local m = UiStyle.GLYPH_MAP[cp]
			if m then
				out[#out + 1] = m
			elseif UiStyle.glyphSafe(cp) then
				out[#out + 1] = utf8.char(cp)
			end
		end
	end)
	local r
	if ok then
		r = table.concat(out)
	else
		r = (string.gsub(s, "[\128-\255]", "")) -- UTF-8 invalide : on ne garde que l'ASCII
	end
	r = string.gsub(r, "[ \t]+\n", "\n")
	r = string.gsub(r, "\n[ \t]+", "\n")
	r = string.gsub(r, "  +", " ")
	r = string.gsub(r, "^%s+", "")
	r = string.gsub(r, "%s+$", "")
	r = string.gsub(r, "%( ", "(")
	return r
end
-- Applique safeText à toutes les TextLabel / TextButton d'un arbre (existantes, ajoutées plus tard, et à chaque changement de texte).
-- Coût : un test de ClassName par objet ajouté ; une connexion par étiquette, libérée avec elle (Destroy). Retourne le nombre d'étiquettes corrigées au départ.
function UiStyle.guardGlyphs(root)
	local fixed = 0
	local function fix(o)
		local c = o.ClassName
		if c ~= "TextLabel" and c ~= "TextButton" then
			return
		end
		local t = o.Text
		if type(t) == "string" then
			local s = UiStyle.safeText(t)
			if s ~= t then
				o.Text = s
				fixed = fixed + 1
			end
		end
		pcall(function()
			o:GetPropertyChangedSignal("Text"):Connect(function()
				local t2 = o.Text
				local s2 = UiStyle.safeText(t2)
				if type(t2) == "string" and s2 ~= t2 then
					o.Text = s2
				end
			end)
		end)
	end
	pcall(function()
		for _, d in ipairs(root:GetDescendants()) do
			pcall(fix, d)
		end
		root.DescendantAdded:Connect(function(d)
			pcall(fix, d)
		end)
	end)
	return fixed
end

---------------------------------------------------------------- UI adaptative (mission « UI adaptative ») : PUR, entrées UserInputService passées en argument
-- Classe d'appareil : "phone" (tactile sans clavier, plus petit côté < 500 px), "tablet" (tactile, plus grand), "console" (manette seule), "desktop".
UiStyle.DEVICE = { phoneMinDim = 500 }
local function posNum(v, def)
	if type(v) == "number" and v == v and v > 0 and v < 1e6 then
		return v
	end
	return def
end
function UiStyle.deviceClass(touch, keyboard, gamepad, vw, vh)
	local minDim = math.min(posNum(vw, 900), posNum(vh, 520))
	if touch == true and keyboard ~= true then
		return (minDim < UiStyle.DEVICE.phoneMinDim) and "phone" or "tablet"
	end
	if gamepad == true and keyboard ~= true and touch ~= true then
		return "console"
	end
	return "desktop"
end
-- Facteur d'échelle CENTRAL de l'interface fixe : min(vw / 900, vh / 520) borné par classe. Plancher 0,85 partout : le bouton du rail (52 px de conception)
-- reste >= 44 px réels. Téléphone plafonné à 0,9 (le HUD ne grossit jamais sur un grand téléphone), tablette à 1,0, bureau à 1,25, console (télé, vue de loin)
-- de 1,0 à 1,3 avec une marge de 24 px (zone sûre des téléviseurs). Plus gros texte du HUD : HUD_TEXT px de conception -> <= 22 px réels
-- sur téléphone (0,9 x 24), <= 32 px ailleurs (1,3 x 24).
UiStyle.HUD_TEXT = 24 -- plus grande TextSize du HUD mis à l'échelle (valeur de l'écusson de pièces)
UiStyle.SCALE = {
	ref = { 900, 520 },
	phone = { min = 0.85, max = 0.9, edge = 8, gap = 10 },
	tablet = { min = 0.85, max = 1.0, edge = 10, gap = 10 },
	desktop = { min = 0.85, max = 1.25, edge = 8, gap = 4 },
	console = { min = 1.0, max = 1.3, edge = 24, gap = 6 }, -- 1,3 x 24 px (plus gros texte du HUD) = 31 px <= 32
}
function UiStyle.uiScale(vw, vh, cls)
	local p = UiStyle.SCALE[cls] or UiStyle.SCALE.desktop
	local s = math.min(posNum(vw, 900) / UiStyle.SCALE.ref[1], posNum(vh, 520) / UiStyle.SCALE.ref[2])
	return math.max(p.min, math.min(p.max, s))
end
-- Coins réservés aux commandes tactiles de Roblox (px réels, largeur x hauteur) : joystick en bas à gauche, saut en bas à droite (plus grand sur tablette).
UiStyle.TOUCH_RESERVE = { phone = { joy = { 150, 150 }, jump = { 150, 150 } }, tablet = { joy = { 180, 180 }, jump = { 180, 220 } } }
-- UI adaptative 2 : position RÉELLE des commandes tactiles de Roblox (PlayerGui.TouchGui.TouchControlFrame : ThumbstickFrame, JumpButton), mesurée
-- par le client et passée ici en px relatifs au cadre { fw, fh, stick = {x, y, w, h}, dynamic = vrai si joystick dynamique, jump = {x, y, w, h} }.
-- Coin réservé = distance du bord bas et du bord gauche (joystick) ou droit (saut) + marge de 12 px, plancher 72 px. Repli sûr sur l'estimation
-- (TOUCH_RESERVE) : mesure absente, invalide (NaN, hors du cadre), trop grande (> 45 % de la largeur ou > 60 % de la hauteur) ou joystick DYNAMIQUE
-- (son cadre couvre toute la moitié gauche de l'écran : on garde le coin estimé où il se dessine au repos).
UiStyle.TOUCH_MEASURE = { margin = 12, minSide = 72, maxW = 0.45, maxH = 0.6, tol = 2 }
local function measuredCorner(r, fw, fh, right)
	local M = UiStyle.TOUCH_MEASURE
	if type(r) ~= "table" then
		return nil
	end
	for _, k in ipairs({ "x", "y", "w", "h" }) do
		local v = r[k]
		if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
			return nil
		end
	end
	if r.w <= 0 or r.h <= 0 or r.x < -M.tol or r.y < -M.tol or r.x + r.w > fw + M.tol or r.y + r.h > fh + M.tol then
		return nil
	end
	local w = (right and (fw - r.x) or (r.x + r.w)) + M.margin
	local h = (fh - r.y) + M.margin
	if w > M.maxW * fw or h > M.maxH * fh then
		return nil
	end
	return { math.ceil(math.max(M.minSide, w)), math.ceil(math.max(M.minSide, h)) }
end
-- Retourne { joy = {w, h}, jump = {w, h}, source = { joy = "measured" | "estimate", jump = ... } } (px réels), ou nil pour un appareil sans tactile.
function UiStyle.touchReserve(cls, m)
	local est = UiStyle.TOUCH_RESERVE[cls]
	if not est then
		return nil
	end
	local out = { joy = est.joy, jump = est.jump, source = { joy = "estimate", jump = "estimate" } }
	if type(m) == "table" and posNum(m.fw, nil) and posNum(m.fh, nil) then
		if m.dynamic ~= true then
			local j = measuredCorner(m.stick, m.fw, m.fh, false)
			if j then
				out.joy, out.source.joy = j, "measured"
			end
		end
		local k = measuredCorner(m.jump, m.fw, m.fh, true)
		if k then
			out.jump, out.source.jump = k, "measured"
		end
	end
	return out
end
-- Profil complet lu par Layout.rects : { class, touch, scale, edge, gap, joy, jump }. `measured` (facultatif) : mesure des commandes tactiles (touchReserve).
function UiStyle.deviceProfile(cls, vw, vh, measured)
	local c = UiStyle.SCALE[cls] and cls or "desktop"
	local p = UiStyle.SCALE[c]
	local res = UiStyle.touchReserve(c, measured)
	return { class = c, touch = res ~= nil, scale = UiStyle.uiScale(vw, vh, c), edge = p.edge, gap = p.gap, joy = res and res.joy or nil, jump = res and res.jump or nil, reserveSource = res and res.source or nil }
end

-- Sobriété au départ : le rail se dévoile avec l'avancement (jamais pendant une action). Étape 1 (premier lancement, avant la première éclosion) :
-- pièces, objectif et « Plus » seulement (réglages, arrêter le tutoriel). Étape 2 (première éclosion) : + Boutique, Pets, Missions.
-- Étape 3 (étape « combat » du tutoriel, tutoriel fini ou passé, profil existant, joueur expérimenté ou 10 min de session) : tout (Combat, Robux).
-- Retour Studio du 2026-12-16 : le compteur « VITESSE » du HUD est SUPPRIMÉ (la vitesse reste un système de jeu ; sa valeur est lue dans « Plus »).
UiStyle.REVEAL = {
	stages = {
		{ more = true },
		{ more = true, shop = true, dex = true, quests = true },
		{ more = true, shop = true, dex = true, quests = true, combat = true, robux = true },
	},
	safetySeconds = 600, -- filet : jamais bloqué en sobriété plus de 10 min
	veteranHatched = 5, -- tutoriel rejoué par un joueur qui a déjà des pets : tout reste visible
	combatStep = 5, -- index de l'étape « premier combat » (Onboarding.STEPS)
	hatchStep = 4, -- index de l'étape qui suit l'éclosion
}
-- info = { onb = index d'étape du tutoriel (nil = fini / passé / profil existant), hatched = éclosions, played = secondes de session, known = état reçu }.
function UiStyle.revealStage(info)
	local R = UiStyle.REVEAL
	if type(info) ~= "table" or info.known == false then
		return 1 -- état serveur pas encore reçu : sobre par défaut (jamais un menu complet qui se vide ensuite)
	end
	local hatched = (type(info.hatched) == "number" and info.hatched == info.hatched) and info.hatched or 0
	local played = (type(info.played) == "number" and info.played == info.played) and info.played or 0
	if type(info.onb) ~= "number" or hatched >= R.veteranHatched or played >= R.safetySeconds or info.onb >= R.combatStep then
		return 3
	end
	if info.onb >= R.hatchStep or hatched >= 1 then
		return 2
	end
	return 1
end
function UiStyle.revealVisible(key, stage)
	local st = UiStyle.REVEAL.stages[(type(stage) == "number" and stage >= 1 and stage <= 3) and math.floor(stage) or 3]
	return st[key] == true
end
-- Mots des boutons dévoilés en passant de l'étape `from` à `to` (ordre du rail) : pour UNE notification « Nouveau : ... ».
function UiStyle.revealNew(from, to, rail)
	local out = {}
	if type(from) ~= "number" or type(to) ~= "number" or to <= from then
		return out
	end
	for _, r in ipairs(rail or UiStyle.RAIL) do
		if UiStyle.revealVisible(r.key, to) and not UiStyle.revealVisible(r.key, from) then
			out[#out + 1] = r.word
		end
	end
	return out
end

-- Pastilles du rail : jamais sur un bouton caché, 2 au plus en même temps (REFONTE_V3 §2), par priorité d'action (récompense à réclamer d'abord).
UiStyle.DOTS_MAX = 2
UiStyle.DOT_ORDER = { "quests", "more", "dex", "shop", "combat", "robux" }
function UiStyle.dotsShown(want, visible)
	local out, n = {}, 0
	for _, k in ipairs(UiStyle.DOT_ORDER) do
		local on = type(want) == "table" and want[k] == true and (type(visible) ~= "table" or visible[k] ~= false) and n < UiStyle.DOTS_MAX
		if on then
			n = n + 1
		end
		out[k] = on
	end
	return out
end

-- Carte d'éclosion 2D (340 x 240 px) : échelle et centre vertical pour qu'elle tienne dans l'écran (<= 80 % de la hauteur, <= 90 % de la largeur),
-- centrée à 30 % de la hauteur quand c'est possible ; petit écran (plus petit côté < 500 px) : <= 0,78 pour que le nom (28 px) reste <= 22 px réels.
-- Retourne (échelle <= 1, centreY en px).
UiStyle.POP = { w = 340, h = 240, hFrac = 0.8, wFrac = 0.9, yFrac = 0.3, margin = 4, smallMax = 0.78 }
function UiStyle.popFit(vw, vh)
	local P = UiStyle.POP
	local w, h = posNum(vw, 900), posNum(vh, 520)
	local k = math.min(1, P.hFrac * h / P.h, P.wFrac * w / P.w)
	if math.min(w, h) < UiStyle.DEVICE.phoneMinDim then
		k = math.min(k, P.smallMax)
	end
	local half = P.h * k / 2
	local cy = math.max(P.yFrac * h, half + P.margin)
	return k, math.min(cy, h - half - P.margin)
end

---------------------------------------------------------------- UI adaptative 2 (mission « UI adaptative 2 ») : PUR, testé sur 8 écrans (tests/ui_adaptatif.luau)
-- Libellés du rail. Un mot sous l'icône n'est lisible (>= 12 px réels) que si l'échelle le permet : le mot le plus long du rail (« Boutique »,
-- 8 caractères, ~0,56 em par lettre en GothamBold) doit tenir dans la case (48 px de conception utiles) à 12 / échelle px de conception.
-- Sinon (téléphone, tablette, petit bureau) : ICÔNE SEULE, plus grande ; le mot apparaît dans une étiquette au toucher long (0,4 s), au survol de
-- la souris, à la sélection à la manette et à l'arrivée du bouton (dévoilement). Sans icône publiée, le bouton garde son mot (jamais vide).
UiStyle.RAIL_LABEL = { minPx = 12, cellW = 48, charW = 0.56, maxDesign = 11 }
function UiStyle.textWidth(s, px)
	return UiStyle.len(s) * UiStyle.RAIL_LABEL.charW * ((type(px) == "number" and px == px) and px or 0)
end
local function validScale(s)
	return (type(s) == "number" and s == s and s > 0 and s < 100) and s or 1
end
-- Retourne ("word" | "icon", taille de conception du mot pour >= 12 px réels).
function UiStyle.railLabelMode(cls, scale, rail)
	local L = UiStyle.RAIL_LABEL
	local need = math.ceil(L.minPx / validScale(scale) - 1e-9)
	if cls ~= "phone" and need <= L.maxDesign then
		local longest = 0
		for _, r in ipairs(rail or UiStyle.RAIL) do
			longest = math.max(longest, UiStyle.textWidth(r.word, need))
		end
		if longest <= L.cellW then
			return "word", need
		end
	end
	return "icon", need
end
-- Étiquette du rail (toucher long, survol, manette, dévoilement) : texte de 14 px réels (<= 22 sur téléphone), au-dessus du bouton pour la barre
-- horizontale (alignée à gauche sur le premier bouton, à droite sur le dernier : jamais dans les coins du joystick et du saut), à gauche du bouton
-- pour une colonne. Retourne { anchor = {ax, ay}, pos = {sx, ox, sy, oy}, w, h, text } en px de conception RELATIFS au bouton.
UiStyle.RAIL_TIP = { hold = 0.4, show = 1.6, reveal = 1.4, px = 14, padX = 8, padY = 5, gap = 6 }
function UiStyle.railTip(word, dir, scale, idx, count)
	local T = UiStyle.RAIL_TIP
	local ts = math.ceil(T.px / validScale(scale) - 1e-9)
	local w = math.ceil(UiStyle.textWidth(word, ts) + 2 * T.padX)
	local h = ts + 2 * T.padY
	if dir == "h" then
		if idx == 1 then
			return { anchor = { 0, 1 }, pos = { 0, 0, 0, -T.gap }, w = w, h = h, text = ts }
		elseif idx ~= nil and idx == count then
			return { anchor = { 1, 1 }, pos = { 1, 0, 0, -T.gap }, w = w, h = h, text = ts }
		end
		return { anchor = { 0.5, 1 }, pos = { 0.5, 0, 0, -T.gap }, w = w, h = h, text = ts }
	end
	return { anchor = { 1, 0.5 }, pos = { 0, -T.gap, 0.5, 0 }, w = w, h = h, text = ts }
end
-- Rectangle absolu (px de conception) de l'étiquette pour un bouton b = {x, y, w, h} (sert au test et au placement).
function UiStyle.tipRect(b, tip)
	local ax = b.x + tip.pos[1] * b.w + tip.pos[2]
	local ay = b.y + tip.pos[3] * b.h + tip.pos[4]
	return { x = ax - tip.anchor[1] * tip.w, y = ay - tip.anchor[2] * tip.h, w = tip.w, h = tip.h }
end

-- Écrans plein écran (menu : boutique, passe, packs, couveuse, bonus ; sélection d'équipe de l'arène ; échanges ; éclosion 3D).
-- Téléphone en paysage : fenêtre <= 70 % de la largeur x 80 % de la hauteur de la zone de l'interface (le monde reste visible autour), défilement interne.
-- Téléphone en portrait (le jeu force le paysage : ScreenOrientation LandscapeSensor ; cas d'une tablette étroite ou d'un réglage) : 92 % x 80 %, car 70 %
-- de 360 px ne laisse pas la place à une ligne de texte de 12 px. Tablette, bureau, console : valeurs historiques de chaque écran (inchangées).
UiStyle.MODAL.handset = { 0.7, 0.8 }
UiStyle.MODAL.handsetPortrait = { 0.92, 0.8 }
UiStyle.SCREEN = {
	panel = { w = 560, h = 470, desk = { 0.7, 0.8 }, touch = { 0.92, 0.88 } },
	team = { w = 520, h = 420, desk = { 1, 1 }, inset = 16, minBody = 228 },
	trade = { w = 760, h = 620, desk = { 0.96, 0.9 }, minBody = 320 },
	picker = { w = 440, h = 420, desk = { 0.9, 0.6 } },
}
function UiStyle.screenFrac(kind, vw, vh, cls)
	local k = UiStyle.SCREEN[kind] or UiStyle.SCREEN.panel
	if cls == "phone" then
		return (posNum(vh, 520) > posNum(vw, 900)) and UiStyle.MODAL.handsetPortrait or UiStyle.MODAL.handset, true
	end
	if cls == "tablet" and k.touch then
		return k.touch, false
	end
	return k.desk, false
end
-- Taille (px réels) d'un écran `kind` dans une zone d'interface vw x vh. Retourne (w, h).
function UiStyle.screenFit(kind, vw, vh, cls)
	local k = UiStyle.SCREEN[kind] or UiStyle.SCREEN.panel
	local w, h = posNum(vw, 900), posNum(vh, 520)
	local f, phone = UiStyle.screenFrac(kind, w, h, cls)
	local inset = phone and 0 or (k.inset or 0)
	return math.floor(math.min(k.w, w * f[1] - inset)), math.floor(math.min(k.h, h * f[2] - inset))
end
-- En-tête du menu : sur téléphone (fenêtre basse), le titre laisse sa place aux onglets (une seule rangée, à gauche de la croix) : la liste gagne 36 px.
-- Retourne { compact, title (visible ?), tabs = {x, y, w(décalage depuis la largeur), h}, scrollY }.
function UiStyle.panelHeader(cls, hasTabs)
	if cls == "phone" and hasTabs then
		return { compact = true, title = false, tabs = { x = 12, y = 6, wOff = -70, h = 38 }, scrollY = 50 }
	end
	-- onglets à 50 px (avant 46 : ils mordaient de 2 px sur la croix de 44 px posée à 4 px du haut)
	return { compact = false, title = true, tabs = { x = 12, y = 50, wOff = -24, h = 34 }, scrollY = hasTabs and 90 or 50 }
end
-- Sélection d'équipe de l'arène : en-tête (titre, info) puis corps à défilement interne ; le corps fait au moins minBody px de haut (BattleLayout.teamRects
-- en a besoin), sinon il défile. Retourne { w, h, title, info, body, canvasH } (px réels, relatifs à la fenêtre).
function UiStyle.teamFit(vw, vh, cls)
	local w, h = UiStyle.screenFit("team", vw, vh, cls)
	local phone = cls == "phone"
	local infoH = phone and 20 or 36
	local bodyY = 34 + infoH + 4
	local body = { x = 10, y = bodyY, w = w - 20, h = math.max(40, h - bodyY - 10) }
	return { w = w, h = h, title = { x = 10, y = 6, w = w - 60, h = 26 }, info = { x = 10, y = 34, w = w - 20, h = infoH }, body = body, canvasH = math.max(body.h, UiStyle.SCREEN.team.minBody) }
end
-- Fenêtre d'échange : titre fixe, corps à défilement (« Ton offre » / « Son offre », consigne, inventaire), boutons fixes en bas (pièces, Confirmer, Annuler).
-- Avant : inventaire de 0,64 x H - 150 px, soit 4 à 24 px sur téléphone (invisible). Retourne les rectangles (px réels) : fenêtre, corps (vue) et contenu.
UiStyle.TRADE = { titleH = 34, footH = 58, button = 44, cell = { 92, 104 } }
function UiStyle.tradeRects(W, H)
	local T = UiStyle.TRADE
	W, H = posNum(W, 448), posNum(H, 241)
	local out = { w = W, h = H }
	out.title = { x = 12, y = 4, w = W - 24, h = 30 }
	out.body = { x = 0, y = T.titleH + 4, w = W, h = math.max(40, H - T.titleH - 4 - T.footH) }
	local bh = math.max(out.body.h, UiStyle.SCREEN.trade.minBody)
	out.canvasH = bh
	local colH = math.floor(bh * 0.45)
	out.cols = { { x = 12, y = 0, w = math.floor(W / 2) - 18, h = colH }, { x = math.floor(W / 2) + 6, y = 0, w = math.floor(W / 2) - 18, h = colH } }
	out.hint = { x = 12, y = colH + 6, w = W - 24, h = 20 }
	out.inv = { x = 12, y = colH + 28, w = W - 24, h = bh - colH - 32 }
	local fy = H - T.footH + (T.footH - T.button) / 2
	local inner = W - 24
	out.coins = { x = 12, y = fy, w = math.floor(inner * 0.3) - 6, h = T.button }
	out.confirm = { x = 12 + math.floor(inner * 0.3), y = fy, w = math.floor(inner * 0.42) - 6, h = T.button }
	out.cancel = { x = 12 + math.floor(inner * 0.72), y = fy, w = inner - math.floor(inner * 0.72), h = T.button }
	return out
end
-- Écran d'éclosion 3D (ScreenGui plein écran, IgnoreGuiInset) : le pet est le héros. Légende sous le pet (carte), bouton « Passer » sous la barre Roblox,
-- astuce en bas. Téléphone : carte compacte (<= 70 % de la largeur, 112 px de haut : texte à gauche, boutons empilés à droite), textes <= 22 px ; marges
-- d'encoche (47 px sur les côtés, 21 px en bas) quand l'écran est très allongé (>= 1,9:1, iPhone à encoche). Boutons >= 44 px partout.
-- Retourne { compact, card, skip, hint, rows = { rarity, name, sub, extra, next, all } (relatifs à la carte), text = { ... } } en px réels.
UiStyle.HATCH = { margin = 16, top = 58, notchAspect = 1.9, notch = { 47, 21 }, card = { 420, 150 }, phoneCardH = 112 }
function UiStyle.hatchFit(vw, vh, cls)
	local H = UiStyle.HATCH
	local w, h = posNum(vw, 900), posNum(vh, 520)
	local phone = cls == "phone"
	local notch = phone and w / h >= H.notchAspect
	local sl, sb = notch and H.notch[1] or 0, notch and H.notch[2] or 0
	local m = H.margin
	local out = { compact = phone, safe = { l = sl, r = sl, t = H.top, b = sb } }
	local cw = math.floor(math.min(H.card[1], (phone and 0.7 or 0.9) * w))
	local ch = phone and H.phoneCardH or H.card[2]
	out.card = { x = math.floor((w - cw) / 2), y = h - sb - m - ch, w = cw, h = ch }
	local skW = phone and 104 or 120
	out.skip = { x = w - sl - m - skW, y = H.top + 8, w = skW, h = 44 }
	local hw = math.min(320, w - 2 * m)
	out.hint = { x = math.floor((w - hw) / 2), y = h - sb - 18 - 24, w = hw, h = 24 }
	if phone then
		local bw = 128
		local tw = cw - 24 - bw - 8
		out.rows = {
			rarity = { x = 12, y = 6, w = tw, h = 18 }, name = { x = 12, y = 24, w = tw, h = 24 }, sub = { x = 12, y = 50, w = tw, h = 18 }, extra = { x = 12, y = 70, w = tw, h = 34 },
			next = { x = cw - 12 - bw, y = 8, w = bw, h = 44 }, all = { x = cw - 12 - bw, y = 60, w = bw, h = 44 },
		}
		out.text = { rarity = 14, name = 20, sub = 13, extra = 12, next = 16, all = 15, skip = 16, hint = 14 }
	else
		out.rows = {
			rarity = { x = 12, y = 0, w = cw - 24, h = 20 }, name = { x = 12, y = 20, w = cw - 24, h = 28 }, sub = { x = 12, y = 48, w = cw - 24, h = 18 }, extra = { x = 12, y = 66, w = cw - 24, h = 26 },
			next = { x = cw - 12 - 150, y = ch - 12 - 44, w = 150, h = 44 }, all = { x = 12, y = ch - 12 - 44, w = 140, h = 44 },
		}
		out.text = { rarity = 16, name = 24, sub = 14, extra = 13, next = 17, all = 16, skip = 18, hint = 16 }
	end
	return out
end

---------------------------------------------------------------- Refonte des menus v4 (retour Studio du 2026-12-16) : système visuel, PUR et testé (tests/menus_v4.luau)
-- Fond sombre profond (COLORS.bg / card) + UNE couleur d'accent par catégorie ; dégradés (UIGradient) et liserés doux (UIStroke) décrits ici en RGB,
-- états survol / appui / désactivé, ouverture et fermeture courtes et annulables, UNE police (Gotham) en 3 tailles. Le client ne fait qu'appliquer.
UiStyle.ACCENT = {
	shop = { 255, 196, 64 }, -- boutique (or)
	robux = { 96, 226, 140 }, -- boutique Robux (vert)
	pass = { 184, 148, 255 }, -- passe de combat (violet)
	packs = { 255, 154, 84 }, -- packs (orange)
	hatch = { 96, 210, 255 }, -- couveuse, activités (cyan)
	bonus = { 96, 210, 255 },
	quests = { 255, 130, 176 }, -- missions (rose)
	dex = { 120, 196, 255 }, -- collection (bleu)
	top = { 255, 214, 110 },
	combat = { 255, 120, 104 },
	more = { 200, 206, 236 }, -- Plus, Corbeau, Kiosque : neutre clair
}
-- Une police (Gotham), 3 tailles de conception : titre, corps (boutons, noms), légende (prix secondaire, compteurs). <= 22 px réels sur téléphone (x 0,9 max)
-- et <= 32 px ailleurs ; jamais sous TEXT_MIN (12).
UiStyle.TYPE = { title = 22, body = 15, caption = 12 }
-- Mouvement : ouverture 0,16 s (échelle 0,95 -> 1, sans rebond > 1,05), fermeture 0,12 s, survol 0,08 s ; toute animation est annulée par la suivante.
UiStyle.MOTION = { open = 0.16, close = 0.12, from = 0.95, hover = 0.08, press = 0.95, hoverScale = 1.03, maxScale = 1.05 }

local function clamp255(v)
	return math.max(0, math.min(255, math.floor(v + 0.5)))
end
-- Couleur éclaircie (k > 0, vers le blanc) ou assombrie (k < 0, vers le noir), k dans [-1, 1]. Entrée invalide : gris moyen.
function UiStyle.shade(c, k)
	if not isRgb(c) then
		return { 128, 128, 128 }
	end
	local t = (type(k) == "number" and k == k) and math.max(-1, math.min(1, k)) or 0
	local out = {}
	for i = 1, 3 do
		if t >= 0 then
			out[i] = clamp255(c[i] + (255 - c[i]) * t)
		else
			out[i] = clamp255(c[i] * (1 + t))
		end
	end
	return out
end
-- Mélange de deux couleurs (t = 0 : a, t = 1 : b).
function UiStyle.mix(a, b, t)
	if not (isRgb(a) and isRgb(b)) then
		return isRgb(a) and a or { 128, 128, 128 }
	end
	local k = (type(t) == "number" and t == t) and math.max(0, math.min(1, t)) or 0
	return { clamp255(a[1] + (b[1] - a[1]) * k), clamp255(a[2] + (b[2] - a[2]) * k), clamp255(a[3] + (b[3] - a[3]) * k) }
end
-- Accent d'une catégorie (clé de UiStyle.ACCENT), repli : or de la boutique.
function UiStyle.accentOf(key)
	return UiStyle.ACCENT[key] or UiStyle.ACCENT.shop
end
-- Accent d'une fenêtre selon son onglet et son filtre : la boutique change de teinte avec l'onglet (Robux vert, Passe violet), le filtre Packs est orange,
-- Bonus > Activités (couveuse, coffres) est cyan. Retourne un triplet RGB.
function UiStyle.panelAccent(name, tab, cat)
	if name == "shop" then
		if tab == "pass" then
			return UiStyle.ACCENT.pass
		elseif tab == "robux" then
			return cat == "packs" and UiStyle.ACCENT.packs or UiStyle.ACCENT.robux
		end
		return UiStyle.ACCENT.shop
	elseif name == "bonus" then
		return tab == "act" and UiStyle.ACCENT.hatch or UiStyle.ACCENT.bonus
	end
	return UiStyle.ACCENT[name] or UiStyle.ACCENT.more
end
-- Dégradé vertical (haut -> bas) d'une surface. kind : "panel" (fond de fenêtre), "header" (bandeau de titre teinté), "card" (carte d'objet),
-- "tile" (case d'icône teintée), "primary" (bouton principal, couleur d'accent), "ghost" (bouton secondaire), "rail" (bouton du rail).
-- Retourne { top = rgb, bottom = rgb, rotation = 90 }.
function UiStyle.gradient(kind, accent)
	local C = UiStyle.COLORS
	local a = isRgb(accent) and accent or UiStyle.ACCENT.shop
	local top, bottom
	if kind == "panel" then
		top, bottom = UiStyle.shade(C.bg, 0.06), C.bg
	elseif kind == "header" then
		top, bottom = UiStyle.mix(C.panel, a, 0.28), C.panel
	elseif kind == "card" then
		top, bottom = C.cardHi, C.card
	elseif kind == "tile" then
		top, bottom = UiStyle.mix(C.card, a, 0.35), UiStyle.mix(C.bg, a, 0.12)
	elseif kind == "primary" then
		top, bottom = UiStyle.shade(a, 0.16), UiStyle.shade(a, -0.1)
	elseif kind == "rail" then
		top, bottom = C.cardHi, C.pill
	else -- ghost
		top, bottom = UiStyle.shade(C.panel, 0.08), C.card
	end
	return { top = top, bottom = bottom, rotation = 90 }
end
-- État visuel d'un bouton. kind : "primary" (accent plein, texte sombre), "ghost" (sombre, texte clair), "danger" (rouge). st : "idle" | "hover" |
-- "press" | "disabled". Retourne { bg, text, stroke (RGB), strokeT (transparence du liseré), scale }. Le texte garde >= 4,5:1 sur le fond dans tous les états.
function UiStyle.buttonState(kind, st, accent)
	local C, M = UiStyle.COLORS, UiStyle.MOTION
	if st == "disabled" then
		return { bg = C.dis, text = C.disText, stroke = C.dis, strokeT = 0.6, scale = 1 }
	end
	local base, text
	if kind == "primary" then
		base, text = isRgb(accent) and accent or UiStyle.ACCENT.shop, C.dark
	elseif kind == "danger" then
		base, text = C.red, C.dark
	else
		base, text = C.panel, C.text
	end
	if st == "hover" then
		return { bg = UiStyle.shade(base, 0.12), text = text, stroke = UiStyle.shade(base, 0.45), strokeT = 0.1, scale = M.hoverScale }
	elseif st == "press" then
		return { bg = UiStyle.shade(base, -0.12), text = text, stroke = UiStyle.shade(base, 0.2), strokeT = 0.3, scale = M.press }
	end
	return { bg = base, text = text, stroke = UiStyle.shade(base, 0.3), strokeT = 0.45, scale = 1 }
end

-- Écusson de monnaie du HUD (remplace la gélule noire à liseré doré et la pièce ronde) : médaille HEXAGONALE en relief (contour, bord, face, facette,
-- reflet), à gauche, posée sur une plaque arrondie en dégradé bleu nuit ; valeur en gros, « +N/s » en petit dessous. Tout tient dans le rectangle
-- Layout.pillCoins (w x h, px de conception) : aucun débordement sur la barre Roblox ni sur les autres éléments (Layout le prouve sur 8 écrans).
-- Hexagone à côtés plats en haut et en bas = trois rectangles de largeur `side` et de hauteur side x racine(3), tournés de 0, 60 et 120 degrés.
UiStyle.COIN_BADGE = { medalH = 42, plateInset = 6, plateR = 14, value = 24, rate = 12, layers = { 3, 0, -3, -9 } }
function UiStyle.hexRects(side)
	local s = (type(side) == "number" and side == side and side > 0) and side or 10
	local h = s * math.sqrt(3)
	return { { w = s, h = h, rot = 0 }, { w = s, h = h, rot = 60 }, { w = s, h = h, rot = 120 } }, 2 * s, h
end
-- Rectangles (px de conception, relatifs à l'écusson) : { medal = {x, y, w, h, side}, plate, value, rate, text = {value, rate} }.
function UiStyle.coinBadge(w, h)
	local B = UiStyle.COIN_BADGE
	local W = (type(w) == "number" and w == w and w >= 80) and w or 196
	local Hh = (type(h) == "number" and h == h and h >= 40) and h or 52
	local mh = math.min(B.medalH, Hh - 4)
	local side = mh / math.sqrt(3)
	local mw = 2 * side
	local medal = { x = 2, y = (Hh - mh) / 2, w = mw, h = mh, side = side }
	local px = math.floor(medal.x + mw / 2)
	local plate = { x = px, y = B.plateInset, w = W - px, h = Hh - 2 * B.plateInset }
	local tx = math.ceil(medal.x + mw + 6)
	local value = { x = tx, y = plate.y + 1, w = W - tx - 8, h = 24 }
	local rate = { x = tx, y = value.y + value.h, w = W - tx - 8, h = math.max(12, plate.y + plate.h - (value.y + value.h)) } -- juste sous la valeur, sans recouvrement
	return { medal = medal, plate = plate, value = value, rate = rate, text = { value = B.value, rate = B.rate } }
end

-- Garde-fou (retour Studio du 2026-12-16, capture 3 : grandes formes translucides en « W / X » au premier plan, NON reproduit hors de Studio) : un
-- décor d'interface PASSIF (aucun texte, aucune entrée), semi-transparent, TOURNÉ (les effets d'éclosion et de révélation : rayons, ailes, éclats ;
-- ClipsDescendants ne coupe pas un enfant tourné) qui couvre une grande part de l'écran et vit bien au-delà d'un effet normal est masqué.
-- o = { w, h (px absolus), sw, sh (écran), transparency, rotation (degrés), age (s), hasText, interactive }. Retourne vrai si l'objet doit être masqué.
UiStyle.FX_GUARD = { areaFrac = 0.3, minAge = 6, tMin = 0.05, tMax = 0.97 }
function UiStyle.fxOrphan(o)
	local G = UiStyle.FX_GUARD
	if type(o) ~= "table" or o.hasText == true or o.interactive == true then
		return false
	end
	local function n(x)
		return (type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge) and x or 0
	end
	local sw, sh = n(o.sw), n(o.sh)
	if sw <= 0 or sh <= 0 then
		return false
	end
	local t, rot, age = n(o.transparency), n(o.rotation) % 90, n(o.age)
	local tilted = rot > 0.5 and rot < 89.5
	local cover = (math.max(0, n(o.w)) * math.max(0, n(o.h))) / (sw * sh)
	return tilted and t > G.tMin and t < G.tMax and cover >= G.areaFrac and age >= G.minAge
end

---------------------------------------------------------------- Identités de menu (refonte v5 : « de vraies identités de menu », un style PAR menu)
-- Chaque menu garde la même famille de polices (Gotham), la même logique d'espacement et les mêmes contrastes, mais possède sa PROPRE forme :
-- rayons des coins (cadre, cartes, boutons, onglets), épaisseur du cadre, ornement de cadre (store, reliure, rouleaux, anneaux, crochets...), filet sous le
-- titre, texture du bandeau, alignement et casse du titre, icône du titre, forme des boutons, des onglets et liseré des cartes. Tout est DONNÉE PURE :
-- les plans de formes (rectangles et disques, en px, dans le cadre w x h) sont calculés ici et testés (bornes, plafond de formes) ; UiKit les dessine
-- avec de simples Frames (aucun asset externe). Aucune formule d'économie, aucun remote.
UiStyle.IDENTITY_MAX_SHAPES = 48
UiStyle.IDENTITY = {
	shop = { label = "Étal de marché", accent = "shop", radius = { panel = 10, card = 6, button = 6, tab = 6 }, stroke = 3, ornament = "awning", rule = "double", texture = "stripes", align = "left", caps = true, icon = "coin", button = "block", buttonStroke = 2, tabs = "flag", edge = "left" },
	dex = { label = "Livre de collection", accent = "dex", radius = { panel = 22, card = 16, button = 14, tab = 14 }, stroke = 2, ornament = "spine", rule = "line", texture = "lines", align = "left", caps = false, icon = "book", button = "pill", buttonStroke = 1, tabs = "pill", edge = "top" },
	quests = { label = "Parchemin de missions", accent = "quests", radius = { panel = 4, card = 3, button = 4, tab = 3 }, stroke = 2, ornament = "rolls", rule = "dashed", texture = "dots", align = "center", caps = false, icon = "scroll", button = "tag", buttonStroke = 2, tabs = "underline", edge = "left" },
	top = { label = "Podium", accent = "top", radius = { panel = 14, card = 10, button = 8, tab = 8 }, stroke = 3, ornament = "podium", rule = "thick", texture = "checks", align = "left", caps = true, icon = "trophy", button = "block", buttonStroke = 3, tabs = "square", edge = "none" },
	kiosk = { label = "Kiosque à fanions", accent = "more", radius = { panel = 16, card = 12, button = 12, tab = 12 }, stroke = 2, ornament = "bunting", rule = "dots", texture = "none", align = "center", caps = true, icon = "ticket", button = "pill", buttonStroke = 2, tabs = "pill", edge = "corner" },
	raven = { label = "Nuit du corbeau", accent = "pass", radius = { panel = 20, card = 14, button = 10, tab = 10 }, stroke = 1, ornament = "stars", rule = "none", texture = "dots", align = "center", caps = false, icon = "feather", button = "ghost", buttonStroke = 1, tabs = "underline", edge = "none" },
	more = { label = "Tableau de bord", accent = "more", radius = { panel = 18, card = 16, button = 16, tab = 16 }, stroke = 2, ornament = "dock", rule = "line", texture = "none", align = "left", caps = false, icon = "gear", button = "pill", buttonStroke = 1, tabs = "pill", edge = "none" },
	bonus = { label = "Fête des bonus", accent = "bonus", radius = { panel = 26, card = 18, button = 18, tab = 18 }, stroke = 2, ornament = "confetti", rule = "dots", texture = "dots", align = "center", caps = true, icon = "gift", button = "pill", buttonStroke = 2, tabs = "pill", edge = "corner" },
	activities = { label = "Arène de la couveuse", accent = "hatch", radius = { panel = 12, card = 8, button = 8, tab = 8 }, stroke = 3, ornament = "burst", rule = "thick", texture = "stripes", align = "left", caps = true, icon = "bolt", button = "block", buttonStroke = 2, tabs = "flag", edge = "top" },
	agenda = { label = "Agenda", accent = "quests", radius = { panel = 8, card = 4, button = 6, tab = 4 }, stroke = 1, ornament = "ruler", rule = "line", texture = "lines", align = "left", caps = false, icon = "clock", button = "tag", buttonStroke = 1, tabs = "underline", edge = "left" },
	calendar = { label = "Calendrier à anneaux", accent = "quests", radius = { panel = 16, card = 10, button = 10, tab = 10 }, stroke = 2, ornament = "rings", rule = "double", texture = "checks", align = "center", caps = true, icon = "calendar", button = "block", buttonStroke = 2, tabs = "square", edge = "top" },
	combat = { label = "Arène", accent = "combat", radius = { panel = 2, card = 2, button = 2, tab = 2 }, stroke = 3, ornament = "brackets", rule = "thick", texture = "stripes", align = "left", caps = true, icon = "swords", button = "block", buttonStroke = 3, tabs = "flag", edge = "left" },
	trade = { label = "Comptoir d'échange", accent = "top", radius = { panel = 14, card = 10, button = 10, tab = 10 }, stroke = 2, ornament = "links", rule = "dashed", texture = "none", align = "center", caps = false, icon = "trade", button = "tag", buttonStroke = 2, tabs = "square", edge = "corner" },
	evolve = { label = "Voie de l'évolution", accent = "dex", radius = { panel = 24, card = 18, button = 20, tab = 20 }, stroke = 2, ornament = "chevrons", rule = "line", texture = "lines", align = "left", caps = false, icon = "up", button = "ghost", buttonStroke = 2, tabs = "pill", edge = "top" },
	hen = { label = "Nid de la Mère Poule", accent = "packs", radius = { panel = 22, card = 16, button = 18, tab = 18 }, stroke = 2, ornament = "eggs", rule = "none", texture = "dots", align = "center", caps = false, icon = "hen", button = "pill", buttonStroke = 2, tabs = "pill", edge = "none" },
	protections = { label = "Remparts", accent = "hatch", radius = { panel = 6, card = 4, button = 6, tab = 6 }, stroke = 3, ornament = "merlons", rule = "thick", texture = "checks", align = "left", caps = true, icon = "shield", button = "block", buttonStroke = 3, tabs = "square", edge = "left" },
}
UiStyle.IDENTITY_ORDER = { "shop", "dex", "quests", "top", "kiosk", "raven", "more", "bonus", "activities", "agenda", "calendar", "combat", "trade", "evolve", "hen", "protections" }
UiStyle.BUTTON_SHAPES = { block = true, pill = true, tag = true, ghost = true }
UiStyle.TAB_SHAPES = { flag = true, pill = true, square = true, underline = true }
UiStyle.EDGES = { left = true, top = true, corner = true, none = true }

-- Clé d'identité d'une fenêtre du panneau partagé (nom + onglet). Fenêtres à part : "combat", "trade", "evolve", "hen", "protections" passées telles quelles.
function UiStyle.identityKey(name, tab)
	if name == "bonus" then
		if tab == "act" then
			return "activities"
		elseif tab == "agenda" then
			return "agenda"
		elseif tab == "cal" then
			return "calendar"
		end
		return "bonus"
	end
	if type(name) == "string" and UiStyle.IDENTITY[name] ~= nil then
		return name
	end
	return "more"
end
-- Identité (table partagée, à ne pas modifier) d'une fenêtre ; retourne aussi sa clé.
function UiStyle.identityOf(name, tab)
	local k = UiStyle.identityKey(name, tab)
	return UiStyle.IDENTITY[k], k
end
-- Rayon appliqué à un objet de côté court `minSide` : jamais plus que la moitié (pas de forme dégénérée).
function UiStyle.identityRadius(id, part, minSide)
	local r = (type(id) == "table" and type(id.radius) == "table" and type(id.radius[part]) == "number") and id.radius[part] or UiStyle.RADIUS.button
	local m = (type(minSide) == "number" and minSide == minSide and minSide > 0) and minSide or 9999
	return math.max(0, math.min(r, math.floor(m / 2)))
end
-- Titre mis en forme (casse) : les majuscules accentuées sont gérées par un petit tableau (string.upper ne les touche pas en UTF-8).
local UP = { ["é"] = "É", ["è"] = "È", ["ê"] = "Ê", ["à"] = "À", ["ô"] = "Ô", ["î"] = "Î", ["ï"] = "Ï", ["ç"] = "Ç", ["û"] = "Û", ["œ"] = "Œ" }
function UiStyle.identityTitle(id, s)
	if type(s) ~= "string" then
		return ""
	end
	if type(id) == "table" and id.caps == true then
		local o = string.upper(s)
		for k, v in pairs(UP) do
			o = string.gsub(o, k, v)
		end
		return o
	end
	return s
end

-- Plans de formes. Forme : { s = "rect" | "disc", x, y, w, h, tone, a (transparence 0-1), r (rayon de coin px, optionnel), rot (degrés, optionnel) }.
-- tone : "accent", "hi" (accent éclairci), "lo" (accent assombri), "line", "bg", "text". Tout reste DANS [0, w] x [0, h].
local function capShapes(list)
	local M = UiStyle.IDENTITY_MAX_SHAPES
	local out = {}
	for i = 1, math.min(#list, M) do
		out[i] = list[i]
	end
	return out
end
local function R(x, y, w, h, tone, a, r)
	return { s = "rect", x = x, y = y, w = w, h = h, tone = tone, a = a or 0, r = r }
end
local function D(x, y, d, tone, a)
	return { s = "disc", x = x, y = y, w = d, h = d, tone = tone, a = a or 0, r = math.floor(d / 2) }
end
-- Ornement de cadre `kind` dans un cadre w x h (px). Le contenu (titre à gauche, croix à droite de 54 px, liste sous 86 px) reste dégagé.
function UiStyle.ornamentPlan(kind, w, h)
	local W = (type(w) == "number" and w == w and w >= 120) and w or 120
	local H = (type(h) == "number" and h == h and h >= 120) and h or 120
	local out = {}
	if kind == "awning" then -- store de marché : bandes alternées + festons
		local n = math.max(4, math.min(14, math.floor((W - 24) / 30)))
		local bw = (W - 24) / n
		for i = 0, n - 1 do
			out[#out + 1] = R(12 + i * bw, 0, bw, 7, i % 2 == 0 and "accent" or "text", i % 2 == 0 and 0.05 or 0.35)
			out[#out + 1] = D(12 + i * bw + bw / 2 - 5, 3, 10, i % 2 == 0 and "accent" or "text", i % 2 == 0 and 0.05 or 0.35)
		end
	elseif kind == "spine" then -- livre : dos cousu à gauche + signet
		out[1] = R(0, 14, 7, H - 28, "lo", 0)
		local n = math.max(3, math.min(12, math.floor((H - 40) / 36)))
		for i = 1, n do
			out[#out + 1] = R(2, 18 + (i - 0.5) * ((H - 36) / n), 3, 10, "hi", 0.1, 1)
		end
		out[#out + 1] = R(W - 76, 0, 14, 30, "accent", 0)
		out[#out + 1] = R(W - 73, 24, 8, 8, "bg", 0.0)
	elseif kind == "rolls" then -- parchemin : deux rouleaux et leurs embouts
		out[1] = R(8, 0, W - 16, 8, "hi", 0.1, 4)
		out[2] = R(8, H - 8, W - 16, 8, "hi", 0.1, 4)
		out[3] = D(2, 0, 12, "lo", 0)
		out[4] = D(W - 14, 0, 12, "lo", 0)
		out[5] = D(2, H - 12, 12, "lo", 0)
		out[6] = D(W - 14, H - 12, 12, "lo", 0)
	elseif kind == "podium" then -- classement : trois marches dans le bandeau
		local bx = math.max(8, W - 130)
		out[1] = R(bx, 22, 18, 18, "hi", 0.15, 2)
		out[2] = R(bx + 20, 14, 18, 26, "accent", 0.05, 2)
		out[3] = R(bx + 40, 26, 18, 14, "lo", 0.1, 2)
	elseif kind == "bunting" then -- kiosque : guirlande de fanions
		local n = math.max(5, math.min(16, math.floor((W - 24) / 34)))
		local bw = (W - 24) / n
		out[1] = R(12, 2, W - 24, 2, "line", 0.2)
		for i = 0, n - 1 do
			out[#out + 1] = R(12 + i * bw + 3, 4, bw - 6, 12, i % 3 == 0 and "accent" or (i % 3 == 1 and "text" or "lo"), 0.15, 2)
		end
	elseif kind == "stars" then -- nuit : étoiles et croissant
		local pts = { { 24, 14, 4 }, { 60, 30, 3 }, { 110, 12, 3 }, { W - 130, 20, 4 }, { W - 100, 34, 3 }, { W - 160, 10, 3 }, { 48, H - 24, 3 }, { W - 40, H - 30, 4 }, { W - 90, H - 18, 3 } }
		for _, p in ipairs(pts) do
			if p[1] >= 0 and p[2] >= 0 and p[1] + p[3] <= W and p[2] + p[3] <= H then
				out[#out + 1] = D(p[1], p[2], p[3], "text", 0.35)
			end
		end
		out[#out + 1] = D(W - 74, 10, 20, "hi", 0.1)
		out[#out + 1] = D(W - 66, 8, 20, "bg", 0)
	elseif kind == "dock" then -- plus : grille de 9 points (tiroir d'applications)
		for gy = 0, 2 do
			for gx = 0, 2 do
				out[#out + 1] = D(W - 92 + gx * 10, 14 + gy * 10, 6, "accent", gx == 1 and gy == 1 and 0 or 0.4)
			end
		end
	elseif kind == "confetti" then -- bonus : confettis
		local n = math.max(6, math.min(18, math.floor(W / 30)))
		local tones = { "accent", "hi", "text", "lo" }
		for i = 1, n do
			local x = 14 + ((i * 53) % math.max(1, W - 120))
			local y = 4 + ((i * 17) % 34)
			out[#out + 1] = (i % 2 == 0) and D(x, y, 6, tones[i % 4 + 1], 0.3) or R(x, y, 8, 4, tones[i % 4 + 1], 0.3, 1)
		end
	elseif kind == "burst" then -- activités : éclats en losange (rotation 45, petits)
		local n = math.max(3, math.min(7, math.floor(W / 80)))
		for i = 1, n do
			local s = (i % 2 == 0) and 8 or 12
			local sh = R(math.floor(W * i / (n + 1)) - s / 2, 36 - s / 2, s, s, i % 2 == 0 and "hi" or "accent", 0.35, 1)
			sh.rot = 45
			out[#out + 1] = sh
		end
	elseif kind == "ruler" then -- agenda : règle graduée sur le bord gauche
		local n = math.max(4, math.min(30, math.floor((H - 60) / 14)))
		for i = 0, n - 1 do
			out[#out + 1] = R(0, 54 + i * 14, i % 5 == 0 and 9 or 5, 2, "accent", i % 5 == 0 and 0.1 or 0.45)
		end
	elseif kind == "rings" then -- calendrier : anneaux de reliure en haut
		local n = math.max(3, math.min(10, math.floor((W - 80) / 52)))
		local step = (W - 80) / n
		for i = 0, n - 1 do
			local x = 40 + i * step + step / 2 - 6
			out[#out + 1] = D(x, 2, 12, "line", 0)
			out[#out + 1] = D(x + 3, 5, 6, "bg", 0)
		end
	elseif kind == "brackets" then -- combat : crochets d'angle (4 coins) + ruban de danger
		local L, T = 18, 3
		out[1] = R(4, 4, L, T, "accent", 0)
		out[2] = R(4, 4, T, L, "accent", 0)
		out[3] = R(W - 4 - L, 4, L, T, "accent", 0)
		out[4] = R(W - 4 - T, 4, T, L, "accent", 0)
		out[5] = R(4, H - 4 - T, L, T, "accent", 0)
		out[6] = R(4, H - 4 - L, T, L, "accent", 0)
		out[7] = R(W - 4 - L, H - 4 - T, L, T, "accent", 0)
		out[8] = R(W - 4 - T, H - 4 - L, T, L, "accent", 0)
		local n = math.max(3, math.min(10, math.floor((W - 160) / 24)))
		for i = 0, n - 1 do
			out[#out + 1] = R(40 + i * 12, H - 9, 6, 4, i % 2 == 0 and "accent" or "bg", 0.1)
		end
	elseif kind == "links" then -- échange : maillons de chaîne alternés en haut
		local n = math.max(4, math.min(14, math.floor((W - 160) / 26)))
		local x0 = math.floor((W - n * 20) / 2)
		for i = 0, n - 1 do
			out[#out + 1] = R(x0 + i * 20, 2, i % 2 == 0 and 16 or 10, i % 2 == 0 and 8 or 8, i % 2 == 0 and "accent" or "hi", 0.15, 4)
		end
	elseif kind == "chevrons" then -- évolution : chevrons montants à droite
		for i = 0, 3 do
			out[#out + 1] = R(W - 96 + i * 16, 30 - i * 5, 12, 5, "accent", 0.1 + i * 0.1, 2)
		end
	elseif kind == "eggs" then -- poule : rangée d'œufs au nid, en bas
		local n = math.max(3, math.min(12, math.floor((W - 24) / 44)))
		local bw = (W - 24) / n
		for i = 0, n - 1 do
			out[#out + 1] = R(12 + i * bw + bw / 2 - 6, H - 20, 12, 15, i % 2 == 0 and "text" or "hi", 0.25, 6)
		end
	elseif kind == "merlons" then -- protections : créneaux de rempart
		local n = math.max(5, math.min(18, math.floor((W - 24) / 28)))
		local bw = (W - 24) / n
		for i = 0, n - 1 do
			if i % 2 == 0 then
				out[#out + 1] = R(12 + i * bw, 0, bw, 7, "lo", 0)
			end
		end
		out[#out + 1] = R(12, 7, W - 24, 3, "lo", 0)
	end
	return capShapes(out)
end
-- Filet sous le titre (y = ordonnée, inset = marge de chaque côté).
function UiStyle.rulePlan(kind, w, y, inset)
	local W = (type(w) == "number" and w == w and w >= 60) and w or 60
	local I = (type(inset) == "number" and inset == inset and inset >= 0 and inset < W / 3) and inset or 16
	local Y = (type(y) == "number" and y == y and y >= 0) and y or 44
	local out = {}
	local span = W - 2 * I
	if kind == "line" then
		out[1] = R(I, Y, span, 2, "accent", 0.1, 1)
	elseif kind == "double" then
		out[1] = R(I, Y - 3, span, 2, "accent", 0.1, 1)
		out[2] = R(I, Y + 1, span, 1, "accent", 0.45)
	elseif kind == "thick" then
		out[1] = R(I, Y - 1, span, 4, "accent", 0.05, 1)
	elseif kind == "dashed" then
		local n = math.max(2, math.min(24, math.floor(span / 16)))
		local step = span / n
		for i = 0, n - 1 do
			out[#out + 1] = R(I + i * step, Y, step * 0.6, 2, "accent", 0.2)
		end
	elseif kind == "dots" then
		local n = math.max(2, math.min(30, math.floor(span / 14)))
		local step = span / n
		for i = 0, n - 1 do
			out[#out + 1] = D(I + i * step + step / 2 - 2, Y - 1, 4, "accent", 0.25)
		end
	end
	return capShapes(out)
end
-- Texture légère du bandeau (hauteur hh) : bandes, points, lignes ou damier, très transparente (jamais sous le texte : contraste inchangé).
function UiStyle.texturePlan(kind, w, hh)
	local W = (type(w) == "number" and w == w and w >= 60) and w or 60
	local H = (type(hh) == "number" and hh == hh and hh >= 20) and hh or 46
	local out = {}
	if kind == "stripes" then
		local n = math.min(30, math.floor(W / 14))
		for i = 0, n - 1 do
			if i % 2 == 0 then
				out[#out + 1] = R(i * (W / n), 0, W / n, H, "text", 0.95)
			end
		end
	elseif kind == "dots" then
		local cols, rows = math.min(16, math.floor(W / 28)), 2
		for r = 0, rows - 1 do
			for c = 0, cols - 1 do
				out[#out + 1] = D(c * (W / cols) + (r % 2) * 10 + 6, 8 + r * 20, 3, "text", 0.9)
			end
		end
	elseif kind == "lines" then
		for i = 1, 3 do
			out[#out + 1] = R(0, i * (H / 4), W, 1, "text", 0.93)
		end
	elseif kind == "checks" then
		local cols = math.min(20, math.floor(W / 24))
		for r = 0, 1 do
			for c = 0, cols - 1 do
				if (r + c) % 2 == 0 then
					out[#out + 1] = R(c * (W / cols), r * (H / 2), W / cols, H / 2, "text", 0.95)
				end
			end
		end
	end
	return capShapes(out)
end
-- Liseré de carte (kind "left" | "top" | "corner" | "none") dans une carte w x h : une ou deux formes.
function UiStyle.edgePlan(kind, w, h, radius)
	local W = (type(w) == "number" and w == w and w >= 20) and w or 20
	local H = (type(h) == "number" and h == h and h >= 20) and h or 20
	local r = (type(radius) == "number" and radius == radius and radius >= 0) and math.min(radius, 12) or 6
	if kind == "left" then
		return { R(0, r, 4, H - 2 * r, "accent", 0, 2) }
	elseif kind == "top" then
		return { R(r, 0, W - 2 * r, 3, "accent", 0.1, 1) }
	elseif kind == "corner" then
		return { D(6, 6, 8, "accent", 0.1) }
	end
	return {}
end
-- Une forme tient dans le cadre w x h (tolérance 1 px).
function UiStyle.shapeInside(s, w, h)
	return type(s) == "table" and s.x >= -1 and s.y >= -1 and s.x + s.w <= w + 1 and s.y + s.h <= h + 1 and s.w > 0 and s.h > 0
end
-- Couleurs (RGB) des teintes d'une forme pour un accent donné.
function UiStyle.toneColor(tone, accent)
	local a = isRgb(accent) and accent or UiStyle.ACCENT.shop
	if tone == "hi" then
		return UiStyle.shade(a, 0.35)
	elseif tone == "lo" then
		return UiStyle.shade(a, -0.4)
	elseif tone == "line" then
		return UiStyle.COLORS.line
	elseif tone == "bg" then
		return UiStyle.COLORS.bg
	elseif tone == "text" then
		return UiStyle.COLORS.text
	end
	return a
end
-- Contraste du texte du titre sur le bandeau de l'identité : texte clair sur dégradé d'en-tête (accent mélangé à 28 % au panneau) >= MIN_CONTRAST.
function UiStyle.identityContrastOk(key)
	local id = UiStyle.IDENTITY[key]
	if id == nil then
		return false
	end
	local g = UiStyle.gradient("header", UiStyle.accentOf(id.accent))
	return UiStyle.contrast(UiStyle.COLORS.text, g.top) >= UiStyle.MIN_CONTRAST and UiStyle.contrast(UiStyle.COLORS.text, g.bottom) >= UiStyle.MIN_CONTRAST
end
-- Texte sombre sur un bouton « primaire » de l'accent de l'identité : >= MIN_CONTRAST dans les trois états.
function UiStyle.identityButtonOk(key)
	local id = UiStyle.IDENTITY[key]
	if id == nil then
		return false
	end
	local a = UiStyle.accentOf(id.accent)
	for _, st in ipairs({ "idle", "hover", "press" }) do
		local b = UiStyle.buttonState("primary", st, a)
		if UiStyle.contrast(b.text, b.bg) < UiStyle.MIN_CONTRAST then
			return false
		end
	end
	return true
end

return UiStyle
