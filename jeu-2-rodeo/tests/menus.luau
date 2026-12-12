--!nocheck
-- MENUS (refonte C2) : tests PURS (Lune) du style unique (Theme), des pastilles et segments (MenuModel), de la mise en
-- page du bateau et du panneau du bas sur 5 ecrans (HudLayout), de l'album (AlbumModel), de la carte (MapModel) et de
-- l'habitat. RENDU JAMAIS VU : seuls des rectangles, des textes et des budgets calcules sont verifies ici ; le dessin
-- reel (Frame, ViewportFrame, animations) n'est vu que dans Studio (runtime.luau le rejoue sur de faux Instances).
local fs = require("@lune/fs")
local process = require("@lune/process")
local Theme = require("../src/ReplicatedStorage/WildRush/Theme")
local HudLayout = require("../src/ReplicatedStorage/WildRush/HudLayout")
local MenuModel = require("../src/ReplicatedStorage/WildRush/MenuModel")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local SCREENS = {
	{ 390, 844, "telephone 390x844" },
	{ 430, 932, "telephone 430x932" },
	{ 820, 1180, "tablette 820x1180" },
	{ 1366, 768, "PC 1366x768" },
	{ 1920, 1080, "PC 1920x1080" },
}

-- 1. STYLE UNIQUE ---------------------------------------------------------------------------------------------------
do
	local ui = Theme.UI
	for _, key in ipairs({ "Panel", "PanelDeep", "PanelEdge", "Card", "CardText", "TitleText", "Badge", "Coin" }) do
		local c = ui[key]
		check("theme : couleur " .. key .. " (RGB 0-255)", type(c) == "table" and #c == 3 and c[1] >= 0 and c[1] <= 255)
	end
	for _, kind in ipairs({ "Play", "Back", "Blue", "Gold", "Purple", "Red", "Off" }) do
		local b = Theme.Buttons[kind]
		check(
			"theme : bouton " .. kind .. " a relief (levre plus sombre que la face)",
			b ~= nil and (b.Edge[1] + b.Edge[2] + b.Edge[3]) < (b.Face[1] + b.Face[2] + b.Face[3])
		)
	end
	check("theme : Jouer vert, Retour brun", Theme.Buttons.Play.Face[2] > Theme.Buttons.Play.Face[1])
	check("theme : bouton desactive = gris", Theme.buttonColors("Play", false) == Theme.Buttons.Off)
	check("theme : carte cyan claire, texte sombre dessus", ui.Card[3] > 200 and ui.CardText[1] < 80)
	for _, sz in ipairs(SCREENS) do
		local ok = true
		for _, kind in ipairs({ "Title", "Big", "Body", "Small", "Button" }) do
			ok = ok and Theme.textSize(kind, sz[2]) >= 16
		end
		check("theme : polices >= 16 px (" .. sz[3] .. ")", ok)
	end
	check("theme : hauteur absurde -> polices >= 16", Theme.textSize("Small", 0 / 0) >= 16)
	check("theme : ouverture courte (< 0,3 s)", Theme.OpenTime > 0 and Theme.OpenTime < 0.3)
	check("theme : cibles >= 44 px, polices >= 16 px", Theme.MinTouch >= 44 and Theme.MinText >= 16)
end

-- 2. PASTILLES ET SEGMENTS --------------------------------------------------------------------------------------------
do
	local none = MenuModel.hubBadges({})
	check("pastilles : rien a recuperer = aucune pastille", not (none.Zoo or none.Missions or none.Map))
	local b = MenuModel.hubBadges({
		Daily = { { status = "active" }, { status = "claimable" } },
		Crates = { { Count = 0 }, { Count = 2 } },
		Zoo = { Buffalo = { Pending = 12 } },
	})
	check("pastilles : mission a reclamer, caisse a ouvrir, recette du zoo", b.Missions and b.Map and b.Zoo)
	check(
		"pastilles : hebdomadaire seulement avec le drapeau",
		not MenuModel.hubBadges({ Weekly = { { status = "claimable" } } }).Missions
			and MenuModel.hubBadges({ Weekly = { { status = "claimable" } } }, nil, true).Missions
	)
	check("pastilles : annonce MissionsDone", MenuModel.hubBadges({}, { missionsDone = true }).Missions)
	check("pastilles : vue absurde sans erreur", MenuModel.hubBadges("x").Zoo == false)
	local segs = MenuModel.segments(4, 9)
	local filled, ordered = 0, true
	for i, s in ipairs(segs) do
		filled += s.Filled and 1 or 0
		if i > 1 then
			ordered = ordered and s.X > segs[i - 1].X + segs[i - 1].W
		end
	end
	check("segments : 9 segments, 4 remplis, sans chevauchement", #segs == 9 and filled == 4 and ordered)
	check("segments : dans la barre (0 a 1)", segs[1].X > 0 and segs[9].X + segs[9].W < 1)
	check("segments : niveau borne", #MenuModel.segments(99, 9) == 9 and not MenuModel.segments(-3, 9)[1].Filled)
	check("dompte : singulier", MenuModel.tamedText(1, 10, "buffle", "buffles") == "1/10 buffle dompté")
	check("dompte : pluriel", MenuModel.tamedText(3, 10, "buffle", "buffles") == "3/10 buffles domptés")
end

-- 3. BATEAU ET PANNEAU DU BAS SUR 5 ECRANS ----------------------------------------------------------------------------
for _, sz in ipairs(SCREENS) do
	local w, h, name = sz[1], sz[2], sz[3]
	local insets = { top = 58, left = 0, right = 0, bottom = 0 }
	local H = HudLayout.hub(w, h, insets, { touch = false })
	local rects = {
		Coins = H.Coins,
		CoinsPlus = H.CoinsPlus,
		Season = H.Season,
		SavePill = H.SavePill,
		Help = H.Help,
		MountPicker = H.MountPicker,
		Play = H.Play,
		BossLine = H.BossLine,
		Message = H.Message,
	}
	for id, r in pairs(H.Buttons) do
		rects["Btn" .. id] = r
	end
	local clash = nil
	for a, ra in pairs(rects) do
		for c, rc in pairs(rects) do
			if a < c and HudLayout.overlaps(ra, rc) then
				clash = a .. "/" .. c
			end
		end
	end
	check(name .. " : bateau sans chevauchement (" .. tostring(clash) .. ")", clash == nil)
	local inside = true
	for _, r in pairs(rects) do
		inside = inside and r.x >= 0 and r.y >= 0 and r.right <= w and r.bottom <= h
	end
	check(name .. " : tout dans l'ecran", inside)
	local big = true
	for _, r in pairs(H.Buttons) do
		big = big and r.w >= 44 and r.h - H.LabelSize >= 44
	end
	check(name .. " : tuiles >= 44 px, libelle >= 16 px", big and H.LabelSize >= 16)
	check(name .. " : colonne a gauche, une seule colonne sur ces 5 ecrans", H.Columns == 1 and H.Column.x <= 30)
	check(name .. " : scene 3D libre au centre (>= 15 % de la hauteur)", H.FreeBottom - H.FreeTop >= h * 0.15)
	local S = HudLayout.bottomSheet(w, h, insets, 0.5)
	check(
		name .. " : panneau du bas dans l'ecran, sous la barre Roblox, scene visible au-dessus",
		S.x >= 0 and S.right <= w and S.bottom <= h and S.y >= 58 + 8 and S.y >= h * 0.4
	)
	check(name .. " : panneau du bas >= 280 px de haut", S.h >= 280)
end
check(
	"bateau : libelles en casse mixte comme la reference, sans emoji",
	HudLayout.HubButtons[1].Label == "Zoo" and HudLayout.HubButtons[3].Label == "Album"
)

-- 4. CLIENT (lecture du source) ---------------------------------------------------------------------------------------
do
	local hubMenu = fs.readFile("src/StarterPlayer/StarterPlayerScripts/HubMenu.lua")
	local uikit = fs.readFile("src/StarterPlayer/StarterPlayerScripts/UiKit.lua")
	check("bateau : icones dessinees (UiKit.icon), pas d'emoji", hubMenu:find("UiKit.icon(", 1, true) ~= nil)
	check("bateau : pastilles rouges (MenuModel.hubBadges)", hubMenu:find("MenuModel.hubBadges", 1, true) ~= nil)
	check("style : chevrons et segments dessines", uikit:find("function UiKit.chevron", 1, true) ~= nil)
	check("style : aucun emoji dans UiKit", uikit:find("[\240-\244]") == nil)
end

print(string.format("menus : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
