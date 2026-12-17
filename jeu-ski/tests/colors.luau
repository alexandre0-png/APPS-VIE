-- Tests couleurs personnalisées (passe Station VIP) : palette fixe, ColorCore, cohérence Config/Locale/Remotes,
-- aucune promesse non livrée dans le texte du passe. Cosmétique pur : aucune puissance.
local H = require("./lib/harness")
local Colors = require("../src/ReplicatedStorage/Config/Colors")
local Products = require("../src/ReplicatedStorage/Config/Products")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local Definitions = require("../src/ReplicatedStorage/Remotes/Definitions")
local ColorCore = require("../src/ServerScriptService/Boutique/ColorCore")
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

H.test("honnêteté de la vente : le texte de Station VIP ne promet que ce qui existe (ni salon VIP, ni couleurs tant que non livrés)", function()
	local e = Locale.Strings["product.station_vip.desc"]
	for _, lang in Locale.Languages do
		local text = string.lower(e[lang])
		for _, banned in { "salon", "lounge", "couleur", "color", "farbe", "colore", "cor ", "cores", "colores" } do
			H.ok(not string.find(text, banned, 1, true), lang .. " promet « " .. banned .. " »")
		end
		H.ok(string.find(e[lang], "6", 1, true), lang .. " : 6 emplacements de tenues annoncés")
	end
end)

H.finish("colors")
