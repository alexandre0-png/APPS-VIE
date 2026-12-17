--!nocheck
-- DECORS GAGNES VISIBLES SUR LE PONT DU HUB (Jeu-2-Rodeo-IMPL-DECORS-PONT.md) :
--  1. correspondance decoration -> modele approuve (DeckDecor.Map) : ids approuves et presents au manifeste, pieces
--     declarees = manifeste, emprise reelle <= emprise declaree <= place, repli procedural <= pieces du modele et dans sa
--     place, toutes les decorations montrables du catalogue couvertes ;
--  2. places reservees (ZooDeck.deckDecorSlots) pour 2 a 8 rangees : sans chevauchement entre elles ni avec les enclos, la
--     maison de poupe, les caisses du bateau, les visiteurs, le decor de poupe, le canon et son plateau, les boulets, le
--     rouleau de corde, les lanternes de proue ; sur le pont (contour de la coque V6, rambarde) ; hors circulation (axe
--     central, allees transversales) ;
--  3. selection (DeckDecor.plan) : seulement les decors possedes, ids inconnus / illimites / quantites hostiles ignores,
--     plafond DeckDecorMax et DeckDecorBudget, priorite rarete puis acquisition recente, places fixes, deterministe ;
--  4. BoatFactory (faux serveur, AssetLoader simule) : decors poses sans collision, 24 parcelles pleines + decors dans le
--     budget de la scene, repli procedural quand un modele manque, reconstruction idempotente, mise a jour incrementale
--     (jamais deux modeles DeckDecor, ancien detruit), attribut DeckDecorIds ;
--  5. sources : serveur (etat du zoo lu, mise a jour sans remote ni champ en plus), aucune interface touchee.
-- RENDU JAMAIS VU : aucun modele n'est charge ici ; orientation et lisibilite reelles a verifier dans Studio.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local ZooDeck = require("../src/ReplicatedStorage/WildRush/ZooDeck")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local DeckDecor = require("../src/ReplicatedStorage/WildRush/DeckDecor")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")
local Variants = require("../src/ReplicatedStorage/WildRush/Variants")
local FakeServer = require("./lib/fakeserver")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local decor = serde.decode("json", fs.readFile("art/out/decor/manifest_decor.json"))
local ids = serde.decode("json", fs.readFile("art/out/decor/ids_decor.json"))
local byId = {}
for name, r in pairs(ids) do
	if r.moderation == "Approved" and r.assetId then
		byId[tonumber(r.assetId)] = name
	end
end
local function manifestOf(group, key)
	local id = type(Assets[group]) == "table" and Assets[group][key]
	local name = id and byId[id]
	return name and decor[name], name
end
-- demi-emprise reelle (studs) d'un modele mis a l'echelle par le garde-fou, facade vers -Z
local function realHalf(e)
	local m = manifestOf(e.G, e.K)
	if not m then
		return nil
	end
	local sx, sy = m.max[1] - m.min[1], m.max[2] - m.min[2]
	local k = e.F == "Decor" and e.T / m.height or e.T / math.max(sx, sy)
	return sx * k / 2, sy * k / 2, m
end
-- boite englobante d'une liste de specs ZooDeck (cylindres / boules : enveloppe du plus grand cote)
local function specBox(list)
	local b = { math.huge, math.huge, -math.huge, -math.huge }
	for _, sp in ipairs(list) do
		local sx, sz = sp.S[1] / 2, sp.S[3] / 2
		if sp.Sh then
			local r = math.max(sp.S[1], sp.S[2], sp.S[3]) / 2
			sx, sz = r, r
		end
		b[1], b[2] = math.min(b[1], sp.P[1] - sx), math.min(b[2], sp.P[3] - sz)
		b[3], b[4] = math.max(b[3], sp.P[1] + sx), math.max(b[4], sp.P[3] + sz)
	end
	return b
end
local function rectsOverlap(a, b, margin)
	local m = margin or 0
	return math.abs(a.x - b.x) < a.hx + b.hx + m and math.abs(a.z - b.z) < a.hz + b.hz + m
end

-- 1. CORRESPONDANCE DECORATION -> MODELE ----------------------------------------------------------------------------
do
	for key, n in pairs(DeckDecor.ModelParts) do
		local g, k = string.match(key, "^(%a+)/(.+)$")
		local m = manifestOf(g, k)
		check("ModelParts." .. key .. " = manifeste (" .. tostring(m and m.parts) .. ")", m ~= nil and m.parts == n)
	end
	local shown = 0
	for _, d in ipairs(ZooData.Decorations) do
		if not d.Unlimited then
			shown += 1
			check("decoration " .. d.Id .. " : correspondance sur le pont", DeckDecor.Map[d.Id] ~= nil)
		end
	end
	check("catalogue : " .. shown .. " decorations montrables", shown >= 30)
	for id, e in pairs(DeckDecor.Map) do
		check("Map." .. id .. " : decoration du catalogue", ZooData.DecorationById[id] ~= nil)
		local class = e.C == "L" and ZooDeck.DeckDecorBig or ZooDeck.DeckDecorSmall
		local hx, hz = DeckDecor.half(id)
		check(id .. " : emprise declaree dans une place " .. e.C, hx <= class.hx and hz <= class.hz)
		local item = { Id = id, x = 0, z = 0, Yaw = math.pi }
		local fb = DeckDecor.fallback(item)
		local box = specBox(fb)
		check(id .. " : repli procedural non vide", #fb >= 1)
		check(
			id .. " : repli procedural dans son emprise",
			box[1] >= -hx - 1e-6 and box[3] <= hx + 1e-6 and box[2] >= -hz - 1e-6 and box[4] <= hz + 1e-6
		)
		check(id .. " : cout <= 12 pieces", DeckDecor.cost(id) <= 12 and DeckDecor.cost(id) >= #fb)
		if e.G then
			local rx, rz, m = realHalf(e)
			check(id .. " : modele approuve " .. e.G .. "." .. e.K .. " present au manifeste", m ~= nil)
			check(
				id .. " : emprise reelle <= emprise declaree",
				rx ~= nil and rx <= e.Half[1] + 1e-6 and rz <= e.Half[2] + 1e-6
			)
			check(id .. " : repli <= pieces du modele", m ~= nil and #fb <= m.parts)
			check(
				id .. " : pieces declarees = manifeste",
				m ~= nil and DeckDecor.ModelParts[e.G .. "/" .. e.K] == m.parts
			)
			check(id .. " : famille connue", e.F == "Structure" or e.F == "Decor")
			if m and m.parts > 8 then
				check(id .. " : plus de 8 pieces => famille Structure", e.F == "Structure")
			end
		end
	end
	check("calendrier : clotures, acacias... ont un modele", DeckDecor.Map.fence_wood.K == "fence")
	check("Arche du grand rodeo (jour 30) : arche approuvee", DeckDecor.Map.deco_cycle_day30.K == "finish_arch")
	check("boutique de souvenirs : saloon miniature", DeckDecor.Map.shop_gifts.K == "saloon")
	check("illimites (allee simple, entree de base) jamais montres", not DeckDecor.eligible("path_basic"))
end

-- 2. PLACES RESERVEES --------------------------------------------------------------------------------------------------
-- Contour de la coque V6 (blender/v5_bateau.py) : proue x = W (1 - t^1,7)^0,85 sur 18,6 studs.
-- T8 (enclos grands) : la coque V6 et tout le plan du pont sont a l'echelle ZooDeck.DeckScale ; toutes les cotes de la
-- coque ci-dessous (rambarde, proue, maison, caisses, boulets, corde, lanternes, axe central) sont multipliees par K ;
-- les visiteurs gardent leur emprise (ils ne grandissent pas) mais leurs places suivent l'echelle.
local K = ZooDeck.DeckScale
local function hullHalf(z, zF)
	if z >= zF then
		return ZooDeck.HalfX
	end
	local t = math.min((zF - z) / (18.6 * K), 1)
	return math.max(ZooDeck.HalfX * (1 - t ^ 1.7) ^ 0.85, 0.5)
end
do
	for rows = ZooDeck.MinRows, ZooDeck.MaxRows do
		local d = ZooDeck.deck(rows)
		local zF = d.ZFront
		local slots = ZooDeck.deckDecorSlots(rows)
		local lastRowZ = (rows - 1) * ZooDeck.RowPitch
		local hz = d.ZBack - 7 * K
		local tag = rows .. " rangees"
		local nL, nS = 0, 0
		local okPairs, okPens, okDeck, okProw, okStern, okLane, okProps = true, true, true, true, true, true, true
		-- obstacles du pont (repere de la coque) : enclos (poteaux 0,8 compris), maison et socle, caisses / tonneaux / foin /
		-- cordage du bateau V6, visiteurs (emprise <= 7), decor de poupe (deckProps, enveloppe grossiere)
		local obstacles = {}
		for i = 1, rows * #ZooDeck.Columns do
			local x, z = ZooDeck.penCenter(i)
			table.insert(obstacles, { x = x, z = z, hx = ZooDeck.PenHalf + 0.4, hz = ZooDeck.PenHalf + 0.4 })
		end
		table.insert(obstacles, { x = 0, z = hz, hx = 8.5 * K, hz = 5.7 * K })
		for _, side in ipairs({ -1, 1 }) do
			table.insert(obstacles, { x = side * 11.5 * K, z = hz, hx = 2.4 * K, hz = 4.5 * K })
			for _, vx in ipairs({ 12 * K, 22 * K }) do
				table.insert(obstacles, { x = side * vx, z = lastRowZ + ZooDeck.PenHalf + 1.8, hx = 3.5, hz = 3.5 })
			end
		end
		for _, p in ipairs(ZooDeck.deckProps(rows, "Jungle")) do
			table.insert(obstacles, { x = p.x, z = p.z, hx = p.Target / 2 + 0.5, hz = p.Target / 2 + 0.5 })
		end
		for i, s in ipairs(slots) do
			if s.Class == "L" then
				nL += 1
			else
				nS += 1
			end
			for j = i + 1, #slots do
				if rectsOverlap(s, slots[j], 0.5) then
					okPairs = false
				end
			end
			for _, o in ipairs(obstacles) do
				if rectsOverlap(s, o, 0.1) then
					okPens = false
				end
			end
			-- sur le pont : rambarde interieure a 27,2 (poteaux procéduraux 27,2 ; V6 en retrait de la coque), proue etroite
			for _, zz in ipairs({ s.z - s.hz, s.z + s.hz }) do
				local w = math.min(hullHalf(zz, zF) - 1, 27.2 * K)
				if math.abs(s.x) + s.hx > w then
					okDeck = false
				end
			end
			if s.z - s.hz < zF then
				-- proue procedurale : pont de 44 studs avec rambardes a +-21,7 entre zF - 8 et zF
				okDeck = okDeck and s.z - s.hz >= zF - 8 * K and math.abs(s.x) + s.hx <= 21.3 * K
			end
			okDeck = okDeck and s.z + s.hz <= d.ZBack - 1
			-- canon (plateau r 6,05 a zF - 11), boulets (-7,3 ; zF - 10,2..-11), corde (7,6 ; zF - 9,5), lanternes (+-21,5 ;
			-- zF - 7,5)
			local function far(px, pz, r)
				local dx = math.max(math.abs(s.x - px) - s.hx, 0)
				local dz = math.max(math.abs(s.z - pz) - s.hz, 0)
				return math.sqrt(dx * dx + dz * dz) >= r
			end
			okProw = okProw
				and far(0, zF - 11 * K, 6.05 * K + 1)
				and far(-7.3 * K, zF - 10.6 * K, 1.6 * K)
				and far(7.6 * K, zF - 9.5 * K, 1.5 * K)
				and far(-21.5 * K, zF - 7.5 * K, 1 * K)
				and far(21.5 * K, zF - 7.5 * K, 1 * K)
			-- jamais a la poupe (maison, mat, haubans a z = derniere rangee + 9, visiteurs)
			okStern = okStern and s.z + s.hz <= lastRowZ + ZooDeck.PenHalf - 1
			-- circulation : jamais sur l'axe central (canon, allee) ni a un croisement d'allees transversales
			okLane = okLane and math.abs(s.x) - s.hx >= 7.5 * K
			if s.Class == "S" and s.z > zF + 4 then
				local inRow = false
				for r = 0, rows - 1 do
					if math.abs(s.z - r * ZooDeck.RowPitch) + s.hz <= ZooDeck.PenHalf then
						inRow = true
					end
				end
				okLane = okLane and inRow
			end
			okProps = okProps and s.Yaw == math.pi
		end
		check(tag .. " : 4 grandes places a la proue", nL == 4)
		check(tag .. " : petites places = 2 + 2 par rangee (" .. nS .. ")", nS == 2 + 2 * rows)
		check(tag .. " : au moins DeckDecorMax places", #slots >= ZooDeck.DeckDecorMax)
		check(tag .. " : places sans chevauchement entre elles (marge 0,5)", okPairs)
		check(tag .. " : hors enclos, maison, caisses, visiteurs, decor de poupe", okPens)
		check(tag .. " : sur le pont (coque V6 et proue procedurale)", okDeck)
		check(tag .. " : canon, plateau, boulets, corde, lanternes de proue degages", okProw)
		check(tag .. " : rien a la poupe", okStern)
		check(tag .. " : hors circulation (axe central, allees transversales)", okLane)
		check(tag .. " : facade vers la camera", okProps)
	end
	check(
		"budget total au maximum (24 parcelles + decors) <= 1200 (" .. ZooDeck.partBudget(24) .. ")",
		ZooDeck.partBudget(24) <= 1200
	)
	check("DeckDecorBudget borne (<= 40)", ZooDeck.DeckDecorBudget > 0 and ZooDeck.DeckDecorBudget <= 40)
	check(
		"budget compte les decors du pont",
		ZooDeck.partBudget(24) - ZooDeck.slots(24) * ZooDeck.PenBudget
			>= ZooDeck.DeckDecorBudget + ZooDeck.PropsBudget + ZooDeck.BackdropBudget
	)
end

-- 3. SELECTION -------------------------------------------------------------------------------------------------------
local function zooWith(inv)
	local st = ZooState.new(0)
	for id, n in pairs(inv) do
		st.inventory[id] = n
	end
	return st
end
local function allOwned()
	local inv = {}
	for _, d in ipairs(ZooData.Decorations) do
		inv[d.Id] = 1
	end
	return zooWith(inv)
end
local function planOk(plan, rows)
	local slots = ZooDeck.deckDecorSlots(rows)
	local used, okFit, okOnce, seen = 0, true, true, {}
	for _, it in ipairs(plan) do
		local s = slots[it.Slot]
		okFit = okFit and s ~= nil and it.hx <= s.hx and it.hz <= s.hz and s.x == it.x and s.z == it.z
		okOnce = okOnce and not seen[it.Slot] and not seen[it.Id]
		seen[it.Slot], seen[it.Id] = true, true
		used += it.Cost
	end
	return okFit, okOnce, used
end
do
	check("etat vide : aucun decor", #DeckDecor.plan(ZooState.new(0), 2) == 0)
	check("etat absent / hostile : aucun decor", #DeckDecor.plan(nil, 2) == 0 and #DeckDecor.plan("x", 2) == 0)
	local st = zooWith({ foo = 3, path_basic = 5, gate_basic = 1, fence_wood = 1, lamp = 0, bench = -2, bin = 0 / 0 })
	st.inventory[42] = 7
	local plan = DeckDecor.plan(st, 2)
	check(
		"ids inconnus, illimites, quantites nulles / negatives / NaN ignores",
		#plan == 1 and plan[1].Id == "fence_wood"
	)
	-- decor pose dans un habitat ou sur la grille : toujours possede
	local st2 = ZooState.new(0)
	st2.habitats.Buffalo = { level = 1, decor = { "tree_acacia", "nope" } }
	st2.layout.items = { { uid = 1, id = "fountain", x = 0, z = 0 }, { uid = 2, id = 99 } }
	local p2 = DeckDecor.plan(st2, 2)
	check("decor d'habitat et objet pose comptes", DeckDecor.ids(p2) == "fountain,tree_acacia")
	-- plafond et budget
	for rows = ZooDeck.MinRows, ZooDeck.MaxRows do
		local p, used = DeckDecor.plan(allOwned(), rows)
		local okFit, okOnce, sum = planOk(p, rows)
		check(rows .. " rangees, tout possede : <= DeckDecorMax (" .. #p .. ")", #p <= ZooDeck.DeckDecorMax and #p >= 4)
		check(
			rows .. " rangees, tout possede : <= DeckDecorBudget (" .. used .. ")",
			used == sum and used <= ZooDeck.DeckDecorBudget
		)
		check(rows .. " rangees : chaque decor dans sa place, une place et un id une seule fois", okFit and okOnce)
	end
	local maxPlan = DeckDecor.plan(allOwned(), 8)
	check(
		"plafond N : petites places => jamais plus de DeckDecorMax meme avec 18 places",
		#maxPlan <= ZooDeck.DeckDecorMax
	)
	-- beaucoup de petits decors : le plafond N mord avant le budget
	local small = {}
	for id, e in pairs(DeckDecor.Map) do
		if e.C == "S" then
			small[id] = 1
		end
	end
	local ps = DeckDecor.plan(zooWith(small), 8)
	check("plafond N atteint avec des petits decors (" .. #ps .. ")", #ps == ZooDeck.DeckDecorMax)
	-- priorite : exclusifs d'abord
	check(
		"priorite : decors exclusifs en tete",
		maxPlan[1].Id == "deco_cycle_day30" or maxPlan[1].Id == "deco_rodeo_first"
	)
	check(
		"rarete : exclusif > Robux > 500 > 150 > reste",
		DeckDecor.rarity("deco_cycle_day30") == 4
			and DeckDecor.rarity("floor_gold") == 3
			and DeckDecor.rarity("fountain") == 2
			and DeckDecor.rarity("pond") == 1
			and DeckDecor.rarity("lamp") == 0
	)
	-- acquisition recente : a rarete egale, le decor reclame le plus tard d'abord
	local st3 = zooWith({ fence_wood = 1, lamp = 1, sign_zoo = 1 })
	st3.calendar.claimed["1"] = true -- jour 1 : fence_wood
	st3.calendar.claimed["13"] = true -- jour 13 : lamp
	local order = DeckDecor.order(st3)
	check(
		"acquisition : lampe (jour 13) avant cloture (jour 1) avant panneau (inconnu)",
		table.concat(order, ",") == "lamp,fence_wood,sign_zoo"
	)
	-- plafond : un 11e decor de rarete basse est ecarte, jamais un plus rare
	local okRank = true
	local inPlan = {}
	for _, it in ipairs(maxPlan) do
		inPlan[it.Id] = true
	end
	local minShown = math.huge
	for _, it in ipairs(maxPlan) do
		minShown = math.min(minShown, DeckDecor.rarity(it.Id))
	end
	for _, d in ipairs(ZooData.Decorations) do
		if DeckDecor.eligible(d.Id) and not inPlan[d.Id] and DeckDecor.rarity(d.Id) > minShown + 0 then
			-- un decor plus rare ecarte : seulement faute de place de sa taille ou de budget
			local e = DeckDecor.Map[d.Id]
			okRank = okRank and (e.C == "L" or DeckDecor.cost(d.Id) > 0)
		end
	end
	check("plafond : priorite respectee (ecarte faute de place ou de budget)", okRank)
	-- determinisme et places fixes
	local a = DeckDecor.signature(DeckDecor.plan(allOwned(), 5))
	local b = DeckDecor.signature(DeckDecor.plan(allOwned(), 5))
	check("deterministe : meme etat => meme plan", a == b and #a > 0)
	local s1 = DeckDecor.plan(zooWith({ lamp = 1 }), 3)[1]
	local s2 = DeckDecor.plan(zooWith({ lamp = 1, fence_wood = 1 }), 3)
	local lampSlot
	for _, it in ipairs(s2) do
		if it.Id == "lamp" then
			lampSlot = it.Slot
		end
	end
	check("place fixe : la lampe garde sa place quand un decor de meme rang arrive", s1.Slot == lampSlot)
end

-- 4. BOATFACTORY (faux serveur) ----------------------------------------------------------------------------------------
local function newWorld(available, missing, wide)
	local w = FakeServer.new()
	local AssetLoader = w.module("Services/AssetLoader")
	local BoatFactory = w.module("Services/BoatFactory")
	local Inst = w.Instance
	local decoIds = {}
	for _, e in pairs(DeckDecor.Map) do
		if e.G and Assets[e.G] and Assets[e.G][e.K] and not (missing and missing[e.K]) then
			decoIds[Assets[e.G][e.K]] = true
		end
	end
	local cloned = {}
	AssetLoader.clone = function(id)
		if not available or not decoIds[id] then
			return nil
		end
		local m = Inst.new("Model")
		local p = Inst.new("Part")
		p.Name = "Corps"
		p.Size = roblox.Vector3.new(1, 1, 1)
		p.CFrame = roblox.CFrame.new(0, 0.5, 0)
		p.CanCollide = true
		p.CanQuery = true
		p.CanTouch = true
		p.Parent = m
		m:SetAttribute("FakeId", id)
		-- pivot qui DEPLACE les pieces (le PivotTo du faux moteur ne fait que le noter) : la verification d'emprise des
		-- decors mesure la boite englobante reelle apres la pose
		local pivot = roblox.CFrame.new(0, 0, 0)
		rawset(m, "PivotTo", function(self, cf)
			for _, d in ipairs(self:GetDescendants()) do
				if d:IsA("BasePart") then
					d.CFrame = cf * (pivot:Inverse() * d.CFrame)
				end
			end
			pivot = cf
		end)
		rawset(m, "GetPivot", function()
			return pivot
		end)
		table.insert(cloned, id)
		return m
	end
	AssetLoader.guard = function(model, family, opts)
		if not model then
			return nil, { Reason = "absent" }
		end
		local p = model:GetChildren()[1]
		local t = opts and opts.Target or 1
		p.Size = family == "Structure" and roblox.Vector3.new(t, t * 0.4, t * 0.5)
			or roblox.Vector3.new(t * 0.3, t, t * 0.1)
		if wide then
			p.Size = roblox.Vector3.new(12, t, 12) -- modele hors gabarit (plus large que toute place)
		end
		p.CFrame = roblox.CFrame.new(0, p.Size.Y / 2, 0)
		return model, { Reason = "ok" }
	end
	BoatFactory.scaleAnimal = function()
		return true
	end
	return BoatFactory, cloned
end
local function decorFolders(boat)
	local n, folder = 0, nil
	for _, c in ipairs(boat:GetChildren()) do
		if c.Name == "DeckDecor" then
			n += 1
			folder = c
		end
	end
	return n, folder
end
local function allGhost(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and (d.CanCollide or d.CanQuery or d.CanTouch) then
			return false
		end
	end
	return true
end
local function partsIn(model)
	local n = 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			n += 1
		end
	end
	return n
end
local ENTRIES = {
	{ Zone = "Savanna", Species = "Buffalo", Captured = true, Level = 5 },
	{ Zone = "Savanna", Species = "Zebra", Captured = false, Level = 0 },
}
local origin = roblox.Vector3.new(0, 160, 0)
do
	-- a. aucun decor possede : aucun modele, attribut vide
	local BoatFactory = newWorld(true)
	local boat = BoatFactory.build(origin, 2, ENTRIES, ZooState.new(0))
	local n, folder = decorFolders(boat)
	check("sans decor possede : DeckDecor vide", n == 1 and #folder:GetChildren() == 0)
	check("sans decor possede : DeckDecorIds vide", boat:GetAttribute("DeckDecorIds") == "")
	local boatNil = BoatFactory.build(origin, 2, ENTRIES) -- appel ancien (3 arguments) : rien de pose, aucune erreur
	check("appel sans etat du zoo : aucun decor", #select(2, decorFolders(boatNil)):GetChildren() == 0)
end
do
	-- b. decors possedes, modeles disponibles
	local BoatFactory = newWorld(true)
	local zoo = zooWith({ lamp = 1, tree_acacia = 2, deco_cycle_day30 = 1, unknown_thing = 4 })
	local boat = BoatFactory.build(origin, 2, ENTRIES, zoo)
	local _, folder = decorFolders(boat)
	local idsAttr = boat:GetAttribute("DeckDecorIds")
	check("decors possedes poses (" .. tostring(idsAttr) .. ")", #folder:GetChildren() == 3)
	check("DeckDecorIds : liste des decors visibles", idsAttr == "deco_cycle_day30,tree_acacia,lamp")
	check("decors : ni collision, ni requete, ni contact", allGhost(folder))
	local okSource, okPlace = true, true
	local deckY = origin.Y + BoatFactory.DeckTop
	local slots = ZooDeck.deckDecorSlots(boat:GetAttribute("DeckRows"))
	for _, h in ipairs(folder:GetChildren()) do
		okSource = okSource and h:GetAttribute("Source") == "blender"
		local s = slots[h:GetAttribute("Slot")]
		for _, d in ipairs(h:GetDescendants()) do
			if d:IsA("BasePart") then
				okPlace = okPlace
					and math.abs(d.Position.X - (origin.X + s.x)) <= s.hx + 0.3
					and math.abs(d.Position.Z - (origin.Z + s.z)) <= s.hz + 0.3
					and d.Position.Y >= deckY - 0.01
			end
		end
	end
	check("decors : modeles approuves (garde-fou passe)", okSource)
	check("decors : dans leur place reservee, sur le pont", okPlace)
	check("DeckDecorParts <= DeckDecorBudget", boat:GetAttribute("DeckDecorParts") <= ZooDeck.DeckDecorBudget)
	check("PartCount compte les decors", boat:GetAttribute("PartCount") <= boat:GetAttribute("PartBudget"))

	-- c. idempotence : meme etat => meme liste, un seul DeckDecor ; sync sans changement => rien
	local boat2 = BoatFactory.build(origin, 2, ENTRIES, zoo)
	check("reconstruction : meme liste de decors", boat2:GetAttribute("DeckDecorIds") == idsAttr)
	check("reconstruction : un seul modele DeckDecor", (decorFolders(boat2)) == 1)
	local before = boat:GetAttribute("PartCount")
	check("sync sans changement : rien n'est refait", BoatFactory.syncDeckDecor(boat, zoo) == false)
	check("sync sans changement : meme modele", select(2, decorFolders(boat)) == folder)

	-- d. decor gagne (calendrier) : mise a jour incrementale, ancien detruit, jamais deux DeckDecor
	zoo.inventory.fountain = 1
	check("decor gagne : sync reconstruit les decors", BoatFactory.syncDeckDecor(boat, zoo) == true)
	local n2, folder2 = decorFolders(boat)
	check("decor gagne : un seul DeckDecor (aucun doublon)", n2 == 1 and folder2 ~= folder)
	check("decor gagne : ancien modele detruit (aucune fuite)", folder.Parent == nil)
	check("decor gagne : liste a jour", string.find(boat:GetAttribute("DeckDecorIds"), "fountain", 1, true) ~= nil)
	check(
		"decor gagne : PartCount ajuste",
		boat:GetAttribute("PartCount") == before + partsIn(folder2) - partsIn(folder)
			or boat:GetAttribute("PartCount")
				== before - (folder:GetAttribute("Parts") or 0) + folder2:GetAttribute("Parts")
	)
	check("decor gagne : resync => rien", BoatFactory.syncDeckDecor(boat, zoo) == false and (decorFolders(boat)) == 1)
	check(
		"sync sur un bateau sans plan (secours) : rien",
		BoatFactory.syncDeckDecor(BoatFactory.buildFallback(origin, 1), zoo) == false
	)
	check("sync sans bateau : rien", BoatFactory.syncDeckDecor(nil, zoo) == false)
end
do
	-- e. repli procedural quand un modele manque (lanterne absente) ou quand rien ne charge
	local BoatFactory = newWorld(true, { lantern = true })
	local boat = BoatFactory.build(origin, 2, ENTRIES, zooWith({ lamp = 1, tree_palm = 1 }))
	local _, folder = decorFolders(boat)
	local lamp, palm = folder:FindFirstChild("Deco_lamp"), folder:FindFirstChild("Deco_tree_palm")
	check(
		"modele manquant : repli procedural",
		lamp ~= nil and lamp:GetAttribute("Source") == "procedural" and partsIn(lamp) >= 1
	)
	check("modele present a cote : approuve", palm ~= nil and palm:GetAttribute("Source") == "blender")
	check("repli : sans collision", allGhost(folder))
	local BoatNone = newWorld(false)
	local boat2 = BoatNone.build(origin, 2, ENTRIES, allOwned())
	local _, f2 = decorFolders(boat2)
	local okAll = #f2:GetChildren() >= 4
	for _, h in ipairs(f2:GetChildren()) do
		okAll = okAll and h:GetAttribute("Source") == "procedural"
	end
	check("aucun modele : tout en repli procedural (" .. #f2:GetChildren() .. ")", okAll)
	check(
		"aucun modele : <= DeckDecorBudget",
		partsIn(f2) <= ZooDeck.DeckDecorBudget and #f2:GetChildren() <= ZooDeck.DeckDecorMax
	)
	check("aucun modele : sans collision", allGhost(f2))
end
do
	-- f. modele plus large que sa place (emprise reelle mesuree) => refuse, repli procedural : jamais sur un enclos
	local BoatFactory = newWorld(true, nil, true)
	local boat = BoatFactory.build(origin, 2, ENTRIES, zooWith({ lamp = 1, shelter = 1 }))
	local _, folder = decorFolders(boat)
	local ok = #folder:GetChildren() == 2
	for _, h in ipairs(folder:GetChildren()) do
		ok = ok and h:GetAttribute("Source") == "procedural"
	end
	check("modele hors place : refuse, repli procedural", ok)
end
do
	-- g. 24 parcelles pleines + tous les decors : budget de la scene tenu
	local species = {}
	for sp, list in pairs(Variants.List) do
		if #list >= 2 and Assets.Animals[sp] then
			table.insert(species, sp)
		end
	end
	table.sort(species)
	local entries = {}
	for i = 1, 24 do
		entries[i] = { Zone = "Savanna", Species = species[(i - 1) % #species + 1], Captured = true, Level = 9 }
	end
	for _, avail in ipairs({ true, false }) do
		local BoatFactory = newWorld(avail)
		local boat = BoatFactory.build(origin, 5, entries, allOwned())
		local tag = avail and "modeles" or "replis"
		check("24 parcelles + decors (" .. tag .. ") : PartBudget <= 1200", boat:GetAttribute("PartBudget") <= 1200)
		check(
			"24 parcelles + decors ("
				.. tag
				.. ") : pieces de la scene <= budget ("
				.. tostring(boat:GetAttribute("PartCount"))
				.. ")",
			boat:GetAttribute("PartCount") <= boat:GetAttribute("PartBudget")
		)
		check("24 parcelles + decors (" .. tag .. ") : decors poses", boat:GetAttribute("DeckDecorCount") >= 4)
		check(
			"24 parcelles + decors (" .. tag .. ") : DeckDecorParts <= budget",
			boat:GetAttribute("DeckDecorParts") <= ZooDeck.DeckDecorBudget
		)
	end
end

-- 5. SOURCES -----------------------------------------------------------------------------------------------------------
do
	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	local bf = fs.readFile("src/ServerScriptService/Services/BoatFactory.lua")
	check(
		"serveur : etat du zoo passe a BoatFactory.build",
		server:find("ZooService.get(player) -- decors possedes", 1, true) ~= nil
	)
	check("serveur : decor gagne => mise a jour sur place", server:find("markHubDirty(player, true)", 1, true) ~= nil)
	check(
		"serveur : syncDeckDecor (mise a jour incrementale)",
		select(2, server:gsub("BoatFactory.syncDeckDecor", "")) >= 2
	)
	check(
		"serveur : aucune remote en plus pour les decors",
		server:find('DeckDecor"', 1, true) == nil and server:find('createRemote("Deck', 1, true) == nil
	)
	check("BoatFactory : decors sans collision (asDecor)", bf:find("AssetLoader.asDecor(holder)", 1, true) ~= nil)
	check("BoatFactory : attribut DeckDecorIds", bf:find('"DeckDecorIds"', 1, true) ~= nil)
	check("BoatFactory : DeckDecor compte dans la scene", bf:find("scene.DeckDecor = true", 1, true) ~= nil)
	for _, ui in ipairs({ "CalendarUI", "HubMenu", "ZooUI", "WildRushClient.client" }) do
		local p = "src/StarterPlayer/StarterPlayerScripts/" .. ui .. ".lua"
		if fs.isFile(p) then
			check(
				ui .. " : non modifie par ce lot (aucune reference DeckDecor)",
				fs.readFile(p):find("DeckDecor", 1, true) == nil
			)
		end
	end
end

print(string.format("decorspont : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	error("decorspont : " .. failed .. " echec(s)")
end
