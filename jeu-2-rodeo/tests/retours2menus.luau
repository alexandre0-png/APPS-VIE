--!nocheck
-- Tests Lune des retours v98 (deuxieme serie), partie interface : S1 (anneau du guide decale), S2 (zone sure des
-- panneaux, rectangle gris des Missions), S3 (ecran de fin translucide, voile qui reste, distance sur les pieces).
-- Logique pure + lecture des sources ; le rendu reel (Studio) n'est pas vu ici. Les faux Instances du client complet
-- (anneau qui suit JOUER avec une barre de 58 px, ecran de fin opaque et etat final force) sont dans runtime.luau.
local fs = require("@lune/fs")
local process = require("@lune/process")
local HubGuide = require("../src/ReplicatedStorage/WildRush/HubGuide")
local HudLayout = require("../src/ReplicatedStorage/WildRush/HudLayout")
local RunReveal = require("../src/ReplicatedStorage/WildRush/RunReveal")
local MapModel = require("../src/StarterPlayer/StarterPlayerScripts/MapModel")
local MapAtlas = require("../src/ReplicatedStorage/WildRush/MapAtlas")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function src(name)
	return fs.readFile("src/StarterPlayer/StarterPlayerScripts/" .. name .. ".lua")
end

-- 1. S1 : POSITION D'UNE CIBLE DANS LE REPERE DU VOILE -----------------------------------------------------------------
-- Faux Instances : un ScreenGui IgnoreGuiInset = true ; Roblox mesure AbsolutePosition SOUS la barre (inset), donc
-- une cible dessinee a y ecran = Y a AbsolutePosition.Y = Y - inset, et le voile plein ecran a AbsolutePosition.Y = -inset.
local function fakeGui(inset)
	local gui = { IgnoreGuiInset = true }
	function gui.obj(screenX, screenY, w, h)
		return { AbsolutePosition = { X = screenX, Y = screenY - inset }, AbsoluteSize = { X = w, Y = h } }
	end
	gui.veil = gui.obj(0, 0, 800, 600) -- voile plein ecran pose en (0, 0) : AbsolutePosition.Y = -inset
	return gui
end
for _, inset in ipairs({ 36, 58 }) do
	local g = fakeGui(inset)
	local carte = g.obj(120, 300, 90, 110) -- bouton Carte a l'ecran
	-- inset explicite (GuiService:GetGuiInset)
	local r = HubGuide.localRect(carte.AbsolutePosition, carte.AbsoluteSize, nil, inset, true)
	check(
		("S1 inset %d : inset explicite -> y local = y ecran"):format(inset),
		r and r.x == 120 and r.y == 300 and r.w == 90 and r.h == 110
	)
	-- origine mesuree du voile
	local r2 = HubGuide.localRect(carte.AbsolutePosition, carte.AbsoluteSize, g.veil.AbsolutePosition, nil, true)
	check(("S1 inset %d : origine du voile -> meme resultat"):format(inset), r2 and r2.x == 120 and r2.y == 300)
	-- ancien calcul (AbsolutePosition recopie tel quel) : decale de la barre vers le haut (le bug de la capture)
	check(
		("S1 inset %d : l'ancien calcul etait decale de %d px"):format(inset, inset),
		carte.AbsolutePosition.Y == r.y - inset
	)
	-- anneau autour de la cible, carte jamais dessus
	local ring = HubGuide.ringRect(r, 6)
	check(
		("S1 inset %d : anneau englobe la cible"):format(inset),
		ring.x <= r.x and ring.y <= r.y and ring.right >= r.right and ring.bottom >= r.bottom
	)
	for _, view in ipairs({ { 816, 408 }, { 1280, 720 }, { 390, 844 }, { 1920, 1080 } }) do
		local L = HubGuide.cardRect(view[1], view[2], inset, r)
		check(
			("S1 inset %d %dx%d : carte hors de la cible"):format(inset, view[1], view[2]),
			not HubGuide.overlaps(L.Card, r) or view[2] < 420
		)
	end
end
do
	-- ScreenGui SANS IgnoreGuiInset : repere local = repere d'AbsolutePosition (aucun decalage)
	local r = HubGuide.localRect({ X = 10, Y = 20 }, { X = 5, Y = 6 }, nil, 58, false)
	check("S1 : ScreenGui sans IgnoreGuiInset : pas de decalage", r and r.y == 20)
	check(
		"S1 : cible sans taille -> nil (anneau cache)",
		HubGuide.localRect({ X = 1, Y = 2 }, nil, nil, 58, true) == nil
	)
	check("S1 : valeurs NaN -> nil", HubGuide.localRect({ X = 0 / 0, Y = 2 }, { X = 1, Y = 1 }, nil, 58, true) == nil)
	local guide = src("HubGuideUI")
	check("S1 : HubGuideUI passe par HubGuide.localRect", guide:find("HubGuide.localRect(", 1, true) ~= nil)
	check(
		"S1 : HubGuideUI ne recopie plus AbsolutePosition dans l'anneau",
		guide:find("x = p.X, y = p.Y", 1, true) == nil
	)
	check(
		"S1 : anneau recale a chaque image tant que la carte est ouverte",
		guide:find("pcall(self._place, self)", 1, true) ~= nil
	)
	local client = src("WildRushClient.client")
	check(
		"S1 : client fournit l'inset explicite (GetGuiInset)",
		client:find("getGuiInset = function()", 1, true) ~= nil
	)
	-- autres elements positionnes : aucun autre script ne recopie AbsolutePosition dans une Position
	local others = 0
	for _, name in ipairs({
		"TutorialUI",
		"ShopUI",
		"ZooUI",
		"AlbumUI",
		"MapUI",
		"MissionsUI",
		"EndScreenUI",
		"HubMenu",
		"RaceFX",
	}) do
		if src(name):find("AbsolutePosition", 1, true) then
			others += 1
		end
	end
	check("S1 : aucun autre ecran ne se positionne sur AbsolutePosition", others == 0)
end

-- 2. S2 : ZONE SURE DES PANNEAUX ------------------------------------------------------------------------------------------
local SCREENS = {
	{ 816, 408 }, -- capture : vue Studio
	{ 1280, 720 },
	{ 1920, 1080 },
	{ 844, 390 }, -- telephone paysage
	{ 390, 844 }, -- telephone portrait
	{ 1024, 768 }, -- tablette
	{ 667, 375 },
	{ 360, 640 },
}
for _, inset in ipairs({ 36, 58 }) do
	for _, v in ipairs(SCREENS) do
		local w, h = v[1], v[2]
		local tag = ("S2 %dx%d inset %d"):format(w, h, inset)
		for _, opts in ipairs({
			{ frac = 0.62, maxW = 760 },
			{ frac = 0.96, maxW = 980, maxH = 640, minH = 300 },
			{ frac = 0.7, maxW = 780, maxH = 700 },
		}) do
			local P = HudLayout.panel(w, h, { top = inset }, opts)
			local bar = { x = 0, y = 0, w = w, h = inset }
			local ok = P.y >= inset + P.Margin and not HudLayout.overlaps(P, bar)
			ok = ok and P.x >= 0 and P.right <= w and P.bottom <= h
			ok = ok and P.Close.w >= 48 and P.Close.h >= 48 and P.Close.x + P.Close.w <= P.w
			ok = ok and P.Body.y >= P.HeaderH and P.Body.y + P.Body.h <= P.h and P.Body.x + P.Body.w <= P.w
			ok = ok
				and not HudLayout.overlaps(P.Title, P.Close)
				and P.TitleSize >= 24
				and P.BodySize >= 18
				and P.ButtonH >= 48
			check(tag .. " : panneau sous la barre Roblox, dans l'ecran, titre / croix / contenu en ordre", ok)
		end
		local P = HudLayout.panel(w, h, { top = inset }, {})
		check(tag .. " : marges egales gauche / droite", math.abs(P.x - (w - P.right)) <= 1)
		local M = MapModel.layout(w, h, inset)
		check(tag .. " : carte sous la barre Roblox", M.PanelY >= inset)
		local V = MapAtlas.layout(w, h, { top = inset }, {})
		check(tag .. " : carte visuelle sous la barre Roblox", V.Panel.y >= inset and V.Panel.y + V.Panel.h <= h)
		local Z = HudLayout.bottomSheet(w, h, { top = inset }, 0.62)
		check(tag .. " : zoo (panneau du bas) sous la barre Roblox", Z.y >= inset)
	end
end
do
	local P = HudLayout.panel(0 / 0, nil, nil, nil)
	check("S2 : entrees invalides -> panneau par defaut fini", P.w > 0 and P.h > 0 and P.y >= 0)
	local missions = src("MissionsUI")
	check(
		"S2 : Missions : plus de pince grise (rectangle gris flou)",
		missions:find("Theme.Palette.PadClip", 1, true) == nil and missions:find("local clip", 1, true) == nil
	)
	check(
		"S2 : Missions : une barre de titre « Missions »",
		missions:find('text = "Missions"', 1, true) ~= nil and missions:find('"TitleBar"', 1, true) ~= nil
	)
	check(
		"S2 : Missions : plus d'ancrage au centre (0.9 x 0.9 sur la barre Roblox)",
		missions:find("AnchorPoint", 1, true) == nil
	)
	for _, name in ipairs({ "MissionsUI", "HubPanel", "EndScreenUI", "ShopUI", "AlbumUI" }) do
		check(
			"S2 : " .. name .. " pose son panneau par HudLayout.panel (zone sure)",
			src(name):find("HudLayout.panel(", 1, true) ~= nil
		)
	end
	check("S2 : Zoo : inset reel (plus de 58 en dur)", src("ZooUI"):find("{ top = 58 }, self.detail", 1, true) == nil)
	-- carte visuelle (2026-12-16) : MapUI passe TOUS les insets reels (barre, encoches, marge TV) a MapAtlas.layout
	-- (avant : seulement .top a MapModel.layout) ; la position sous la barre est verifiee par cartevisuelle.luau.
	check(
		"S2 : Carte : inset reel",
		src("MapUI"):find("MapAtlas.layout(size.X, size.Y, UiKit.insets()", 1, true) ~= nil
	)
	check(
		"S2 : une seule lecture des insets (UiKit.insets)",
		src("WildRushClient.client"):find("local readInsets = UiKit.insets", 1, true) ~= nil
	)
	check(
		"S14 : bandeau « Mode test Studio » cache sous un panneau ou l'ecran de fin",
		src("WildRushClient.client"):find("and not hubState.anyPanel()\n\t\tand not (endScreenUI", 1, true) ~= nil
	)
end

-- 3. S3 : ECRAN DE FIN ET VOILE ------------------------------------------------------------------------------------------
do
	local fin = HudLayout.raceHud("end")
	check("S3 : distance du HUD cachee sur l'ecran de fin", fin.Distance == false)
	local es = src("EndScreenUI")
	check(
		"S3 : panneau de fin opaque (plus de 0.04)",
		es:find("frame.BackgroundTransparency = 0.04", 1, true) == nil
			and es:find('SetAttribute("OpaqueBg", 0)', 1, true) ~= nil
	)
	check("S3 : contenu de fin devant le fond (ZStack.watch)", es:find("ZStack.watch(frame)", 1, true) ~= nil)
	check("S3 : etat final force a chaque image apres l'ouverture", es:find("UiKit.settle(frame)", 1, true) ~= nil)
	local kit = src("UiKit")
	check(
		"S3 : popIn force l'etat final quand le tween finit ou est annule",
		kit:find("tween.Completed:Connect", 1, true) ~= nil
	)
	check(
		"S3 : Continuer ? : voile et flou remis a zero de force",
		src("ReviveUI"):find("self.veil.BackgroundTransparency = 1", 1, true) ~= nil
	)
	-- RunReveal.settle : voile retire mais reste a moitie visible (fondu interrompu) -> force a 1
	local st = RunReveal.new()
	RunReveal.clear(st, 10)
	check("S3 : voile a 1 : rien a forcer", RunReveal.settle(st, 20, 1) == false)
	check("S3 : voile a moitie, fondu en cours : on attend", RunReveal.settle(st, 10.5, 0.4) == false)
	check(
		"S3 : voile a moitie apres SettleAfter : force",
		RunReveal.settle(st, 10 + RunReveal.SettleAfter + 0.01, 0.4) == true
	)
	RunReveal.gate(st, 30)
	check("S3 : depart en cours (gate) : jamais force", RunReveal.settle(st, 99, 0.2) == false)
	check(
		"S3 : sortie du depart -> date d'arret notee",
		RunReveal.step(st, 30 + RunReveal.MaxWait, false) == "force" and st.IdleSince == 30 + RunReveal.MaxWait
	)
	local st2 = RunReveal.new()
	check("S3 : sans date : la mesure demarre", RunReveal.settle(st2, 5, 0.5) == false and st2.IdleSince == 5)
	check("S3 : ... puis force", RunReveal.settle(st2, 5 + RunReveal.SettleAfter + 0.01, 0.5) == true)
	check("S3 : HubZoo applique RunReveal.settle", src("HubZoo"):find("RunReveal.settle(", 1, true) ~= nil)
end

print(string.format("retours2menus : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
