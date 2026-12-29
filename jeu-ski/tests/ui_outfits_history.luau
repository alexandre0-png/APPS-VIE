-- Tests des modèles purs des onglets « Tenues » et « Historique » de la Boutique (Shared/UI/OutfitsModel, HistoryModel) :
-- normalisation des retours serveur (valides, malformés, hostiles), borne N <= 12, résumé d'un emplacement, date UTC,
-- tri et plafond de l'historique, clés de texte présentes dans les 6 langues.
local H = require("./lib/harness")
local Items = require("../src/ReplicatedStorage/Config/Items")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local LocaleUI = require("../src/ReplicatedStorage/Config/LocaleUI")
local Products = require("../src/ReplicatedStorage/Config/Products")
local OutfitsModel = require("../src/ReplicatedStorage/Shared/UI/OutfitsModel")
local HistoryModel = require("../src/ReplicatedStorage/Shared/UI/HistoryModel")

Locale.merge(LocaleUI)

-- Tenues -------------------------------------------------------------------------------------------
H.test("OutfitsState : 3 emplacements, vides et remplis, clés texte ou nombre", function()
	local s = OutfitsModel.normalizeState({ slots = 3, outfits = { ["1"] = { helmet = "h1", jacket = "j1" }, [2] = { skis = "s1" } } }, Items)
	H.ok(s ~= nil)
	H.eq(s.slots, 3)
	H.eq(#s.list, 3)
	H.eq(s.list[1].count, 2)
	H.eq(s.list[2].count, 1)
	H.eq(s.list[3].count, 0)
	H.eq(s.list[1].index, 1)
end)

H.test("OutfitsState : bornes de slots (<= 12, >= 1, décimal arrondi, invalide -> nil)", function()
	H.eq(OutfitsModel.normalizeState({ slots = 99, outfits = {} }, Items).slots, 12)
	H.eq(OutfitsModel.normalizeState({ slots = 6.9, outfits = {} }, Items).slots, 6)
	H.eq(OutfitsModel.normalizeState({ slots = 1, outfits = {} }, Items).slots, 1)
	for _, bad in { 0, -2, 0 / 0, math.huge, "3", true, {} } do
		H.eq(OutfitsModel.normalizeState({ slots = bad, outfits = {} }, Items), nil)
	end
	H.eq(OutfitsModel.normalizeState(nil, Items), nil)
	H.eq(OutfitsModel.normalizeState("x", Items), nil)
	H.eq(OutfitsModel.normalizeState({ outfits = {} }, Items), nil)
end)

H.test("OutfitsState : outfits absent ou hostile -> emplacements vides, entrées invalides écartées, index hors bornes ignorés", function()
	local s = OutfitsModel.normalizeState({ slots = 3 }, Items)
	H.eq(s.list[1].count + s.list[2].count + s.list[3].count, 0)
	s = OutfitsModel.normalizeState({ slots = 3, outfits = { ["1"] = "oops", ["2"] = { helmet = 5, [1] = "x", [""] = "y", jacket = "" }, ["9"] = { helmet = "h" } } }, Items)
	H.eq(s.list[1].count, 0)
	H.eq(s.list[2].count, 0)
	H.eq(#s.list, 3)
	s = OutfitsModel.normalizeState({ slots = 3, outfits = { ["1"] = { [string.rep("k", 40)] = "a", helmet = string.rep("i", 80) } } }, Items)
	H.eq(s.list[1].count, 0)
end)

H.test("entrées triées dans l'ordre du catalogue, clés inconnues ensuite", function()
	local s = OutfitsModel.normalizeState({ slots = 3, outfits = { ["1"] = { zzz = "a", jacket = "j", helmet = "h", skis = "s" } } }, Items)
	local keys = {}
	for _, e in s.list[1].entries do
		table.insert(keys, e.key)
	end
	H.eq(table.concat(keys, ","), "skis,helmet,jacket,zzz")
end)

H.test("emplacements bonus VIP : seulement si slots > 3 et index > 3", function()
	H.ok(not OutfitsModel.isBonus(3, 3))
	H.ok(not OutfitsModel.isBonus(4, 3))
	H.ok(not OutfitsModel.isBonus(3, 6))
	H.ok(OutfitsModel.isBonus(4, 6))
	H.ok(OutfitsModel.isBonus(6, 6))
end)

H.test("SaveOutfit : succès avec liste, succès sans liste, erreurs", function()
	local r = OutfitsModel.normalizeSave({ ok = true, slots = 3, outfits = { ["1"] = { helmet = "h" } } }, Items)
	H.ok(r.ok and r.state ~= nil and r.state.list[1].count == 1)
	r = OutfitsModel.normalizeSave({ ok = true }, Items)
	H.ok(r.ok and r.state == nil)
	r = OutfitsModel.normalizeSave({ ok = false, err = "shop.err.outfit_slot" }, Items)
	H.ok(not r.ok)
	H.eq(r.err, "shop.err.outfit_slot")
	r = OutfitsModel.normalizeSave({ ok = false, err = 5 }, Items)
	H.ok(not r.ok and r.err == nil)
	for _, bad in { "x", 3, true } do
		r = OutfitsModel.normalizeSave(bad, Items)
		H.ok(not r.ok)
	end
	r = OutfitsModel.normalizeSave(nil, Items)
	H.ok(not r.ok)
	r = OutfitsModel.normalizeSave({ ok = "true" }, Items)
	H.ok(not r.ok)
end)

H.test("ApplyOutfit : skipped compté sans doublon ni valeur invalide, plafonné", function()
	local r = OutfitsModel.normalizeApply({ ok = true, skipped = { "a", "b", "a", 5, {} }, slots = 6 })
	H.ok(r.ok)
	H.eq(r.skipped, 2)
	H.eq(r.slots, 6)
	r = OutfitsModel.normalizeApply({ ok = true })
	H.ok(r.ok and r.skipped == 0)
	r = OutfitsModel.normalizeApply({ ok = true, skipped = "x" })
	H.eq(r.skipped, 0)
	local many = {}
	for i = 1, 300 do
		many[i] = "id" .. i
	end
	H.eq(OutfitsModel.normalizeApply({ ok = true, skipped = many }).skipped, 99)
	r = OutfitsModel.normalizeApply({ ok = false, err = "shop.err.not_loaded" })
	H.ok(not r.ok)
	H.eq(r.err, "shop.err.not_loaded")
	H.ok(not OutfitsModel.normalizeApply(nil).ok)
	H.ok(not OutfitsModel.normalizeApply("x").ok)
end)

H.test("résumé d'un emplacement : vide, noms limités à 3, objet retiré du catalogue", function()
	local nameOf = function(item)
		return item.id
	end
	local sample = {}
	for _, item in Items.List do
		if #sample < 5 then
			table.insert(sample, item)
		end
	end
	H.ok(OutfitsModel.summary(nil, Items, nameOf).empty)
	H.ok(OutfitsModel.summary({ index = 1, entries = {}, count = 0 }, Items, nameOf).empty)
	local entries = {}
	for i, item in sample do
		table.insert(entries, { key = "k" .. i, itemId = item.id })
	end
	local s = OutfitsModel.summary({ index = 1, entries = entries, count = #entries }, Items, nameOf)
	H.ok(not s.empty)
	H.eq(#s.names, 3)
	H.eq(s.more, #entries - 3)
	local ghost = OutfitsModel.summary({ index = 1, entries = { { key = "helmet", itemId = "n_existe_pas" } }, count = 1 }, Items, nameOf)
	H.ok(not ghost.empty)
	H.eq(#ghost.names, 0)
	H.eq(ghost.more, 1)
end)

-- Historique ---------------------------------------------------------------------------------------
H.test("date UTC : bornes et années bissextiles", function()
	H.eq(HistoryModel.formatDate(0), "1970-01-01")
	H.eq(HistoryModel.formatDate(86399), "1970-01-01")
	H.eq(HistoryModel.formatDate(86400), "1970-01-02")
	H.eq(HistoryModel.formatDate(951782400), "2000-02-29")
	H.eq(HistoryModel.formatDate(951868800), "2000-03-01")
	H.eq(HistoryModel.formatDate(1709164800), "2024-02-29")
	H.eq(HistoryModel.formatDate(1798761599), "2026-12-31")
	H.eq(HistoryModel.formatDate(1798761600), "2027-01-01")
	H.eq(HistoryModel.formatDate(1781700000.9), "2026-06-17")
	H.eq(HistoryModel.formatDate(-5), "1970-01-01")
	H.eq(HistoryModel.formatDate(1e18), "9999-12-31")
	H.eq(HistoryModel.formatDate("x"), "----")
	H.eq(HistoryModel.formatDate(0 / 0), "----")
end)

local function entry(id, at, extra)
	local e = { id = id, kind = "bundle", key = "starter", robux = 99, at = at }
	for k, v in extra or {} do
		e[k] = v
	end
	return e
end

H.test("historique : tri récent d'abord, stable à égalité, plafond 50", function()
	local raw = { entry("a", 100), entry("b", 300), entry("c", 200), entry("d", 300) }
	local out = HistoryModel.normalize(raw)
	H.eq(#out, 4)
	H.eq(out[1].id, "b")
	H.eq(out[2].id, "d")
	H.eq(out[3].id, "c")
	H.eq(out[4].id, "a")
	local big = {}
	for i = 1, 120 do
		big[i] = entry("id" .. i, i)
	end
	out = HistoryModel.normalize(big)
	H.eq(#out, 50)
	H.eq(out[1].id, "id120")
	H.eq(out[50].id, "id71")
end)

H.test("historique : entrées invalides écartées, anciennes entrées numériques ignorées, doublons, types", function()
	local raw = {
		12345,
		"x",
		entry("ok", 50),
		entry("ok", 60), -- même id : la première gagne
		entry("neg", 50, { robux = -5 }),
		entry("nan", 50, { robux = 0 / 0 }),
		entry("str", 50, { robux = "99" }),
		entry("noat", "x"),
		entry("", 5),
		entry("longkey", 5, { key = string.rep("k", 70) }),
		{ id = "nokey", robux = 5, at = 5 },
		entry("weird", 10, { kind = "autre" }),
		entry("float", 70, { robux = 99.9, at = 70.8 }),
	}
	local out = HistoryModel.normalize(raw)
	H.eq(#out, 3)
	H.eq(out[1].id, "float")
	H.eq(out[1].robux, 99)
	H.eq(out[1].at, 70)
	H.eq(out[2].id, "ok")
	H.eq(out[2].at, 50)
	H.eq(out[3].id, "weird")
	H.eq(out[3].kind, "other") -- type inconnu : libellé conservé, jamais d'erreur
end)

H.test("historique : réponse inexploitable -> nil ; liste vide -> liste vide", function()
	H.eq(HistoryModel.normalize(nil), nil)
	H.eq(HistoryModel.normalize("x"), nil)
	H.eq(HistoryModel.normalize(5), nil)
	H.eq(HistoryModel.normalize({ ok = false, err = "shop.err.unavailable" }), nil)
	local out = HistoryModel.normalize({})
	H.ok(out ~= nil)
	H.eq(#out, 0)
end)

H.test("historique : nom de produit via Config/Products, clé inconnue -> nil ; prix de l'entrée, jamais recalculé", function()
	local key = next(Products.Bundles)
	local e = entry("x", 5, { key = key, robux = 12345 })
	local row = HistoryModel.row(HistoryModel.normalize({ e })[1], Products)
	H.eq(row.nameKey, Products.Bundles[key].nameKey)
	H.eq(row.robux, 12345) -- différent du prix du catalogue : on affiche celui du serveur
	H.eq(row.priceKey, "ui.history.price.tag")
	H.eq(HistoryModel.row(HistoryModel.normalize({ entry("e", 5, { estimated = true }) })[1], Products).priceKey, "ui.history.base_price.label")
	H.eq(row.date, "1970-01-01")
	local vip = HistoryModel.normalize({ entry("v", 5, { kind = "gamepass", key = "station_vip" }) })[1]
	H.eq(HistoryModel.nameKey(vip, Products), Products.GamePasses.station_vip.nameKey)
	local unknown = HistoryModel.normalize({ entry("u", 5, { key = "produit_retire" }) })[1]
	H.eq(HistoryModel.nameKey(unknown, Products), nil)
	H.eq(HistoryModel.nameKey(unknown, {}), nil) -- table Products vide : pas d'erreur
	for _, def in Products.GamePasses do
		H.ok(Locale.Strings[def.nameKey] ~= nil, "nameKey sans texte : " .. def.nameKey)
	end
end)

-- Textes -------------------------------------------------------------------------------------------
H.test("clés de texte des onglets Tenues / Historique présentes dans les 6 langues", function()
	local keys = {
		"ui.shop.tab_outfits.btn",
		"ui.shop.tab_history.btn",
		"ui.outfits.hint.hint",
		"ui.outfits.slot.title",
		"ui.outfits.vip.tag",
		"ui.outfits.empty.label",
		"ui.outfits.items.label",
		"ui.outfits.more.tag",
		"ui.outfits.save.btn",
		"ui.outfits.saving.btn",
		"ui.outfits.apply.btn",
		"ui.outfits.applying.btn",
		"ui.outfits.confirm.label",
		"ui.outfits.overwrite.btn",
		"ui.outfits.saved.body",
		"ui.outfits.applied.body",
		"ui.outfits.skipped.body",
		"ui.outfits.error.body",
		"ui.history.hint.hint",
		"ui.history.price.tag",
		"ui.history.base_price.label",
		"ui.history.unknown.label",
		"ui.history.empty.body",
		"ui.history.error.body",
		"ui.common.cancel.btn",
		"ui.common.retry.btn",
		"ui.common.loading.body",
	}
	for _, key in keys do
		local e = Locale.Strings[key]
		H.ok(e ~= nil, "clé absente : " .. key)
		for _, lang in Locale.Languages do
			H.ok(type(e[lang]) == "string" and #e[lang] > 0, key .. " " .. lang)
		end
	end
end)

H.finish("ui_outfits_history")
