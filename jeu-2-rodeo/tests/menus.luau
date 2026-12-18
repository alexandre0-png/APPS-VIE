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
local AlbumModel = require("../src/ReplicatedStorage/WildRush/AlbumModel")
local MapModel = require("../src/StarterPlayer/StarterPlayerScripts/MapModel")
local Islands = require("../src/ReplicatedStorage/WildRush/Islands")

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
	check(
		"theme : carte papier creme claire, texte sombre dessus",
		ui.Card[1] > 200 and ui.Card[2] > 200 and ui.CardText[1] < 80
	)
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
	check("dompte : singulier", MenuModel.tamedText(1, 10, "buffle", "buffles") == "1/10 buffle capturé") -- glossaire : « capturer »
	check("dompte : pluriel", MenuModel.tamedText(3, 10, "buffle", "buffles") == "3/10 buffles capturés")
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
	check(name .. " : bateau sans chevauchement (" .. tostring(clash) .. ")", clash == nil)
	local inside = true
	for _, r in pairs(rects) do
		inside = inside and r.x >= 0 and r.y >= 0 and r.right <= w and r.bottom <= h
	end
	check(name .. " : tout dans l’ecran", inside)
	local big = true
	for _, r in pairs(H.Buttons) do
		big = big and r.w >= 44 and r.h - H.LabelSize >= 44
	end
	check(name .. " : tuiles >= 44 px, libelle >= 16 px", big and H.LabelSize >= 16)
	check(name .. " : colonne a gauche, une seule colonne sur ces 5 ecrans", H.Columns == 1 and H.Column.x <= 30)
	check(name .. " : scene 3D libre au centre (>= 15 % de la hauteur)", H.FreeBottom - H.FreeTop >= h * 0.15)
	local S = HudLayout.bottomSheet(w, h, insets, 0.5)
	check(
		name .. " : panneau du bas dans l’ecran, sous la barre Roblox, scene visible au-dessus",
		S.x >= 0 and S.right <= w and S.bottom <= h and S.y >= 58 + 8 and S.y >= h * 0.4
	)
	check(name .. " : panneau du bas >= 280 px de haut", S.h >= 280)
end
check(
	"bateau : libelles en casse mixte comme la reference, sans emoji",
	HudLayout.HubButtons[1].Label == "Zoo" and HudLayout.HubButtons[3].Label == "Album"
)

-- 4bis. ALBUM ---------------------------------------------------------------------------------------------------------
do
	local fresh =
		AlbumModel.entries({ Discovered = { "Buffalo" }, Variants = { "Buffalo_Base" }, Seen = { "Buffalo" } })
	local have, total, text = AlbumModel.counter(fresh)
	-- atelier felins : 51 + Flamant, Bison, Chameau = 54
	check("album : especes des 5 iles seulement (54)", total == 54 and #AlbumModel.species() == 54)
	check(
		"album : nouveau joueur = buffle de depart capture (album jamais vide)",
		have == 1 and text == "1/54 découvertes"
	)
	check(
		"album : buffle en premier, capture, sans badge",
		fresh[1].Id == "Buffalo" and fresh[1].Captured and fresh[1].Badge == nil
	)
	local p = {
		Discovered = { "Buffalo", "Gorilla" },
		Seen = { "Buffalo", "Zebra", "Gorilla" },
		Variants = { "Buffalo_Base", "Buffalo_Soleil", "Gorilla_Base" },
		Zoo = { Buffalo = { Level = 4 } },
	}
	local e = AlbumModel.entries(p)
	local byId = {}
	for _, x in ipairs(e) do
		byId[x.Id] = x
	end
	check("album : variante legendaire = badge Doré", byId.Buffalo.Badge == "gold" and byId.Buffalo.Golden)
	check("album : espece rencontree = silhouette nommee", byId.Zebra.State == "seen" and byId.Zebra.Name == "Zèbre")
	check("album : espece inconnue = « ? »", byId.Elephant.State == "unknown" and byId.Elephant.Name == "?")
	check("album : habitat repris de la vue Zoo", byId.Buffalo.HabitatLevel == 4)
	check(
		"album : capture deduite d'une variante possedee (vue sans Discovered)",
		AlbumModel.entries({ Variants = { "Lion_Base" } })[5].Captured == true
	)
	local filters = AlbumModel.filters(e)
	check("album : filtres Toutes + 5 iles", #filters == 6 and filters[1].Name == "Toutes" and filters[2].Have == 1)
	check(
		"album : filtre Jungle",
		#AlbumModel.filter(e, "Jungle") == 10 and AlbumModel.filter(e, "Jungle")[1].Island == "Jungle"
	)
	for _, sz in ipairs(SCREENS) do
		local pw = sz[1] < sz[2] and math.floor(sz[1] * 0.96) or math.min(math.floor(sz[1] * 0.72), 980) -- AlbumUI:Layout
		local g = AlbumModel.grid(pw - 24, sz[2] * 0.84 - 218)
		local pageList, page, pages = AlbumModel.page(e, 1, g.PerPage)
		check(
			"album "
				.. sz[3]
				.. " : grille 3-6 colonnes, vignettes >= 88 px, <= 11 par page (+1 fiche = 12 apercus 3D)",
			g.Columns >= 3
				and g.Columns <= 6
				and g.Cell >= 88
				and g.PerPage <= 11
				and #pageList <= g.PerPage
				and AlbumModel.viewportCount(pageList) + 1 <= AlbumModel.MAX_VIEWPORTS
				and pages >= 1
				and page == 1
		)
	end
	local _, last, pages = AlbumModel.page(e, 99, 9)
	check("album : page bornee", last == pages and pages == math.ceil(54 / 9))
	local d = AlbumModel.detail(byId.Buffalo)
	check(
		"album : fiche detaillee (rarete, ile, variantes, habitat)",
		d.Title == "Buffle africain"
			and d.Lines[3] == "Variantes capturées : 2/9"
			and d.Lines[4] == "Habitat : niveau 4"
	)
	check("album : fiche d'une espece inconnue", AlbumModel.detail(byId.Elephant).Title == "?")
	check("album : vue absurde = album lisible (aucune erreur)", #AlbumModel.entries("x") == 54)
	check("album : etat vide soigne", AlbumModel.EMPTY_TEXT == "Aucun animal : va en course !")
	local ui = fs.readFile("src/StarterPlayer/StarterPlayerScripts/AlbumUI.lua")
	check("album : apercus detruits a la fermeture", ui:find("self:_clearViewports()", 1, true) ~= nil)
	check(
		"album : budget applique avant chaque apercu",
		ui:find("#self.viewports >= AlbumModel.MAX_VIEWPORTS", 1, true) ~= nil
	)
	local progress = fs.readFile("src/ServerScriptService/Services/Progress.lua")
	check(
		"album : la vue Progress envoie Discovered et Seen",
		progress:find("Discovered = data.Discovered", 1, true) ~= nil
			and progress:find("Seen = data.Seen", 1, true) ~= nil
	)
end

-- 4ter. CARTE ---------------------------------------------------------------------------------------------------------
do
	local grounds = {}
	for _, id in ipairs(Islands.Order) do
		local b = MapModel.Biomes[id]
		local inside = b ~= nil and #b.Shapes >= 5
		for _, sh in ipairs(b and b.Shapes or {}) do
			inside = inside and sh.X >= 0 and sh.X <= 1 and sh.Y >= 0 and sh.Y <= 1 and sh.W > 0 and sh.H > 0
		end
		check("carte : ile " .. id .. " illustree (>= 5 formes, dans la carte)", inside)
		grounds[table.concat(b.Ground, ",") .. "/" .. table.concat(b.Sky, ",")] = true
	end
	local distinct = 0
	for _ in pairs(grounds) do
		distinct += 1
	end
	check("carte : 5 biomes aux couleurs differentes", distinct == 5)
	local segs = MapModel.levelSegments(3, 5)
	check("carte : barre de 5 segments, 3 remplis", #segs == 5 and segs[3].Filled and not segs[4].Filled)
	check(
		"carte : pastille de recompense du niveau courant",
		MapModel.rewardBadge({ { State = "done" }, { State = "current", Reward = { Coins = 250 } } }) == "+250"
			and MapModel.rewardBadge({ { State = "done" } }) == nil
	)
	for _, sz in ipairs(SCREENS) do
		local L = MapModel.layout(sz[1], sz[2])
		check(
			"carte " .. sz[3] .. " : textes >= 16 px, fermer >= 48 px, dans l’ecran",
			L.BodySize >= 16
				and L.TitleSize >= 16
				and L.Close >= 48
				and L.PanelX >= 0
				and L.PanelX + L.PanelW <= sz[1]
				and L.PanelY + L.PanelH <= sz[2]
		)
	end
	local ui = fs.readFile("src/StarterPlayer/StarterPlayerScripts/MapUI.lua")
	check("carte : chemin entre les iles", ui:find('"Link_"', 1, true) ~= nil)
	-- carte visuelle (2026-12-16) : lockOverlay(parent, voile, taille) ; l'ile verrouillee pose son cadenas sur son dessin
	check("carte : cadenas dessine sur une ile verrouillee", ui:find("lockOverlay(art, false", 1, true) ~= nil)
	check("carte : un seul ecran scrollable", ui:find('"IslandList"', 1, true) ~= nil)
end

-- 4quater. ZOO / HABITAT (lecture du source : rendu jamais vu) -----------------------------------------------------
do
	local zoo = fs.readFile("src/StarterPlayer/StarterPlayerScripts/ZooUI.lua")
	check(
		"zoo : panneau pose en bas (HudLayout.bottomSheet), la scene reste visible",
		zoo:find("HudLayout.bottomSheet(", 1, true) ~= nil
	)
	check("zoo : recette a encaisser en gros (CashAmount)", zoo:find('"CashAmount"', 1, true) ~= nil)
	check("zoo : habitats en cartes", zoo:find("function ZooUI:RenderHabitatCards", 1, true) ~= nil)
	check(
		"zoo : ecran d'habitat avec ◀ ▶, segments, Retour et Jouer",
		zoo:find('"PrevHabitat"', 1, true) ~= nil
			and zoo:find("segmentBar(", 1, true) ~= nil
			and zoo:find('"PlayButton"', 1, true) ~= nil
	)
	check("zoo : ecran Avantages (Perk_Lv)", zoo:find('"Perk_Lv"', 1, true) ~= nil)
	check("zoo : aucun texte sous 16 px (MinTextSize = Theme.MinText)", zoo:find("MinTextSize = 14", 1, true) == nil)
end

-- 4quinquies. HARMONISATION (missions, boutique, caisses, fin de course, « Continuer ? ») -------------------------
do
	for _, name in ipairs({ "MissionsUI", "ShopUI", "CrateUI" }) do
		local src = fs.readFile("src/StarterPlayer/StarterPlayerScripts/" .. name .. ".lua")
		check(
			name .. " : style unique (Theme.UI) et polices >= 16 (Theme.MinText)",
			src:find("Theme.UI", 1, true) ~= nil
				and src:find("Theme.MinText", 1, true) ~= nil
				and src:find("MinTextSize = 14", 1, true) == nil
				and src:find("limit(b, 11", 1, true) == nil
				and src:find("limit(l, 11", 1, true) == nil
		)
	end
	for _, name in ipairs({ "EndScreenUI", "ReviveUI" }) do
		local src = fs.readFile("src/StarterPlayer/StarterPlayerScripts/" .. name .. ".lua")
		check(
			name .. " : bord sombre et arrondi du style unique",
			src:find("Theme.Radius.Panel", 1, true) ~= nil and src:find("UiKit.UI.PanelEdge", 1, true) ~= nil
		)
	end
	local uikit = fs.readFile("src/StarterPlayer/StarterPlayerScripts/UiKit.lua")
	check("UiKit : plancher de police 16 px", uikit:find("UiKit.MIN_TEXT = 16", 1, true) ~= nil)
end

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
