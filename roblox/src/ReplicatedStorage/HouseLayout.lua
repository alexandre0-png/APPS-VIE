-- ModuleScript : ReplicatedStorage/Shared/HouseLayout (PUR : aucun service Roblox, testé hors de Roblox par tests/modeles.luau)
-- Lot « modèles texturés », ÉTAPE 5 : disposition des maisons et bases Blender r2 dans le repère d'une base (plot.cf) :
--   * sens : la façade (côté de la `Porte`) doit regarder -Z ; si elle est du côté +Z dans le modèle livré, il est retourné (demi-tour) ;
--   * échelle UNIFORME vers l'emprise de Config.BASE_LEVELS (plus grande arête = size - 4 ; niveau 1 : 52 ; maison : profondeur <= 26) ;
--   * position : maisons (niveaux 2 à 7) au fond de la dalle, bas à y = 1 ; niveaux 1 et 8 centrés (comme avant) ;
--   * pièces SOLIDES (maisons entrables, niveaux 2 à 7) : murs, toit, pignons, soubassement, sol, vitres, porte et portail fermés ; jamais une boîte pleine ;
--   * porte : charnière à l'arête x min de la pièce `Porte` ; `SlotPet` : emplacements de pets ; pads des emplacements recalculés (SlotPet d'abord,
--     puis positions habituelles écartées des murs).
-- Entrée : parts = { { name, x0, y0, z0, x1, y1, z1 }, ... } (boîte de chaque pièce, repère du modèle livré, Y haut). Aucune instance.
local HouseLayout = {}

-- Pièces solides d'une maison entrable (nom de base, sans teinte ni clé). Tout le reste (meubles, cadres, volets, SlotPet...) reste traversable.
HouseLayout.SOLID = {
	Murs = true, Pignon = true, Soubassement = true, Sol = true, Toit = true, Vitre = true, Porte = true, Portail = true, Cheminee = true, ["CheminéeTete"] = true,
	Tour = true, TourBase = true, TourPlancher = true, ToitTour = true, Aile = true, Bardage = true, Etage = true, Colonne = true, Faitage = true,
}
HouseLayout.DOOR = "Porte"
HouseLayout.GATE = "Portail"
HouseLayout.SLOT = "SlotPet"
HouseLayout.FLOOR = "Sol"
HouseLayout.FRONT_HINTS = { "Porte", "Linteau", "Chemin", "Arche" } -- pièce qui marque la façade (première trouvée)
HouseLayout.PAD_CORE = 2.2 -- demi-côté du carré libre exigé autour d'un pad (pet + marge), studs
HouseLayout.MAX_DEPTH = 26 -- profondeur maximale d'une maison (l'avant reste loin de l'entrée de la base)

-- Nom de base : sans doublon « .001 », sans `__RRGGBB__cle` ni `__RRGGBB`.
function HouseLayout.baseName(name)
	if type(name) ~= "string" then
		return ""
	end
	local n = name:gsub("%.%d+$", "")
	n = n:gsub("__%x%x%x%x%x%x__[%a][%w_]*$", "")
	n = n:gsub("__%x%x%x%x%x%x$", "")
	return n
end

local function isNum(v)
	return type(v) == "number" and v == v and v > -1e9 and v < 1e9
end

-- Les maisons entrables sont les niveaux 2 à 7 (niveau 1 : enclos ouvert ; niveau 8 : château = façade de l'arène, intérieur téléporté plus tard).
function HouseLayout.enterable(level)
	return type(level) == "number" and level >= 2 and level <= 7
end

-- Calcule la disposition. cfg = { size, halfX, backZ, padLocal = fn(idx) -> lx, lz, slots = SLOTS_MAX, spawnZ }.
-- Retourne nil, raison si les pièces sont inexploitables ; sinon une table (voir champs plus bas).
function HouseLayout.compute(parts, level, cfg)
	if type(parts) ~= "table" or #parts == 0 or type(cfg) ~= "table" then
		return nil, "aucune pièce"
	end
	local bx0, by0, bz0, bx1, by1, bz1 = math.huge, math.huge, math.huge, -math.huge, -math.huge, -math.huge
	local list = {}
	for _, p in ipairs(parts) do
		if type(p) == "table" and isNum(p[2]) and isNum(p[3]) and isNum(p[4]) and isNum(p[5]) and isNum(p[6]) and isNum(p[7]) then
			list[#list + 1] = { name = p[1], base = HouseLayout.baseName(p[1]), x0 = math.min(p[2], p[5]), y0 = math.min(p[3], p[6]), z0 = math.min(p[4], p[7]), x1 = math.max(p[2], p[5]), y1 = math.max(p[3], p[6]), z1 = math.max(p[4], p[7]) }
			bx0, by0, bz0 = math.min(bx0, p[2], p[5]), math.min(by0, p[3], p[6]), math.min(bz0, p[4], p[7])
			bx1, by1, bz1 = math.max(bx1, p[2], p[5]), math.max(by1, p[3], p[6]), math.max(bz1, p[4], p[7])
		end
	end
	if #list == 0 or bx1 - bx0 < 0.05 or by1 - by0 < 0.05 or bz1 - bz0 < 0.05 then
		return nil, "mesure impossible"
	end
	local cx, cz = (bx0 + bx1) / 2, (bz0 + bz1) / 2
	local sx, sy, sz = bx1 - bx0, by1 - by0, bz1 - bz0
	-- façade : côté de la porte (ou d'un repère d'entrée) par rapport au centre
	local front = nil
	for _, hint in ipairs(HouseLayout.FRONT_HINTS) do
		if front == nil then
			for _, q in ipairs(list) do
				if front == nil and q.base == hint then
					front = q
				end
			end
		end
	end
	local flip = front ~= nil and (front.z0 + front.z1) / 2 > cz
	-- échelle uniforme
	local isHouse = HouseLayout.enterable(level)
	local size = isNum(cfg.size) and cfg.size or 52
	local target = size - 4 -- emprise max = size - 4 pour TOUS les niveaux (niveau 1 : 48, avant 52 : il débordait la marge)
	local k = target / math.max(sx, sz)
	if isHouse and sz * k > HouseLayout.MAX_DEPTH then
		k = HouseLayout.MAX_DEPTH / sz
	end
	-- position du centre de la boîte (repère de la base) et bas du modèle
	local backZ = isNum(cfg.backZ) and cfg.backZ or 28
	local ox, oz, oy = 0, 0, 0
	if isHouse then
		oz = backZ - 1 - sz * k / 2
		oy = 1
	end
	local out = { flip = flip, scale = k, center = { x = ox, y = oy + sy * k / 2, z = oz }, size = { x = sx * k, y = sy * k, z = sz * k }, enterable = isHouse, parts = {}, solids = {}, slots = {} }
	local function tx(x, z)
		local dx, dz = x - cx, z - cz
		if flip then
			dx, dz = -dx, -dz
		end
		return ox + dx * k, oz + dz * k
	end
	for _, q in ipairs(list) do
		local ax, az = tx(q.x0, q.z0)
		local bx, bz = tx(q.x1, q.z1)
		local r = { name = q.name, base = q.base, x0 = math.min(ax, bx), x1 = math.max(ax, bx), z0 = math.min(az, bz), z1 = math.max(az, bz), y0 = oy + (q.y0 - by0) * k, y1 = oy + (q.y1 - by0) * k }
		out.parts[#out.parts + 1] = r
		if isHouse and HouseLayout.SOLID[q.base] then
			out.solids[#out.solids + 1] = r
		end
		if q.base == HouseLayout.SLOT then
			out.slots[#out.slots + 1] = { x = (r.x0 + r.x1) / 2, z = (r.z0 + r.z1) / 2, y = r.y1 }
		end
		if q.base == HouseLayout.FLOOR and (out.floor == nil or r.y1 > out.floor.y1) then
			out.floor = r
		end
		if q.base == HouseLayout.DOOR and out.door == nil then
			-- charnière = arête x MIN de la pièce dans SON repère : après un demi-tour, elle se retrouve du côté x max du repère de la base
			out.door = { x = flip and r.x1 or r.x0, z = (r.z0 + r.z1) / 2, width = r.x1 - r.x0, rect = r }
		end
		if q.base == HouseLayout.GATE then
			out.gate = true
		end
	end
	-- pads des emplacements : SlotPet d'abord (dans l'ordre du modèle), puis positions habituelles écartées des murs
	out.pads = {}
	local slotsMax = isNum(cfg.slots) and cfg.slots or 20
	local floorY = out.floor and out.floor.y1 or nil
	for idx = 1, slotsMax do
		local s = out.slots[idx]
		if s then
			out.pads[idx] = { x = s.x, z = s.z, y = s.y, slot = true }
		elseif type(cfg.padLocal) == "function" then
			local lx, lz = cfg.padLocal(idx)
			local x, z = HouseLayout.clearPad(lx, lz, HouseLayout.PAD_CORE, out.solids, floorY, cfg.halfX, backZ)
			local y = nil
			local f = out.floor
			if f and x >= f.x0 and x <= f.x1 and z >= f.z0 and z <= f.z1 then
				y = f.y1 -- dans la maison : posé sur le plancher, pas dessous
			end
			out.pads[idx] = { x = x, z = z, y = y, moved = (x ~= lx or z ~= lz) }
		end
	end
	return out
end

-- Un rectangle solide gêne-t-il un pet à hauteur du sol (bande [floorY, floorY + 3]) ? Le toit et le soubassement (sous le plancher) ne gênent pas.
local function blocksAtFeet(r, floorY)
	local fy = isNum(floorY) and floorY or 1
	return r.y1 > fy + 0.05 and r.y0 < fy + 3
end

-- Déplace le carré (x, z, demi-côté h) hors des rectangles solides à hauteur des pieds, du plus petit déplacement possible (X ou Z), 8 essais au plus,
-- sans sortir de la dalle (|x| <= halfX - h, -26 + h <= z <= backZ - h). Retourne (x, z). Pur, testé.
function HouseLayout.clearPad(x, z, h, solids, floorY, halfX, backZ)
	if not isNum(x) or not isNum(z) then
		return x, z
	end
	h = isNum(h) and h or 2
	local x0, z0 = x, z
	local hx = isNum(halfX) and halfX or 26
	local bz = isNum(backZ) and backZ or 28
	for _ = 1, 8 do
		local hit = nil
		for _, r in ipairs(solids or {}) do
			if hit == nil and blocksAtFeet(r, floorY) and x + h > r.x0 and x - h < r.x1 and z + h > r.z0 and z - h < r.z1 then
				hit = r
			end
		end
		if hit == nil then
			return x, z
		end
		local moves = { { r = hit.z0 - h - 0.1 - z, ax = "z" }, { r = hit.z1 + h + 0.1 - z, ax = "z" }, { r = hit.x0 - h - 0.1 - x, ax = "x" }, { r = hit.x1 + h + 0.1 - x, ax = "x" } }
		local best = nil
		for _, m in ipairs(moves) do
			local nx, nz = x, z
			if m.ax == "x" then
				nx = x + m.r
			else
				nz = z + m.r
			end
			local inside = math.abs(nx) <= hx - h and nz >= -26 + h and nz <= bz - h
			if inside and (best == nil or math.abs(m.r) < math.abs(best.r)) then
				best = { r = m.r, x = nx, z = nz }
			end
		end
		if best == nil then
			break
		end
		x, z = best.x, best.z
	end
	if not HouseLayout.inSolid(x, z, solids, floorY, h) then
		return x, z
	end
	-- coin encombré (cheminée contre un mur...) : point libre le plus proche sur des cercles de 1 à 12 studs autour de la position voulue
	for rad = 1, 12 do
		for a = 0, 15 do
			local nx, nz = x0 + math.cos(a * math.pi / 8) * rad, z0 + math.sin(a * math.pi / 8) * rad
			if math.abs(nx) <= hx - h and nz >= -26 + h and nz <= bz - h and not HouseLayout.inSolid(nx, nz, solids, floorY, h) then
				return nx, nz
			end
		end
	end
	return x0, z0
end

-- Le point (x, z) est-il dans un solide à hauteur des pieds ? (contrôle : spawn, pads, chemin d'accès)
function HouseLayout.inSolid(x, z, solids, floorY, margin)
	local m = isNum(margin) and margin or 0
	for _, r in ipairs(solids or {}) do
		if blocksAtFeet(r, floorY) and x > r.x0 - m and x < r.x1 + m and z > r.z0 - m and z < r.z1 + m then
			return true, r.base
		end
	end
	return false
end

-- Position d'un vantail ouvert : angle (radians, autour de la charnière) qui envoie le centre de la porte vers l'intérieur (+Z du repère de la base,
-- la façade regardant -Z). hingeX, doorCX = x de la charnière et du centre fermé. Retourne +pi/2 ou -pi/2. Pur, testé.
function HouseLayout.openAngle(hingeX, doorCX)
	if not isNum(hingeX) or not isNum(doorCX) then
		return math.pi / 2
	end
	-- rotation de +theta autour de Y : (dx, dz) -> (dx cos + dz sin, -dx sin + dz cos) ; dz = 0 : le centre va en z = -dx sin(theta)
	local dx = doorCX - hingeX
	if -dx * math.sin(math.pi / 2) > 0 then
		return math.pi / 2
	end
	return -math.pi / 2
end

-- LOT TAILLE (retour Studio « des pets à l'intérieur de la maison, ça fait bizarre ») : « Parc des pets » = aire délimitée (barrière basse, panneau)
-- autour des emplacements HORS de la maison ; les emplacements DANS la maison (SlotPet du modèle, plancher) sont les « compagnons ». Aucune position
-- d'emplacement ne change (sauvegarde et vols intacts) : seule la signalétique est ajoutée. pads = { [idx] = { x, z } } (repère de la base),
-- floor = rectangle du plancher de la maison ({ x0, x1, z0, z1 }) ou nil, halfX / backZ = bords de la dalle. Retourne nil (moins de 2 emplacements
-- dehors) ou { x0, x1, z0, z1, outside = { idx... }, inside = { idx... } } : rectangle à `margin` studs (défaut PARK_MARGIN) des emplacements du
-- dehors, borné à la dalle et arrêté devant la façade ; nil aussi s'il ne peut pas les contenir sans entrer dans la maison. Pur, testé.
HouseLayout.PARK_MARGIN = 4.4
function HouseLayout.park(pads, floor, halfX, backZ, margin)
	if type(pads) ~= "table" then
		return nil
	end
	local m = isNum(margin) and margin or HouseLayout.PARK_MARGIN
	local hx = isNum(halfX) and halfX or 26
	local bz = isNum(backZ) and backZ or 28
	local f = (type(floor) == "table" and isNum(floor.x0) and isNum(floor.x1) and isNum(floor.z0) and isNum(floor.z1)) and floor or nil
	local out = { outside = {}, inside = {} }
	local x0, x1, z0, z1 = math.huge, -math.huge, math.huge, -math.huge
	local idxs = {}
	for idx in pairs(pads) do
		if type(idx) == "number" then
			idxs[#idxs + 1] = idx
		end
	end
	table.sort(idxs)
	for _, idx in ipairs(idxs) do
		local p = pads[idx]
		if type(p) == "table" and isNum(p.x) and isNum(p.z) then
			if f and p.x >= f.x0 and p.x <= f.x1 and p.z >= f.z0 and p.z <= f.z1 then
				out.inside[#out.inside + 1] = idx
			else
				out.outside[#out.outside + 1] = idx
				x0, x1, z0, z1 = math.min(x0, p.x), math.max(x1, p.x), math.min(z0, p.z), math.max(z1, p.z)
			end
		end
	end
	if #out.outside < 2 then
		return nil
	end
	out.x0, out.x1 = math.max(x0 - m, -hx + 0.5), math.min(x1 + m, hx - 0.5)
	out.z0, out.z1 = math.max(z0 - m, -26 + 0.5), math.min(z1 + m, bz - 0.5)
	if f and out.x1 > f.x0 and out.x0 < f.x1 and out.z1 > f.z0 and out.z0 < f.z1 then
		out.z1 = f.z0 - 0.3 -- arrêté devant la façade
		if out.z1 < z1 + 1 then
			return nil -- un emplacement du dehors serait coupé (à côté de la maison) : pas de barrière, seulement le panneau
		end
	end
	if out.x1 - out.x0 < 2 or out.z1 - out.z0 < 2 then
		return nil
	end
	return out
end

return HouseLayout
