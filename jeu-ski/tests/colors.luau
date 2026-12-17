-- Tests couleurs personnalisées (passe Station VIP) : palette fixe, ColorCore, cohérence Config/Locale/Remotes,
-- aucune promesse non livrée dans le texte du passe. Cosmétique pur : aucune puissance.
local H = require("./lib/harness")
local Colors = require("../src/ReplicatedStorage/Config/Colors")
local Products = require("../src/ReplicatedStorage/Config/Products")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local Definitions = require("../src/ReplicatedStorage/Remotes/Definitions")
local ColorCore = require("../src/ServerScriptService/Boutique/ColorCore")
local Items = require("../src/ReplicatedStorage/Config/Items")
local ShopConfig = require("../src/ReplicatedStorage/Config/Shop")
local UI = require("../src/ReplicatedStorage/Config/UI")
local ErrorCodes = require("../src/ServerScriptService/Boutique/ErrorCodes")

local core = ColorCore.new(Colors)

H.test("palette : 8 teintes fixes, ids uniques, rgb valides, noms en 6 langues, aucun champ de performance", function()
	H.eq(#Colors.Palette, 8)
	local seen = {}
	for _, c in Colors.Palette do
		H.ok(not seen[c.id], "doublon " .. c.id)
		seen[c.id] = true
		H.eq(#c.rgb, 3)
		for _, v in c.rgb do
			H.ok(type(v) == "number" and v >= 0 and v <= 255 and math.floor(v) == v, "rgb " .. c.id)
		end
		local e = Locale.Strings[c.nameKey]
		H.ok(e, c.nameKey)
		for _, lang in Locale.Languages do
			H.ok(e[lang] and #e[lang] > 0, c.nameKey .. " " .. lang)
		end
		for _, bad in { "speed", "power", "grip", "stability", "stats" } do
			H.eq(c[bad], nil, c.id .. "." .. bad)
		end
	end
	H.eq(#Colors.Slots, 3)
	H.ok(table.find(Colors.Slots, "jacket") and table.find(Colors.Slots, "helmet") and table.find(Colors.Slots, "pants"))
	H.ok(Products.GamePasses[Colors.Pass], "le passe requis existe")
	H.ok(Products.GamePasses[Colors.Pass].perks.customColors, "perk déclaré")
end)

H.test("remote SetColor : emplacements et couleurs validés par le routeur = Config/Colors (aucune dérive)", function()
	local def = Definitions.Definitions[Definitions.Names.SetColor]
	H.eq(def.direction, "c2s")
	H.eq(def.kind, "Function")
	local slotEnum, colorEnum = def.args[1].enum, def.args[2].enum
	H.eq(#slotEnum, #Colors.Slots)
	for _, s in Colors.Slots do
		H.ok(table.find(slotEnum, s), "emplacement " .. s)
	end
	H.eq(#colorEnum, #Colors.Palette + 1)
	for _, c in Colors.Palette do
		H.ok(table.find(colorEnum, c.id), "couleur " .. c.id)
	end
	H.ok(table.find(colorEnum, Colors.None))
	H.eq(Definitions.Definitions[Definitions.Names.ColorsState].direction, "c2s")
end)

H.test("choix : exige le passe, valide emplacement et couleur, n'écrit rien en cas de refus", function()
	local state = {}
	H.eq(select(2, core:set(state, "jacket", "c3", false)), "no_pass")
	H.eq(next(state), nil, "rien écrit sans passe")
	H.eq(select(2, core:set(state, "gloves", "c3", true)), "bad_slot")
	H.eq(select(2, core:set(state, "jacket", "c9", true)), "bad_color")
	H.eq(select(2, core:set(state, "jacket", 5 :: any, true)), "bad_color")
	H.eq(select(2, core:set(state, 7 :: any, "c1", true)), "bad_slot")
	H.eq(next(state), nil)
	H.ok(core:set(state, "jacket", "c3", true))
	H.ok(core:set(state, "helmet", "c8", true))
	H.ok(core:set(state, "pants", "c1", true))
	H.eq(state.jacket, "c3")
	H.eq(state.helmet, "c8")
	H.eq(state.pants, "c1")
end)

H.test("retrait : « none » rétablit la couleur d'origine, permis sans passe", function()
	local state = { jacket = "c3" }
	H.ok(core:set(state, "jacket", "none", false))
	H.eq(state.jacket, nil)
	H.eq(select(2, core:set(state, "gloves", "none", false)), "bad_slot")
end)

H.test("application : seulement avec le passe, entrées valides seulement ; passe perdu = couleurs en veille, pas détruites", function()
	local state = { jacket = "c3", helmet = "zz", pants = "c8", gloves = "c1" }
	local with = core:effective(state, true)
	H.eq(with.jacket, "c3")
	H.eq(with.pants, "c8")
	H.eq(with.helmet, nil, "id invalide ignoré")
	H.eq(with.gloves, nil, "emplacement inconnu ignoré")
	H.eq(next(core:effective(state, false)), nil, "sans passe : aucune couleur appliquée")
	H.eq(state.jacket, "c3", "choix conservé en veille")
	H.eq(next(core:effective(nil :: any, true)), nil)
	local snap = core:snapshot(state)
	H.eq(snap.jacket, "c3")
	snap.jacket = "c2"
	H.eq(state.jacket, "c3", "copie indépendante")
end)

H.test("erreurs localisées : no_pass et bad_color connus du client en 6 langues", function()
	for _, code in { "no_pass", "bad_color", "bad_slot" } do
		local key = ErrorCodes.key(code)
		H.eq(key, "shop.err." .. code)
		local e = Locale.Strings[key]
		H.ok(e, key)
		for _, lang in Locale.Languages do
			H.ok(e[lang] and #e[lang] > 0, key .. " " .. lang)
		end
	end
end)

-- Promesses de vente = ce qui existe. Chaque mot annoncé est relié à une preuve dans le dépôt ; toute promesse en trop ou en moins casse ce test.
local WORDS = {
	colors = { fr = "couleurs personnalisées", en = "custom colors", es = "colores personalizados", de = "eigene farben", pt = "cores personalizadas", it = "colori personalizzati" },
	lounge = { fr = "salon vip", en = "vip lounge", es = "salón vip", de = "vip-lounge", pt = "salão vip", it = "sala vip" },
}

H.test("honnêteté de la vente : le texte annonce exactement 5 objets, 6 tenues (au lieu de 3), couleurs personnalisées, salon VIP", function()
	local e = Locale.Strings["product.station_vip.desc"]
	for _, lang in Locale.Languages do
		local text = string.lower(e[lang])
		H.ok(string.find(text, "5 ", 1, true), lang .. " : 5 objets")
		H.ok(string.find(text, "6 ", 1, true) and string.find(text, "3", 1, true), lang .. " : 6 tenues au lieu de 3")
		H.ok(string.find(text, WORDS.colors[lang], 1, true), lang .. " : couleurs personnalisées")
		H.ok(string.find(text, WORDS.lounge[lang], 1, true), lang .. " : salon VIP")
		for _, banned in { "emote", "trail", "traînée", "exclusive", "exclusif", "speed", "vitesse", "x2", "double" } do
			H.ok(not string.find(text, banned, 1, true), lang .. " promet « " .. banned .. " »")
		end
	end
end)

H.test("honnêteté de la vente : preuves de chaque promesse (5 objets VIP, 6 tenues, couleurs, salon)", function()
	local pass = Products.GamePasses.station_vip
	H.eq(#pass.items, 5, "5 objets cosmétiques VIP")
	for _, id in pass.items do
		local item = Items.byId(id)
		H.ok(item and item.source == "vip", id .. " existe et vient du passe")
	end
	H.eq(pass.perks.outfitSlots, 6)
	H.eq(ShopConfig.Outfits.baseSlots, 3)
	H.ok(pass.perks.customColors and Colors.Pass == "station_vip" and #Colors.Palette == 8)
	H.ok(pass.perks.lounge, "salon déclaré")
	H.eq(UI.Colors.Enabled, true, "sélecteur de couleurs actif")
	local fs = require("@lune/fs")
	local root = if fs.isDir("src") then "src" else "jeu-ski/src"
	local lounge = fs.readFile(root .. "/ServerScriptService/Village/VipLounge.server.luau")
	H.ok(string.find(lounge, 'optionalModule(ServerScriptService, "Boutique")', 1, true), "salon : branché sur Boutique")
	H.ok(string.find(lounge, "hasAccess", 1, true), "salon : accès décidé par Kit.hasAccess (Boutique.hasVip)")
	H.ok(string.find(fs.readFile(root .. "/ReplicatedStorage/Shared/VipLoungeKit.luau"), "hasVip", 1, true), "Kit : lit hasVip")
	H.ok(string.find(fs.readFile(root .. "/ReplicatedStorage/Config/DecorModels.luau"), "Lodge_VIP", 1, true), "Lodge_VIP au catalogue")
	-- aucun objet VIP n'a de statistique de performance
	for _, id in pass.items do
		for _, bad in { "speed", "power", "grip", "stability" } do
			H.eq(Items.byId(id)[bad], nil, id .. "." .. bad)
		end
	end
end)

H.finish("colors")
