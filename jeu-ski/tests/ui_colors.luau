-- Tests du modèle pur du sélecteur de couleurs (Shared/UI/ColorsModel) : réponses ColorsState / SetColor valides et hostiles,
-- lignes de pastilles, sélection, droits (passe), clés d'erreur, textes en 6 langues et limites de longueur, gating de Config/UI.Colors.
local H = require("./lib/harness")
local Colors = require("../src/ReplicatedStorage/Config/Colors")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local LocaleUI = require("../src/ReplicatedStorage/Config/LocaleUI")
local UI = require("../src/ReplicatedStorage/Config/UI")
local ColorsModel = require("../src/ReplicatedStorage/Shared/UI/ColorsModel")

Locale.merge(LocaleUI)
local LANGS = { "fr", "en", "es", "de", "pt", "it" }

H.test("gating : Config/UI.Colors.Enabled est true (rendu livré) ; isEnabled exige exactement true", function()
	H.eq(UI.Colors.Enabled, true)
	H.eq(ColorsModel.isEnabled(UI.Colors), true)
	H.eq(ColorsModel.isEnabled({ Enabled = false }), false)
	H.eq(ColorsModel.isEnabled({ Enabled = true }), true)
	for _, bad in { 1, "true", {}, false } do
		H.eq(ColorsModel.isEnabled({ Enabled = bad }), false)
	end
	H.eq(ColorsModel.isEnabled(nil), false)
	H.eq(ColorsModel.isEnabled("x"), false)
end)

H.test("ColorsState valide : owned + couleurs connues", function()
	local s = ColorsModel.normalizeState({ owned = true, colors = { jacket = "c2", pants = "c8" } }, Colors)
	H.ok(s ~= nil)
	H.eq(s.owned, true)
	H.eq(s.colors.jacket, "c2")
	H.eq(s.colors.pants, "c8")
	H.eq(s.colors.helmet, nil)
end)

H.test("ColorsState : valeurs inconnues ignorées (emplacement, id, type)", function()
	local s = ColorsModel.normalizeState({ owned = false, colors = { jacket = "zz", helmet = 5, skis = "c1", pants = { "c1" }, [1] = "c1" } }, Colors)
	H.ok(s ~= nil)
	H.eq(s.owned, false)
	H.eq(next(s.colors), nil)
end)

H.test("ColorsState hostile : nil, non table, owned non booléen, colors non table -> nil", function()
	for _, bad in { "x", 5, true } do
		H.eq(ColorsModel.normalizeState(bad, Colors), nil)
	end
	H.eq(ColorsModel.normalizeState(nil, Colors), nil)
	for _, owned in { 1, "true", "yes", {}, 0 } do
		H.eq(ColorsModel.normalizeState({ owned = owned, colors = {} }, Colors), nil)
	end
	H.eq(ColorsModel.normalizeState({ colors = {} }, Colors), nil)
	for _, colors in { "c1", 3, true } do
		H.eq(ColorsModel.normalizeState({ owned = true, colors = colors }, Colors), nil)
	end
	H.eq(ColorsModel.normalizeState({ owned = true }, Colors), nil)
	H.ok(ColorsModel.normalizeState({ owned = true, colors = {} }, nil) ~= nil, "config absente : état vide, sans erreur")
end)

H.test("SetColor : succès avec colors ; succès sans liste exploitable ; échecs et erreurs", function()
	local r = ColorsModel.normalizeSet({ ok = true, colors = { helmet = "c3", jacket = "bad" } }, Colors)
	H.eq(r.ok, true)
	H.eq(r.colors.helmet, "c3")
	H.eq(r.colors.jacket, nil)
	local r2 = ColorsModel.normalizeSet({ ok = true, colors = "x" }, Colors)
	H.eq(r2.ok, true)
	H.eq(r2.colors, nil)
	H.eq(ColorsModel.normalizeSet({ ok = true }, Colors).colors, nil)
	H.eq(ColorsModel.normalizeSet({ ok = false, err = "shop.err.no_pass" }, Colors).errKey, "shop.err.no_pass")
	H.eq(ColorsModel.normalizeSet({ ok = false, err = "bad_color" }, Colors).errKey, "shop.err.bad_color")
	H.eq(ColorsModel.normalizeSet({ ok = false, err = "shop.err.bad_slot" }, Colors).errKey, "shop.err.bad_slot")
	H.eq(ColorsModel.normalizeSet({ ok = false, err = "inconnue" }, Colors).errKey, "ui.common.error.body")
	H.eq(ColorsModel.normalizeSet({ ok = false, err = {} }, Colors).errKey, "ui.common.error.body")
end)

H.test("SetColor hostile : ok non strictement true ou réponse non table = échec générique", function()
	for _, bad in { "ok", 1, true } do
		local r = ColorsModel.normalizeSet(bad, Colors)
		H.eq(r.ok, false)
		H.eq(r.errKey, "ui.common.error.body")
	end
	H.eq(ColorsModel.normalizeSet(nil, Colors).ok, false)
	for _, ok in { 1, "true", {}, 0 } do
		H.eq(ColorsModel.normalizeSet({ ok = ok, colors = {} }, Colors).ok, false)
	end
end)

H.test("clés d'erreur serveur : présentes dans les 6 langues", function()
	for _, key in { "shop.err.no_pass", "shop.err.bad_color", "shop.err.bad_slot", "ui.common.error.body" } do
		for _, lang in LANGS do
			local text = Locale.get(key, lang)
			H.ok(type(text) == "string" and #text > 0, key .. " " .. lang)
		end
	end
end)

H.test("canPick : « aucune » toujours ; teinte seulement avec le passe ; id invalide refusé", function()
	local no = { owned = false, colors = {} }
	local yes = { owned = true, colors = {} }
	H.eq(ColorsModel.canPick(no, Colors.None, Colors), true)
	H.eq(ColorsModel.canPick(no, "c1", Colors), false)
	H.eq(ColorsModel.canPick(yes, "c1", Colors), true)
	H.eq(ColorsModel.canPick(yes, 5, Colors), false)
	H.eq(ColorsModel.canPick(nil, "c1", Colors), false)
	H.eq(ColorsModel.canPick(yes, "c1", nil), false)
end)

H.test("lignes : 3 emplacements x 8 pastilles, sélection, « aucune » par défaut", function()
	local rows = ColorsModel.rows({ owned = true, colors = { jacket = "c4" } }, Colors)
	H.eq(#rows, 3)
	H.eq(rows[1].slot, "jacket")
	H.eq(#rows[1].swatches, 8)
	H.eq(rows[1].none.selected, false)
	H.eq(rows[1].selectedNameKey, "color.pine_green")
	local picked = 0
	for _, sw in rows[1].swatches do
		if sw.selected then
			picked += 1
			H.eq(sw.id, "c4")
		end
	end
	H.eq(picked, 1)
	H.eq(rows[2].none.selected, true)
	H.eq(rows[2].selectedNameKey, nil)
	H.eq(rows[1].none.id, "none")
	H.eq(#ColorsModel.rows(nil, Colors), 3)
	H.eq(#ColorsModel.rows({ owned = true, colors = "x" }, Colors), 3)
	H.eq(#ColorsModel.rows({}, nil), 0)
end)

H.test("palette : entrées malformées ou dupliquées écartées, rgb borné", function()
	local cfg = {
		None = "none",
		Slots = { "jacket", 5, "" },
		Palette = {
			{ id = "a", nameKey = "color.gold", rgb = { 1, 2, 3 } },
			{ id = "a", nameKey = "color.gold", rgb = { 1, 2, 3 } },
			{ id = "b", nameKey = "color.gold", rgb = { 1, 2 } },
			{ id = "c", nameKey = "color.gold", rgb = { 1, 2, 300 } },
			{ id = "d", rgb = { 1, 2, 3 } },
			{ id = "none", nameKey = "color.gold", rgb = { 1, 2, 3 } },
			"x",
			{ id = "e", nameKey = "color.gold", rgb = { 0, 255.9, 7 } },
			{ id = "f", nameKey = "color.gold", rgb = { 0, 254.9, 7 } },
		},
	}
	local pal = ColorsModel.palette(cfg)
	H.eq(#pal, 2)
	H.eq(pal[2].id, "f")
	H.eq(pal[2].rgb[2], 254)
	H.eq(#ColorsModel.slots(cfg), 1)
	H.eq(#ColorsModel.palette(nil), 0)
end)

H.test("Config/Colors réelle : 8 teintes, noms et rgb valides, noms présents en 6 langues", function()
	local pal = ColorsModel.palette(Colors)
	H.eq(#pal, #Colors.Palette)
	H.eq(#pal, 8)
	for _, entry in pal do
		for _, lang in LANGS do
			local text = Locale.get(entry.nameKey, lang)
			H.ok(type(text) == "string" and #text > 0, entry.nameKey .. " " .. lang)
		end
	end
end)

H.test("textes du sélecteur : 6 langues, limites de longueur par suffixe", function()
	local keys = { "ui.colors.title.title", "ui.colors.hint.hint", "ui.colors.none.btn", "ui.colors.default.label", "ui.colors.error.body" }
	for _, slot in Colors.Slots do
		table.insert(keys, "ui.colors.slot_" .. slot .. ".label")
	end
	for _, key in keys do
		local entry = Locale.Strings[key]
		H.ok(entry ~= nil, "clé absente " .. key)
		local suffix = string.match(key, "%.(%a+)$")
		local limit = UI.LengthLimits[suffix]
		for _, lang in LANGS do
			local text = entry[lang]
			H.ok(type(text) == "string" and #text > 0, key .. " " .. lang)
			H.ok(utf8.len(text) <= limit, string.format("%s %s : %d > %d", key, lang, utf8.len(text), limit))
		end
	end
	-- « Veste : <nom de couleur> » doit tenir dans LengthLimits.label (36) dans toutes les langues
	for _, slot in Colors.Slots do
		for _, entry in Colors.Palette do
			for _, lang in LANGS do
				local text = Locale.get("ui.colors.slot_" .. slot .. ".label", lang) .. " : " .. Locale.get(entry.nameKey, lang)
				H.ok(utf8.len(text) <= UI.LengthLimits.label, text)
			end
		end
	end
end)

H.finish("ui_colors")
