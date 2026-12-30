--!nocheck
-- Actions réelles de l'interface au doigt, dans l'émulateur sans monde (tests/lib/ui_emu) : discipline (menu, HUD, en l'air, au retour),
-- curseurs, taille du texte, sons, « Aller au départ », couleurs de tenue, produits hors vente, passe dans l'historique, invite des remontées.
local H = require("./lib/harness")
local B = require("./lib/ui_emu")
local Shop = require("../tools/emu/lib/boutique")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
Locale.merge(require("../src/ReplicatedStorage/Config/LocaleUI"))
Locale.merge(require("../src/ReplicatedStorage/Config/LocaleWorld"))
local Products = require("../src/ReplicatedStorage/Config/Products")
local I, P, E = B.I, B.P, B.E

local USER = 2601
-- prix de catalogue = prix configurés, SAUF le Season Pass : le serveur bloque sa vente (écart de prix)
local catalog = Shop.catalog({ [Products.Bundles.season_pass_premium.id] = { kind = "product", price = 9999, name = "season_pass_premium", forSale = true } })
local ctx = B.boot(Shop.boot({ marketplace = { catalog = catalog, policy = "manual" } }))
B.floor(ctx)
-- Joueur possédant la Station VIP achetée sur le site : aucun achat en jeu, donc aucune trace dans son historique.
Shop.market(ctx):grantPass(USER, Products.GamePasses.station_vip.id)
local pl = B.phone(ctx, USER, B.PHONES[1])
assert(B.ready(ctx, pl), "interface non construite")

local function lp()
	return pl.peer.localPlayer
end
local function menu()
	return I.FindFirstChild(ctx:gui(pl), "SkiMenu")
end
local function find(name: string, under)
	local inst = ctx:findGui(pl, name, under or menu())
	assert(inst, name .. " introuvable")
	return inst
end
local function tap(inst)
	local ok, why = B.J.press(ctx, pl, inst)
	H.ok(ok, P(inst).Name .. " reçoit le doigt : " .. tostring(why))
	ctx:run(0.1)
end
local function runtime()
	return ctx:cmod(pl, "PlayerScripts", "Glisse", "GlisseRuntime")
end
local function saved(key: string)
	return (Shop.profile(ctx, pl, "settings") or {})[key]
end
local function hud()
	return I.FindFirstChild(ctx:gui(pl), "GlisseHud")
end

H.test("discipline : le bouton de l'Équipement change VRAIMENT la glisse, et le serveur l'enregistre", function()
	ctx:waitFor(function()
		return runtime().getDiscipline() == "ski"
	end, 10)
	B.open(ctx, pl, "equipment")
	tap(find("Discipline_snowboard"))
	ctx:run(1.5)
	H.eq(I.GetAttribute(lp(), "Ski_Discipline"), "snowboard", "attribut lu par la glisse")
	H.eq(runtime().getDiscipline(), "snowboard", "glisse en cours")
	H.eq(I.GetAttribute(ctx:character(pl), "GlisseDiscipline"), "snowboard", "vu par le serveur et les autres")
	H.eq(saved("discipline"), "snowboard", "réglage enregistré")
	H.ok(ctx:findGui(pl, "Slot_boots_board", menu()) ~= nil, "filtres de la nouvelle discipline")
	B.close(ctx, pl)
end)

H.test("discipline : bouton du HUD ; en l'air, le changement attend la réception ; deuxième appui = annulation", function()
	tap(find("SkipAll", I.FindFirstChild(ctx:gui(pl), "SkiTutorial"))) -- la carte du tutoriel (qui propose déjà la discipline) couvre la colonne
	ctx:run(0.5)
	tap(find("Discipline", hud()))
	ctx:run(0.5)
	H.eq(runtime().getDiscipline(), "ski", "au sol : immédiat")
	-- saut, puis appui en l'air
	ctx:run(1)
	local x, y = B.J.center(find("Saut", hud()))
	local finger = E.Input.touchBegin(pl.peer, x, y)
	ctx:run(0.5)
	E.Input.touchEnd(pl.peer, finger)
	local up = ctx:waitFor(function()
		local s = runtime().getState()
		return s ~= nil and not s.grounded
	end, 2)
	H.ok(up, "le joueur a décollé")
	tap(find("Discipline", hud()))
	H.eq(runtime().getDiscipline(), "ski", "en l'air : pas encore")
	H.eq(I.GetAttribute(lp(), "Ski_Discipline"), "snowboard", "choix retenu")
	H.eq(P(find("Discipline", hud())).Text, Locale.get("ui.discipline.ski.btn", "fr"), "le bouton montre déjà le choix")
	ctx:waitFor(function()
		return runtime().getState().grounded
	end, 5)
	ctx:run(0.3)
	H.eq(runtime().getDiscipline(), "snowboard", "à la réception")
	H.eq(I.GetAttribute(lp(), "Ski_Discipline"), "snowboard", "rien n'a réécrit le choix")
end)

H.test("discipline : à terre après une chute, le choix attend que le joueur soit relevé", function()
	local s = runtime().getState()
	s.crashed = true
	s.crashTimer = 1
	local UIC = B.controller(ctx, pl)
	ctx:onClient(pl, function()
		UIC.Hud.setDiscipline("ski")
	end)
	if runtime().getState().crashed then
		H.eq(runtime().getDiscipline(), "snowboard", "à terre : pas encore")
	end
	ctx:waitFor(function()
		return runtime().getState() ~= nil and not runtime().getState().crashed and runtime().getDiscipline() == "ski"
	end, 8)
	H.eq(runtime().getDiscipline(), "ski", "une fois relevé")
end)

H.test("discipline : pendant une course (départ verrouillé puis libéré), le choix s'applique sans rien casser", function()
	I.SetAttribute(lp(), "RaceLocked", true)
	ctx:run(0.3)
	local UIC = B.controller(ctx, pl)
	ctx:onClient(pl, function()
		UIC.Hud.setDiscipline("snowboard")
	end)
	ctx:run(0.3)
	I.SetAttribute(lp(), "RaceLocked", nil)
	ctx:run(1)
	H.eq(runtime().getDiscipline(), "snowboard")
	H.eq(I.GetAttribute(lp(), "Ski_Riding"), true, "toujours en glisse")
end)

H.test("discipline : « Par défaut » ne la touche pas", function()
	B.open(ctx, pl, "settings")
	ctx:click(find("Plus", rawget(find("SliderHit_volume_sfx"), "_par")))
	ctx:run(1)
	H.ok(math.abs(saved("volume_sfx") - 0.85) < 1e-6, "réglage modifié")
	ctx:click(find("Defaults"))
	ctx:run(0.2)
	ctx:click(find("Defaults"))
	ctx:run(1.5)
	H.ok(math.abs(saved("volume_sfx") - 0.8) < 1e-6, "réglages remis")
	H.eq(saved("discipline"), "snowboard", "discipline conservée")
	H.eq(I.GetAttribute(lp(), "Ski_Discipline"), "snowboard")
end)

H.test("volumes : ni musique, ni voix, ni annonceur à l'écran ; leur valeur déjà enregistrée reste acceptée", function()
	for _, key in { "volume_music", "volume_voice", "volume_announcer" } do
		H.eq(ctx:findGui(pl, "SliderHit_" .. key, menu()), nil, key .. " sans son : pas de curseur")
	end
	H.ok(ctx:findGui(pl, "SliderHit_volume_ambience", menu()) ~= nil, "ambiance présente")
	ctx:fire(pl, "SetSetting", "volume_music", 0.3)
	ctx:run(0.5)
	H.ok(math.abs(saved("volume_music") - 0.3) < 1e-6, "ancien client accepté")
end)

H.test("sons de bataille et de compétition : dans le groupe Effects, même créé après le premier son", function()
	local bank = ctx:cmod(pl, "PlayerScripts", "Battle", "SoundBank")
	local group = I.FindFirstChild(pl.peer:service("SoundService"), "Effects")
	local entry = { catalog = { essai = { id = 1, vol = 0.5 } } }
	ctx:onClient(pl, function()
		local b = bank.new(pl.peer:service("SoundService"))
		b.catalog = entry.catalog
		P(group).Name = "PasEncore"
		b:play("essai")
		entry.before = b.instances.essai.SoundGroup
		P(group).Name = "Effects"
		b:play("essai")
		entry.after = b.instances.essai.SoundGroup
	end)
	H.eq(entry.before, nil)
	H.eq(entry.after, group, "curseur « Effets » appliqué")
end)

local function dragOn(key: string, path)
	local hit = find("SliderHit_" .. key)
	local x, y = B.J.center(hit)
	local finger = E.Input.touchBegin(pl.peer, x, y)
	local mids = {}
	for _, d in path do
		E.Input.touchMove(pl.peer, finger, x + d[1], y + d[2])
		ctx:run(0.05)
		table.insert(mids, B.controller(ctx, pl).getSetting(key))
	end
	return function()
		E.Input.touchEnd(pl.peer, finger)
		ctx:run(0.05)
	end, mids
end

H.test("curseur au doigt : faire défiler ne règle rien ; glisser à l'horizontale règle ; appui simple règle", function()
	local UIC = B.controller(ctx, pl)
	local before = UIC.getSetting("volume_sfx")
	local release = dragOn("volume_sfx", { { 2, 6 }, { 30, 40 }, { 40, 60 } })
	release()
	H.eq(UIC.getSetting("volume_sfx"), before, "geste vertical : valeur intacte")
	release = dragOn("volume_sfx", { { -4, 1 } })
	H.eq(UIC.getSetting("volume_sfx"), before, "moins de 8 px : rien encore")
	release()
	local tapped = UIC.getSetting("volume_sfx")
	H.ok(tapped ~= before, "appui simple : valeur posée au relâchement")
	release = dragOn("volume_sfx", { { -12, 1 }, { -40, 30 } })
	H.ok(UIC.getSetting("volume_sfx") < tapped, "réglage horizontal suivi en direct")
	H.eq(P(find("SettingsScroll")).ScrollingEnabled, false, "la page ne défile pas sous le doigt")
	release()
	H.eq(P(find("SettingsScroll")).ScrollingEnabled, true)
end)

H.test("taille du texte : effet réel au téléphone, appliquée au relâchement, page au même endroit", function()
	local UIC = B.controller(ctx, pl)
	local scroll = find("SettingsScroll")
	local row = rawget(find("SliderHit_text_scale"), "_par")
	row = rawget(row, "_par")
	-- la ligne « Taille du texte » en haut de la page
	P(scroll).CanvasPosition = pl.peer.globals.Vector2.new(0, B.rect(row).y - B.rect(scroll).y)
	ctx:run(0.1)
	local name = find("Name", row)
	local font0 = I.FindFirstChildOfClass(name, "UITextSizeConstraint").MaxTextSize
	local offset0 = B.rect(row).y - B.rect(scroll).y
	local release, mids = dragOn("text_scale", { { 20, 0 }, { 200, 0 } })
	H.eq(mids[2], 1, "doigt posé : pas encore appliqué")
	ctx:run(1)
	H.eq(find("SettingsScroll"), scroll, "l'écran n'est pas reconstruit sous le doigt")
	release()
	ctx:run(1.5)
	H.ok(math.abs(UIC.getSetting("text_scale") - 1.3) < 1e-6, "appliqué au relâchement")
	local scroll2 = find("SettingsScroll")
	H.ok(scroll2 ~= scroll, "interface reconstruite")
	local row2 = rawget(rawget(find("SliderHit_text_scale"), "_par"), "_par")
	local font1 = I.FindFirstChildOfClass(find("Name", row2), "UITextSizeConstraint").MaxTextSize
	H.ok(font1 >= font0 * 1.15, ("textes plus grands : %.1f → %.1f px"):format(font0, font1))
	local offset1 = B.rect(row2).y - B.rect(scroll2).y
	H.ok(math.abs(offset1 - offset0) <= 2, ("même endroit de la page : %.0f → %.0f px"):format(offset0, offset1))
	ctx:click(find("Defaults"))
	ctx:run(0.1)
	ctx:click(find("Defaults"))
	ctx:run(1.5)
end)

H.test("carte : délai visible en secondes, conservé d'une ouverture à l'autre", function()
	B.open(ctx, pl, "map")
	ctx:click(find("Run_verte_prairie"))
	ctx:run(0.2)
	local go = find("GoToStart")
	local label = function()
		return P(find("Label", find("GoToStart"))).Text
	end
	H.eq(label(), Locale.get("ui.map.gostart.btn", "fr"))
	tap(go)
	H.ok(string.find(label(), "%d s$") ~= nil, "secondes restantes : " .. label())
	local first = tonumber(string.match(label(), "(%d+) s$"))
	ctx:run(2)
	B.close(ctx, pl)
	B.open(ctx, pl, "map")
	ctx:click(find("Run_verte_prairie"))
	ctx:run(0.1)
	local second = tonumber(string.match(label(), "(%d+) s$") or "")
	H.ok(second ~= nil and second < first and second >= 1, "carte rouverte : le bouton dit encore combien attendre : " .. label())
	H.eq(P(find("GoToStart")).Active, false, "grisé")
	ctx:run(second + 0.5)
	H.eq(label(), Locale.get("ui.map.gostart.btn", "fr"), "de nouveau disponible")
	H.eq(P(find("GoToStart")).Active, true)
end)

local function colorOf(slot: string): string?
	local picked = nil
	E.forDescendants(find("ColorSlot_" .. slot), function(d)
		if P(d).Name == "Check" then
			picked = string.match(P(rawget(d, "_par")).Name, "_([^_]+)$")
		end
	end)
	return picked
end
local function serverColor(slot: string): string?
	return ((Shop.profile(ctx, pl, "progression") or {}).colors or {})[slot]
end

H.test("couleurs : clics rapprochés, le dernier choix est montré tout de suite et envoyé au créneau suivant", function()
	B.open(ctx, pl, "shop")
	ctx:click(find("Tab_outfits"))
	ctx:waitFor(function()
		return ctx:findGui(pl, "Sw_jacket_c1", menu()) ~= nil
	end, 6)
	ctx:click(find("Sw_jacket_c1"))
	ctx:run(0.2)
	ctx:click(find("Sw_jacket_c2"))
	ctx:run(0.1)
	ctx:click(find("Sw_jacket_c3"))
	ctx:click(find("Sw_helmet_c4"))
	ctx:run(0.1)
	H.eq(colorOf("jacket"), "c3", "dernier clic visible aussitôt")
	ctx:run(4)
	H.eq(serverColor("jacket"), "c3", "dernier choix enregistré")
	H.eq(serverColor("helmet"), "c4", "autre emplacement pas perdu")
	H.eq(colorOf("jacket"), "c3")
	H.eq(colorOf("helmet"), "c4")
end)

H.test("couleurs : « Appliquer » une tenue affiche les couleurs que cette tenue restaure", function()
	ctx:click(find("Save_1")) -- tenue 1 : veste c3, casque c4
	ctx:run(1)
	ctx:click(find("Sw_jacket_c5"))
	ctx:run(2)
	H.eq(colorOf("jacket"), "c5")
	ctx:click(find("Apply_1"))
	ctx:run(1.5)
	H.eq(serverColor("jacket"), "c3", "couleurs de la tenue restaurées par le serveur")
	H.eq(colorOf("jacket"), "c3", "et affichées")
end)

H.test("produits : vente bloquée par le serveur = « indisponible », jamais « Acheter »", function()
	ctx:click(find("Tab_premium"))
	ctx:run(2)
	local function text(key: string): string
		return P(find("Label", find("Buy_" .. key))).Text
	end
	H.eq(text("season_pass_premium"), Locale.get("shop.robux.unavailable", "fr"))
	H.eq(P(find("Buy_season_pass_premium")).Active, false, "inerte")
	H.eq(text("starter"), Locale.get("shop.robux.buy", "fr"), "produit en vente inchangé")
	H.eq(text("station_vip"), Locale.get("shop.robux.owned", "fr"), "passe possédé inchangé")
end)

H.test("historique : un passe acheté hors du jeu y figure, une seule fois", function()
	local id = "gp:" .. Products.GamePasses.station_vip.id
	local function entry()
		return (Shop.profile(ctx, pl, "receipts") or {})[id]
	end
	local rec = entry()
	H.ok(rec ~= nil and rec.key == "station_vip" and rec.estimated == true, "entrée enregistrée à l'arrivée")
	local at = rec.at
	ctx:run(5)
	local GamePasses = ctx:smod("ServerScriptService", "Boutique", "GamePassService")
	ctx:onServer(function()
		GamePasses.syncItems(pl.sp)
		GamePasses.syncItems(pl.sp)
	end)
	H.eq(entry().at, at, "idempotent : date d'origine gardée")
	local n = 0
	for _ in Shop.profile(ctx, pl, "receipts") do
		n += 1
	end
	H.eq(n, 1, "un seul passe possédé, une seule ligne")
	B.close(ctx, pl)
end)

H.test("remontées : invite retraduite au changement de langue, même si elle arrive après son socle ; bandeau sans chevauchement", function()
	local g = ctx.server.globals
	local pad = g.Instance.new("Part")
	pad.Anchored = true
	pad.CFrame = g.CFrame.new(3210, 24, 3650)
	pad.Parent = ctx.server.services.Workspace
	ctx.server:service("CollectionService"):AddTag(pad, "LiftBoard")
	ctx:run(1)
	local prompt = g.Instance.new("ProximityPrompt")
	prompt.Parent = pad
	ctx:run(1)
	local seen = pl.client.map[prompt]
	H.ok(seen ~= nil, "invite répliquée")
	H.eq(P(seen).ActionText, Locale.get("lift.board", "fr"), "traduite à son arrivée")
	for _, lang in { "de", "en", "es", "pt", "it", "fr" } do
		local UIC = B.controller(ctx, pl)
		B.open(ctx, pl, "settings")
		ctx:click(find("Lang_" .. lang))
		ctx:run(0.5)
		B.close(ctx, pl)
		H.eq(P(seen).ActionText, Locale.get("lift.board", lang), "invite en " .. lang)
		H.eq(UIC.language(), lang)
		I.SetAttribute(lp(), "LiftBoardAt", ctx.server.services.Workspace:GetServerTimeNow() + 12)
		ctx:run(0.1)
		local gui = I.FindFirstChild(ctx:gui(pl), "LiftHud")
		local label, cancel = I.FindFirstChildOfClass(rawget(gui, "_ch")[1], "TextLabel"), I.FindFirstChildOfClass(rawget(gui, "_ch")[1], "TextButton")
		H.ok(P(gui).Enabled, "bandeau affiché")
		local rl, rc = B.rect(label), B.rect(cancel)
		H.ok(not B.overlap(rl, rc), lang .. " : phrase et bouton disjoints")
		H.ok(rc.h >= 44 and rc.w >= 44, "« Annuler » ≥ 44 px")
		if P(label).TextScaled then
			H.ok(B.fitSize(P(label).Text, rl.w, rl.h, 14, 18) ~= nil, lang .. " tient : " .. P(label).Text)
		else
			H.ok(B.textWidth(P(label).Text, P(label).TextSize) <= rl.w, lang .. " tient : " .. P(label).Text)
		end
		I.SetAttribute(lp(), "LiftBoardAt", nil)
	end
end)

H.test("discipline : retrouvée à la prochaine connexion", function()
	ctx:run(1)
	H.eq(saved("discipline"), "snowboard")
	ctx:leave(pl)
	ctx:run(8)
	pl = B.phone(ctx, USER, B.PHONES[1])
	H.ok(B.ready(ctx, pl), "retour en jeu")
	ctx:run(3)
	H.eq(I.GetAttribute(lp(), "Ski_Discipline"), "snowboard", "réappliquée")
	H.eq(runtime().getDiscipline(), "snowboard", "glisse en snowboard dès l'arrivée")
end)

H.test("aucune erreur de script", function()
	H.eq(#ctx.w.errors, 0, ctx.w.errors[1] and ctx.w.errors[1].msg)
end)

H.finish("ui_tactile_actions")
