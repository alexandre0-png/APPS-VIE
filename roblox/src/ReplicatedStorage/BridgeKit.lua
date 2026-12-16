-- ModuleScript : ReplicatedStorage/Shared/BridgeKit
-- PASSE 4 DÉCOR (« pont de bois cassé » vu sur capture : lisses qui se croisent et dépassent, planches décalées qui sortent des côtés, rails au sol
-- qui traversent les planches). Cause : le modèle Blender `props.bridge_rail` était posé PAR-DESSUS le pont procédural, mis à l'échelle de la
-- longueur du pont, avec ses propres planches et rambardes ; et les 5 planches procédurales se recouvraient de 0,1 stud (scintillement).
-- Ce module PUR décrit un pont (ou un ponton) de bois propre et symétrique, réutilisé par la carte (Scenery) et le hub (HubWorld) :
--   planches alignées et jointives (même largeur, jeu régulier de `gap`, aucune ne dépasse des côtés), deux garde-corps parallèles aux deux bords
--   (poteaux à intervalles réguliers, lisse haute et lisse basse qui s'arrêtent aux poteaux d'extrémité), culées de pierre sous les extrémités
--   (posées sur la berge, rien ne dépasse de l'emprise), pieux dans le lit, garde-corps invisibles solides (VAGUE 1) sur la ligne des poteaux.
-- Aucune dépendance Roblox : la sortie est une liste de « specs » (tables) que l'appelant transforme en Parts (Scenery, HubWorld).
-- Spec : { name, shape = "Block", size = { x, y, z } (z = le long du pont pour les pièces longitudinales), pos = { x, y, z }, yaw (radians),
--          color = { r, g, b }, mat = nom d'Enum.Material, collide, transp, role = "plank" | "post" | "rail" | "guard" | "abutment" | "pile", s, n }
-- s = abscisse le long du pont (0 au centre), n = décalage latéral : les tests vérifient l'emprise et la symétrie dans ce repère local.
local BridgeKit = {}
local atan2 = math.atan2 or math.atan -- Luau : math.atan2 ; Lua 5.4 (tests) : math.atan(y, x)

BridgeKit.WOOD = { 150, 104, 62 }
BridgeKit.WOOD_DARK = { 116, 80, 48 }
BridgeKit.STONE = { 138, 132, 124 }
BridgeKit.MIN_CLEAR = 8 -- largeur praticable minimale entre les garde-corps (studs)

BridgeKit.DEFAULTS = {
	plank = 2.4, -- longueur visée d'une planche (le long du pont) : le nombre est arrondi pour que le pas soit régulier
	gap = 0.1, -- jeu entre deux planches (jointives : aucune ne recouvre sa voisine, aucun scintillement)
	plankT = 0.3, -- épaisseur des planches
	postEvery = 7.5, -- intervalle visé entre deux poteaux
	post = 0.6, -- section d'un poteau
	postH = 3.2, -- hauteur des poteaux au-dessus du tablier
	railT = 0.35, -- section d'une lisse
	railLevels = { 0.5, 1 }, -- lisses : fraction de la hauteur des poteaux (lisse basse au milieu, lisse haute au ras du sommet)
	abutLen = 2.5, -- longueur d'une culée (sous l'extrémité du tablier)
	groundY = 0, -- sol des berges
	bedY = 0.025, -- fond du lit (pieux)
	guardH = 3.2, -- garde-corps invisibles solides (Scenery.RAIL_H)
}

local function opt(o, k)
	local v = o[k]
	if v == nil then
		return BridgeKit.DEFAULTS[k]
	end
	return v
end

-- Repère du pont : axe (ux, uz) unitaire, normale (nx, nz) = axe tourné de 90°, yaw tel que CFrame.Angles(0, yaw, 0) envoie +Z local sur l'axe.
function BridgeKit.frame(ux, uz)
	local l = math.sqrt(ux * ux + uz * uz)
	if l < 1e-9 then
		ux, uz, l = 0, 1, 1
	end
	ux, uz = ux / l, uz / l
	return { ux = ux, uz = uz, nx = uz, nz = -ux, yaw = atan2(ux, uz) }
end

function BridgeKit.axisVector(axis)
	if axis == "EW" then
		return 1, 0
	end
	return 0, 1
end

-- Pont de bois complet. o = { x, z, ux, uz (ou axis = "NS" | "EW"), len, w, deckTop, piles = { s... }, abutments = "both" | "start" | "none",
-- guards = true|false, railLevels, postH, ... (voir DEFAULTS), name = préfixe des noms (« Bridge » par défaut), wood, woodDark, stone }.
-- Retourne { specs, deckTop, len, w, clear, frame, planks, posts }. Pur, déterministe.
function BridgeKit.wood(o)
	local ux, uz = o.ux, o.uz
	if ux == nil then
		ux, uz = BridgeKit.axisVector(o.axis)
	end
	local F = BridgeKit.frame(ux, uz)
	local len, w = o.len, o.w
	local top = o.deckTop or 0.7
	local prefix = o.name or "Bridge"
	local wood, dark, stone = o.wood or BridgeKit.WOOD, o.woodDark or BridgeKit.WOOD_DARK, o.stone or BridgeKit.STONE
	local plank, gap, pt = opt(o, "plank"), opt(o, "gap"), opt(o, "plankT")
	local post, postH, railT = opt(o, "post"), opt(o, "postH"), opt(o, "railT")
	local specs = {}
	local function at(s, n, y)
		return { o.x + F.ux * s + F.nx * n, y, o.z + F.uz * s + F.nz * n }
	end
	local function add(role, name, sx, sy, sz, s, n, y, color, mat, extra)
		local sp = { name = name, shape = "Block", size = { sx, sy, sz }, pos = at(s, n, y), yaw = F.yaw, color = color, mat = mat, collide = true, transp = 0, role = role, s = s, n = n, y = y }
		for k, v in pairs(extra or {}) do
			sp[k] = v
		end
		specs[#specs + 1] = sp
		return sp
	end
	-- planches : pas régulier, toutes de la largeur du tablier, jeu `gap` entre deux (première et dernière à gap/2 des extrémités)
	local count = math.max(2, math.floor(len / (plank + gap) + 0.5))
	local pitch = len / count
	for k = 1, count do
		local s = -len / 2 + pitch * (k - 0.5)
		add("plank", prefix .. "Plank", w, pt, pitch - gap, s, 0, top - pt / 2, wood, "WoodPlanks")
	end
	-- poteaux : alignés sur les deux bords, mêmes abscisses des deux côtés, premier et dernier au ras des extrémités
	local m = math.max(2, math.ceil(len / opt(o, "postEvery")) + 1)
	local s0 = len / 2 - post / 2 - 0.05
	local edge = w / 2 - post / 2
	local postS = {}
	for j = 0, m - 1 do
		postS[#postS + 1] = -s0 + (2 * s0) * j / (m - 1)
	end
	for _, side in ipairs({ -1, 1 }) do
		for _, s in ipairs(postS) do
			add("post", prefix .. "Post", post, postH, post, s, side * edge, top + postH / 2, dark, "Wood")
		end
	end
	-- lisses : d'un poteau d'extrémité à l'autre, jamais au-delà ; parallèles à l'axe ; ouvertes aux deux bouts du pont (accès)
	-- Les lisses finissent DANS les poteaux d'extrémité (pas au ras de leur face) et la lisse haute reste 0,15 sous leur sommet :
	-- aucune face de lisse coplanaire avec une face de poteau (z-fighting relevé par le test « surfaces coplanaires » du hub).
	local railLen = 2 * s0 + post * 0.5
	local guardLen = 2 * s0 + post
	for _, side in ipairs({ -1, 1 }) do
		for _, f in ipairs(o.railLevels or BridgeKit.DEFAULTS.railLevels) do
			local cy = top + math.min(postH * f, postH - railT / 2 - 0.15)
			add("rail", prefix .. "Rail", railT, railT, railLen, 0, side * edge, cy, wood, "Wood")
		end
	end
	-- garde-corps invisibles solides sur la ligne des poteaux (on ne tombe pas du pont ; VAGUE 1)
	if o.guards ~= false then
		local gh = opt(o, "guardH")
		for _, side in ipairs({ -1, 1 }) do
			add("guard", prefix .. "Guard", 0.4, gh, guardLen, 0, side * edge, top + gh / 2, wood, "SmoothPlastic", { transp = 1, canQuery = false, canTouch = false })
		end
	end
	-- culées de pierre sous les extrémités (posées sur la berge, enfoncées de 0,4 ; dessus contre le dessous des planches)
	local ab = o.abutments or "both"
	local abL = opt(o, "abutLen")
	local gy = opt(o, "groundY")
	local abBottom, abTop = gy - 0.4, top - pt
	if ab ~= "none" and abTop > abBottom + 0.05 then
		for _, sgn in ipairs(ab == "start" and { -1 } or { -1, 1 }) do
			add("abutment", prefix .. "Abutment", w, abTop - abBottom, abL, sgn * (len / 2 - abL / 2), 0, (abTop + abBottom) / 2, stone, "Cobblestone")
		end
	end
	-- pieux plantés dans le lit sous les bords du tablier
	local bed = opt(o, "bedY")
	local pileTop, pileBottom = top - pt, bed - 0.3
	for _, s in ipairs(o.piles or {}) do
		for _, side in ipairs({ -1, 1 }) do
			add("pile", prefix .. "Pile", 0.7, pileTop - pileBottom, 0.7, s, side * (w / 2 - 0.6), (pileTop + pileBottom) / 2, dark, "Wood")
		end
	end
	return { specs = specs, deckTop = top, len = len, w = w, clear = w - 2 * post, frame = F, planks = count, posts = m, center = { o.x, o.z } }
end

-- Position locale (s, n, y) d'un point monde dans le repère du pont (tests).
function BridgeKit.toLocal(b, x, z)
	local F = b.frame
	local dx, dz = x - b.center[1], z - b.center[2]
	return dx * F.ux + dz * F.uz, dx * F.nx + dz * F.nz
end

return BridgeKit
