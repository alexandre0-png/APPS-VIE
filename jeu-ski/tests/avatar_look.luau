-- Tests AvatarLook : apparence du personnage depuis l'équipement (rareté, couleurs VIP, budget de pièces). Logique pure.
local H = require("./lib/harness")
local Items = require("../src/ReplicatedStorage/Config/Items")
local Colors = require("../src/ReplicatedStorage/Config/Colors")
local AvatarLook = require("../src/ReplicatedStorage/Shared/AvatarLook")

local function inRange(rgb)
	for _, v in rgb do
		H.ok(type(v) == "number" and v >= 0 and v <= 255 and math.floor(v) == v, "rgb " .. tostring(v))
	end
end

H.test("équipement de départ : aucune teinte, aucune pièce (l'avatar garde son apparence)", function()
	local equipped = {
		skis = "ski_starter",
		snowboard = "board_starter",
		poles = "poles_starter",
		boots_ski = "bootski_starter",
		helmet = "helmet_starter",
		jacket = "jacket_starter",
		pants = "pants_starter",
	}
	local look = AvatarLook.compute(Items, Colors, equipped, {}, "ski")
	H.eq(next(look.tints), nil)
	H.eq(#look.parts, 0)
end)

H.test("teinte par rareté : légendaire ≠ commun, déterministe, valeurs 0..255 ; vendue ou non, jamais de performance", function()
	for rarity, base in AvatarLook.RarityTint do
		inRange(base)
		H.ok(Items.Rarities and table.find(Items.Rarities, rarity), "rareté connue " .. rarity)
	end
	local common = AvatarLook.itemTint(Items.byId("jacket_alpine"))
	local legendary = AvatarLook.itemTint(Items.byId("jacket_aurora"))
	H.ok(common and legendary and (common[1] ~= legendary[1] or common[3] ~= legendary[3]))
	inRange(legendary :: any)
	local again = AvatarLook.itemTint(Items.byId("jacket_aurora"))
	H.eq((again :: any)[1], (legendary :: any)[1], "déterministe")
	H.eq(AvatarLook.itemTint(Items.byId("jacket_starter")), nil, "départ : pas de teinte")
	H.eq(AvatarLook.itemTint(nil), nil)
	for _, bad in { "speed", "power", "stats" } do
		H.eq((AvatarLook.RarityTint :: any)[bad], nil)
	end
end)

H.test("objets équipés visibles : veste/pantalon/gants/chaussures teintent, casque/masque/sac/accessoire/bâtons deviennent des pièces", function()
	local equipped = {
		jacket = "jacket_summit",
		pants = "pants_cargo",
		gloves = "gloves_talus",
		boots_ski = "bootski_talon",
		skis = "ski_apex",
		helmet = "helmet_crystal",
		goggles = "goggles_prism",
		bag = "bag_ibex",
		accessory = "acc_marmot",
		poles = "poles_helios",
	}
	local look = AvatarLook.compute(Items, Colors, equipped, {}, "ski")
	for _, g in { "torso", "arms", "legs", "hands", "feet", "vehicle" } do
		H.ok(look.tints[g], "teinte " .. g)
	end
	local names = {}
	for _, p in look.parts do
		names[p.name] = true
		H.ok(table.find({ "Head", "Torso", "LeftHand", "RightHand", "LeftFoot", "RightFoot" }, p.attach), "ancrage connu " .. p.attach)
		inRange(p.rgb)
	end
	for _, n in { "Casque", "Masque", "Sac", "Accessoire", "BatonG", "BatonD" } do
		H.ok(names[n], "pièce " .. n)
	end
	H.ok(#look.parts <= AvatarLook.MaxParts)
end)

H.test("discipline : bâtons seulement en ski ; le véhicule suit la discipline (skis/planche)", function()
	local equipped = { poles = "poles_helios", skis = "ski_apex", snowboard = "board_nebula" }
	local ski = AvatarLook.compute(Items, Colors, equipped, {}, "ski")
	local board = AvatarLook.compute(Items, Colors, equipped, {}, "snowboard")
	H.eq(#ski.parts, 2)
	H.eq(#board.parts, 0, "pas de bâtons en snowboard")
	local a = AvatarLook.itemTint(Items.byId("ski_apex"))
	local b = AvatarLook.itemTint(Items.byId("board_nebula"))
	H.eq((ski.tints.vehicle :: any)[1], (a :: any)[1])
	H.eq((board.tints.vehicle :: any)[1], (b :: any)[1])
end)

H.test("couleurs VIP : l'emportent sur la rareté, colorent même un objet de départ ; sans couleur effective, rien", function()
	local equipped = { jacket = "jacket_summit", pants = "pants_starter", helmet = "helmet_starter" }
	local colors = { jacket = "c2", pants = "c3", helmet = "c8" }
	local look = AvatarLook.compute(Items, Colors, equipped, colors, "ski")
	H.eq(look.tints.torso[1], 200, "veste : rouge alpin c2")
	H.eq(look.tints.legs[3], 210, "pantalon de départ coloré : bleu glacier c3")
	H.eq(look.parts[1].name, "Casque", "casque de départ coloré : pièce visible")
	H.eq(look.parts[1].rgb[1], 215, "or c8")
	local none = AvatarLook.compute(Items, Colors, equipped, {}, "ski")
	H.ok(none.tints.torso[1] ~= 200, "sans couleur : teinte de rareté")
	H.eq(none.tints.legs, nil)
	H.eq(#none.parts, 0)
	-- couleur invalide ignorée
	local bad = AvatarLook.compute(Items, Colors, { pants = "pants_starter" }, { pants = "zz" }, "ski")
	H.eq(bad.tints.legs, nil)
end)

H.test("budget de pièces : jamais plus de MaxParts, priorité casque puis masque ; entrées inconnues ignorées", function()
	local equipped = { helmet = "helmet_boreal", goggles = "goggles_lumen", bag = "bag_expedition", accessory = "acc_edelweiss", poles = "poles_helios", trail = "trail_comet", jacket = "inconnu" }
	local look = AvatarLook.compute(Items, Colors, equipped, {}, "ski")
	H.ok(#look.parts <= AvatarLook.MaxParts)
	H.eq(look.parts[1].name, "Casque")
	H.eq(look.parts[2].name, "Masque")
	H.eq(look.tints.torso, nil, "objet inconnu : ignoré")
	-- budget réduit artificiellement
	local saved = AvatarLook.MaxParts
	AvatarLook.MaxParts = 2
	local small = AvatarLook.compute(Items, Colors, equipped, {}, "ski")
	AvatarLook.MaxParts = saved
	H.eq(#small.parts, 2)
	H.eq(small.parts[1].name, "Casque")
end)

H.test("signature : identique si rien de visible ne change, différente sinon (pas de rendu inutile à chaque gain d'XP)", function()
	local a = AvatarLook.signature({ helmet = "helmet_fox", jacket = "jacket_taiga" }, { jacket = "c2" }, "ski")
	local b = AvatarLook.signature({ jacket = "jacket_taiga", helmet = "helmet_fox" }, { jacket = "c2" }, "ski")
	H.eq(a, b, "indépendante de l'ordre")
	H.ok(a ~= AvatarLook.signature({ helmet = "helmet_fox", jacket = "jacket_taiga" }, { jacket = "c3" }, "ski"), "couleur")
	H.ok(a ~= AvatarLook.signature({ helmet = "helmet_fox" }, { jacket = "c2" }, "ski"), "équipement")
	H.ok(a ~= AvatarLook.signature({ helmet = "helmet_fox", jacket = "jacket_taiga" }, { jacket = "c2" }, "snowboard"), "discipline")
	H.eq(AvatarLook.signature({}, {}, nil), AvatarLook.signature({}, nil :: any, nil), "vide")
end)

H.test("casque : forme Block de taille explicite (pas de Ball à taille non cubique)", function()
	local look = AvatarLook.compute(Items, Colors, { helmet = "helmet_fox" }, {}, "ski")
	H.eq(look.parts[1].shape, "Block")
end)

local function names(look)
	local out = {}
	for _, p in look.parts do
		out[p.name] = (out[p.name] or 0) + 1
	end
	return out
end

H.test("fixations : une plaque par pied, ski ou planche selon la discipline, rien pour l'objet de départ", function()
	local ski = AvatarLook.compute(Items, Colors, { bindings_ski = "bindski_clasp", bindings_board = "bindboard_latch" }, {}, "ski")
	local n = names(ski)
	H.eq(n.FixationG, 1)
	H.eq(n.FixationD, 1)
	H.eq(#ski.parts, 2)
	local board = AvatarLook.compute(Items, Colors, { bindings_ski = "bindski_clasp", bindings_board = "bindboard_latch" }, {}, "snowboard")
	H.eq(#board.parts, 2)
	local c1 = AvatarLook.itemTint(Items.byId("bindski_clasp"))
	local c2 = AvatarLook.itemTint(Items.byId("bindboard_latch"))
	H.eq(ski.parts[1].rgb[1], (c1 :: any)[1])
	H.eq(board.parts[1].rgb[1], (c2 :: any)[1])
	H.eq(#AvatarLook.compute(Items, Colors, { bindings_ski = "bindski_starter" }, {}, "ski").parts, 0)
	for _, p in ski.parts do
		H.ok(p.offsetR6, "décalage R6 prévu")
		inRange(p.rgb)
	end
end)

H.test("chaussures : R15 teinte les pieds ; R6 (pas de pied) construit une paire de blocs", function()
	local eq = { boots_ski = "bootski_talon" }
	local r15 = AvatarLook.compute(Items, Colors, eq, {}, "ski", "R15")
	H.ok(r15.tints.feet)
	H.eq(#r15.parts, 0)
	local r6 = AvatarLook.compute(Items, Colors, eq, {}, "ski", "R6")
	H.eq(r6.tints.feet, nil, "pas de teinte de pied en R6")
	local n = names(r6)
	H.eq(n.BotteG, 1)
	H.eq(n.BotteD, 1)
	H.eq(AvatarLook.compute(Items, Colors, eq, {}, "ski").tints.feet ~= nil, true, "rig absent = R15")
	H.eq(#AvatarLook.compute(Items, Colors, { boots_ski = "bootski_starter" }, {}, "ski", "R6").parts, 0)
end)

H.test("budget par groupes : 8 pièces au plus, jamais une paire coupée, priorité casque > ... > fixations > bottes R6", function()
	local full = {
		helmet = "helmet_boreal",
		goggles = "goggles_lumen",
		bag = "bag_expedition",
		accessory = "acc_edelweiss",
		poles = "poles_helios",
		bindings_ski = "bindski_clasp",
		boots_ski = "bootski_talon",
	}
	local r15 = AvatarLook.compute(Items, Colors, full, {}, "ski", "R15")
	H.eq(#r15.parts, 8, "budget exactement rempli")
	local r6 = AvatarLook.compute(Items, Colors, full, {}, "ski", "R6")
	H.eq(#r6.parts, 8, "bottes R6 refusées : la paire ne tient pas, rien n'est coupé en deux")
	local n = names(r6)
	H.eq(n.BotteG, nil)
	H.eq(n.BotteD, nil)
	H.eq(n.FixationG, 1)
	-- budget réduit à 7 : la paire de fixations (dernière) disparaît en entier
	local saved = AvatarLook.MaxParts
	AvatarLook.MaxParts = 7
	local small = AvatarLook.compute(Items, Colors, full, {}, "ski", "R15")
	AvatarLook.MaxParts = saved
	H.eq(#small.parts, 6)
	H.eq(names(small).FixationG, nil)
	H.eq(names(small).BatonG, 1)
end)

H.test("traînée : description (couleur de rareté, débit borné) ; rien pour un slot vide ; aucun champ de performance", function()
	H.eq(AvatarLook.compute(Items, Colors, {}, {}, "ski").trail, nil)
	local seen = 0
	for _, it in Items.List do
		if it.slot == "trail" then
			local look = AvatarLook.compute(Items, Colors, { trail = it.id }, {}, "ski")
			if it.source == "starter" then
				H.eq(look.trail, nil)
			else
				seen += 1
				H.ok(look.trail, it.id)
				inRange(look.trail.rgb)
				H.ok(look.trail.rate > 0 and look.trail.rate <= AvatarLook.TrailMaxRate, it.id .. " débit borné")
				for _, bad in { "speed", "power", "grip" } do
					H.eq((look.trail :: any)[bad], nil)
				end
			end
		end
	end
	H.ok(seen >= 5, "tous les objets de traînée décrits")
	H.eq(#AvatarLook.compute(Items, Colors, { trail = "trail_comet" }, {}, "ski").parts, 0, "aucune pièce : l'effet est client")
	for rarity, rate in AvatarLook.TrailRate do
		H.ok(rate <= AvatarLook.TrailMaxRate, rarity)
	end
end)

H.finish("avatar_look")
