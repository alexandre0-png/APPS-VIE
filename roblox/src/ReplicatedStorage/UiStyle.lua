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

-- Palette commune (RGB 0-255). Les valeurs historiques de Client.client.lua sont gardées ; seul le texte des boutons désactivés est éclairci (contraste).
UiStyle.COLORS = {
	bg = { 15, 42, 27 },
	panel = { 29, 77, 51 },
	pill = { 10, 30, 20 },
	yellow = { 255, 210, 63 },
	text = { 244, 255, 246 },
	muted = { 159, 199, 173 },
	red = { 255, 107, 107 },
	green = { 91, 227, 125 },
	dis = { 75, 91, 81 },
	dark = { 43, 34, 0 },
	disText = { 205, 218, 210 },
}

-- Couples (texte, fond) réellement utilisés par les panneaux : contraste >= MIN_CONTRAST exigé.
UiStyle.MIN_CONTRAST = 4.5
UiStyle.PAIRS = {
	{ "text", "bg" }, { "text", "panel" }, { "text", "pill" }, { "text", "dis" },
	{ "muted", "bg" }, { "muted", "panel" }, { "muted", "pill" },
	{ "yellow", "bg" }, { "yellow", "panel" }, { "yellow", "pill" },
	{ "green", "bg" }, { "green", "panel" }, { "green", "pill" },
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
	[0x25CF] = "•", [0x25B2] = "+", [0x25BC] = "-", [0x2212] = "-", [0x221E] = "max", [0x1D49] = "e", [0x2795] = "+",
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
-- Texte affichable : symboles utiles convertis (GLYPH_MAP), glyphes inconnus retirés, espaces en trop resserrés. Texte déjà sûr : rendu tel quel.
function UiStyle.safeText(s)
	if type(s) ~= "string" or not string.find(s, "[\128-\255]") then
		return s
	end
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
UiStyle.HUD_TEXT = 24 -- plus grande TextSize du HUD mis à l'échelle (compteur de pièces, icône de vitesse)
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
-- Profil complet lu par Layout.rects : { class, touch, scale, edge, gap, joy, jump }.
function UiStyle.deviceProfile(cls, vw, vh)
	local c = UiStyle.SCALE[cls] and cls or "desktop"
	local p = UiStyle.SCALE[c]
	local res = UiStyle.TOUCH_RESERVE[c]
	return { class = c, touch = res ~= nil, scale = UiStyle.uiScale(vw, vh, c), edge = p.edge, gap = p.gap, joy = res and res.joy or nil, jump = res and res.jump or nil }
end

-- Sobriété au départ : le rail se dévoile avec l'avancement (jamais pendant une action). Étape 1 (premier lancement, avant la première éclosion) :
-- pièces, objectif et « Plus » seulement (réglages, arrêter le tutoriel). Étape 2 (première éclosion) : + Boutique, Pets, Missions, compteur de vitesse.
-- Étape 3 (étape « combat » du tutoriel, tutoriel fini ou passé, profil existant, joueur expérimenté ou 10 min de session) : tout (Combat, Robux).
UiStyle.REVEAL = {
	stages = {
		{ more = true },
		{ more = true, shop = true, dex = true, quests = true, speed = true },
		{ more = true, shop = true, dex = true, quests = true, speed = true, combat = true, robux = true },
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

return UiStyle
