-- ModuleScript : ReplicatedStorage/LabelFocus (thème ICÔNES + ÉTIQUETTES : « un seul panneau à la fois »)
-- MODULE PUR : aucun service Roblox. Décide, pour chaque étiquette (BillboardGui) selon sa distance au joueur :
--   « full »    : l'étiquette la plus proche, si elle est à moins de NEAR studs : nom, rareté, icône, détail ;
--   « reduced » : les autres étiquettes à moins de FAR studs : nom seul, sans icône ;
--   « hidden »  : au-delà de FAR studs, ou distance invalide.
-- Une seule étiquette est en grand à la fois. Le client appelle `modes` toutes les PERIOD secondes (pas par frame).
local LabelFocus = {}

LabelFocus.NEAR = 25
LabelFocus.FAR = 60
LabelFocus.PERIOD = 0.25

-- items : liste de { id = clé quelconque, dist = distance au joueur en studs }. Retourne table id -> mode.
function LabelFocus.modes(items)
	local out = {}
	local bestId, bestDist = nil, math.huge
	for _, it in ipairs(items or {}) do
		local d = it.dist
		if type(d) == "number" and d == d and d >= 0 and d <= LabelFocus.FAR then
			if d < bestDist then
				bestId, bestDist = it.id, d
			end
		end
	end
	for _, it in ipairs(items or {}) do
		local d = it.dist
		if type(d) ~= "number" or d ~= d or d < 0 or d > LabelFocus.FAR then
			out[it.id] = "hidden"
		elseif it.id == bestId and bestDist <= LabelFocus.NEAR then
			out[it.id] = "full"
		else
			out[it.id] = "reduced"
		end
	end
	return out
end

-- Premier segment d'un texte (nom seul), pour le mode « reduced ».
function LabelFocus.firstLine(text)
	if type(text) ~= "string" then
		return ""
	end
	return (string.match(text, "^([^\n]*)") or "")
end

---------------------------------------------------------------- Refonte v3 : étiquettes 3D à taille fixe en studs, distance courte, jamais superposées
-- Toute étiquette (BillboardGui) du monde est normalisée UNE fois par le client (Client.client.lua) : taille en pixels convertie en studs (PX_PER_STUD),
-- hauteur plafonnée à MAX_H studs, distance d'affichage <= FAR, jamais AlwaysOnTop (sauf liste KEEP : balises de gameplay), texte borné.
-- Puis, toutes les PERIOD secondes, `layout` décide : la plus proche (<= NEAR) en détail, les autres en nom seul tant qu'elles ne chevauchent pas
-- à l'écran une étiquette plus proche, sinon masquées ; au plus MAX_SHOWN visibles.
LabelFocus.PX_PER_STUD = 40 -- une étiquette de 40 px de haut = 1 stud (taille d'origine atteinte vers 19 studs de la caméra)
LabelFocus.MAX_H = 2.5 -- studs : hauteur maximale d'une étiquette (référence : <= 2,5 studs)
LabelFocus.MAX_SHOWN = 6
LabelFocus.TEXT_MIN = 6 -- px : plancher des textes d'étiquette (une étiquette lointaine rapetisse avec sa taille en studs)
LabelFocus.KEEP = { CarryBeam = true, NpcBubble = true, HenAlert = true }

-- Taille (w, h) en studs d'une étiquette de pxW x pxH pixels : rapport conservé, hauteur <= MAX_H. Entrée invalide : nil.
function LabelFocus.studs(pxW, pxH)
	if type(pxW) ~= "number" or type(pxH) ~= "number" or pxW <= 0 or pxH <= 0 or pxW ~= pxW or pxH ~= pxH then
		return nil
	end
	local h = pxH / LabelFocus.PX_PER_STUD
	local w = pxW / LabelFocus.PX_PER_STUD
	if h > LabelFocus.MAX_H then
		w = w * LabelFocus.MAX_H / h
		h = LabelFocus.MAX_H
	end
	return w, h
end
-- Hauteur en studs plafonnée d'une étiquette déjà en studs (sw, sh) : rapport conservé.
function LabelFocus.capStuds(sw, sh)
	if type(sw) ~= "number" or type(sh) ~= "number" or sh <= 0 then
		return sw, sh
	end
	if sh > LabelFocus.MAX_H then
		return sw * LabelFocus.MAX_H / sh, LabelFocus.MAX_H
	end
	return sw, sh
end
-- Une dimension UDim (scale, offset) exprimée en fraction du parent de `parentPx` pixels : (scale + offset / parentPx, 0).
function LabelFocus.toScale(scale, offset, parentPx)
	local s = type(scale) == "number" and scale or 0
	local o = type(offset) == "number" and offset or 0
	if type(parentPx) ~= "number" or parentPx <= 0 then
		return s, o
	end
	return s + o / parentPx, 0
end
-- Distance d'affichage bornée (0 ou invalide = infinie chez Roblox -> FAR).
function LabelFocus.maxDistance(d)
	if type(d) ~= "number" or d ~= d or d <= 0 then
		return LabelFocus.FAR
	end
	return math.min(d, LabelFocus.FAR)
end
-- Taille de texte (px) d'une étiquette convertie : jamais plus que la taille d'origine ni que 32 px.
function LabelFocus.textMax(orig)
	if type(orig) ~= "number" or orig ~= orig or orig <= 0 then
		return 18
	end
	return math.min(32, math.floor(orig))
end

local function overlap(a, b)
	return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end
LabelFocus.overlap = overlap

-- items : { id, dist, rect = { x, y, w, h } (pixels écran, nil si hors écran), keep = vrai pour une balise jamais masquée }.
-- hideAll : une fenêtre est ouverte -> toutes masquées (sauf keep). Retourne table id -> "full" | "reduced" | "hidden".
function LabelFocus.layout(items, hideAll)
	local out, list = {}, {}
	for _, it in ipairs(items or {}) do
		local d = it.dist
		if it.keep then
			out[it.id] = "reduced"
		elseif hideAll or type(d) ~= "number" or d ~= d or d < 0 or d > LabelFocus.FAR then
			out[it.id] = "hidden"
		else
			list[#list + 1] = it
		end
	end
	table.sort(list, function(a, b)
		return a.dist < b.dist
	end)
	local placed, shown = {}, 0
	for i, it in ipairs(list) do
		local r = it.rect
		local clash = false
		if type(r) == "table" then
			for _, p in ipairs(placed) do
				if overlap(r, p) then
					clash = true
				end
			end
		end
		if clash or shown >= LabelFocus.MAX_SHOWN then
			out[it.id] = "hidden"
		else
			shown = shown + 1
			if type(r) == "table" then
				placed[#placed + 1] = r
			end
			out[it.id] = (i == 1 and it.dist <= LabelFocus.NEAR) and "full" or "reduced"
		end
	end
	return out
end

return LabelFocus
