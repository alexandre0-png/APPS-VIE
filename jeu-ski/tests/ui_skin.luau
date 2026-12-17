-- Tests du kit d'interface « Hiver » : cohérence des images (ids, découpes 9-slice, états des boutons) et calculs purs (SkinModel).
local H = require("./lib/harness")
local UIAssets = require("../src/ReplicatedStorage/Config/UIAssets")
local UI = require("../src/ReplicatedStorage/Config/UI")
local SkinModel = require("../src/ReplicatedStorage/Shared/UI/SkinModel")

H.test("kit : images cohérentes (ids, découpes dans l'image, boutons avec hover et press)", function()
	local problems = SkinModel.validate(UIAssets.Images)
	H.eq(#problems, 0, table.concat(problems, " ; "))
end)

H.test("kit : images exigées par l'interface présentes (panneaux, onglets, barres, cœurs, icônes)", function()
	local need = {
		"panel_ice",
		"panel_frost",
		"panel_dark",
		"toast",
		"title_bar",
		"input",
		"tab_off",
		"tab_on",
		"bar_track",
		"bar_fill",
		"bar_fill_gold",
		"bar_fill_red",
		"toggle_on",
		"toggle_off",
		"slider_knob",
		"heart_full",
		"heart_half",
		"heart_empty",
		"round",
		"round_hover",
		"round_press",
		"icon_close",
		"icon_check",
		"icon_gear",
		"icon_help",
		"icon_sound_on",
		"icon_sound_off",
		"icon_coin",
		"icon_star",
		"icon_trophy",
		"icon_lift",
		"icon_board",
		"icon_map",
		"icon_bag",
		"icon_crown",
		"icon_snowflake",
		"icon_snowball",
		"icon_clock",
		"icon_arrow",
		"icon_plus",
		"icon_lock",
		"icon_menu",
		"icon_bolt",
	}
	for _, name in need do
		H.ok(UIAssets.Images[name] ~= nil, "image manquante : " .. name)
	end
end)

H.test("kit : polices et palette complètes", function()
	for _, key in { "title", "body", "number" } do
		H.ok(type(UIAssets.Fonts[key]) == "string", "police " .. key)
	end
	for _, key in { "text", "textOutline", "textDark", "navy", "gold", "danger", "success" } do
		local c = UIAssets.Palette[key]
		H.ok(c ~= nil and #c == 3, "couleur " .. key)
		for _, v in c do
			H.ok(v >= 0 and v <= 255, "composante " .. key)
		end
	end
end)

H.test("skin : échelle d'un bouton = corps exact, neige débordante, appui (valeurs lues dans UIAssets)", function()
	local def = UIAssets.Images.button_ice
	local body = def.size[2] - (def.padTop or 0)
	local s = SkinModel.scaleForBody(def, 48)
	H.ok(math.abs(s - 48 / body) < 1e-9, "échelle 48/corps")
	H.ok(math.abs(SkinModel.topOverflow(def, s) + (def.padTop or 0) * s) < 1e-9, "neige = padTop * échelle")
	H.ok(math.abs(SkinModel.bodyHeight(def) * s - 48) < 1e-9, "corps à l'écran = 48")
	local press = UIAssets.Images.button_ice_press
	H.ok(math.abs(SkinModel.pressOffset(press, s) - (press.pressedOffset :: number) * s) < 1e-9, "enfoncement")
	H.eq(SkinModel.pressOffset(def, s), 0)
	H.eq(SkinModel.pressOffset(nil, s), 0)
	local rect = SkinModel.sliceRect(def) :: { number }
	H.eq(rect[1], def.slice.l)
	H.eq(rect[2], def.slice.t)
	H.eq(rect[3], def.size[1] - def.slice.r)
	H.eq(rect[4], def.size[2] - def.slice.b)
	H.eq(SkinModel.sliceRect(UIAssets.Images.icon_coin), nil)
end)

H.test("skin : le centre 9-slice d'un bouton reste positif pour toutes les tailles tactiles (corps >= 44 px)", function()
	for _, body in { 44, 48, 56, 64, 96 } do
		local def = UIAssets.Images.button_gold
		local s = SkinModel.scaleForBody(def, body)
		local _, minH = SkinModel.minSize(def, s)
		H.ok(minH <= body + 1e-6, "corps " .. body .. " >= minimum " .. minH)
	end
end)

H.test("skin : variantes de bouton selon le type d'écran", function()
	H.eq(SkinModel.variantOf("flat"), "ice")
	H.eq(SkinModel.variantOf("primary"), "gold")
	H.eq(SkinModel.variantOf("toggleOn"), "gold")
	H.eq(SkinModel.variantOf("danger"), "red")
	H.eq(SkinModel.variantOf(nil), "ice")
	H.eq(SkinModel.variantOf("inconnu"), "ice")
	H.eq(SkinModel.buttonImage("gold"), "button_gold")
	H.eq(SkinModel.buttonImage("gold", "hover"), "button_gold_hover")
	H.eq(SkinModel.buttonImage("red", "press"), "button_red_press")
end)

H.test("skin : cœurs et jauges bornés", function()
	H.eq(table.concat(SkinModel.hearts(6, 5), ","), "heart_full,heart_full,heart_half")
	H.eq(table.concat(SkinModel.hearts(6, 0), ","), "heart_empty,heart_empty,heart_empty")
	H.eq(table.concat(SkinModel.hearts(4, 99), ","), "heart_full,heart_full")
	H.eq(table.concat(SkinModel.hearts(5, 5), ","), "heart_full,heart_full,heart_half")
	H.eq(#SkinModel.hearts(0, 3), 0)
	H.eq(SkinModel.fraction(5, 10), 0.5)
	H.eq(SkinModel.fraction(-3, 10), 0)
	H.eq(SkinModel.fraction(30, 10), 1)
	H.eq(SkinModel.fraction(1, 0), 0)
	H.eq(SkinModel.fraction(0 / 0, 10), 0)
	H.eq(SkinModel.barFillImage("gold"), "bar_fill_gold")
	H.eq(SkinModel.barFillImage(nil), "bar_fill")
end)

H.test("skin : compteur animé monotone, borné, exact aux extrémités", function()
	H.eq(SkinModel.countValue(100, 350, 0), 100)
	H.eq(SkinModel.countValue(100, 350, 1), 350)
	H.eq(SkinModel.countValue(100, 350, 2), 350)
	H.eq(SkinModel.countValue(100, 350, -1), 100)
	local prev = 100
	for i = 0, 20 do
		local v = SkinModel.countValue(100, 350, i / 20)
		H.ok(v >= prev, "monotone")
		prev = v
	end
	H.eq(SkinModel.countValue(500, 200, 1), 200)
end)

H.test("skin : insets d'un panneau excluent la neige du haut (échelle 1x convertie par la densité)", function()
	local def = UIAssets.Images.panel_ice
	local actual = SkinModel.actualScale("panel_ice", def, 0.5)
	local i = SkinModel.insets(def, actual, 1)
	H.ok(math.abs(i.left - def.slice.l * actual) < 1e-9)
	H.ok(math.abs(i.top - (def.slice.t - def.padTop) * actual) < 1e-9, "neige exclue")
	H.eq(SkinModel.insets(UIAssets.Images.icon_coin, 1, 1).left, 0)
end)

H.test("menu : chaque écran a une icône du kit", function()
	for _, entry in UI.Menu.Screens do
		H.ok(entry.icon ~= nil and UIAssets.Images[entry.icon] ~= nil, "icône de " .. entry.id)
	end
end)

H.test("skin : densité du kit (1x ou 2x) conserve l'épaisseur des bords à l'écran", function()
	local def1 = { id = 1, size = { 256, 282 }, slice = { l = 44, t = 66, r = 44, b = 60 }, padTop = 26 }
	local def2 = { id = 1, size = { 512, 564 }, slice = { l = 88, t = 132, r = 88, b = 120 }, padTop = 52 }
	H.eq(SkinModel.density("panel_ice", def1), 1)
	H.eq(SkinModel.density("panel_ice", def2), 2)
	H.eq(SkinModel.density("panel_ice", nil), 1)
	local a = SkinModel.insets(def1, SkinModel.actualScale("panel_ice", def1, 0.5), 1)
	local b = SkinModel.insets(def2, SkinModel.actualScale("panel_ice", def2, 0.5), 1)
	H.ok(math.abs(a.left - b.left) < 1e-9 and math.abs(a.top - b.top) < 1e-9, "mêmes marges à l'écran")
	-- boutons : l'échelle dérive de la hauteur du corps, donc indépendante de la densité
	local b1 = { id = 1, size = { 256, 111 }, padTop = 15 }
	local b2 = { id = 1, size = { 512, 222 }, padTop = 30 }
	H.ok(math.abs(SkinModel.scaleForBody(b1, 48) * 2 - SkinModel.scaleForBody(b2, 48) * 4) < 1e-9)
	H.eq(SkinModel.scaleForBody(b2, 96) * b2.size[2] - SkinModel.scaleForBody(b2, 96) * b2.padTop, 96)
end)

H.finish("ui_skin")
