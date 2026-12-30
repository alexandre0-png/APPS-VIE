--!nocheck
-- Rectangles réels de l'interface sur téléphone couché, 800×360 et 844×390 (encoche et barres déduites), à la taille de texte par défaut
-- en français et à 1,3 en allemand (les textes les plus longs) : rien hors cadre, rien de recouvert, cibles ≥ 44 px, et les boutons
-- décisifs (« Fermer », « Aller au départ », disciplines) visibles SANS défiler. Vraie interface, émulateur sans monde (tests/lib/ui_emu).
local H = require("./lib/harness")
local B = require("./lib/ui_emu")
local I, P, E, J = B.I, B.P, B.E, B.J

local MIN = 44
local ctx = B.boot({})
B.floor(ctx)
local players = {}
for i, phone in B.PHONES do
	players[i] = B.phone(ctx, 2600 + i, phone)
end
for _, pl in players do
	assert(B.ready(ctx, pl), "interface non construite : " .. pl.name)
end

local function menuOf(pl)
	return I.FindFirstChild(ctx:gui(pl), "SkiMenu")
end
local function find(pl, name: string, under)
	local inst = ctx:findGui(pl, name, under or menuOf(pl))
	assert(inst, pl.name .. " : " .. name .. " introuvable")
	return inst
end
-- Entièrement visible à l'écran, sans aucune découpe (donc sans défiler).
local function fullyVisible(tag: string, inst)
	local r, v = B.rect(inst), B.visible(inst)
	H.ok(E.Layout.shown(inst), tag .. " affiché")
	H.ok(math.abs(r.w - v.w) < 1 and math.abs(r.h - v.h) < 1, tag .. " entier sans défiler : " .. B.text(r) .. " visible " .. B.text(v))
end
local function target(tag: string, inst)
	fullyVisible(tag, inst)
	local r = B.rect(inst)
	H.ok(r.w >= MIN and r.h >= MIN, tag .. " ≥ 44 px : " .. B.text(r))
end
local function disjoint(tag: string, list)
	for a = 1, #list do
		for b = a + 1, #list do
			local ra, rb = B.rect(list[a]), B.rect(list[b])
			H.ok(not B.overlap(ra, rb), ("%s : %s %s / %s %s disjoints"):format(tag, P(list[a]).Name, B.text(ra), P(list[b]).Name, B.text(rb)))
		end
	end
end
local function audit(tag: string, pl, root)
	local r = J.audit(ctx, pl, root, MIN)
	-- L'émulateur n'applique pas AutomaticSize : la section « Série » des missions y a une hauteur nulle et chevauche à tort la suite.
	for i = #r.covered, 1, -1 do
		if string.find(r.covered[i], "MissionsScroll.Streak.", 1, true) then
			table.remove(r.covered, i)
		end
	end
	H.ok(r.buttons > 0, tag .. " : aucun bouton trouvé")
	H.eq(#r.offscreen, 0, tag .. " hors cadre : " .. J.short(r.offscreen))
	H.eq(#r.covered, 0, tag .. " recouverts : " .. J.short(r.covered))
	H.eq(#r.small, 0, tag .. " trop petits : " .. J.short(r.small))
end

-- Réglages posés par les VRAIS boutons de l'écran Paramètres.
local function setUp(pl, lang: string, scale: number)
	B.open(ctx, pl, "settings")
	ctx:click(find(pl, "Lang_" .. lang))
	ctx:run(0.5)
	local row = rawget(find(pl, "SliderHit_text_scale"), "_par")
	for _ = 1, math.floor((scale - 1) / 0.05 + 0.5) do
		ctx:click(find(pl, "Plus", row))
	end
	ctx:run(1.5)
end

for _, case in { { lang = "fr", scale = 1 }, { lang = "de", scale = 1.3 } } do
	for _, pl in players do
		local tag = ("%s %s ×%.1f"):format(pl.name, case.lang, case.scale)
		setUp(pl, case.lang, case.scale)

		H.test(tag .. " : Équipement — disciplines et filtres sur une rangée, une carte entière visible", function()
			local menu = B.open(ctx, pl, "equipment")
			audit("équipement", pl, menu)
			local ski, board, bar, list = find(pl, "Discipline_ski"), find(pl, "Discipline_snowboard"), find(pl, "SlotBar"), find(pl, "ListArea")
			target("Ski", ski)
			target("Snowboard", board)
			disjoint("équipement", { ski, board, bar, list })
			H.ok(B.visible(list).h >= 90, "liste utilisable : " .. B.text(B.visible(list)))
		end)

		H.test(tag .. " : Carte — côte à côte, « Aller au départ » visible sans défiler", function()
			local menu = B.open(ctx, pl, "map")
			ctx:click(find(pl, "Run_bleue_cime"))
			ctx:run(0.3)
			audit("carte", pl, menu)
			local canvas, side, go = find(pl, "Canvas"), find(pl, "Side"), find(pl, "GoToStart")
			fullyVisible("carte", canvas)
			target("Aller au départ", go)
			disjoint("carte", { find(pl, "CanvasHolder"), side, find(pl, "MapTabs") })
			disjoint("colonne", { find(pl, "SideScroll"), go })
			local c = B.rect(canvas)
			H.ok(c.x + c.w <= B.rect(side).x, "carte à gauche de la colonne")
			H.ok(c.h >= 130 and c.w >= 200, "carte assez grande pour viser au doigt : " .. B.text(c))
		end)

		H.test(tag .. " : Boutique — la liste d'objets a une hauteur", function()
			B.open(ctx, pl, "shop")
			ctx:click(find(pl, "Tab_items"))
			ctx:run(0.5)
			audit("boutique", pl, menuOf(pl))
			local list = B.visible(find(pl, "ListArea"))
			H.ok(list.h >= 40, "liste visible : " .. B.text(list))
		end)

		H.test(tag .. " : Aperçu produit — personnage à gauche, textes et « Fermer » à droite", function()
			B.open(ctx, pl, "shop")
			ctx:click(find(pl, "Tab_premium"))
			ctx:run(1.5)
			ctx:click(find(pl, "Try_station_vip"))
			ctx:run(0.5)
			local panel = find(pl, "PreviewPanel")
			audit("aperçu", pl, panel)
			local view, texts, close = find(pl, "ViewportHost"), find(pl, "PreviewTexts"), find(pl, "ClosePreview")
			fullyVisible("personnage", view)
			target("Fermer", close)
			disjoint("aperçu", { view, texts, close })
			H.ok(B.rect(view).h >= 140, "personnage lisible : " .. B.text(B.rect(view)))
			H.ok(B.rect(view).x + B.rect(view).w <= B.rect(texts).x, "textes à droite du personnage")
			local ok, why = J.press(ctx, pl, close)
			H.ok(ok, "« Fermer » reçoit le doigt : " .. tostring(why))
			ctx:run(0.3)
			H.eq(ctx:findGui(pl, "PreviewPanel", menuOf(pl)), nil, "aperçu fermé")
			ctx:click(find(pl, "Tab_items"))
		end)

		H.test(tag .. " : Paramètres et navigation — cibles et textes", function()
			local menu = B.open(ctx, pl, "settings")
			audit("paramètres", pl, menu)
			local clipped = B.clippedTexts(menu)
			H.eq(#clipped, 0, "textes coupés : " .. table.concat(clipped, " | "))
			for _, screen in { "equipment", "map", "shop" } do
				local m = B.open(ctx, pl, screen)
				local bad = {}
				for _, t in B.clippedTexts(m) do
					if not string.find(t, "Missing_", 1, true) then -- « Il te manque N » : bouton grisé, hors de ce lot
						table.insert(bad, t)
					end
				end
				H.eq(#bad, 0, screen .. " textes coupés : " .. table.concat(bad, " | "))
			end
			B.close(ctx, pl)
		end)

		H.test(tag .. " : HUD de glisse — bouton de discipline sans recouvrement", function()
			local hud = I.FindFirstChild(ctx:gui(pl), "GlisseHud")
			local list = {}
			for _, name in { "Discipline", "Saut", "Figure", "Grab", "Recommencer", "Chausser" } do
				local b = find(pl, name, hud)
				H.ok(E.Layout.shown(b), name .. " affiché en glisse")
				target(name, b)
				table.insert(list, b)
			end
			disjoint("HUD", list)
			local speed = ctx:findGui(pl, "Speed", I.FindFirstChild(ctx:gui(pl), "SkiHud"))
			if speed and E.Layout.shown(speed) then
				disjoint("HUD / vitesse", { list[1], speed })
			end
		end)
	end
end

-- Première connexion : la carte du tutoriel ne recouvre aucun bouton du HUD de glisse, ni Menu, ni le guide, à chacune de ses étapes.
for i, phone in B.PHONES do
	for _, mode in { { "fr", 1 }, { "de", 1.3 } } do
		H.test(("%s %s ×%.1f : tutoriel sans recouvrement, boutons et textes entiers"):format(phone.name, mode[1], mode[2]), function()
			local pl = B.phone(ctx, 2650 + i * 10 + mode[2] * 10, phone)
			assert(B.ready(ctx, pl), "interface non construite")
			setUp(pl, mode[1], mode[2])
			B.close(ctx, pl)
			ctx:run(1)
			local gui = I.FindFirstChild(ctx:gui(pl), "SkiTutorial")
			local others = {}
			for _, name in { "Discipline", "Saut", "Figure", "Grab", "Recommencer", "Chausser" } do
				table.insert(others, find(pl, name, I.FindFirstChild(ctx:gui(pl), "GlisseHud")))
			end
			table.insert(others, find(pl, "OpenMenu", ctx:gui(pl)))
			for _, name in { "TopLeft", "Speed" } do
				table.insert(others, find(pl, name, I.FindFirstChild(ctx:gui(pl), "SkiHud")))
			end
			local function step(tag: string)
				local card = find(pl, "Card", gui)
				for _, o in others do
					if E.Layout.shown(o) then
						disjoint(tag, { card, o })
					end
				end
				local list = {}
				for _, name in { "Start", "Next", "Discipline_ski", "Discipline_snowboard", "SkipAll" } do
					local b = ctx:findGui(pl, name, gui)
					if b and E.Layout.shown(b) then
						target(tag .. " " .. name, b)
						table.insert(list, b)
					end
				end
				disjoint(tag, list)
				H.eq(table.concat(B.clippedTexts(gui), " ; "), "", tag .. " textes coupés")
			end
			step("proposition")
			J.press(ctx, pl, find(pl, "Start", gui))
			ctx:run(1)
			step("étape 1")
			J.press(ctx, pl, find(pl, "Next", gui))
			ctx:run(1)
			step("discipline")
			J.press(ctx, pl, find(pl, "Discipline_ski", gui))
			ctx:run(2)
			step("étape 3")
		end)
	end
end

H.test("390x844 (portrait) de ×1.3 : les 10 écrans et le HUD, cibles atteignables ; carte empilée, « Aller au départ » sans défiler", function()
	local pl = B.phone(ctx, 2610, B.PORTRAIT)
	assert(B.ready(ctx, pl), "interface non construite")
	setUp(pl, "de", 1.3)
	for _, screen in { "play", "map", "equipment", "shop", "missions", "events", "season", "leaderboards", "profile", "settings" } do
		audit(screen, pl, B.open(ctx, pl, screen))
		local nav = B.clippedTexts(find(pl, "Nav"))
		H.eq(#nav, 0, "navigation coupée : " .. table.concat(nav, " | "))
	end
	H.ok(B.rect(find(pl, "SliderHit_volume_sfx")).w >= 60, "piste du curseur utilisable : " .. B.text(B.rect(find(pl, "SliderHit_volume_sfx"))))
	B.open(ctx, pl, "map")
	ctx:click(find(pl, "Run_bleue_cime"))
	ctx:run(0.3)
	target("Aller au départ", find(pl, "GoToStart"))
	H.ok(B.rect(find(pl, "Side")).y > B.rect(find(pl, "Canvas")).y, "colonne sous la carte")
	B.close(ctx, pl)
	target("Discipline", find(pl, "Discipline", I.FindFirstChild(ctx:gui(pl), "GlisseHud")))
end)

H.test("aucune erreur de script pendant le parcours", function()
	H.eq(#ctx.w.errors, 0, ctx.w.errors[1] and ctx.w.errors[1].msg)
end)

H.finish("ui_tactile")
