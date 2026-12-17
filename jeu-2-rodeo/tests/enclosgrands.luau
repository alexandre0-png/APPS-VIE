--!nocheck
-- Tests Lune : ENCLOS GRANDS (T8, retours v112 « quand toutes les variantes seront dans les enclos, ce sera trop sature :
-- soit on reduit la taille des animaux, soit les enclos grandissent, en fonction de leur taille ») et T4 cote bateau.
-- Voir obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-ENCLOS-GRANDS.md.
--  1. classes de taille : table des rayons au sol = manifestes des modeles approuves ; classes ordonnees ; cotes ;
--  2. capacite : chaque espece montre 6 variantes (petit, moyen, grand) ou au moins 4 (geant) a >= 70 % dans SON enclos ;
--  3. grille : enclos de classe dans leur parcelle, cloture avant alignee, aucun chevauchement, pont assez large ;
--  4. faux serveur : 24 parcelles pleines avec 6 variantes de la plus grande espece (modeles a l'emprise reelle) : aucun
--     chevauchement, aucun debordement de cloture, taille >= 70 %, « +k », budgets ; 24 especes de toutes les classes ;
--  5. zones de clic (PenSelect / PenPickRules) proportionnelles au cote de l'enclos, jamais chevauchantes ;
--  6. camera du zoo : tout le bateau a l'ecran sur 4 ecrans ; verdicts HubDiag ;
--  7. T4 : aucune etiquette NOUVEAU posee dans les enclos par le serveur ni par PenSelect.
-- RENDU JAMAIS VU : tables, boites et faux Instances, pas l'image de Studio.
local process = require("@lune/process")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local ZooDeck = require("../src/ReplicatedStorage/WildRush/ZooDeck")
local ZooHerd = require("../src/ReplicatedStorage/WildRush/ZooHerd")
local Variants = require("../src/ReplicatedStorage/WildRush/Variants")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")
local Hub = require("../src/ReplicatedStorage/WildRush/Hub")
local HubScene = require("../src/ReplicatedStorage/WildRush/HubScene")
local HubCamera = require("../src/ReplicatedStorage/WildRush/HubCamera")
local CameraRig = require("../src/ReplicatedStorage/WildRush/CameraRig")
local PenPickRules = require("../src/ReplicatedStorage/WildRush/PenPickRules")
local RenderDiag = require("../src/StarterPlayer/StarterPlayerScripts/RenderDiag")
local FakeServer = require("./lib/fakeserver")

local passed, failed = 0, 0
local function check(name: string, cond: any)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local K = ZooDeck.DeckScale
local EPS = 1e-6

-- 1. CLASSES DE TAILLE -----------------------------------------------------------------------------------------------------
-- Rayon au sol d'un animal du zoo d'apres son manifeste : hauteur de jeu (>= 2,8), plus grande dimension horizontale
-- ramenee a AnimalMaxLen (garde-fou Animal), pivot au centre de la boite : distance au coin le plus loin.
local manifestRadius = {}
do
	local key = {
		hippopotamus = "Hippo",
		snowpanther = "SnowPanther",
		arcticfox = "ArcticFox",
		kingpenguin = "KingPenguin",
		emperorpenguin = "EmperorPenguin",
		muskox = "MuskOx",
		snowowl = "SnowOwl",
		polarbear = "PolarBear",
		chinesedragon = "ChineseDragon",
	}
	local dirs = {}
	for _, sub in ipairs(fs.readDir("art/out")) do
		if sub ~= "models" and sub ~= "models_iles" and sub ~= "preview" and fs.isDir("art/out/" .. sub) then
			table.insert(dirs, "art/out/" .. sub)
		end
	end
	table.sort(dirs)
	table.insert(dirs, "art/out/models_iles")
	table.insert(dirs, "art/out/models")
	for _, dir in ipairs(dirs) do
		local files = fs.readDir(dir)
		table.sort(files)
		for _, file in ipairs(files) do
			if file:match("^manifest_.*%.json$") then
				local data = serde.decode("json", fs.readFile(dir .. "/" .. file))
				for name, v in pairs(data) do
					local short = name:gsub("^animal_", "")
					local species = key[short] or (short:sub(1, 1):upper() .. short:sub(2))
					local h = Assets.AnimalHeight[species]
					if h and name:match("^animal_") and not manifestRadius[species] then
						h = math.max(h, Assets.MinAnimalHeight)
						local len = (v.max[2] - v.min[2]) / v.height
						local wid = (v.max[1] - v.min[1]) / v.height
						local f = h
						if math.max(len, wid) * f > ZooDeck.AnimalMaxLen then
							f = ZooDeck.AnimalMaxLen / math.max(len, wid)
						end
						manifestRadius[species] = math.sqrt((len * f / 2) ^ 2 + (wid * f / 2) ^ 2)
					end
				end
			end
		end
	end
end

do
	local classes = ZooDeck.SizeClasses
	local ordered = #classes == 4
	for i = 2, #classes do
		ordered = ordered and classes[i].MaxRadius > classes[i - 1].MaxRadius and classes[i].Pen >= classes[i - 1].Pen
	end
	check("classes : petit < moyen < grand < geant (rayon et cote croissants)", ordered)
	check(
		"classes : cotes 17 / 19 / 21 / 21, aucun au-dela de la parcelle",
		classes[1].Pen == 17
			and classes[2].Pen == 19
			and math.abs(classes[3].Pen - ZooDeck.PenSize) < EPS
			and math.abs(classes[4].Pen - ZooDeck.PenSize) < EPS
	)
	check(
		"classes : tous les enclos plus grands qu'avant (15)",
		classes[1].Pen > ZooDeck.BasePenSize and ZooDeck.PenSize > ZooDeck.BasePenSize
	)
	check("parcelle = 15 x DeckScale (21)", math.abs(ZooDeck.PenSize - 15 * K) < EPS and math.abs(K - 1.4) < EPS)
	check("longueur max des animaux du zoo inchangee (9 = 15 - 6)", ZooDeck.AnimalMaxLen == 9)
	check("plancher de taille d'affichage 70 % (avant 50 %)", math.abs(ZooHerd.MinScale - 0.7) < EPS)

	local seen, bad, missing = 0, {}, {}
	for species, r in pairs(manifestRadius) do
		seen += 1
		local t = ZooDeck.ZooRadius[species]
		-- la table est arrondie au 0,05 superieur : jamais plus petite que le vrai rayon, jamais 0,05 de trop
		if type(t) ~= "number" or t < r - 1e-6 or t > r + 0.05 + 1e-6 then
			table.insert(bad, string.format("%s %.2f/%s", species, r, tostring(t)))
		end
	end
	for species in pairs(Assets.AnimalHeight) do
		if not manifestRadius[species] and species ~= "LionAncestral" then
			table.insert(missing, species)
		end
	end
	table.sort(bad)
	check("manifestes lus (>= 60 especes : " .. seen .. ")", seen >= 60)
	check("rayons de ZooDeck.ZooRadius = manifestes (" .. table.concat(bad, ", ") .. ")", #bad == 0)
	check("toutes les especes du jeu ont un rayon (" .. table.concat(missing, ",") .. ")", #missing == 0)
	local extra = {}
	for species in pairs(ZooDeck.ZooRadius) do
		if not manifestRadius[species] then
			table.insert(extra, species)
		end
	end
	check("aucun rayon orphelin (" .. table.concat(extra, ",") .. ")", #extra == 0)

	local count = { S = 0, M = 0, L = 0, G = 0 }
	for species in pairs(ZooDeck.ZooRadius) do
		local c = ZooDeck.sizeClass(species)
		count[c.Id] += 1
	end
	check(
		string.format("classes peuplees (S %d, M %d, L %d, G %d)", count.S, count.M, count.L, count.G),
		count.S > 0 and count.M > 0 and count.L > 0 and count.G > 0
	)
	check("exemples : flamant petit, zebre moyen, guepard grand", ZooDeck.sizeClass("Flamingo").Id == "S")
	check("exemples : zebre moyen", ZooDeck.sizeClass("Zebra").Id == "M")
	check("exemples : guepard grand", ZooDeck.sizeClass("Cheetah").Id == "L")
	check("exemples : buffle, elephant, vautour geants", ZooDeck.sizeClass("Buffalo").Id == "G")
	check("espece inconnue : classe de repli (grand enclos)", ZooDeck.sizeClass("Nope").Id == ZooDeck.FallbackClass)
	check("entree absurde sans erreur", ZooDeck.sizeClass(nil).Pen > 0 and ZooDeck.penSizeOf(nil) == ZooDeck.PenSize)
	check(
		"parcelle ??? : cote de la parcelle (ne revele pas la taille de l'espece)",
		ZooDeck.penSizeOf({ Species = "Flamingo", Captured = false }) == ZooDeck.PenSize
	)
	check(
		"enclos capture : cote de sa classe",
		ZooDeck.penSizeOf({ Species = "Flamingo", Captured = true, Level = 1 }) == 17
			and ZooDeck.penSizeOf({ Species = "Zebra", Captured = true, Level = 1 }) == 19
	)
end

-- 2. CAPACITE PAR ESPECE (meme calcul que BoatFactory.growHerds) ---------------------------------------------------------
-- Zone du corps d'un diorama au niveau 9 (bande arriere des stades retiree) ; si elle fait perdre un animal, l'enclos
-- entier (StageBandShared). Enclos procedural (repli) : interieur de la cloture hors abri.
local function capacity(species, procedural)
	local side = ZooDeck.sizeClass(species).Pen
	local r = ZooDeck.ZooRadius[species]
	local k, plan
	if procedural then
		k, plan = ZooHerd.fit(6, r, ZooDeck.wanderRect(9, 0, side))
	else
		local s = ZooDeck.penArtScale(side, side)
		k, plan = ZooHerd.fit(6, r, ZooDeck.penArtRegion(s, 9))
		if k < 6 then
			local kf, pf = ZooHerd.fit(6, r, ZooDeck.penArtRegion(s, 0))
			if kf > k then
				k, plan = kf, pf
			end
		end
	end
	return k, plan, side
end

local beforeAfter = {}
do
	local low, scaleBad = {}, {}
	local shown6, shown4 = 0, 0
	for species in pairs(ZooDeck.ZooRadius) do
		local c = ZooDeck.sizeClass(species)
		local k, plan = capacity(species, false)
		local need = c.Id == "G" and 4 or 6
		if k < need then
			table.insert(low, species .. " " .. k)
		end
		if k >= 2 and plan.Scale < ZooHerd.MinScale - 1e-9 then
			table.insert(scaleBad, species)
		end
		if k >= 6 then
			shown6 += 1
		elseif k >= 4 then
			shown4 += 1
		end
		-- avant T8 (parcelle 15, plancher 50 %) : pour la documentation et le bilan
		local s0 = ZooDeck.penArtScale(15, 15)
		local k0, p0 = ZooHerd.fit(6, ZooDeck.ZooRadius[species], ZooDeck.penArtRegion(s0, 9), 0.5)
		beforeAfter[species] = { k0, p0.Scale, k, plan.Scale }
	end
	table.sort(low)
	check("capacite : 6 variantes (petit / moyen / grand), >= 4 (geant) : " .. table.concat(low, ", "), #low == 0)
	check("capacite : toujours >= 70 % quand plusieurs animaux (" .. table.concat(scaleBad, ",") .. ")", #scaleBad == 0)
	check(string.format("capacite : %d especes a 6, %d a 4-5", shown6, shown4), shown6 >= 35 and shown6 + shown4 >= 65)
	local buf = beforeAfter.Buffalo
	check(
		string.format(
			"buffle : avant %d a %.0f %%, apres %d a %.0f %% (moins reduit)",
			buf[1],
			buf[2] * 100,
			buf[3],
			buf[4] * 100
		),
		buf[4] >= 0.7 and buf[4] > buf[2]
	)
	-- enclos procedural de repli : jamais sous 70 %, au moins le premier animal
	local procBad = {}
	for species in pairs(ZooDeck.ZooRadius) do
		local k, plan = capacity(species, true)
		if k < 1 or (k >= 2 and plan.Scale < ZooHerd.MinScale - 1e-9) then
			table.insert(procBad, species)
		end
	end
	check("repli procedural : >= 70 % ou un seul animal (" .. table.concat(procBad, ",") .. ")", #procBad == 0)
end

-- 3. GRILLE : enclos de classe dans leur parcelle ---------------------------------------------------------------------------
local mixedSpecies = { "Flamingo", "Zebra", "Cheetah", "Buffalo", "Vulture", "Giraffe" }
do
	local inside, aligned, noOverlap, onDeck = true, true, true, true
	local fronts = {}
	local boxes = {}
	for i = 1, ZooDeck.MaxPens do
		local sp = mixedSpecies[(i - 1) % #mixedSpecies + 1]
		local entry = { Zone = "Savanna", Species = sp, Captured = true, Level = 9 }
		local side = ZooDeck.penSizeOf(entry)
		local px, pz = ZooDeck.penCenter(i)
		local ox, oz = ZooDeck.penOffset(side)
		local cx, cz = px + ox, pz + oz
		-- enclos (poteaux 0,8 compris) dans la parcelle
		local h = side / 2 + 0.4
		inside = inside
			and cx - h >= px - ZooDeck.PenHalf - 0.4 - EPS
			and cx + h <= px + ZooDeck.PenHalf + 0.4 + EPS
			and cz - h >= pz - ZooDeck.PenHalf - 0.4 - EPS
			and cz + h <= pz + ZooDeck.PenHalf + 0.4 + EPS
		-- panneau (cloture avant + 0,6) aligne sur la rangee
		local row = math.floor((i - 1) / 3)
		local front = cz + side / 2
		fronts[row] = fronts[row] or front
		aligned = aligned and math.abs(fronts[row] - front) < EPS
		-- boite de l'enclos avec son panneau (devant) : jamais sur un voisin
		local specs = ZooDeck.penPlan(entry, true, side)
		local b = { math.huge, math.huge, -math.huge, -math.huge }
		for _, s in ipairs(specs) do
			b[1] = math.min(b[1], cx + s.P[1] - s.S[1] / 2)
			b[2] = math.min(b[2], cz + s.P[3] - s.S[3] / 2)
			b[3] = math.max(b[3], cx + s.P[1] + s.S[1] / 2)
			b[4] = math.max(b[4], cz + s.P[3] + s.S[3] / 2)
		end
		for _, o in ipairs(boxes) do
			if b[1] < o[3] + 1 and o[1] < b[3] + 1 and b[2] < o[4] + 1 and o[2] < b[4] + 1 then
				noOverlap = false
			end
		end
		table.insert(boxes, b)
		-- pont : entre la rambarde (27,2 x K) et l'allee de bord (2,7 x K) des deux cotes
		onDeck = onDeck and math.abs(cx) + h <= (27.2 - 2.2) * K
	end
	check("grille : chaque enclos dans sa parcelle", inside)
	check("grille : clotures avant (panneaux) alignees par rangee", aligned)
	check("grille : aucun enclos (panneau compris) a moins d'1 stud d'un autre", noOverlap)
	check("grille : enclos dans le pont (allee de bord gardee)", onDeck)
	check(
		"grille : pas de rangee et colonnes a l'echelle (23,8)",
		math.abs(ZooDeck.RowPitch - 17 * K) < EPS and math.abs(ZooDeck.Columns[3] - 17 * K) < EPS
	)
	-- decors gagnes : places sur le pont, jamais sur une parcelle
	local okSlots = true
	for rows = ZooDeck.MinRows, ZooDeck.MaxRows do
		for _, s in ipairs(ZooDeck.deckDecorSlots(rows)) do
			for i = 1, rows * 3 do
				local px, pz = ZooDeck.penCenter(i)
				local H = ZooDeck.PenHalf + 0.4
				if math.abs(s.x - px) < s.hx + H and math.abs(s.z - pz) < s.hz + H then
					okSlots = false
				end
			end
			okSlots = okSlots and math.abs(s.x) + s.hx <= 27.2 * K
		end
	end
	check("decors gagnes : places hors parcelles, avant la rambarde (toutes rangees)", okSlots)
	-- abri, mare, arbres et stades d'un enclos procedural de chaque cote : dans la cloture
	local okProc = true
	for _, side in ipairs({ 17, 19, 21, 15 }) do
		for _, sp in
			ipairs(ZooDeck.penPlan({ Zone = "Jungle", Species = "Zebra", Captured = true, Level = 9 }, true, side))
		do
			if sp.N ~= "Sign" and sp.N ~= "SignPost" and sp.N ~= "Padlock" then
				okProc = okProc
					and math.abs(sp.P[1]) + sp.S[1] / 2 <= side / 2 + 0.6
					and math.abs(sp.P[3]) + sp.S[3] / 2 <= side / 2 + 0.6
			end
		end
		for lv = 1, 9 do
			for _, it in ipairs(ZooDeck.penStagePlan(lv, false, nil, side)) do
				okProc = okProc and math.abs(it.x) + it.Half[1] <= side / 2 and math.abs(it.z) + it.Half[2] <= side / 2
			end
		end
		local r = ZooDeck.wanderRect(9, 0, side)
		local wall = -5.2 * side / 15 + 1.8
		okProc = okProc and r.cz - r.hz >= wall + 0.2 - EPS and r.cx + r.hx <= side / 2 - ZooDeck.FenceMargin + EPS
	end
	check("enclos procedural : elements, stades et promenade dans la cloture, hors abri (17/19/21/15)", okProc)
	check(
		"budget : enclos procedural le plus riche <= PenBudget a toutes les tailles",
		#ZooDeck.penPlan({ Zone = "Savanna", Species = "Buffalo", Captured = true, Level = 9 }, true, 17)
				+ ZooDeck.stageParts(9)
			<= ZooDeck.PenBudget
	)
	check("budget de la scene inchange : partBudget(24) <= 1200", ZooDeck.partBudget(24) <= 1200)
	check(
		"grille Hub.penOffset = ZooDeck.penCenter (derniere parcelle)",
		select(2, Hub.penOffset(24)) == select(2, ZooDeck.penCenter(24))
	)
end

-- 4. FAUX SERVEUR : 24 PARCELLES PLEINES ------------------------------------------------------------------------------
-- Modele d'animal factice a l'EMPRISE REELLE de l'espece (rayon ZooDeck.ZooRadius, boite L x W centree sur le pivot),
-- `parts` pieces ; reduction simulee : l'echelle demandee est gardee dans l'attribut TestScale.
local function footprint(species)
	local r = ZooDeck.ZooRadius[species]
	-- boite allongee 2:1 de meme demi-diagonale (le rayon est ce qui compte pour les cellules)
	local hl = r * 2 / math.sqrt(5)
	return 2 * hl, hl
end

local animalIds = {}
for _, id in pairs(Assets.Animals) do
	animalIds[id] = true
end

local function build(entries, opts)
	opts = opts or {}
	local w = FakeServer.new()
	local AssetLoader = w.module("Services/AssetLoader")
	local BoatFactory = w.module("Services/BoatFactory")
	local Inst = w.Instance
	local realClone = AssetLoader.clone
	local speciesOf = {}
	for sp, aid in pairs(Assets.Animals) do
		speciesOf[aid] = sp
	end
	-- enclos-dioramas factices (une piece, mise a la cible par le faux garde-fou, comme tests/artwiring.luau)
	local penIds = {}
	for _, id in pairs(Assets.PenState or {}) do
		penIds[id] = true
	end
	for _, set in pairs(Assets.PenBiome or {}) do
		for _, id in pairs(set) do
			penIds[id] = true
		end
	end
	AssetLoader.clone = function(id)
		if animalIds[id] then
			local sp = speciesOf[id]
			local L, W = footprint(sp)
			local m = Inst.new("Model")
			for i = 1, opts.parts or 40 do
				local p = Inst.new("Part")
				p.Name = "Corps__A7683F"
				if i <= 2 then
					-- deux coins opposes : la boite englobante vaut L x W
					local s = i == 1 and -1 or 1
					p.Size = roblox.Vector3.new(0.2, 1, 0.2)
					p.CFrame = roblox.CFrame.new(s * (W / 2 - 0.1), 0.5, s * (L / 2 - 0.1))
				else
					p.Size = roblox.Vector3.new(0.2, 0.2, 0.2)
					p.CFrame = roblox.CFrame.new(0, 0.5, ((i % 5) - 2) * L / 6)
				end
				p.Color = roblox.Color3.fromRGB(167, 104, 63)
				p.Parent = m
			end
			return m
		end
		if opts.procedural then
			return nil -- aucun modele de decor : enclos proceduraux (boites de selection mesurables)
		end
		if penIds[id] then
			local m = Inst.new("Model")
			local p = Inst.new("Part")
			p.Name = "Sol__A7683F"
			p.Size = roblox.Vector3.new(1, 1, 1)
			p.Parent = m
			m:SetAttribute("FakePen", true)
			return m
		end
		return realClone(id)
	end
	local realGuard = AssetLoader.guard
	AssetLoader.guard = function(model, family, o)
		if family == "Animal" then
			return model, { Reason = model and "ok" or "absent" }
		end
		if model and model:GetAttribute("FakePen") then
			local t = o and o.Target or 1
			local p = model:GetChildren()[1]
			p.Size = roblox.Vector3.new(t, t * 0.1, t)
			p.CFrame = roblox.CFrame.new(0, p.Size.Y / 2, 0)
			return model, { Reason = "ok" }
		end
		return realGuard(model, family, o)
	end
	BoatFactory.rigAnimal = function()
		return true
	end
	BoatFactory.scaleAnimal = function(model, f)
		model:SetAttribute("TestScale", f)
		return true
	end
	local boat = BoatFactory.build(roblox.Vector3.new(0, 160, 0), 2, entries)
	return boat, w
end

local function childrenWhere(boat, fn)
	local out = {}
	for _, c in ipairs(boat:GetChildren()) do
		if fn(c) then
			table.insert(out, c)
		end
	end
	return out
end

-- Verifie un bateau : par enclos, animaux separes, dans la cloture, echelle >= 70 %, compteur +k.
local function audit(boat, tag)
	local pens = childrenWhere(boat, function(c)
		return c.Name == "Pen"
	end)
	local animals = childrenWhere(boat, function(c)
		return c:GetAttribute("HubPen") ~= nil
	end)
	local bySlot = {}
	for _, a in ipairs(animals) do
		local s = a:GetAttribute("HubSlot")
		bySlot[s] = bySlot[s] or {}
		table.insert(bySlot[s], a)
	end
	local overlap, outside, small, counter, sizes = 0, 0, 0, true, true
	for _, pen in ipairs(pens) do
		local slot = pen:GetAttribute("Slot")
		local herd = bySlot[slot] or {}
		local c = pen:GetAttribute("Center")
		local side = pen:GetAttribute("PenSide")
		local species = pen:GetAttribute("Species")
		if pen:GetAttribute("Kind") == "animal" then
			sizes = sizes
				and math.abs(side - ZooDeck.sizeClass(species).Pen) < EPS
				and pen:GetAttribute("SizeClass") == ZooDeck.sizeClass(species).Id
		end
		local scale = pen:GetAttribute("PenScale")
		local fence = scale and ZooDeck.PenArt.Fence * scale or side / 2
		local lim = fence - ZooDeck.FenceMargin + 1e-3
		for i, a in ipairs(herd) do
			local p, r = a:GetAttribute("HubPen"), a:GetAttribute("HerdRadius")
			local hx, hz = a:GetAttribute("HubWanderHX"), a:GetAttribute("HubWanderHZ")
			-- un animal seul garde la promenade d'avant (demi-longueur, ZooDeck.penArtWander / wanderRect, tests zoodeck)
			if #herd >= 2 and (math.abs(p.X - c.X) + hx + r > lim or math.abs(p.Z - c.Z) + hz + r > lim) then
				outside += 1
			end
			local f = a:GetAttribute("TestScale")
			if #herd >= 2 and (f == nil or f < ZooHerd.MinScale - 1e-9) then
				small += 1
			end
			for j = i + 1, #herd do
				local b = herd[j]
				local pb = b:GetAttribute("HubPen")
				local rr = r + b:GetAttribute("HerdRadius") + ZooHerd.MinGap - 1e-3
				local gx = math.abs(p.X - pb.X) - hx - b:GetAttribute("HubWanderHX")
				local gz = math.abs(p.Z - pb.Z) - hz - b:GetAttribute("HubWanderHZ")
				if gx < rr and gz < rr then
					overlap += 1
				end
			end
		end
		if pen:GetAttribute("Kind") == "animal" then
			local shown, hidden = pen:GetAttribute("HerdShown"), pen:GetAttribute("HerdHidden")
			local owned = pen:GetAttribute("VariantsOwned")
			local sign = pen:FindFirstChild("PenLabel")
			local text = sign and sign:FindFirstChildOfClass("TextLabel")
			counter = counter
				and shown == #herd
				and hidden == owned - shown
				and (hidden == 0 or (text ~= nil and text.Text:find("+" .. hidden, 1, true) ~= nil))
		end
	end
	check(tag .. " : aucun chevauchement entre animaux (" .. overlap .. ")", overlap == 0)
	check(tag .. " : aucun corps hors de la cloture (" .. outside .. ")", outside == 0)
	check(tag .. " : taille d'affichage >= 70 % (" .. small .. ")", small == 0)
	check(tag .. " : compteur « +k » = possedees - montrees", counter)
	check(tag .. " : cote et classe de chaque enclos (attributs PenSide / SizeClass)", sizes)
	check(
		tag .. " : pieces de la scene <= budget <= 1200",
		boat:GetAttribute("PartCount") <= boat:GetAttribute("PartBudget") and boat:GetAttribute("PartBudget") <= 1200
	)
	check(
		tag .. " : pieces d'animaux <= AnimalPartBudget",
		boat:GetAttribute("AnimalParts") <= ZooHerd.AnimalPartBudget and boat:GetAttribute("AnimalParts") > 0
	)
	check(tag .. " : animaux articules <= RigMax", boat:GetAttribute("ZooRigs") <= ZooHerd.RigMax)
	check(tag .. " : echelle du pont publiee", boat:GetAttribute("DeckScale") == K)
	-- T4 : aucune etiquette NOUVEAU dans les enclos (seulement le nom discret de la variante)
	local nouveau = false
	for _, d in ipairs(boat:GetDescendants()) do
		if d.ClassName == "TextLabel" and type(d.Text) == "string" and d.Text:find("NOUVEAU", 1, true) then
			nouveau = true
		end
	end
	check(tag .. " : T4, aucune etiquette NOUVEAU sur le bateau", not nouveau)
	return bySlot, pens
end

local function allVariants(species)
	local ids = {}
	for _, v in ipairs(Variants.List[species] or {}) do
		table.insert(ids, v.Id)
	end
	return Variants.herdOrder(ids, species)
end

-- a. 24 parcelles de la plus grande espece qui a au moins 6 variantes, 6 variantes chacune
do
	local big, br = nil, -1
	for species, r in pairs(ZooDeck.ZooRadius) do
		if #(Variants.List[species] or {}) >= 6 and Assets.Animals[species] and r > br then
			big, br = species, r
		end
	end
	check("plus grande espece a 6 variantes trouvee (" .. tostring(big) .. ", r = " .. br .. ")", big ~= nil)
	local entries = {}
	for i = 1, 24 do
		local ids = allVariants(big)
		entries[i] = {
			Zone = "Savanna",
			Species = big,
			Captured = true,
			Level = 9,
			VariantIds = table.move(ids, 1, 6, 1, {}),
		}
	end
	local boat = build(entries, { parts = 10 })
	local bySlot = audit(boat, "24 x " .. big)
	local minShown, dioramas = 99, 0
	for i = 1, 24 do
		minShown = math.min(minShown, #(bySlot[i] or {}))
	end
	for _, c in ipairs(boat:GetChildren()) do
		if c.Name == "Pen" and c:GetAttribute("PenSource") == "blender" then
			dioramas += 1
		end
	end
	check("24 x " .. big .. " : 24 enclos-dioramas (chemin principal)", dioramas == 24)
	check("24 x " .. big .. " : au moins 4 animaux par enclos (" .. minShown .. ")", minShown >= 4)
end

-- b. 24 especes de toutes les classes, toutes leurs variantes (plafond 6), modeles lourds (budget d'animaux)
do
	local list = {}
	for species in pairs(ZooDeck.ZooRadius) do
		if #(Variants.List[species] or {}) >= 6 and Assets.Animals[species] then
			table.insert(list, species)
		end
	end
	table.sort(list, function(a, b)
		return ZooDeck.ZooRadius[a] < ZooDeck.ZooRadius[b]
	end)
	local entries = {}
	for i = 1, 24 do
		local sp = list[math.floor((i - 1) * (#list - 1) / 23) + 1]
		entries[i] =
			{ Zone = "Savanna", Species = sp, Captured = true, Level = (i % 9) + 1, VariantIds = allVariants(sp) }
	end
	-- 13 pieces par animal : 24 x 6 x 13 = 1 872 <= AnimalPartBudget (1 920) : seule la place limite le troupeau
	local boat = build(entries, { parts = 13 })
	local bySlot = audit(boat, "24 especes de toutes tailles")
	local asPlanned, six = true, 0
	for i = 1, 24 do
		local n = #(bySlot[i] or {})
		local k = capacity(entries[i].Species, false)
		asPlanned = asPlanned and n == math.min(k, #entries[i].VariantIds, ZooHerd.MaxPerPen)
		if n == 6 then
			six += 1
		end
	end
	check("24 especes : chaque enclos montre sa capacite (6, ou 4-5 pour un geant)", asPlanned)
	check("24 especes : petits, moyens et grands a 6 (" .. six .. " enclos)", six >= 6)
	-- modeles lourds (80 pieces) : le budget d'animaux reste la borne (jamais depasse, premier animal toujours la)
	local heavy = build(entries, { parts = 80 })
	audit(heavy, "24 especes, modeles de 80 pieces")
end

-- 5. ZONES DE CLIC (enclos proceduraux : boites mesurables dans le faux moteur) --------------------------------------------
do
	local entries = {}
	local order = { "Flamingo", "Zebra", "Buffalo" }
	for i = 1, 6 do
		local sp = order[(i - 1) % 3 + 1]
		entries[i] = { Zone = "Savanna", Species = sp, Captured = true, Level = 2, VariantIds = allVariants(sp) }
	end
	local boat = build(entries, { parts = 10, procedural = true })
	local zones, okSize = {}, true
	for _, pen in
		ipairs(childrenWhere(boat, function(c)
			return c.Name == "Pen"
		end))
	do
		local b = { math.huge, math.huge, math.huge, -math.huge, -math.huge, -math.huge }
		for _, d in ipairs(pen:GetDescendants()) do
			if d:IsA("BasePart") then
				local p, s = d.CFrame.Position, d.Size
				b[1], b[2], b[3] =
					math.min(b[1], p.X - s.X / 2), math.min(b[2], p.Y - s.Y / 2), math.min(b[3], p.Z - s.Z / 2)
				b[4], b[5], b[6] =
					math.max(b[4], p.X + s.X / 2), math.max(b[5], p.Y + s.Y / 2), math.max(b[6], p.Z + s.Z / 2)
			end
		end
		local sx, sy, sz = PenPickRules.pickSize(b[4] - b[1], b[5] - b[2], b[6] - b[3])
		local side = pen:GetAttribute("PenSide")
		-- la zone de clic couvre l'enclos (cloture) et son panneau, sans deborder de plus de 2 studs
		okSize = okSize
			and sx >= side
			and sx <= side + 2
			and sz >= side
			and sz <= side + 2
			and sy >= PenPickRules.MIN_HEIGHT
		table.insert(zones, { b[1], b[3], b[4], b[6], side, pen:GetAttribute("Slot") })
	end
	check("zones de clic : 6 enclos mesures", #zones == 6)
	check("zones de clic proportionnelles au cote de l'enclos (cote .. cote + 2)", okSize)
	local disjoint = true
	for i = 1, #zones do
		for j = i + 1, #zones do
			local a, b = zones[i], zones[j]
			if a[1] < b[3] and b[1] < a[3] and a[2] < b[4] and b[2] < a[4] then
				disjoint = false
			end
		end
	end
	check("zones de clic jamais chevauchantes (un clic = un enclos)", disjoint)
	local sizeOf = {}
	for _, z in ipairs(zones) do
		sizeOf[z[6]] = z[3] - z[1]
	end
	check("zone du flamant (17) plus petite que celle du buffle (21)", sizeOf[1] < sizeOf[3] - 3)
end

-- 6. CAMERA DU ZOO : tout le bateau a l'ecran sur 4 ecrans ------------------------------------------------------------------
local function boxOf(sp, ox, oy, oz)
	local sx, sy, sz = sp.S[1], sp.S[2], sp.S[3]
	if sp.Dir then
		local r = math.max(sy, sz) / 2
		local d = sp.Dir
		sx, sy, sz =
			2 * (math.abs(d[1]) * sx / 2 + r), 2 * (math.abs(d[2]) * sx / 2 + r), 2 * (math.abs(d[3]) * sx / 2 + r)
	elseif sp.Ry then
		local m = math.max(sx, sz) * 1.42
		sx, sz = m, m
	end
	local x, y, z = ox + sp.P[1], oy + sp.P[2], oz + sp.P[3]
	return { x - sx / 2, y - sy / 2, z - sz / 2, x + sx / 2, y + sy / 2, z + sz / 2 }
end
do
	local ORIGIN = { x = 400, y = HubScene.HubHeight, z = HubScene.HubOffsetZ }
	local deckY = ORIGIN.y + 4
	for _, n in ipairs({ 1, 6, 15, 24 }) do
		local rows = ZooDeck.rows(n)
		local boxes = {}
		for _, sp in ipairs((ZooDeck.boatPlan(rows, 3))) do
			table.insert(boxes, boxOf(sp, ORIGIN.x, deckY, ORIGIN.z))
		end
		for _, sp in ipairs((ZooDeck.cannonPlan(rows))) do
			table.insert(boxes, boxOf(sp, ORIGIN.x, deckY, ORIGIN.z))
		end
		local points = {}
		for i = 1, ZooDeck.slots(n) do
			local sp = mixedSpecies[(i - 1) % #mixedSpecies + 1]
			local entry = i <= n and { Zone = "Savanna", Species = sp, Captured = true, Level = 9 } or nil
			local side = ZooDeck.penSizeOf(entry)
			local px, pz = ZooDeck.penCenter(i)
			local ox, oz = ZooDeck.penOffset(side)
			for _, s in ipairs((ZooDeck.penPlan(entry, true, side))) do
				table.insert(boxes, boxOf(s, ORIGIN.x + px + ox, deckY, ORIGIN.z + pz + oz))
			end
			for _, cx in ipairs({ -1, 1 }) do
				for _, cz in ipairs({ -1, 1 }) do
					table.insert(points, {
						x = ORIGIN.x + px + ox + cx * side / 2,
						y = deckY + 0.6,
						z = ORIGIN.z + pz + oz + cz * side / 2,
					})
				end
			end
		end
		local d = ZooDeck.deck(rows)
		-- tout le bateau utile : coins du pont a l'avant et au droit de la derniere rangee (largeur entiere), proue (bec) ;
		-- la maison de poupe, cote camera, peut sortir par le bas de l'ecran (comme avant T8 : la camera la survole)
		local lastFront = (rows - 1) * ZooDeck.RowPitch + ZooDeck.PenHalf
		for _, cx in ipairs({ -1, 1 }) do
			table.insert(points, { x = ORIGIN.x + cx * d.HalfX, y = deckY, z = ORIGIN.z + d.ZFront })
			table.insert(points, { x = ORIGIN.x + cx * d.HalfX, y = deckY, z = ORIGIN.z + lastFront })
		end
		table.insert(points, { x = ORIGIN.x, y = deckY, z = ORIGIN.z + d.ProwTip })
		local f = ZooDeck.frame(n)
		local center = { x = ORIGIN.x + f.cx, y = deckY + f.cy, z = ORIGIN.z + f.cz }
		for _, screen in ipairs({ { 1920, 1080 }, { 1280, 720 }, { 390, 844 }, { 932, 430 } }) do
			local w, h = screen[1], screen[2]
			local pose = HubCamera.frameZoo(center, f.span, boxes, w, h)
			local tag = string.format("camera %d enclos %dx%d", n, w, h)
			local seen, missed = 0, 0
			for _, p in ipairs(points) do
				local sx, sy = CameraRig.project(pose, w / h, p)
				if sx and sx >= 0 and sx <= 1 and sy >= 0 and sy <= 1 then
					seen += 1
				else
					missed += 1
				end
			end
			check(tag .. string.format(" : tout le bateau a l'ecran (%d points hors champ)", missed), missed == 0)
			check(
				tag .. string.format(" : recul %.0f <= ZooMaxDistance", pose.Distance),
				pose.Distance <= HubCamera.ZooMaxDistance and pose.Distance >= HubCamera.MinDistance
			)
			check(tag .. " : vue degagee ou <= 2 pieces translucides", pose.Clear == true or #pose.Blockers <= 2)
			-- HubDiag : verdicts du bateau a cette taille (coque seule, enclos, distance camera)
			local verdict = RenderDiag.hubVerdict({
				BoatFound = true,
				BoatSize = { x = 2 * d.HalfX, z = d.Length + 20 * K },
				BoatVisible = 100,
				-- distance camera -> centre de la boite de la coque (comme RenderDiag : GetBoundingBox de BoatHull)
				CamDist = math.sqrt(
					(pose.Position.x - ORIGIN.x) ^ 2
						+ (pose.Position.y - (deckY - 4)) ^ 2
						+ (pose.Position.z - (ORIGIN.z + (d.ProwTip + d.ZBack) / 2)) ^ 2
				),
				PenSize = { x = ZooDeck.PenSize + 0.4, z = ZooDeck.PenSize + 1.2 },
			})
			check(tag .. " : HubDiag sans alerte (" .. table.concat(verdict, ",") .. ")", #verdict == 0)
		end
	end
end

-- 7. BRANCHEMENTS -----------------------------------------------------------------------------------------------------------
do
	local bf = fs.readFile("src/ServerScriptService/Services/BoatFactory.lua")
	check("BoatFactory : enclos a la taille de la classe", bf:find("ZooDeck.penSizeOf(entry)", 1, true) ~= nil)
	check(
		"BoatFactory : coque Blender a l'echelle du pont",
		bf:find("Assets.StudsPerM * ZooDeck.DeckScale", 1, true) ~= nil
	)
	check(
		"BoatFactory : longueur des animaux du zoo inchangee",
		bf:find("MaxLen = ZooDeck.AnimalMaxLen", 1, true) ~= nil
	)
	local pen = fs.readFile("src/StarterPlayer/StarterPlayerScripts/PenSelect.lua")
	check("T4 : PenSelect ne cree aucune etiquette", pen:find("BillboardGui", 1, true) == nil)
	local nb = fs.readFile("src/StarterPlayer/StarterPlayerScripts/NewBadge.lua")
	check("T4 : NOUVEAU de course intact (NewBadge)", nb:find("BillboardGui", 1, true) ~= nil)
end

print(string.format("enclosgrands : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
