-- QA du kit « Hiver » : cas limites des calculs purs (SkinModel) et contrôles statiques du code client UIController
-- (régressions connues : texte posé sur un bouton W.button, espacements gonflés par le plancher tactile).
local fs = require("@lune/fs")
local H = require("./lib/harness")
local UIAssets = require("../src/ReplicatedStorage/Config/UIAssets")
local SkinModel = require("../src/ReplicatedStorage/Shared/UI/SkinModel")

local nan = 0 / 0
local inf = math.huge

H.test("fraction : NaN, infinis, négatifs, maximum nul ou négatif", function()
	H.eq(SkinModel.fraction(nan, 1), 0)
	H.eq(SkinModel.fraction(1, nan), 0)
	H.eq(SkinModel.fraction(5, 0), 0)
	H.eq(SkinModel.fraction(5, -3), 0)
	H.eq(SkinModel.fraction(-5, 10), 0)
	H.eq(SkinModel.fraction(50, 10), 1)
	H.eq(SkinModel.fraction(inf, 10), 1)
	H.eq(SkinModel.fraction(1, inf), 0)
end)

H.test("hearts : max impair, valeur négative, énorme, NaN, max nul", function()
	H.eq(#SkinModel.hearts(0, 5), 0)
	H.eq(#SkinModel.hearts(-4, 2), 0)
	H.eq(#SkinModel.hearts(5, 5), 3)
	local odd = SkinModel.hearts(5, 5)
	H.eq(odd[3], "heart_half", "5 demi-coeurs = 2 pleins + 1 demi")
	local neg = SkinModel.hearts(6, -9)
	H.eq(neg[1], "heart_empty")
	H.eq(neg[3], "heart_empty")
	local big = SkinModel.hearts(6, 1e9)
	H.eq(big[1], "heart_full")
	H.eq(big[3], "heart_full")
	local half = SkinModel.hearts(6, 3.9)
	H.eq(half[2], "heart_half", "3,9 est arrondi vers le bas : 3 demi-coeurs")
end)

H.test("countValue : t hors bornes, from = to, décroissance, valeurs énormes", function()
	H.eq(SkinModel.countValue(0, 100, -5), 0)
	H.eq(SkinModel.countValue(0, 100, 5), 100)
	H.eq(SkinModel.countValue(7, 7, 0.5), 7)
	H.eq(SkinModel.countValue(100, 0, 1), 0)
	local mid = SkinModel.countValue(100, 0, 0.5)
	H.ok(mid > 0 and mid < 100)
	H.eq(SkinModel.countValue(0, 2 ^ 40, 1), 2 ^ 40)
end)

H.test("scaleForBody / topOverflow / pressOffset / minSize : définitions incomplètes", function()
	H.eq(SkinModel.scaleForBody({ id = 1 } :: any, 50), 1, "sans size : échelle neutre, pas de division par zéro")
	H.eq(SkinModel.scaleForBody({ id = 1, size = { 10, 0 } } :: any, 50), 1)
	H.eq(SkinModel.topOverflow({ id = 1 } :: any, 2), 0)
	H.eq(SkinModel.pressOffset(nil, 2), 0)
	H.eq(SkinModel.pressOffset({ id = 1 } :: any, 2), 0)
	local w, h = SkinModel.minSize({ id = 1 } :: any, 1)
	H.eq(w + h, 0)
	H.eq(SkinModel.sliceRect({ id = 1, size = { 10, 10 } } :: any), nil)
end)

H.test("variantOf / buttonImage : types inconnus ou absents retombent sur la glace", function()
	H.eq(SkinModel.variantOf(nil), "ice")
	H.eq(SkinModel.variantOf("???"), "ice")
	H.eq(SkinModel.variantOf("danger"), "red")
	H.eq(SkinModel.variantOf("toggleOn"), "gold")
	for _, variant in { "ice", "gold", "red" } do
		for _, state in { "hover", "press" } do
			H.ok(UIAssets.Images[SkinModel.buttonImage(variant, state)] ~= nil, variant .. " " .. state)
		end
	end
	H.eq(SkinModel.barFillImage("autre"), "bar_fill")
end)

H.test("validate : détecte une image cassée", function()
	local bad = {
		a = { id = 0 },
		b = { id = 5, slice = { l = 1, t = 1, r = 1, b = 1 } },
		c = { id = 6, size = { 10, 10 }, slice = { l = 8, t = 1, r = 8, b = 1 } },
		d = { id = 7, size = { 10, 10 }, slice = { l = 1, t = 1, r = 1, b = 1 }, padTop = 10 },
	}
	local problems = SkinModel.validate(bad :: any)
	local joined = table.concat(problems, "|")
	H.ok(string.find(joined, "a : id invalide", 1, true) ~= nil)
	H.ok(string.find(joined, "b : slice sans size", 1, true) ~= nil)
	H.ok(string.find(joined, "c : découpe hors", 1, true) ~= nil)
	H.ok(string.find(joined, "d : padTop", 1, true) ~= nil)
	H.ok(string.find(joined, "button_ice : image de bouton manquante", 1, true) ~= nil)
end)

-- Contrôles statiques du code client ---------------------------------------------------------------------------
local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local UIDIR = ROOT .. "/StarterPlayer/StarterPlayerScripts/UIController"

local function sources(): { { path: string, text: string } }
	local out = {}
	local function walk(dir: string)
		for _, name in fs.readDir(dir) do
			local path = dir .. "/" .. name
			if fs.isDir(path) then
				walk(path)
			elseif string.sub(name, -6) == ".luau" then
				table.insert(out, { path = path, text = fs.readFile(path) })
			end
		end
	end
	walk(UIDIR)
	return out
end

H.test("statique : espacements (W.padding / W.list) en ctx.px, jamais ctx.size (plancher tactile 56 px)", function()
	local bad = {}
	for _, f in sources() do
		local n = 0
		for line in string.gmatch(f.text, "[^\n]+") do
			n += 1
			if string.find(line, "W%.padding%(") or string.find(line, "W%.list%(") then
				if string.find(line, "ctx%.size%(") then
					table.insert(bad, f.path .. ":" .. n)
				end
			end
		end
	end
	H.eq(#bad, 0, table.concat(bad, ", "))
end)

H.test("statique : aucun .Text / .TextColor3 / .BackgroundColor3 posé sur une variable-bouton W.button", function()
	local bad = {}
	for _, f in sources() do
		-- noms de variables qui reçoivent un W.button / W.iconButton dans ce fichier
		local names = {}
		for var in string.gmatch(f.text, "local ([%w_]+) = W%.button%(") do
			names[var] = true
		end
		for var in string.gmatch(f.text, "local ([%w_]+) = W%.iconButton%(") do
			names[var] = true
		end
		for var in string.gmatch(f.text, "([%w_]+) = W%.button%(") do
			names[var] = true
		end
		for var in pairs(names) do
			for _, prop in { "Text", "TextColor3", "BackgroundColor3", "TextSize" } do
				if string.find(f.text, "%f[%w_]" .. var .. "%." .. prop .. "%s*=") then
					table.insert(bad, f.path .. " : " .. var .. "." .. prop)
				end
			end
		end
	end
	H.eq(#bad, 0, table.concat(bad, ", "))
end)

H.test("statique : tout bouton cliquable du kit installe un anneau de focus manette", function()
	local text = fs.readFile(UIDIR .. "/Widgets.luau")
	-- chaque fabrique de bouton (button, iconButton, tabs, toggle) crée un UIStroke « ring » activé à SelectionGained
	local rings = 0
	for _ in string.gmatch(text, "ring%.Enabled = true") do
		rings += 1
	end
	H.ok(rings >= 4, "anneaux de focus trouvés : " .. rings)
end)

H.finish("ui_qa_kit")
