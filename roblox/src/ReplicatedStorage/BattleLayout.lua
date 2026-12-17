-- ModuleScript : ReplicatedStorage/Shared/BattleLayout   (refonte de la présentation du combat, vue face à face)
-- Module PUR (aucune instance Roblox, aucun require) : calcule la disposition de l'écran de combat à partir de la taille de la fenêtre et de la zone sûre :
--   * rectangles en pixels (et en échelle) de la carte de l'adversaire (haut à droite), de la carte du joueur (bas à gauche), du bandeau de journal (bas),
--     des 4 boutons d'action (bas à droite : Attaque, Spécial, Changer, Fuir), tous >= 44 px, jamais en dehors de la zone sûre, jamais superposés ;
--   * composition interne des cartes (nom, niveau, barre de PV, texte de PV, points d'état de l'équipe, pastilles de charge du spécial) ;
--   * scène 3D : positions des deux socles lumineux, caméra fixe en léger angle cadrée sur la zone libre entre les cartes, sable ou herbe selon le lieu ;
--   * textes et couleurs (PV « 260/260 », points d'état, charge du spécial 0..5, couleur de barre) et signaux d'animation tirés des événements du moteur ;
--   * plafond d'instances : estimation du coût de la scène, décor réduit pour rester sous MAX_INSTANCES (mobile : moins d'effets) ;
--   * états sous les cartes (pastilles), écran « Changer », flash du spécial, sons par action (Config.SOUNDS seulement), XP de fin (message du serveur seulement).
-- Ne lit que ce que le serveur envoie déjà (vue Battle.view, événements, payload « start »). Pas de += / -= / continue, pas de math.atan2 (lanceur lupa).
local BattleLayout = {}

BattleLayout.MAX_INSTANCES = 220 -- plafond de la scène (même plafond que HatchFx) ; l'intro (120) et les effets de type (80) ont leurs propres plafonds
BattleLayout.MIN_TOUCH = 44 -- cible tactile minimale (pixels)
BattleLayout.MARGIN = 8
BattleLayout.GAP = 6
BattleLayout.SPEED_BUTTON = 52 -- largeur des boutons de vitesse et de saut (hauteur 48)
BattleLayout.QUEUE_W, BattleLayout.QUEUE_H = 104, 28
BattleLayout.MAX_DOTS = 6 -- points d'état d'équipe par camp
BattleLayout.CHARGE_MAX = 5
BattleLayout.WIDE_MIN_WIDTH = 520 -- (historique) ; v3 : toute fenêtre en paysage (largeur > hauteur) prend la disposition large
-- Refonte v3 « façon Pokémon » (audit/REFONTE_V3_REFERENCES.md §3) : panneau adverse en haut à GAUCHE (le pet adverse est en haut à droite), panneau du joueur en bas à
-- DROITE juste au-dessus de la grille 2 x 2 des actions (le pet du joueur est en bas à gauche), une seule ligne de narration en bas à gauche.
BattleLayout.TOP_RESERVE = 58 -- bande du haut réservée aux boutons natifs de Roblox (menu, discussion) quand la zone sûre ne la retire pas déjà
BattleLayout.LOG_H = 48 -- bandeau de narration : une ligne d'état (12 px) + une ligne de message (16 px)
BattleLayout.TEXT_MAX = { pc = 32, mobile = 22 } -- plafonds de taille de texte (px) ; aucun texte de combat au-delà
BattleLayout.TEXT_COVER_MAX = 0.25 -- les panneaux de texte (2 cartes + narration) couvrent au plus 25 % de l'écran
BattleLayout.DEFAULT_VIEWPORT = { w = 640, h = 360 }
BattleLayout.MIN_VIEWPORT = { w = 240, h = 320 }

-- Couleurs propres à Chipe-Œufs (aucune reprise d'un autre jeu).
BattleLayout.PALETTE = {
	sand = { ground = { 226, 196, 132 }, rim = { 168, 134, 84 }, skyTop = { 255, 206, 150 }, skyBottom = { 255, 238, 205 }, deco = { 214, 196, 160 }, ambient = { 190, 170, 140 }, light = { 255, 240, 215 } },
	grass = { ground = { 112, 192, 94 }, rim = { 70, 140, 72 }, skyTop = { 136, 202, 255 }, skyBottom = { 218, 242, 255 }, deco = { 66, 158, 76 }, ambient = { 150, 175, 160 }, light = { 255, 252, 235 } },
}
BattleLayout.UI = {
	card = { 24, 38, 46 }, cardStroke = { 244, 232, 196 }, text = { 250, 247, 238 }, muted = { 176, 196, 200 },
	hp = { 91, 227, 125 }, hpWarn = { 255, 196, 60 }, hpLow = { 255, 99, 99 }, hpBack = { 52, 36, 44 },
	dotOn = { 91, 227, 125 }, dotOff = { 70, 78, 84 }, pipOn = { 255, 210, 63 }, pipOff = { 62, 58, 84 },
	attack = { 255, 159, 28 }, special = { 74, 163, 255 }, specialOff = { 70, 74, 86 }, swap = { 184, 120, 255 }, flee = { 255, 99, 99 },
	log = { 16, 26, 32 }, status = { 255, 226, 140 },
	darkText = { 14, 28, 18 }, lightText = { 244, 244, 252 }, fleeText = { 40, 8, 8 }, swapText = { 14, 20, 30 }, offText = { 220, 222, 232 },
	meChip = { 74, 163, 255 }, foeChip = { 255, 107, 107 },
	rowActive = { 58, 72, 86 }, specialFill = { 78, 88, 124 },
}
-- Couleur du socle lumineux par type (le type est « Nature » ou « Plante » selon la source).
BattleLayout.TYPE_COLOR = {
	Feu = { 255, 122, 61 }, Eau = { 66, 170, 255 }, Nature = { 96, 214, 98 }, Plante = { 96, 214, 98 }, Glace = { 150, 228, 255 }, Foudre = { 255, 224, 64 },
	Terre = { 196, 146, 90 }, Ciel = { 170, 190, 255 }, Ombre = { 160, 110, 210 }, ["Lumière"] = { 255, 244, 170 },
}
BattleLayout.NEUTRAL_COLOR = { 220, 220, 230 }

local function isNum(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function clamp(v, lo, hi)
	if v < lo then
		return lo
	elseif v > hi then
		return hi
	end
	return v
end

local function int(v, default)
	if isNum(v) then
		return math.floor(v)
	end
	return default
end

local function rect(x, y, w, h)
	return { x = x, y = y, w = w, h = h }
end

function BattleLayout.typeColor(typ)
	return BattleLayout.TYPE_COLOR[typ] or BattleLayout.NEUTRAL_COLOR
end

---------------------------------------------------------------- fenêtre, zone sûre

-- Taille de fenêtre assainie (valeurs invalides -> 640 x 360 ; minimum 240 x 320 : sous cette taille rien ne tient de toute façon).
function BattleLayout.viewport(vw, vh)
	local d, m = BattleLayout.DEFAULT_VIEWPORT, BattleLayout.MIN_VIEWPORT
	local w = isNum(vw) and vw > 0 and vw or d.w
	local h = isNum(vh) and vh > 0 and vh or d.h
	return math.floor(math.max(m.w, w)), math.floor(math.max(m.h, h))
end

-- Zone sûre { l, t, r, b } (pixels) assainie ; jamais plus de 25 % de la fenêtre par bord.
function BattleLayout.safe(raw, vw, vh)
	local s = type(raw) == "table" and raw or {}
	return {
		l = clamp(isNum(s.l) and s.l or 0, 0, vw * 0.25),
		t = clamp(isNum(s.t) and s.t or 0, 0, vh * 0.25),
		r = clamp(isNum(s.r) and s.r or 0, 0, vw * 0.25),
		b = clamp(isNum(s.b) and s.b or 0, 0, vh * 0.25),
	}
end

-- Composition interne d'une carte de largeur w : retourne des rectangles RELATIFS à la carte.
--   adversaire : ligne de contexte (étage / dresseur), ligne nom + niveau, barre de PV, points d'état.
--   joueur : ligne nom + niveau, barre de PV, texte « PV » + points d'état à droite, pastilles de charge.
-- v3 (panneaux de PV façon Pokémon, compacts) : ligne 1 = icône de type + nom + « Niv. N » ; ligne 2 = barre de PV colorée + points d'équipe à sa droite ;
-- joueur seulement, ligne 3 = PV chiffrés « 260/260 » + pastilles de charge du spécial. Adversaire 52 px de haut, joueur 64 px (le contexte « Dresseur · étage »
-- est dans le bandeau de narration, plus dans la carte).
BattleLayout.DOT_STEP = 11 -- espacement des points d'équipe (8 px + 3 px)
BattleLayout.PIP_STEP = 12 -- espacement des pastilles de charge (9 px + 3 px)
function BattleLayout.cardInner(w, isMe)
	local pad = 8
	local iw = math.max(40, w - 2 * pad)
	local out = { pad = pad }
	local dotsW = BattleLayout.MAX_DOTS * BattleLayout.DOT_STEP
	out.icon = rect(pad, 6, 20, 20)
	out.name = rect(pad + 24, 6, iw - 24 - 58, 20)
	out.level = rect(w - pad - 56, 6, 56, 20)
	out.bar = rect(pad, 31, iw - dotsW - 6, 10)
	out.dots = rect(w - pad - dotsW, 32, dotsW, 8)
	if isMe then
		out.h = 64
		out.hp = rect(pad, 44, iw - BattleLayout.CHARGE_MAX * BattleLayout.PIP_STEP - 8, 16)
		out.pips = rect(w - pad - BattleLayout.CHARGE_MAX * BattleLayout.PIP_STEP, 48, BattleLayout.CHARGE_MAX * BattleLayout.PIP_STEP, 9)
	else
		out.h = 52
		out.pips = nil
	end
	return out
end

---------------------------------------------------------------- disposition de l'écran

-- Disposition en pixels pour une fenêtre vw x vh et une zone sûre (optionnelle). Retourne :
--   { mode = "wide"|"narrow", vw, vh, safe, area = zone utile, foeCard, meCard, log, actions = { attack, special, swap, flee }, stage = zone libre pour les
--     créatures, swapTray = plateau des pets de réserve (au-dessus des boutons), cardW }
-- Le plateau de réserve (swapTray) recouvre le journal pendant qu'il est ouvert.
-- Garanties (testées sur une matrice d'appareils) : rectangles dans la zone utile, sans superposition, boutons >= MIN_TOUCH, coin haut gauche libre (boutons
-- natifs de Roblox : menu, discussion), carte adverse en haut à droite, carte du joueur en bas à gauche.
function BattleLayout.rects(vw, vh, safeIn)
	vw, vh = BattleLayout.viewport(vw, vh)
	local sf = BattleLayout.safe(safeIn, vw, vh)
	local m, gap = BattleLayout.MARGIN, BattleLayout.GAP
	local ax0, ay0 = sf.l + m, sf.t + m
	local ax1, ay1 = vw - sf.r - m, vh - sf.b - m
	local aw, ah = ax1 - ax0, ay1 - ay0
	local wide = vw > vh -- v3 : tout paysage (même un petit téléphone 480 x 360) garde les cartes dans les coins opposés aux pets
	local meI = BattleLayout.cardInner(100, true)
	local foeI = BattleLayout.cardInner(100, false)
	local out = { mode = wide and "wide" or "narrow", vw = vw, vh = vh, safe = sf, area = rect(ax0, ay0, aw, ah), actions = {} }
	local small = math.min(vw, vh) < 500 -- téléphone : boutons de 48 px ; écran plus grand : 56 px (action importante)
	local bh = small and BattleLayout.MIN_TOUCH + 4 or 56
	local sbh = BattleLayout.MIN_TOUCH + 4 -- vitesse, « Passer », plateau : 48 px (tiennent dans le bandeau de narration)
	local logH = BattleLayout.LOG_H
	-- bande du haut : boutons natifs de Roblox (en haut à gauche) ; la zone sûre peut déjà l'avoir retirée
	local top = ay0
	if sf.t < BattleLayout.TOP_RESERVE then
		top = math.max(ay0, BattleLayout.TOP_RESERVE)
	end
	out.small = small
	local bw, gw, gh
	if wide then
		local cardW = math.floor(clamp(vw * 0.3, 200, 300))
		bw = math.floor(clamp(vw * 0.15, 96, 180)) -- 180 x 56 au bureau, >= 96 x 48 sur téléphone
		gw, gh = 2 * bw + gap, 2 * bh + gap
		out.cardW = cardW
		out.fullLog = rect(ax0, ay1 - logH, aw - gw - gap, logH)
		local gx, gy = ax1 - gw, ay1 - gh
		out.actions.attack = rect(gx, gy, bw, bh)
		out.actions.special = rect(gx + bw + gap, gy, bw, bh)
		out.actions.swap = rect(gx, gy + bh + gap, bw, bh)
		out.actions.flee = rect(gx + bw + gap, gy + bh + gap, bw, bh)
		out.foeCard = rect(ax0, top, cardW, foeI.h)
		out.meCard = rect(ax1 - cardW, gy - gap - meI.h, cardW, meI.h)
	else -- portrait : grille 2 x 2 sur toute la largeur, au-dessus de la narration ; carte du joueur à droite au-dessus de la grille
		local cardW = math.floor(clamp(aw * 0.66, 200, 260))
		bw = math.floor((aw - gap) / 2)
		gw, gh = aw, 2 * bh + gap
		out.cardW = cardW
		out.fullLog = rect(ax0, ay1 - logH, aw, logH)
		local gy = out.fullLog.y - gap - gh
		out.actions.attack = rect(ax0, gy, bw, bh)
		out.actions.special = rect(ax0 + bw + gap, gy, aw - bw - gap, bh) -- la colonne de droite absorbe le pixel d'arrondi : grille collée au bord droit
		out.actions.swap = rect(ax0, gy + bh + gap, bw, bh)
		out.actions.flee = rect(ax0 + bw + gap, gy + bh + gap, aw - bw - gap, bh)
		out.foeCard = rect(ax0, top, cardW, foeI.h)
		out.meCard = rect(ax1 - cardW, gy - gap - meI.h, cardW, meI.h)
	end
	out.grid = rect(out.actions.attack.x, out.actions.attack.y, gw, gh)
	-- plateau de réserve (3 boutons) : il remplace le journal tant qu'il est ouvert (le journal est alors masqué) ; jamais sur les cartes ni sur les boutons
	local fl = out.fullLog
	out.swapTray = rect(fl.x, fl.y + math.floor((fl.h - sbh) / 2), fl.w, sbh)
	local sb = BattleLayout.SPEED_BUTTON
	local by = fl.y + math.floor((fl.h - sbh) / 2)
	out.skip = rect(fl.x + fl.w - sb, by, sb, sbh) -- « Passer l'animation » (visible dès le 2e combat vu)
	out.speed = rect(fl.x + fl.w - 2 * sb - gap, by, sb, sbh) -- vitesse 1x / 2x / 3x
	out.log = rect(fl.x, fl.y, fl.w - 2 * sb - 2 * gap, fl.h)
	-- ordre du tour : 3 pastilles sous la carte adverse (l'étiquette « Ordre ▸ » occupe les 62 px de gauche)
	out.queue = rect(out.foeCard.x + 62, out.foeCard.y + out.foeCard.h + 4, BattleLayout.QUEUE_W, BattleLayout.QUEUE_H)
	if wide then -- cartes dans les coins opposés aux pets : la scène occupe toute la hauteur au-dessus de la narration
		out.stage = rect(0, ay0, vw, math.max(40, out.fullLog.y - ay0))
	else -- cartes empilées : la scène occupe l'espace libre entre elles
		local st = out.queue.y + out.queue.h + 4
		out.stage = rect(0, st, vw, math.max(40, out.meCard.y - st))
	end
	return out
end

-- Part de l'écran couverte par les panneaux de TEXTE du combat (carte adverse, carte du joueur, narration) : jamais plus de TEXT_COVER_MAX (testé sur la matrice).
function BattleLayout.textCoverage(R)
	if type(R) ~= "table" or type(R.foeCard) ~= "table" or not isNum(R.vw) or not isNum(R.vh) or R.vw <= 0 or R.vh <= 0 then
		return 0
	end
	local a = 0
	for _, r in ipairs({ R.foeCard, R.meCard, R.fullLog or R.log }) do
		a = a + r.w * r.h
	end
	return a / (R.vw * R.vh)
end

-- Taille de texte (px) d'un rôle, plafonnée : TEXT_MAX.pc (32) au bureau, TEXT_MAX.mobile (22) sur téléphone. Rôles : name (nom du pet), level, hp, button, log, status,
-- popup (dégâts), message (efficacité), title. Rôle inconnu : corps (14 / 16).
BattleLayout.TEXT_ROLES = {
	name = { 16, 18 }, level = { 13, 14 }, hp = { 14, 16 }, button = { 16, 18 }, log = { 16, 18 }, status = { 12, 13 }, popup = { 18, 20 }, message = { 14, 16 }, title = { 20, 28 },
}
function BattleLayout.textSize(role, small)
	local t = BattleLayout.TEXT_ROLES[role] or { 14, 16 }
	local v = small == true and t[1] or t[2]
	local cap = small == true and BattleLayout.TEXT_MAX.mobile or BattleLayout.TEXT_MAX.pc
	return math.min(v, cap)
end

-- Rectangle en fractions de la fenêtre : { sx, sy, sw, sh } (pour les positions et tailles en échelle).
function BattleLayout.toScale(r, vw, vh)
	vw, vh = BattleLayout.viewport(vw, vh)
	return { sx = r.x / vw, sy = r.y / vh, sw = r.w / vw, sh = r.h / vh }
end

-- Deux rectangles se recouvrent-ils ? (bords qui se touchent = non)
function BattleLayout.overlap(a, b)
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

---------------------------------------------------------------- scène 3D (socles, caméra, décor)

local function vec(x, y, z)
	return { x = x, y = y, z = z }
end

-- Lieu du combat -> « sand » (colisée : duel, classé enregistré, classé en direct) ou « grass » (arène PvE : tour, PNJ). Inconnu -> herbe.
function BattleLayout.mode(p)
	local t = type(p) == "table" and p or {}
	if t.duel == true then
		return "duel"
	elseif t.live == true then
		return "live"
	elseif t.pvp == true then
		return "pvp"
	elseif t.npc == true then
		return "npc"
	end
	return "tower"
end

-- « Fuir » : un appui là où l'abandon ne coûte rien (tour, PNJ : simple défaite sans perte), deux appuis là où il coûte (duel : forfait ; classé
-- enregistré : trophées perdus ; classé en direct : forfait). Mode inconnu -> deux appuis (prudence). Accepte un mode ou un message « start ».
function BattleLayout.fleeNeedsConfirm(modeOrPayload)
	local mode = modeOrPayload
	if type(modeOrPayload) == "table" then
		mode = BattleLayout.mode(modeOrPayload)
	end
	if mode == "tower" or mode == "npc" then
		return false
	end
	return true
end

function BattleLayout.ground(modeOrPayload)
	local mode = modeOrPayload
	if type(modeOrPayload) == "table" then
		mode = BattleLayout.mode(modeOrPayload)
	end
	if mode == "duel" or mode == "live" or mode == "pvp" or mode == "colisee" then
		return "sand"
	end
	return "grass"
end

function BattleLayout.palette(ground)
	return BattleLayout.PALETTE[ground] or BattleLayout.PALETTE.grass
end

-- Projection sténopé (pure) d'un point du monde { x, y, z } par la caméra de la scène `sc` (eye, target, fov vertical) : abscisse et ordonnée écran en pixels,
-- profondeur (> 0 devant la caméra). Même convention que CFrame.lookAt (droite = avant x haut du monde).
function BattleLayout.project(sc, vw, vh, p)
	local fx, fy, fz = sc.target.x - sc.eye.x, sc.target.y - sc.eye.y, sc.target.z - sc.eye.z
	local fl = math.sqrt(fx * fx + fy * fy + fz * fz)
	if fl < 1e-9 then
		return 0, 0, 0
	end
	fx, fy, fz = fx / fl, fy / fl, fz / fl
	local rx, rz = -fz, fx
	local rl = math.sqrt(rx * rx + rz * rz)
	if rl < 1e-9 then
		return 0, 0, 0
	end
	rx, rz = rx / rl, rz / rl
	local ux, uy, uz = -rz * fy, rz * fx - rx * fz, rx * fy
	local ul = math.sqrt(ux * ux + uy * uy + uz * uz)
	ux, uy, uz = ux / ul, uy / ul, uz / ul
	local vx, vy, vz = p.x - sc.eye.x, p.y - sc.eye.y, p.z - sc.eye.z
	local z = vx * fx + vy * fy + vz * fz
	local x = vx * rx + vz * rz
	local y = vx * ux + vy * uy + vz * uz
	if z <= 1e-6 then
		return -1e6, -1e6, z
	end
	local th = math.tan(math.rad(sc.fov / 2))
	return (x / (z * th * (vw / vh)) + 1) / 2 * vw, (1 - y / (z * th)) / 2 * vh, z
end

-- v3 « façon Pokémon » : caméra fixe de 3/4, décalée de YAW degrés vers le pet du joueur (on voit son pet de 3/4 dos, l'adversaire de 3/4 face), élévation
-- ELEVATION, champ de vision FOV. PET_TOP = hauteur au-dessus du sol prise en compte pour le cadrage (socle 0,9 + pet de combat MODEL_MAX_H).
BattleLayout.CAMERA = { fov = 40, elevation = 15, yawWide = 22, yawNarrow = 8, petTop = 5 }
-- Taille apparente maximale d'un pet (fraction de la hauteur d'écran, du socle au sommet d'un pet de MODEL_MAX_H) : joueur au premier plan 30 %, adversaire 22 %.
BattleLayout.PET_SCREEN = { me = 0.3, foe = 0.22 }

local function placeCam(sc, d, tx, ty, tz)
	local el, yaw = math.rad(sc.elevation), math.rad(sc.yaw)
	local hz = d * math.cos(el)
	sc.target = vec(tx, ty, tz)
	sc.eye = vec(tx - math.sin(yaw) * hz, ty + d * math.sin(el), tz + math.cos(yaw) * hz)
	sc.distance = d
end

local function inRect(x, y, r)
	return x > r.x and x < r.x + r.w and y > r.y and y < r.y + r.h
end

-- Cadre la caméra à la distance d : recentre la cible (4 passes) pour que la boîte englobante des deux pets soit au centre de la zone libre, puis dit si tout tient
-- (socles et sommets des pets dans la zone libre à 4 px près, centre de chaque pet hors des cartes et de la grille d'actions).
local function frameAt(sc, r, d)
	local vw, vh = r.vw, r.vh
	local th = math.tan(math.rad(sc.fov / 2))
	local yaw = math.rad(sc.yaw)
	local box = { x = r.area.x, y = r.stage.y, w = r.area.w, h = r.stage.h }
	local pts = {}
	for _, P in ipairs({ sc.me, sc.foe }) do
		local p = sc.pedestal
		pts[#pts + 1] = vec(P.x - p, 0, P.z)
		pts[#pts + 1] = vec(P.x + p, 0, P.z)
		pts[#pts + 1] = vec(P.x, 0, P.z - p)
		pts[#pts + 1] = vec(P.x, 0, P.z + p)
		pts[#pts + 1] = vec(P.x - 1.6, sc.petTop, P.z)
		pts[#pts + 1] = vec(P.x + 1.6, sc.petTop, P.z)
	end
	local tx, ty, tz = 0, sc.center.y, 0
	local x0, y0, x1, y1, bad
	for _ = 1, 4 do
		placeCam(sc, d, tx, ty, tz)
		x0, y0, x1, y1, bad = 1e9, 1e9, -1e9, -1e9, false
		for _, q in ipairs(pts) do
			local px, py, pz = BattleLayout.project(sc, vw, vh, q)
			if pz <= 0.5 then
				bad = true
			end
			x0, y0, x1, y1 = math.min(x0, px), math.min(y0, py), math.max(x1, px), math.max(y1, py)
		end
		if bad then
			return false
		end
		local dx = (x0 + x1) / 2 - (box.x + box.w / 2)
		local dy = (y0 + y1) / 2 - (box.y + box.h / 2)
		local wx = dx / vw * 2 * d * th * (vw / vh)
		tx, tz = tx + math.cos(yaw) * wx, tz + math.sin(yaw) * wx
		ty = ty - dy / vh * 2 * d * th
	end
	placeCam(sc, d, tx, ty, tz)
	x0, y0, x1, y1 = 1e9, 1e9, -1e9, -1e9
	for _, q in ipairs(pts) do
		local px, py = BattleLayout.project(sc, vw, vh, q)
		x0, y0, x1, y1 = math.min(x0, px), math.min(y0, py), math.max(x1, px), math.max(y1, py)
	end
	local m = 4
	if x0 < box.x + m or x1 > box.x + box.w - m or y0 < box.y + m or y1 > box.y + box.h - m then
		return false
	end
	for side, P in ipairs({ sc.me, sc.foe }) do
		local _, yTop = BattleLayout.project(sc, vw, vh, vec(P.x, sc.petTop, P.z))
		local _, yFoot = BattleLayout.project(sc, vw, vh, vec(P.x, 0.9, P.z))
		if (yFoot - yTop) > vh * (side == 1 and BattleLayout.PET_SCREEN.me or BattleLayout.PET_SCREEN.foe) then -- jamais un pet géant : au plus 30 % / 22 % de la hauteur
			return false
		end
		local cx, cy = BattleLayout.project(sc, vw, vh, vec(P.x, sc.petTop / 2, P.z))
		if inRect(cx, cy, r.foeCard) or inRect(cx, cy, r.meCard) or inRect(cx, cy, r.grid) then
			return false
		end
		if side == 1 and r.mode == "wide" and cx > vw / 2 then
			return false
		end
	end
	return true
end

-- Scène : socles (rayon `pedestal`) face à face à ~14 studs, caméra fixe de 3/4 (CAMERA). La distance est la PLUS PETITE qui fait tenir les deux socles et leurs pets
-- dans la zone libre (`stage` de rects) sans qu'un pet soit caché par une carte : les pets sont aussi grands que possible, jamais coupés. Recherche dichotomique
-- (déterministe, ~60 projections par passe) puis repli linéaire. Coordonnées en studs.
function BattleLayout.scene(vw, vh, safeIn, ground)
	local r = BattleLayout.rects(vw, vh, safeIn)
	local narrow = r.mode == "narrow"
	local C = BattleLayout.CAMERA
	local sc = { ground = ground == "sand" and "sand" or "grass", fov = C.fov, pedestal = 3.2, elevation = C.elevation, yaw = narrow and C.yawNarrow or C.yawWide, petTop = C.petTop }
	local spread, depth = narrow and 4.5 or 6.5, narrow and 4 or 2
	sc.me = vec(-spread, 0, depth)
	sc.foe = vec(spread, 0, -depth)
	sc.center = vec(0, 2, 0)
	local lo, hi = 10, 120
	if not frameAt(sc, r, hi) then
		frameAt(sc, r, hi)
	else
		for _ = 1, 16 do
			local mid = (lo + hi) / 2
			if frameAt(sc, r, mid) then
				hi = mid
			else
				lo = mid
			end
		end
		local d = hi
		while d < 120 and not frameAt(sc, r, d) do
			d = d + 1
		end
		if not frameAt(sc, r, d) then
			frameAt(sc, r, 120)
		end
	end
	sc.distance = clamp(sc.distance, 10, 120)
	sc.stage = r.stage
	return sc
end

-- Point de l'écran (pixels) au-dessus de chaque pet : 1 = joueur, 2 = adversaire. Projection pure de la caméra calculée (repli quand la caméra de la scène ne sait pas
-- projeter).
function BattleLayout.anchor(side, vw, vh, safeIn)
	local sc = BattleLayout.scene(vw, vh, safeIn, "grass")
	local P = side == 1 and sc.me or sc.foe
	local w, h = BattleLayout.viewport(vw, vh)
	local x, y = BattleLayout.project(sc, w, h, vec(P.x, sc.petTop * 0.7, P.z))
	return { x = x, y = y }
end

---------------------------------------------------------------- textes, couleurs, états

function BattleLayout.hpFraction(u)
	if type(u) ~= "table" or not isNum(u.hp) or not isNum(u.maxHp) or u.maxHp <= 0 then
		return 0
	end
	return clamp(u.hp / u.maxHp, 0, 1)
end

-- « 260/260 » (entiers, jamais négatif, jamais au-dessus du maximum).
function BattleLayout.hpText(u)
	if type(u) ~= "table" then
		return "0/0"
	end
	local max = math.max(0, int(u.maxHp, 0))
	local hp = clamp(int(u.hp, 0), 0, max)
	return hp .. "/" .. max
end

-- Vert au-dessus de 50 %, ambre jusqu'à 25 %, rouge en dessous.
function BattleLayout.hpColor(frac)
	local U = BattleLayout.UI
	local f = isNum(frac) and frac or 0
	if f > 0.5 then
		return U.hp
	elseif f > 0.25 then
		return U.hpWarn
	end
	return U.hpLow
end

-- Niveau affiché : « Niv. 7 » (au moins 1 ; 1 si le serveur ne l'envoie pas).
function BattleLayout.levelText(u)
	local lv = 1
	if type(u) == "table" and isNum(u.level) then
		lv = clamp(math.floor(u.level), 1, 999)
	end
	return "Niv. " .. lv
end

-- Points d'état de l'équipe : un point par pet (plein = vivant), au plus MAX_DOTS. `active` (indice du pet au combat) est marqué pour l'affichage.
function BattleLayout.teamDots(side)
	local dots = {}
	local units = type(side) == "table" and type(side.units) == "table" and side.units or {}
	local active = type(side) == "table" and isNum(side.active) and math.floor(side.active) or 1
	for i = 1, math.min(#units, BattleLayout.MAX_DOTS) do
		local u = units[i]
		local alive = type(u) == "table" and isNum(u.hp) and u.hp > 0
		dots[i] = { alive = alive == true, active = i == active }
	end
	return dots
end

function BattleLayout.aliveCount(side)
	local n = 0
	for _, d in ipairs(BattleLayout.teamDots(side)) do
		if d.alive then
			n = n + 1
		end
	end
	return n
end

-- Pastilles de charge du spécial : { true, true, false, false, false } pour 2/5 ; `ready` à 5/5.
function BattleLayout.chargePips(charge, max)
	local mx = isNum(max) and clamp(math.floor(max), 1, 10) or BattleLayout.CHARGE_MAX
	local c = isNum(charge) and clamp(math.floor(charge), 0, mx) or 0
	local pips = {}
	for i = 1, mx do
		pips[i] = i <= c
	end
	return { pips = pips, charge = c, max = mx, ready = c >= mx }
end

-- Bouton « Spécial » : texte « Spécial 3/5 », prêt ou non. `ss` = BattleUi.specialState (module existant, réutilisé : jamais dupliqué) ; sans charge (moteur du lot 8) :
-- le texte de recharge de `ss` est conservé.
function BattleLayout.specialButton(ss)
	local s = type(ss) == "table" and ss or {}
	local info = BattleLayout.chargePips(s.charge, s.max)
	return { text = type(s.text) == "string" and s.text or ("Spécial " .. info.charge .. "/" .. info.max), ready = s.ready == true, charge = info.charge, max = info.max }
end

-- Réserve : pets du camp (hors actif) avec PV, pour le plateau « Changer » : { { index, alive, hp, maxHp, p } }.
function BattleLayout.bench(side)
	local out = {}
	local units = type(side) == "table" and type(side.units) == "table" and side.units or {}
	local active = type(side) == "table" and isNum(side.active) and math.floor(side.active) or 1
	for i, u in ipairs(units) do
		if i ~= active and type(u) == "table" then
			out[#out + 1] = { index = i, alive = isNum(u.hp) and u.hp > 0, hp = clamp(int(u.hp, 0), 0, 9999999), maxHp = int(u.maxHp, 0), p = u.p }
		end
	end
	return out
end

-- Efficacité de type : texte court, icône (jamais la couleur seule), couleur du nombre de dégâts. Seuils identiques à BattleUi.EFFICACY / TypeFx.efficacy.
--   super (x1,5 et plus) : vert + « ▲ » ; bon (x1,2) : vert clair + « ▲ » ; neutre : gris clair, aucun texte ; peu efficace (x0,95 et moins) : rouge pâle + « ▼ ».
function BattleLayout.efficacy(mul)
	local U = BattleLayout.UI
	local neutral = { kind = "neutral", text = nil, icon = "", rgb = { 214, 218, 224 } }
	if not isNum(mul) or mul <= 0 then
		return neutral
	end
	if mul >= 1.5 - 1e-9 then
		return { kind = "super", text = "Super efficace !", icon = "▲", rgb = { 96, 232, 120 } }
	elseif mul >= 1.2 - 1e-9 then
		return { kind = "good", text = "Efficace", icon = "▲", rgb = { 160, 236, 130 } }
	elseif mul <= 0.7 + 1e-9 then
		return { kind = "resist", text = "Pas très efficace…", icon = "▼", rgb = { 255, 150, 150 } }
	elseif mul <= 0.95 + 1e-9 then
		return { kind = "weak", text = "Peu efficace", icon = "▼", rgb = { 255, 176, 160 } }
	end
	return neutral
end

-- Signal d'animation tiré d'un événement du moteur (côté 1 = joueur, y compris en duel : la vue miroir est déjà appliquée par le serveur) :
--   { anim = "attack"|"heal"|"guard"|"swap"|"ko"|nil, actor = 1|2, target = 1|2, message = { text, rgb, icon } | nil (type : affiché AVANT le nombre),
--     popup = { text, rgb, side } | nil (nombre de dégâts : couleur par efficacité + icône) }
function BattleLayout.cue(ev)
	if type(ev) ~= "table" or (ev.side ~= 1 and ev.side ~= 2) then
		return nil
	end
	local actor = ev.side
	local foe = actor == 1 and 2 or 1
	local U = BattleLayout.UI
	if ev.t == "hit" then
		local dmg = isNum(ev.dmg) and math.max(0, math.floor(ev.dmg)) or 0
		local ef = BattleLayout.efficacy(ev.mul)
		local sp = ev.special == true
		local msg = ef.text and { text = ef.text, rgb = ef.rgb, icon = ef.icon } or nil
		return { anim = "attack", actor = actor, target = foe, special = sp, message = msg, kind = ef.kind,
			popup = { text = "-" .. dmg .. (ef.icon ~= "" and (" " .. ef.icon) or "") .. (sp and " ✨" or ""), rgb = ef.rgb, side = foe } }
	elseif ev.t == "heal" then
		local amount = isNum(ev.amount) and math.max(0, math.floor(ev.amount)) or 0
		return { anim = "heal", actor = actor, target = actor, popup = { text = "+" .. amount .. " ♥", rgb = U.hp, side = actor } }
	elseif ev.t == "guard" then
		return { anim = "guard", actor = actor, target = actor }
	elseif ev.t == "swap" then
		return { anim = "swap", actor = actor, target = actor }
	elseif ev.t == "ko" then
		return { anim = "ko", actor = actor, target = actor }
	elseif ev.t == "splash" then
		local dmg = isNum(ev.dmg) and math.max(0, math.floor(ev.dmg)) or 0
		return { anim = "attack", actor = actor, target = foe, popup = { text = "-" .. dmg .. " ⚡", rgb = { 255, 224, 64 }, side = foe } }
	end
	return nil
end

---------------------------------------------------------------- animations : PV qui défilent, cadence, vitesse, ordre du tour

BattleLayout.HP_ROLL_SECONDS = 0.5
BattleLayout.MAX_ANIM = 1.2 -- aucune animation ne dépasse 1,2 s (à vitesse 1x) : jamais de temps mort
BattleLayout.SPEEDS = { 1, 2, 3 }

-- Valeur de PV affichée à l'instant a (0..1) d'un défilement de `from` vers `to` : ralentissement progressif (cubique), extrémités exactes, jamais de dépassement.
function BattleLayout.hpRoll(from, to, a)
	local f = isNum(from) and from or 0
	local t = isNum(to) and to or f
	local k = isNum(a) and clamp(a, 0, 1) or 1
	local e = 1 - (1 - k) * (1 - k) * (1 - k)
	return f + (t - f) * e
end

-- Entier affiché pendant le défilement (arrondi vers le bas en descente, vers le haut en montée : le chiffre n'atteint la cible qu'à la fin).
function BattleLayout.hpRollInt(from, to, a)
	local v = BattleLayout.hpRoll(from, to, a)
	local f = isNum(from) and from or 0
	local t = isNum(to) and to or f
	if t < f then
		return math.max(math.floor(t), math.ceil(v - 1e-9))
	end
	return math.min(math.floor(t), math.floor(v + 1e-9))
end

function BattleLayout.speedNext(cur)
	local n = isNum(cur) and math.floor(cur) or 1
	if n >= 3 then
		return 1
	elseif n < 1 then
		return 1
	end
	return n + 1
end
function BattleLayout.speedLabel(speed)
	return (isNum(speed) and clamp(math.floor(speed), 1, 3) or 1) .. "×"
end

-- Durée réelle d'une animation de base `seconds` (secondes) à la vitesse `speed` : jamais plus de MAX_ANIM, divisée par la vitesse (1x, 2x, 3x).
function BattleLayout.animSeconds(seconds, speed)
	local sp = isNum(speed) and clamp(speed, 1, 3) or 1
	local base = isNum(seconds) and clamp(seconds, 0, BattleLayout.MAX_ANIM) or 0
	return base / sp
end

-- « Passer l'animation » : TOUJOURS proposé (retours Studio 4, 2026-12-17 : « les animations ne doivent jamais bloquer le combat »). Avant : caché au
-- premier combat vu. `seen` reste accepté (compatibilité des appelants) mais n'est plus une condition.
function BattleLayout.skipAvailable(seen)
	return true
end

-- Délai maximal (s) pendant lequel une action du joueur peut être retenue par l'affichage après la fin d'un coup : 0 (les boutons du combat ne dépendent
-- jamais des animations ; seules l'intro, au plus IntroPlan.SKIP_AFTER avant d'être passable d'un toucher, et la fin du combat les masquent).
BattleLayout.INPUT_BLOCK_MAX = 1
-- Les boutons d'action acceptent-ils un appui ? state = { dimmed, over, introUntil, now } : seuls l'écran de fin (dimmed / over) et l'intro encore non passable
-- bloquent ; une animation en cours (busyUntil) ne bloque JAMAIS (un nouveau tour termine aussitôt les animations du précédent : scene.cues).
function BattleLayout.inputOpen(state)
	if type(state) ~= "table" then
		return true
	end
	if state.dimmed == true or state.over == true then
		return false
	end
	if isNum(state.introUntil) and isNum(state.now) and state.now < state.introUntil then
		return false
	end
	return true
end

-- Cadence d'un tour : instants (s) de chacun des `n` coups d'un tour (0,6 s d'écart à 1x), la durée totale reste <= 3 coups x 0,6 + MAX_ANIM.
function BattleLayout.cadence(n, speed)
	local count = isNum(n) and clamp(math.floor(n), 0, 8) or 0
	local out = {}
	for i = 1, count do
		out[i] = BattleLayout.animSeconds(0.6, speed) * (i - 1)
	end
	return out, (count > 0 and (BattleLayout.animSeconds(0.6, speed) * (count - 1) + BattleLayout.animSeconds(BattleLayout.MAX_ANIM, speed)) or 0)
end

-- Ordre du tour : qui agit en premier d'après les événements du dernier tour (premier événement d'action), sinon d'après la vitesse des créatures actives si la
-- vue la fournit, sinon le joueur. Retourne `n` côtés (1 = joueur, 2 = adversaire) en alternant : { 1, 2, 1 } ou { 2, 1, 2 }.
function BattleLayout.firstActor(events, view)
	if type(events) == "table" then
		for _, ev in ipairs(events) do
			if type(ev) == "table" and (ev.side == 1 or ev.side == 2) and (ev.t == "hit" or ev.t == "heal" or ev.t == "guard" or ev.t == "swap" or ev.t == "stunned" or ev.t == "discharge") then
				return ev.side
			end
		end
	end
	if type(view) == "table" and type(view.sides) == "table" then
		local a, b = view.sides[1], view.sides[2]
		local ua = type(a) == "table" and type(a.units) == "table" and a.units[a.active or 1] or nil
		local ub = type(b) == "table" and type(b.units) == "table" and b.units[b.active or 1] or nil
		if type(ua) == "table" and type(ub) == "table" and isNum(ua.spd) and isNum(ub.spd) and ub.spd > ua.spd then
			return 2
		end
	end
	return 1
end
function BattleLayout.turnQueue(events, view, n)
	local first = BattleLayout.firstActor(events, view)
	local other = first == 1 and 2 or 1
	local out = {}
	for i = 1, clamp(isNum(n) and math.floor(n) or 3, 1, 6) do
		out[i] = i % 2 == 1 and first or other
	end
	return out
end

---------------------------------------------------------------- fin de combat : progression, contraste

-- Progression vers le palier suivant : { name, next, nextName, percent } d'après le total de trophées et la liste triée Config.LEAGUES ({ name, min }).
function BattleLayout.leagueProgress(total, leagues)
	local t = isNum(total) and math.max(0, math.floor(total)) or 0
	local list = type(leagues) == "table" and leagues or {}
	local cur, nxt
	for _, lg in ipairs(list) do
		if type(lg) == "table" and isNum(lg.min) then
			if t >= lg.min then
				cur = lg
			elseif nxt == nil then
				nxt = lg
			end
		end
	end
	local pct = 100
	if nxt then
		local base = cur and cur.min or 0
		pct = math.floor(clamp((t - base) / math.max(1, nxt.min - base), 0, 1) * 100)
	end
	return { name = cur and cur.name or "", next = nxt and nxt.min or nil, nextName = nxt and nxt.name or nil, percent = pct, total = t }
end

local function lin(c)
	local v = c / 255
	if v <= 0.03928 then
		return v / 12.92
	end
	return ((v + 0.055) / 1.055) ^ 2.4
end
function BattleLayout.luminance(rgb)
	return 0.2126 * lin(rgb[1]) + 0.7152 * lin(rgb[2]) + 0.0722 * lin(rgb[3])
end
-- Rapport de contraste WCAG (1..21) entre deux couleurs { r, g, b }.
function BattleLayout.contrast(a, b)
	local la, lb = BattleLayout.luminance(a), BattleLayout.luminance(b)
	local hi, lo = math.max(la, lb), math.min(la, lb)
	return (hi + 0.05) / (lo + 0.05)
end
-- Couples (texte, fond) réellement affichés par la scène ; chacun doit atteindre 4,5:1 (testé).
function BattleLayout.textPairs()
	local U = BattleLayout.UI
	return {
		{ "nom, PV", U.text, U.card }, { "niveau, contexte", U.muted, U.card }, { "bandeau d'état", U.status, U.log }, { "journal", U.text, U.log },
		{ "Attaque", U.darkText, U.attack }, { "Spécial prêt", U.darkText, U.special }, { "Spécial en charge", U.offText, U.specialOff },
		{ "Changer", U.swapText, U.swap }, { "Fuir", U.fleeText, U.flee }, { "pet K.O.", U.offText, U.specialOff },
		{ "vitesse / saut", U.darkText, { 255, 226, 140 } },
		{ "super efficace", BattleLayout.efficacy(1.5).rgb, U.log }, { "efficace", BattleLayout.efficacy(1.25).rgb, U.log },
		{ "peu efficace", BattleLayout.efficacy(0.8).rgb, U.log }, { "pas très efficace", BattleLayout.efficacy(0.6).rgb, U.log }, { "neutre", BattleLayout.efficacy(1).rgb, U.log },
		{ "soin", U.hp, U.log },
		{ "pastille étourdi", BattleLayout.STATUS_UI.stun.fg, BattleLayout.STATUS_UI.stun.bg }, { "pastille garde", BattleLayout.STATUS_UI.guard.fg, BattleLayout.STATUS_UI.guard.bg },
		{ "pastille concentration", BattleLayout.STATUS_UI.focus.fg, BattleLayout.STATUS_UI.focus.bg }, { "info-bulle d'état", U.text, U.log }, { "pastille +n", BattleLayout.STATUS_MORE.fg, BattleLayout.STATUS_MORE.bg },
		{ "Changer : pet disponible", U.swapText, U.swap }, { "Changer : pet au combat", U.text, U.rowActive }, { "Changer : pet K.O.", U.offText, U.specialOff },
		{ "Spécial en charge (remplie)", U.offText, U.specialFill }, { "Changer : titre", U.text, U.card }, { "Changer : note", U.muted, U.card },
	}
end

---------------------------------------------------------------- états sous les cartes, écran « Changer », flash du spécial, sons, XP de fin

-- États que le moteur (Battle.view, lot 12A) expose réellement : `stun` (nombre de tours à passer), `guard` (booléen : les prochains coups reçus sont réduits ; le
-- nombre de coups restants n'est PAS dans la vue) et `focus` (nombre de tours d'attaque +40 %). Le moteur n'a ni brûlure, ni gel d'état (le spécial « Gel » retire
-- seulement de la charge), ni autre état : AUCUN n'est inventé ici. Chaque pastille porte une icône et un chiffre, jamais la couleur seule ; la durée est lue au toucher.
BattleLayout.STATUS_ORDER = { "stun", "guard", "focus" }
BattleLayout.STATUS_UI = {
	stun = { iconKey = "ui_statut_etourdi", icon = "💫", label = "Étourdi", bg = { 255, 226, 140 }, fg = { 30, 24, 0 } },
	guard = { iconKey = "ui_statut_garde", icon = "🛡", label = "Garde", bg = { 120, 190, 255 }, fg = { 8, 20, 38 } },
	focus = { iconKey = "ui_statut_concentration", icon = "⚡", label = "Concentration", bg = { 255, 170, 70 }, fg = { 38, 20, 0 } },
}
BattleLayout.PILL_W, BattleLayout.PILL_H = 46, 44 -- chaque pastille est aussi sa zone tactile (44 px de haut)
BattleLayout.STATUS_MORE = { bg = { 230, 230, 238 }, fg = { 20, 20, 30 } } -- pastille « +n » (états regroupés faute de place)
BattleLayout.PILL_GAP = 4
BattleLayout.MAX_PILLS = 3
BattleLayout.TIP_SECONDS = 3 -- l'info-bulle d'une pastille disparaît seule après 3 s

-- Pastilles d'une unité de la vue : { { key, icon, label, turns (nombre ou nil), text, bg, fg } }, dans l'ordre stun, guard, focus ; unité KO ou invalide : aucune.
function BattleLayout.statusPills(u)
	local out = {}
	if type(u) ~= "table" or not isNum(u.hp) or u.hp <= 0 then
		return out
	end
	local U = BattleLayout.STATUS_UI
	local function add(key, turns)
		local d = U[key]
		out[#out + 1] = { key = key, icon = d.icon, label = d.label, turns = turns, text = d.icon .. (turns and (" " .. turns) or ""), bg = d.bg, fg = d.fg,
			iconKey = d.iconKey, num = turns and tostring(turns) or "" } -- lot 19 : icône PNG (BattleScene : image + chiffre seul ; emoji si l'image manque)
	end
	if isNum(u.stun) and u.stun > 0 then
		add("stun", clamp(math.floor(u.stun), 1, 99))
	end
	if u.guard == true then
		add("guard", nil)
	end
	if isNum(u.focus) and u.focus > 0 then
		add("focus", clamp(math.floor(u.focus), 1, 99))
	end
	return out
end

local function plural(n, one, many)
	return n .. " " .. (n > 1 and many or one)
end

-- Texte affiché au toucher d'une pastille : icône, nom, durée. `Battle` (facultatif) fournit le bonus de concentration réel (Battle.SKILLS.focus.boost).
function BattleLayout.pillDetail(pill, Battle)
	if type(pill) ~= "table" then
		return ""
	end
	if pill.key == "stun" then
		local n = isNum(pill.turns) and pill.turns or 1
		return pill.icon .. " Étourdi : passe " .. (n > 1 and ("ses " .. n .. " prochains tours") or "son prochain tour")
	elseif pill.key == "guard" then
		return pill.icon .. " Garde : les prochains coups reçus font moins de dégâts"
	elseif pill.key == "focus" then
		local n = isNum(pill.turns) and pill.turns or 1
		local boost = type(Battle) == "table" and type(Battle.SKILLS) == "table" and type(Battle.SKILLS.focus) == "table" and Battle.SKILLS.focus.boost or 1.4
		return pill.icon .. " Concentration : attaque +" .. math.floor((boost - 1) * 100 + 0.5) .. " % pendant " .. plural(n, "tour", "tours")
	end
	return ""
end

-- Rectangles des `n` pastilles (au plus MAX_PILLS) d'un camp : camp 2 (adversaire) sous l'ordre du tour, alignées à droite sous la carte ; camp 1 (joueur) au-dessus de
-- sa carte, alignées à gauche. `R` = BattleLayout.rects(...). Chaque rectangle fait PILL_W x PILL_H (>= 44 px de haut) et sert aussi de zone tactile.
-- `variant` (facultatif, 1 par défaut) : 2 = rangée à côté de la carte (à droite de la carte adverse, à gauche de la carte du joueur), repli des petits écrans
-- où la place au-dessus / au-dessous de la carte est prise.
function BattleLayout.pillRects(side, R, n, variant)
	local count = clamp(int(n, 0), 0, BattleLayout.MAX_PILLS)
	local W, H, G = BattleLayout.PILL_W, BattleLayout.PILL_H, BattleLayout.PILL_GAP
	local out = {}
	for i = 1, count do
		if side == 2 then
			if variant == 2 then
				out[i] = rect(R.foeCard.x + R.foeCard.w + G + (i - 1) * (W + G), R.foeCard.y, W, H)
			else
				local right = R.foeCard.x + R.foeCard.w
				out[i] = rect(right - i * W - (i - 1) * G, R.queue.y + R.queue.h + G, W, H)
			end
		elseif variant == 2 then
			out[i] = rect(R.meCard.x - i * (W + G), R.meCard.y + R.meCard.h - H, W, H)
		else
			out[i] = rect(R.meCard.x + (i - 1) * (W + G), R.meCard.y - G - H, W, H)
		end
	end
	return out
end

-- Placement des pastilles des deux camps sans AUCUNE superposition : pour chaque camp (adversaire d'abord) on garde les premiers emplacements de pillRects qui sont dans la zone
-- utile et libres (ni carte, ni journal, ni bouton, ni vitesse, ni « Passer », ni ordre du tour, ni pastille déjà posée). S'il y a plus d'états que de place, la dernière pastille
-- devient une pastille « +n » qui regroupe le reste (son info-bulle les détaille tous) : aucun état n'est perdu tant qu'une place existe. nFoe / nMe = nombre d'états de chaque camp.
-- Retourne { [1] = { rects, cap, shown, overflow }, [2] = { ... } } ; `shown` pastilles à afficher, `overflow` > 0 si la dernière est une pastille « +n ».
function BattleLayout.pillLayout(R, nFoe, nMe)
	local obstacles = { R.foeCard, R.meCard, R.log, R.actions.attack, R.actions.special, R.actions.swap, R.actions.flee, R.speed, R.skip, R.queue }
	local placed = {}
	local out = {}
	local function free(r)
		local a = R.area
		if r.x < a.x - 1e-6 or r.y < a.y - 1e-6 or r.x + r.w > a.x + a.w + 1e-6 or r.y + r.h > a.y + a.h + 1e-6 then
			return false
		end
		for _, o in ipairs(obstacles) do
			if BattleLayout.overlap(r, o) then
				return false
			end
		end
		for _, o in ipairs(placed) do
			if BattleLayout.overlap(r, o) then
				return false
			end
		end
		return true
	end
	for _, side in ipairs({ 2, 1 }) do
		local n = clamp(int(side == 2 and nFoe or nMe, 0), 0, BattleLayout.MAX_PILLS)
		local all, cap = nil, -1
		for variant = 1, 2 do -- garde la variante qui offre le plus de place (la première en cas d'égalité)
			local cand = BattleLayout.pillRects(side, R, BattleLayout.MAX_PILLS, variant)
			local c = 0
			for i = 1, BattleLayout.MAX_PILLS do
				if free(cand[i]) then
					c = i
				else
					break
				end
			end
			if c > cap then
				all, cap = cand, c
			end
		end
		local shown = math.min(n, cap)
		local rects = {}
		for i = 1, shown do
			rects[i] = all[i]
			placed[#placed + 1] = all[i]
		end
		out[side] = { rects = rects, cap = cap, shown = shown, overflow = (n > cap and cap >= 1) and (n - cap + 1) or 0 }
	end
	return out
end

-- Contenu des `shown` pastilles à afficher pour la liste `pills` (BattleLayout.statusPills) : une pastille par état, ou, en cas de manque de place, les premières puis une
-- pastille « +n » qui regroupe les états restants. Chaque élément : { text, bg, fg, detail, merged }.
function BattleLayout.pillChips(pills, shown, Battle)
	local list = type(pills) == "table" and pills or {}
	local n = #list
	local show = clamp(int(shown, 0), 0, n)
	local chips = {}
	if show >= n then
		for i = 1, n do
			chips[i] = { text = list[i].text, bg = list[i].bg, fg = list[i].fg, detail = BattleLayout.pillDetail(list[i], Battle), merged = false, iconKey = list[i].iconKey, num = list[i].num }
		end
	elseif show >= 1 then
		for i = 1, show - 1 do
			chips[i] = { text = list[i].text, bg = list[i].bg, fg = list[i].fg, detail = BattleLayout.pillDetail(list[i], Battle), merged = false, iconKey = list[i].iconKey, num = list[i].num }
		end
		local details = {}
		for i = show, n do
			details[#details + 1] = BattleLayout.pillDetail(list[i], Battle)
		end
		chips[show] = { text = "+" .. (n - show + 1), bg = BattleLayout.STATUS_MORE.bg, fg = BattleLayout.STATUS_MORE.fg, detail = table.concat(details, "\n"), merged = true }
	end
	return chips
end

-- Fil des PV de toute l'équipe pour l'écran « Changer » : une ligne par pet (au plus MAX_DOTS) avec indice, PV, charge du spécial, état. Un pet à 0 PV est « ko » (grisé,
-- jamais cliquable) ; le pet au combat est « active » (affiché, non cliquable : on ne change pas pour soi-même) ; les autres sont « ready » (cliquables).
function BattleLayout.swapRows(side)
	local rows = {}
	local units = type(side) == "table" and type(side.units) == "table" and side.units or {}
	local active = type(side) == "table" and isNum(side.active) and math.floor(side.active) or 1
	for i = 1, math.min(#units, BattleLayout.MAX_DOTS) do
		local u = units[i]
		if type(u) == "table" then
			local alive = isNum(u.hp) and u.hp > 0
			local info = BattleLayout.chargePips(u.charge, u.chargeMax)
			local state = (not alive) and "ko" or (i == active and "active" or "ready")
			local pipsText = ""
			for k = 1, info.max do
				pipsText = pipsText .. (info.pips[k] and "●" or "○")
			end
			local tag = state == "ko" and "💀 K.O." or (state == "active" and "▶ Au combat" or "🔁 Changer")
			rows[#rows + 1] = {
				index = i, p = u.p, alive = alive, active = state == "active", state = state, clickable = state == "ready", tag = tag,
				hp = clamp(int(u.hp, 0), 0, 9999999), maxHp = math.max(0, int(u.maxHp, 0)), frac = BattleLayout.hpFraction(u), hpText = BattleLayout.hpText(u),
				level = BattleLayout.levelText(u), charge = info.charge, chargeMax = info.max, chargeReady = info.ready, pipsText = pipsText,
				chargeText = "Charge " .. info.charge .. "/" .. info.max, statuses = BattleLayout.statusPills(u),
			}
		end
	end
	return rows
end

BattleLayout.SWAP_ROW_MIN = 44 -- une ligne de l'écran « Changer » est un bouton : 44 px de haut au moins
BattleLayout.SWAP_ROW_MAX = 64

-- Écran « Changer » : panneau centré (titre, note, lignes, bouton « Retour »). Les lignes passent sur 2 colonnes quand la fenêtre est trop basse pour 44 px chacune.
-- Retourne { panel, title, note, back, cols, rowH, rows = { rect } } ; tout est dans la zone utile, aucune superposition, boutons >= 44 px (testé sur la matrice d'appareils).
function BattleLayout.swapRects(vw, vh, safeIn, n)
	local R = BattleLayout.rects(vw, vh, safeIn)
	local count = clamp(int(n, 3), 1, BattleLayout.MAX_DOTS)
	local a = R.area
	local pw = math.floor(math.min(a.w, 440))
	local pad, gap = 10, 6
	local titleH, noteH, backH = 28, 18, BattleLayout.MIN_TOUCH + 4
	local fixed = pad + titleH + noteH + gap * 2 + backH + pad
	local ph = math.floor(a.h)
	local panel = rect(math.floor(a.x + (a.w - pw) / 2), math.floor(a.y), pw, ph)
	local avail = ph - fixed
	local cols = 1
	local rowsPerCol = count
	local rowH = math.floor((avail - (rowsPerCol - 1) * gap) / rowsPerCol)
	if rowH < BattleLayout.SWAP_ROW_MIN and count > 1 then
		cols = 2
		rowsPerCol = math.ceil(count / 2)
		rowH = math.floor((avail - (rowsPerCol - 1) * gap) / rowsPerCol)
	end
	rowH = clamp(rowH, BattleLayout.SWAP_ROW_MIN, BattleLayout.SWAP_ROW_MAX)
	local out = { panel = panel, cols = cols, rowH = rowH, rows = {} }
	out.title = rect(panel.x + pad, panel.y + pad, pw - 2 * pad, titleH)
	out.note = rect(panel.x + pad, out.title.y + titleH, pw - 2 * pad, noteH)
	local rowsY = out.note.y + noteH + gap
	local colW = math.floor((pw - 2 * pad - (cols - 1) * gap) / cols)
	for i = 1, count do
		local col = (i - 1) // rowsPerCol
		local row = (i - 1) % rowsPerCol
		out.rows[i] = rect(panel.x + pad + col * (colW + gap), rowsY + row * (rowH + gap), colW, rowH)
	end
	out.back = rect(panel.x + pad, panel.y + ph - pad - backH, pw - 2 * pad, backH)
	return out
end

-- Flash du spécial : déclenché UNIQUEMENT quand la charge du MÊME pet passe de « pas pleine » à « pleine » (jamais au changement de pet ni à la 1re vue).
-- prev / cur = { key = identité du pet, full = charge pleine ? } (ou nil). Retourne "flash" ou "set" (mise à jour silencieuse).
function BattleLayout.specialTransition(prev, cur)
	if type(prev) == "table" and type(cur) == "table" and prev.key ~= nil and prev.key == cur.key and prev.full ~= true and cur.full == true then
		return "flash"
	end
	return "set"
end

BattleLayout.FLASH_SECONDS = 0.7
BattleLayout.MAX_FLASH = 1.5 -- aucun flash ne dure plus de 1,5 s, quelle que soit la vitesse choisie

-- Durée réelle du flash : 0,7 s (0,35 s en effets réduits), divisée par la vitesse du combat, jamais au-dessus de MAX_FLASH.
function BattleLayout.flashSeconds(reduced, speed)
	local base = reduced == true and BattleLayout.FLASH_SECONDS / 2 or BattleLayout.FLASH_SECONDS
	return math.min(BattleLayout.MAX_FLASH, BattleLayout.animSeconds(base, speed))
end

-- Image du flash à l'instant a (0..1) : voile blanc qui s'éteint, bouton qui gonfle de 1 à 1,12 puis revient, contour qui s'estompe ; extrémités exactes.
function BattleLayout.specialFlash(a)
	local k = isNum(a) and clamp(a, 0, 1) or 1
	local pulse = math.sin(math.pi * k)
	return { veilTransparency = 1 - 0.75 * (1 - k) * (1 - k), scale = 1 + 0.12 * pulse, strokeAlpha = 1 - k }
end

-- Remplissage du bouton Spécial selon la charge (animation de charge) : fraction 0..1.
function BattleLayout.chargeFill(charge, max)
	local info = BattleLayout.chargePips(charge, max)
	return info.charge / info.max
end

-- Points de dégradé du bouton Spécial (animation de charge) : le fond multiplie sa couleur par `m` (1 = clair) sur la partie chargée et par `dim` sur le reste, avec une
-- coupure nette à la fraction de charge. Retourne { { t, m } } avec t strictement croissant de 0 à 1 (exigence de ColorSequence).
function BattleLayout.chargeStops(frac, dim)
	local f = isNum(frac) and clamp(frac, 0, 1) or 0
	local d = isNum(dim) and clamp(dim, 0, 1) or 0.55
	if f <= 0 then
		return { { t = 0, m = d }, { t = 1, m = d } }
	elseif f >= 1 then
		return { { t = 0, m = 1 }, { t = 1, m = 1 } }
	end
	local cut = math.min(0.999, f)
	return { { t = 0, m = 1 }, { t = cut, m = 1 }, { t = math.min(1, cut + 0.001), m = d }, { t = 1, m = d } }
end

-- Sons : clés de Config.SOUNDS seulement (aucun identifiant inventé). Une clé est jouable si Config.SOUNDS_ENABLED n'est pas faux et si sa définition a un id non vide.
function BattleLayout.soundKey(Config, key)
	if type(Config) ~= "table" or type(key) ~= "string" or Config.SOUNDS_ENABLED == false or type(Config.SOUNDS) ~= "table" then
		return nil
	end
	local def = Config.SOUNDS[key]
	if type(def) ~= "table" or type(def.id) ~= "string" or def.id == "" then
		return nil
	end
	return key
end

---------------------------------------------------------------- audit des animations (2026-12-16) : séquencement d'un tour, retours de jeu, narration
-- Une seule chronologie pour TOUT ce qui accompagne un tour (scène : élan, recul, nombres, chute K.O. ; sons ; effets de type de BattleUi) : jamais de décalage
-- entre l'effet de type et l'élan, même en 2x / 3x (avant : les effets de type restaient sur 0,6 s fixes).
BattleLayout.STEP = 0.6 -- écart entre deux coups (1x)
BattleLayout.SPECIAL_STEP = 1.0 -- un spécial (effet de type de 1,2 s) occupe une case plus longue : le coup suivant ne le recouvre plus
BattleLayout.IMPACT = 0.16 -- l'impact (recul, nombre, PV) arrive 0,16 s après le début de l'élan
BattleLayout.HIT_SECONDS = 0.96 -- durée visible d'un coup : impact 0,16 s + nombre flottant 0,8 s (règle : un coup dure 0,6 à 1,2 s)
BattleLayout.KO_DELAY = 0.3 -- la chute du pet K.O. commence après le recul (impact + 0,3 s)
BattleLayout.KO_SECONDS = 0.35
BattleLayout.TAIL = 0.2 -- marge après le dernier coup avant le remplacement d'une créature
BattleLayout.TURN_MAX = 4 -- un tour complet ne dépasse jamais 4 s à 1x (référence §3.3) : au-delà, toute la chronologie est resserrée
BattleLayout.END_WAIT_MAX = 3 -- l'écran de fin attend la fin des coups du dernier tour, au plus 3 s (« Passer » l'affiche aussitôt)

-- Chronologie d'un tour : { items = { { index, cue, at, impact, ko, koAt } }, total } (secondes réelles, vitesse comprise). Un coup ou un soin occupe une case
-- (STEP, SPECIAL_STEP pour un spécial) ; garde, changement et K.O. d'équipe se jouent au début de la case courante (comme avant). `ko` = la cible d'un coup tombe à
-- 0 PV (champ `hp` du moteur) : sa chute est programmée à koAt. `total` = délai avant le remplacement d'une créature (dernier coup + TAIL, chute K.O. comprise).
function BattleLayout.timeline(events, speed)
	local items = {}
	local t, lastEnd = 0, 0
	for i, ev in ipairs(type(events) == "table" and events or {}) do
		local cue = BattleLayout.cue(ev)
		if cue then
			local it = { index = i, cue = cue, at = t, impact = t + BattleLayout.IMPACT }
			if cue.anim == "attack" then
				lastEnd = math.max(lastEnd, t + BattleLayout.HIT_SECONDS)
			end
			if ev.t == "hit" and isNum(ev.hp) and ev.hp <= 0 then
				it.ko = cue.target
				it.koAt = it.impact + BattleLayout.KO_DELAY
				lastEnd = math.max(lastEnd, it.koAt + BattleLayout.KO_SECONDS)
			end
			items[#items + 1] = it
			if cue.anim == "attack" or cue.anim == "heal" then
				t = t + (cue.special == true and BattleLayout.SPECIAL_STEP or BattleLayout.STEP)
			end
		end
	end
	local total = 0
	if #items > 0 then
		total = t + BattleLayout.TAIL -- comme avant : fin de la dernière case + 0,2 s
		for _, it in ipairs(items) do
			if it.koAt then
				total = math.max(total, it.koAt + BattleLayout.KO_SECONDS)
			end
		end
	end
	-- jamais plus de TURN_MAX (1x) : resserrement proportionnel de toute la chronologie
	local k = 1
	if math.max(total, lastEnd) > BattleLayout.TURN_MAX then
		k = BattleLayout.TURN_MAX / math.max(total, lastEnd)
	end
	local sp = isNum(speed) and clamp(speed, 1, 3) or 1
	for _, it in ipairs(items) do
		it.at = it.at * k / sp
		it.impact = it.impact * k / sp
		if it.koAt then
			it.koAt = it.koAt * k / sp
		end
	end
	return { items = items, total = total * k / sp, visible = math.max(total, lastEnd) * k / sp }
end

-- Réglages des retours de jeu (punch) : { flash, pop, shake = amplitude en px }. o = { punch (false = tout coupé, comportement d'avant), shake (false = pas de secousse),
-- reduced (mobile : secousse à 60 %), reduceMotion (réglage « effets réduits partout », Config.REVEAL.forceReduced : ni secousse ni gonflement, flash conservé) }.
BattleLayout.PUNCH = { shakeMax = 5, shakeSeconds = 0.22, mobileShake = 0.6, heavyFrac = 0.25, popHeavy = 1.35, popLight = 1.15, popSeconds = 0.14 }
function BattleLayout.punchSettings(o)
	local t = type(o) == "table" and o or {}
	if t.punch == false then
		return { on = false, flash = false, pop = false, shake = 0 }
	end
	local P = BattleLayout.PUNCH
	local amp = P.shakeMax
	if t.shake == false or t.reduceMotion == true then
		amp = 0
	elseif t.reduced == true then
		amp = P.shakeMax * P.mobileShake
	end
	return { on = true, flash = true, pop = t.reduceMotion ~= true, shake = amp }
end

-- Poids d'un coup : "heavy" (spécial, super efficace, K.O., ou au moins 25 % des PV max de la cible), "light" (autre coup), nil (pas un coup).
function BattleLayout.hitWeight(ev, maxHp)
	if type(ev) ~= "table" or (ev.t ~= "hit" and ev.t ~= "splash") then
		return nil
	end
	if ev.t == "splash" then
		return "light"
	end
	local dmg = isNum(ev.dmg) and ev.dmg or 0
	if ev.special == true or (isNum(ev.mul) and ev.mul >= 1.5 - 1e-9) or (isNum(ev.hp) and ev.hp <= 0) then
		return "heavy"
	end
	if isNum(maxHp) and maxHp > 0 and dmg >= BattleLayout.PUNCH.heavyFrac * maxHp then
		return "heavy"
	end
	return "light"
end

-- Amplitude de secousse (px) d'un coup : seulement les gros coups ; K.O. ou super efficace = pleine amplitude, autre gros coup = 70 % ; plafonnée à shakeMax.
function BattleLayout.shakeAmp(weight, settings, ev)
	local s = type(settings) == "table" and settings or {}
	if weight ~= "heavy" or not isNum(s.shake) or s.shake <= 0 then
		return 0
	end
	local strong = type(ev) == "table" and ((isNum(ev.hp) and ev.hp <= 0) or (isNum(ev.mul) and ev.mul >= 1.5 - 1e-9))
	return math.min(BattleLayout.PUNCH.shakeMax, s.shake * (strong and 1 or 0.7))
end

-- Décalage (px) de la scène 3D à l'instant t d'une secousse de durée dur et d'amplitude amp : oscillation amortie, |dx|, |dy| <= amp <= shakeMax, nul hors de [0, dur[.
-- Seul le monde 3D bouge (le ViewportFrame déborde de 5 px de chaque côté) : cartes, PV et boutons restent immobiles et lisibles.
function BattleLayout.shakeOffset(t, dur, amp)
	if not (isNum(t) and isNum(dur) and isNum(amp)) or dur <= 0 or amp <= 0 or t < 0 or t >= dur then
		return 0, 0
	end
	local a = math.min(amp, BattleLayout.PUNCH.shakeMax)
	local k = a * (1 - t / dur)
	return clamp(math.sin(t * 71) * k, -a, a), clamp(math.cos(t * 53) * k * 0.6, -a, a)
end

-- Gonflement d'un nombre flottant à l'instant a (0..1) : taille de texte de base x (peak -> 1), ralentissement quadratique, jamais au-dessus de POP_MAX (22 px :
-- aucun texte flottant du combat ne dépasse la taille des textes de la scène v3) ni en dessous de la taille de base.
BattleLayout.POP_MAX = 22
function BattleLayout.popSize(base, peak, a, small)
	local b = isNum(base) and base or 18
	local p = isNum(peak) and clamp(peak, 1, 1.5) or 1
	local k = isNum(a) and clamp(a, 0, 1) or 1
	local cap = math.min(BattleLayout.POP_MAX, small == true and BattleLayout.TEXT_MAX.mobile or BattleLayout.TEXT_MAX.pc)
	return math.max(b, math.min(cap, b * (1 + (p - 1) * (1 - k) * (1 - k))))
end

-- Largeur estimée (px) d'une étiquette flottante (caractères UTF-8 x 0,62 x taille + 8), bornée 40..220.
function BattleLayout.popupWidth(text, size)
	local s = type(text) == "string" and text or ""
	local n = 0
	for i = 1, #s do
		local b = string.byte(s, i)
		if b < 128 or b >= 192 then
			n = n + 1
		end
	end
	local sz = isNum(size) and size or 18
	return clamp(math.floor(n * sz * 0.62 + 8), 40, 220)
end

-- Position d'une étiquette flottante (centre x, y ; largeur w, hauteur h ; elle monte de `rise` px) : déplacée pour que TOUT son trajet reste dans la zone utile et
-- ne recouvre ni une carte de PV, ni la grille d'actions, ni la narration (les effets ne masquent jamais les barres de vie). Retourne x, y corrigés.
function BattleLayout.popupBox(R, x, y, w, h, rise)
	if type(R) ~= "table" or type(R.area) ~= "table" or not (isNum(x) and isNum(y)) then
		return x, y
	end
	local ww, hh, rr = isNum(w) and w or 120, isNum(h) and h or 32, isNum(rise) and math.max(0, rise) or 0
	local obstacles = {}
	for _, o in ipairs({ R.foeCard, R.meCard, R.grid, R.fullLog }) do
		if type(o) == "table" then
			obstacles[#obstacles + 1] = o
		end
	end
	local a = R.area
	local function box(cx, cy)
		return rect(cx - ww / 2, cy - rr - hh / 2, ww, hh + rr)
	end
	local function fit(cx, cy)
		local cx2 = clamp(cx, a.x + ww / 2, math.max(a.x + ww / 2, a.x + a.w - ww / 2))
		local cy2 = clamp(cy, a.y + rr + hh / 2, math.max(a.y + rr + hh / 2, a.y + a.h - hh / 2))
		return cx2, cy2
	end
	local function clear(cx, cy)
		local b = box(cx, cy)
		for _, o in ipairs(obstacles) do
			if BattleLayout.overlap(b, o) then
				return false
			end
		end
		return true
	end
	local cx, cy = fit(x, y)
	if clear(cx, cy) then
		return cx, cy
	end
	-- candidats : au-dessus / au-dessous / à gauche / à droite de chaque obstacle touché ; le plus proche qui est libre et dans la zone
	local best, bestD
	for _, o in ipairs(obstacles) do
		local cands = {
			{ cx, o.y - 2 - hh / 2 }, { cx, o.y + o.h + 2 + rr + hh / 2 },
			{ o.x - 2 - ww / 2, cy }, { o.x + o.w + 2 + ww / 2, cy },
		}
		for _, c in ipairs(cands) do
			local fx, fy = fit(c[1], c[2])
			if clear(fx, fy) then
				local d = (fx - x) * (fx - x) + (fy - y) * (fy - y)
				if bestD == nil or d < bestD then
					best, bestD = { fx, fy }, d
				end
			end
		end
	end
	if best then
		return best[1], best[2]
	end
	return cx, cy
end

-- Machine à écrire à TEMPS RÉEL : nombre de coupures affichées après `elapsed` secondes (vitesse comprise). À 30 FPS la ligne finit à la même heure qu'à 60 FPS
-- (avant : une étape par image, donc une ligne deux fois plus lente sur un téléphone à 30 FPS).
function BattleLayout.typeIndex(elapsed, n, speed)
	local count = isNum(n) and math.max(0, math.floor(n)) or 0
	if count == 0 then
		return 0
	end
	local sp = isNum(speed) and clamp(speed, 1, 3) or 1
	local e = isNum(elapsed) and math.max(0, elapsed) or 0
	return clamp(math.floor(e * sp / BattleLayout.TYPE_STEP) + 1, 1, count)
end

-- Attente de l'écran de fin : temps restant des coups du dernier tour (busyUntil - now), entre 0 et END_WAIT_MAX.
function BattleLayout.endWait(busyUntil, now)
	if not (isNum(busyUntil) and isNum(now)) then
		return 0
	end
	return clamp(busyUntil - now, 0, BattleLayout.END_WAIT_MAX)
end

-- Son de chaque action d'un tour : attaque = son du type de l'attaquant (Config.ATK_SOUND), spécial = special_hit, changement de pet = click. Soin, garde, K.O., étourdissement :
-- aucun son n'existe dans Config.SOUNDS, donc silence (rien d'inventé). opts = { typeOf = fn(espèce) -> type, speed, attackSounds = false pour laisser les effets de type jouer
-- les attaques }. Retourne { { at = secondes, key, kind } } aux mêmes instants que les animations de BattleScene.cues (BattleLayout.timeline : un coup ou un soin tous
-- les 0,6 s à 1x, 1,0 s après un spécial).
function BattleLayout.soundPlan(Config, events, opts)
	local o = type(opts) == "table" and opts or {}
	local out = {}
	local tl = BattleLayout.timeline(events, o.speed)
	for _, it in ipairs(tl.items) do
		local ev, cue = events[it.index], it.cue
		local key, kind
		if cue.anim == "attack" and cue.special == true then
			key, kind = BattleLayout.soundKey(Config, "special_hit"), "special"
		elseif cue.anim == "attack" and ev.t == "hit" and o.attackSounds ~= false then
			local typ = type(o.typeOf) == "function" and o.typeOf(ev.p) or nil
			key, kind = BattleLayout.soundKey(Config, type(Config) == "table" and type(Config.ATK_SOUND) == "table" and Config.ATK_SOUND[typ] or nil), "attack"
		elseif cue.anim == "swap" and ev.forced ~= true then
			key, kind = BattleLayout.soundKey(Config, "click"), "swap"
		end
		if key then
			out[#out + 1] = { at = it.at, key = key, kind = kind }
		end
	end
	return out
end

-- XP du pet à l'écran de fin : lue UNIQUEMENT dans le message « end » du serveur (`xp` ou `rewards.xp`) ; le client ne la calcule pas (le serveur n'envoie ni l'XP avant
-- le combat ni le détail du barème). Formes acceptées : un nombre (gain par pet de l'équipe) ou une liste { { p = espèce, gain = nombre, total = XP cumulée (facultatif) } }
-- avec PetXp (facultatif) pour détecter la montée de niveau. Retourne au plus 4 lignes ; valeurs invalides ignorées ; aucune ligne si le serveur n'envoie rien.
function BattleLayout.xpLines(msg, Config, PetXp)
	local lines = {}
	if type(msg) ~= "table" then
		return lines
	end
	local src = msg.xp
	if src == nil and type(msg.rewards) == "table" then
		src = msg.rewards.xp
	end
	if isNum(src) then
		if src >= 1 then
			lines[1] = "⭐ +" .. math.floor(math.min(src, 100000)) .. " XP pour chaque pet de l'équipe"
		end
		return lines
	end
	if type(src) ~= "table" then
		return lines
	end
	for _, e in ipairs(src) do
		if #lines >= 4 then
			break
		end
		if type(e) == "table" and isNum(e.gain) and e.gain >= 1 then
			local def = type(Config) == "table" and type(Config.PETS) == "table" and Config.PETS[e.p] or nil
			local who = def and (tostring(def.emoji or "") .. " " .. tostring(def.name or "?")) or "⭐ Pet"
			local line = who .. " : +" .. math.floor(math.min(e.gain, 100000)) .. " XP"
			if isNum(e.total) and type(PetXp) == "table" and type(PetXp.levelOf) == "function" then
				local after = PetXp.levelOf(e.total)
				local before = PetXp.levelOf(math.max(0, e.total - e.gain))
				if isNum(after) and isNum(before) and after > before then
					line = line .. " · ⬆ Niv. " .. before .. " → " .. after
				end
			end
			lines[#lines + 1] = line
		end
	end
	return lines
end

---------------------------------------------------------------- plafond d'instances

-- Coût estimé (instances) de la scène : interface + monde. Les constantes suivent BattleScene (un test compare à la construction réelle).
BattleLayout.COST = {
	gui = 6, -- racine, fond de ciel, dégradé, viewport, filtre d'assombrissement, caméra
	card = 16, -- cadre, coin, contour, bandeau de couleur, icône (texte + image), nom, niveau, barre (4), texte de PV ou contexte ; + 2 dégradés (carte, PV : retours Studio 4)
	dot = 2, -- point + coin
	pip = 2,
	button = 4, -- bouton, coin, contour, étiquette de charge
	log = 5,
	swapPanel = 6, -- écran « Changer » (construit à l'ouverture, détruit à la fermeture) : cadre, titre, note, bouton Retour (+ coin, contour)
	swapRow = 4, -- une ligne par pet : bouton, coin, fond et remplissage de la barre de PV
	pill = 2, -- pastille d'état : bouton + coin (3 par camp au plus)
	tip = 1, -- info-bulle d'une pastille : une étiquette
	flash = 5, -- flash et charge du spécial : barre derrière le bouton (cadre, coin, dégradé), échelle, voile
	ground = 2, -- sol, anneau
	pedestal = 2, -- socle de pierre, disque néon
	beam = 1, -- colonne de lumière translucide (néon)
	puppet = 13, -- créature procédurale (blocs, mobs étape 4) : modèle + corps, tête, 2 yeux, 2 oreilles, queue ou bec, 2 pieds = 10 (marge 3)
	pillar = 1,
	popup = 1, -- nombre flottant ou message de type (une étiquette), au plus MAX_POPUPS simultanés
	queue = 11, -- ordre du tour : étiquette + 3 pastilles (cadre, coin, emoji)
	speedBtns = 6, -- vitesse et saut (bouton, coin, contour chacun)
	stand = 1, -- retours Studio 4 : un segment de gradins (bloc) derrière l'arène
	banner = 1, -- une bannière à la couleur du type adverse, posée sur un segment de gradins
}
BattleLayout.MAX_POPUPS = 6

---------------------------------------------------------------- modèles Blender des pets en combat (mobs, étape 1)
-- Le combat clone la copie légère publiée par le serveur (ReplicatedStorage.PetModels, au plus 40 Parts). Le plan ci-dessus reste calculé pour la créature
-- procédurale (COST.puppet) : un modèle n'est posé que s'il tient dans ce qui RESTE sous le plafond à cet instant, réserve gardée pour ce qui peut encore
-- apparaître (étiquettes flottantes, écran « Changer » complet, info-bulle, flash du spécial) ; sinon, repli procédural.
BattleLayout.MODEL_MAX_INSTANCES = 48 -- instances d'un modèle cloné (Model + 40 Parts + quelques maillages)
BattleLayout.MODEL_RESERVE = BattleLayout.MAX_POPUPS * BattleLayout.COST.popup + BattleLayout.COST.swapPanel + BattleLayout.MAX_DOTS * BattleLayout.COST.swapRow + BattleLayout.COST.tip + BattleLayout.COST.flash
BattleLayout.MODEL_K = 3 / 1.7 -- hauteur de combat = hauteur au monde (Config.petTargetHeight) x MODEL_K : un pet Commun « Normal » mesure 3 studs, comme la créature procédurale
BattleLayout.MODEL_MIN_H = 2.4
BattleLayout.MODEL_MAX_H = 4.0 -- v3 : écart de taille apparente réduit (2,4 à 4 studs) ; jamais plus haut que le cadrage de la caméra (CAMERA.petTop)

-- Vrai si un modèle de `n` instances peut être posé : n valide, n <= MODEL_MAX_INSTANCES et used + n + MODEL_RESERVE <= cap.
function BattleLayout.modelFits(n, used, cap)
	if not (isNum(n) and isNum(used) and isNum(cap)) or n < 1 then
		return false
	end
	return n <= BattleLayout.MODEL_MAX_INSTANCES and used + n + BattleLayout.MODEL_RESERVE <= cap
end

-- Hauteur de combat (studs) du modèle d'un pet : même règle que le monde (rareté, échelle de taille bornée 0,8 à 1,4 comme la créature procédurale),
-- x MODEL_K, bornée [MODEL_MIN_H, MODEL_MAX_H]. `targetHeight` = Config.petTargetHeight (absente : 1,7 à 2,5 selon la rareté sur 10).
function BattleLayout.modelHeight(tier, sizeScale, targetHeight, tierCount)
	local s = isNum(sizeScale) and clamp(sizeScale, 0.8, 1.4) or 1
	local h
	if type(targetHeight) == "function" then
		local ok, v = pcall(targetHeight, tier, s)
		h = (ok and isNum(v) and v > 0) and v or nil
	end
	if h == nil then
		local n = isNum(tierCount) and tierCount > 1 and tierCount or 10
		local t = isNum(tier) and clamp(tier, 1, n) or 1
		h = (1.7 + 0.8 * (t - 1) / (n - 1)) * s
	end
	return clamp(h * BattleLayout.MODEL_K, BattleLayout.MODEL_MIN_H, BattleLayout.MODEL_MAX_H)
end

-- Facteur d'échelle pour passer de la hauteur mesurée `measured` à `target`, ou nil si la mesure est absurde (le combat garde alors le repli).
function BattleLayout.modelScale(measured, target)
	if not (isNum(measured) and isNum(target)) or measured < 0.05 or target <= 0 then
		return nil
	end
	local f = target / measured
	if f < 0.02 or f > 100 then
		return nil
	end
	return f
end

-- Garde-fou d'emprise (audit modèles) : modelScale ne regarde que la hauteur ; un modèle plat ou couché (grenouille aux pattes étalées) aurait la bonne
-- hauteur et une emprise géante. Retourne le facteur f réduit pour que la plus grande arête horizontale (sx, sz mesurées AVANT mise à l'échelle) reste
-- <= MODEL_SPAN_RATIO x target. f nil ou mesure absurde : nil (repli). Pur, testé.
BattleLayout.MODEL_SPAN_RATIO = 3
function BattleLayout.modelSpanCap(f, sx, sz, target)
	if not (isNum(f) and isNum(target)) or f <= 0 or target <= 0 then
		return nil
	end
	local span = math.max(isNum(sx) and sx or 0, isNum(sz) and sz or 0)
	local maxSpan = target * BattleLayout.MODEL_SPAN_RATIO
	if span * f > maxSpan and span > 0 then
		f = maxSpan / span
	end
	return f
end

-- Plan de la scène selon l'appareil : { pillars, beams, bob, decor, estimate }. `reduced` (mobile) : moitié du décor, ni faisceaux ni balancement.
-- Le décor (piliers ou touffes) est réduit jusqu'à tenir sous MAX_INSTANCES, avec une marge de 20 instances pour les remplacements de créature.
function BattleLayout.plan(opts)
	local o = type(opts) == "table" and opts or {}
	local reduced = o.reduced == true
	local nMe = clamp(int(o.units1, 3), 1, BattleLayout.MAX_DOTS)
	local nFoe = clamp(int(o.units2, 3), 1, BattleLayout.MAX_DOTS)
	local C = BattleLayout.COST
	local beams = not reduced
	local decor = reduced and 6 or 12
	local stands, banners = 0, 0 -- retours Studio 4 : gradins et bannières, ajoutés EN DERNIER dans ce qui reste du budget (mobile : moins de segments)
	local function estimate(n)
		local e = C.gui + 2 * C.card + (nMe + nFoe) * C.dot + BattleLayout.CHARGE_MAX * C.pip + 4 * C.button + C.log + C.swapPanel + nMe * C.swapRow + 2 * BattleLayout.MAX_PILLS * C.pill + C.tip + C.flash + C.queue + C.speedBtns + C.ground + 2 * C.pedestal + 2 * C.puppet + n * C.pillar + BattleLayout.MAX_POPUPS * C.popup
		e = e + stands * C.stand + banners * C.banner
		if beams then
			e = e + 2 * C.beam
		end
		return e
	end
	local budget = BattleLayout.MAX_INSTANCES - 20
	while decor > 0 and estimate(decor) > budget do
		decor = decor - 1
	end
	if estimate(decor) > budget then
		beams = false
	end
	if reduced then -- mobile : jamais plus de décor ni plus coûteux que la version complète (mêmes équipes)
		local full = BattleLayout.plan({ units1 = nMe, units2 = nFoe })
		decor = math.min(decor, full.decor)
		budget = math.min(budget, full.estimate - 1)
	end
	local wantStands = reduced and 3 or 5
	while stands < wantStands and estimate(decor) + C.stand <= budget do
		stands = stands + 1
	end
	while banners < stands and estimate(decor) + C.banner <= budget do
		banners = banners + 1
	end
	return { pillars = decor, beams = beams, bob = not reduced, decor = decor, stands = stands, banners = banners, reduced = reduced, estimate = estimate(decor), cap = BattleLayout.MAX_INSTANCES }
end

-- Retours Studio 4 : gradins en arc derrière le décor (R = 40) : { { x, z, w, rot } } (rot = rotation Y en degrés, face au centre), déterministe, 0 à 8.
function BattleLayout.standSpots(n)
	local out = {}
	local count = clamp(int(n, 0) or 0, 0, 8)
	for i = 1, count do
		local t = count == 1 and 0.5 or (i - 1) / (count - 1)
		local deg = 205 + 130 * t
		local ang = math.rad(deg)
		local R = 40
		out[i] = { x = math.floor(math.cos(ang) * R * 100 + 0.5) / 100, z = math.floor(math.sin(ang) * R * 100 + 0.5) / 100 - 4, w = math.floor(2 * R * math.sin(math.rad(130 / math.max(1, count) / 2)) * 100 + 0.5) / 100 + 1, rot = 90 - deg }
	end
	return out
end

-- Ambiance de l'arène selon le TYPE du pet adverse (retours Studio 4) : le ciel, la lumière et les bannières prennent sa couleur, sans changer le sol
-- (sable du colisée, herbe de la tour : repère du mode conservé). Mélange borné (ciel haut 30 %, bas 12 %, lumière 10 %). Type inconnu : palette d'origine.
local function mix(a, b, k)
	return { math.floor(a[1] + (b[1] - a[1]) * k + 0.5), math.floor(a[2] + (b[2] - a[2]) * k + 0.5), math.floor(a[3] + (b[3] - a[3]) * k + 0.5) }
end
function BattleLayout.ambience(ground, typ)
	local base = BattleLayout.palette(ground)
	local out = {}
	for k, v in pairs(base) do
		out[k] = v
	end
	local tc = BattleLayout.TYPE_COLOR[typ]
	if tc then
		out.skyTop = mix(base.skyTop, tc, 0.3)
		out.skyBottom = mix(base.skyBottom, tc, 0.12)
		out.light = mix(base.light, tc, 0.1)
		out.banner = tc
	else
		out.banner = base.rim
	end
	out.stand = mix(base.rim, { 60, 52, 48 }, 0.35)
	return out
end

-- Positions des éléments de décor (piliers du colisée ou touffes d'herbe) en arc derrière les socles : { { x, z, h } } (studs), déterministe.
function BattleLayout.decorSpots(n)
	local spots = {}
	local count = clamp(int(n, 0), 0, 24)
	for i = 1, count do
		local t = count == 1 and 0.5 or (i - 1) / (count - 1)
		local ang = math.rad(200 + 140 * t) -- demi-cercle derrière
		local R = 30
		spots[i] = { x = math.floor(math.cos(ang) * R * 100 + 0.5) / 100, z = math.floor(math.sin(ang) * R * 100 + 0.5) / 100 - 4, h = 7 + (i % 3) * 1.5 }
	end
	return spots
end

---------------------------------------------------------------- lot 19 : animations d'attaque par famille, figure du mob de la Tour, icônes d'état

-- Élan et recul propres à la famille d'animation (PetAnimMap) : reach = avancée de l'élan (studs), hop = hauteur du saut d'élan, recoil = amplitude du recul
-- reçu, shake = nombre d'oscillations du recul. Famille inconnue -> valeurs d'origine (3,2 / 0,6 / 0,4).
BattleLayout.FAMILY_MOTION = {
	quad = { reach = 3.2, hop = 0.6, recoil = 0.4, shake = 28 },
	bird = { reach = 2.4, hop = 1.5, recoil = 0.5, shake = 32 },
	serpent = { reach = 2.8, hop = 0.2, recoil = 0.3, shake = 24 },
	squid = { reach = 1.6, hop = 0.5, recoil = 0.35, shake = 20 },
	bug = { reach = 2.8, hop = 0.9, recoil = 0.5, shake = 36 },
	shell = { reach = 1.4, hop = 0.1, recoil = 0.2, shake = 18 },
	swim = { reach = 2.2, hop = 0.8, recoil = 0.4, shake = 26 },
	frog = { reach = 3.6, hop = 1.6, recoil = 0.45, shake = 28 },
	biped = { reach = 2.6, hop = 0.3, recoil = 0.3, shake = 22 },
	arachn = { reach = 2.6, hop = 0.4, recoil = 0.4, shake = 30 },
}
BattleLayout.DEFAULT_MOTION = { reach = 3.2, hop = 0.6, recoil = 0.4, shake = 28 }
function BattleLayout.familyMotion(family)
	return BattleLayout.FAMILY_MOTION[family] or BattleLayout.DEFAULT_MOTION
end

-- Mob de la Tour (Config.LOT19) montré derrière le socle adverse : seulement en mode « tower » (étage > 0) ; étage de boss (multiple de 5) -> gargouille ;
-- sinon une créature par tranche de 5 étages (towerBands). nil ailleurs (duel, classé, PNJ) ou si le lot 19 est coupé.
function BattleLayout.mobFor(Config, payload)
	local L19 = type(Config) == "table" and Config.LOT19 or nil
	if not (L19 and L19.enabled and type(L19.towerBands) == "table") or BattleLayout.mode(payload) ~= "tower" then
		return nil
	end
	local floor = type(payload) == "table" and payload.floor or nil
	if not isNum(floor) or floor < 1 then
		return nil
	end
	floor = math.floor(floor)
	if floor % 5 == 0 then
		return "gargouille_boss"
	end
	local band = clamp(math.floor((floor - 1) / 5) + 1, 1, #L19.towerBands)
	return L19.towerBands[band]
end

-- Place de la figure : derrière le socle adverse (plus loin de la caméra) et un peu vers le centre, regard vers le socle du joueur. Retourne { x, z, lookX, lookZ }.
function BattleLayout.mobSpot(sc)
	if type(sc) ~= "table" or type(sc.foe) ~= "table" or type(sc.me) ~= "table" then
		return nil
	end
	local p = isNum(sc.pedestal) and sc.pedestal or 3.2
	return { x = sc.foe.x - p * 0.9, z = sc.foe.z - p * 2.6, lookX = sc.me.x, lookZ = sc.me.z }
end

---------------------------------------------------------------- v3 : proportions des pets en combat (même taille apparente raisonnable pour tous)

-- Emprise au sol maximale d'un pet en combat (studs) : le diamètre du socle (6,4) moins une marge. S'applique APRÈS modelSpanCap (règle commune « 3 x la hauteur »).
BattleLayout.MODEL_SPAN_MAX = 6
function BattleLayout.battleSpanCap(f, sx, sz)
	if not isNum(f) or f <= 0 then
		return nil
	end
	local span = math.max(isNum(sx) and sx or 0, isNum(sz) and sz or 0)
	if span > 0 and span * f > BattleLayout.MODEL_SPAN_MAX then
		return BattleLayout.MODEL_SPAN_MAX / span
	end
	return f
end

-- Échelle de la créature procédurale (repli sans modèle) : la taille du pet (Config.SIZES, 0,8 à 1,4 au monde) est resserrée à 0,9 à 1,15 en combat.
BattleLayout.PUPPET_SCALE = { min = 0.9, max = 1.15 }
function BattleLayout.puppetScale(s)
	local v = isNum(s) and s or 1
	return clamp(v, BattleLayout.PUPPET_SCALE.min, BattleLayout.PUPPET_SCALE.max)
end

---------------------------------------------------------------- v3 : narration (une ligne, machine à écrire) et fin de combat sobre

-- Dernière ligne non vide d'une liste (ou le texte lui-même) : la narration n'affiche qu'UNE ligne à la fois.
function BattleLayout.lastLine(lines)
	if type(lines) == "string" then
		return lines
	end
	if type(lines) ~= "table" then
		return ""
	end
	for i = #lines, 1, -1 do
		if type(lines[i]) == "string" and lines[i] ~= "" then
			return lines[i]
		end
	end
	return ""
end

-- Effet machine à écrire : positions de coupure (octets) d'un texte UTF-8, une par caractère (jamais au milieu d'un caractère accentué ou d'un emoji),
-- au plus TYPE_MAX_STEPS étapes (les textes longs avancent par paquets). La dernière position est toujours la longueur du texte.
BattleLayout.TYPE_STEP = 0.018 -- secondes par étape
BattleLayout.TYPE_MAX_STEPS = 30 -- donc au plus ~0,55 s pour une ligne entière
function BattleLayout.typeCuts(text)
	local t = type(text) == "string" and text or ""
	local n = #t
	local starts = {}
	local i = 1
	while i <= n do
		local b = string.byte(t, i)
		local len = 1
		if b >= 240 then
			len = 4
		elseif b >= 224 then
			len = 3
		elseif b >= 192 then
			len = 2
		end
		i = i + len
		starts[#starts + 1] = math.min(n, i - 1)
	end
	local cuts = {}
	local count = #starts
	if count == 0 then
		return cuts
	end
	local steps = math.min(count, BattleLayout.TYPE_MAX_STEPS)
	for k = 1, steps do
		local idx = math.max(1, math.floor(k * count / steps + 0.5))
		cuts[#cuts + 1] = starts[idx]
	end
	cuts[#cuts] = n
	return cuts
end

-- Fin de combat sobre : au plus 3 lignes (titre « Victoire » / « Défaite », puis les récompenses regroupées sur 2 lignes séparées par « · »). Lignes vides ignorées.
function BattleLayout.endSummary(lines)
	local list = {}
	for _, l in ipairs(type(lines) == "table" and lines or {}) do
		if type(l) == "string" and l ~= "" then
			list[#list + 1] = l
		end
	end
	if #list <= 3 then
		return list
	end
	local rest = #list - 1
	local half = math.ceil(rest / 2)
	local a, b = {}, {}
	for i = 2, #list do
		if i - 1 <= half then
			a[#a + 1] = list[i]
		else
			b[#b + 1] = list[i]
		end
	end
	return { list[1], table.concat(a, " · "), table.concat(b, " · ") }
end

---------------------------------------------------------------- v3 : écran de choix d'équipe (3 emplacements, cartes de pets, Auto, Combattre)

BattleLayout.TEAM_SIZE = 3
BattleLayout.NAME_MAX = 10 -- nom court sur les cartes (caractères)

-- Nom court : au plus `max` caractères (UTF-8), « … » si coupé.
function BattleLayout.shortName(name, max)
	local s = type(name) == "string" and name or "?"
	local m = isNum(max) and math.max(2, math.floor(max)) or BattleLayout.NAME_MAX
	local cuts = {}
	local i, n = 1, #s
	while i <= n do
		local b = string.byte(s, i)
		local len = (b >= 240 and 4) or (b >= 224 and 3) or (b >= 192 and 2) or 1
		i = i + len
		cuts[#cuts + 1] = i - 1
	end
	if #cuts <= m then
		return s
	end
	return string.sub(s, 1, cuts[m - 1]) .. "…"
end

-- Cartes de l'écran d'équipe, triées par puissance décroissante (à égalité : emplacement croissant). opts = { Config, Battle, team = { emplacements choisis } }.
-- slots = état client (st.slots : { k = "p", p, s, m, x }). Puissance = Battle.power de l'unité de combat (même calcul que le serveur : Battle.unit) ; niveau idem.
-- Chaque carte : { slot, p, name, icon, level, power, selected, pick = rang dans l'équipe ou nil }.
function BattleLayout.teamCards(slots, opts)
	local o = type(opts) == "table" and opts or {}
	local Config, Battle = o.Config, o.Battle
	local team = type(o.team) == "table" and o.team or {}
	local rank = {}
	for k, v in ipairs(team) do
		rank[v] = k
	end
	local out = {}
	if type(slots) ~= "table" or type(Config) ~= "table" or type(Config.PETS) ~= "table" then
		return out
	end
	local maxSlot = isNum(o.max) and o.max or 200
	for i = 1, maxSlot do
		local sl = slots[i]
		if type(sl) == "table" and sl.k == "p" and Config.PETS[sl.p] then
			local def = Config.PETS[sl.p]
			local level, power = 1, 0
			if type(Battle) == "table" and type(Battle.unit) == "function" then
				local ok, u = pcall(Battle.unit, Config, sl)
				if ok and type(u) == "table" then
					level = int(u.level, 1)
					if type(Battle.power) == "function" then
						local okP, pw = pcall(Battle.power, u)
						power = (okP and isNum(pw)) and math.floor(pw) or 0
					end
				end
			end
			local typ = type(Battle) == "table" and type(Battle.SPECIES_TYPE) == "table" and Battle.SPECIES_TYPE[sl.p] or nil
			local icon = type(Battle) == "table" and type(Battle.TYPE_EMOJI) == "table" and typ and Battle.TYPE_EMOJI[typ] or ""
			out[#out + 1] = { slot = i, p = sl.p, name = BattleLayout.shortName(def.name), fullName = def.name, icon = icon or "", type = typ, level = level, power = power,
				selected = rank[i] ~= nil, pick = rank[i] }
		end
	end
	table.sort(out, function(a, b)
		if a.power ~= b.power then
			return a.power > b.power
		end
		return a.slot < b.slot
	end)
	return out
end

-- Meilleure équipe (bouton « Auto ») : les `size` cartes les plus puissantes (emplacements, ordre de puissance décroissante).
function BattleLayout.autoTeam(cards, size)
	local n = isNum(size) and clamp(math.floor(size), 1, 6) or BattleLayout.TEAM_SIZE
	local out = {}
	for _, c in ipairs(type(cards) == "table" and cards or {}) do
		if #out >= n then
			break
		end
		if type(c) == "table" and isNum(c.slot) then
			out[#out + 1] = c.slot
		end
	end
	return out
end

-- Bouton « Combattre » : actif seulement si l'équipe compte au moins un pet ; sinon message d'aide (et rien n'est envoyé).
function BattleLayout.fightState(team, nCards)
	local n = type(team) == "table" and #team or 0
	if n >= 1 then
		return { enabled = true, help = n < BattleLayout.TEAM_SIZE and ("Équipe : " .. n .. "/" .. BattleLayout.TEAM_SIZE .. " · touche une carte pour ajouter") or ("Équipe complète (" .. n .. "/" .. BattleLayout.TEAM_SIZE .. ")") }
	end
	if isNum(nCards) and nCards < 1 then
		return { enabled = false, help = "Fais d'abord éclore un pet !" }
	end
	return { enabled = false, help = "Choisis au moins 1 pet (touche une carte ou « Auto »)" }
end

-- Disposition de l'écran d'équipe dans un cadre w x h (pixels, relatif au cadre) : 3 emplacements + « Auto » en haut, liste des cartes au milieu, aide, puis
-- rangée du bas (étage ‹ › et « Combattre »), rangée au-dessus (Défense, Classé). Tous les boutons >= 44 px, aucun chevauchement (testé).
-- Retourne { slots = { r1, r2, r3 }, auto, list, help, prev, floor, next, fight, defense, ranked, cols, cardW, cardH }.
function BattleLayout.teamRects(w, h)
	local W = isNum(w) and math.max(240, math.floor(w)) or 340
	local H = isNum(h) and math.max(228, math.floor(h)) or 300
	local g, bh = BattleLayout.GAP, BattleLayout.MIN_TOUCH
	local out = {}
	local autoW = 64
	local slotH = 56
	local sw = math.floor((W - autoW - 3 * g) / 3)
	out.slots = {}
	for i = 1, 3 do
		out.slots[i] = rect((i - 1) * (sw + g), 0, sw, slotH)
	end
	out.auto = rect(W - autoW, 0, autoW, slotH)
	out.prev = rect(0, H - bh, bh, bh)
	out.floor = rect(bh + 2, H - bh, 84, bh)
	out.next = rect(bh + 88, H - bh, bh, bh)
	local fx = bh * 2 + 88 + g
	out.fight = rect(fx, H - bh, W - fx, bh)
	out.defense = rect(0, H - 2 * bh - g, math.floor((W - g) / 2), bh)
	out.ranked = rect(out.defense.w + g, H - 2 * bh - g, W - out.defense.w - g, bh)
	out.help = rect(0, out.defense.y - g - 16, W, 16)
	local ly = slotH + g
	out.list = rect(0, ly, W, math.max(bh, out.help.y - g - ly))
	out.cols = W >= 440 and 4 or 3
	out.cardW = math.floor((W - 12 - (out.cols - 1) * g) / out.cols) -- 12 px : barre de défilement
	out.cardH = 48
	return out
end

---------------------------------------------------------------- Menu « Choisis ton combat » (retours Studio 4, 2026-12-17)
-- Avant de composer l'équipe, le joueur VOIT et CHOISIT son combat : une carte par combat disponible (tour à l'étage choisi, classé), avec l'adversaire, la
-- rareté et la puissance adverses, une difficulté lisible (comparaison de puissance + niveau de l'IA), la récompense prévue et la puissance conseillée.
-- Pur (aucune instance) : BattleUi dessine ; le serveur revalide tout (towerStart / liveQueue). Les montants sont des APERÇUS (« ≈ »).
BattleLayout.DIFFICULTY = {
	{ min = 1.25, key = "easy", label = "Facile", rgb = { 91, 227, 125 } },
	{ min = 0.95, key = "fair", label = "Équilibré", rgb = { 255, 210, 63 } },
	{ min = 0.75, key = "hard", label = "Difficile", rgb = { 255, 150, 60 } },
	{ min = 0, key = "extreme", label = "Très difficile", rgb = { 255, 99, 99 } },
}
-- Libellé du niveau de l'IA adverse (Battle.towerAI / Battle.AI_PVP) : « novice » au bas de la tour, « experte » en haut et en classé.
function BattleLayout.aiLabel(skill)
	local s = isNum(skill) and skill or 0
	if s >= 0.7 then
		return "IA experte"
	elseif s >= 0.35 then
		return "IA rusée"
	elseif s >= 0.2 then
		return "IA attentive"
	end
	return "IA novice"
end
-- Difficulté d'après le rapport de puissance (équipe du joueur / équipe adverse), corrigé par le niveau de l'IA (jusqu'à -15 % au niveau maximal).
function BattleLayout.difficulty(myPower, foePower, skill)
	local mine = isNum(myPower) and math.max(0, myPower) or 0
	local foe = isNum(foePower) and math.max(1, foePower) or 1
	local sk = isNum(skill) and clamp(skill, 0, 1) or 0
	local ratio = (mine / foe) * (1 - 0.15 * sk)
	for _, d in ipairs(BattleLayout.DIFFICULTY) do
		if ratio >= d.min then
			return { key = d.key, label = d.label, rgb = d.rgb, ratio = ratio }
		end
	end
	local last = BattleLayout.DIFFICULTY[#BattleLayout.DIFFICULTY]
	return { key = last.key, label = last.label, rgb = last.rgb, ratio = ratio }
end
local function teamPowerOf(Battle, team)
	local sum = 0
	if type(Battle) == "table" and type(Battle.power) == "function" and type(team) == "table" then
		for _, u in ipairs(team) do
			local ok, pw = pcall(Battle.power, u)
			if ok and isNum(pw) then
				sum = sum + pw
			end
		end
	end
	return math.floor(sum)
end
-- ctx = { Config, Battle, Rewards (BattleRewards, facultatif), fmt (format des nombres, facultatif), best, floor, income, teamPower,
--         fightsLeft, repeatsLeft, pvp = { trophies, fightsLeft, hasDefense } }
-- Retour : liste de cartes { id = "tower" | "pvp", icon, title, foe, lines = { texte... }, reward, difficulty = {label, rgb}, recommend, enabled, note, floor }
function BattleLayout.fightMenu(ctx)
	local c = type(ctx) == "table" and ctx or {}
	local Config, Battle = c.Config, c.Battle
	local fmt = type(c.fmt) == "function" and c.fmt or function(n)
		return tostring(math.floor(n))
	end
	local out = {}
	if type(Config) ~= "table" or type(Config.TOWER) ~= "table" then
		return out
	end
	local TW = Config.TOWER
	local best = int(c.best, 0) or 0
	local top = math.min(TW.floors, best + 1)
	local floor = clamp(int(c.floor, top) or top, 1, top)
	local income = isNum(c.income) and math.max(0, c.income) or 0
	local mine = isNum(c.teamPower) and c.teamPower or 0
	-- 1) Tour des Dresseurs, étage choisi (‹ › dans la carte)
	local first = floor > best
	local foeTeam
	if type(Battle) == "table" and type(Battle.towerTeam) == "function" then
		local ok, t = pcall(Battle.towerTeam, Config, floor)
		foeTeam = ok and t or nil
	end
	local foePower = teamPowerOf(Battle, foeTeam)
	local skill = (type(Battle) == "table" and type(Battle.towerAI) == "function") and Battle.towerAI(floor).skill or 0
	local tierI = type(Config.towerTier) == "function" and Config.towerTier(floor) or 1
	local tierName = (Config.TIERS and Config.TIERS[tierI] and Config.TIERS[tierI].name) or "?"
	local boss = TW.bosses and TW.bosses[floor] ~= nil
	local coins
	if type(c.Rewards) == "table" and type(c.Rewards.makeCard) == "function" then
		local ok, card = pcall(c.Rewards.makeCard, Config, "coins", { floor = floor, income = income, mode = first and "first" or "repeat" })
		coins = ok and type(card) == "table" and card.amount or nil
	end
	local reward = (first and "1re victoire : 3 cartes au choix" or "Répétition : 3 cartes au choix") .. (coins and (" · ≈ " .. fmt(coins) .. " pièces") or "")
	if boss and first then
		reward = reward .. " · œuf garanti"
	end
	local left = first and (int(c.fightsLeft, 0) or 0) or (int(c.repeatsLeft, 0) or 0)
	local diff = BattleLayout.difficulty(mine, foePower, skill)
	out[#out + 1] = {
		id = "tower", icon = boss and "👑" or "🗼", floor = floor, top = top,
		title = "Tour · étage " .. floor .. (boss and " (boss)" or ""),
		foe = (type(Config.towerFoeName) == "function" and Config.towerFoeName(floor) or ("Dresseur " .. floor)) .. " · " .. tierName,
		difficulty = diff, ai = BattleLayout.aiLabel(skill),
		recommend = "Puissance conseillée : " .. fmt(foePower) .. " (ton équipe : " .. fmt(mine) .. ")",
		reward = reward,
		enabled = left > 0, note = left > 0 and ((first and "Combats restants : " or "Répétitions récompensées : ") .. left) or (first and "Plus de combats aujourd'hui" or "Répétitions du jour épuisées (combat sans récompense)"),
		canPrev = floor > 1, canNext = floor < top,
	}
	if not first and left <= 0 then
		out[#out].enabled = true -- une répétition reste jouable (le serveur la refuse ou la joue sans récompense : il décide)
	end
	-- 2) Classé (défense enregistrée d'un autre joueur, IA experte qui joue SON ordre)
	local pv = type(c.pvp) == "table" and c.pvp or {}
	local trophies = int(pv.trophies, 0) or 0
	local pleft = int(pv.fightsLeft, 0) or 0
	local nextTier
	local seasons = Config.LEAGUE_SEASON and Config.LEAGUE_SEASON.rewards or (Config.PVP and Config.PVP.rewards) or {}
	for _, r in ipairs(seasons) do
		if type(r) == "table" and isNum(r.trophies) and r.trophies > trophies and nextTier == nil then
			nextTier = r
		end
	end
	local pvpReward = "Victoire : +10 à +40 trophées · défaite : -" .. tostring((Config.PVP and Config.PVP.loss) or 15)
	if nextTier then
		local sc = type(Config.seasonCoins) == "function" and Config.seasonCoins(nextTier, income) or 0
		pvpReward = pvpReward .. " · fin de saison à " .. nextTier.trophies .. " : " .. (sc > 0 and ("≈ " .. fmt(sc) .. " pièces + ") or "") .. "œuf"
	end
	local pskill = (type(Battle) == "table" and type(Battle.AI_PVP) == "table" and Battle.AI_PVP.skill) or 0.8
	out[#out + 1] = {
		id = "pvp", icon = "🏆",
		title = "Classé · " .. trophies .. " trophées",
		foe = "Défense d'un joueur de ton niveau",
		difficulty = BattleLayout.difficulty(1, 1, pskill), ai = BattleLayout.aiLabel(pskill),
		recommend = "Adversaire choisi selon tes trophées",
		reward = pvpReward,
		enabled = pv.hasDefense == true and pleft > 0,
		note = (pv.hasDefense ~= true) and "Enregistre d'abord ta défense (🛡 dans l'écran d'équipe)" or (pleft > 0 and ("Combats classés restants : " .. pleft) or "Plus de combats classés aujourd'hui"),
	}
	return out
end
-- Disposition du menu dans un corps de `w` x `h` : 1 colonne en portrait / téléphone (w < 460), 2 sinon ; cartes d'au moins 150 px de haut, bouton « Choisir »
-- et flèches d'étage >= MIN_TOUCH. Retour { cols, cardW, cardH, cards = { rect }, total } (le corps défile si total > h).
function BattleLayout.menuRects(w, h, n)
	local W = isNum(w) and math.max(240, math.floor(w)) or 340
	local count = isNum(n) and clamp(math.floor(n), 0, 6) or 2
	local g = BattleLayout.GAP
	local cols = W >= 460 and 2 or 1
	local cardW = math.floor((W - (cols - 1) * g) / cols)
	local cardH = 168
	local out = { cols = cols, cardW = cardW, cardH = cardH, cards = {} }
	for i = 1, count do
		local col, row = (i - 1) % cols, (i - 1) // cols
		out.cards[i] = rect(col * (cardW + g), row * (cardH + g), cardW, cardH)
	end
	local rows = math.max(1, math.ceil(count / cols))
	out.total = rows * cardH + (rows - 1) * g
	out.button = { w = math.min(cardW - 16, 150), h = BattleLayout.MIN_TOUCH }
	return out
end

return BattleLayout
