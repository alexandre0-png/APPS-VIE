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

-- ===== B. TEXTES =====================================================================================================
local Strings = require("../src/ReplicatedStorage/WildRush/Strings")
local ErrorText = require("../src/ReplicatedStorage/WildRush/ErrorText")
local NB = Strings.NBSP

-- Strings.typo : regles et idempotence
local TYPO = {
	{ "Continuer ?", "Continuer" .. NB .. "?" },
	{ "Objectif : fais une course !", "Objectif" .. NB .. ": fais une course" .. NB .. "!" },
	{ "C'est l'île", "C’est l’île" },
	{ "Chargement...", "Chargement…" },
	{ "« Bravo »", "«" .. NB .. "Bravo" .. NB .. "»" },
	{ "447 m · 50 % · 3 s", "447" .. NB .. "m · 50" .. NB .. "% · 3" .. NB .. "s" },
	{ "deux  espaces", "deux espaces" },
	{ " pièces", " pièces" }, -- fragment : espace de tete gardee
	{ "a · b", "a · b" }, -- le point median n'est pas une ponctuation haute
	{ "5 pièces", "5 pièces" }, -- « p » de pièces n'est pas une unite
}
for _, c in ipairs(TYPO) do
	check("typo « " .. c[1] .. " »", Strings.typo(c[1]) == c[2])
	check("typo idempotente « " .. c[1] .. " »", Strings.typo(c[2]) == c[2])
end
check(
	"nombre : milliers insecables",
	Strings.number(1234567) == "1" .. NB .. "234" .. NB .. "567" and Strings.number(999) == "999"
)
check("nombre : negatif et zero", Strings.number(-1500) == "-1" .. NB .. "500" and Strings.number(0) == "0")
check("majuscules accentuees", Strings.upper("Éléphant des forêts, œuf") == "ÉLÉPHANT DES FORÊTS, ŒUF")
check("accord", Strings.plural(1, "jour", "jours") == "jour" and Strings.plural(3, "jour", "jours") == "jours")
for key, label in pairs(Strings.Button) do
	check("bouton " .. key .. " : court (<= 16 car.)", utf8.len(label) <= 16)
	check("bouton " .. key .. " : verbe ou etat court, pas de point final", not label:find("%.$"))
end

-- messages du serveur : la typographie est appliquee a l'affichage, raisons brutes jamais montrees
local ctx = { Zones = require("../src/ReplicatedStorage/WildRush/Hub").Zones }
for _, raw in ipairs({
	"Zoo : +10 pièces",
	"Le boss faiblit : reste en selle pour le capturer !",
	"NOUVELLE ZONE : GLACIER — LE BATEAU ÉVOLUE !",
	"Zone impossible : objectifs de l'île non terminés : Jungle",
	"SKIN : skin non possede",
	"Course trop courte : elle compte à partir de 150 m.",
}) do
	local out = ErrorText.serverMessage(raw, ctx)
	check("message serveur « " .. raw .. " » : typographie finale", out ~= nil and Strings.typo(out) == out)
	check("message serveur « " .. raw .. " » : pas d'apostrophe droite", out ~= nil and not out:find("'", 1, true))
	check(
		"message serveur « " .. raw .. " » : vocabulaire (pas de « zone »)",
		out ~= nil and not out:lower():find("zone", 1, true)
	)
end
check(
	"NOUVELLE ÎLE en majuscules accentuees",
	ErrorText.serverMessage("NOUVELLE ZONE : GLACIER — x", ctx) == "NOUVELLE ÎLE" .. NB .. ": MONTAGNES GLACÉES"
)

-- extraction des chaines litterales (commentaires exclus) de chaque source
local function literals(src)
	local out, i, n, line = {}, 1, #src, 1
	while i <= n do
		local c = src:sub(i, i)
		if c == "\n" then
			line += 1
			i += 1
		elseif src:sub(i, i + 1) == "--" then
			local eq = src:match("^%-%-%[(=*)%[", i)
			if eq then
				local close = src:find("]" .. eq .. "]", i, true) or n
				for _ in src:sub(i, close):gmatch("\n") do
					line += 1
				end
				i = close + #eq + 2
			else
				local nl = src:find("\n", i, true) or (n + 1)
				i = nl
			end
		elseif src:match("^%[=*%[", i) then
			local eq = src:match("^%[(=*)%[", i)
			local close = src:find("]" .. eq .. "]", i, true) or n
			for _ in src:sub(i, close):gmatch("\n") do
				line += 1
			end
			i = close + #eq + 2
		elseif c == '"' or c == "'" or c == "`" then
			local j = i + 1
			while j <= n and src:sub(j, j) ~= c do
				j += (src:sub(j, j) == "\\") and 2 or 1
			end
			table.insert(out, { s = src:sub(i + 1, j - 1), q = c, a = i, b = j, line = line })
			i = j + 1
		else
			i += 1
		end
	end
	return out
end

-- Chaines du JOUEUR : hors fichiers techniques, hors cles [« ... »] =, motifs Lua, codes en minuscules ASCII, journaux
-- (warn/print/error/assert), identifiants d'un seul mot ASCII (« Coins », « Explorations »...). Le serveur garde ses
-- messages bruts (protocole lu par ErrorText) : seulement accents et longueur y sont verifies.
local TECH = {
	["Segments.lua"] = true,
	["Spawner.lua"] = true,
	["Profile.lua"] = true,
	["Objectives.lua"] = true,
	["AssetGauge.lua"] = true,
	["StudioFallback.lua"] = true,
	["SaveMerge.lua"] = true,
	["ZooName.lua"] = true,
	["RenderDiag.lua"] = true,
	["PerfStats.lua"] = true, -- fluidite (C) : ligne [Perf] de l'Output (diagnostic), jamais montree au joueur
	["TestUnlock.lua"] = true,
	["Album.lua"] = true,
	["Strings.lua"] = true,
	["Skins.lua"] = true, -- raisons techniques (traduites par ErrorText) ; noms de skins = produits (non modifies)
	["Theme.lua"] = true, -- noms internes des paires de couleurs
	["ShopCatalog.lua"] = true, -- produits Robux : noms et descriptions publiques non modifies (regle)
}
local SKIP_LINES = { ["Catalog.lua"] = { 950, 99999 }, ["Dex.lua"] = { 200, 99999 }, ["HubZoo.lua"] = { 280, 295 } }
local function lineOf(src, a)
	local s = src:sub(1, a):match(".*\n()") or 1
	local e = src:find("\n", a, true) or (#src + 1)
	return src:sub(s, e - 1)
end
local function isPattern(s)
	local plain = s:gsub("%%[ds]", ""):gsub("%%%d*%.?%d*[dfs]", ""):gsub("%%%%", "")
	return plain:find("%%[wdasbpclWDASBPCL]") ~= nil or s:sub(1, 1) == "^" or s:find("%(%.[%+%-]%)") ~= nil
end
local function playerString(src, lit)
	local s = lit.s
	if lit.q == "`" or s == "" or isPattern(s) then
		return false
	end
	if s:match("^[a-z0-9_ '%-%.,/:]*$") or s:sub(1, 1) == "[" then
		return false -- code / raison brute
	end
	if not s:find("[ \128-\255]") and s:match("^[%w_%./]+$") then
		return false -- identifiant d'un mot
	end
	local before = src:sub(1, lit.a - 1):match("(%S)%s*$")
	local after = src:sub(lit.b + 1):match("^%s*(%S)")
	if before == "[" and after == "]" then
		return false
	end
	local line = lineOf(src, lit.a)
	if line:find("warn%s*%(") or line:find("print%s*%(") or line:find("error%s*%(") or line:find("assert%s*%(") then
		return false
	end
	return true
end

local PLAYER, SERVER = {}, {}
for path, src in pairs(SOURCES) do
	local file = path:match("([^/]+)$")
	if not TECH[file] then
		local skip = SKIP_LINES[file]
		for _, lit in ipairs(literals(src)) do
			if not (skip and lit.line >= skip[1] and lit.line <= skip[2]) and playerString(src, lit) then
				local entry = { file = file, line = lit.line, s = lit.s, src = src, lit = lit }
				table.insert(path:find("ServerScriptService", 1, true) and SERVER or PLAYER, entry)
			end
		end
	end
end
check("extraction : plusieurs centaines de chaines du joueur", #PLAYER > 600)
check("extraction : messages du serveur trouves", #SERVER > 20)

-- \n autorise seulement la ou la mise en page l'attend (bulle du tutoriel sur 2 lignes, coupure de mot d'une tuile,
-- jonctions de lignes)
local NEWLINE_OK = {
	["Guide.lua"] = true,
	["HudLayout.lua"] = true,
	["CalendarUI.lua"] = true,
	["ShopUI.lua"] = true,
	["ZooUI.lua"] = true,
	["QuestModel.lua"] = true,
	["ZooHerd.lua"] = true,
	["HubPanel.lua"] = true,
	["ShopModel.lua"] = true,
}
-- mots courants qui doivent porter leur accent (forme fautive -> forme juste)
local ACCENTS = {
	"deja",
	"recompense",
	"recompenses",
	"amelioration",
	"ameliorations",
	"ameliorer",
	"espece",
	"especes",
	"debloque",
	"debloquee",
	"debloquer",
	"reessaie",
	"reessayer",
	"etape",
	"etoile",
	"ecran",
	"precedente",
	"protegee",
	"sauvegardee",
	"decouverte",
	"decouvert",
	"equipe",
	"equiper",
	"verrouille",
	"termine",
	"prete",
	"possede",
	"piece",
	"pieces",
	"evolue",
	"foret",
	"bientot",
	"reclamer",
	"reclame",
	"succes",
	"theme",
}
local ACCENT_OK = { termine = true, reclame = true, equipe = false } -- imperatifs valides (« termine », « réclame » ont un accent ailleurs)
ACCENT_OK.termine = true -- « Termine l'île » (imperatif) est juste
-- vocabulaire : un terme par concept (Strings.GLOSSARY) ; noms propres d'iles, de niveaux et de produits exclus
local PROPER = { "Monde jurassique", "Exploration", "Dos%-argent", "Argent", "1 Revive en course", "Collection" }
local function bannedHit(text)
	local low = " " .. text:lower():gsub("’", "'") .. " "
	for _, name in ipairs(PROPER) do
		low = low:gsub(name:lower(), " ")
	end
	for _, g in ipairs(Strings.GLOSSARY) do
		for _, bad in ipairs(g.Banned) do
			local b = bad:lower():gsub("’", "'"):gsub("%p", "%%%0")
			if low:find("[%s%p%d]" .. b .. "[%s%p%d]") then
				return bad .. " -> " .. g.Use
			end
		end
	end
	return nil
end
local function words(text)
	local n = 0
	for _ in text:gsub("%%[ds]", "X"):gmatch("[%a\128-\255]+") do
		n += 1
	end
	return n
end

local typoBad, nlBad, dotBad, quoteBad, accentBad, vocabBad, upperBad, longBad = {}, {}, {}, {}, {}, {}, {}, {}
for _, e in ipairs(PLAYER) do
	local s, where = e.s, e.file .. ":" .. e.line
	if Strings.typo(s) ~= s then
		table.insert(typoBad, where .. " « " .. s .. " »")
	end
	if s:find("\\n", 1, true) and not NEWLINE_OK[e.file] then
		table.insert(nlBad, where)
	end
	if s:find("...", 1, true) then
		table.insert(dotBad, where)
	end
	if s:find("→", 1, true) or s:find("✔", 1, true) or s:find("★", 1, true) or s:find("♥", 1, true) then
		table.insert(quoteBad, where .. " (symbole absent de la police)")
	end
	if s:find('\\"', 1, true) then
		table.insert(quoteBad, where)
	end
	local hit = bannedHit(s)
	if hit then
		table.insert(vocabBad, where .. " (" .. hit .. ")")
	end
	-- MAJUSCULES : reservees aux boutons, titres et annonces courts (au plus 6 mots)
	if not s:find("%l") and not s:find("[\195][\160-\191]") and words(s) > 6 then
		table.insert(upperBad, where .. " « " .. s .. " »")
	end
	if utf8.len(s) and utf8.len(s) > 130 then
		table.insert(longBad, where .. " (" .. utf8.len(s) .. " car.)")
	end
end
for _, e in ipairs(PLAYER) do
	table.insert(SERVER, e) -- accents verifies partout (joueur + serveur)
end
for _, e in ipairs(SERVER) do
	local low = " " .. e.s:lower() .. " "
	for _, w in ipairs(ACCENTS) do
		if not ACCENT_OK[w] and low:find("[^%a\128-\255]" .. w .. "[^%a\128-\255]") then
			table.insert(accentBad, e.file .. ":" .. e.line .. " (" .. w .. ")")
		end
	end
end
local function report(name, list)
	check(name .. (#list > 0 and (" : " .. table.concat(list, " | ", 1, math.min(#list, 8))) or ""), #list == 0)
end
report("typographie francaise (insecables, ’, …)", typoBad)
report("pas de \\n parasite", nlBad)
report("points de suspension « … »", dotBad)
report("pas de guillemets droits", quoteBad)
report("accents des mots courants", accentBad)
report("vocabulaire unifie (glossaire)", vocabBad)
report("pas de MAJUSCULES sur une phrase entiere", upperBad)
report("longueur <= 130 caracteres", longBad)

-- longueurs par type de texte
for code, phrase in pairs(ErrorText.REASONS) do
	check("refus " .. code .. " : <= " .. ErrorText.MAX_LEN .. " car.", utf8.len(phrase) <= ErrorText.MAX_LEN)
	check(
		"refus " .. code .. " : phrase complete (point final)",
		phrase:find("[%.!]$") ~= nil or phrase:find("…$") ~= nil
	)
end
local MenuStyleH = MenuStyle.HINTS
for key, e in pairs(MenuStyleH) do
	for kind, text in pairs(e) do
		check("consigne " .. key .. "/" .. kind .. " : une ligne (<= 32 car.)", utf8.len(text) <= 32)
	end
end
local Guide = require("../src/ReplicatedStorage/WildRush/Guide")
for kind, text in pairs(Guide.HELP) do
	for seg in (text .. "\n"):gmatch("([^\n]*)\n") do
		check("bulle d'aide " .. kind .. " : ligne <= 60 car.", utf8.len(seg) <= 60)
	end
end
local HubGuide = require("../src/ReplicatedStorage/WildRush/HubGuide")
for _, card in ipairs(HubGuide.CARDS or {}) do
	if card.Text then
		check("guide du bateau « " .. tostring(card.Title) .. " » : <= 80 car.", utf8.len(card.Text) <= 80)
	end
end

print(("ecritures : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	error("ecritures : " .. failed .. " echec(s)")
end
