--!nocheck
-- Premiers pas, vraie interface (émulateur sans monde, tests/lib/ui_emu) : bouton « Essayer La Prairie » accepté et refusé, ligne d'objectif
-- (place, masquages, réglage, textes dans les 6 langues, téléphone debout et couché), récapitulatif « piste répétée », premier achat en
-- boutique jusqu'à « Équipé », indice et aide du snowpark. EMU_ROOT : rejouer sur une autre révision (preuve qu'ils y échouent).
local H = require("./lib/harness")
local B = require("./lib/ui_emu")
local Shop = require("../tools/emu/lib/boutique")
local Items = require("../src/ReplicatedStorage/Config/Items")
local I, P, E, J = B.I, B.P, B.E, B.J

local ctx = B.boot({ studio = false })
B.floor(ctx)

local STEP_COMPETE = 10
local function profile(userId: number, progression, coins: number?, xp: number?)
	Shop.seed(ctx, userId, { wallet = { coins = coins or 0, xp = xp or 0 }, progression = progression })
end
local DONE = { tutorial = { status = "done", index = 12 }, firstDescents = 5 }
local function with(extra)
	local out = table.clone(DONE)
	for k, v in extra do
		out[k] = v
	end
	return out
end
local DESKTOP = { name = "1280x720", viewport = B.Kit.Vector2 and B.Kit.Vector2.new(1280, 720) or require("@lune/roblox").Vector2.new(1280, 720) }
local only: any
local function join(userId: number, phone, progression, coins: number?, xp: number?)
	profile(userId, progression, coins, xp)
	local pl = if phone == DESKTOP then ctx:join(userId, "PC" .. userId, { viewport = DESKTOP.viewport }) else B.phone(ctx, userId, phone)
	assert(B.ready(ctx, pl), "interface non construite : " .. phone.name)
	ctx:run(8) -- récompense du jour lue, messages d'arrivée passés
	return only(pl)
end
-- Un test = un joueur : celui du test précédent quitte le serveur (vrai départ, et la suite reste rapide).
local current = nil
only = function(pl)
	current = pl
	return pl
end
local function test(name: string, fn)
	H.test(name, fn)
	if current then
		ctx:leave(current)
		ctx:run(0.5)
		current = nil
	end
end
local function gui(pl, name: string)
	return I.FindFirstChild(ctx:gui(pl), name)
end
local function find(pl, name: string, under: string)
	local g = gui(pl, under)
	return g and ctx:findGui(pl, name, g)
end
local function shown(inst): boolean
	return inst ~= nil and E.Layout.shown(inst)
end
local function goalText(pl): string?
	local line = find(pl, "Goal", "SkiGoal")
	return if shown(line) then P(ctx:findGui(pl, "Text", line)).Text else nil
end
local function claimDaily(pl)
	-- la récompense du jour prend la place de l'objectif : réclamée par la vraie remote, pastille retirée comme le fait l'écran Missions
	B.open(ctx, pl, "missions")
	ctx:run(1)
	local btn = find(pl, "StreakClaim", "SkiMenu")
	assert(btn, "récompense du jour introuvable")
	ctx:click(btn)
	ctx:run(2)
	B.close(ctx, pl)
end
local function noOverlap(pl, tag: string, inst)
	local r = B.rect(inst)
	local others = 0
	for _, root in { "SkiHud", "GlisseHud", "SkiMenu", "SkiToasts", "SkiHints", "SkiTutorial", "SkiEmotes" } do
		local g = gui(pl, root)
		if g then
			E.forDescendants(g, function(d)
				if (E.isA(d, "TextLabel") or E.isA(d, "GuiButton") or E.isA(d, "ImageLabel")) and E.Layout.shown(d) and P(d).Name ~= "Shadow" then
					local text = if E.isA(d, "TextLabel") then P(d).Text else "x"
					local clear = E.isA(d, "TextLabel") and (P(d).TextTransparency or 0) >= 1
					local o = B.rect(d)
					if text ~= "" and not clear and o.w > 0 and o.h > 0 then
						others += 1
						H.ok(not B.overlap(r, o), ("%s : %s recouvre %s %s"):format(tag, B.text(r), E.fullName(d), B.text(o)))
					end
				end
			end)
		end
	end
	H.ok(others > 5, tag .. " : aucun élément voisin mesuré")
end

----------------------------------------------------------------------------------------------------
local compete = { tutorial = { status = "active", index = STEP_COMPETE }, firstDescents = 1 }
test("étape 10 : « Essayer La Prairie » lance le contre-la-montre, la carte s'efface pendant la course puis passe à la suite", function()
	local pl = join(2801, DESKTOP, compete)
	local try = find(pl, "Try", "SkiTutorial")
	H.ok(shown(try), "bouton affiché")
	H.eq(P(ctx:findGui(pl, "Label", try)).Text, "Essayer La Prairie")
	H.ok(shown(find(pl, "Next", "SkiTutorial")) and shown(find(pl, "SkipAll", "SkiTutorial")), "Suivant et Passer toujours là")
	local states = ctx:listen(pl, "RaceState")
	H.ok(J.press(ctx, pl, try))
	ctx:run(1)
	H.ok(#states > 0, "course acceptée par le serveur")
	H.eq(states[1].args[1].trackId, "verte_prairie")
	H.eq(states[1].args[1].mode, "time_trial")
	H.ok(not shown(find(pl, "Card", "SkiTutorial")), "carte masquée en course")
	ctx:fire(pl, "RaceLeave")
	ctx:run(1.5)
	H.ok(shown(find(pl, "Card", "SkiTutorial")), "carte revenue")
	H.ok(string.find(P(find(pl, "Progress", "SkiTutorial")).Text, "11/12"), P(find(pl, "Progress", "SkiTutorial")).Text)
end)

test("étape 10 : course refusée par le serveur : message, carte toujours là, « Suivant » passe, le bouton revient", function()
	local pl = join(2802, DESKTOP, compete)
	local notes = ctx:listen(pl, "Notify")
	ctx:fire(pl, "RaceJoin", "piste_inconnue", "time_trial") -- le serveur impose un délai entre deux demandes : la suivante est refusée
	H.ok(J.press(ctx, pl, find(pl, "Try", "SkiTutorial")))
	ctx:run(1)
	local last = notes[#notes] and notes[#notes].args[1]
	H.ok(#notes >= 2 and string.find(last, "race.error.", 1, true), "refus notifié : " .. tostring(last))
	H.ok(shown(find(pl, "Card", "SkiTutorial")), "carte toujours là")
	H.eq(P(find(pl, "Try", "SkiTutorial")).Active, false, "bouton gelé après l'envoi")
	ctx:run(2.5)
	H.eq(P(find(pl, "Try", "SkiTutorial")).Active, true, "bouton revenu")
	H.ok(J.press(ctx, pl, find(pl, "Next", "SkiTutorial")))
	ctx:run(0.5)
	H.ok(string.find(P(find(pl, "Progress", "SkiTutorial")).Text, "11/12"))
end)

local PHONES = { B.PHONES[1], B.PHONES[2], B.PORTRAIT }
local function textScale(pl, lang: string, scale: number)
	B.open(ctx, pl, "settings")
	ctx:click(find(pl, "Lang_" .. lang, "SkiMenu"))
	ctx:run(0.5)
	local row = rawget(find(pl, "SliderHit_text_scale", "SkiMenu"), "_par")
	for _ = 1, math.floor((scale - 1) / 0.05 + 0.5) do
		ctx:click(ctx:findGui(pl, "Plus", row))
	end
	ctx:run(1.5)
	B.close(ctx, pl)
	ctx:run(1)
end
for i, case in { { PHONES[1], "fr", 1 }, { PHONES[2], "de", 1.3 }, { PHONES[3], "fr", 1 }, { PHONES[3], "de", 1.3 } } do
	local phone, lang, scale = case[1], case[2], case[3]
	test(("%s %s ×%.1f"):format(phone.name, lang, scale) .. " : étape 10, trois boutons entiers ≥ 44 px, textes entiers, aucune commande recouverte", function()
		local pl = join(2810 + i, phone, compete)
		textScale(pl, lang, scale)
		local card = find(pl, "Card", "SkiTutorial")
		for _, name in { "Try", "Next", "SkipAll" } do
			local b = find(pl, name, "SkiTutorial")
			local r, v = B.rect(b), B.visible(b)
			H.ok(r.w >= 44 and r.h >= 44 and math.abs(r.h - v.h) < 1 and math.abs(r.w - v.w) < 1, name .. " " .. B.text(r) .. " visible " .. B.text(v))
		end
		H.eq(table.concat(B.clippedTexts(gui(pl, "SkiTutorial")), " ; "), "", "textes coupés")
		for _, name in { "Discipline", "Saut", "Figure", "Grab", "Recommencer", "Chausser" } do
			local b = find(pl, name, "GlisseHud")
			if shown(b) then
				H.ok(not B.overlap(B.rect(card), B.rect(b)), name .. " " .. B.text(B.rect(b)) .. " recouvert par " .. B.text(B.rect(card)))
			end
		end
		H.ok(J.press(ctx, pl, find(pl, "Try", "SkiTutorial")), "reçoit le doigt")
	end)
end

----------------------------------------------------------------------------------------------------
test("objectif : récompense du jour, puis piste, puis équipement ; masqué menu ouvert et en course ; réglage", function()
	local pl = join(2820, DESKTOP, with({ bests = { ["descent:verte_petitpas"] = 12 } }), 5000, 260)
	H.eq(goalText(pl), "Récompense à récupérer : Missions")
	claimDaily(pl)
	H.eq(goalText(pl), "À essayer : La Prairie (menu, Jouer)")
	noOverlap(pl, "PC", find(pl, "Goal", "SkiGoal"))
	B.open(ctx, pl, "profile")
	H.eq(goalText(pl), nil, "menu ouvert")
	B.close(ctx, pl)
	H.ok(goalText(pl) ~= nil, "revenu à la fermeture")
	ctx:fire(pl, "RaceJoin", "verte_prairie", "time_trial")
	ctx:run(1)
	H.eq(goalText(pl), nil, "en course")
	ctx:fire(pl, "RaceLeave")
	ctx:run(1)
	ctx:run(11) -- indice « course » (7 s) puis retour de la ligne
	-- La Prairie faite (résultat du serveur) : l'argent peut servir
	ctx:onServer(function()
		local Router = ctx:smod("ServerScriptService", "RemoteRouter")
		Router.fire("DescentResult", pl.sp, { kind = "descent", rewarded = false, counted = true, trackId = "verte_prairie", discoveries = {}, cooldownSec = 0 })
	end)
	ctx:run(1)
	local text = goalText(pl)
	H.ok(text ~= nil and string.find(text, "À ta portée en boutique : ", 1, true) == 1, tostring(text))
	B.open(ctx, pl, "settings")
	local toggle = nil
	E.forDescendants(gui(pl, "SkiMenu"), function(d)
		if P(d).Name == "Name" and P(d).Text == "Ligne d'objectif" then
			toggle = ctx:findGui(pl, "Toggle", rawget(d, "_par"))
		end
	end)
	H.ok(toggle ~= nil, "réglage « Ligne d'objectif » présent")
	ctx:click(toggle)
	ctx:run(1.5)
	B.close(ctx, pl)
	H.eq(goalText(pl), nil, "désactivée dans Paramètres")
	local _, saved = ctx:onServer(function()
		return ctx:smod("ServerScriptService", "PlayerData").get(pl.sp, "settings").goal_line
	end)
	H.eq(saved, false, "réglage sauvegardé par le serveur")
end)

test("objectif : absent pendant le tutoriel et tant que le repère du débutant est affiché", function()
	local tuto = join(2821, DESKTOP, compete)
	H.ok(shown(find(tuto, "Card", "SkiTutorial")))
	H.eq(goalText(tuto), nil)
	ctx:leave(tuto)
	local fresh = join(2822, DESKTOP, { tutorial = { status = "skipped", index = 1 } })
	H.ok(shown(find(fresh, "Compass", "SkiHud")), "repère affiché")
	H.eq(goalText(fresh), nil)
end)

-- Tous les objectifs possibles, dans les 6 langues, dans la boîte réellement affichée.
local function longestTexts(pl): { { string } }
	local out = {}
	local Locale = ctx:cmod(pl, "ReplicatedStorage", "Config", "Locale")
	local Tracks = ctx:cmod(pl, "ReplicatedStorage", "Config", "Tracks")
	local Lifts = ctx:cmod(pl, "ReplicatedStorage", "Config", "Lifts")
	local ShopModel = ctx:cmod(pl, "ReplicatedStorage", "Shared", "UI", "ShopModel")
	for _, lang in Locale.Languages do
		local function t(key: string): string
			return Locale.Strings[key][lang]
		end
		local function add(key: string, name: string)
			table.insert(out, { lang, (string.gsub(string.gsub(t(key), "{name}", (string.gsub(name, "%%", "%%%%"))), "{n}", "12 345")) })
		end
		add("ui.goal.claim.label", "")
		for _, track in Tracks.list(false) do
			add("ui.goal.track.hint", t(track.nameKey))
			add("ui.goal.next.label", t(track.nameKey))
		end
		for _, lift in Lifts.list(false) do
			add("ui.goal.next.label", t(lift.nameKey))
		end
		for _, item in Items.List do
			if item.source == "shop" then
				add("ui.goal.item.hint", ShopModel.displayName(item, t))
			end
		end
	end
	return out
end

for i, case in { { B.PHONES[1], 1 }, { B.PHONES[2], 1.3 }, { B.PORTRAIT, 1 }, { B.PORTRAIT, 1.3 } } do
	local phone, scale = case[1], case[2]
	test(("%s ×%.1f : ligne d'objectif visible, rien de recouvert, textes entiers en 6 langues"):format(phone.name, scale), function()
		local pl = join(2830 + i, phone, with({ bests = { ["descent:verte_petitpas"] = 12 } }), 0, 260)
		if scale > 1 then
			textScale(pl, "fr", scale)
		end
		local line = find(pl, "Goal", "SkiGoal")
		H.ok(shown(line), "affichée")
		local r, v = B.rect(line), B.visible(line)
		H.ok(math.abs(r.w - v.w) < 1 and math.abs(r.h - v.h) < 1, "entière à l'écran " .. B.text(r))
		noOverlap(pl, phone.name, line)
		local label = ctx:findGui(pl, "Text", line)
		local box, limit = B.rect(label), I.FindFirstChildOfClass(label, "UITextSizeConstraint")
		local bad = {}
		for _, entry in longestTexts(pl) do
			if not B.fitSize(entry[2], box.w, box.h, limit.MinTextSize, limit.MaxTextSize) then
				table.insert(bad, entry[1] .. " « " .. entry[2] .. " »")
			end
		end
		H.eq(#bad, 0, ("%d textes trop longs dans %s : %s"):format(#bad, B.text(box), table.concat(bad, " | ", 1, math.min(3, #bad))))
	end)
end

----------------------------------------------------------------------------------------------------
test("récapitulatif « piste répétée » : nomme une piste ouverte jamais faite", function()
	local pl = join(2840, DESKTOP, with({ bests = { ["descent:verte_petitpas"] = 12 } }), 0, 260)
	ctx:onServer(function()
		local Router = ctx:smod("ServerScriptService", "RemoteRouter")
		Router.fire("DescentResult", pl.sp, {
			kind = "descent",
			rewarded = true,
			counted = true,
			coins = 21,
			xp = 13,
			trackId = "verte_petitpas",
			discoveries = {},
			cooldownSec = 0,
			recap = { distance = 265, durationSec = 11, avgSpeed = 24, maxSpeed = 40, tricks = 0, repeatMultiplier = 0.6 },
			progress = { level = 5, levelBefore = 5, xpIntoLevel = 40, xpIntoLevelBefore = 27, xpToNext = 100 },
		})
	end)
	ctx:run(1)
	local recap = gui(pl, "SkiRecap")
	local text = nil
	E.forDescendants(recap, function(d)
		if E.isA(d, "TextLabel") and string.find(P(d).Text, "Piste répétée", 1, true) then
			text = P(d).Text
		end
	end)
	H.eq(text, "Piste répétée : gains réduits. Essaie La Prairie !")
	H.eq(table.concat(B.clippedTexts(recap), " ; "), "")
	H.eq(goalText(pl), nil, "ligne d'objectif masquée sous le récapitulatif")
	ctx:run(7)
	H.ok(goalText(pl) ~= nil, "revenue ensuite")
end)

----------------------------------------------------------------------------------------------------
for _, order in { "course puis descente", "descente puis course" } do
	test("fin de course, " .. order .. " : une seule carte, jamais le récapitulatif par-dessus", function()
		local pl = join(if order == "course puis descente" then 2850 else 2851, DESKTOP, with({}), 0, 260)
		local Router
		ctx:onServer(function()
			Router = ctx:smod("ServerScriptService", "RemoteRouter")
			for _, phase in { "lobby", "running" } do
				Router.fire("RaceState", pl.sp, { raceId = "r_test", phase = phase, trackId = "verte_prairie", mode = "time_trial", startAt = 0, runners = 1 })
			end
		end)
		ctx:run(1)
		local function descent()
			Router.fire("DescentResult", pl.sp, {
				kind = "descent",
				rewarded = true,
				counted = true,
				coins = 40,
				xp = 20,
				trackId = "verte_prairie",
				discoveries = {},
				cooldownSec = 0,
				recap = { distance = 1100, durationSec = 22, avgSpeed = 40, maxSpeed = 60, tricks = 0, repeatMultiplier = 1 },
				progress = { level = 5, levelBefore = 5, xpIntoLevel = 40, xpIntoLevelBefore = 27, xpToNext = 100 },
			})
		end
		local function race()
			Router.fire("RaceResult", pl.sp, { raceId = "r_test", trackId = "verte_prairie", mode = "time_trial", status = "finished", rank = 1, runners = 1, time = 22.4 })
		end
		ctx:onServer(if order == "course puis descente" then race else descent)
		ctx:run(1)
		ctx:onServer(if order == "course puis descente" then descent else race)
		ctx:run(1)
		H.ok(not shown(find(pl, "Recap", "SkiRecap")), "récapitulatif affiché avec la carte de résultat")
	end)
end

----------------------------------------------------------------------------------------------------
for i, phone in { DESKTOP, B.PHONES[1], B.PORTRAIT } do
	test(phone.name .. " : premier achat : objets à portée d'abord, puis « Équiper », puis « Équipé » ; rien d'automatique", function()
		local pl = join(2850 + i, phone, DONE, 573)
		B.open(ctx, pl, "shop")
		ctx:click(find(pl, "Tab_items", "SkiMenu"))
		ctx:run(0.6)
		local menu = gui(pl, "SkiMenu")
		-- première carte de la liste
		local first, best = nil, math.huge
		for _, card in rawget(ctx:findGui(pl, "Items", menu), "_ch") do
			if string.sub(P(card).Name, 1, 5) == "Item_" and P(card).LayoutOrder < best then
				first, best = card, P(card).LayoutOrder
			end
		end
		local id = string.sub(P(first).Name, 6)
		local slot = Items.byId(id).slot
		local buy = ctx:findGui(pl, "Buy_" .. id, menu)
		H.ok(buy ~= nil, "premier objet achetable tout de suite : " .. id)
		local function equipped()
			local _, eq = ctx:onServer(function()
				return ctx:smod("ServerScriptService", "PlayerData").get(pl.sp, "equipped")
			end)
			return eq[Items.Slots[slot].keys[1]]
		end
		local before = equipped()
		local y = B.rect(first).y
		H.ok(J.press(ctx, pl, buy))
		ctx:run(2)
		H.eq(equipped(), before, "l'achat n'équipe pas tout seul")
		local equip = ctx:findGui(pl, "Equip_" .. id, menu)
		H.ok(shown(equip), "le bouton devient « Équiper »")
		H.eq(P(ctx:findGui(pl, "Label", equip)).Text, "Équiper")
		H.ok(math.abs(B.rect(ctx:findGui(pl, "Item_" .. id, menu)).y - y) < 1, "la carte n'a pas bougé")
		H.ok(J.press(ctx, pl, equip))
		ctx:run(2)
		H.eq(equipped(), id, "équipé par le serveur")
		local worn = ctx:findGui(pl, "Owned_" .. id, menu)
		H.eq(P(ctx:findGui(pl, "Label", worn)).Text, "Équipé")
		H.eq(P(worn).Active, false)
		B.close(ctx, pl)
	end)
end

----------------------------------------------------------------------------------------------------
for i, case in { { DESKTOP, "Maj", nil }, { DESKTOP, "R1", { gamepad = true } }, { B.PHONES[1], "« Figure »", nil }, { B.PORTRAIT, "« Figure »", nil } } do
	local phone, word, extra = case[1], case[2], case[3]
	test(phone.name .. " : snowpark, indice de figures avec « " .. word .. " », aide rallumée jusqu'à 3 figures", function()
		local userId = 2860 + i
		profile(userId, DONE)
		local pl = if phone == DESKTOP then ctx:join(userId, "PC" .. userId, { viewport = DESKTOP.viewport, gamepad = extra ~= nil, keyboard = extra == nil }) else B.phone(ctx, userId, phone)
		assert(B.ready(ctx, only(pl)))
		ctx:run(6)
		local lp = pl.peer.localPlayer
		H.eq(I.GetAttribute(lp, "Ski_KeyHelp"), false, "habitué hors du park")
		local g = ctx.server.globals
		local root = I.FindFirstChild(ctx:character(pl), "HumanoidRootPart")
		local zone = g.Instance.new("Part")
		zone.Anchored, zone.CanCollide, zone.Transparency = true, false, 1
		zone.Size = require("@lune/roblox").Vector3.new(60, 60, 60)
		zone.CFrame = require("@lune/roblox").CFrame.new(P(root).CFrame.Position)
		zone.Parent = ctx.server.services.Workspace
		ctx.server.services.CollectionService:AddTag(zone, "FreestyleZone")
		ctx:run(2)
		H.eq(I.GetAttribute(lp, "Ski_KeyHelp"), true, "aide rallumée au snowpark")
		ctx:waitFor(function()
			return shown(find(pl, "Hint", "SkiHints"))
		end, 10)
		local hint = find(pl, "Hint", "SkiHints")
		zone:Destroy()
		H.ok(shown(hint), "indice affiché")
		H.ok(string.find(P(ctx:findGui(pl, "Text", hint)).Text, word, 1, true), P(ctx:findGui(pl, "Text", hint)).Text)
		-- 6 langues dans la boîte réelle
		local Locale = ctx:cmod(pl, "ReplicatedStorage", "Config", "Locale")
		local UI = ctx:cmod(pl, "ReplicatedStorage", "Config", "UI")
		local label = ctx:findGui(pl, "Text", hint)
		local box, limit = B.rect(label), I.FindFirstChildOfClass(label, "UITextSizeConstraint")
		local keys = {}
		for _, def in UI.Hints.Defs do
			table.insert(keys, def.key)
			for _, key in def.keys or {} do
				table.insert(keys, key)
			end
		end
		for _, key in keys do
			for lang, text in Locale.Strings[key] do
				H.ok(B.fitSize(text, box.w, box.h, limit.MinTextSize, limit.MaxTextSize), ("%s trop long dans %s : %s"):format(lang, B.text(box), text))
			end
		end
		local r = B.rect(hint)
		for _, name in { "OpenMenu", "Recommencer", "Chausser", "Discipline", "Saut", "Figure", "Grab" } do
			local b = ctx:findGui(pl, name, ctx:gui(pl))
			H.ok(not shown(b) or not B.overlap(r, B.rect(b)), "indice " .. B.text(r) .. " sur " .. name .. " " .. (b and B.text(B.rect(b)) or ""))
		end
		ctx:onClient(pl, function()
			local Runtime = ctx:cmod(pl, "PlayerScripts", "Glisse", "GlisseRuntime")
			for _ = 1, 3 do
				Runtime.events:fire({ type = "trick", trick = { spin = 360, flips = 0 } })
			end
		end)
		H.eq(I.GetAttribute(lp, "Ski_KeyHelp"), false, "trois figures réussies : l'aide s'éteint")
	end)
end

test("aucune erreur de script pendant le parcours", function()
	H.eq(#ctx.w.errors, 0, ctx.w.errors[1] and ctx.w.errors[1].msg)
end)

H.finish("premiers_pas_ui")
