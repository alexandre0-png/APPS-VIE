-- ModuleScript : ReplicatedStorage/Shared/Assets (utilisé côté SERVEUR seulement : jeu et hub)
-- Chargement SÛR des modèles Roblox qui servent d'apparence aux œufs. Rien ici ne touche au gameplay : en cas d'échec quel qu'il soit,
-- cloneEgg retourne nil et l'appelant garde l'apparence par défaut. Les dépendances Roblox sont injectées (Assets.new(Config, deps)) pour
-- tester tous les cas d'échec avec un chargeur factice (tests/run.luau).
--   deps.loadAsset(id) -> modèle   (réel : InsertService:LoadAsset)
--   deps.spawn(fn), deps.wait(secondes), deps.clock() -> secondes   (réels : task.spawn, task.wait, os.clock)
--   deps.warn(message)  (facultatif)   deps.store(clé, modèle)  (facultatif : range le modèle, ex. dans ServerStorage)
local Assets = {}

-- Convention des modèles Blender : chaque pièce se nomme `Nom__RRGGBB` (hexadécimal). Retourne (r, g, b) en 0-255, ou nil si le nom n'a pas de
-- suffixe valide (exactement 6 chiffres hexadécimaux après le DERNIER « __ »). Pur et testé.
function Assets.parseColorSuffix(name)
	if type(name) ~= "string" then
		return nil
	end
	-- un doublon d'import Blender (« Sapin__2E7D4F.001 ») garde la couleur de son suffixe
	local hex = name:match("__(%x%x%x%x%x%x)$") or name:match("__(%x%x%x%x%x%x)%.%d+$")
	-- pipeline DA texturé : `Nom__RRGGBB__cle` (cle = texture tuilable, voir Textures.lua) : la teinte reste celle du suffixe
	if not hex then
		hex = name:match("__(%x%x%x%x%x%x)__[%a][%w_]*$") or name:match("__(%x%x%x%x%x%x)__[%a][%w_]*%.%d+$")
	end
	if not hex then
		return nil
	end
	return tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)
end

-- Clés des modèles d'effets (même liste que VfxKit.MODELS), pour l'export vers les clients.
Assets.vfxKeys = { "cercle_runique", "ailes", "halo", "rayons", "etoile", "cristaux", "onde", "torii", "spirale", "pilier_lumiere", "etincelles", "cone_lumiere", "bouclier" }

-- Nom de base d'une pièce Blender : sans suffixe de couleur ni suffixe de doublon (« Lame__D8DCE8.001 » -> « Lame »).
function Assets.baseName(name)
	if type(name) ~= "string" then
		return ""
	end
	local n = name:gsub("%.%d+$", "")
	n = n:gsub("__%x%x%x%x%x%x__[%a][%w_]*$", "") -- `Nom__RRGGBB__cle` (pipeline texturé)
	n = n:gsub("__%x%x%x%x%x%x$", "")
	return n
end

-- Met un modèle à la hauteur cible (studs) d'après GetExtentsSize, puis REMESURE : la hauteur obtenue doit être à ±10 % de la cible (deux corrections
-- au plus). Retourne (true, hauteur) ou (false, raison) : l'appelant ne pose alors pas le modèle (repli procédural), jamais d'échelle 1 brute.
-- LOT TAILLE : `measure` facultatif = function(model) -> (x, y, z) ; Assets.worldBox pour les pets (boîte ALIGNÉE SUR LE MONDE). Sans lui : GetExtentsSize
-- (inchangé pour le décor). Cause racine des pets géants : sans PrimaryPart, GetExtentsSize s'aligne sur une pièce CHOISIE PAR ROBLOX ; une pièce de
-- maillage qui porte la rotation de l'import FBX (axe Z de Blender) fait mesurer la PROFONDEUR comme hauteur : un pet élancé (manchot, hibou,
-- poussin, lapin aux oreilles longues) était mis à 1,7 stud de profondeur, donc 3 à 7 studs de haut dans le monde, et le garde-fou mesurait dans le même repère.
function Assets.fitHeight(model, target, measure)
	local ok, res = pcall(function()
		if type(target) ~= "number" or target ~= target or target <= 0 or target > 1000 then
			error("hauteur cible invalide")
		end
		local height
		for _ = 1, 3 do
			local e
			if measure then
				local mx, my, mz = measure(model)
				e = { X = mx, Y = my, Z = mz }
			else
				e = model:GetExtentsSize()
			end
			height = e and e.Y
			if type(height) ~= "number" or height ~= height or height < 0.05 or height > 1e6 then
				error("mesure impossible")
			end
			if math.abs(height - target) <= 0.1 * target and _ > 1 then
				return height
			end
			model:ScaleTo(model:GetScale() * target / height)
		end
		if measure then
			local _, my = measure(model)
			height = my
		else
			local e = model:GetExtentsSize()
			height = e and e.Y
		end
		if type(height) ~= "number" or math.abs(height - target) > 0.1 * target then
			error("hauteur hors tolérance")
		end
		return height
	end)
	return ok, res
end

-- Lot 9 : met un modèle à l'échelle d'après la hauteur d'UNE pièce (`partName`, nom de base sans suffixe de couleur, ex. « Coque » des œufs) :
-- couronne, auréole ou ailes dépassent sans fausser la taille de l'œuf. Le rapport hauteur de la pièce / hauteur du modèle est mesuré AVANT la mise
-- à l'échelle, puis Assets.fitHeight vise target / rapport (vérifié à ±10 %). Sans cette pièce : repli sur la hauteur du modèle entier.
-- Retourne (true, hauteur du modèle) ou (false, raison).
function Assets.partRatio(model, partName)
	local ok, r = pcall(function()
		local e = model:GetExtentsSize()
		local mh = e and e.Y
		if type(mh) ~= "number" or mh ~= mh or mh <= 0 then
			return nil
		end
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") and Assets.baseName(d.Name) == partName then
				local h = d.Size.Y
				if type(h) == "number" and h == h and h > 0 and h <= mh * 1.001 then
					return h / mh
				end
			end
		end
		return nil
	end)
	return ok and r or nil
end
function Assets.fitByPart(model, partName, target)
	local r = Assets.partRatio(model, partName)
	if not r or r < 0.2 then
		return Assets.fitHeight(model, target)
	end
	return Assets.fitHeight(model, target / r)
end

---------------------------------------------------------------- Garde-fou d'échelle (audit « modèles mal dimensionnés »)
-- fitHeight ne regarde que la HAUTEUR : un modèle plat (grenouille aux pattes étalées, plan de sol oublié dans le FBX) peut avoir la bonne hauteur et
-- une emprise démesurée ; un ScaleTo ABSOLU (ScaleTo(k) au lieu de GetScale() * k) annule la mise à la taille d'un FBX livré 100 fois trop grand.
-- Ces fonctions mesurent APRÈS coup et posent un plafond absolu : on ne pose jamais un modèle absurde.
Assets.GUARD = {
	absMax = 400, -- aucune arête d'un modèle posé au-dessus de 400 studs (carte 700 x 500 ; plus grand modèle légitime : colisée 70,8)
	absurd = 1e5, -- mesure au-delà : modèle illisible
	minFactor = 0.2, -- réduction nécessaire plus forte que x 0,2 : modèle refusé (repli procédural) plutôt que réduit à une miette
	maxRatio = 200, -- fitSpan : on accepte de 1/200 à 200 fois la taille attendue (FBX en centimètres = x 100), puis on remet à l'échelle
	petSpanRatio = 3, -- pet : plus grande arête horizontale <= 3 x sa hauteur cible (serpents, ailes déployées)...
	petSpanCapK = 1.3, -- ... et <= 1,3 x le plafond de hauteur (lot taille 2, = Config.PET_CEILING.spanK : 3,4 -> 4,42 studs au plus, joueur = 5 ; avant 2 x)
	heightModeSpan = 8, -- pose par hauteur (Assets.place, Builder.setModel) : emprise <= 8 x la hauteur visée (massif de fleurs livré : 4,2)
	spanModeHeight = 4, -- pose par longueur : hauteur <= 4 x la longueur visée
}

local function finite(v)
	return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

-- Facteur (<= 1) qui ramène une boîte (sx, sy, sz) sous les plafonds lim = { maxHeight, maxSpan (plus grande arête horizontale), maxDim (plus grande
-- arête) } ; le plafond absolu GUARD.absMax s'applique toujours. 1 = rien à faire ; nil = mesure absurde (NaN, nulle, > GUARD.absurd). Pur, testé.
function Assets.clampFactor(sx, sy, sz, lim)
	local G = Assets.GUARD
	if not (finite(sx) and finite(sy) and finite(sz)) or sx < 0 or sy < 0 or sz < 0 then
		return nil
	end
	local span, dim = math.max(sx, sz), math.max(sx, sy, sz)
	if dim < 0.01 or dim > G.absurd then
		return nil
	end
	local l = type(lim) == "table" and lim or {}
	local f = math.min(1, G.absMax / dim)
	if finite(l.maxHeight) and l.maxHeight > 0 and sy > l.maxHeight then
		f = math.min(f, l.maxHeight / sy)
	end
	if finite(l.maxSpan) and l.maxSpan > 0 and span > l.maxSpan then
		f = math.min(f, l.maxSpan / span)
	end
	if finite(l.maxDim) and l.maxDim > 0 and dim > l.maxDim then
		f = math.min(f, l.maxDim / dim)
	end
	return f
end

local function extents(model)
	local ok, e = pcall(function()
		return model:GetExtentsSize()
	end)
	if not ok or e == nil then
		return nil
	end
	local ok2, x, y, z = pcall(function()
		return e.X, e.Y, e.Z
	end)
	if not ok2 then
		return nil
	end
	return x, y, z
end

-- LOT TAILLE : boîte englobante ALIGNÉE SUR LES AXES DU MONDE d'un modèle (x, y, z en studs) : GetBoundingBox suit le repère du PIVOT ; Assets.alignPivot
-- l'a remis sur les axes du monde (PrimaryPart retiré). Sans GetBoundingBox (faux modèles des tests) : GetExtentsSize. nil si illisible.
function Assets.worldBox(model)
	local ok, x, y, z = pcall(function()
		if model.GetBoundingBox then
			local _, size = model:GetBoundingBox()
			return size.X, size.Y, size.Z
		end
		local e = model:GetExtentsSize()
		return e.X, e.Y, e.Z
	end)
	if not ok then
		return nil
	end
	return x, y, z
end

-- LOT TAILLE : retire le PrimaryPart et pose le pivot au centre de la boîte, ALIGNÉ SUR LES AXES DU MONDE (rotation de l'import ignorée) : toutes les mesures
-- suivantes (worldBox, fitHeight, clampModel) donnent la vraie hauteur à l'écran. Retourne true si fait. Ne lève jamais d'erreur.
function Assets.alignPivot(model)
	return (pcall(function()
		model.PrimaryPart = nil
		local box = model:GetBoundingBox()
		model.WorldPivot = CFrame.new(box.Position)
	end))
end

-- Applique le garde-fou à un modèle déjà mis à l'échelle : mesure (GetExtentsSize, ou `measure` : Assets.worldBox pour les pets), réduit RELATIVEMENT
-- (GetScale() * f) si un plafond est dépassé, REMESURE et vérifie (à 2 % près). Réduction plus forte que lim.minFactor (défaut GUARD.minFactor) ou mesure
-- absurde : refus, le modèle n'est pas touché et l'appelant le détruit (repli procédural). Retourne (true, facteur appliqué) ou (false, raison).
-- Ne lève jamais d'erreur.
function Assets.clampModel(model, lim, measure)
	local measureFn = measure or extents
	local x, y, z = measureFn(model)
	local f = Assets.clampFactor(x, y, z, lim)
	if f == nil then
		return false, "mesure absurde"
	end
	if f >= 0.999 then
		return true, 1
	end
	local minF = (type(lim) == "table" and finite(lim.minFactor)) and lim.minFactor or Assets.GUARD.minFactor
	if f < minF then
		return false, ("dimensions absurdes (%.1f x %.1f x %.1f studs)"):format(x, y, z)
	end
	local okS = pcall(function()
		model:ScaleTo(model:GetScale() * f)
	end)
	if not okS then
		return false, "mise à l'échelle impossible"
	end
	local x2, y2, z2 = measureFn(model)
	local f2 = Assets.clampFactor(x2, y2, z2, lim)
	if f2 == nil or f2 < 0.98 then
		return false, "plafond non respecté après réduction"
	end
	return true, f
end

-- Plafonds d'un pet de hauteur cible h (studs) et de plafond cap (espèce, rareté, contexte) : hauteur <= max(cap, h) (lot taille : plus de marge de 10 %,
-- le plafond est ABSOLU) ; emprise (largeur / profondeur) <= min(3 h, 1,3 cap) (lot taille 2 : grenouille, tortue, éléphant). Pur, testé.
function Assets.petLimits(h, cap)
	local G = Assets.GUARD
	local hh = (finite(h) and h > 0) and h or 2
	local cc = (finite(cap) and cap > 0) and cap or hh
	return { maxHeight = math.max(cc, hh), maxSpan = math.min(hh * G.petSpanRatio, math.max(cc, hh) * G.petSpanCapK) }
end

-- Plafonds d'une pose de décor : par hauteur (height) ou par longueur (length = plus grande arête horizontale). Pur, testé.
function Assets.placeLimits(height, length)
	local G = Assets.GUARD
	if finite(length) and length > 0 then
		return { maxSpan = length * 1.1, maxHeight = length * G.spanModeHeight }
	end
	if finite(height) and height > 0 then
		return { maxHeight = height * 1.1, maxSpan = height * G.heightModeSpan }
	end
	return {}
end

-- Facteur RELATIF qui amène une mesure `measured` à `target`, ou nil si l'écart dépasse maxRatio (défaut GUARD.maxRatio) ou si la mesure est absurde.
-- Dans la tolérance tol (défaut 0, fraction de target) : 1 (le rendu livré n'est pas touché). Pur, testé.
function Assets.fitFactor(measured, target, tol, maxRatio)
	if not (finite(measured) and finite(target)) or measured < 0.01 or target <= 0 then
		return nil
	end
	local t = (finite(tol) and tol > 0) and tol or 0
	if math.abs(measured - target) <= t * target then
		return 1
	end
	local r = (finite(maxRatio) and maxRatio > 1) and maxRatio or Assets.GUARD.maxRatio
	if measured > target * r or measured < target / r then
		return nil
	end
	return target / measured
end

-- Lot « modèles texturés » : une pièce listée dans metalParts n'est en Metal que si (1) sa clé de texture, s'il y en a une, est « metal » et (2) pour les noms
-- ambigus (needGrey, ex. « Tige » : tige métallique OU tige de fleur), sa teinte est grise (écart max-min des composantes <= 40). Pur, testé.
function Assets.metalAllowed(name, base, needGrey)
	if type(name) ~= "string" then
		return false
	end
	local key = name:gsub("%.%d+$", ""):match("__%x%x%x%x%x%x__([%a][%w_]*)$")
	if key and key ~= "metal" then
		return false
	end
	if type(needGrey) == "table" and needGrey[base] then
		local r, g, b = Assets.parseColorSuffix(name)
		if r and math.max(r, g, b) - math.min(r, g, b) > 40 then
			return false
		end
	end
	return true
end

-- Lot modèles texturés : une coque d'œuf nommée avec une clé de texture (`Coquille__FFFFFF__oeuf_rN`) garde sa texture : pas de verre forcé
-- (Ultra Rare, Divin). Pur, testé.
function Assets.eggGlassAllowed(name)
	if type(name) ~= "string" then
		return false
	end
	return (name:gsub("%.%d+$", "")):match("__%x%x%x%x%x%x__[%a][%w_]*$") == nil
end

---------------------------------------------------------------- VAGUE 1 (monde) : colliders invisibles des modèles Blender
-- Assets.place coupe la collision de TOUTES les pièces d'un modèle Blender (arbres, rochers, cabanes, maisons...) : on les traversait. Au lieu de
-- rendre le maillage solide (coûteux, imprévisible), on pose UNE Part simple et invisible par objet : cylindre au tronc pour un arbre, boîte pour
-- un rocher, une cabane, un puits, un étal. Plafond par catégorie (Assets.COLLIDER_MAX) : au-delà, l'objet reste traversable (journalisé).
Assets.COLLIDER_MAX = 50
Assets.TRUNK = 1.4 -- diamètre du collider de tronc (studs)
-- Catégorie de collider d'une clé de pose (Builder.dressWorld) ou d'une famille Decor ; nil = aucun (buissons, fleurs, clôtures, bancs, panneaux...).
Assets.COLLIDER_KIND = {
	tree = "tree", fir = "tree", tree_wide = "tree", tree_autumn = "tree", tree_fork = "tree", tree_pine_tier = "tree", tree_dead = "tree",
	rock = "rock", boulder_cluster = "rock", hut = "hut", well_small = "box", well_roofed = "box", stall_a = "box", stall_b = "box",
	-- lot « modèles texturés » : rochers, bancs et caisses texturés (boîtes simples) ; bosquets : un cylindre PAR TRONC (Assets.trunkSpots)
	rock_cluster_a = "rock", rock_small = "rock", bench_park = "box", crate_stack = "box", barrel_pair = "box", hay_bale = "box",
	grove_mixed = "grove", grove_pine = "grove", grove_sakura = "grove", clearing = "grove", forest_border = "grove",
}
Assets.COLLIDER_MAX_KIND = { grove = 90 } -- plafond propre aux troncs des bosquets (plusieurs arbres par modèle)
-- Troncs d'un modèle posé : parts = { { name, x, y, z, sx, sy, sz } } (positions monde). Les pièces `Tronc` / `Souche` proches (<= 1,6 stud en XZ) sont
-- un même arbre (segments). Retourne { { x, z, d, h } } : diamètre borné [0,8 ; 2,2], hauteur = haut du tronc au-dessus du sol `gy`, bornée [1 ; 6].
-- Pur, testé : le joueur passe entre les arbres, jamais dans un tronc.
Assets.TRUNK_NAMES = { Tronc = true, Souche = true }
function Assets.trunkSpots(parts, gy)
	local spots = {}
	gy = type(gy) == "number" and gy or 0
	for _, p in ipairs(parts or {}) do
		if type(p) == "table" and Assets.TRUNK_NAMES[Assets.baseName(p.name)] and type(p.x) == "number" and type(p.z) == "number" and type(p.y) == "number"
			and type(p.sx) == "number" and type(p.sy) == "number" and type(p.sz) == "number" then
			local top = p.y + p.sy / 2
			local d = math.min(p.sx, p.sz)
			local merged = false
			for _, s in ipairs(spots) do
				if not merged and math.sqrt((s.x - p.x) ^ 2 + (s.z - p.z) ^ 2) <= 1.6 then
					s.top = math.max(s.top, top)
					if p.y < s.lowY then -- le segment le plus bas donne la position et le diamètre du pied
						s.x, s.z, s.d, s.lowY = p.x, p.z, d, p.y
					end
					merged = true
				end
			end
			if not merged then
				spots[#spots + 1] = { x = p.x, z = p.z, d = d, top = top, lowY = p.y }
			end
		end
	end
	local out = {}
	for _, s in ipairs(spots) do
		out[#out + 1] = { x = s.x, z = s.z, d = math.min(2.2, math.max(0.8, s.d)), h = math.min(6, math.max(1, s.top - gy)) }
	end
	return out
end
-- Forme du collider d'après la boîte englobante MESURÉE du modèle posé (sx, sy, sz). Retourne nil ou { shape = "cyl" | "box", sx, sy, sz, y }
-- (y = hauteur du centre au-dessus du sol). Pur, testé : un rocher de moins de 2 studs reste franchissable (on l'enjambe).
function Assets.colliderSpec(kind, sx, sy, sz)
	if type(sx) ~= "number" or type(sy) ~= "number" or type(sz) ~= "number" or sx ~= sx or sy ~= sy or sz ~= sz or sx <= 0 or sy <= 0 or sz <= 0 then
		return nil
	end
	if kind == "tree" then
		local h = math.min(6, sy * 0.6)
		return { shape = "cyl", sx = Assets.TRUNK, sy = h, sz = Assets.TRUNK, y = h / 2 }
	elseif kind == "rock" then
		if sy < 2 then
			return nil
		end
		local h = math.min(sy, 6)
		return { shape = "box", sx = sx * 0.8, sy = h, sz = sz * 0.8, y = h / 2 }
	elseif kind == "hut" or kind == "box" then
		local h = math.min(sy, 9)
		return { shape = "box", sx = sx * 0.85, sy = h, sz = sz * 0.85, y = h / 2 }
	end
	return nil
end
-- Pose le collider d'un modèle déjà posé (bas de la boîte au sol `gy`, centre x, z, rotation rotDeg) dans `parent`. counts[catégorie] compte les
-- colliders posés ; reserved[catégorie] (facultatif) = colliders déjà posés ailleurs (plafond COLLIDER_MAX pour l'ensemble). Retourne la Part
-- ou nil. Ne lève jamais d'erreur.
function Assets.addCollider(key, model, x, z, gy, rotDeg, parent, counts, reserved)
	local kind = Assets.COLLIDER_KIND[key]
	if not kind or not parent then
		return nil
	end
	counts = counts or {}
	local cap = Assets.COLLIDER_MAX_KIND[kind] or Assets.COLLIDER_MAX
	if (counts[kind] or 0) + (type(reserved) == "table" and reserved[kind] or 0) >= cap then
		return nil
	end
	local made = nil
	if kind == "grove" then -- un cylindre invisible par tronc (pièces `Tronc` / `Souche` du modèle posé), dans la limite du plafond
		pcall(function()
			local list = {}
			for _, d in ipairs(model:GetDescendants()) do
				if d:IsA("BasePart") and Assets.TRUNK_NAMES[Assets.baseName(d.Name)] then
					list[#list + 1] = { name = d.Name, x = d.Position.X, y = d.Position.Y, z = d.Position.Z, sx = d.Size.X, sy = d.Size.Y, sz = d.Size.Z }
				end
			end
			for _, t in ipairs(Assets.trunkSpots(list, gy)) do
				if (counts[kind] or 0) + (type(reserved) == "table" and reserved[kind] or 0) < cap then
					local p = Instance.new("Part")
					p.Name = "Collider_trunk"
					p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow, p.Transparency = true, true, false, false, false, 1
					p.Shape = Enum.PartType.Cylinder
					p.Size = Vector3.new(t.h, t.d, t.d)
					p.CFrame = CFrame.new(t.x, (gy or 0) + t.h / 2, t.z) * CFrame.Angles(0, 0, math.pi / 2)
					p.Parent = parent
					counts[kind] = (counts[kind] or 0) + 1
					made = made or p
				end
			end
		end)
		return made
	end
	pcall(function()
		local _, size = model:GetBoundingBox()
		local spec = Assets.colliderSpec(kind, size.X, size.Y, size.Z)
		if not spec then
			return
		end
		local p = Instance.new("Part")
		p.Name = "Collider_" .. kind
		p.Anchored = true
		p.CanCollide = true
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Transparency = 1
		local base = CFrame.new(x, (gy or 0) + spec.y, z) * CFrame.Angles(0, math.rad(rotDeg or 0), 0)
		if spec.shape == "cyl" then
			p.Shape = Enum.PartType.Cylinder
			p.Size = Vector3.new(spec.sy, spec.sx, spec.sz) -- axe du cylindre = X, couché puis redressé
			p.CFrame = base * CFrame.Angles(0, 0, math.pi / 2)
		else
			p.Size = Vector3.new(spec.sx, spec.sy, spec.sz)
			p.CFrame = base
		end
		p.Parent = parent
		counts[kind] = (counts[kind] or 0) + 1
		made = p
	end)
	return made
end

-- VAGUE 1 : face d'une texture « de dessus » selon la forme : un cylindre couché puis redressé (lacs, fontaine, coudes de rivière) a sa face plate
-- du dessus en Right (axe X vers le haut) ; « Top » d'un cylindre est sa surface courbe (texture invisible ou mal projetée). Pur, testé.
function Assets.textureFace(isCylinder, face)
	if isCylinder and face == "Top" then
		return "Right"
	end
	return face
end

---------------------------------------------------------------- VAGUE 1 (monde) : pets Blender (mutations, pivot)
-- Pièces jamais teintées par une mutation (traits du visage, sabots, dents...) : nom de base sans suffixe de couleur (Assets.baseName).
Assets.MUT_KEEP = { Yeux = true, Oeil = true, Oeils = true, Nez = true, Bec = true, Dents = true, Sabots = true, Langue = true, Pupilles = true, Bouche = true, Griffes = true }
Assets.DARK = 0.3 -- luminance (0..1) sous laquelle une pièce est un accent sombre (tête noire du mouton, pattes) : elle garde sa couleur
function Assets.luminance(c)
	if type(c) ~= "table" and type(c) ~= "userdata" then
		return 1
	end
	local ok, l = pcall(function()
		return 0.2126 * c.R + 0.7152 * c.G + 0.0722 * c.B
	end)
	if ok and type(l) == "number" and l == l then
		return l
	end
	return 1
end
-- Pièces d'un pet Blender que la mutation teinte. parts = { { name, color }, ... } (nom brut, couleur Color3). Règle : ni les traits du visage
-- (MUT_KEEP) ni les accents sombres (luminance < DARK) ; si cela ne laisse rien (pet entièrement sombre), toutes les pièces hors MUT_KEEP.
-- Retourne un tableau d'indices. Pur, testé.
function Assets.mutationTargets(parts)
	local out, any = {}, {}
	for i, p in ipairs(parts or {}) do
		local base = Assets.baseName(p.name)
		if not Assets.MUT_KEEP[base] then
			any[#any + 1] = i
			if Assets.luminance(p.color) >= Assets.DARK then
				out[#out + 1] = i
			end
		end
	end
	if #out == 0 then
		return any
	end
	return out
end
-- Pièce principale d'un pet Blender (porte l'étiquette et le pivot) : la plus volumineuse hors MUT_KEEP. parts = { { name, volume } }. Retourne
-- l'indice (ou nil si vide).
function Assets.primaryIndex(parts)
	local best, bv = nil, -1
	for i, p in ipairs(parts or {}) do
		local v = type(p.volume) == "number" and p.volume or 0
		if not Assets.MUT_KEEP[Assets.baseName(p.name)] and v > bv then
			best, bv = i, v
		end
	end
	if not best and parts and #parts > 0 then
		best = 1
	end
	return best
end
-- Rotation de correction d'une espèce (Config.petOrient[i] = { yaw, pitch, roll } en degrés : direction du MUSEAU du modèle livré par rapport à
-- -Z). Retourne (pitch, yaw, roll) en radians à appliquer au repère du pivot, 0, 0, 0 par défaut (modèle livré face -Z, debout).
function Assets.petOrientation(orientTable, idx)
	local o = type(orientTable) == "table" and orientTable[idx] or nil
	if type(o) ~= "table" then
		return 0, 0, 0
	end
	local function deg(v)
		return (type(v) == "number" and v == v) and math.rad(v) or 0
	end
	return deg(o.pitch), deg(o.yaw), deg(o.roll)
end

function Assets.new(Config, deps)
	local A = { templates = {}, status = {}, failedIds = {}, requested = {}, placeFailures = {} } -- status[clé] = { ok, reason | parts, removed } ; failedIds[id] = raison
	local warned = {} -- un seul avertissement par ID
	local byId = {} -- identifiant -> { model, status } des modèles déjà chargés
	local cfg = Config.Assets

	local function warn(msg, id)
		if id ~= nil then
			A.failedIds[id] = msg
			if warned[id] then
				return
			end
			warned[id] = true
		end
		if deps.warn then
			deps.warn("[Assets] " .. msg)
		end
	end

	-- Exécute fn avec un délai maximum (le chargeur réel peut ne jamais répondre). Retourne (ok, résultat | message).
	-- Si le résultat arrive après le délai, le modèle est détruit et ignoré.
	local function withTimeout(fn, seconds)
		local state = { done = false, abandoned = false }
		deps.spawn(function()
			local ok, res = pcall(fn)
			state.done, state.ok, state.res = true, ok, res
			if state.abandoned and ok and res ~= nil then
				pcall(function()
					res:Destroy()
				end)
			end
		end)
		local t0 = deps.clock()
		while not state.done and deps.clock() - t0 < seconds do
			deps.wait(0.1)
		end
		if not state.done then
			state.abandoned = true
			return false, "délai dépassé (" .. seconds .. " s)"
		end
		return state.ok, state.res
	end

	local function descendants(model)
		local ok, list = pcall(function()
			return model:GetDescendants()
		end)
		if ok and type(list) == "table" then
			return list
		end
		return nil
	end

	-- Retire tout ce qui est interdit, plafonne les particules, vérifie qu'il reste de la géométrie.
	-- Retourne (true, { parts, removed }) ou (false, raison). Ne lève jamais d'erreur.
	function A.sanitize(model, maxParts)
		maxParts = maxParts or cfg.maxParts
		if model == nil then
			return false, "modèle absent"
		end
		local list = descendants(model)
		if not list then
			return false, "modèle illisible ou corrompu"
		end
		local blocked = {}
		for _, d in ipairs(list) do
			local ok, className = pcall(function()
				return d.ClassName
			end)
			if not ok or type(className) ~= "string" then
				return false, "instance corrompue"
			end
			if Config.isBlockedClass(className) then
				blocked[#blocked + 1] = d
			end
		end
		for _, d in ipairs(blocked) do
			pcall(function()
				d:Destroy()
			end)
		end
		local after = descendants(model)
		if not after then
			return false, "modèle illisible après nettoyage"
		end
		local parts = 0
		for _, d in ipairs(after) do
			local okPart, isPart = pcall(function()
				return d:IsA("BasePart")
			end)
			if okPart and isPart then
				parts = parts + 1
			else
				local okEmitter, isEmitter = pcall(function()
					return d.ClassName == "ParticleEmitter"
				end)
				if okEmitter and isEmitter then
					pcall(function()
						if d.Rate > cfg.maxParticleRate then
							d.Rate = cfg.maxParticleRate
						end
					end)
				end
			end
		end
		if parts == 0 then
			return false, "modèle vide (aucune part)"
		end
		if parts > maxParts then
			return false, "modèle trop lourd (" .. parts .. " parts, maximum " .. maxParts .. ")"
		end
		return true, { parts = parts, removed = #blocked }
	end

	-- Applique la couleur lue dans le suffixe `__RRGGBB` du nom de chaque pièce (les couleurs du FBX ne sont jamais utilisées) ; sans suffixe, rien
	-- ne change. CastShadow = false pour les petits détails (arête la plus longue sous cfg.smallDetail studs). Retourne le nombre de pièces colorées.
	function A.colorize(model, keepMaterial)
		local make = deps.color or (Color3 and Color3.fromRGB)
		if not make then
			return 0
		end
		local list = descendants(model)
		if not list then
			return 0
		end
		local count = 0
		local MAT = deps.material or (Enum and Enum.Material)
		for _, d in ipairs(list) do
			local okName, name = pcall(function()
				return d.Name
			end)
			if MAT and not keepMaterial then
				-- matières : Metal et Neon seulement pour les pièces explicitement métalliques ou lumineuses (Metal sans reflets rend noir),
				-- tout le reste en plastique lisse, jamais de reflets
				pcall(function()
					if d:IsA("BasePart") then
						local base = Assets.baseName(okName and name or "")
						local metals, neons = cfg.metalParts or {}, cfg.neonParts or {}
						local isMetal = metals[base] and Assets.metalAllowed(okName and name or "", base, cfg.metalNeedsGrey)
						if isMetal then
							d.Material = MAT.Metal
						elseif neons[base] then
							d.Material = MAT.Neon
						elseif d.Material ~= MAT.Plastic and d.Material ~= MAT.SmoothPlastic then
							d.Material = MAT.SmoothPlastic
						end
						d.Reflectance = 0
					end
				end)
			end
			local r, g, b = Assets.parseColorSuffix(okName and name or nil)
			if r then
				local isPart = false
				pcall(function()
					isPart = d:IsA("BasePart")
				end)
				if isPart then
					pcall(function()
						d.Color = make(r, g, b)
						count = count + 1
						pcall(function()
							if d.ClassName == "MeshPart" then
								d.TextureID = "" -- une texture importée teinterait la couleur (rendu sombre)
							end
							for _, c in ipairs(d:GetChildren()) do
								if c.ClassName == "SurfaceAppearance" then
									c:Destroy()
								end
							end
						end)
						local s = d.Size
						if s and math.max(s.X, s.Y, s.Z) < (cfg.smallDetail or 0.6) then
							d.CastShadow = false
						end
					end)
				end
			end
		end
		return count
	end

	-- Charge, nettoie et range un modèle. Retourne true si un modèle utilisable est disponible. Ne lève jamais d'erreur.
	function A.loadOne(key, id, maxParts)
		A.requested[key] = id
		-- un identifiant déjà chargé (même modèle sous une autre clé) est réutilisé : un seul LoadAsset par modèle
		if byId[id] then
			A.templates[key] = byId[id].model
			A.status[key] = byId[id].status
			return true
		end
		A.startedAt = A.startedAt or deps.clock()
		local t1 = deps.clock()
		local attempts = 1
		local ok, model = withTimeout(function()
			return deps.loadAsset(id)
		end, cfg.timeout)
		-- un seul nouvel essai (chargement refusé ou trop lent), tant que le plafond global de relance n'est pas atteint : un échec ne bloque jamais la suite
		if not ok and deps.clock() - A.startedAt < (cfg.retryUntil or 25) then
			deps.wait(0.4)
			attempts = 2
			ok, model = withTimeout(function()
				return deps.loadAsset(id)
			end, cfg.timeout)
		end
		if not ok then
			A.status[key] = { ok = false, reason = tostring(model), id = id, attempts = attempts, seconds = deps.clock() - t1 }
			warn("« " .. key .. " » (" .. tostring(id) .. ") : " .. tostring(model) .. " : apparence construite par le code conservée.", id)
			return false
		end
		local sOk, valid, info = pcall(A.sanitize, model, maxParts)
		if not sOk then
			valid, info = false, tostring(valid)
		end
		if not valid then
			A.status[key] = { ok = false, reason = tostring(info), id = id }
			pcall(function()
				if model ~= nil then
					model:Destroy()
				end
			end)
			warn("« " .. key .. " » (" .. tostring(id) .. ") : " .. tostring(info) .. " : apparence construite par le code conservée.", id)
			return false
		end
		local colored = 0
		local cOk, cn = pcall(A.colorize, model, key:sub(1, 2) == "v:" or key:sub(1, 6) == "m:vfx.") -- les effets gardent leur matière Neon
		if cOk then
			colored = cn
		end
		if deps.decorate then -- lot « modèles texturés » : textures des pièces `Nom__RRGGBB__cle` posées UNE fois sur le modèle source (Textures.applyModel)
			pcall(deps.decorate, key, model)
		end
		A.templates[key] = model
		A.status[key] = { ok = true, parts = info.parts, removed = info.removed, colored = colored, id = id, attempts = attempts, seconds = deps.clock() - t1 }
		byId[id] = { model = model, status = A.status[key] }
		if deps.store then
			pcall(deps.store, key, model)
		end
		return true
	end

	-- Charge une liste { {key, id, cap} } par LOTS PARALLÈLES (cfg.batchSize, 8 par défaut) : chaque modèle a son délai et son nouvel essai, un échec ou un modèle
	-- lent ne retarde jamais que son lot et n'empêche JAMAIS de lancer les suivants. Les identifiants en double sont chargés une seule fois.
	-- Retourne le nombre de modèles utilisables. Ne lève jamais d'erreur.
	function A.loadMany(entries)
		local first, dups, seen = {}, {}, {}
		for _, e in ipairs(entries) do
			A.requested[e.key] = e.id
			if byId[e.id] or seen[e.id] then
				dups[#dups + 1] = e
			else
				seen[e.id] = true
				first[#first + 1] = e
			end
		end
		local size = cfg.batchSize or 8
		local i = 1
		while i <= #first do
			local running = 0
			for j = i, math.min(i + size - 1, #first) do
				local e = first[j]
				running = running + 1
				deps.spawn(function()
					pcall(A.loadOne, e.key, e.id, e.cap)
					running = running - 1
				end)
			end
			while running > 0 do
				deps.wait(0.05)
			end
			i = i + size
		end
		for _, e in ipairs(dups) do
			pcall(A.loadOne, e.key, e.id, e.cap)
		end
		local loaded = 0
		for _, e in ipairs(entries) do
			if A.status[e.key] and A.status[e.key].ok then
				loaded = loaded + 1
			end
		end
		return loaded
	end

	-- Catégorie d'une clé de statut (pour le rapport) : arbres, chemins, protections d'œufs, base, village, pets, œufs, gardiens, décor...
	local CATEGORY = { trees = "arbres", paths = "chemins", eggguard = "protections d'œufs", base = "base", scenery = "village", guards = "gardiens", traps = "pièges", castle = "château", ground = "sol", deco = "décor", terrain = "relief", vfx = "effets", props = "accessoires", decor = "décor de carte", hub = "kiosque", mobs = "mobs de combat", fx = "effets d'éclosion", npc = "PNJ" }
	function A.categoryOf(key)
		local grp = key:match("^m:(%a+)%.")
		if grp then
			return CATEGORY[grp] or grp
		end
		local prefix = key:match("^(%a+):")
		if prefix == "p" then
			return "pets"
		elseif prefix == "pv" then
			return "pets v2"
		elseif prefix == "r" then
			return "œufs"
		elseif prefix == "d" then
			return "décor catalogue"
		elseif prefix == "x" then
			return "accessoires"
		elseif prefix == "t" then
			return "textures"
		end
		return "œufs"
	end

	-- Rapport par catégorie : { {cat, requested, loaded, fallback, failures = { {key, id, reason} }} } trié par nom ; les statuts sans demande (ID invalide) comptent.
	function A.report()
		local cats, order = {}, {}
		local function bucket(c)
			if not cats[c] then
				cats[c] = { cat = c, requested = 0, loaded = 0, fallback = 0, failures = {} }
				order[#order + 1] = c
			end
			return cats[c]
		end
		local keys, seenKey = {}, {}
		for k in pairs(A.requested) do
			keys[#keys + 1] = k
			seenKey[k] = true
		end
		for k in pairs(A.status) do
			if not seenKey[k] then
				keys[#keys + 1] = k
			end
		end
		table.sort(keys)
		for _, k in ipairs(keys) do
			local b = bucket(A.categoryOf(k))
			local st = A.status[k]
			b.requested = b.requested + 1
			if st and st.ok then
				b.loaded = b.loaded + 1
			else
				b.fallback = b.fallback + 1
				b.failures[#b.failures + 1] = { key = k, id = A.requested[k] or (st and st.id), reason = st and st.reason or "pas encore chargé" }
			end
		end
		table.sort(order)
		local out = {}
		for _, c in ipairs(order) do
			out[#out + 1] = cats[c]
		end
		return out
	end

	-- Lignes de texte du rapport (une par catégorie, puis une par échec) + totaux { loaded, requested }.
	function A.reportLines()
		local lines, loaded, requested = {}, 0, 0
		local rep = A.report()
		for _, b in ipairs(rep) do
			loaded, requested = loaded + b.loaded, requested + b.requested
			lines[#lines + 1] = ("[Assets] %s : %d/%d chargés, %d en repli"):format(b.cat, b.loaded, b.requested, b.fallback)
		end
		for _, b in ipairs(rep) do
			for _, f in ipairs(b.failures) do
				lines[#lines + 1] = ("[Assets]   ÉCHEC %s (ID %s) : %s"):format(tostring(f.key), tostring(f.id), tostring(f.reason))
			end
		end
		local shown = {}
		for _, f in ipairs(A.placeFailures) do
			if not shown[f] and #shown < 20 then -- un message distinct à la fois, 20 au plus
				shown[f] = true
				shown[#shown + 1] = f
				lines[#lines + 1] = "[Assets]   POSE REFUSÉE " .. f
			end
		end
		return lines, loaded, requested
	end

	-- Charge tous les modèles d'œufs (un par clé). onReady() est appelé une fois si au moins un modèle est utilisable.
	-- Retourne le nombre de modèles chargés. Ne lève jamais d'erreur ; ne fait rien si Config.Assets.Enabled est faux.
	function A.loadAll(onReady)
		if cfg.Enabled ~= true then
			return 0
		end
		local keys = {}
		for key in pairs(cfg.eggs) do
			keys[#keys + 1] = key
		end
		table.sort(keys)
		local entries = {}
		if type(cfg.eggsByRarity) == "table" then -- modèles Blender par rareté (1..6 et « secret ») : prioritaires sur les modèles du catalogue, chargés en premier
			local rk = {}
			for rarity in pairs(cfg.eggsByRarity) do
				rk[#rk + 1] = rarity
			end
			table.sort(rk, function(a, b)
				return tostring(a) < tostring(b)
			end)
			for _, rarity in ipairs(rk) do
				local id = cfg.eggsByRarity[rarity]
				if type(id) == "number" and id > 0 and id % 1 == 0 then
					entries[#entries + 1] = { key = "r:" .. tostring(rarity), id = id, cap = cfg.eggsMaxParts }
				else
					A.status["r:" .. tostring(rarity)] = { ok = false, reason = "ID invalide" }
				end
			end
		end
		for _, key in ipairs(keys) do
			local id = cfg.eggs[key]
			if type(id) == "number" and id > 0 and id % 1 == 0 then
				entries[#entries + 1] = { key = key, id = id, cap = cfg.eggsMaxParts } -- lot 9 : plafond propre des œufs (40)
			else
				A.status[key] = { ok = false, reason = "ID invalide" }
			end
		end
		local loaded = A.loadMany(entries)
		if loaded > 0 and onReady then
			pcall(onReady)
		end
		return loaded
	end

	-- Charge les modèles de décor du hub (Config.Assets.decor : clé -> ID), plafond de Parts plus large que pour les œufs.
	-- Clés rangées sous « d:<clé> ». Retourne le nombre de modèles chargés. Ne lève jamais d'erreur.
	function A.loadDecor()
		if cfg.Enabled ~= true or type(cfg.decor) ~= "table" or cfg.decorHubEnabled == false then
			return 0 -- decorHubEnabled = false : modèles catalogue tiers non chargés (Studio : « User is not authorized to access Asset »), décor construit par le code
		end
		local keys = {}
		for key in pairs(cfg.decor) do
			keys[#keys + 1] = key
		end
		table.sort(keys)
		local entries = {}
		for _, key in ipairs(keys) do
			local id = cfg.decor[key]
			if type(id) == "number" and id > 0 and id % 1 == 0 then
				entries[#entries + 1] = { key = "d:" .. key, id = id, cap = cfg.decorMaxParts or cfg.maxParts }
			else
				A.status["d:" .. key] = { ok = false, reason = "ID invalide" }
			end
		end
		return A.loadMany(entries)
	end

	-- Charge les modèles Blender des pets (Config.Assets.pets : index d'espèce -> ID). Clés « p:<index> ». Retourne le nombre de modèles chargés.
	function A.loadPets()
		if cfg.Enabled ~= true or type(cfg.pets) ~= "table" then
			return 0
		end
		local loaded = 0
		local idxs = {}
		for idx in pairs(cfg.pets) do
			idxs[#idxs + 1] = idx
		end
		-- Lot 11 : les 60 nouvelles espèces (cfg.petsNew, plafond de Parts propre cfg.petsMaxPartsNew) ; cfg.pets garde la priorité sur un même indice.
		local newIds = type(cfg.petsNew) == "table" and cfg.petsNew or {}
		for idx in pairs(newIds) do
			if cfg.pets[idx] == nil then
				idxs[#idxs + 1] = idx
			end
		end
		table.sort(idxs, function(a, b)
			return tostring(a) < tostring(b)
		end)
		-- BESTIAIRE V2 (drapeau cfg.petsV2Enabled) : modèles v2 d'abord (clés « pv:<indice> », plafond cfg.petsV2MaxParts) ; une espèce dont le v2 est
		-- chargé ne recharge pas son ancien modèle. Un v2 absent ou en échec : l'ancien modèle (ci-dessous) puis le repli procédural.
		local v2ok = {}
		if A.petsV2On() then
			local v2idx = {}
			for idx in pairs(cfg.petsV2) do
				v2idx[#v2idx + 1] = idx
			end
			table.sort(v2idx, function(a, b)
				return tostring(a) < tostring(b)
			end)
			local v2entries = {}
			for _, idx in ipairs(v2idx) do
				local id = cfg.petsV2[idx]
				if type(idx) == "number" and Config.PETS[idx] and type(id) == "number" and id > 0 and id % 1 == 0 then
					v2entries[#v2entries + 1] = { key = "pv:" .. idx, id = id, cap = cfg.petsV2MaxParts or cfg.petsMaxPartsNew or cfg.maxParts }
				else
					A.status["pv:" .. tostring(idx)] = { ok = false, reason = "entrée invalide" }
				end
			end
			loaded = A.loadMany(v2entries)
			for _, e in ipairs(v2entries) do
				if A.status[e.key] and A.status[e.key].ok then
					v2ok[e.key:sub(4)] = true
				end
			end
		end
		local entries = {}
		for _, idx in ipairs(idxs) do
			local isNew = cfg.pets[idx] == nil
			local id = cfg.pets[idx] or newIds[idx]
			if v2ok[tostring(idx)] then
				-- modèle v2 chargé : l'ancien n'est pas demandé (un seul modèle par espèce)
			elseif type(idx) == "number" and Config.PETS[idx] and type(id) == "number" and id > 0 and id % 1 == 0 then
				entries[#entries + 1] = { key = "p:" .. idx, id = id, cap = isNew and (cfg.petsMaxPartsNew or cfg.petsMaxParts or cfg.maxParts) or (cfg.petsMaxParts or cfg.maxParts) }
			else
				A.status["p:" .. tostring(idx)] = { ok = false, reason = "entrée invalide" }
			end
		end
		loaded = loaded + A.loadMany(entries)
		return loaded
	end

	-- Bestiaire v2 actif (drapeau Config.Assets.petsV2Enabled et table petsV2).
	function A.petsV2On()
		return cfg.petsV2Enabled == true and type(cfg.petsV2) == "table"
	end

	-- Copie du modèle du pet d'espèce `petIdx`, ou nil (repli : pet procédural). Bestiaire v2 actif : le modèle v2 s'il est chargé, sinon l'ancien.
	-- Attribut ModelV2 = true sur une copie v2 (diagnostic, tests).
	function A.clonePet(petIdx)
		if cfg.Enabled ~= true then
			return nil
		end
		local template = A.petsV2On() and A.templates["pv:" .. tostring(petIdx)] or nil
		local v2 = template ~= nil
		template = template or A.templates["p:" .. tostring(petIdx)]
		if not template then
			return nil
		end
		local ok, clone = pcall(function()
			return template:Clone()
		end)
		if ok and clone ~= nil then
			if v2 then
				pcall(function()
					clone:SetAttribute("ModelV2", true)
				end)
			end
			return clone
		end
		return nil
	end

	-- Copie du modèle de décor `key`, ou nil (coupé, échoué, pas encore chargé).
	function A.cloneDecor(key)
		if cfg.Enabled ~= true then
			return nil
		end
		local template = A.templates["d:" .. key]
		if not template then
			return nil
		end
		local ok, clone = pcall(function()
			return template:Clone()
		end)
		if ok then
			return clone
		end
		return nil
	end

	-- Copie du modèle d'un œuf de rareté `tier`, ou nil (chargement coupé, échoué, pas encore terminé...) : garder l'apparence par défaut.
	function A.cloneEgg(tier, secret)
		if cfg.Enabled ~= true then
			return nil
		end
		local template = nil
		if secret then
			template = A.templates["r:secret"]
		end
		template = template or A.templates["r:" .. tostring(tier)]
		if not template then
			local key = Config.eggAssetKey(tier)
			template = key and A.templates[key]
		end
		if not template then
			return nil
		end
		local ok, clone = pcall(function()
			return template:Clone()
		end)
		if ok then
			return clone
		end
		return nil
	end

	-- Accessoires (arbres, rochers, cabanes, pont, fontaine, nid...) : Config.Assets.props clé -> ID, plafond de Parts par clé (propsMaxParts).
	function A.loadProps()
		if cfg.Enabled ~= true or type(cfg.props) ~= "table" then
			return 0
		end
		local keys = {}
		for key in pairs(cfg.props) do
			keys[#keys + 1] = key
		end
		table.sort(keys)
		local entries = {}
		for _, key in ipairs(keys) do
			local id = cfg.props[key]
			local cap = (cfg.propsMaxParts and cfg.propsMaxParts[key]) or cfg.decorMaxParts or cfg.maxParts
			if type(id) == "number" and id > 0 and id % 1 == 0 then
				entries[#entries + 1] = { key = "x:" .. key, id = id, cap = cap }
			else
				A.status["x:" .. key] = { ok = false, reason = "ID invalide" }
			end
		end
		return A.loadMany(entries)
	end

	-- Textures tuilables : chaque entrée de Config.Assets.textures est un ID de DÉCAL ; on charge le décal côté serveur, on lit son `Texture` (URL
	-- d'image) et on la met en cache (A.textureUrls[clé]). Un échec laisse la matière actuelle (aucune URL = rien n'est posé). Retourne le nombre chargé.
	A.textureUrls = {}
	function A.loadTextures()
		if cfg.Enabled ~= true or type(cfg.textures) ~= "table" then
			return 0
		end
		local keys = {}
		for key in pairs(cfg.textures) do
			keys[#keys + 1] = key
		end
		table.sort(keys)
		local loaded = 0
		for _, key in ipairs(keys) do
			local id = cfg.textures[key].id
			if type(id) == "number" and id > 0 and id % 1 == 0 then
				local ok, model = withTimeout(function()
					return deps.loadAsset(id)
				end, cfg.timeout)
				local url = nil
				if ok and model ~= nil then
					pcall(function()
						for _, d in ipairs(model:GetDescendants()) do
							if d:IsA("Decal") and type(d.Texture) == "string" and d.Texture ~= "" then
								url = d.Texture
								break
							end
						end
					end)
					pcall(function()
						model:Destroy()
					end)
				end
				if url then
					A.textureUrls[key] = url
					A.status["t:" .. key] = { ok = true }
					loaded = loaded + 1
				else
					A.status["t:" .. key] = { ok = false, reason = ok and "aucun décal dans le modèle" or tostring(model) }
					warn("texture « " .. key .. " » (" .. tostring(id) .. ") indisponible : matière actuelle conservée.", id)
				end
			else
				A.status["t:" .. key] = { ok = false, reason = "ID invalide" }
			end
		end
		return loaded
	end

	-- Groupes de modèles Blender de Config.Assets.models (guards, castle, traps, ground, props...) : clé "groupe.nom", plafond de Parts par
	-- Config.Assets.modelsMaxParts["groupe.nom"]. Même garanties que loadProps (un seul LoadAsset par ID, jamais d'erreur levée).
	function A.loadGroup(group, only)
		local g = cfg.models and cfg.models[group]
		if cfg.Enabled ~= true or type(g) ~= "table" then
			return 0
		end
		-- PNJ V2 (cfg.modelsV2[groupe], drapeau cfg.modelsV2Enabled) : chargés d'abord (clés « m:groupe.clé.v2 ») ; une clé dont le v2 est chargé ne charge
		-- pas son ancien modèle ; un v2 en échec garde l'ancien modèle (chargé ensuite, comme avant), puis le repli procédural.
		local v2loaded, v2done = 0, {}
		local v2g = A.modelsV2On() and cfg.modelsV2[group] or nil
		if type(v2g) == "table" then
			local vkeys = {}
			for key in pairs(v2g) do
				if g[key] ~= nil and (not only or only[key]) then
					vkeys[#vkeys + 1] = key
				end
			end
			table.sort(vkeys)
			local ventries = {}
			for _, key in ipairs(vkeys) do
				local id = v2g[key]
				local vkey = "m:" .. group .. "." .. key .. ".v2"
				if type(id) == "number" and id > 0 and id % 1 == 0 then
					-- lot 19 : un v2 qui REMPLACE un modèle existant garde le plafond de cette clé (budgets de la carte inchangés)
					local keyCap = cfg.modelsV2MaxPartsByKey and type(cfg.modelsV2Alias) == "table" and cfg.modelsV2Alias[group] and cfg.modelsMaxParts and cfg.modelsMaxParts[group .. "." .. key] or nil
					ventries[#ventries + 1] = { key = vkey, id = id, cap = keyCap or cfg.modelsV2MaxParts or cfg.decorMaxParts or cfg.maxParts }
				else
					A.status[vkey] = { ok = false, reason = "ID invalide" }
				end
			end
			v2loaded = A.loadMany(ventries)
			for _, e in ipairs(ventries) do
				if A.status[e.key] and A.status[e.key].ok then
					local bare = e.key:sub(3 + #group + 1, -4)
					v2done[bare] = true
					-- lot 19 : groupes où le v2 REMPLACE l'ancien modèle (cfg.modelsV2Alias) : l'état est aussi publié sous l'ancienne clé, que lisent les
					-- budgets de la carte (Builder : status["m:terrain.cliff_a"], ...) ; sans cela le décor croirait le modèle absent
					if type(cfg.modelsV2Alias) == "table" and cfg.modelsV2Alias[group] then
						A.status["m:" .. group .. "." .. bare] = A.status[e.key]
					end
				end
			end
		end
		local keys = {}
		for key in pairs(g) do
			keys[#keys + 1] = key
		end
		table.sort(keys)
		local entries = {}
		for _, key in ipairs(keys) do
			local id = (not only or only[key]) and not v2done[key] and g[key] or nil
			local full = group .. "." .. key
			local cap = (cfg.modelsMaxParts and cfg.modelsMaxParts[full]) or (group == "vfx" and cfg.vfxMaxParts) or cfg.decorMaxParts or cfg.maxParts
			if not id then
				-- clé non demandée (filtre `only`)
			elseif type(id) == "number" and id > 0 and id % 1 == 0 then
				entries[#entries + 1] = { key = "m:" .. full, id = id, cap = cap }
			else
				A.status["m:" .. full] = { ok = false, reason = "ID invalide" }
			end
		end
		return v2loaded + A.loadMany(entries)
	end

	-- PNJ v2 actifs (drapeau Config.Assets.modelsV2Enabled et table modelsV2).
	function A.modelsV2On()
		return cfg.modelsV2Enabled == true and type(cfg.modelsV2) == "table"
	end

	-- Copie d'un modèle d'un groupe (ou nil : repli procédural). PNJ v2 chargé pour cette clé : la copie v2 (attributs ModelV2 = true et TargetHeight =
	-- cfg.modelsV2Height["groupe.clé"]), sinon l'ancien modèle.
	function A.cloneModel(group, key)
		if cfg.Enabled ~= true then
			return nil
		end
		local full = tostring(group) .. "." .. tostring(key)
		local template = A.modelsV2On() and A.templates["m:" .. full .. ".v2"] or nil
		local v2 = template ~= nil
		template = template or A.templates["m:" .. full]
		if not template then
			return nil
		end
		local ok, clone = pcall(function()
			return template:Clone()
		end)
		if not ok or clone == nil then
			return nil
		end
		if v2 then
			local h = type(cfg.modelsV2Height) == "table" and cfg.modelsV2Height[full] or nil
			pcall(function()
				clone:SetAttribute("ModelV2", true)
				if type(h) == "number" then
					clone:SetAttribute("TargetHeight", h)
				end
			end)
		end
		return clone
	end

	-- Copie d'un accessoire (clone du modèle chargé une seule fois : jamais de LoadAsset répété), ou nil.
	function A.cloneProp(key)
		if cfg.Enabled ~= true then
			return nil
		end
		local template = A.templates["x:" .. tostring(key)]
		if not template then
			return nil
		end
		local ok, clone = pcall(function()
			return template:Clone()
		end)
		if ok then
			return clone
		end
		return nil
	end

	-- Pose un modèle cloné : mis à l'échelle à `height` studs, posé au sol en (x, z), tourné de rotDeg, ancré, sans collision. Retourne (true, nombre de
	-- Parts) ou (false) ; en cas d'erreur le clone est détruit. Ne lève jamais d'erreur.
	function A.place(model, x, z, rotDeg, height, parent, length, groundY)
		local count = 0
		local mname = "?"
		pcall(function()
			mname = tostring(model.Name)
		end)
		local ok, err = pcall(function()
			if not model:IsA("Model") then
				error("pas un Model")
			end
			local _, size = model:GetBoundingBox()
			if size.Y < 0.05 then
				error("hauteur nulle")
			end
			local longest = math.max(size.X, size.Z)
			if length and longest > 0.05 then
				model:ScaleTo(model:GetScale() * length / longest) -- ponts : échelle d'après la longueur (RELATIVE : jamais d'échelle absolue)
			else
				local fitted, why = Assets.fitHeight(model, height) -- mesure puis vérification à ±10 % : sinon on ne pose pas
				if not fitted then
					error(why)
				end
			end
			local okG, whyG = Assets.clampModel(model, Assets.placeLimits(height, length)) -- garde-fou : emprise et plafond absolu vérifiés après coup
			if not okG then
				error(whyG)
			end
			local bbox, size2 = model:GetBoundingBox()
			local target = CFrame.new(x, (groundY or 0) + size2.Y / 2, z) * CFrame.Angles(0, math.rad(rotDeg or 0), 0)
			model:PivotTo(target * bbox:ToObjectSpace(model:GetPivot()))
			for _, d in ipairs(model:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = true
					d.CanCollide = false
					d.CanQuery = false
					d.CanTouch = false
					count = count + 1
				end
			end
			model.Parent = parent
		end)
		if not ok then
			-- journal : le modèle est refusé (mesure, échelle ±10 %...) et l'apparence procédurale prend le relais
			if #A.placeFailures < 200 then
				A.placeFailures[#A.placeFailures + 1] = ("%s : %s"):format(mname, tostring(err))
			end
			pcall(function()
				model:Destroy()
			end)
			return false
		end
		return true, count
	end

	return A
end

return Assets
