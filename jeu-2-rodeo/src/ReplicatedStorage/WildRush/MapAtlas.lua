-- MapAtlas : logique PURE de la CARTE VISUELLE (retour « Pas assez visuel » sur la carte des iles, 2026-12-16).
-- Aucune API Roblox (testable sous Lune) ; MapUI dessine ce que ce module calcule.
--   * mise en page : panneau en zone sure (HudLayout.panel), barre de titre (titre, bouton coffre compact, croix),
--     bandeau fin de 3 compteurs, puis la carte : mer + 5 iles visibles ENSEMBLE ; carte verticale en zigzag sur un
--     ecran haut (telephone portrait, tablette portrait), horizontale sur un ecran large (paysage, PC) ;
--   * formes des iles par biome (Land = terre, Scene = mini-scene : acacias, arbres ronds, montagnes, banquise, temple
--     et muraille), coordonnees normalisees (0 a 1) dans l'ile ;
--   * contenu de chaque ile (nom court, anneau « n/5 », especes, couronne de boss, caisses pretes, condition) et de la
--     fiche detaillee (objectifs avec barres, especes, recompenses, « Y aller ») ;
--   * REGLES : une ile verrouillee ne montre ses especes qu'en silhouette, ni nom de boss ni recompense ; aucune variante
--     (rare, doree) n'est jamais montree sur la carte : seulement la couleur de base de l'espece.
local HudLayout, Islands, AlbumModel, UIImages
if script and script.Parent then
	HudLayout = require(script.Parent:WaitForChild("HudLayout"))
	Islands = require(script.Parent:WaitForChild("Islands"))
	AlbumModel = require(script.Parent:WaitForChild("AlbumModel"))
	UIImages = require(script.Parent:WaitForChild("UIImages"))
else
	HudLayout = require("./HudLayout")
	Islands = require("./Islands")
	AlbumModel = require("./AlbumModel")
	UIImages = require("./UIImages")
end

local MapAtlas = {}

MapAtlas.LEVELS = 5
MapAtlas.MIN_ISLAND = 96 -- px : hauteur minimale d'une ile (nom, anneau et especes lisibles)
MapAtlas.MIN_TEXT = 16
MapAtlas.SILHOUETTE = { 40, 48, 60 } -- espece inconnue (ou ile verrouillee) : silhouette sombre
MapAtlas.ShortNames = {
	Savanna = "Savane",
	Jungle = "Jungle",
	Glacier = "Montagnes",
	Polar = "Polaire",
	Antique = "Antique",
}

local function finite(v, default)
	return (type(v) == "number" and v == v and v > -math.huge and v < math.huge) and v or default
end

local function rect(x, y, w, h)
	return { x = x, y = y, w = w, h = h, right = x + w, bottom = y + h }
end
MapAtlas.rect = rect

-- Rectangles qui se chevauchent (bords qui se touchent = non).
function MapAtlas.overlaps(a, b)
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

-- Largeur approximative d'un texte (police epaisse) : 0,56 x taille par caractere.
function MapAtlas.textWidth(text, size)
	return math.ceil(utf8.len(tostring(text or "")) or #tostring(text or "")) * size * 0.56
end

-- ===== MISE EN PAGE DE L'ECRAN =====
-- viewW, viewH : taille de l'ecran (px) ; insets : { top, left, right, bottom } (UiKit.insets) ; opts.minText : texte
-- minimal de l'appareil (DeviceProfile, 18 sur TV). Coordonnees des blocs relatives au panneau (Panel = ecran).
function MapAtlas.layout(viewW, viewH, insets, opts)
	opts = type(opts) == "table" and opts or {}
	local P = HudLayout.panel(viewW, viewH, insets, { frac = 0.94, maxW = 1400, maxH = 940, minW = 300, minH = 260 })
	local m = P.Margin
	local hm = math.floor(m / 2)
	local minText = math.max(MapAtlas.MIN_TEXT, finite(opts.minText, MapAtlas.MIN_TEXT))
	local body = math.max(minText, P.BodySize)
	local close = P.Close.w
	local out = {
		Panel = rect(P.x, P.y, P.w, P.h),
		Portrait = P.Portrait,
		Margin = m,
		TitleSize = math.max(P.TitleSize, minText),
		BodySize = body,
		SmallSize = minText,
		Close = rect(P.Close.x, P.Close.y, close, close),
		Rewards = rect(P.Close.x - hm - close, P.Close.y, close, close),
	}
	out.Title = rect(m, P.Close.y, math.max(out.Rewards.x - hm - m, 60), close)
	-- bandeau fin des compteurs (explorations / rencontrees / capturees)
	local bandH = math.max(32, body + 12)
	out.Band = rect(m, P.HeaderH + hm, P.w - 2 * m, bandH)
	local gap = 6
	local cw = math.floor((out.Band.w - 2 * gap) / 3)
	out.Counters = {}
	for i = 1, 3 do
		table.insert(out.Counters, rect(out.Band.x + (i - 1) * (cw + gap), out.Band.y, cw, bandH))
	end
	-- la carte
	local mapY = out.Band.bottom + hm
	out.Map = rect(m, mapY, P.w - 2 * m, math.max(P.h - mapY - m, 80))
	-- fiche detaillee : couvre le bandeau et la carte (la barre de titre reste visible)
	out.Sheet = rect(m, out.Band.y, P.w - 2 * m, out.Map.bottom - out.Band.y)
	out.Atlas = MapAtlas.atlas(out.Map.w, out.Map.h, body)
	return out
end

-- Disposition des 5 iles dans la carte (W x H px). Vertical (ecran haut) : zigzag gauche / droite, deux iles voisines
-- sont sur des cotes opposes (leurs bandes verticales peuvent se recouvrir, jamais leurs rectangles). Horizontal :
-- colonnes, hauteur alternee. Si la place manque, la toile (Canvas) depasse un peu : defilement court.
-- Retour : { Vertical, CanvasW, CanvasH, Islands = { rect par ile (+ cx, cy) }, Scroll = px a defiler }.
function MapAtlas.atlas(W, H, bodySize, n)
	W = math.max(finite(W, 320), 160)
	H = math.max(finite(H, 400), 80)
	n = n or 5
	local text = math.max(MapAtlas.MIN_TEXT, finite(bodySize, 18))
	local vertical = H > W * 1.05
	local out = { Vertical = vertical, Islands = {} }
	local minH = math.max(MapAtlas.MIN_ISLAND, text * 5)
	if vertical then
		local pad = math.clamp(math.floor(W * 0.03), 6, 16)
		local side = math.floor(W * 0.06)
		local iw = math.floor(W * 0.42)
		local ih = math.clamp(math.floor(iw * 0.95), minH, 300)
		local k = 0.62 -- pas vertical minimal (part de la hauteur d'une ile) : voisines sur des cotes opposes
		if (H - 2 * pad - ih) / (n - 1) < k * ih then
			ih = math.max(minH, math.floor((H - 2 * pad) / (1 + (n - 1) * k)))
		end
		local step = math.clamp((H - 2 * pad - ih) / (n - 1), k * ih, 1.1 * ih)
		local used = ih + (n - 1) * step
		out.CanvasW = W
		out.CanvasH = math.max(H, math.ceil(used + 2 * pad))
		local y0 = math.floor((out.CanvasH - used) / 2)
		for i = 1, n do
			local x = (i % 2 == 1) and side or (W - side - iw)
			local r = rect(x, math.floor(y0 + (i - 1) * step), iw, ih)
			r.cx, r.cy = r.x + iw / 2, r.y + ih / 2
			table.insert(out.Islands, r)
		end
	else
		local pad = math.clamp(math.floor(H * 0.04), 6, 16)
		local gap = math.clamp(math.floor(W * 0.035), 12, 60)
		local iw = math.max(90, math.floor((W - 2 * pad - (n - 1) * gap) / n))
		local ih = math.clamp(math.min(math.floor(iw * 1.25), H - 2 * pad), math.min(minH, H - 2 * pad), 340)
		-- ecran large ET haut (PC) : deux rangees en quinconce, voisines en haut / en bas (rectangles disjoints) et
		-- colonnes qui se recouvrent : iles bien plus grandes ; gardees seulement si elles y gagnent
		local k = 0.62
		local gapY = math.max(10, math.floor(H * 0.03))
		local iwS = math.floor((W - 2 * pad) / (1 + (n - 1) * k))
		local ihS = math.min(math.floor(iwS * 0.95), math.floor((H - 2 * pad - gapY) / 2), 380)
		iwS = math.min(iwS, math.floor(ihS / 0.8))
		if ihS >= minH and ihS > ih then
			local step = math.floor(iwS * k)
			local usedW = iwS + (n - 1) * step
			local rowGap = math.min(H - 2 * pad - 2 * ihS, ihS)
			local y0 = math.floor((H - 2 * ihS - rowGap) / 2)
			local x0 = math.floor((W - usedW) / 2)
			out.CanvasW, out.CanvasH = W, H
			for i = 1, n do
				local r = rect(x0 + (i - 1) * step, y0 + ((i % 2 == 0) and (ihS + rowGap) or 0), iwS, ihS)
				r.cx, r.cy = r.x + iwS / 2, r.y + ihS / 2
				table.insert(out.Islands, r)
			end
			out.Staggered = true
		else
			local zig = math.clamp(H - 2 * pad - ih, 0, math.floor(ih * 0.5))
			out.CanvasW = math.max(W, 2 * pad + n * iw + (n - 1) * gap)
			out.CanvasH = H
			local x0 = math.floor((out.CanvasW - (n * iw + (n - 1) * gap)) / 2)
			local y0 = math.floor((H - ih - zig) / 2)
			for i = 1, n do
				local r = rect(x0 + (i - 1) * (iw + gap), y0 + ((i % 2 == 0) and zig or 0), iw, ih)
				r.cx, r.cy = r.x + iw / 2, r.y + ih / 2
				table.insert(out.Islands, r)
			end
		end
	end
	out.Scroll = math.max(out.CanvasW - W, out.CanvasH - H, 0)
	return out
end

-- Petit bateau pres de l'ile actuelle : sur le bord exterieur, en bas, toujours dans la toile.
function MapAtlas.boat(atlas, index)
	local r = atlas.Islands[index] or atlas.Islands[1]
	local b = math.clamp(math.floor(math.min(r.w, r.h) * 0.28), 26, 56)
	local x
	if atlas.Vertical then
		x = (index % 2 == 1) and (r.x - math.floor(b * 0.45)) or (r.right - math.floor(b * 0.55))
	else
		x = r.x - math.floor(b * 0.35)
	end
	local y = r.bottom - math.floor(b * 0.75)
	x = math.clamp(x, 2, math.max(atlas.CanvasW - b - 2, 2))
	y = math.clamp(y, 2, math.max(atlas.CanvasH - b - 2, 2))
	return rect(x, y, b, b)
end

-- Contenu d'une ile (px, relatif a l'ile) : plaque du nom, anneau de niveau, zone des especes, couronne, caisses,
-- cadenas, ligne de condition, drapeau de l'ile actuelle. Tout reste dans l'ile.
function MapAtlas.islandParts(iw, ih, textSize, condition, name)
	local t = math.max(MapAtlas.MIN_TEXT, finite(textSize, 16))
	local small = math.min(iw, ih)
	local nameH = t + 8
	local crown = math.clamp(math.floor(small * 0.2), 22, 40)
	local ring = math.clamp(math.floor(small * 0.32), 38, 64)
	local parts = {
		-- plaque du nom : juste la largeur du nom (bornee par la couronne)
		Name = rect(
			2,
			0,
			math.clamp(math.ceil(MapAtlas.textWidth(name or "Montagnes", t)) + 20, 40, math.max(iw - crown - 6, 40)),
			nameH
		),
		Crown = rect(iw - crown - 2, 0, crown, crown),
		Land = rect(0, math.floor(nameH * 0.45), iw, ih - math.floor(nameH * 0.45)),
		Ring = rect(3, ih - ring - 3, ring, ring),
		Lock = nil,
		Flag = rect(
			math.floor(iw * 0.62),
			math.floor(ih * 0.2),
			math.max(16, math.floor(small * 0.18)),
			math.floor(ih * 0.3)
		),
	}
	parts.Species = rect(ring + 9, ih - ring - 1, math.max(iw - ring - 13, 20), ring - 2)
	parts.Crate = rect(math.max(ring - 12, 0), ih - ring - 12, 26, 26)
	local lock = math.clamp(math.floor(small * 0.34), 30, 80)
	parts.Lock = rect(math.floor((iw - lock) / 2), math.floor(ih * 0.44 - lock / 2), lock, lock)
	-- condition d'une ile verrouillee : une ligne (deux si l'ile est etroite), en bas de l'ile
	local lines = MapAtlas.textWidth(condition or "", t) > iw - 12 and 2 or 1
	local ch = lines * (t + 2) + 6
	parts.Condition = rect(4, ih - ch - 3, iw - 8, ch)
	parts.ConditionLines = lines
	return parts
end

-- Grille des pastilles d'especes dans une zone w x h : 1 a 3 rangees, la plus grande pastille possible (8 a 32 px).
function MapAtlas.speciesGrid(count, w, h)
	count = math.max(0, math.floor(finite(count, 0)))
	local best = { Cols = 0, Rows = 0, Size = 0, Cells = {} }
	if count == 0 then
		return best
	end
	for rows = 1, 3 do
		local cols = math.ceil(count / rows)
		local size = math.min(math.floor(w / cols) - 2, math.floor(h / rows) - 2, 32)
		if size > best.Size then
			best = { Cols = cols, Rows = rows, Size = size, Cells = {} }
		end
	end
	best.Size = math.max(best.Size, 8)
	local step = best.Size + 2
	for i = 1, count do
		local c = (i - 1) % best.Cols
		local r = math.floor((i - 1) / best.Cols)
		table.insert(best.Cells, rect(c * step, r * step, best.Size, best.Size))
	end
	return best
end

-- Points de l'anneau de niveau : 5 segments (pastilles) autour du medaillon, de midi dans le sens horaire. Positions
-- normalisees (0 a 1) dans le medaillon ; Filled = niveau valide.
function MapAtlas.ringDots(done, levels)
	local n = math.max(1, math.floor(finite(levels, MapAtlas.LEVELS)))
	local d = math.clamp(math.floor(finite(done, 0)), 0, n)
	local out = {}
	for i = 1, n do
		local a = math.rad(-90 + (i - 1) * 360 / n)
		table.insert(out, { Index = i, X = 0.5 + 0.43 * math.cos(a), Y = 0.5 + 0.43 * math.sin(a), Filled = i <= d })
	end
	return out
end

-- Tirets du chemin entre deux iles a et b (rects avec cx, cy) : du centre au centre, sans les tirets caches au coeur
-- des iles. Tiret = { x, y (centre), len, rot (degres) }.
function MapAtlas.pathDashes(a, b, dash, space)
	dash = finite(dash, 10)
	space = finite(space, 8)
	local dx, dy = b.cx - a.cx, b.cy - a.cy
	local len = math.sqrt(dx * dx + dy * dy)
	local out = {}
	if len < 1 then
		return out
	end
	local rot = math.deg(math.atan2(dy, dx))
	local function inside(r, x, y)
		local ix, iy = r.w * 0.3, r.h * 0.3
		return x > r.cx - ix and x < r.cx + ix and y > r.cy - iy and y < r.cy + iy
	end
	local t = dash / 2
	while t < len do
		local x, y = a.cx + dx * t / len, a.cy + dy * t / len
		if not inside(a, x, y) and not inside(b, x, y) then
			table.insert(out, { x = x, y = y, len = dash, rot = rot })
		end
		t += dash + space
	end
	return out
end

-- Vagues legeres sur la mer : positions deterministes (aucun hasard a chaque ouverture), normalisees.
function MapAtlas.waves(count)
	local out = {}
	local seed = 7
	for i = 1, (count or 14) do
		seed = (seed * 1103515245 + 12345) % 2147483648
		local x = (seed % 1000) / 1000
		seed = (seed * 1103515245 + 12345) % 2147483648
		local y = (seed % 1000) / 1000
		table.insert(out, { X = 0.04 + 0.92 * x, Y = 0.04 + 0.92 * y, W = 0.05 + 0.03 * (i % 3), Phase = i % 2 })
	end
	return out
end

-- Manette : ile suivante / precedente dans l'ordre de progression (le cycle boucle).
function MapAtlas.padNeighbors(index, count)
	count = count or 5
	local nextI = index % count + 1
	local prevI = (index - 2) % count + 1
	return nextI, prevI
end

-- ===== FORMES DES ILES PAR BIOME =====
-- Kind = nom de la forme (Frame « Land_<Kind><n> » ou « Scene_<Kind><n> ») ; Round = arrondi px (999 = cercle).
local function s(kind, color, x, y, w, h, rot, round)
	return { Kind = kind, Color = color, X = x, Y = y, W = w, H = h, Rot = rot or 0, Round = round or 0 }
end
MapAtlas.Art = {
	Savanna = { -- grande ile ovale de sable, herbe, deux acacias, dune et rocher rouge
		Shore = { 246, 226, 160 },
		Land = {
			s("Sand", { 236, 206, 120 }, 0.5, 0.56, 0.96, 0.78, 0, 999),
			s("Grass", { 200, 176, 84 }, 0.5, 0.55, 0.78, 0.58, 0, 999),
		},
		Scene = {
			s("Dune", { 222, 190, 100 }, 0.3, 0.66, 0.34, 0.12, 0, 999),
			s("Trunk", { 120, 82, 50 }, 0.34, 0.46, 0.035, 0.2),
			s("Crown", { 112, 150, 60 }, 0.34, 0.36, 0.3, 0.08, 0, 999),
			s("Trunk", { 120, 82, 50 }, 0.66, 0.5, 0.03, 0.16),
			s("Crown", { 120, 160, 64 }, 0.66, 0.42, 0.24, 0.07, 0, 999),
			s("Rock", { 190, 96, 60 }, 0.52, 0.62, 0.1, 0.08, 0, 6),
		},
	},
	Jungle = { -- ile en trefle (trois lobes verts), riviere, arbres ronds, fleur
		Shore = { 224, 214, 150 },
		Land = {
			s("Lobe", { 52, 132, 64 }, 0.32, 0.6, 0.56, 0.6, 0, 999),
			s("Lobe", { 46, 120, 58 }, 0.68, 0.6, 0.56, 0.6, 0, 999),
			s("Lobe", { 58, 142, 70 }, 0.5, 0.42, 0.56, 0.56, 0, 999),
		},
		Scene = {
			s("River", { 70, 160, 210 }, 0.5, 0.64, 0.62, 0.05, -18, 6),
			s("Tree", { 34, 92, 44 }, 0.3, 0.46, 0.2, 0.22, 0, 999),
			s("Tree", { 80, 160, 70 }, 0.52, 0.36, 0.22, 0.24, 0, 999),
			s("Tree", { 40, 104, 50 }, 0.7, 0.48, 0.2, 0.22, 0, 999),
			s("Flower", { 236, 80, 120 }, 0.42, 0.7, 0.06, 0.06, 0, 999),
		},
	},
	Glacier = { -- ile rocheuse anguleuse, trois montagnes enneigees, lac gele
		Shore = { 200, 214, 228 },
		Land = {
			s("Rock", { 120, 140, 166 }, 0.5, 0.58, 0.88, 0.7, 0, 18),
			s("Ice", { 176, 214, 240 }, 0.5, 0.78, 0.7, 0.16, 0, 999),
		},
		Scene = {
			s("Mountain", { 92, 112, 144 }, 0.3, 0.52, 0.3, 0.3, 45),
			s("Snowcap", { 248, 252, 255 }, 0.3, 0.42, 0.13, 0.13, 45),
			s("Mountain", { 104, 126, 160 }, 0.6, 0.48, 0.36, 0.36, 45),
			s("Snowcap", { 240, 248, 255 }, 0.6, 0.36, 0.15, 0.15, 45),
			s("Mountain", { 84, 104, 136 }, 0.8, 0.58, 0.22, 0.22, 45),
		},
	},
	Polar = { -- banquise en plaques blanches, icebergs, neige
		Shore = { 220, 238, 252 },
		Land = {
			s("Floe", { 236, 246, 255 }, 0.36, 0.6, 0.6, 0.5, -6, 22),
			s("Floe", { 226, 240, 252 }, 0.7, 0.66, 0.44, 0.36, 8, 18),
			s("Floe", { 244, 250, 255 }, 0.58, 0.4, 0.4, 0.3, 4, 16),
		},
		Scene = {
			s("Berg", { 190, 224, 248 }, 0.34, 0.5, 0.2, 0.2, 45),
			s("Berg", { 206, 234, 252 }, 0.68, 0.56, 0.14, 0.14, 45),
			s("Igloo", { 255, 255, 255 }, 0.52, 0.66, 0.16, 0.12, 0, 999),
			s("Snow", { 255, 255, 255 }, 0.22, 0.36, 0.04, 0.04, 0, 999),
			s("Snow", { 255, 255, 255 }, 0.8, 0.34, 0.04, 0.04, 0, 999),
		},
	},
	Antique = { -- plateau rectangulaire, temple a colonnes et muraille crenelee
		Shore = { 240, 226, 190 },
		Land = {
			s("Plateau", { 216, 196, 150 }, 0.5, 0.58, 0.9, 0.68, 0, 10),
			s("Terrace", { 196, 176, 132 }, 0.5, 0.8, 0.8, 0.12, 0, 6),
		},
		Scene = {
			s("Roof", { 244, 240, 230 }, 0.36, 0.36, 0.34, 0.06, 0, 4),
			s("Column", { 250, 248, 240 }, 0.24, 0.47, 0.04, 0.16, 0, 2),
			s("Column", { 250, 248, 240 }, 0.32, 0.47, 0.04, 0.16, 0, 2),
			s("Column", { 250, 248, 240 }, 0.4, 0.47, 0.04, 0.16, 0, 2),
			s("Column", { 250, 248, 240 }, 0.48, 0.47, 0.04, 0.16, 0, 2),
			s("Wall", { 170, 130, 92 }, 0.74, 0.6, 0.3, 0.07, 0, 2),
			s("Crenel", { 170, 130, 92 }, 0.64, 0.55, 0.05, 0.04),
			s("Crenel", { 170, 130, 92 }, 0.74, 0.55, 0.05, 0.04),
			s("Crenel", { 170, 130, 92 }, 0.84, 0.55, 0.05, 0.04),
		},
	},
}

-- Couleur grisee (ile verrouillee) : melange vers le gris, plus sombre.
function MapAtlas.grey(c)
	local l = 0.3 * c[1] + 0.59 * c[2] + 0.11 * c[3]
	local function mix(v)
		return math.floor((v * 0.2 + l * 0.8) * 0.62)
	end
	return { mix(c[1]), mix(c[2]), mix(c[3]) }
end

-- ===== CONTENU DES ILES =====
local function setOf(list)
	local out = {}
	for _, v in ipairs(type(list) == "table" and list or {}) do
		out[v] = true
	end
	return out
end

-- Especes d'une ile pour la carte : { Id, Name, State ("captured"|"seen"|"unknown"), Color, Image }. Ile verrouillee :
-- tout en silhouette (« ? », sans image ni couleur). Jamais de variante : couleur de base, aucun badge.
function MapAtlas.speciesOf(entries, islandId, locked)
	local out = {}
	for _, e in ipairs(entries or {}) do
		if e.Island == islandId then
			local state = locked and "unknown" or e.State
			local known = state ~= "unknown"
			table.insert(out, {
				Id = e.Id,
				Name = known and e.RealName or AlbumModel.UNKNOWN_NAME,
				State = state,
				Color = known and e.Color or MapAtlas.SILHOUETTE,
				Image = known and UIImages.Species[e.Id] or nil,
			})
		end
	end
	return out
end

-- Iles de la carte : les lignes de MapModel.islandRows (etat, niveau) completees pour le dessin. opts = { bosses,
-- entries (AlbumModel.entries ; calcule depuis progress sinon) }.
function MapAtlas.islands(rows, progress, opts)
	opts = type(opts) == "table" and opts or {}
	local p = type(progress) == "table" and progress or {}
	local entries = opts.entries or AlbumModel.entries(p)
	local bosses = opts.bosses or {}
	local crates = {}
	for _, c in ipairs(type(p.Crates) == "table" and p.Crates or {}) do
		if type(c) == "table" and c.Island then
			crates[c.Island] = (crates[c.Island] or 0) + math.max(0, tonumber(c.Count) or 0)
		end
	end
	local out = {}
	for i, row in ipairs(rows or {}) do
		local locked = row.State == "locked"
		local prev = Islands.Order[i - 1]
		local isl = table.clone(row)
		isl.ShortName = MapAtlas.ShortNames[row.Id] or row.Name
		isl.Locked = locked
		isl.Species = MapAtlas.speciesOf(entries, row.Id, locked)
		isl.Crates = locked and 0 or (crates[row.Id] or 0)
		isl.BossName = locked and "?" or tostring(bosses[row.Id] or "?")
		isl.BossBeaten = row.State == "done"
		isl.RingText = locked and "" or string.format("%d/%d", row.Done or 0, MapAtlas.LEVELS)
		isl.Condition = (locked and prev) and ("Finis " .. (MapAtlas.ShortNames[prev] or prev)) or nil
		isl.ConditionLong = (locked and prev)
				and string.format("Bats le boss final de %s pour ouvrir cette île.", Islands.Names[prev] or prev)
			or nil
		local seen, captured = 0, 0
		for _, sp in ipairs(isl.Species) do
			seen += sp.State ~= "unknown" and 1 or 0
			captured += sp.State == "captured" and 1 or 0
		end
		isl.SeenCount, isl.CapturedCount = seen, captured
		table.insert(out, isl)
	end
	return out
end

-- Compteurs du bandeau (ile en cours, IslandStats du serveur) : explorations, rencontrees, capturees.
-- wide = vrai si le libelle tient a cote du nombre. Icon = image UIImages (repli dessine par MapUI).
function MapAtlas.counters(stats, wide)
	local st = type(stats) == "table" and stats or {}
	local expl = math.max(0, math.floor(tonumber(st.Explorations) or 0))
	local total = math.max(0, math.floor(tonumber(st.SpeciesTotal) or 0))
	local seen = math.max(0, math.floor(tonumber(st.Seen) or 0))
	local cap = math.max(0, math.floor(tonumber(st.Captured) or 0))
	local list = {
		{
			Key = "Explorations",
			Value = tostring(expl),
			Word = expl > 1 and "explorations" or "exploration",
			Icon = "carte",
		},
		{ Key = "Seen", Value = string.format("%d/%d", seen, total), Word = "rencontrées", Icon = "patte" },
		{ Key = "Captured", Value = string.format("%d/%d", cap, total), Word = "capturées", Icon = "coche" },
	}
	for _, c in ipairs(list) do
		c.Text = wide and (c.Value .. " " .. c.Word) or c.Value
	end
	return list
end

-- Le libelle des compteurs tient-il dans une case de largeur w (icone comprise) ?
function MapAtlas.countersWide(w, textSize)
	return w - (textSize + 14) >= MapAtlas.textWidth("10/13 explorations", textSize)
end

-- Fraction d'un objectif (barre) : Have / Target bornee a [0, 1] ; objectif fait = 1.
function MapAtlas.objectiveFrac(o)
	if type(o) ~= "table" then
		return 0
	end
	if o.Done then
		return 1
	end
	local target = tonumber(o.Target) or 0
	if target <= 0 then
		return 0
	end
	return math.clamp((tonumber(o.Have) or 0) / target, 0, 1)
end

-- Etapes (niveaux) d'une ile pour la fiche : celles de la vue (ile active) ou reconstruites (done / locked).
function MapAtlas.nodesFor(island, map)
	if island.Active and type(map) == "table" and #map > 0 then
		return map
	end
	local out = {}
	for i = 1, MapAtlas.LEVELS do
		local state = i <= (island.Done or 0) and "done" or "locked"
		table.insert(out, { Id = i, Name = "Niveau", State = state })
	end
	return out
end

-- Fiche detaillee d'une ile. deps = { format = fn(objectif) -> texte, rewardLine = fn(reward) -> texte?,
-- nextStop = fn(map) -> texte }. Une ile verrouillee ne revele ni objectifs, ni boss, ni recompense.
function MapAtlas.sheet(island, map, deps)
	deps = type(deps) == "table" and deps or {}
	local out = {
		Id = island.Id,
		Title = string.format("%d. %s", island.Index or 0, island.Name or island.Id),
		StateText = island.StateText,
		State = island.State,
		LevelText = island.LevelText,
		BossText = "Boss : " .. tostring(island.BossName or "?"),
		BossBeaten = island.BossBeaten == true,
		Nodes = MapAtlas.nodesFor(island, map),
		Species = island.Species or {},
		Objectives = {},
		CrateCount = island.Crates or 0,
		CanGo = island.Active == true and island.State == "open",
	}
	if island.Locked then
		out.Info = island.ConditionLong or "Île verrouillée."
		out.RewardLine = "Récompenses : à découvrir en ouvrant l'île."
		return out
	end
	if island.Active and type(map) == "table" and #map > 0 then
		local current
		for _, node in ipairs(map) do
			if node.State == "current" then
				current = node
				break
			end
		end
		out.NextStop = deps.nextStop and deps.nextStop(map) or nil
		if current then
			for _, o in ipairs(current.Objectives or {}) do
				local text = deps.format and deps.format(o) or tostring(o.Kind)
				table.insert(out.Objectives, {
					Text = o.Done and (text .. " (Terminé)") or text,
					Have = tonumber(o.Have) or 0,
					Target = tonumber(o.Target) or 0,
					Frac = MapAtlas.objectiveFrac(o),
					Done = o.Done == true,
				})
			end
			out.RewardLine = deps.rewardLine and deps.rewardLine(current.Reward) or nil
		end
	end
	if island.State == "done" then
		out.Info = "Île terminée : les 5 niveaux sont validés."
	elseif not out.CanGo then
		out.Info = "Les courses partent de l'île en cours."
	end
	return out
end

return MapAtlas
