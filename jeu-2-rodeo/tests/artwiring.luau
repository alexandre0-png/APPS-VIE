--!nocheck
-- BRANCHEMENT DES ASSETS BLENDER APPROUVES (lots art3 decor / art4 icones / oiseau v5) jusque-la jamais utilises :
--  1. enclos-dioramas par biome (ZooDeck.penBiome / penArtScale / penArtWander / penArtPlan) : biomes connus, gabarit,
--     animal TOUJOURS dans la cloture et sur le sol du modele, budget de pieces (manifest_pens.json) ;
--  2. decor du pont (ZooDeck.deckProps) : ids approuves, places sur le pont hors maison/caisses/visiteurs, budget ;
--  3. BoatFactory sur le faux serveur avec AssetLoader SIMULE (clone + garde-fou factices) : diorama pose pour les parcelles
--     capturees, panneau garde, animal a la hauteur du sol du diorama, repli procedural si le modele manque ; decor du pont ;
--  4. logo du bateau (HudLayout.hub().Logo) : sans chevauchement, vue 3D preservee ;
--  5. sources : UI (UIImageKit / UiKit.image), AmbientFauna (AmbientBird + garde-fou + repli), serveur (copie AmbientBird).
-- RENDU JAMAIS VU : aucun modele ni image n'est charge ici (InsertService simule) ; orientation reelle des FBX, echelle et
-- lisibilite des images ne se verifient que dans Studio.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local ZooDeck = require("../src/ReplicatedStorage/WildRush/ZooDeck")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")
local HudLayout = require("../src/ReplicatedStorage/WildRush/HudLayout")
local UIImages = require("../src/ReplicatedStorage/WildRush/UIImages")
local Hub = require("../src/ReplicatedStorage/WildRush/Hub")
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

local pens = serde.decode("json", fs.readFile("art/out/decor/manifest_pens.json"))
local decor = serde.decode("json", fs.readFile("art/out/decor/manifest_decor.json"))

-- 1. ENCLOS-DIORAMAS -------------------------------------------------------------------------------------------------
do
	for _, zone in ipairs(Hub.Zones) do
		local biome = ZooDeck.penBiome({ Zone = zone.Id, Species = "X" })
		check("zone " .. zone.Id .. " -> biome approuve (" .. biome .. ")", Assets.PenBiome[biome] ~= nil)
		for _, sp in ipairs(zone.Species) do
			local b = ZooDeck.penBiome({ Zone = zone.Id, Species = sp })
			check("espece " .. sp .. " -> biome approuve (" .. b .. ")", Assets.PenBiome[b] ~= nil)
		end
	end
	for sp, b in pairs(ZooDeck.PenBiomeOfSpecies) do
		check("exception " .. sp .. " -> biome approuve", Assets.PenBiome[b] ~= nil)
	end
	check("entree absurde -> Savanna", ZooDeck.penBiome(nil) == "Savanna" and ZooDeck.penBiome({}) == "Savanna")
	-- mesures du modele = manifest (sol, gabarit)
	local maxSpan, maxParts = 0, 0
	for _, m in pairs(pens) do
		maxSpan = math.max(maxSpan, m.max[1] - m.min[1], m.max[2] - m.min[2])
		maxParts = math.max(maxParts, m.parts)
	end
	check(
		"PenArt.Span = emprise des dioramas a 2 % pres (max " .. maxSpan .. ") : sol a moins de 0,05 stud pres",
		math.abs(maxSpan / ZooDeck.PenArt.Span - 1) <= 0.02
	)
	local _, plain = ZooDeck.penArtPlan({ Zone = "Savanna", Species = "Buffalo", Captured = true, Level = 9 })
	local signs = ZooDeck.penArtPlan({ Zone = "Savanna", Species = "Buffalo", Captured = true, Level = 9 })
	check("penArtPlan : panneau seul (2 pieces), meta animal", #signs == 2 and plain.Kind == "animal")
	check(
		"budget : diorama le plus lourd + panneau <= PenBudget (" .. (maxParts + #signs) .. ")",
		maxParts + #signs <= ZooDeck.PenBudget
	)
	-- echelle : refus hors +-3 %, valeur nominale
	-- T8 (enclos grands) : cote par defaut = parcelle (PenSize 21 ; avant 15) ; un cote de classe se passe en 2e argument
	check(
		"penArtScale : PenSize studs -> PenSize / Span",
		math.abs(ZooDeck.penArtScale(ZooDeck.PenSize) - ZooDeck.PenSize / ZooDeck.PenArt.Span) < 1e-9
	)
	check(
		"penArtScale : cote de classe (17) -> 17 / Span ; 15 pour l'enclos d'origine",
		math.abs(ZooDeck.penArtScale(17, 17) - 17 / ZooDeck.PenArt.Span) < 1e-9
			and math.abs(ZooDeck.penArtScale(15, 15) - 15 / ZooDeck.PenArt.Span) < 1e-9
	)
	check(
		"penArtScale : hors gabarit / absurde -> nil",
		ZooDeck.penArtScale(ZooDeck.PenSize * 16 / 15) == nil
			and ZooDeck.penArtScale(16, 15) == nil
			and ZooDeck.penArtScale(21, 17) == nil
			and ZooDeck.penArtScale(0 / 0) == nil
			and ZooDeck.penArtScale(-1) == nil
	)
	-- promenade : le CORPS reste dans la cloture, le centre dans le carre libre quand l'animal y tient
	local s = ZooDeck.penArtScale(ZooDeck.PenSize)
	local fence = ZooDeck.PenArt.Fence * s - ZooDeck.FenceMargin
	local allIn, centerFree, moves = true, true, true
	for h = 0, ZooDeck.AnimalMaxLen / 2, 0.25 do -- zooAnimal : longueur <= AnimalMaxLen (9 = 15 - 6, comme avant T8)
		local r = ZooDeck.penArtWander(h, s)
		allIn = allIn and r.hx + h <= fence + 1e-9 and r.hz + h <= fence + 1e-9 and r.cx == 0 and r.cz == 0
		if h <= ZooDeck.PenArt.Free * s - ZooDeck.PenArtMinWander then
			centerFree = centerFree and r.hx + h <= ZooDeck.PenArt.Free * s + 1e-9
		end
		moves = moves and r.hx >= ZooDeck.PenArtMinWander - 1e-9
		check("y = dessus du sol du diorama", math.abs(r.y - ZooDeck.PenArt.Top * s) < 1e-9)
	end
	check("promenade : corps entier dans la cloture du diorama (toutes tailles)", allIn)
	check("promenade : petit animal entier dans le centre libre (hors decor)", centerFree)
	check("promenade : l'animal bouge toujours un peu", moves)
	local bad = ZooDeck.penArtWander(0 / 0, 0 / 0)
	check("promenade : valeurs absurdes -> rectangle nul fini", bad.hx == 0 and bad.y == 0)
end

-- 2. DECOR DU PONT -----------------------------------------------------------------------------------------------------
do
	local nameOf = { Buildings = "bld_", Props = "prop_", Tiles = "tile_" }
	for _, rows in ipairs({ 2, 5, 8 }) do
		for _, zone in ipairs({ "Savanna", "Jungle", "Glacier", "Polar", "Antique", "Inconnue" }) do
			local d = ZooDeck.deck(rows)
			local hz = d.ZBack - 7
			local lastRowZ = (rows - 1) * ZooDeck.RowPitch
			local parts, okIds, onDeck, clear = 0, true, true, true
			for _, it in ipairs(ZooDeck.deckProps(rows, zone)) do
				local group = Assets[it.Group]
				okIds = okIds and type(group) == "table" and type(group[it.Key]) == "number"
				local m = decor[nameOf[it.Group] .. it.Key]
				okIds = okIds and m ~= nil
				parts += m and m.parts or 99
				-- demi-emprises (studs) a l'echelle du garde-fou : Structure = plus grande dimension XZ, Decor = hauteur
				local hx, hz2 = it.Target / 2, it.Target / 2
				if m then
					local sx, sy = m.max[1] - m.min[1], m.max[2] - m.min[2]
					local k = it.Family == "Decor" and it.Target / m.height or it.Target / math.max(sx, sy)
					hx, hz2 = sx * k / 2, sy * k / 2
					if (it.Yaw or 0) % math.pi ~= 0 then -- lacet quelconque : enveloppe circulaire
						hx = math.sqrt(hx * hx + hz2 * hz2)
						hz2 = hx
					end
				end
				onDeck = onDeck
					and math.abs(it.x) + hx <= d.HalfX - 0.5
					and it.z - hz2 >= lastRowZ + ZooDeck.PenHalf + 3 -- derriere les visiteurs (z + 9,3, ~1 stud)
					and it.z + hz2 <= d.ZBack - 0.5
				clear = clear and math.abs(it.x) - hx >= 13.5 -- maison +-8,4 et caisses/tonneaux du bateau (<= 13,4)
			end
			local tag = rows .. " rangees, " .. zone
			check(tag .. " : ids approuves et presents aux manifestes", okIds)
			check(tag .. " : sur le pont, derriere les visiteurs", onDeck)
			check(tag .. " : hors maison de poupe et caisses", clear)
			check(tag .. " : <= PropsBudget pieces (" .. parts .. ")", parts <= ZooDeck.PropsBudget)
		end
	end
	check("tuile selon l'ile : savane = sable, polaire = glace", ZooDeck.deckProps(2, "Savanna")[3].Key == "sand")
	check("tuile selon l'ile : polaire = glace", ZooDeck.deckProps(2, "Polar")[3].Key == "ice")
	check(
		"mainZone : derniere zone ouverte",
		ZooDeck.mainZone({ { Zone = "Savanna" }, { Zone = "Jungle" }, { Empty = true } }) == "Jungle"
			and ZooDeck.mainZone(nil) == "Savanna"
	)
	check(
		"socle : dessus de tuile 2,1 m a l'echelle",
		math.abs(ZooDeck.plinthTop("sand", 6) - 2.1 * 6 / ZooDeck.TileSpan.sand) < 1e-9
	)
	check("budget total au maximum toujours <= 1200 (" .. ZooDeck.partBudget(24) .. ")", ZooDeck.partBudget(24) <= 1200)
end

-- 3. BOATFACTORY (faux serveur, AssetLoader simule) --------------------------------------------------------------------
local function buildWith(available, variantIds)
	local w = FakeServer.new()
	local AssetLoader = w.module("Services/AssetLoader")
	local BoatFactory = w.module("Services/BoatFactory")
	local Inst = w.Instance
	local penIds, propIds = {}, {}
	for _, set in pairs(Assets.PenBiome) do
		for _, id in ipairs(set) do
			penIds[id] = true
		end
	end
	for _, id in pairs(Assets.PenState or {}) do
		penIds[id] = true -- parcelles ??? / LIBRE (retours v98 S14)
	end
	for _, g in ipairs({ "Buildings", "Props", "Tiles" }) do
		for _, id in pairs(Assets[g]) do
			propIds[id] = true
		end
	end
	local cloned = {}
	-- clone factice : un modele d'une piece pour les dioramas et le decor ; rien pour le reste (animaux, bateau...)
	AssetLoader.clone = function(id)
		if not available or not (penIds[id] or propIds[id]) then
			return nil
		end
		local m = Inst.new("Model")
		local p = Inst.new("Part")
		p.Name = "Sol__A7683F"
		p.Size = roblox.Vector3.new(1, 1, 1)
		p.CFrame = roblox.CFrame.new(0, 0.5, 0)
		p.Parent = m
		m:SetAttribute("FakeId", id)
		table.insert(cloned, id)
		return m
	end
	-- garde-fou factice : « met a l'echelle » la piece unique a la cible (XZ pour Structure, hauteur sinon)
	AssetLoader.guard = function(model, family, opts)
		if not model then
			return nil, { Reason = "absent" }
		end
		local p = model:GetChildren()[1]
		local t = opts and opts.Target or 1
		p.Size = family == "Structure" and roblox.Vector3.new(t, t * 0.4, t * 0.98)
			or roblox.Vector3.new(t * 0.5, t, t * 0.5)
		p.CFrame = roblox.CFrame.new(0, p.Size.Y / 2, 0)
		model:SetAttribute("GuardFamily", family)
		return model, { Reason = "ok" }
	end
	local entries = {
		{ Zone = "Savanna", Species = "Buffalo", Captured = true, Level = 5 },
		{ Zone = "Savanna", Species = "Zebra", Captured = false, Level = 0 },
		{ Zone = "Jungle", Species = "Crocodile", Captured = true, Level = 9 },
		{ Zone = "Jungle", Empty = true },
	}
	if variantIds then
		-- retours 2 zoo : variantes possedees du buffle (premier enclos) ; reduction simulee (pas de ScaleTo dans le faux)
		entries[1].VariantIds = variantIds
		BoatFactory.scaleAnimal = function()
			return true
		end
	end
	local origin = roblox.Vector3.new(0, 160, 0)
	local boat = BoatFactory.build(origin, 2, entries)
	return boat, cloned, origin, BoatFactory
end

do
	local boat, cloned, origin, BoatFactory = buildWith(true)
	local deckY = origin.Y + BoatFactory.DeckTop
	local pensBySlot = {}
	for _, c in ipairs(boat:GetChildren()) do
		if c.Name == "Pen" then
			pensBySlot[c:GetAttribute("Slot")] = c
		end
	end
	local buffalo, croc, zebra, free = pensBySlot[1], pensBySlot[3], pensBySlot[2], pensBySlot[4]
	check(
		"parcelle capturee : diorama Blender (PenArt) + panneau",
		buffalo:GetAttribute("PenSource") == "blender"
			and buffalo:FindFirstChild("PenArt") ~= nil
			and buffalo:FindFirstChild("Sign") ~= nil
			and buffalo:FindFirstChild("Ground") == nil
	)
	check(
		"diorama du biome de l'habitat, apparence du niveau (buffle Nv5 = Savane 2)",
		buffalo:FindFirstChild("PenArt"):GetAttribute("FakeId") == Assets.penFor("Savanna", 5)
			and buffalo:GetAttribute("Biome") == "Savanna"
	)
	check(
		"crocodile Nv9 = diorama Lac 3 (habitat naturel)",
		croc:FindFirstChild("PenArt"):GetAttribute("FakeId") == Assets.penFor("Lake", 9)
	)
	-- retours v98 S14 : parcelles ??? et libres en modeles Blender (Assets.PenState), panneau garde, sol procedural absent
	check(
		"parcelle ??? : enclos ferme Blender (PenState.Locked) + panneau",
		zebra:GetAttribute("PenSource") == "blender"
			and zebra:FindFirstChild("PenArt") ~= nil
			and zebra:FindFirstChild("PenArt"):GetAttribute("FakeId") == Assets.PenState.Locked
			and zebra:FindFirstChild("PenArt"):GetAttribute("PenState") == "locked"
			and zebra:FindFirstChild("Sign") ~= nil
			and zebra:FindFirstChild("Ground") == nil
			and zebra:FindFirstChild("Tarp") == nil
	)
	check(
		"parcelle libre : modele Blender (PenState.Free) + panneau",
		free:GetAttribute("PenSource") == "blender"
			and free:FindFirstChild("PenArt"):GetAttribute("FakeId") == Assets.PenState.Free
			and free:FindFirstChild("Sign") ~= nil
	)
	check("parcelle ??? : aucun animal pose", zebra:GetAttribute("Kind") == "locked")
	local art = buffalo:FindFirstChild("PenArt")
	local cx, cz = ZooDeck.penCenter(1)
	local pv = art:GetPivot().Position
	check(
		"diorama pose au centre de la parcelle, sur le pont",
		math.abs(pv.X - (origin.X + cx)) < 1e-3
			and math.abs(pv.Y - deckY) < 1e-3
			and math.abs(pv.Z - (origin.Z + cz)) < 1e-3
	)
	-- animal : promenade sur le sol du diorama, corps dans la cloture
	local animal
	for _, c in ipairs(boat:GetChildren()) do
		if c:GetAttribute("AnimalName") == "Buffalo" then
			animal = c
		end
	end
	local s = ZooDeck.penArtScale(ZooDeck.PenSize)
	local hp = animal and animal:GetAttribute("HubPen")
	check(
		"animal du diorama : HubPen = centre, a la hauteur du sol du modele",
		hp ~= nil
			and math.abs(hp.Y - (deckY + ZooDeck.PenArt.Top * s)) < 1e-3 -- (Vector3 en flottants 32 bits)
			and math.abs(hp.X - (origin.X + cx)) < 1e-3
	)
	check(
		"animal du diorama : promenade bornee dans la cloture",
		animal:GetAttribute("HubWanderHX") <= ZooDeck.PenArt.Fence * s
	)
	local props = boat:FindFirstChild("DeckProps")
	check(
		"decor du pont : etal, tonneaux, tuile-socle et tour de guet poses",
		props ~= nil
			and props:GetAttribute("Placed") == 4
			and props:FindFirstChild("Prop_market_stall") ~= nil
			and props:FindFirstChild("Prop_watchtower") ~= nil
	)
	local tile = props:FindFirstChild("Prop_grass") -- ile la plus avancee des parcelles : Jungle -> herbe
	local tower = props:FindFirstChild("Prop_watchtower")
	check(
		"tour de guet posee sur le dessus de la tuile (socle)",
		-- T8 : tuile-socle de 6 x DeckScale studs (decor de poupe a l'echelle du pont)
		tile ~= nil
			and math.abs(tower:GetPivot().Position.Y - (deckY + ZooDeck.plinthTop("grass", 6 * ZooDeck.DeckScale))) < 1e-3
	)
	check(
		"pieces de la scene <= budget (decor du pont compris)",
		boat:GetAttribute("PartCount") <= boat:GetAttribute("PartBudget")
	)
	check("modeles charges seulement pour dioramas et decor", #cloned >= 6)
end

do
	local boat = buildWith(false)
	local allProc, animalOk = true, false
	for _, c in ipairs(boat:GetChildren()) do
		if c.Name == "Pen" then
			allProc = allProc and c:GetAttribute("PenSource") == "procedural" and c:FindFirstChild("PenArt") == nil
		end
		if c:GetAttribute("AnimalName") == "Buffalo" then
			local hp = c:GetAttribute("HubPen")
			animalOk = hp ~= nil and math.abs(hp.Y - (160 + 4 + 0.6)) < 1e-3 -- sol procedural (0,6)
		end
	end
	check("sans modele : enclos proceduraux (repli inchange)", allProc)
	local lockedOk = false
	for _, c in ipairs(boat:GetChildren()) do
		if c.Name == "Pen" and c:GetAttribute("Kind") == "locked" then
			lockedOk = c:FindFirstChild("Tarp") ~= nil
				and c:FindFirstChild("Padlock") ~= nil
				and c:FindFirstChild("Ground") ~= nil
		end
	end
	check("sans modele : parcelle ??? procedurale sous bache, cadenas (retours v98 S14)", lockedOk)
	check("sans modele : animal sur le sol procedural", animalOk)
	check(
		"sans modele : decor du pont vide, aucune erreur",
		boat:FindFirstChild("DeckProps") ~= nil and boat:FindFirstChild("DeckProps"):GetAttribute("Placed") == 0
	)
end

-- retours 2 zoo : plusieurs variantes dans un enclos-diorama : chaque animal sur le sol du modele, corps dans la cloture
do
	local boat, _, origin, BoatFactory = buildWith(true, { "Buffalo_Base", "Buffalo_Cendre", "Buffalo_Dore" })
	local deckY = origin.Y + BoatFactory.DeckTop
	local s = ZooDeck.penArtScale(ZooDeck.PenSize)
	local fence = ZooDeck.PenArt.Fence * s - ZooDeck.FenceMargin
	local cx, cz = ZooDeck.penCenter(1)
	local n, inside = 0, true
	for _, c in ipairs(boat:GetChildren()) do
		if c:GetAttribute("HubSlot") == 1 then
			n += 1
			local hp, r = c:GetAttribute("HubPen"), c:GetAttribute("HerdRadius")
			inside = inside
				and math.abs(hp.Y - (deckY + ZooDeck.PenArt.Top * s)) < 1e-3
				and math.abs(hp.X - (origin.X + cx)) + c:GetAttribute("HubWanderHX") + r <= fence + 1e-3
				and math.abs(hp.Z - (origin.Z + cz)) + c:GetAttribute("HubWanderHZ") + r <= fence + 1e-3
		end
	end
	check("diorama a 3 variantes : 3 animaux (" .. n .. ")", n == 3)
	check("diorama a 3 variantes : sol du modele, corps dans la cloture pendant la promenade", inside)
end

-- 4. LOGO DU BATEAU ----------------------------------------------------------------------------------------------------
do
	local sizes =
		{ { 800, 600 }, { 1920, 1080 }, { 1280, 720 }, { 390, 844 }, { 360, 640 }, { 844, 390 }, { 667, 375 } }
	local seen = 0
	for _, sz in ipairs(sizes) do
		for _, touch in ipairs({ false, true }) do
			local w, h = sz[1], sz[2]
			local H = HudLayout.hub(w, h, { top = 36, bottom = touch and 20 or 0 }, { touch = touch })
			local tag = w .. "x" .. h .. (touch and " tactile" or "")
			if H.Logo then
				seen += 1
				local L = H.Logo
				local clash = nil
				local others = {
					Coins = H.Coins,
					CoinsPlus = H.CoinsPlus,
					Season = H.Season,
					Help = H.Help,
					MountPicker = H.MountPicker,
					Play = H.Play,
					BossLine = H.BossLine,
					Message = H.Message.h > 0 and H.Message or nil,
					JumpZone = H.JumpZone,
				}
				for id, r in pairs(H.Buttons) do
					others["Btn" .. id] = r
				end
				for k, r in pairs(others) do
					if r and HudLayout.overlaps(L, r) then
						clash = k
					end
				end
				check(tag .. " : logo sans chevauchement (" .. tostring(clash) .. ")", clash == nil)
				check(
					tag .. " : logo dans l'ecran, format 2:1",
					L.x >= 0 and L.right <= w and L.y >= 0 and L.w == 2 * L.h
				)
				check(tag .. " : logo au-dessus de la pile JOUER", L.bottom <= H.MountPicker.y and H.ControlsTop == L.y)
				local need = h > w and 0.15 or 0.12
				check(tag .. " : vue 3D toujours libre (>= seuil teste)", H.FreeBottom - H.FreeTop >= h * need)
			else
				-- retour v95 R4 : la pile commence au tracker d'objectif (sauf tracker partage avec le message)
				local stackTop = H.TrackerShared and H.MountPicker.y or math.min(H.Tracker.y, H.MountPicker.y)
				-- Retention (Jeu-2-Rodeo-IMPL-RETENTION.md) : le bandeau « Animal de la semaine » fait partie de la pile du
				-- bas (en portrait, juste au-dessus du tracker) ; le haut de la pile le comprend donc. Meme exigence.
				if H.Weekly then
					stackTop = math.min(stackTop, H.Weekly.y)
				end
				check(
					tag .. " : sans logo, pile JOUER inchangee (tracker et bandeau compris)",
					H.ControlsTop == stackTop
				)
				check(
					tag .. " : sans logo seulement en mode telephone ou faute de place",
					H.Compact or H.FreeBottom - H.FreeTop < h * 0.4
				)
			end
		end
	end
	-- retour v95 R4 « interface trop chargee sur telephone » : logo masque en mode compact (petit cote <= 500 px) ;
	-- il reste pose sur tous les ecrans PC / tablette de la liste (3 tailles x 2 = 6)
	check("logo pose sur les ecrans non compacts (" .. seen .. ")", seen >= 6)
end

-- 5. SOURCES (branchements, avec repli) ---------------------------------------------------------------------------------
do
	local dir = "src/StarterPlayer/StarterPlayerScripts/"
	local function src(name)
		return fs.readFile(dir .. name .. ".lua")
	end
	local uikit = src("UiKit")
	check("UiKit.icon : image UIImages puis dessin de repli", uikit:find("UiKit.IconImages[kind]", 1, true) ~= nil)
	for kind, img in pairs({
		Zoo = "zoo_maison",
		Missions = "missions",
		Collection = "album",
		Map = "carte",
		Shop = "boutique",
	}) do
		check("icone " .. kind .. " -> " .. img .. " approuvee", UIImages.get(img) ~= nil)
	end
	check(
		"AlbumUI : vignette UIImages.Species sinon ViewportFrame",
		src("AlbumUI"):find("UiKit.UIImages.Species", 1, true) ~= nil
	)
	check("AlbumUI : croix image", src("AlbumUI"):find("UiKit.closeImage(b)", 1, true) ~= nil)
	check("ZooUI : croix, fleches, piece en image", src("ZooUI"):find("UIImageKit.closeImage(close)", 1, true) ~= nil)
	check("MissionsUI : croix image", src("MissionsUI"):find("UIImageKit.closeImage(close)", 1, true) ~= nil)
	check("ShopUI : croix image", src("ShopUI"):find("UIImageKit.closeImage(", 1, true) ~= nil)
	check("HubPanel : croix image", src("HubPanel"):find("UiKit.closeImage(close)", 1, true) ~= nil)
	check("MapUI : cadenas image", src("MapUI"):find('"cadenas"', 1, true) ~= nil)
	check("HubMenu : logo + piece", src("HubMenu"):find('"logo_wild_rush"', 1, true) ~= nil)
	local fauna = src("AmbientFauna")
	check(
		"AmbientFauna : oiseau approuve (AmbientBird) par le garde-fou Decor, sinon voxel",
		fauna:find('FindFirstChild("AmbientBird")', 1, true) ~= nil
			and fauna:find('AssetGauge.guard(copy, "Decor"', 1, true) ~= nil
			and fauna:find('m.Name = "DecorBird"', 1, true) ~= nil
	)
	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	check(
		"serveur : Assets.Ambient.Bird copie en AmbientBird (WildRushDecor)",
		server:find("decorIds.AmbientBird = Assets.Ambient.Bird", 1, true) ~= nil
	)
	local man = serde.decode("json", fs.readFile("art/out/animaux_autres/manifest_animaux_autres.json")).ambient_bird
	check("oiseau : <= 8 pieces (famille Decor)", man ~= nil and man.parts <= 8)
	check("oiseau : id approuve branche", type(Assets.Ambient.Bird) == "number")
end

print(string.format("artwiring : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
