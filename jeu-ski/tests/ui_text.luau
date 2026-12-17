-- Tests de la typographie pure (TextModel) et de la config Typography.
local H = require("./lib/harness")
local UI = require("../src/ReplicatedStorage/Config/UI")
local TextModel = require("../src/ReplicatedStorage/Shared/UI/TextModel")
local UIAssets = require("../src/ReplicatedStorage/Config/UIAssets")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local Text = require("../src/ReplicatedStorage/Shared/UI/Text")
Locale.merge(require("../src/ReplicatedStorage/Config/LocaleUI"))
local text = Text.new(Locale)

-- Contraste WCAG (luminance relative sRGB) entre deux couleurs {r, g, b} 0..255.
local function relLum(c: { number }): number
	local function ch(v: number): number
		local x = v / 255
		return if x <= 0.03928 then x / 12.92 else ((x + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * ch(c[1]) + 0.7152 * ch(c[2]) + 0.0722 * ch(c[3])
end
local function contrast(a: { number }, b: { number }): number
	local la, lb = relLum(a), relLum(b)
	return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05)
end

local NBSP = utf8.char(0xA0)

H.test("nombres : séparateurs de milliers par langue", function()
	H.eq(TextModel.number(0, "fr"), "0")
	H.eq(TextModel.number(999, "fr"), "999")
	H.eq(TextModel.number(1000, "fr"), "1" .. NBSP .. "000")
	H.eq(TextModel.number(1234567, "fr"), "1" .. NBSP .. "234" .. NBSP .. "567")
	H.eq(TextModel.number(1234567, "en"), "1,234,567")
	H.eq(TextModel.number(1234567, "de"), "1.234.567")
	H.eq(TextModel.number(1234567, "pt"), "1.234.567")
	H.eq(TextModel.number(12345, "xx"), "12,345")
end)

H.test("nombres : valeurs absurdes neutralisées", function()
	H.eq(TextModel.number(-5, "en"), "0")
	H.eq(TextModel.number(0 / 0, "en"), "0")
	H.eq(TextModel.number(math.huge, "en"), "0")
	H.eq(TextModel.number(1999.9, "en"), "1,999")
	H.eq(TextModel.number(1e12, "en"), "1,000,000,000,000")
end)

H.test("unités : plus petites (80 %) et échappées pour RichText", function()
	H.eq(TextModel.withUnit("1,250", "pts", 20, UI.Typography.UnitRatio), '1,250 <font size="16">pts</font>')
	H.eq(TextModel.withUnit("5", "", 20, 0.8), "5")
	H.eq(TextModel.withUnit("5", "<b>&", 20, 0.8), '5 <font size="16">&lt;b&gt;&amp;</font>')
	H.eq(TextModel.escapeRich("a<b>&\"'"), "a&lt;b&gt;&amp;&quot;&apos;")
end)

H.test("majuscules UTF-8 : accents, ß, ASCII, texte inchangé hors lettres", function()
	H.eq(TextModel.upper("jouer"), "JOUER")
	H.eq(TextModel.upper("événements"), "ÉVÉNEMENTS")
	H.eq(TextModel.upper("Équipement"), "ÉQUIPEMENT")
	H.eq(TextModel.upper("Straße"), "STRASSE")
	H.eq(TextModel.upper("España ñu"), "ESPAÑA ÑU")
	H.eq(TextModel.upper("Português ç ã õ"), "PORTUGUÊS Ç Ã Õ")
	H.eq(TextModel.upper("Größe über"), "GRÖSSE ÜBER")
	H.eq(TextModel.upper("12 · A/B"), "12 · A/B")
	H.eq(TextModel.upper(""), "")
	H.eq(TextModel.upper("\255\254"), "\255\254") -- UTF-8 invalide : renvoyé tel quel
end)

H.test("contour et ombre proportionnels, bornés", function()
	local r = UI.Typography.StrokeRatio
	H.eq(TextModel.stroke(44, 4, 44, r), 4)
	H.eq(TextModel.stroke(22, 4, 44, r), 2)
	H.eq(TextModel.stroke(200, 4, 44, r), 6)
	H.eq(TextModel.stroke(20, nil, nil, r), 2)
	H.eq(TextModel.stroke(60, nil, nil, r), 5)
	H.eq(TextModel.shadow(56, 5, 56), 5)
	H.eq(TextModel.shadow(28, 5, 56), 3)
	H.eq(TextModel.shadow(10, nil, nil), 0)
	H.eq(TextModel.shadow(20, 0, 20), 0)
end)

H.test("rebond de compteur : 1 aux extrémités, pic au milieu, jamais sous 1", function()
	H.eq(TextModel.bounce(0, 1.12), 1)
	H.eq(TextModel.bounce(1, 1.12), 1)
	H.eq(TextModel.bounce(2, 1.12), 1)
	H.ok(math.abs(TextModel.bounce(0.5, 1.12) - 1.12) < 1e-9)
	for i = 0, 20 do
		H.ok(TextModel.bounce(i / 20, 1.12) >= 1)
	end
end)

H.test("logo : jamais sous 240 px, repli texte sinon", function()
	local t = UI.Typography
	H.eq(TextModel.logoWidth(200, t.LogoMinWidth, 400), nil)
	H.eq(TextModel.logoWidth(240, t.LogoMinWidth, 400), 240)
	H.eq(TextModel.logoWidth(900, t.LogoMinWidth, 400), 400)
	H.eq(TextModel.logoWidth(300, t.LogoMinWidth, 400), 300)
end)

H.test("config Typography : styles complets, tailles >= MinFont à 1x, contraste des remplissages", function()
	for _, name in { "title", "heading", "section", "button", "price", "body", "bodyDark", "caption", "numberBig" } do
		local st = UI.Typography.Styles[name]
		H.ok(st ~= nil, "style " .. name)
		H.ok(st.size >= UI.Layout.MinFont, "taille " .. name)
		H.ok(st.font == "title" or st.font == "body" or st.font == "number" or st.font == "extrabold", "police " .. name)
		if st.gradient then
			H.eq(#st.gradient, 2)
		end
	end
	H.ok(UI.Typography.UnitRatio > 0 and UI.Typography.UnitRatio < 1)
end)

H.test("contraste : texte bleu sur carte pâle et blanc/or sur verre sombre >= 4,5:1 ; or sur carte pâle interdit (< 3:1)", function()
	local P = UIAssets.Palette
	local frost = { 214, 232, 248 } -- repli de panel_frost (Theme.fallbackColor)
	local dark = { 18, 44, 96 } -- repli de panel_dark
	H.ok(contrast(P.textDark, frost) >= 4.5, "textDark sur carte pâle " .. contrast(P.textDark, frost))
	H.ok(contrast(P.text, dark) >= 4.5, "blanc sur verre sombre")
	H.ok(contrast(P.gold, dark) >= 4.5, "or sur verre sombre")
	H.ok(contrast(P.gold, frost) < 3, "l'or reste réservé aux fonds sombres : " .. contrast(P.gold, frost))
	H.ok(contrast(P.text, frost) < 2, "le blanc ne doit jamais être posé sur une carte pâle")
end)

H.test("majuscules des sous-titres : aucune langue ne dépasse la limite de la clé (ß -> SS compris)", function()
	local groups = {
		{ "ui.season.free.label", 36 },
		{ "ui.season.premium.label", 36 },
		{ "ui.season.tier.label", 36 },
		{ "ui.soon.tag", 14 },
	}
	for key, entry in Locale.Strings do
		if string.sub(key, 1, 14) == "ui.settings.gr" and string.sub(key, -6) == ".title" then
			table.insert(groups, { key, 26 })
		elseif string.sub(key, 1, 5) == "slot." then
			table.insert(groups, { key, 36 })
		end
		local _ = entry
	end
	for _, g in groups do
		for _, lang in Locale.Languages do
			local raw = text:t(g[1], lang, { n = 10, total = 10 })
			local up = TextModel.upper(raw)
			H.ok((utf8.len(up) or #up) <= g[2], g[1] .. " " .. lang .. " : " .. up)
			H.ok(utf8.len(up) ~= nil, g[1] .. " " .. lang .. " UTF-8 valide")
		end
	end
end)

H.test("paramètres déjà formatés (chaîne avec séparateurs) acceptés par les modèles de texte, dans les 6 langues", function()
	for _, lang in Locale.Languages do
		local big = TextModel.number(1234567, lang)
		local s = text:t("ui.battle.score.label", lang, { n = big })
		H.ok(string.find(s, big, 1, true) ~= nil, lang .. " : " .. s)
		H.ok(string.find(s, "{", 1, true) == nil, lang .. " marqueur restant")
	end
end)

H.test("nombres énormes ou limites : pas d'erreur, ni notation scientifique", function()
	H.eq(TextModel.number(2 ^ 53, "en"), "9,007,199,254,740,992")
	H.ok(string.find(TextModel.number(1e300, "en"), "e", 1, true) == nil)
	H.eq(TextModel.number(0.9999, "fr"), "0")
	H.eq(TextModel.number(-0.0, "fr"), "0")
	H.eq(TextModel.number(-math.huge, "fr"), "0")
end)

H.test("unité RichText : jamais de balise injectée par une unité de locale, taille >= MinFont à 14 px de base", function()
	H.eq(TextModel.withUnit("1", "m", 14, UI.Typography.UnitRatio), '1 <font size="11">m</font>')
	H.eq(TextModel.withUnit("1", "", 14, 0.8), "1")
	H.ok(string.find(TextModel.withUnit("1", "</font><b>", 20, 0.8), "<b>", 1, true) == nil)
end)

H.finish("ui_text")
