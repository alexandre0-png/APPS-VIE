-- Tests Lune des retours v95 « Interface » : R4 (bateau compact sur telephone, tracker d'objectif, accueil des menus),
-- R9 (variantes VISIBLES : recoloration par espece du manifest, album, enclos, cap lisse au zoo), R11 (croix de fermeture
-- sur tous les panneaux, empilement ZIndex, Echap / B). Logique pure et sources : le rendu reel reste a voir en Studio.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local HudLayout = require("../src/ReplicatedStorage/WildRush/HudLayout")
local HubGuide = require("../src/ReplicatedStorage/WildRush/HubGuide")
local ZStack = require("../src/ReplicatedStorage/WildRush/ZStack")
local Variants = require("../src/ReplicatedStorage/WildRush/Variants")
local VariantPalette = require("../src/ReplicatedStorage/WildRush/VariantPalette")
local AlbumModel = require("../src/ReplicatedStorage/WildRush/AlbumModel")
local HubScene = require("../src/ReplicatedStorage/WildRush/HubScene")
local MenuModel = require("../src/ReplicatedStorage/WildRush/MenuModel")

local passed, failed = 0, 0
local function check(name: string, cond: any)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- ===== R9 : une variante recolore TOUJOURS des pieces d'un modele V5 (par espece du manifest) =====
local SPECIES = {
	buffalo = "Buffalo",
	zebra = "Zebra",
	elephant = "Elephant",
	giraffe = "Giraffe",
	lion = "Lion",
	rhino = "Rhino",
	hippo = "Hippo",
	ostrich = "Ostrich",
	crocodile = "Crocodile",
	gorilla = "Gorilla",
	tiger = "Tiger",
	leopard = "Leopard",
	hyena = "Hyena",
	cheetah = "Cheetah",
}
local function fromRGB(r, g, b)
	return { R = r / 255, G = g / 255, B = b / 255 }
end
local function hexRGB(hex)
	return tonumber(hex:sub(1, 2), 16), tonumber(hex:sub(3, 4), 16), tonumber(hex:sub(5, 6), 16)
end
-- faux modele V5 : une piece par entree « pieces » du manifest, nommee Nom__RRGGBB, couleur de base appliquee
-- (comme AssetLoader.colorize sur le gabarit)
local function fakeModel(pieces, stripNames)
	local parts = {}
	for _, p in ipairs(pieces) do
		local name = type(p) == "table" and (p[1] .. "__" .. p[4]) or p
		local hex = name:match("__(%x%x%x%x%x%x)")
		local r, g, b = hexRGB(hex)
		table.insert(parts, {
			Name = stripNames and name:gsub("__%x+", "") or name,
			Color = fromRGB(r, g, b),
			Transparency = 0,
			IsA = function(_, c)
				return c == "BasePart"
			end,
		})
	end
	return {
		GetDescendants = function()
			return parts
		end,
	}, parts
end

local tested = 0
for _, path in ipairs({
	"art/out/animaux_base/manifest_animaux_base.json",
	"art/out/animaux_felins/manifest_animaux_felins.json",
}) do
	local man = serde.decode("json", fs.readFile(path))
	for id, entry in pairs(man) do
		local species = SPECIES[id:gsub("^animal_", "")]
		if species and Variants.List[species] then
			for _, v in ipairs(Variants.List[species]) do
				if v.Key ~= "Base" then
					tested += 1
					local model, parts = fakeModel(entry.pieces)
					local n, mode = VariantPalette.recolor(model, species, v, fromRGB)
					check(
						string.format("%s %s : au moins une piece recoloree (%d, %s)", species, v.Key, n, mode),
						n >= 1
					)
					if VariantPalette.get(species, v.Key) and next(VariantPalette.get(species, v.Key)) then
						check(species .. " " .. v.Key .. " : palette V5 par piece utilisee", mode == "palette")
					end
					-- repli : noms sans suffixe (import qui perd « __RRGGBB ») -> reconnu par la couleur
					local stripped = fakeModel(entry.pieces, true)
					local n2 = VariantPalette.recolor(stripped, species, v, fromRGB)
					check(species .. " " .. v.Key .. " : noms sans suffixe -> encore recolore (" .. n2 .. ")", n2 >= 1)
					local _ = parts
				end
			end
			-- variante de base : rien ne change
			local model = fakeModel(entry.pieces)
			local n0 = VariantPalette.recolor(model, species, Variants.List[species][1], fromRGB)
			check(species .. " Base : aucune piece changee", n0 == 0)
		end
	end
end
check("variantes non Base testees sur les modeles V5 du manifest (" .. tested .. ")", tested >= 70)

-- espece sans palette V5 : recoloration generique ou teinte de repli (jamais 0 piece)
do
	local fake =
		{ Id = "Bear_Test", Key = "Test", Rarity = "Rare", Colors = { Main = { 200, 40, 40 }, Dark = { 90, 20, 20 } } }
	local named = fakeModel({ "Corps__8A5A36", "Museau__B8916A", "Oeil_D__1B1B22" })
	local n, mode = VariantPalette.recolor(named, "Bear", fake, fromRGB)
	check("espece sans palette : recoloration generique (" .. n .. ", " .. mode .. ")", n >= 2 and mode == "generic")
	local bare = fakeModel({ "A__8A5A36", "B__B8916A" }, true)
	local n2, mode2 = VariantPalette.recolor(bare, "Bear", fake, fromRGB)
	check("modele sans piece nommee : teinte de repli visible", n2 >= 1 and mode2 == "fallback")
end

-- branchements serveur (course, monture, zoo) et client (album) sur le meme point d'entree
do
	local loader = fs.readFile("src/ServerScriptService/Services/AssetLoader.lua")
	local boat = fs.readFile("src/ServerScriptService/Services/BoatFactory.lua")
	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	local album = fs.readFile("src/StarterPlayer/StarterPlayerScripts/AlbumUI.lua")
	check("applyVariant : texture importee retiree (Color visible)", loader:find('d.TextureID = ""', 1, true) ~= nil)
	check(
		"zoo : enclos avec la variante la plus rare possedee",
		boat:find("AssetLoader.applyVariant, model, species, variant", 1, true) ~= nil
			and server:find("Variants.bestOwned(owned, entry.Species)", 1, true) ~= nil
	)
	check(
		"album : apercu recolore comme en course (VariantPalette.recolor)",
		album:find("VariantPalette.recolor(model, entry.Id, best, Color3.fromRGB)", 1, true) ~= nil
	)
	check(
		"album : vignettes immobiles, seule la fiche tourne (lentement)",
		album:find("if spin then", 1, true) ~= nil and album:find("AlbumUI.SPIN_SPEED = 0.25", 1, true) ~= nil
	)
end

-- Variants.bestOwned
do
	check("bestOwned : rien -> base", Variants.bestOwned({}, "Buffalo").Key == "Base")
	check(
		"bestOwned : la plus rare",
		Variants.bestOwned({ "Buffalo_Base", "Buffalo_Cendre", "Buffalo_Dore" }, "Buffalo").Id == "Buffalo_Dore"
	)
	check("bestOwned : espece inconnue -> nil", Variants.bestOwned({}, "Nope") == nil)
end

-- Album : toutes les especes, toutes les variantes (silhouette « ? » si non decouverte), badge simple
do
	local entries = AlbumModel.entries({ Discovered = { "Buffalo" }, Variants = { "Buffalo_Base", "Buffalo_Givre" } })
	check("album : toutes les especes listees", #entries == #AlbumModel.species() and #entries >= 40)
	local unknown = 0
	for _, e in ipairs(entries) do
		if not e.Captured then
			unknown += 1
			check(e.Id .. " : non decouverte = « ? »", e.Name == "?" or e.State == "seen")
		end
	end
	check("album : especes non decouvertes en silhouette", unknown >= 30)
	local buffalo = entries[1]
	local rows = AlbumModel.variantRows(buffalo)
	check("album : fiche du buffle = toutes ses variantes (" .. #rows .. ")", #rows == #Variants.List.Buffalo)
	local owned, hidden = 0, 0
	for _, r in ipairs(rows) do
		if r.Owned then
			owned += 1
		elseif r.Name == "?" then
			hidden += 1
		end
	end
	check("album : 2 variantes en couleur, les autres en « ? »", owned == 2 and hidden == #rows - 2)
	check(
		"album : badge simple de la meilleure (Givre = Épique)",
		AlbumModel.badgeFor(buffalo.TopRarity).Text == "Épique"
	)
	check("album : compteur unique de variantes", AlbumModel.variantCounter(buffalo) == "Variantes 2/9")
	check("album : pas de badge pour une variante Normale", AlbumModel.badgeFor("Common") == nil)
	check("album : legende courte", #AlbumModel.LEGEND <= 130)
end

-- Zoo : cap lisse, jamais de tour sur place
do
	local worst, moved = 0, 0
	for _, rect in ipairs({ { hx = 0.5, hz = 0.5 }, { hx = 0.05, hz = 2 }, { hx = 3, hz = 3 }, { hx = 0.1, hz = 0.1 } }) do
		local st = nil
		local dt = 1 / 60
		local lastH = nil
		for i = 1, 3600 do
			local dx, dz, h, ns = HubScene.wanderStep(st, i * dt, dt, 3, rect)
			st = ns
			if lastH then
				worst = math.max(worst, math.abs(HubScene.wrapAngle(h - lastH)))
			end
			moved = math.max(moved, math.abs(dx), math.abs(dz))
			lastH = h
			check(
				"wanderStep : reste dans le rectangle",
				math.abs(dx) <= rect.hx + 1e-6 and math.abs(dz) <= rect.hz + 1e-6
			)
		end
	end
	check(
		"zoo : le cap tourne au plus de MaxTurnRate par seconde (pas de tour sur place)",
		worst <= HubScene.MaxTurnRate / 60 + 1e-6
	)
	local _, _, h1, s1 = HubScene.wanderStep(nil, 1, 0.1, 5, { hx = 0.1, hz = 0.1 })
	local _, _, h2 = HubScene.wanderStep(s1, 50, 0.1, 5, { hx = 0.1, hz = 0.1 })
	check("zoo : enclos trop petit -> animal immobile, cap fixe", h1 == h2)
end

-- ===== R11 : croix sur tous les panneaux, ZIndex, Echap / B =====
do
	local function node(z, kids)
		local n = { ZIndex = z, _kids = kids or {} }
		function n:GetChildren()
			return self._kids
		end
		function n:IsA(c)
			return c == "GuiObject"
		end
		return n
	end
	local close, title = node(1), node(1)
	local dim = node(40, { node(1) })
	local panel = node(21, { close, title, dim })
	local root = node(20, { panel })
	ZStack.fix(root)
	check("ZStack : la croix passe au-dessus du panneau", close.ZIndex > panel.ZIndex and title.ZIndex > panel.ZIndex)
	check("ZStack : une valeur plus haute deja posee est gardee", dim.ZIndex == 40 and dim._kids[1].ZIndex == 41)
	local dir = "src/StarterPlayer/StarterPlayerScripts/"
	local function src(n)
		return fs.readFile(dir .. n .. ".lua")
	end
	local shop = src("ShopUI")
	check(
		"boutique : croix « Close » 52 px avec image croix, au-dessus du panneau (ZStack)",
		shop:find('close.Name = "Close"', 1, true) ~= nil
			and shop:find("UIImageKit.closeImage(close)", 1, true) ~= nil
			and shop:find("UDim2.new(0, 52, 0, 52)", 1, true) ~= nil
			and shop:find("ZStack.watch(root)", 1, true) ~= nil
	)
	for _, name in ipairs({ "MissionsUI", "HubPanel", "CrateUI", "AlbumUI", "MapUI", "ZooUI" }) do
		local s = src(name)
		check(name .. " : croix de fermeture (closeImage ou croix dessinee)", s:find("closeImage", 1, true) ~= nil)
	end
	for _, name in ipairs({ "MissionsUI", "HubPanel", "CrateUI" }) do
		check(
			name .. " : contenu empile au-dessus du panneau (ZStack)",
			src(name):find("ZStack.watch(", 1, true) ~= nil
		)
	end
	local client = src("WildRushClient.client")
	check(
		"client : Echap ferme le panneau ouvert",
		client:find("Enum.KeyCode.Escape and hubState.anyPanel()", 1, true) ~= nil
	)
	check(
		"client : la croix de la boutique resynchronise le bateau",
		client:find("onClose = function() -- croix de la boutique", 1, true) ~= nil
	)
	check(
		"client : B de manette ferme le panneau (PadNav)",
		client:find("hubState.closePanels()\n\t\t\t\t\treturn true", 1, true) ~= nil
	)
end

-- ===== R4 : bateau compact, tracker, accueil des menus =====
do
	local screens = {
		{ 390, 844 },
		{ 360, 640 },
		{ 844, 390 },
		{ 667, 375 },
		{ 640, 360 },
		{ 1280, 720 },
		{ 1920, 1080 },
		{ 800, 600 },
	}
	for _, sz in ipairs(screens) do
		for _, touch in ipairs({ false, true }) do
			local w, h = sz[1], sz[2]
			local tag = w .. "x" .. h .. (touch and " tactile" or "")
			local H = HudLayout.hub(w, h, { top = 58, bottom = touch and 20 or 0 }, { touch = touch })
			local compact = math.min(w, h) <= HudLayout.CompactSide
			check(tag .. " : mode compact = telephone", H.Compact == compact)
			if compact then
				check(tag .. " : tuiles compactes 44..54 px", H.IconSize >= 44 and H.IconSize <= 54)
				check(tag .. " : pas de logo sur telephone", H.Logo == nil)
			end
			check(tag .. " : bouton « ? Aide » >= 44 px de haut, large", H.Help.h >= 44 and H.Help.w >= 88)
			local T = H.Tracker
			check(tag .. " : tracker dans l'ecran", T and T.x >= 0 and T.right <= w and T.y >= 0 and T.bottom <= h)
			local others = {
				Play = H.Play,
				MountPicker = H.MountPicker,
				BossLine = H.BossLine,
				Coins = H.Coins,
				CoinsPlus = H.CoinsPlus,
				Help = H.Help,
				JumpZone = H.JumpZone,
			}
			for id, r in pairs(H.Buttons) do
				others["Btn" .. id] = r
			end
			if not H.TrackerShared then
				others.Message = H.Message.h > 0 and H.Message or nil
			end
			local clash = nil
			for k, r in pairs(others) do
				if r and HudLayout.overlaps(T, r) then
					clash = k
				end
			end
			check(tag .. " : tracker sans chevauchement (" .. tostring(clash) .. ")", clash == nil)
			check(tag .. " : texte du tracker >= 16 px", H.TrackerTextSize >= 16)
			-- cartes du guide : jamais sur le bouton explique, boutons >= 44 px
			for _, card in ipairs(HubGuide.CARDS) do
				-- Retention : la carte « Coffre gratuit » vise le bouton coffre de la barre du haut (H.Chest)
				local target = card.Target == "Play" and H.Play
					or card.Target == "Coins" and H.CoinsPlus
					or card.Target == "Chest" and H.Chest
					or H.Buttons[card.Target]
				check(tag .. " " .. card.Id .. " : cible connue", target ~= nil)
				local L = HubGuide.cardRect(w, h, 58, target)
				-- audit v106 (echec isole 1/17 « 640x360 Shop » signale par IMPL-BOUTONS, jamais reproduit : 40 relances et
				-- 4 commits anciens verts ; HudLayout.hub et HubGuide.cardRect sont purs, sans hasard, horloge ni pairs) :
				-- calcul refait une seconde fois et compare, rectangles imprimes en cas d'echec pour le diagnostic.
				local L2 = HubGuide.cardRect(w, h, 58, target)
				local function r2s(r)
					return r and string.format("%d,%d %dx%d", r.x, r.y, r.w, r.h) or "nil"
				end
				check(tag .. " " .. card.Id .. " : carte calculee de facon deterministe", r2s(L.Card) == r2s(L2.Card))
				check(
					tag
						.. " "
						.. card.Id
						.. " : carte hors de la cible (carte "
						.. r2s(L.Card)
						.. ", cible "
						.. r2s(target)
						.. ")",
					target == nil or not HudLayout.overlaps(L.Card, target)
				)
				check(
					tag .. " " .. card.Id .. " : boutons >= 44 px",
					L.Next.h >= 44 and L.Skip.h >= 44 and L.Next.w >= 44
				)
				check(
					tag .. " " .. card.Id .. " : carte dans l'ecran",
					L.Card.x >= 0 and L.Card.right <= w and L.Card.bottom <= h
				)
			end
			-- tracker en course : sous la distance, sans toucher la pause, le total ni la colere
			local R = HudLayout.compute(w, h, { top = 58 })
			local bad = nil
			for k, r in pairs({
				Distance = R.Distance,
				Pause = R.Pause,
				CoinsTop = R.CoinsTop,
				CoinsGain = R.CoinsGain,
				Anger = R.Anger,
				Message = R.Message,
				Photo = R.Photo,
			}) do
				if HudLayout.overlaps(R.Objective, r) then
					bad = k
				end
			end
			check(tag .. " : tracker de course sans chevauchement (" .. tostring(bad) .. ")", bad == nil)
		end
	end
	-- Calendrier de retour (Jeu-2-Rodeo-IMPL-CALENDRIER.md) : une 8e carte « Calendrier » (avant Pieces). Retention
	-- (Jeu-2-Rodeo-IMPL-RETENTION.md) : une 9e carte « Coffre gratuit » (apres Calendrier, avant Pieces). Le nombre attendu
	-- passe de 8 a 9 ; aucune autre exigence n'est relachee (chaque carte reste courte, la derniere dit « Compris ! »).
	check(
		"accueil : 9 cartes (Jouer, Zoo, Carte, Missions, Boutique, Album, Calendrier, Coffre, Pieces)",
		#HubGuide.CARDS == 9
			and HubGuide.CARDS[7].Id == "Calendar"
			and HubGuide.CARDS[7].Target == "Calendar"
			and HubGuide.CARDS[8].Id == "Chest"
			and HubGuide.CARDS[8].Target == "Chest"
			and HubGuide.CARDS[9].Id == "Coins"
	)
	for _, c in ipairs(HubGuide.CARDS) do
		check("carte " .. c.Id .. " : texte court", #c.Text <= HubGuide.MAX_TEXT)
	end
	local st = { Index = 1, Done = false }
	for _ = 1, 8 do
		st = HubGuide.step(st, "next")
	end
	check(
		"accueil : 9e carte = « Compris ! »",
		st.Index == 9 and not st.Done and HubGuide.nextLabel(9) == "Compris !" and HubGuide.nextLabel(8) == "Suivant"
	)
	check("accueil : fin apres la derniere", HubGuide.step(st, "next").Done)
	check("accueil : Passer termine tout de suite", HubGuide.step({ Index = 2 }, "skip").Done)
	check(
		"accueil : propose seulement si pas vu, tutoriel fini, au bateau, sans panneau",
		HubGuide.shouldOffer(false, true, true, false)
			and not HubGuide.shouldOffer(true, true, true, false)
			and not HubGuide.shouldOffer(nil, true, true, false)
			and not HubGuide.shouldOffer(false, false, true, false)
			and not HubGuide.shouldOffer(false, true, true, true)
	)
	-- tracker : une consigne, la plus utile
	local p = {
		Level = {
			Objectives = { { Kind = "Captures", Target = 1, Have = 0 }, { Kind = "RunDistance", Min = 300, Have = 0 } },
		},
	}
	local t = HubGuide.tracker(p, MenuModel.hubBadges(p))
	check(
		"tracker : « Objectif : Capture 1 animal 0/1 ! » sur JOUER",
		t.Text == "Objectif : Capture 1 animal 0/1 !" and t.Target == "Play"
	)
	check("tracker : recette du zoo d'abord", HubGuide.tracker(p, { Zoo = true }).Target == "Zoo")
	check("tracker : mission a reclamer", HubGuide.tracker(p, { Missions = true }).Target == "Missions")
	check("tracker : sans vue -> faire une course", HubGuide.tracker(nil, nil).Target == "Play")
	check("tracker : texte court", #t.Text <= 60)
	check(
		"objectif court : distance",
		HubGuide.shortObjective({ Kind = "RunDistance", Min = 1500, Have = 0 }) == "Cours 1\u{00A0}500 m"
	)
	-- premiere variante
	local v = HubGuide.newVariant({ "Buffalo_Base" }, { "Buffalo_Base", "Buffalo_Dore" }, Variants.ById)
	check("premiere variante detectee", v and v.Id == "Buffalo_Dore")
	check("variante de base ignoree", HubGuide.newVariant({}, { "Zebra_Base" }, Variants.ById) == nil)
	check(
		"texte de variante court et clair",
		#HubGuide.variantText(v) <= 100 and HubGuide.variantText(v):find("Rare", 1, true) ~= nil
	)
	-- persistance : drapeaux d'interface dans profil.Tutorial.Flags (aucun nouveau DataStore)
	local tut = fs.readFile("src/ServerScriptService/Services/Tutorial.lua")
	check(
		"drapeaux d'interface : MenuIntro et VariantIntro seulement",
		tut:find("Tutorial.UI_FLAGS = { MenuIntro = true, VariantIntro = true }", 1, true) ~= nil
	)
	check("aucun nouveau DataStore", not tut:find("GetDataStore", 1, true))
end

print(string.format("interface : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
