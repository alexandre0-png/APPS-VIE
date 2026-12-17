-- DeckDecor : plan PUR des decors GAGNES visibles sur le pont du bateau du hub (Jeu-2-Rodeo-IMPL-DECORS-PONT.md).
-- Les decorations possedees du zoo (ZooData.Decorations : inventaire, decor d'habitat, objets poses ; calendrier de retour,
-- boutique, packs) sont montrees sur des emplacements RESERVES du pont (ZooDeck.deckDecorSlots) par un modele Blender deja
-- approuve (Assets.Props / Buildings / Tiles / Decor, table DeckDecor.Map) ou, a defaut, par une forme procedurale simple
-- (DeckDecor.fallback, jamais plus de pieces que le modele). Aucun service Roblox : BoatFactory pose les modeles ; tests
-- Lune : tests/decorspont.luau.
--
-- Regles : seulement les decors POSSEDES (ids inconnus, sans correspondance ou illimites ignores) ; au plus
-- ZooDeck.DeckDecorMax visibles et ZooDeck.DeckDecorBudget pieces ; priorite : rarete (exclusif > Robux > prix >= 500 >
-- prix >= 150 > le reste), puis acquisition la plus recente (jour du cycle de calendrier en cours ou le decor a ete gagne :
-- la sauvegarde n'a pas de date d'acquisition, aucun champ n'est ajoute), puis ordre du catalogue. Chaque decor a une place
-- d'origine fixe (hachage de son id parmi les places de sa taille) ; si elle est prise par un decor plus prioritaire, la
-- suivante libre. Meme etat + memes rangees => meme plan (deterministe, sans tirage).
local ZooData, ZooDeck
if script and script.Parent then
	ZooData = require(script.Parent:WaitForChild("ZooData"))
	ZooDeck = require(script.Parent:WaitForChild("ZooDeck"))
else
	ZooData = require("./ZooData")
	ZooDeck = require("./ZooDeck")
end

local DeckDecor = {}

-- Pieces de chaque modele utilise (manifest_decor.json, verifie par tests/decorspont.luau), cle "Groupe/Cle".
DeckDecor.ModelParts = {
	["Props/fence"] = 2,
	["Props/fence_corner"] = 2,
	["Props/sign"] = 3,
	["Props/lantern"] = 4,
	["Props/barrel"] = 2,
	["Props/finish_arch"] = 4,
	["Props/flag"] = 3,
	["Props/haybales"] = 2,
	["Decor/acacia_a"] = 4,
	["Decor/palm"] = 5,
	["Decor/pine_snow"] = 4,
	["Decor/rock_a"] = 2,
	["Decor/bush"] = 3,
	["Decor/pebbles"] = 2,
	["Decor/cherry"] = 3,
	["Buildings/shelter"] = 5,
	["Buildings/ruin_arch"] = 3,
	["Buildings/market_stall"] = 7,
	["Buildings/saloon"] = 12, -- saloon V6 (Assets.Buildings.saloon)
	["Tiles/sand"] = 3,
	["Tiles/grass"] = 5,
	["Tiles/ice"] = 3,
	-- decors de fin d'ile (P3)
	["Decor/baobab"] = 4,
	["Buildings/pyramid"] = 5,
	["Buildings/windmill"] = 6,
	["Buildings/lighthouse"] = 7,
	["Buildings/temple"] = 4,
}

-- Correspondance id de decoration -> representation sur le pont.
--  G / K : groupe et cle d'Assets (absent : forme procedurale seule) ; F : famille du garde-fou AssetGauge (Structure :
--  T = plus grande dimension XZ ; Decor : T = hauteur), en studs ; C : taille de place ("L" grand, "S" petit) ;
--  Half = { hx, hz } demi-emprise XZ apres mise a l'echelle, facade vers -Z (>= emprise reelle du manifeste) ;
--  Turn : tourne d'un quart de tour (long cote le long de l'allee de bord) ; Sh : forme procedurale de repli ; Col : couleur.
local function m(g, k, f, t, c, hx, hz, sh, extra)
	local e = { G = g, K = k, F = f, T = t, C = c, Half = { hx, hz }, Sh = sh }
	for key, v in pairs(extra or {}) do
		e[key] = v
	end
	return e
end
local function proc(t, c, hx, hz, sh, col)
	return { F = "Decor", T = t, C = c, Half = { hx, hz }, Sh = sh, Col = col }
end
local FENCE = function(col)
	return m("Props", "fence", "Decor", 1.7, "S", 2.4, 0.2, "fence", { Turn = true, Col = col })
end
local SIGN = function(col)
	return m("Props", "sign", "Decor", 1.7, "S", 0.95, 0.15, "post", { Col = col })
end
local LANTERN = function(col)
	return m("Props", "lantern", "Decor", 3.2, "S", 0.75, 0.4, "post", { Col = col })
end
local STALL = m("Buildings", "market_stall", "Structure", 5.8, "L", 2.95, 1.55, "house")
DeckDecor.Map = {
	-- enclos
	fence_wood = FENCE({ 156, 112, 74 }),
	fence_stone = m("Props", "fence_corner", "Decor", 1.6, "L", 2.2, 2.2, "fence", { Col = { 150, 150, 158 } }),
	fence_glass = FENCE({ 190, 226, 240 }),
	fence_bamboo = FENCE({ 170, 196, 96 }),
	fence_gold = FENCE({ 242, 198, 72 }),
	fence_crystal = FENCE({ 170, 220, 250 }),
	fence_ice = FENCE({ 214, 236, 248 }),
	tree_acacia = m("Decor", "acacia_a", "Decor", 5.5, "L", 2.9, 1.75, "tree", { Col = { 156, 182, 86 } }),
	tree_palm = m("Decor", "palm", "Decor", 6.0, "L", 2.95, 2.95, "tree", { Col = { 84, 150, 82 } }),
	tree_pine = m("Decor", "pine_snow", "Decor", 7.0, "L", 2.9, 2.9, "tree", { Col = { 196, 220, 214 } }),
	rock_big = m("Decor", "rock_a", "Decor", 2.8, "L", 2.65, 2.0, "rock"),
	pond = proc(0.4, "L", 2.6, 1.9, "pond"),
	shelter = m("Buildings", "shelter", "Structure", 5.5, "L", 2.75, 2.3, "house"),
	sign_name = SIGN(),
	floor_gold = proc(0.3, "L", 2.5, 2.5, "slab", { 242, 198, 72 }),
	crystal_tree = proc(5.5, "L", 2.0, 2.0, "crystal", { 150, 220, 250 }),
	ice_arch = m("Buildings", "ruin_arch", "Structure", 5.8, "L", 2.9, 1.0, "arch", { Col = { 214, 236, 248 } }),
	floor_sand = m("Tiles", "sand", "Structure", 5.0, "L", 2.5, 2.5, "slab", { Col = { 222, 200, 140 } }),
	floor_grass = m("Tiles", "grass", "Structure", 5.0, "L", 2.5, 2.4, "slab", { Col = { 126, 184, 92 } }),
	floor_tiles = m("Tiles", "ice", "Structure", 5.0, "L", 2.5, 2.5, "slab", { Col = { 226, 238, 248 } }),
	bush_orchid = m("Decor", "bush", "Decor", 2.6, "L", 2.1, 1.65, "bush", { Col = { 220, 120, 200 } }),
	sign_wood = SIGN(),
	sign_gold = SIGN({ 242, 198, 72 }),
	-- zoo
	path_stone = m("Decor", "pebbles", "Decor", 0.55, "S", 0.95, 0.65, "slab", { Col = { 150, 150, 158 } }),
	lamp = LANTERN(),
	bench = m("Props", "haybales", "Decor", 1.5, "S", 1.2, 0.45, "bench", { Turn = true }),
	fountain = proc(2.4, "L", 2.4, 2.4, "fountain"),
	flowers = m("Decor", "bush", "Decor", 1.2, "S", 0.98, 0.76, "bush", { Col = { 240, 150, 180 } }),
	bin = m("Props", "barrel", "Decor", 1.4, "S", 0.55, 0.55, "box", { Col = { 104, 112, 120 } }),
	toilets = m("Buildings", "shelter", "Structure", 5.0, "L", 2.5, 2.05, "house"),
	shop_snacks = STALL,
	shop_gifts = m("Buildings", "saloon", "Structure", 5.6, "L", 2.65, 2.8, "house"), -- saloon miniature
	shop_photo = STALL,
	gate_gold = m("Props", "finish_arch", "Decor", 4.0, "L", 2.9, 0.3, "arch", { Col = { 242, 198, 72 } }),
	statue_dragon = proc(4.0, "L", 1.8, 1.8, "statue", { 120, 170, 110 }),
	snow_lantern = LANTERN({ 214, 236, 248 }),
	sign_zoo = SIGN(),
	lamp_gold = LANTERN({ 242, 198, 72 }),
	lamp_crystal = LANTERN({ 170, 220, 250 }),
	tree_garden = m("Decor", "cherry", "Decor", 6.5, "L", 2.9, 1.8, "tree", { Col = { 240, 170, 200 } }),
	-- exclusifs
	deco_rodeo_first = m("Props", "flag", "Decor", 3.6, "S", 0.85, 0.32, "post", { Col = { 200, 70, 60 } }),
	deco_cycle_day30 = m("Props", "finish_arch", "Decor", 4.0, "L", 2.9, 0.3, "arch", { Col = { 242, 198, 72 } }),
	-- decors de fin d'ile (P3, niveau 5 de chaque ile) : batiments et arbre approuves ; 3 grandes places (baobab, pyramide,
	-- temple) + 2 petites (moulin, phare miniatures) : avec l'Arche du jour 30, les 4 grandes places suffisent toujours
	deco_island_savanna = m("Decor", "baobab", "Decor", 6.0, "L", 2.4, 2.3, "tree", { Col = { 120, 160, 70 } }),
	deco_island_jungle = m(
		"Buildings",
		"pyramid",
		"Structure",
		5.0,
		"L",
		2.52,
		2.52,
		"house",
		{ Col = { 214, 186, 120 } }
	),
	deco_island_glacier = m(
		"Buildings",
		"windmill",
		"Structure",
		1.9,
		"S",
		0.97,
		0.95,
		"house",
		{ Col = { 214, 236, 248 } }
	),
	deco_island_polar = m(
		"Buildings",
		"lighthouse",
		"Structure",
		1.9,
		"S",
		0.97,
		0.9,
		"post",
		{ Col = { 230, 80, 70 } }
	),
	deco_island_antique = m(
		"Buildings",
		"temple",
		"Structure",
		5.6,
		"L",
		2.85,
		2.05,
		"house",
		{ Col = { 236, 230, 214 } }
	),
}

local function finite(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

local CATALOG = {} -- id -> rang dans ZooData.Decorations (departage final, stable)
for i, d in ipairs(ZooData.Decorations) do
	CATALOG[d.Id] = i
end

-- Decoration montrable : connue du catalogue, avec une correspondance, pas « illimitee » (allee simple, entree de base).
function DeckDecor.eligible(id: any): boolean
	local d = type(id) == "string" and ZooData.DecorationById[id] or nil
	return d ~= nil and d.Unlimited ~= true and DeckDecor.Map[id] ~= nil
end

-- Rarete (plus grand = plus rare) : exclusif 4, Robux 3, prix >= 500 : 2, prix >= 150 : 1, sinon 0.
function DeckDecor.rarity(id: string): number
	local d = ZooData.DecorationById[id]
	if not d then
		return -1
	end
	if d.Exclusive then
		return 4
	elseif d.Robux then
		return 3
	end
	local price = finite(d.Price, 0)
	return price >= 500 and 2 or (price >= 150 and 1 or 0)
end

-- Decorations possedees : { [id] = nombre } = inventaire + decor des habitats + objets poses (meme total que la fusion
-- de ZooSave). Lecture seule, valeurs hostiles ignorees.
function DeckDecor.owned(state: any)
	local out = {}
	if type(state) ~= "table" then
		return out
	end
	local function add(id, n)
		if DeckDecor.eligible(id) then
			local k = math.floor(finite(n, 0))
			if k > 0 then
				out[id] = (out[id] or 0) + k
			end
		end
	end
	if type(state.inventory) == "table" then
		for id, n in pairs(state.inventory) do
			add(id, n)
		end
	end
	if type(state.habitats) == "table" then
		for _, h in pairs(state.habitats) do
			if type(h) == "table" and type(h.decor) == "table" then
				for _, id in ipairs(h.decor) do
					add(id, 1)
				end
			end
		end
	end
	local layout = type(state.layout) == "table" and state.layout.items
	if type(layout) == "table" then
		for _, item in ipairs(layout) do
			if type(item) == "table" then
				add(item.id, 1)
			end
		end
	end
	return out
end

-- Acquisition recente : { [id] = jour } = dernier jour du cycle de calendrier EN COURS ou le decor a ete gagne (reclame
-- ou achete) ; jour 30 pour l'Arche du grand rodeo livree. 0 = inconnu (cycle precedent, boutique, pack).
function DeckDecor.recency(state: any)
	local out = {}
	local cal = type(state) == "table" and state.calendar
	if type(cal) ~= "table" then
		return out
	end
	for _, field in ipairs({ "claimed", "bought" }) do
		if type(cal[field]) == "table" then
			for key, v in pairs(cal[field]) do
				local day = tonumber(key)
				local e = v == true and day and ZooData.Calendar[day] or nil
				if e and day > (out[e.Item] or 0) then
					out[e.Item] = day
				end
			end
		end
	end
	if type(cal.rewarded) == "table" and cal.rewarded[tostring(ZooData.CalendarDays)] == true then
		local id = ZooData.BonusDecor.CalendarDay30
		out[id] = math.max(out[id] or 0, ZooData.CalendarDays)
	end
	return out
end

-- Ordre de priorite des decors possedes et montrables.
function DeckDecor.order(state: any)
	local owned, rec = DeckDecor.owned(state), DeckDecor.recency(state)
	local ids = {}
	for id in pairs(owned) do
		table.insert(ids, id)
	end
	table.sort(ids, function(a, b)
		local ra, rb = DeckDecor.rarity(a), DeckDecor.rarity(b)
		if ra ~= rb then
			return ra > rb
		end
		local da, db = rec[a] or 0, rec[b] or 0
		if da ~= db then
			return da > db
		end
		return (CATALOG[a] or 1e6) < (CATALOG[b] or 1e6)
	end)
	return ids
end

-- Demi-emprise d'un decor sur le pont (apres le quart de tour eventuel).
function DeckDecor.half(id: string): (number, number)
	local e = DeckDecor.Map[id]
	if not e then
		return 0, 0
	end
	if e.Turn then
		return e.Half[2], e.Half[1]
	end
	return e.Half[1], e.Half[2]
end

-- Cout en pieces : le plus grand du modele declare et du repli procedural (le decor tient dans le budget dans les deux cas).
function DeckDecor.cost(id: string): number
	local e = DeckDecor.Map[id]
	if not e then
		return 0
	end
	local model = e.G and DeckDecor.ModelParts[e.G .. "/" .. e.K] or 0
	return math.max(model, #DeckDecor.fallback({ Id = id, x = 0, z = 0, Yaw = math.pi }))
end

-- Place d'origine fixe d'un id parmi n places (hachage deterministe de l'id).
local function home(id: string, n: number): number
	local h = 7
	for i = 1, #id do
		h = (h * 31 + string.byte(id, i)) % 1000003
	end
	return h % n + 1
end

-- Plan des decors visibles pour `rows` rangees : liste { Id, Slot (indice dans ZooDeck.deckDecorSlots), x, z, Yaw, hx,
-- hz (demi-emprise du decor), Cost, Entry } (ordre de priorite), pieces declarees utilisees.
function DeckDecor.plan(state: any, rows: number)
	local slots = ZooDeck.deckDecorSlots(rows)
	local byClass = {}
	for i, s in ipairs(slots) do
		byClass[s.Class] = byClass[s.Class] or {}
		table.insert(byClass[s.Class], i)
	end
	local taken, out, used = {}, {}, 0
	for _, id in ipairs(DeckDecor.order(state)) do
		if #out >= ZooDeck.DeckDecorMax then
			break
		end
		local e = DeckDecor.Map[id]
		local cost = DeckDecor.cost(id)
		local list = byClass[e.C] or {}
		local hx, hz = DeckDecor.half(id)
		if used + cost <= ZooDeck.DeckDecorBudget and #list > 0 then
			local start = home(id, #list)
			for k = 0, #list - 1 do
				local si = list[(start - 1 + k) % #list + 1]
				local s = slots[si]
				if not taken[si] and hx <= s.hx + 1e-9 and hz <= s.hz + 1e-9 then
					taken[si] = true
					used += cost
					table.insert(out, {
						Id = id,
						Slot = si,
						x = s.x,
						z = s.z,
						Yaw = s.Yaw + (e.Turn and math.pi / 2 or 0),
						hx = hx,
						hz = hz,
						Cost = cost,
						Entry = e,
					})
					break
				end
			end
		end
	end
	return out, used
end

-- Liste des ids visibles (attribut DeckDecorIds du bateau) et signature du plan (ids et places : reconstruction inutile
-- si elle n'a pas change).
function DeckDecor.ids(plan: any): string
	local out = {}
	for _, it in ipairs(plan or {}) do
		table.insert(out, it.Id)
	end
	return table.concat(out, ",")
end

function DeckDecor.signature(plan: any): string
	local out = {}
	for _, it in ipairs(plan or {}) do
		table.insert(out, it.Id .. "@" .. tostring(it.Slot))
	end
	return table.concat(out, ",")
end

-- Repli procedural d'un decor du plan (specs ZooDeck, repere de la coque, y = pont), dans sa demi-emprise (hx, hz).
local C = ZooDeck.Colors
local function spec(list, n, s, p, c, extra)
	local out = { N = n, S = s, P = p, C = c }
	for k, v in pairs(extra or {}) do
		out[k] = v
	end
	table.insert(list, out)
end
function DeckDecor.fallback(item: any)
	local list = {}
	local e = type(item) == "table" and DeckDecor.Map[item.Id]
	if not e then
		return list
	end
	local hx, hz = DeckDecor.half(item.Id)
	local x, z = finite(item.x, 0), finite(item.z, 0)
	local h = math.max(finite(e.T, 1), 0.2)
	local col = e.Col or C.Wood
	local sh = e.Sh
	if sh == "tree" or sh == "crystal" then
		local w = 2 * math.min(hx, hz) * 0.9
		spec(list, "DecoTrunk", { 0.7, h * 0.45, 0.7 }, { x, h * 0.225, z }, C.Trunk, { M = "Wood" })
		spec(list, "DecoLeaf", { w, h * 0.55, w }, { x, h * 0.725, z }, col, {
			M = sh == "crystal" and "Glass" or "Grass",
			Sh = sh == "crystal" and "Ball" or nil,
		})
	elseif sh == "rock" then
		spec(list, "DecoRock", { 2 * hx * 0.9, h, 2 * hz * 0.9 }, { x, h / 2, z }, C.Rock, { M = "Slate" })
	elseif sh == "bush" then
		local w = 2 * math.min(hx, hz) * 0.95
		spec(list, "DecoBush", { w, h, w }, { x, h / 2, z }, col, { M = "Grass", Sh = "Ball" })
	elseif sh == "box" then
		spec(list, "DecoBox", { 2 * hx * 0.9, h, 2 * hz * 0.9 }, { x, h / 2, z }, col, { M = "Wood" })
	elseif sh == "slab" then
		spec(list, "DecoSlab", { 2 * hx, math.min(h, 0.4), 2 * hz }, { x, math.min(h, 0.4) / 2, z }, col)
		if not e.G then
			spec(list, "DecoRim", { 2 * hx * 0.7, 0.1, 2 * hz * 0.7 }, { x, math.min(h, 0.4) + 0.05, z }, C.White)
		end
	elseif sh == "fence" then
		-- deux lisses le long du grand cote de l'emprise
		local long = { 2 * hx, 0.3, 0.3 }
		if hz > hx then
			long = { 0.3, 0.3, 2 * hz }
		end
		spec(list, "DecoRail", long, { x, h * 0.75, z }, col, { M = "Wood" })
		spec(list, "DecoRail", long, { x, h * 0.35, z }, col, { M = "Wood" })
	elseif sh == "post" then
		spec(list, "DecoPole", { 0.3, h, 0.3 }, { x, h / 2, z }, C.Wood, { M = "Wood" })
		spec(list, "DecoHead", { 2 * hx * 0.9, math.min(h * 0.3, 1), math.max(2 * hz * 0.8, 0.2) }, {
			x,
			h * 0.82,
			z,
		}, e.Col or C.Sign)
	elseif sh == "bench" then
		spec(list, "DecoSeat", { 2 * hx * 0.9, h * 0.35, 2 * hz * 0.9 }, { x, h * 0.35, z }, C.Hay, { M = "Fabric" })
		spec(list, "DecoBack", { 2 * hx * 0.9, h * 0.5, 0.25 }, { x, h * 0.6, z + hz * 0.6 }, C.Hay, { M = "Fabric" })
		if hz > hx then
			list[1].S = { 2 * hx * 0.9, h * 0.35, 2 * hz * 0.9 }
			list[2].S = { 0.25, h * 0.5, 2 * hz * 0.9 }
			list[2].P = { x + hx * 0.6, h * 0.6, z }
		end
	elseif sh == "arch" then
		local w = math.max(hx, hz)
		local along = hx >= hz
		local post = { 0.6, h, 0.6 }
		local lintel = along and { 2 * w, 0.6, 0.6 } or { 0.6, 0.6, 2 * w }
		local ox, oz = along and (w - 0.3) or 0, along and 0 or (w - 0.3)
		spec(list, "DecoPost", post, { x - ox, h / 2, z - oz }, col)
		spec(list, "DecoPost", post, { x + ox, h / 2, z + oz }, col)
		spec(list, "DecoLintel", lintel, { x, h - 0.3, z }, col)
	elseif sh == "house" then
		local wh = math.max(h * 0.55, 2.5)
		spec(list, "DecoWall", { 2 * hx * 0.85, wh, 2 * hz * 0.85 }, { x, wh / 2, z }, C.Wall)
		spec(list, "DecoRoof", { 2 * hx, 0.8, 2 * hz }, { x, wh + 0.4, z }, C.Roof)
	elseif sh == "pond" then
		spec(list, "DecoPondRim", { 2 * hx, 0.3, 2 * hz }, { x, 0.15, z }, C.Rim, { M = "Sand" })
		spec(list, "DecoWater", { 2 * hx * 0.8, 0.32, 2 * hz * 0.8 }, { x, 0.18, z }, C.Water, { T = 0.1 })
	elseif sh == "fountain" then
		spec(list, "DecoBasin", { 2 * hx, 0.9, 2 * hz }, { x, 0.45, z }, C.Rim, { M = "Slate" })
		spec(list, "DecoWater", { 2 * hx * 0.8, 0.2, 2 * hz * 0.8 }, { x, 0.95, z }, C.Water, { T = 0.1 })
		spec(list, "DecoJet", { 0.7, h - 0.9, 0.7 }, { x, 0.9 + (h - 0.9) / 2, z }, C.Rock, { M = "Slate" })
	elseif sh == "statue" then
		spec(list, "DecoPlinth", { 2 * hx, 1, 2 * hz }, { x, 0.5, z }, C.Rock, { M = "Slate" })
		spec(
			list,
			"DecoBody",
			{ 2 * hx * 0.6, h - 1.8, 2 * hz * 0.7 },
			{ x, 1 + (h - 1.8) / 2, z },
			col,
			{ M = "Slate" }
		)
		spec(
			list,
			"DecoHead",
			{ 2 * hx * 0.45, 0.8, 2 * hz * 0.45 },
			{ x, h - 0.4, z - hz * 0.2 },
			col,
			{ M = "Slate" }
		)
	end
	return list
end

return DeckDecor
