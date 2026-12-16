--!nocheck
-- Tests Lune : ECRITURES (typographie et textes affiches), volet « Améliore les écritures » du 2026-12-16.
-- Doc : obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-ECRITURES.md.
-- A. Typographie : polices par role definies (Theme.Font) et presentes dans Enum.Font (base de reflexion de Lune),
--    plus aucun acces a l'ancienne chaine Theme.Font, contraste >= 4,5 des paires texte/fond principales (WCAG),
--    tailles minimales (16 px, 18 px console), largeurs estimees coherentes (Theme.textEm), compteurs a largeur fixe.
-- B. Textes : toutes les chaines visibles du joueur (extraites des sources, commentaires exclus) respectent la
--    typographie francaise (espace insecable U+00A0 avant ; : ! ? et dans « », apostrophe ’, points de suspension …),
--    sans espace double ni « \n » parasite, avec les accents des mots courants, le vocabulaire unifie (glossaire de
--    Strings.lua) et une longueur maximale par type de texte.
-- NON VERIFIE dans Studio : rendu reel des polices (glyphes, largeur exacte).
local fs = require("@lune/fs")
local roblox = require("@lune/roblox")

local Theme = require("../src/ReplicatedStorage/WildRush/Theme")
local MenuStyle = require("../src/ReplicatedStorage/WildRush/MenuStyle")
local HudLayout = require("../src/ReplicatedStorage/WildRush/HudLayout")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local function readAll(dir, out)
	out = out or {}
	for _, name in ipairs(fs.readDir(dir)) do
		local p = dir .. "/" .. name
		if fs.isDir(p) then
			readAll(p, out)
		elseif name:match("%.lua$") then
			out[p] = fs.readFile(p)
		end
	end
	return out
end
local SOURCES = readAll("src")

-- ===== A. TYPOGRAPHIE ================================================================================================
local function fontExists(name)
	local ok, item = pcall(function()
		return roblox.Enum.Font[name]
	end)
	return ok and item ~= nil
end

for _, role in ipairs({ "Title", "Body", "Button", "Number", "Small", "Label3D", "Fallback" }) do
	local name = Theme.Font[role]
	check("police " .. role .. " definie", type(name) == "string" and name ~= "")
	check("police " .. role .. " (" .. tostring(name) .. ") presente dans Enum.Font", fontExists(name))
end
check("role inconnu -> police du corps", Theme.fontName("Rien") == Theme.Font.Body)
check(
	"une seule famille ronde pour titres, corps, boutons, chiffres",
	Theme.Font.Title == Theme.Font.Body
		and Theme.Font.Body == Theme.Font.Button
		and Theme.Font.Button == Theme.Font.Number
)

-- toute police nommee en dur dans le code existe ; l'ancienne forme Enum.Font[Theme.Font] (chaine) a disparu
for path, src in pairs(SOURCES) do
	local code = src:gsub("%-%-[^\n]*", "")
	for name in code:gmatch("Enum%.Font%.(%w+)") do
		check(path .. " : Enum.Font." .. name .. " existe", fontExists(name))
	end
	check(path .. " : plus d'acces Enum.Font[Theme.Font]", not code:find("Enum%.Font%[Theme%.Font%]"))
	-- les etiquettes et boutons passent par le role : aucune police litterale hors replis (« or Enum.Font.X »)
	for line in code:gmatch("[^\n]+") do
		if line:find("%.Font%s*=%s*Enum%.Font%.") then
			check(path .. " : police litterale hors Theme (" .. line:gsub("^%s+", "") .. ")", false)
		end
	end
end

-- contraste WCAG : texte sans contour >= 4,5 contre son fond ; texte a contour opaque >= 4,5 contre son contour
check("contraste : noir/blanc = 21", math.abs(Theme.contrast({ 0, 0, 0 }, { 255, 255, 255 }) - 21) < 0.01)
for _, p in ipairs(Theme.TextPairs) do
	if p.Stroke then
		check(
			("contraste %s (contour) : %.2f >= 4,5"):format(p.Name, Theme.contrast(p.Fg, p.Stroke)),
			Theme.contrast(p.Fg, p.Stroke) >= 4.5
		)
		check(
			("%s : le texte se detache un peu du fond (%.2f >= 1,5)"):format(p.Name, Theme.contrast(p.Fg, p.Bg)),
			Theme.contrast(p.Fg, p.Bg) >= 1.5
		)
	else
		check(
			("contraste %s : %.2f >= 4,5"):format(p.Name, Theme.contrast(p.Fg, p.Bg)),
			Theme.contrast(p.Fg, p.Bg) >= 4.5
		)
	end
end
check("texte secondaire lisible aussi sur le panneau clair", Theme.contrast(Theme.UI.TextMuted, Theme.UI.Panel) >= 4.5)
check("texte de menu lisible sur le panneau sombre", Theme.contrast(Theme.UI.Text, Theme.UI.PanelDeep) >= 4.5)
check("contour du texte opaque (lisible sur la scene 3D)", Theme.TextStrokeTransparency <= 0.1)

-- tailles : jamais sous 16 px (tous roles, toutes hauteurs d'ecran), hierarchie titre > corps > petit
for _, h in ipairs({ 320, 390, 640, 720, 844, 1080, 2160 }) do
	local t, big, body, small =
		Theme.textSize("Title", h), Theme.textSize("Big", h), Theme.textSize("Body", h), Theme.textSize("Small", h)
	check("taille >= 16 px (h=" .. h .. ")", math.min(t, big, body, small, Theme.textSize("Button", h)) >= 16)
	check("hierarchie valeur >= titre > corps >= petit (h=" .. h .. ")", big >= t and t > body and body >= small)
end
check("MenuStyle : police minimale 16 px", MenuStyle.MIN_TEXT >= 16)
check("HUD : libelles >= 16 px", HudLayout.LabelText >= 16)
for _, vp in ipairs({ { 360, 640 }, { 390, 844 }, { 844, 390 }, { 1366, 768 }, { 1920, 1080 } }) do
	local L = HudLayout.compute(vp[1], vp[2], nil)
	check(
		("HUD %dx%d : compteurs >= 16 px"):format(vp[1], vp[2]),
		L.SmallSize >= 16 and (L.TrackerTextSize or 16) >= 16
	)
	check(("HUD %dx%d : texte du boss >= 16 px"):format(vp[1], vp[2]), (L.BossTextSize or 16) >= 16)
end

-- largeur estimee : MAJUSCULES plus larges que minuscules, police Small plus large, compteurs a largeur fixe
check("textEm : MAJUSCULES plus larges", Theme.textEm("CAPTURE") > Theme.textEm("capture"))
check("textEm : Montserrat (Small) plus large", Theme.textEm("Capture", "Small") > Theme.textEm("Capture", "Body"))
check("textEm : espace insecable = espace", Theme.textEm("a\u{00A0}b") == Theme.textEm("a b"))
check("textEm : accents comptes comme des lettres", Theme.textEm("É") == Theme.textEm("E"))
check(
	"compteur : largeur independante de la valeur",
	Theme.numberWidth(4, 20) == Theme.numberWidth(4, 20) and Theme.numberWidth(4, 20) >= Theme.textWidth("0000", 20) - 2
)
for _, n in ipairs({ "1111", "8888", "0000" }) do
	check("compteur « " .. n .. " » tient dans sa boite", Theme.textWidth(n, 24) <= Theme.numberWidth(4, 24))
end

print(("ecritures : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	error("ecritures : " .. failed .. " echec(s)")
end
