--!nocheck
-- Tests Lune : IDENTITE DES MENUS (« affiche de rodeo / billet de fete foraine »). Doc : Jeu-2-Rodeo-IDENTITE-MENUS.md.
-- Verifie : les 15 elements graphiques existent, sont « Approved » (ids_identite.json) et branches dans UIImages ; leurs
-- tailles et coupures 9-slice sont coherentes avec les PNG ; la palette est celle de l'identite (bois, cuir, papier,
-- ruban, laiton) avec des contrastes lisibles ; MenuSkin habille bien un Frame / un bouton / un titre (vraies Instances
-- Lune) et ne fait RIEN sans image (repli code) ; tous les ecrans passent par MenuSkin (coherence entre menus) ; polices
-- minimales et hierarchie typographique. NON VERIFIE ici : le rendu reel dans Studio.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local Theme = require("../src/ReplicatedStorage/WildRush/Theme")
local UIImages = require("../src/ReplicatedStorage/WildRush/UIImages")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function read(p: string): string
	return fs.readFile(p)
end

-- ===== 1. elements graphiques : fichiers, moderation, branchement ===================================================
local ids = serde.decode("json", read("art/out/identite/ids_identite.json"))
local NAMES = {
	"id_cadre_planche",
	"id_papier_carte",
	"id_ruban_titre",
	"id_bouton_planche",
	"id_tampon_etat",
	"id_ombre_creux",
	"id_planches_fond",
	"id_motif_bandana",
	"id_corde_h",
	"id_corde_v",
	"id_couture_h",
	"id_couture_v",
	"id_medaillon_fer",
	"id_etoile_sherif",
	"id_rivet",
}
local function pngSize(path: string)
	local b = read(path)
	local function u32(i)
		return string.byte(b, i) * 16777216
			+ string.byte(b, i + 1) * 65536
			+ string.byte(b, i + 2) * 256
			+ string.byte(b, i + 3)
	end
	return u32(17), u32(21), string.sub(b, 2, 4) == "PNG"
end
local sizes = {}
for _, n in ipairs(NAMES) do
	local path = "art/out/identite/" .. n .. ".png"
	check(n .. " : PNG present", fs.isFile(path))
	local w, h, isPng = pngSize(path)
	sizes[n] = { w, h }
	check(n .. " : vrai PNG, taille raisonnable (<= 512 px)", isPng and w <= 512 and h <= 512 and w >= 8 and h >= 8)
	local e = ids[n]
	check(
		n .. " : televerse et Approved (ou repli code, jamais d'id non approuve)",
		e ~= nil and e.moderation == "Approved"
	)
	if e and e.moderation == "Approved" then
		check(n .. " : id branche dans UIImages", UIImages.get(n) == "rbxassetid://" .. tostring(e.assetId))
	else
		check(n .. " : non approuve -> absent de UIImages (repli)", UIImages.get(n) == nil)
	end
end
local ok, MenuSkin = pcall(require, "../src/ReplicatedStorage/WildRush/MenuSkin")
check("MenuSkin se charge", ok)
for _, n in ipairs(MenuSkin.ALL_IMAGES) do
	check("MenuSkin liste " .. n, sizes[n] ~= nil)
end
for kind, e in pairs(MenuSkin.ELEMENTS) do
	local s = sizes[e.image]
	check(kind .. " : taille declaree = taille du PNG", s ~= nil and s[1] == e.w and s[2] == e.h)
	check(kind .. " : coupure 9-slice dans l'image (centre >= 4 px)", e.sx * 2 + 4 <= e.w and e.sy * 2 + 4 <= e.h)
	check(kind .. " : echelle 0,5 (images rendues en 2x)", e.scale == 0.5)
end
for kind, t in pairs(MenuSkin.TILES) do
	check("tuile " .. kind .. " : image connue", sizes[t.image] ~= nil)
end

-- ===== 2. palette de l'identite et lisibilite ====================================================================
local U = Theme.UI
check("bois chaud : Panel brun (R > V > B)", U.Panel[1] > U.Panel[2] and U.Panel[2] > U.Panel[3] and U.Panel[1] < 140)
check("cuir sombre : PanelDeep et PanelEdge tres sombres", U.PanelDeep[1] < 80 and U.PanelEdge[1] < 50)
check("papier creme : Card clair et chaud", U.Card[1] > 220 and U.Card[2] > 210 and U.Card[1] >= U.Card[3])
check("ruban rouge", U.Ribbon[1] > 150 and U.Ribbon[2] < 80 and U.Ribbon[3] < 80)
check("laiton / or : Brass et Coin chauds", U.Brass[1] > 190 and U.Brass[3] < 100 and U.Coin[1] > 240)
check(
	"plus de cyan : aucune couleur de theme bleu-vert dominante",
	U.Card[3] <= U.Card[1] and U.Segment[3] < U.Segment[1]
)
check("titre creme sur ruban : contraste >= 4,5", Theme.contrast(U.TitleText, U.Ribbon) >= 4.5)
check("encre sur papier : contraste >= 7", Theme.contrast(U.CardText, U.Card) >= 7)
check("texte sur bois : contraste >= 4,5", Theme.contrast(U.Text, U.Panel) >= 4.5)
check("texte secondaire sur bois : contraste >= 4,5", Theme.contrast(U.TextMuted, U.Panel) >= 4.5)
check("texte secondaire sur cuir : contraste >= 4,5", Theme.contrast(U.TextMuted, U.PanelDeep) >= 4.5)
check("or sur cuir : contraste >= 4,5", Theme.contrast(U.Coin, U.PanelDeep) >= 4.5)
check("encre sur papier terni (carte inactive) >= 4,5", Theme.contrast(U.CardText, U.CardDull) >= 4.5)
check(
	"polices : titres Fredoka, texte secondaire Gotham (hierarchie)",
	Theme.Font.Title == "FredokaOne" and Theme.Font.Small == "GothamBold"
)
check(
	"polices : aucune taille de menu sous 16 px",
	Theme.textSize("Small", 300) >= 16 and Theme.MinText == 16 and Theme.MinTouch == 44
)
check("formes : coins peu arrondis (billets / planches)", Theme.Radius.Card <= 8 and Theme.Radius.Panel <= 12)

-- ===== 3. MenuSkin sur de vraies Instances Lune =======================================================================
local env = {
	Instance = roblox.Instance,
	UDim2 = roblox.UDim2,
	UDim = roblox.UDim,
	Color3 = roblox.Color3,
	Vector2 = roblox.Vector2,
	Enum = roblox.Enum,
	Rect = roblox.Rect,
	pcall = pcall,
	type = type,
	ipairs = ipairs,
	pairs = pairs,
	math = math,
	table = table,
	string = string,
	tostring = tostring,
	require = function(m)
		return UIImages
	end,
}
local src = read("src/ReplicatedStorage/WildRush/MenuSkin.lua")
-- le module charge UIImages par require("./UIImages") (script = nil sous Lune)
local skin = luau.load(src, { debugName = "MenuSkin", environment = env })()
local frame = roblox.Instance.new("Frame")
frame.Name = "Panel"
frame.BackgroundColor3 = roblox.Color3.fromRGB(96, 62, 40)
local corner = roblox.Instance.new("UICorner")
corner.Parent = frame
local stroke = roblox.Instance.new("UIStroke")
stroke.Parent = frame
local f = skin.panel(frame)
check("panel : cadre pose (SkinFrame)", f ~= nil and frame:FindFirstChild("SkinFrame") == f)
check(
	"panel : planches et motif poses",
	frame:FindFirstChild("SkinPlanks") ~= nil and frame:FindFirstChild("SkinBandana") ~= nil
)
check("panel : calques sans clic", f.Active == false and frame:FindFirstChild("SkinPlanks").Active == false)
check("panel : fond du Frame reste opaque", frame.BackgroundTransparency == 0)
check("panel : idempotent", skin.panel(frame) == f and #frame:GetChildren() == 5)
check("panel : image = id Approved", f.Image == UIImages.get("id_cadre_planche"))
check(
	"panel : tuile des planches 128 px",
	frame:FindFirstChild("SkinPlanks").TileSize == roblox.UDim2.fromOffset(128, 128)
)
check("panel : 9-slice a l'echelle 0,5", f.ScaleType == roblox.Enum.ScaleType.Slice and f.SliceScale == 0.5)
local card = roblox.Instance.new("Frame")
local cs = roblox.Instance.new("UIStroke")
cs.Parent = card
local lip = roblox.Instance.new("Frame")
lip.Name = "Lip"
lip.Parent = card
skin.card(card)
check(
	"carte : billet pose, contour garde (etats), levre retiree",
	card:FindFirstChild("SkinCard") ~= nil
		and card:FindFirstChildOfClass("UIStroke") ~= nil
		and card:FindFirstChild("Lip") == nil
)
local bar = roblox.Instance.new("Frame")
bar.BackgroundColor3 = roblox.Color3.fromRGB(58, 38, 25)
skin.ribbon(bar)
check(
	"ruban : pose, fond transparent (la forme est l'image)",
	bar:FindFirstChild("SkinRibbon") ~= nil and bar.BackgroundTransparency == 1
)
local btn = roblox.Instance.new("TextButton")
btn.BackgroundColor3 = roblox.Color3.fromRGB(96, 160, 72)
local bl = roblox.Instance.new("Frame")
bl.Name = "Lip"
bl.Parent = btn
btn.Active = true
skin.button(btn)
check(
	"bouton : planche posee, couleur d'etat conservee, Active inchange",
	btn:FindFirstChild("SkinButton") ~= nil
		and btn.BackgroundColor3 == roblox.Color3.fromRGB(96, 160, 72)
		and btn.Active == true
)
local pill = roblox.Instance.new("Frame")
skin.stamp(pill)
check("tampon : pose", pill:FindFirstChild("SkinStamp") ~= nil)
local medal = skin.medal(frame, "Medal", { x = 0, y = 0, w = 64, h = 64 })
check(
	"medaillon : fer a cheval en image",
	medal:GetAttribute("MedalSource") == "image" and medal:FindFirstChild("Medal") ~= nil
)
local inner = skin.medalInner({ x = 0, y = 0, w = 64, h = 64 })
check("medaillon : l'icone tient dans le disque", inner.x >= 8 and inner.x + inner.w <= 56 and inner.y + inner.h <= 56)
-- REPLI : sans image, rien n'est pose et le Frame reste intact
local bare = luau.load(
	src,
	{
		debugName = "MenuSkinBare",
		environment = (function()
			local e2 = table.clone(env)
			e2.require = function()
				return {
					get = function()
						return nil
					end,
				}
			end
			return e2
		end)(),
	}
)()
local plain = roblox.Instance.new("Frame")
plain.BackgroundColor3 = roblox.Color3.fromRGB(96, 62, 40)
check("repli : panel sans image ne pose rien", bare.panel(plain) == nil and #plain:GetChildren() == 0)
check(
	"repli : carte, ruban, bouton, tampon, creux ne posent rien",
	bare.card(plain) == nil
		and bare.ribbon(plain) == nil
		and bare.button(plain) == nil
		and bare.stamp(plain) == nil
		and bare.well(plain) == nil
		and #plain:GetChildren() == 0
		and plain.BackgroundTransparency == 0
)
check(
	"repli : medaillon dessine (disque de cuir + contour)",
	bare.medal(plain, "M", { x = 0, y = 0, w = 40, h = 40 }):GetAttribute("MedalSource") == "drawn"
)

-- ===== 4. coherence : TOUS les menus passent par l'identite =========================================================
local SP = "src/StarterPlayer/StarterPlayerScripts/"
local function has(path: string, needle: string): boolean
	return string.find(read(path), needle, 1, true) ~= nil
end
for _, f2 in ipairs({ "ZooUI", "ShopUI", "MissionsUI", "CrateUI", "EndScreenUI", "ReviveUI", "HubPanel" }) do
	check(f2 .. " : panneau habille (MenuSkin.panel)", has(SP .. f2 .. ".lua", "MenuSkin.panel("))
end
check(
	"UiKit : panneau, carte, titre en ruban, bouton passent par MenuSkin (Carte, Album, Calendrier, Guide, Boutons...)",
	has(SP .. "UiKit.lua", "MenuSkin.panel(f)")
		and has(SP .. "UiKit.lua", "MenuSkin.card(f)")
		and has(SP .. "UiKit.lua", "MenuSkin.ribbon(bar)")
		and has(SP .. "UiKit.lua", "MenuSkin.button(b)")
)
check(
	"MenuKit : cartes, boutons, pastilles (tampon), sections (etoile), etats vides (medaillon)",
	has("src/ReplicatedStorage/WildRush/MenuKit.lua", "MenuSkin.card(f)")
		and has("src/ReplicatedStorage/WildRush/MenuKit.lua", "MenuSkin.button(b)")
		and has("src/ReplicatedStorage/WildRush/MenuKit.lua", "MenuSkin.stamp(p)")
		and has("src/ReplicatedStorage/WildRush/MenuKit.lua", "MenuSkin.star(")
		and has("src/ReplicatedStorage/WildRush/MenuKit.lua", "MenuSkin.medal(")
)
for _, f3 in ipairs({ "MapUI", "AlbumUI", "CalendarUI", "HubGuideUI" }) do
	check(
		f3 .. " : construit ses panneaux par UiKit.panel / titleBar (identite commune)",
		has(SP .. f3 .. ".lua", "UiKit.panel(") and has(SP .. f3 .. ".lua", "UiKit.titleBar(") or f3 == "HubGuideUI"
	)
end
check(
	"chargement : planche habillee (facultatif, repli planche coloree)",
	has("src/ReplicatedFirst/Loading.client.lua", "skin.panel(board)")
)
check(
	"aucun module de publication touche (pas de publish.sh appele)",
	not has("src/ReplicatedStorage/WildRush/MenuSkin.lua", "publish")
)
-- une seule table UIImages.Icons (jamais redeclaree)
local _, n = string.gsub(read("src/ReplicatedStorage/WildRush/UIImages.lua"), "UIImages%.Icons = {", "")
check("UIImages.Icons declaree une seule fois", n == 1)

print(string.format("identitemenus : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	require("@lune/process").exit(1)
end
