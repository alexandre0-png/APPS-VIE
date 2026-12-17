-- Tests Lune : retours 2 zoo « tous les animaux et variantes dans le meme enclos ».
--  1. Variants.herdOrder : variantes possedees seulement, base d'abord puis rarete croissante.
--  2. ZooHerd (pur) : cellules sans chevauchement pendant toute la promenade (HubScene.wanderStep), corps dans la cloture,
--     plafond MaxPerPen, animaux immobiles dans une cellule trop petite, repartition du budget de pieces, articulation des
--     plus proches, texte du panneau.
--  3. BoatFactory sur le faux serveur : enclos a 3 variantes = 3 animaux aux couleurs distinctes, positions separees,
--     plafond N et « +k », 24 parcelles pleines dans les budgets (scene <= 1200, animaux <= AnimalPartBudget, rigs <=
--     RigMax), repli quand un modele manque, espece non capturee = « ??? » sans animal.
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Variants = require("../src/ReplicatedStorage/WildRush/Variants")
local ZooHerd = require("../src/ReplicatedStorage/WildRush/ZooHerd")
local ZooDeck = require("../src/ReplicatedStorage/WildRush/ZooDeck")
local HubScene = require("../src/ReplicatedStorage/WildRush/HubScene")
local AnimLod = require("../src/ReplicatedStorage/WildRush/AnimLod")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")
local FakeServer = require("./lib/fakeserver")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- 1. ORDRE DES VARIANTES ---------------------------------------------------------------------------------------------------
do
	local ids = Variants.herdOrder(
		{ "Buffalo_Dore", "Zebra_Brun", "Buffalo_Cendre", "Buffalo_Base", "Buffalo_Braise" },
		"Buffalo"
	)
	check(
		"herdOrder : base, puis rarete croissante (Cendre, Dore, Braise)",
		#ids == 4
			and ids[1] == "Buffalo_Base"
			and ids[2] == "Buffalo_Cendre"
			and ids[3] == "Buffalo_Dore"
			and ids[4] == "Buffalo_Braise"
	)
	check("herdOrder : variantes d'une autre espece ignorees", not table.find(ids, "Zebra_Brun"))
	check("herdOrder : rien de possede -> liste vide", #Variants.herdOrder({}, "Buffalo") == 0)
	check("herdOrder : espece inconnue -> liste vide", #Variants.herdOrder({ "X_Base" }, "Nope") == 0)
	local noBase = Variants.herdOrder({ "Zebra_Prisme", "Zebra_Royal" }, "Zebra")
	check("herdOrder : sans la base, la moins rare d'abord", noBase[1] == "Zebra_Royal" and noBase[2] == "Zebra_Prisme")
end

-- 2. ZOOHERD (PUR) -----------------------------------------------------------------------------------------------------------
local function regionArt()
	local s = ZooDeck.PenSize / ZooDeck.PenArt.Span
	local half = ZooDeck.PenArt.Fence * s - ZooDeck.FenceMargin
	return { cx = 0, cz = 0, hx = half, hz = half }
end
local regions = {
	art = regionArt(),
	proc1 = ZooDeck.wanderRect(1, 0),
	proc4 = ZooDeck.wanderRect(4, 0), -- abri : zone raccourcie
}

do
	check("plafond par enclos : 6", ZooHerd.MaxPerPen == 6)
	check("rigs du zoo <= AnimLod.MaxActive", ZooHerd.RigMax <= AnimLod.MaxActive)
	local worst, overlaps, outside, checkedPlans = 0, 0, 0, 0
	for name, region in pairs(regions) do
		for _, radius in ipairs({ 0, 1, 2, 3, 4, 4.5, 5.5 }) do
			for k = 1, ZooHerd.MaxPerPen do
				local plan = ZooHerd.layout(k, radius, region)
				if plan.Fits then
					checkedPlans += 1
					local r = radius * plan.Scale
					local states = {}
					for step = 0, 400 do
						local t, dt = step * 0.37, 0.37
						local pos = {}
						for j, cell in ipairs(plan.Cells) do
							local rect = { cx = 0, cz = 0, hx = cell.hx, hz = cell.hz }
							local dx, dz, _, st = HubScene.wanderStep(states[j], t, dt, j * 7 + k, rect)
							states[j] = st
							local x, z = cell.x + dx, cell.z + dz
							pos[j] = { x, z }
							if
								math.abs(x - region.cx) + r > region.hx + 1e-6
								or math.abs(z - region.cz) + r > region.hz + 1e-6
							then
								outside += 1
							end
						end
						for a = 1, #pos do
							for b = a + 1, #pos do
								local d = math.sqrt((pos[a][1] - pos[b][1]) ^ 2 + (pos[a][2] - pos[b][2]) ^ 2)
								local gap = d - 2 * r
								if gap < ZooHerd.MinGap - 1e-6 then
									overlaps += 1
									worst = math.min(worst, gap)
								end
							end
						end
					end
					check(
						name .. " k=" .. k .. " r=" .. radius .. " : echelle >= MinScale",
						plan.Scale >= ZooHerd.MinScale - 1e-9
					)
				end
			end
		end
	end
	check("plans verifies (" .. checkedPlans .. ")", checkedPlans >= 40)
	check("aucun chevauchement pendant la promenade (ecart < MinGap : " .. overlaps .. ")", overlaps == 0)
	check("corps toujours dans la cloture (" .. outside .. ")", outside == 0)

	-- plafond : 9 variantes voulues -> au plus 6
	local k = ZooHerd.fit(9, 0.5, regions.art)
	check("fit : plafond MaxPerPen (9 voulues -> 6)", k == 6)
	-- animal enorme : un seul (le premier garde sa place)
	check("fit : trop gros pour deux -> 1", (ZooHerd.fit(6, 20, regions.art)) == 1)
	-- grand animal dans un diorama : moins de 6 mais au moins 2, echelle >= MinScale. T8 : la parcelle est 1,4 fois plus
	-- grande (ZooDeck.DeckScale) : rayon d'avant (4) x DeckScale = meme rapport animal / enclos
	local K = ZooDeck.DeckScale
	local kb, pb = ZooHerd.fit(6, 4 * K, regions.art)
	check(
		"fit : grand animal -> moins d'animaux, reduits au plus a MinScale",
		kb >= 2 and kb < 6 and pb.Scale >= ZooHerd.MinScale
	)
	-- sans reduction possible (MinScale = 1) : jamais plus qu'avec reduction
	check("fit : sans reduction, pas plus d'animaux", (ZooHerd.fit(6, 4 * K, regions.art, 1)) <= kb)

	-- immobile si la cellule est trop petite
	local tight = ZooHerd.layout(4, 2.9 * K, regions.art) -- T8 : meme rapport rayon / enclos qu'avant (2,9 dans 15)
	local cell = tight.Cells[1]
	local rect = { cx = 0, cz = 0, hx = cell.hx, hz = cell.hz }
	local x1, z1, _, st = HubScene.wanderStep(nil, 1, 0.1, 3, rect)
	local x2, z2 = HubScene.wanderStep(st, 40, 0.1, 3, rect)
	check(
		"cellule trop petite : animal immobile (wanderStep)",
		cell.hx < HubScene.StillHalf and cell.hz < HubScene.StillHalf and x1 == x2 and z1 == z2
	)

	-- budget de pieces
	local pens = {}
	for i = 1, 24 do
		pens[i] = { Want = 6, Cost = 80 }
	end
	local counts, used = ZooHerd.allocate(pens, ZooHerd.AnimalPartBudget)
	local allOne = true
	for i = 1, 24 do
		allOne = allOne and counts[i] >= 1
	end
	check("budget : 24 enclos x 6 x 80 pieces -> total <= budget (" .. used .. ")", used <= ZooHerd.AnimalPartBudget)
	check("budget : chaque enclos garde son premier animal", allOne)
	local light = {}
	for i = 1, 24 do
		light[i] = { Want = 6, Cost = 10 }
	end
	local c2 = ZooHerd.allocate(light, ZooHerd.AnimalPartBudget)
	check("budget : animaux legers -> 6 par enclos", c2[1] == 6 and c2[24] == 6)
	local mixed = ZooHerd.allocate({ { Want = 1, Cost = 80 }, { Want = 0, Cost = 80 }, { Want = 4, Cost = 30 } }, 150)
	check(
		"budget : repartition tour par tour, rien pour une parcelle sans animal",
		mixed[1] == 1 and mixed[2] == 0 and mixed[3] == 2
	)
	check("budget : pire cas d'avant (24 x 80)", ZooHerd.AnimalPartBudget == 24 * 80)

	-- articulation des plus proches
	local pick = ZooHerd.rigPick(
		{ { x = 0, z = 0 }, { x = 0, z = 50 }, { x = 0, z = 100 }, { x = 5, z = 100 } },
		{ x = 0, z = 110 },
		2
	)
	check("rigPick : les 2 plus proches de la camera", pick[3] and pick[4] and not pick[1] and not pick[2])

	-- panneau
	check(
		"panneau : espece, niveau, compteur",
		ZooHerd.signText("Buffle", "Niv. 3", 3, 9, 0) == "BUFFLE · Niv. 3\nvariantes 3/9"
	)
	check(
		"panneau : +k si des variantes ne sont pas montrees",
		ZooHerd.signText("Buffle", "Niv. 3", 9, 9, 3):find("+3", 1, true) ~= nil
	)
end

-- 3. BOATFACTORY (faux serveur) --------------------------------------------------------------------------------------------
local animalIds = {}
for _, id in pairs(Assets.Animals) do
	animalIds[id] = true
end

-- opts : { approved = true (modele d'animal approuve factice de `parts` pieces), parts, scale = true (reduction reussie),
--   missing = { [espece] = true } (modele absent) }
local function build(entries, opts)
	opts = opts or {}
	local w = FakeServer.new()
	local AssetLoader = w.module("Services/AssetLoader")
	local BoatFactory = w.module("Services/BoatFactory")
	local Inst = w.Instance
	local realClone = AssetLoader.clone
	AssetLoader.clone = function(id)
		if opts.approved and animalIds[id] then
			for species, aid in pairs(Assets.Animals) do
				if aid == id and opts.missing and opts.missing[species] then
					return nil
				end
			end
			local m = Inst.new("Model")
			for i = 1, opts.parts or 40 do
				local p = Inst.new("Part")
				p.Name = "Corps__A7683F"
				p.Size = roblox.Vector3.new(1, 1, 1)
				p.CFrame = roblox.CFrame.new((i % 3) - 1, 0.5, (i % 2) - 0.5)
				p.Color = roblox.Color3.fromRGB(167, 104, 63)
				p.Parent = m
			end
			return m
		end
		if animalIds[id] then
			return nil -- pas de modele : forme procedurale (repli)
		end
		return realClone(id)
	end
	local realGuard = AssetLoader.guard
	AssetLoader.guard = function(model, family, o)
		if family == "Animal" then
			return model, { Reason = model and "ok" or "absent" }
		end
		return realGuard(model, family, o)
	end
	local rigged = 0
	BoatFactory.rigAnimal = function()
		rigged += 1
		return true
	end
	if opts.scale then
		BoatFactory.scaleAnimal = function()
			return true
		end
	end
	local origin = roblox.Vector3.new(0, 160, 0)
	local boat = BoatFactory.build(origin, 2, entries)
	for _, msg in ipairs(w.warnings or {}) do
		if string.find(msg, "variantes", 1, true) then
			print("ECHEC : avertissement " .. msg)
		end
	end
	return boat, rigged
end

local function animalsOf(boat, slot)
	local out = {}
	for _, c in ipairs(boat:GetChildren()) do
		if c:GetAttribute("HubPen") ~= nil and (slot == nil or c:GetAttribute("HubSlot") == slot) then
			table.insert(out, c)
		end
	end
	return out
end

local function penOf(boat, slot)
	for _, c in ipairs(boat:GetChildren()) do
		if c.Name == "Pen" and c:GetAttribute("Slot") == slot then
			return c
		end
	end
	return nil
end

local function colorKey(model)
	local seen, keys = {}, {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and (d.Transparency or 0) < 1 then
			local c = d.Color
			local k = string.format(
				"%d,%d,%d",
				math.floor(c.R * 255 + 0.5),
				math.floor(c.G * 255 + 0.5),
				math.floor(c.B * 255 + 0.5)
			)
			if not seen[k] then
				seen[k] = true
				table.insert(keys, k)
			end
		end
	end
	table.sort(keys)
	return table.concat(keys, ";")
end

local function separated(list)
	-- zones atteignables (centre +- HubWanderHX/HZ, disque de rayon HerdRadius) separees selon X ou selon Z d'au moins MinGap
	for a = 1, #list do
		for b = a + 1, #list do
			local A, B = list[a], list[b]
			local pa, pb = A:GetAttribute("HubPen"), B:GetAttribute("HubPen")
			local rr = A:GetAttribute("HerdRadius") + B:GetAttribute("HerdRadius") + ZooHerd.MinGap - 1e-3
			local gx = math.abs(pa.X - pb.X) - A:GetAttribute("HubWanderHX") - B:GetAttribute("HubWanderHX")
			local gz = math.abs(pa.Z - pb.Z) - A:GetAttribute("HubWanderHZ") - B:GetAttribute("HubWanderHZ")
			if gx < rr and gz < rr then
				return false
			end
		end
	end
	return true
end

-- a. enclos a 3 variantes (repli procedural : aucun modele d'animal), reduction possible
do
	local entries = {
		{
			Zone = "Savanna",
			Species = "Buffalo",
			Captured = true,
			Level = 3,
			VariantIds = { "Buffalo_Base", "Buffalo_Cendre", "Buffalo_Dore" },
		},
		{ Zone = "Savanna", Species = "Zebra", Captured = false, Level = 0 },
	}
	local boat = build(entries, { scale = true })
	local herd = animalsOf(boat, 1)
	check("3 variantes possedees -> 3 animaux dans l'enclos 1 (" .. #herd .. ")", #herd == 3)
	local vids, keys = {}, {}
	for _, a in ipairs(herd) do
		vids[a:GetAttribute("VariantId") or "?"] = true
		keys[colorKey(a)] = true
	end
	local nv, nk = 0, 0
	for _ in pairs(vids) do
		nv += 1
	end
	for _ in pairs(keys) do
		nk += 1
	end
	check("3 animaux : 3 variantes differentes", nv == 3 and vids.Buffalo_Base and vids.Buffalo_Dore)
	check("3 animaux : couleurs distinctes (" .. nk .. ")", nk == 3)
	check("3 animaux : positions separees (cellules disjointes)", separated(herd))
	local seeds = {}
	for _, a in ipairs(herd) do
		seeds[a:GetAttribute("HubSeed")] = true
	end
	local ns = 0
	for _ in pairs(seeds) do
		ns += 1
	end
	check("3 animaux : promenades differentes (graines)", ns == 3)
	local labels = 0
	for _, a in ipairs(herd) do
		local g = a:FindFirstChild("HerdLabel")
		local t = g and g:FindFirstChildOfClass("TextLabel")
		local v = Variants.get(a:GetAttribute("VariantId"))
		if t and v and t.Text == v.Name and g.MaxDistance == ZooHerd.LabelMaxDistance then
			labels += 1
		end
	end
	check("etiquette discrete par animal (nom de la variante)", labels == 3)
	local pen = penOf(boat, 1)
	local sign = pen:FindFirstChild("PenLabel"):FindFirstChildOfClass("TextLabel")
	check(
		"panneau : BUFFLE + compteur variantes 3/9",
		sign.Text:find("BUFFLE", 1, true) ~= nil and sign.Text:find("variantes 3/9", 1, true) ~= nil
	)
	check(
		"champs de donnees de l'enclos (HerdShown, VariantsOwned, VariantsTotal)",
		pen:GetAttribute("HerdShown") == 3
			and pen:GetAttribute("VariantsOwned") == 3
			and pen:GetAttribute("VariantsTotal") == 9
	)
	check(
		"espece non capturee : enclos ??? sans animal",
		#animalsOf(boat, 2) == 0 and penOf(boat, 2):GetAttribute("Kind") == "locked"
	)
	check("scene toujours dans son budget", boat:GetAttribute("PartCount") <= boat:GetAttribute("PartBudget"))
end

-- b. sans reduction (le faux moteur n'a pas ScaleTo) : moins d'animaux peut-etre, jamais de chevauchement
do
	local entries = {
		{
			Zone = "Savanna",
			Species = "Buffalo",
			Captured = true,
			Level = 1,
			VariantIds = { "Buffalo_Base", "Buffalo_Cendre", "Buffalo_Dore" },
		},
	}
	local boat = build(entries, {})
	local herd = animalsOf(boat, 1)
	check("reduction impossible : au moins le premier animal", #herd >= 1 and #herd <= 3)
	check("reduction impossible : toujours separes", separated(herd))
	local pen = penOf(boat, 1)
	check("reduction impossible : +k coherent", pen:GetAttribute("HerdHidden") == 3 - #herd)
end

-- c. plafond N : 9 variantes possedees -> 6 au plus, « +k » sur le panneau
do
	local all = {}
	for _, v in ipairs(Variants.List.Zebra) do
		table.insert(all, v.Id)
	end
	local entries = {
		{
			Zone = "Savanna",
			Species = "Zebra",
			Captured = true,
			Level = 2,
			VariantIds = Variants.herdOrder(all, "Zebra"),
		},
	}
	local boat = build(entries, { scale = true, approved = true, parts = 10 })
	local herd = animalsOf(boat, 1)
	local pen = penOf(boat, 1)
	local sign = pen:FindFirstChild("PenLabel"):FindFirstChildOfClass("TextLabel")
	check("plafond : au plus 6 animaux (" .. #herd .. ")", #herd <= ZooHerd.MaxPerPen and #herd >= 2)
	check("plafond : HerdHidden = 9 - montres", pen:GetAttribute("HerdHidden") == 9 - #herd)
	check("plafond : « +k » sur le panneau", sign.Text:find("+" .. (9 - #herd), 1, true) ~= nil)
	local ids = string.split(pen:GetAttribute("HerdIds"), ",")
	check("plafond : ordre base puis rarete croissante", ids[1] == "Zebra_Base" and #ids == #herd)
	check("plafond : separes", separated(herd))
end

-- d. 24 parcelles pleines (toutes les variantes, modeles approuves lourds) : budgets tenus, rigs bornes
do
	local species = {}
	for sp, list in pairs(Variants.List) do
		if #list >= 6 and Assets.Animals[sp] then
			table.insert(species, sp)
		end
	end
	table.sort(species)
	local entries = {}
	for i = 1, 24 do
		local sp = species[(i - 1) % #species + 1]
		local ids = {}
		for _, v in ipairs(Variants.List[sp]) do
			table.insert(ids, v.Id)
		end
		entries[i] =
			{ Zone = "Savanna", Species = sp, Captured = true, Level = 9, VariantIds = Variants.herdOrder(ids, sp) }
	end
	local boat, rigged = build(entries, { scale = true, approved = true, parts = 80 })
	check("24 parcelles : especes de test (" .. #species .. ")", #species >= 4)
	check(
		"24 parcelles : budget de la scene <= 1200",
		ZooDeck.partBudget(24) <= 1200 and boat:GetAttribute("PartBudget") <= 1200
	)
	check(
		"24 parcelles : pieces de la scene <= budget",
		boat:GetAttribute("PartCount") <= boat:GetAttribute("PartBudget")
	)
	check(
		"24 parcelles : pieces d'animaux <= AnimalPartBudget (" .. tostring(boat:GetAttribute("AnimalParts")) .. ")",
		boat:GetAttribute("AnimalParts") <= ZooHerd.AnimalPartBudget and boat:GetAttribute("AnimalParts") > 0
	)
	local all = animalsOf(boat)
	local perPen = {}
	for _, a in ipairs(all) do
		local s = a:GetAttribute("HubSlot")
		perPen[s] = (perPen[s] or 0) + 1
	end
	local okPens = true
	for i = 1, 24 do
		okPens = okPens and (perPen[i] or 0) >= 1 and (perPen[i] or 0) <= ZooHerd.MaxPerPen
	end
	check("24 parcelles : 1 a 6 animaux par enclos", okPens)
	local sep = true
	for i = 1, 24 do
		sep = sep and separated(animalsOf(boat, i))
	end
	check("24 parcelles : animaux separes dans chaque enclos", sep)
	check("24 parcelles : animaux = attribut ZooAnimals", boat:GetAttribute("ZooAnimals") == #all)
	check(
		"24 parcelles : rigs <= RigMax (" .. rigged .. ")",
		rigged <= ZooHerd.RigMax and boat:GetAttribute("ZooRigs") == rigged and rigged > 0
	)
	local rigs = 0
	for _, a in ipairs(all) do
		if a:GetAttribute("ZooRig") then
			rigs += 1
		end
	end
	check("24 parcelles : les autres animaux non articules (pose figee)", rigs == rigged and #all > rigged)
end

-- e. repli : modele manquant (forme procedurale), ids invalides ignores, aucune variante possedee -> base
do
	local entries = {
		{
			Zone = "Savanna",
			Species = "Buffalo",
			Captured = true,
			Level = 3,
			VariantIds = { "Buffalo_Base", "Nope_Base", "Zebra_Royal", "Buffalo_Dore", "Buffalo_Dore" },
		},
		{ Zone = "Savanna", Species = "Zebra", Captured = true, Level = 1, VariantIds = {} },
	}
	local boat = build(entries, { scale = true, approved = true, parts = 20, missing = { Buffalo = true } })
	local herd = animalsOf(boat, 1)
	local procedural = true
	for _, a in ipairs(herd) do
		procedural = procedural and a:GetAttribute("ZooSource") == "procedural"
	end
	check("modele manquant : animaux en forme procedurale", #herd == 2 and procedural)
	check("ids invalides, d'une autre espece ou en double : ignores", penOf(boat, 1):GetAttribute("VariantsOwned") == 2)
	local zebra = animalsOf(boat, 2)
	check(
		"aucune variante possedee : la base seule, compteur 0/9",
		#zebra == 1
			and zebra[1]:GetAttribute("VariantId") == "Zebra_Base"
			and penOf(boat, 2):GetAttribute("VariantsOwned") == 0
	)
	check(
		"modele manquant : jamais articule",
		(function()
			for _, a in ipairs(herd) do
				if a:GetAttribute("ZooRig") then
					return false
				end
			end
			return true
		end)()
	)
end

print(string.format("zoovariantes : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
