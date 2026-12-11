-- ZooLayout : plan du zoo sur une grille et mode construction (placer, deplacer, tourner, supprimer) - logique PURE.
-- Le client envoie seulement un identifiant d'objet et une case ; le serveur valide limites, collisions, possession
-- (inventaire) et unicite. Les objets retires retournent a l'inventaire. L'accessibilite des enclos se calcule par
-- parcours des allees depuis l'entree.
local ZooData, ZooState
if script and script.Parent then
	ZooData = require(script.Parent:WaitForChild("ZooData"))
	ZooState = require(script.Parent:WaitForChild("ZooState"))
else
	ZooData = require("./ZooData")
	ZooState = require("./ZooState")
end

local Layout = {}

Layout.PEN_SIZE = 3
Layout.GATE_CELL = { 0, 4 }
Layout.BAND = 8

local function isInt(v)
	return ZooState.isNumber(v) and v == math.floor(v)
end

-- Palier d'expansion : nombre d'iles distinctes dont un habitat est debloque (au moins 1).
function Layout.tier(state)
	local seen, n = {}, 0
	for id in pairs(state.habitats) do
		local sp = ZooData.SpeciesById[id]
		if sp and not seen[sp.Island] then
			seen[sp.Island] = true
			n += 1
		end
	end
	return math.max(n, 1)
end

function Layout.gridSize(state)
	local g = ZooData.Grid
	return math.min(g.Base + g.PerTier * (Layout.tier(state) - 1), g.Max)
end

local function sizeOf(item)
	if item.id == "pen" then
		return Layout.PEN_SIZE, Layout.PEN_SIZE
	end
	local d = ZooData.DecorationById[item.id]
	if not d or not d.Size then
		return 1, 1
	end
	local w, h = d.Size[1], d.Size[2]
	if (item.r or 0) % 2 == 1 then
		return h, w
	end
	return w, h
end

function Layout.footprint(item)
	local w, h = sizeOf(item)
	return item.x, item.z, item.x + w - 1, item.z + h - 1
end

local function eachCell(item, fn)
	local x0, z0, x1, z1 = Layout.footprint(item)
	for x = x0, x1 do
		for z = z0, z1 do
			fn(x, z)
		end
	end
end

-- Carte des cases occupees : "x,z" -> item.
local function occupancy(state, ignoreUid)
	local map = {}
	for _, item in ipairs(state.layout.items) do
		if item.uid ~= ignoreUid then
			eachCell(item, function(x, z)
				map[x .. "," .. z] = item
			end)
		end
	end
	return map
end

local function inBounds(state, item)
	local size = Layout.gridSize(state)
	local x0, z0, x1, z1 = Layout.footprint(item)
	return x0 >= 0 and z0 >= 0 and x1 < size and z1 < size
end

local function fits(state, item, occ)
	if not inBounds(state, item) then
		return false, "out_of_bounds"
	end
	local blocked = false
	eachCell(item, function(x, z)
		if occ[x .. "," .. z] then
			blocked = true
		end
	end)
	if blocked then
		return false, "occupied"
	end
	return true, nil
end

function Layout.findByUid(state, uid)
	for i, item in ipairs(state.layout.items) do
		if item.uid == uid then
			return item, i
		end
	end
	return nil, nil
end

-- Themes que le zoo peut afficher : safari (de base) + style de chaque objet de zoo non gratuit deja pose.
function Layout.themes(state)
	local present = { safari = true }
	for _, item in ipairs(state.layout.items) do
		local d = ZooData.DecorationById[item.id]
		if d and d.Style and not d.Unlimited then
			present[d.Style] = true
		end
	end
	local out = {}
	for _, style in ipairs(ZooData.Styles) do
		if present[style] then
			table.insert(out, style)
		end
	end
	return out
end

-- Retour a safari si le theme n'est plus disponible (objet retire ou echange).
local function fixTheme(state)
	-- (exposee : Layout.fixTheme)
	for _, s in ipairs(Layout.themes(state)) do
		if s == state.theme then
			return
		end
	end
	state.theme = "safari"
end

Layout.fixTheme = function(state)
	fixTheme(state)
end

-- Choisit le theme general du zoo parmi les themes disponibles. Retourne ok, raison.
function Layout.setTheme(state, style)
	if type(style) ~= "string" then
		return false, "bad_style"
	end
	local known = false
	for _, s in ipairs(ZooData.Styles) do
		known = known or s == style
	end
	if not known then
		return false, "bad_style"
	end
	for _, s in ipairs(Layout.themes(state)) do
		if s == style then
			state.theme = style
			return true, nil
		end
	end
	return false, "style_locked"
end

function Layout.findGate(state)
	for _, item in ipairs(state.layout.items) do
		local d = ZooData.DecorationById[item.id]
		if d and d.Kind == "gate" then
			return item
		end
	end
	return nil
end

function Layout.penOf(state, species)
	for _, item in ipairs(state.layout.items) do
		if item.id == "pen" and item.species == species then
			return item
		end
	end
	return nil
end

local function ownsItem(state, d)
	return d.Unlimited == true or (state.inventory[d.Id] or 0) >= 1
end

-- Validation d'une pose (sans effet de bord) : ok, raison.
function Layout.canPlace(state, id, x, z, r, species, ignoreUid)
	if type(id) ~= "string" or not isInt(x) or not isInt(z) or not isInt(r or 0) then
		return false, "bad_args"
	end
	r = (r or 0) % 4
	local item = { id = id, x = x, z = z, r = r, species = species }
	if id == "pen" then
		if not ZooData.SpeciesById[species or ""] then
			return false, "unknown_species"
		end
		if state.habitats[species] == nil then
			return false, "locked"
		end
		local existing = Layout.penOf(state, species)
		if existing and existing.uid ~= ignoreUid then
			return false, "pen_exists"
		end
	else
		local d = ZooData.DecorationById[id]
		if d == nil or d.Kind == "habitat" then
			return false, "bad_item"
		end
		if species ~= nil then
			return false, "bad_args" -- seul un enclos porte une espece
		end
		if d.Kind == "gate" then
			local g = Layout.findGate(state)
			if g and g.uid ~= ignoreUid then
				return false, "gate_exists"
			end
			-- l'entree reste a sa case : le plan automatique et les allees en dependent
			if x ~= Layout.GATE_CELL[1] or z ~= Layout.GATE_CELL[2] or r ~= 0 then
				return false, "gate_fixed"
			end
		end
		if ignoreUid == nil and not ownsItem(state, d) then
			return false, "not_owned"
		end
	end
	if ignoreUid == nil and #state.layout.items >= ZooData.MaxItems then
		return false, "too_many_items"
	end
	return fits(state, item, occupancy(state, ignoreUid))
end

-- Restauration depuis une sauvegarde : valide l'objet SANS toucher a l'inventaire (les objets deja poses sont a lui).
-- Refuse tout objet invalide, hors grille ou en collision. Conserve l'uid s'il est libre. Retourne ok.
function Layout.restore(state, raw)
	if type(raw) ~= "table" or type(raw.id) ~= "string" then
		return false
	end
	local x, z, r = raw.x, raw.z, raw.r or 0
	if not isInt(x) or not isInt(z) or not isInt(r) then
		return false
	end
	local item = { id = raw.id, x = x, z = z, r = r % 4 }
	if raw.id == "pen" then
		if type(raw.species) ~= "string" or state.habitats[raw.species] == nil or Layout.penOf(state, raw.species) then
			return false
		end
		item.species = raw.species
	else
		local d = ZooData.DecorationById[raw.id]
		if d == nil or d.Kind == "habitat" then
			return false
		end
		if
			d.Kind == "gate"
			and (Layout.findGate(state) or x ~= Layout.GATE_CELL[1] or z ~= Layout.GATE_CELL[2] or item.r ~= 0)
		then
			return false
		end
	end
	if #state.layout.items >= ZooData.MaxItems then
		return false
	end
	if not fits(state, item, occupancy(state)) then
		return false
	end
	local uid = raw.uid
	if not isInt(uid) or uid < 1 or uid > 1e9 or Layout.findByUid(state, uid) then
		uid = state.layout.nextUid
	end
	item.uid = uid
	state.layout.nextUid = math.max(state.layout.nextUid, uid + 1)
	table.insert(state.layout.items, item)
	return true
end

-- Pose. Retourne ok, raison, uid.
function Layout.place(state, id, x, z, r, species)
	local ok, reason = Layout.canPlace(state, id, x, z, r, species, nil)
	if not ok then
		return false, reason, nil
	end
	local d = ZooData.DecorationById[id]
	if d and not d.Unlimited then
		state.inventory[id] -= 1
	end
	local uid = state.layout.nextUid
	state.layout.nextUid = uid + 1
	table.insert(state.layout.items, { uid = uid, id = id, x = x, z = z, r = (r or 0) % 4, species = species })
	return true, nil, uid
end

function Layout.move(state, uid, x, z, r)
	local item = Layout.findByUid(state, uid)
	if not item then
		return false, "not_found"
	end
	if r ~= nil and not isInt(r) then
		return false, "bad_args"
	end
	local nr = r == nil and item.r or r
	local ok, reason = Layout.canPlace(state, item.id, x, z, nr, item.species, uid)
	if not ok then
		return false, reason
	end
	item.x, item.z, item.r = x, z, nr % 4
	return true, nil
end

-- Rotation d'un quart de tour autour de la case d'origine ; refusee si elle ne tient pas.
function Layout.rotate(state, uid)
	local item = Layout.findByUid(state, uid)
	if not item then
		return false, "not_found"
	end
	return Layout.move(state, uid, item.x, item.z, ((item.r or 0) + 1) % 4)
end

-- Suppression : l'objet retourne a l'inventaire (sauf illimites et enclos). L'entree ne se supprime pas.
function Layout.remove(state, uid)
	local item, index = Layout.findByUid(state, uid)
	if not item then
		return false, "not_found"
	end
	local d = ZooData.DecorationById[item.id]
	if d and d.Kind == "gate" then
		return false, "gate_required"
	end
	table.remove(state.layout.items, index)
	if d and not d.Unlimited then
		state.inventory[item.id] = math.min((state.inventory[item.id] or 0) + 1, ZooState.MAX_COUNT)
	end
	fixTheme(state)
	return true, nil
end

-- Remplace l'entree (meme emplacement) par une entree possedee.
function Layout.swapGate(state, decoId)
	local d = ZooData.DecorationById[decoId]
	local gate = Layout.findGate(state)
	if not gate or not d or d.Kind ~= "gate" then
		return false, "bad_item"
	end
	if gate.id == decoId then
		return true, nil
	end
	if not ownsItem(state, d) then
		return false, "not_owned"
	end
	local old = ZooData.DecorationById[gate.id]
	if old and not old.Unlimited then
		state.inventory[gate.id] = math.min((state.inventory[gate.id] or 0) + 1, ZooState.MAX_COUNT)
	end
	if not d.Unlimited then
		state.inventory[decoId] -= 1
	end
	gate.id = decoId
	fixTheme(state)
	return true, nil
end

-- ACCESSIBILITE -----------------------------------------------------------------------------------------

-- Ensemble des cases d'allee atteignables depuis l'entree (parcours en largeur, 4 voisins).
local function reachablePaths(state)
	local gate = Layout.findGate(state)
	local reach, paths = {}, {}
	if not gate then
		return reach
	end
	for _, item in ipairs(state.layout.items) do
		local d = ZooData.DecorationById[item.id]
		if d and d.Kind == "path" then
			paths[item.x .. "," .. item.z] = true
		end
	end
	local queue, head = {}, 1
	local function push(x, z)
		local key = x .. "," .. z
		if paths[key] and not reach[key] then
			reach[key] = true
			table.insert(queue, { x, z })
		end
	end
	local x0, z0, x1, z1 = Layout.footprint(gate)
	for x = x0 - 1, x1 + 1 do
		for z = z0 - 1, z1 + 1 do
			if (x >= x0 and x <= x1) ~= (z >= z0 and z <= z1) then -- voisins orthogonaux uniquement
				push(x, z)
			end
		end
	end
	while head <= #queue do
		local c = queue[head]
		head += 1
		push(c[1] + 1, c[2])
		push(c[1] - 1, c[2])
		push(c[1], c[2] + 1)
		push(c[1], c[2] - 1)
	end
	return reach
end

-- Enclos atteignables : { [speciesId] = true }.
function Layout.reachablePens(state)
	local reach = reachablePaths(state)
	local out = {}
	for _, item in ipairs(state.layout.items) do
		if item.id == "pen" and state.habitats[item.species] ~= nil then
			local x0, z0, x1, z1 = Layout.footprint(item)
			local touches = false
			for x = x0 - 1, x1 + 1 do
				for z = z0 - 1, z1 + 1 do
					if (x >= x0 and x <= x1) ~= (z >= z0 and z <= z1) and reach[x .. "," .. z] then
						touches = true
					end
				end
			end
			if touches then
				out[item.species] = true
			end
		end
	end
	return out
end

-- Part des habitats debloques que les visiteurs peuvent atteindre (0..1). Sans habitat : 0.
function Layout.accessibility(state)
	local total = 0
	for _ in pairs(state.habitats) do
		total += 1
	end
	if total == 0 then
		return 0
	end
	local n = 0
	for _ in pairs(Layout.reachablePens(state)) do
		n += 1
	end
	return n / total
end

-- PLAN AUTOMATIQUE -------------------------------------------------------------------------------------

-- Emplacement numero n (1..) : { x, z, band, side }. Ordre : bande 0 nord, bande 0 sud, puis case suivante.
local function slot(n)
	local perRow = 15 -- au plus 15 enclos par rangee (grille 48)
	local index = n - 1
	local band = math.floor(index / (perRow * 2))
	local inBand = index % (perRow * 2)
	local k = math.floor(inBand / 2)
	local side = inBand % 2 -- 0 nord, 1 sud
	local z0 = band * Layout.BAND + (side == 0 and 1 or 5)
	return { x = 3 + 3 * k, z = z0, band = band, spineZ = 4 + band * Layout.BAND }
end

local function addPath(state, x, z, occ)
	local key = x .. "," .. z
	local cur = occ[key]
	if cur then
		local d = ZooData.DecorationById[cur.id]
		return d ~= nil and d.Kind == "path"
	end
	local item = { uid = state.layout.nextUid, id = "path_basic", x = x, z = z, r = 0 }
	if not inBounds(state, item) then
		return false
	end
	state.layout.nextUid += 1
	table.insert(state.layout.items, item)
	occ[key] = item
	return true
end

-- Pose l'entree et l'allee principale si absentes. Idempotent.
function Layout.ensureDefault(state)
	if Layout.findGate(state) == nil then
		local occ = occupancy(state)
		local gx, gz = Layout.GATE_CELL[1], Layout.GATE_CELL[2]
		local item = { uid = state.layout.nextUid, id = "gate_basic", x = gx, z = gz, r = 0 }
		if fits(state, item, occ) then
			state.layout.nextUid += 1
			table.insert(state.layout.items, item)
		end
	end
end

-- Place automatiquement l'enclos d'une espece debloquee (premier emplacement libre) et ses allees.
-- Retourne ok, raison. Idempotent si l'enclos est deja pose.
function Layout.autoPlacePen(state, species)
	if state.habitats[species] == nil then
		return false, "locked"
	end
	if Layout.penOf(state, species) then
		return true, nil
	end
	Layout.ensureDefault(state)
	local gate = Layout.findGate(state)
	if not gate then
		return false, "no_gate"
	end
	local occ = occupancy(state)
	local startX = gate.x + 2 -- l'allee principale commence apres l'entree
	for n = 1, 120 do
		local s = slot(n)
		local pen = { uid = state.layout.nextUid, id = "pen", x = s.x, z = s.z, r = 0, species = species }
		if inBounds(state, pen) and fits(state, pen, occ) then
			-- cases d'allee necessaires : colonne principale jusqu'a la bande, rangee de la bande jusqu'a la fin de l'enclos
			local needed = {}
			for z = Layout.GATE_CELL[2], s.spineZ do
				table.insert(needed, { startX, z })
			end
			for x = startX, s.x + 2 do
				table.insert(needed, { x, s.spineZ })
			end
			local okPaths = true
			for _, c in ipairs(needed) do
				local cur = occ[c[1] .. "," .. c[2]]
				if cur then
					local d = ZooData.DecorationById[cur.id]
					if not d or d.Kind ~= "path" then
						okPaths = false
					end
				elseif not inBounds(state, { id = "path_basic", x = c[1], z = c[2], r = 0 }) then
					okPaths = false
				end
			end
			if okPaths then
				for _, c in ipairs(needed) do
					addPath(state, c[1], c[2], occ)
				end
				pen.uid = state.layout.nextUid -- identifiant attribue APRES les allees (unicite)
				state.layout.nextUid += 1
				table.insert(state.layout.items, pen)
				return true, nil
			end
		end
	end
	return false, "no_space"
end

-- Place tous les enclos debloques non poses (ordre d'ile puis d'espece : stable).
function Layout.autoPlaceAll(state)
	local placed = 0
	for _, sp in ipairs(ZooData.Species) do
		if state.habitats[sp.Id] and not Layout.penOf(state, sp.Id) then
			if Layout.autoPlacePen(state, sp.Id) then
				placed += 1
			end
		end
	end
	return placed
end

-- Resume des objets de zoo par type (pour la satisfaction et l'attractivite).
function Layout.summary(state)
	local s =
		{ shops = {}, ids = {}, shopCount = 0, decorAttract = 0, clean = 0, comfort = 0, count = #state.layout.items }
	for _, item in ipairs(state.layout.items) do
		local d = ZooData.DecorationById[item.id]
		if d then
			s.ids[d.Id] = (s.ids[d.Id] or 0) + 1
			s.decorAttract += d.Attract or 0
			s.clean += d.Clean or 0
			s.comfort += d.Comfort or 0
			if d.Kind == "shop" and d.Shop then
				s.shops[d.Shop] = (s.shops[d.Shop] or 0) + 1
				s.shopCount += 1
			end
		end
	end
	return s
end

return Layout
