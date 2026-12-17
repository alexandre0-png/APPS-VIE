-- MenuStyle : regles PURES de l'interieur des panneaux (refonte « menus interieur », 2026-12-16). Aucune API Roblox :
-- testable sous Lune. MenuKit (meme dossier) pose les Instances a partir de ces regles.
-- Contenu : tailles de police par appareil (>= 16 px telephone / PC, >= 18 px console), barres de progression en
-- segments, etoiles de difficulte, pastilles d'etat (nouveau, pret, verrouille...), icones de mission, etats vides,
-- consignes adaptees a l'appareil, et les rectangles d'une ligne de liste (icone, titre, barre, recompense, bouton) qui
-- ne se chevauchent jamais, quelle que soit la largeur. Doc : obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-MENUS-INTERIEUR.md.
local Theme
if script and script.Parent then
	Theme = require(script.Parent:WaitForChild("Theme"))
else
	Theme = require("./Theme")
end

local MenuStyle = {}

MenuStyle.MIN_TEXT = 16 -- telephone, tablette, PC
MenuStyle.MIN_TEXT_TV = 18 -- console / televiseur (lu a 3 m)
MenuStyle.GAP = 8 -- espacement regulier entre cartes (px)
MenuStyle.PAD = 10 -- marge interieure d'une carte (px)
MenuStyle.MAX_SEGMENTS = 10 -- une barre n/N a au plus 10 segments (au-dela, segments proportionnels)

local function finite(v, d)
	return (type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge) and v or d
end

-- Police minimale de l'appareil : profile = DeviceProfile.classify(...) (facultatif).
function MenuStyle.minText(profile)
	local p = type(profile) == "table" and finite(profile.MinText, 0) or 0
	local tv = type(profile) == "table" and profile.Form == "TV"
	return math.max(Theme.MinText, MenuStyle.MIN_TEXT, tv and MenuStyle.MIN_TEXT_TV or 0, p)
end

-- Taille d'un role de texte : "Title" (titre court), "Value" (valeur importante, en grand), "Body", "Small", "Button".
local ROLE = { Title = "Title", Value = "Big", Body = "Body", Small = "Small", Button = "Button" }
function MenuStyle.textSize(role, viewH, profile)
	local base = Theme.textSize(ROLE[role] or "Body", finite(viewH, 800))
	return math.max(base, MenuStyle.minText(profile))
end

-- Toutes les tailles d'un coup (memes regles) : { Title, Value, Body, Small, Button, Min }.
function MenuStyle.sizes(viewH, profile)
	local out = { Min = MenuStyle.minText(profile) }
	for role in pairs(ROLE) do
		out[role] = MenuStyle.textSize(role, viewH, profile)
	end
	return out
end

-- Barre de progression n/N en segments. Retour { Have, Target, Fraction, Done, Text, Segments = { { Fill 0..1 } } }.
-- N <= MAX_SEGMENTS : un segment par unite ; sinon MAX_SEGMENTS segments remplis en proportion (le dernier peut etre
-- partiel). Entrees invalides : 0/1.
function MenuStyle.progress(have, target, maxSegments)
	local t = math.max(1, math.floor(finite(tonumber(target), 1)))
	local h = math.clamp(math.floor(finite(tonumber(have), 0)), 0, t)
	local maxS = math.max(1, math.floor(finite(tonumber(maxSegments), MenuStyle.MAX_SEGMENTS)))
	local n = math.min(t, maxS)
	local frac = h / t
	local segs = {}
	for i = 1, n do
		local fill = math.clamp(frac * n - (i - 1), 0, 1)
		table.insert(segs, { Index = i, Fill = fill })
	end
	return { Have = h, Target = t, Fraction = frac, Done = h >= t, Text = string.format("%d/%d", h, t), Segments = segs }
end

-- Etoiles de difficulte : liste de booleens (allumee / eteinte), max 3 par defaut ; nil ou 0 -> liste vide.
function MenuStyle.stars(count, max)
	local m = math.max(1, math.floor(finite(tonumber(max), 3)))
	local c = math.clamp(math.floor(finite(tonumber(count), 0)), 0, m)
	if c == 0 then
		return {}
	end
	local out = {}
	for i = 1, m do
		out[i] = i <= c
	end
	return out
end

-- Pastilles d'etat : texte court, couleur (RGB), cadenas ou non.
-- Image = pictogramme UIImages (lot pictos, retour T11) pose DEVANT le mot ; trois silhouettes differentes pour les
-- etats : etat_pret (sceau), etat_bloque (octogone + cadenas), etat_termine (ecusson + coche). Le mot reste quand la
-- place le permet ; sinon le picto seul (MenuKit.pill).
MenuStyle.STATUS = {
	new = { Text = "NOUVEAU", Color = { 230, 46, 46 } },
	ready = { Text = "PRÊT", Color = { 76, 184, 92 }, Image = "etat_pret" },
	can = { Text = "POSSIBLE", Color = { 76, 184, 92 }, Image = "amelioration_possible" },
	locked = { Text = "VERROUILLÉ", Color = { 96, 98, 106 }, Lock = true, Image = "etat_bloque" },
	done = { Text = "FAIT", Color = { 70, 150, 222 }, Image = "etat_termine" },
	max = { Text = "MAX", Color = { 240, 186, 52 }, Image = "niveau_max" },
	owned = { Text = "POSSÉDÉ", Color = { 112, 120, 130 }, Image = "etat_termine" },
	soon = { Text = "BIENTÔT", Color = { 112, 120, 130 }, Image = "objectif_en_cours" },
	today = { Text = "AUJOURD’HUI", Color = { 240, 186, 52 }, Image = "calendrier" },
	progress = { Text = "EN COURS", Color = { 112, 120, 130 }, Image = "objectif_en_cours" },
}
function MenuStyle.status(kind)
	return MenuStyle.STATUS[kind]
end

-- Icone d'une mission selon son identifiant (id du serveur : d_capture, w_distance, bonus_day...). Retour
-- { Image = nom UIImages, Color = RGB de repli, Glyph = lettre de repli }. Inconnu : bloc-notes.
-- Menus pictos (T9 / T11) : pictogrammes du lot pictos par type (IMPL-PICTOS, table « Objectifs et missions »).
local MISSION_ICONS = {
	{ "variant", "obj_variantes", { 240, 186, 52 }, "V" },
	{ "rare", "obj_variantes", { 240, 186, 52 }, "R" },
	{ "species", "especes_rencontrees", { 196, 140, 70 }, "E" },
	{ "discover", "especes_rencontrees", { 196, 140, 70 }, "D" },
	{ "capture", "especes_capturees", { 104, 200, 84 }, "C" },
	{ "crate", "caisse", { 236, 142, 44 }, "$" },
	{ "coins", "piece", { 255, 206, 64 }, "$" },
	{ "explore", "explorations", { 110, 170, 80 }, "E" },
	{ "distance", "obj_courir", { 70, 150, 222 }, "m" },
	{ "survive", "coeur", { 214, 64, 54 }, "s" },
	{ "swaps", "obj_sauter", { 146, 92, 206 }, "S" },
	{ "jumps", "obj_sauter", { 146, 92, 206 }, "S" },
	{ "upgrade", "niveau_habitat", { 104, 200, 84 }, "Z" },
	{ "dailies", "succes", { 52, 104, 176 }, "M" },
	{ "bonus", "coffre_ferme", { 240, 186, 52 }, "B" },
	{ "boss", "boss_crane", { 240, 186, 52 }, "B" },
}
function MenuStyle.missionIcon(id)
	local s = type(id) == "string" and string.lower(id) or ""
	for _, e in ipairs(MISSION_ICONS) do
		if string.find(s, e[1], 1, true) then
			return { Image = e[2], Color = e[3], Glyph = e[4], Key = e[1] }
		end
	end
	return { Image = "missions", Color = { 52, 104, 176 }, Glyph = "M", Key = "default" }
end

-- Rarete (Variants / Catalog : Common, Uncommon, Rare, Epic, Legendary) : gemme rarete_* et cadre de portrait cadre_*
-- (lot pictos). Le cadre est pose ~1,4 fois plus grand que le portrait (centre transparent de 60 %).
MenuStyle.RARITY = {
	Common = { Gem = "rarete_commun", Frame = "cadre_commun", Color = { 150, 156, 166 } },
	Uncommon = { Gem = "rarete_commun", Frame = "cadre_commun", Color = { 104, 200, 84 } },
	Rare = { Gem = "rarete_rare", Frame = "cadre_rare", Color = { 70, 150, 222 } },
	Epic = { Gem = "rarete_epique", Frame = "cadre_epique", Color = { 160, 90, 220 } },
	Legendary = { Gem = "rarete_legendaire", Frame = "cadre_legendaire", Color = { 240, 186, 52 } },
}
MenuStyle.FRAME_SCALE = 1.4
function MenuStyle.rarity(r)
	return MenuStyle.RARITY[r] or MenuStyle.RARITY.Common
end

-- Pictogramme d'un avantage d'habitat (HabitatPerks.levels(id)[n] : Slot + Effects) : eclair (vitesse), aimant,
-- grand lasso, saut, bouclier (casse, resistance), sac de pieces, coffre (caisses), billet, variantes, sablier (colere).
local PERK_POWER = {
	LateralSpeed = "perk_eclair",
	StartBoost = "perk_eclair",
	LeapSprint = "perk_eclair",
	ChargeOnLand = "perk_eclair",
	HighJump = "perk_saut",
	DiveSteady = "perk_saut",
	BreakWood = "perk_bouclier",
	BreakObstacle = "perk_bouclier",
	ChargeBreak = "perk_bouclier",
	WaterCrossing = "perk_bouclier",
	SmashRocks = "perk_bouclier",
	SafeCollision = "perk_bouclier",
	BigPunch = "perk_bouclier",
	EatAnything = "perk_bouclier",
	EatSameSpecies = "perk_bouclier",
	CoinBonus = "perk_sac_pieces",
	CrateMult = "coffre_ferme",
}
local PERK_EFFECT = {
	{ "LassoRangeMult", "perk_lasso_grand" },
	{ "JumpDistanceMult", "perk_saut" },
	{ "AirMagnet", "perk_aimant" },
	{ "SmashObstacles", "perk_bouclier" },
	{ "CoinBonusAction", "perk_sac_pieces" },
	{ "CoinBonusPerRide", "perk_sac_pieces" },
	{ "TicketMult", "billet_zoo" },
	{ "SpawnMult", "especes_rencontrees" },
	{ "AngerBonusSeconds", "objectif_en_cours" },
	{ "AngerOnEatSeconds", "objectif_en_cours" },
	{ "RareMult", "obj_variantes" },
	{ "ExtraRareVariants", "obj_variantes" },
}
local PERK_SLOT = {
	Magnet = "perk_aimant",
	Coins = "perk_sac_pieces",
	Tickets = "billet_zoo",
	Spawn = "especes_rencontrees",
	Anger = "objectif_en_cours",
	EatAnger = "objectif_en_cours",
	RareMult = "obj_variantes",
	RareVariant = "obj_variantes",
	Smash = "perk_bouclier",
	Bonus = "coffre_ferme",
	Power = "perk_eclair",
	PowerUp = "perk_eclair",
}
function MenuStyle.perkIcon(entry)
	if type(entry) ~= "table" then
		return "etoile"
	end
	local e = type(entry.Effects) == "table" and entry.Effects or {}
	if e.PowerKind and PERK_POWER[e.PowerKind] then
		return PERK_POWER[e.PowerKind]
	end
	for _, pair in ipairs(PERK_EFFECT) do
		if e[pair[1]] ~= nil then
			return pair[2]
		end
	end
	return PERK_SLOT[entry.Slot] or "etoile"
end

-- Etats vides illustres : titre commun « Rien pour le moment », une ligne propre au panneau, une icone.
MenuStyle.EMPTY_TITLE = "Rien pour le moment"
MenuStyle.EMPTY = {
	missions = { Line = "De nouvelles missions arrivent bientôt.", Image = "missions" },
	habitats = { Line = "Capture une espèce pour ouvrir son habitat.", Image = "zoo_maison" },
	album = { Line = "Va en course pour remplir l’album !", Image = "album" },
	shop = { Line = "La boutique revient bientôt.", Image = "boutique" },
	crates = { Line = "Valide un niveau pour gagner une caisse.", Image = "caisse" },
	history = { Line = "Tes niveaux validés apparaîtront ici.", Image = "trophee" },
	skins = { Line = "La boutique propose des skins.", Image = "pot_peinture" },
	calendar = { Line = "Chargement du calendrier…", Image = "calendrier" },
}
function MenuStyle.empty(kind)
	local e = MenuStyle.EMPTY[kind] or { Line = "", Image = "question" }
	return { Title = MenuStyle.EMPTY_TITLE, Line = e.Line, Image = e.Image }
end

-- Consignes courtes selon l'appareil (Pc / Touch / Pad), une ligne chacune.
MenuStyle.HINTS = {
	Open = { Pc = "Clique sur une carte", Touch = "Touche une carte", Pad = "A : ouvrir" },
	Scroll = { Pc = "Molette : faire défiler", Touch = "Glisse pour faire défiler", Pad = "Stick : faire défiler" },
	Back = { Pc = "Échap : fermer", Touch = "Touche la croix pour fermer", Pad = "B : fermer" },
	Claim = { Pc = "Clique sur RÉCLAMER", Touch = "Touche RÉCLAMER", Pad = "A : réclamer" },
	Filter = { Pc = "Clique sur une île", Touch = "Touche une île", Pad = "LB / RB : changer d’île" },
}
function MenuStyle.hint(key, kind)
	local e = MenuStyle.HINTS[key]
	if not e then
		return nil
	end
	if kind ~= "Pc" and kind ~= "Touch" and kind ~= "Pad" then
		kind = "Pc"
	end
	return e[kind] or e.Pc
end

-- Largeur prudente d'un texte (police grasse arrondie, contour compris) : 0,62 x taille par caractere.
function MenuStyle.textWidth(text, size)
	local n = utf8.len(tostring(text or "")) or #tostring(text or "")
	return math.ceil(n * finite(size, 16) * 0.62)
end

-- Rectangles d'une LIGNE de liste (mission, caisse...) de largeur w (pixels, repere de la ligne).
-- opts = { icon = true, button = true, reward = true, stars = n (sur 3), buttonW = n, textSize = n } ; h = hauteur
-- souhaitee. Ligne large : [icone] [titre (+etoiles) / barre n/N] [recompense] [bouton].
-- Ligne etroite (telephone) : trois etages [icone][titre sur 2 lignes] / [etoiles][barre n/N] / [recompense][bouton] ;
-- la hauteur grandit (out.H, a utiliser par l'appelant). Jamais de chevauchement ni de debordement ; bouton >= 44 x 96.
function MenuStyle.rowRects(w, h, opts)
	opts = type(opts) == "table" and opts or {}
	w = math.max(240, math.floor(finite(w, 320)))
	h = math.max(64, math.floor(finite(h, 84)))
	local pad = MenuStyle.PAD
	local ts = math.max(MenuStyle.MIN_TEXT, math.floor(finite(opts.textSize, MenuStyle.MIN_TEXT)))
	local hasButton = opts.button ~= false
	local hasReward = opts.reward ~= false
	local nStars = math.floor(finite(tonumber(opts.stars), 0)) > 0 and 3 or 0 -- 3 etoiles dessinees (allumees ou non)
	local bw = math.floor(finite(opts.buttonW, 0))
	if bw <= 0 then
		bw = math.clamp(math.floor(w * 0.28), 96, 180)
	end
	local iconS = opts.icon ~= false and math.min(64, math.max(36, math.floor(w * 0.15))) or 0
	local x = pad + (iconS > 0 and iconS + pad or 0)
	local right = w - pad - (hasButton and bw + pad or 0)
	local narrow = (right - x) < 380 -- titre + recompense + etoiles cote a cote : il faut de la place
	local bh = Theme.MinTouch
	local out = { Narrow = narrow, W = w }
	if narrow then
		local s = math.min(iconS, 48)
		x = pad + (s > 0 and s + pad or 0)
		local titleH = math.ceil(2 * ts * 1.1) + 4
		local barH = math.max(16, ts + 2)
		out.Title = { x = x, y = pad, w = w - x - pad, h = titleH }
		if s > 0 then
			out.Icon = { x = pad, y = pad, w = s, h = s }
		end
		local y2 = pad + titleH + 4
		local bx = pad
		if nStars > 0 then
			out.StarSize = 16
			out.Stars = { x = pad, y = y2 + math.floor((barH - 16) / 2), w = nStars * 18, h = 16 }
			bx = pad + nStars * 18 + 6
		end
		out.Bar = { x = bx, y = y2, w = w - bx - pad, h = barH }
		local y3 = y2 + barH + 6
		local rewardRight = w - pad
		if hasButton then
			out.Button = { x = w - pad - bw, y = y3, w = bw, h = bh }
			rewardRight = out.Button.x - pad
		end
		if hasReward then
			out.Reward =
				{ x = pad, y = y3 + math.floor((bh - (ts + 8)) / 2), w = math.max(40, rewardRight - pad), h = ts + 8 }
		end
		out.H = math.max(h, y3 + (hasButton and bh or ts + 8) + pad)
		return out
	end
	out.H = h
	if iconS > 0 then
		local s = math.min(iconS, h - 2 * pad)
		out.Icon = { x = pad, y = math.floor((h - s) / 2), w = s, h = s }
	end
	if hasButton then
		bh = math.max(Theme.MinTouch, math.min(52, h - 2 * pad))
		out.Button = { x = w - pad - bw, y = math.floor((h - bh) / 2), w = bw, h = bh }
	end
	if hasReward then
		local rw = math.clamp(math.floor((right - x) * 0.3), 80, 150)
		out.Reward = { x = right - rw, y = pad, w = rw, h = h - 2 * pad }
		right = out.Reward.x - pad
	end
	local textW = math.max(40, right - x)
	local titleH = math.max(ts + 6, math.floor((h - 2 * pad) * 0.5))
	local barH = math.max(14, math.min(24, h - 2 * pad - titleH - 4))
	local starW = 0
	if nStars > 0 then
		local s = math.clamp(math.floor(textW * 0.3 / nStars) - 2, 10, math.min(18, titleH - 4))
		starW = nStars * (s + 2)
		out.StarSize = s
	end
	out.Title = { x = x, y = pad, w = math.max(20, textW - starW - (starW > 0 and 6 or 0)), h = titleH }
	if starW > 0 then
		out.Stars =
			{ x = x + textW - starW, y = pad + math.floor((titleH - out.StarSize) / 2), w = starW, h = out.StarSize }
	end
	out.Bar = { x = x, y = pad + titleH + 4, w = textW, h = barH }
	return out
end

-- Grille de vignettes : colonnes, taille de case ; minCell = largeur minimale d'une case.
function MenuStyle.grid(w, minCell, gap, maxCols)
	w = math.max(100, math.floor(finite(w, 360)))
	gap = math.floor(finite(gap, MenuStyle.GAP))
	local mc = math.max(60, math.floor(finite(minCell, 110)))
	local cols = math.max(1, math.floor((w + gap) / (mc + gap)))
	cols = math.min(cols, math.max(1, math.floor(finite(maxCols, 8))))
	local cell = math.floor((w - (cols - 1) * gap) / cols)
	return { Columns = cols, Cell = cell, Gap = gap }
end

-- Rectangles verifies : vrai si a et b ({x,y,w,h}) se recouvrent (bords communs exclus).
function MenuStyle.overlaps(a, b)
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

-- Vrai si r est entierement dans le cadre (0, 0, w, h).
function MenuStyle.inside(r, w, h)
	return r.x >= 0 and r.y >= 0 and r.x + r.w <= w and r.y + r.h <= h
end

return MenuStyle
