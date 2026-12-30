-- Premiers pas, règles pures : leçons de glisse lues et réussies, aide des touches (une descente = une fois, snowpark), objectif courant,
-- piste jamais faite, boutique (« Tous » : à ta portée d'abord ; où porter un objet). L'interface réelle : tests/premiers_pas_ui.luau.
-- EMU_ROOT=<autre jeu-ski> : mêmes tests sur une autre révision (preuve qu'ils y échouent).
local process = require("@lune/process")
local H = require("./lib/harness")
local root = process.env.EMU_ROOT or ".."
if string.sub(root, 1, 1) == "/" then
	root = string.rep("../", select(2, string.gsub(process.cwd, "[^/]+", "")) + 1) .. string.sub(root, 2) -- depuis tests/
end
local function load(path: string)
	return (require)(root .. "/src/ReplicatedStorage/" .. path)
end

local UI = load("Config/UI")
local P = load("Config/Progression")
local Items = load("Config/Items")
local Prices = load("Config/Prices")
local ItemPricing = load("Shared/ItemPricing")
local AccessModel = load("Shared/UI/AccessModel")
local ShopModel = load("Shared/UI/ShopModel")
local Tutorial = load("Shared/UI/Tutorial")
local Rules = load("Modules/Glisse/GlisseClientRules")
local GlisseConfig = load("Modules/Glisse/GlisseConfig")
local Lifts = load("Config/Lifts")
local SettingsCore = require("../src/ServerScriptService/PlayerSettings/SettingsCore")
local Registry = require("../tools/lib/track_registry")
local Locale = load("Config/Locale")
Locale.merge(load("Config/LocaleUI"))
Locale.merge(load("Config/LocaleWorld"))

local tracks, byId = {}, {}
for _, t in Registry.all() do
	byId[t.id] = t
	if not t.devOnly then
		table.insert(tracks, t)
	end
end
local SERVICES = { equipment = true, competitions = true, missions = true }

----------------------------------------------------------------------------------------------------
-- Leçons : tourner, freiner, finir
local function atStep(id: string)
	local t = Tutorial.new(UI.Tutorial, SERVICES, nil)
	t:start()
	while t:step().id ~= id do
		t:advance()
	end
	return t
end
-- Joue `seconds` à 30 images par seconde ; every(t) à chaque image ; rend le temps visible de chaque étape.
local function play(t, seconds: number, every: ((any, number) -> ())?, shown: any?, visible: ((number) -> boolean)?)
	shown = shown or {}
	for i = 1, math.floor(seconds * 30) do
		local on = visible == nil or visible(i / 30)
		if on and t.status == "active" then
			local id = t:step().id
			shown[id] = (shown[id] or 0) + 1 / 30
		end
		t:tick(1 / 30, on)
		if every then
			every(t, i / 30)
		end
	end
	return shown
end

H.test("leçons : geste fait tout de suite, la carte reste au moins 2,5 s et dit que c'est réussi", function()
	local t = atStep("turn")
	local marked = false
	local shown = play(t, 6, function(me, now)
		if now < 0.2 then
			me:notify("turn")
		end
		marked = marked or (me:step().id == "turn" and me:view().done == true)
		if me:step().id == "brake" then
			me:notify("brake")
		end
	end)
	H.ok(shown.turn >= 2.49, "Tourner " .. tostring(shown.turn))
	H.ok(shown.brake >= 2.49, "Freiner " .. tostring(shown.brake))
	H.ok(shown.turn < 3 and shown.brake < 3, "pas plus long que nécessaire")
	H.eq(t:step().id, "finish_run")
	H.ok(marked, "carte marquée réussie")
end)

H.test("leçons : la descente finit avant la leçon : chaque carte est lue, aucune ne bloque, « Suivant » offert", function()
	for _, id in { "accelerate", "turn", "brake", "finish_run" } do
		local t = atStep(id)
		local shown = play(t, 0.6)
		H.ok(t:notify("finish_run"), id)
		H.ok(t:step().id == "accelerate" or t:canContinue(), "Suivant tout de suite, depuis " .. id)
		play(t, 9, nil, shown)
		H.eq(t:step().id, "jump", "depuis " .. id)
		for _, lesson in { "turn", "brake", "finish_run" } do
			if shown[lesson] then
				H.ok(shown[lesson] >= 2.49, ("%s depuis %s : %.2f s"):format(lesson, id, shown[lesson]))
			end
		end
		H.ok(shown.finish_run ~= nil, "« Finir » affichée, depuis " .. id)
	end
end)

H.test("leçons : carte masquée (récapitulatif, menu, course) : le temps de lecture attend", function()
	local t = atStep("finish_run")
	t:tick(1 / 30, true)
	t:notify("finish_run")
	play(t, 6, nil, nil, function()
		return false
	end)
	H.eq(t:step().id, "finish_run", "toujours là après 6 s sous le récapitulatif")
	local shown = play(t, 4)
	H.ok(shown.finish_run >= 2.4, tostring(shown.finish_run))
	H.eq(t:step().id, "jump")
end)

H.test("leçons : « Suivant » au clic pendant le rattrapage, sauvegarde acceptée par le serveur, quitter ne fait pas refaire la descente", function()
	local t = atStep("turn")
	local server = { status = "active", index = t.index }
	local refused = 0
	t.onChange = function(me)
		local s = me:serialize()
		local nextState = SettingsCore.advanceTutorial(server, s.status, s.index, #UI.Tutorial.Steps)
		if nextState then
			server = nextState
		else
			refused += 1
		end
	end
	t:tick(0.5, true)
	t:notify("finish_run")
	H.eq(Tutorial.new(UI.Tutorial, SERVICES, server):step().id, "jump", "reprise après la descente")
	for _ = 1, 3 do
		H.ok(t:canContinue())
		t:advance()
	end
	H.eq(t:step().id, "jump")
	H.eq(refused, 0)
	t:restart()
	H.eq(t.overtaken, nil)
end)

H.test("geste tenu environ 0,5 s en glisse ; une image de travers ne suffit plus ; touches tapotées acceptées", function()
	local st = { grounded = true, crashed = false, speed = 20 }
	local function firstAt(field: string, action: string, held: (number) -> boolean): number?
		local rules = Rules.newTutorial()
		for i = 1, 180 do
			local inp = { steer = 0, brake = 0 }
			inp[field] = if held(i) then 1 else 0
			if table.find(Rules.tutorialUpdate(rules, GlisseConfig, inp, st, 1 / 60, {}), action) then
				return i / 60
			end
		end
		return nil
	end
	for field, action in { steer = "turn", brake = "brake" } do
		local at = firstAt(field, action, function()
			return true
		end)
		H.ok(at ~= nil and at >= 0.38 and at <= 0.55, action .. " à " .. tostring(at))
		H.eq(
			firstAt(field, action, function(i)
				return i <= 18
			end),
			nil,
			action .. " : 0,3 s ne suffit pas"
		)
		H.ok(firstAt(field, action, function(i)
			return i % 20 < 15
		end) ~= nil, action .. " tapoté")
	end
end)

H.test("freiner jusqu'à l'arrêt valide la leçon (un débutant s'arrête en 0,4 s) ; à l'arrêt depuis le début, non", function()
	local function brakes(speedAt: (number) -> number): boolean
		local rules = Rules.newTutorial()
		for i = 1, 60 do
			local st = { grounded = true, crashed = false, speed = speedAt(i / 60) }
			if table.find(Rules.tutorialUpdate(rules, GlisseConfig, { steer = 0, brake = 1 }, st, 1 / 60, {}), "brake") then
				return true
			end
		end
		return false
	end
	H.ok(
		brakes(function(s)
			return math.max(0, 20 * (1 - s / 0.25))
		end),
		"arrêté en 0,25 s, frein tenu"
	)
	H.ok(not brakes(function()
		return 0
	end), "immobile")
end)

----------------------------------------------------------------------------------------------------
-- Aide des touches
local function helper(descents: number?, tricks: number?)
	local h = load("Shared/UI/HelpModel").new(UI)
	if descents then
		h:known(descents, tricks or 0)
	end
	return h
end

H.test("aide : une course puis sa descente = une descente, dans les deux ordres ; la suivante compte", function()
	local h = helper(0)
	h:raceStarted("verte_prairie")
	H.ok(h:raceFinished("verte_prairie", 100))
	H.ok(not h:descentFinished("verte_prairie", 106, 9.7), "même descente, six secondes plus tard")
	H.eq(h.descents, 1)
	H.ok(h:descentFinished("verte_prairie", 130, 17), "nouvelle descente libre")
	H.eq(h.descents, 2)
	-- à plusieurs : la descente se termine avant le classement
	h:raceStarted("verte_prairie")
	H.ok(h:descentFinished("verte_prairie", 160, 17))
	H.ok(not h:raceFinished("verte_prairie", 185))
	H.eq(h.descents, 3)
	-- autre piste juste après une course ; course quittée
	h:raceStarted("verte_prairie")
	h:raceFinished("verte_prairie", 300)
	H.ok(h:descentFinished("verte_petitpas", 303, 10))
	h:raceStarted("verte_prairie")
	h:raceAborted()
	H.ok(h:descentFinished("verte_prairie", 400, 17))
	H.eq(h.descents, 6)
end)

H.test("aide : trois premières descentes, puis au snowpark jusqu'à trois vraies figures", function()
	H.eq(helper(nil):visible(), false, "profil inconnu")
	H.eq(helper(2):visible(), true)
	local h = helper(3)
	H.eq(h:visible(), false)
	h:trick({ spin = 360, flips = 0 }) -- hors du park
	H.eq(h.tricks, 0)
	h.inPark = true
	H.eq(h:visible(), true)
	h:trick({ spin = 0, flips = 0, airTime = 1.2 }) -- simple saut : les touches de figure ne sont pas acquises
	H.eq(h.tricks, 0)
	h:trick({ spin = 180, flips = 0 })
	h:trick({ spin = 0, flips = -1 })
	H.eq(h:visible(), true)
	h:trick({ spin = 0, flips = 0, grab = "indy" })
	H.eq(h:visible(), false)
	local regular = helper(40, 10)
	regular.inPark = true
	H.eq(regular:visible(), false, "habitué : figures déjà validées par le serveur")
	local M = load("Shared/UI/HelpModel")
	H.eq(M.savedTricks({ ach = { progress = { tricks_10 = 4 } } }), 4)
	H.eq(M.savedTricks({ ach = { done = { tricks_10 = true } } }), 10)
	for _, bad in { nil, 3, { ach = "x" }, { ach = { progress = { tricks_10 = 0 / 0 } } } } do
		H.eq(M.savedTricks(bad), 0)
	end
end)

H.test("indice de figures : commandes réelles de chaque périphérique, en 6 langues", function()
	local keys = UI.Hints.Defs.freestyle.keys
	H.ok(keys ~= nil, "textes par périphérique")
	local must = { kb = { "F" }, pad = { "R1", "B" }, touch = { "Grab" } }
	for platform, words in must do
		local entry = Locale.Strings[keys[platform]]
		for _, lang in Locale.Languages do
			for _, word in words do
				H.ok(string.find(entry[lang], word, 1, true), platform .. " " .. lang .. " : " .. entry[lang])
			end
		end
	end
	for _, lang in Locale.Languages do
		local touch = Locale.Strings[keys.touch][lang]
		H.ok(string.find(touch, Locale.Strings["ui.glisse.trick.btn"][lang], 1, true), "nom du bouton tactile, " .. lang)
	end
end)

----------------------------------------------------------------------------------------------------
-- Objectif courant
local function priceOf(item)
	return ItemPricing.priceOf(Prices, item)
end
local STARTER_INV, STARTER_EQ = {}, {}
for _, item in Items.List do
	if item.source == "starter" then
		STARTER_INV[item.id] = true
		STARTER_EQ[Items.Slots[item.slot].keys[1]] = item.id
	end
end
local function goal(c)
	local G = load("Shared/UI/GoalModel")
	local xp, coins = c.xp or 0, c.coins or 0
	local done = {}
	for _, id in c.done or {} do
		done[id] = true
	end
	local inventory, equipped = table.clone(STARTER_INV), table.clone(STARTER_EQ)
	for _, id in c.owned or {} do
		inventory[id] = true
	end
	return G.pick({
		claim = c.claim == true,
		done = done,
		track = G.nextTrack(AccessModel.sortTracks(P, tracks, (P.levelFromXp(xp))), done, UI.Goal.FirstTracks, nil),
		buy = G.affordable(ShopModel.equipment(Items, inventory, equipped, c.discipline or "ski"), ShopModel.entries(Items, priceOf, inventory), coins),
		unlock = AccessModel.nextUnlock(P, Lifts.list(false), tracks, function(id)
			return byId[id]
		end, xp),
	})
end
local GREENS = { "verte_petitpas", "verte_prairie", "verte_ecureuils", "verte_sousbois", "verte_retour", "verte_veillee" }

H.test("objectif : récompense, deuxième piste, premier équipement, autres pistes, licence ; jamais de Robux", function()
	H.eq(goal({ claim = true, coins = 5000 }).kind, "claim")
	local after = goal({ done = { "verte_petitpas" }, coins = 573, xp = 260 })
	H.eq(after.kind, "track", "fin du tutoriel : sortir du Petit Pas")
	H.eq(after.nameKey, "track.verte_prairie.name")
	local gear = goal({ done = { "verte_petitpas", "verte_prairie" }, coins = 573, xp = 260 })
	H.eq(gear.kind, "item")
	H.eq(gear.item.source, "shop", "acheté en pièces du jeu")
	H.ok(priceOf(gear.item) <= 573)
	H.eq(goal({ done = { "verte_petitpas", "verte_prairie" }, coins = 0, xp = 260 }).kind, "track")
	-- toutes les pistes ouvertes faites, rien à acheter : la prochaine licence
	local all = {}
	for _, entry in AccessModel.sortTracks(P, tracks, 1) do
		if not entry.locked then
			table.insert(all, entry.track.id)
		end
	end
	local license = goal({ done = all, coins = 0, xp = 0 })
	H.eq(license.kind, "license")
	H.ok(license.n > 0)
	for _, id in GREENS do
		H.ok(byId[id] ~= nil, id)
	end
end)

H.test("objectif : une piste verrouillée n'est jamais proposée ; tout fait au dernier niveau : rien", function()
	local G = load("Shared/UI/GoalModel")
	for _, level in { 1, 3, 5, 12, 60 } do
		local done = {}
		local sorted = AccessModel.sortTracks(P, tracks, level)
		for _ = 1, #tracks + 1 do
			local track = G.nextTrack(sorted, done, UI.Goal.FirstTracks, nil)
			if not track then
				break
			end
			H.ok(AccessModel.trackMinLevel(P, track) <= level, track.id .. " au niveau " .. level)
			done[track.id] = true
		end
		H.eq(G.nextTrack(sorted, done, nil, nil), nil)
	end
	local all = {}
	for _, t in tracks do
		table.insert(all, t.id)
	end
	H.eq(goal({ done = all, xp = P.totalXpForLevel(P.Levels.max) }), nil)
	H.eq(G.nextTrack(AccessModel.sortTracks(P, tracks, 1), {}, UI.Goal.FirstTracks, "verte_prairie").id ~= "verte_prairie", true, "autre que la piste répétée")
end)

H.test("objectif : emplacement déjà équipé ou objet déjà acheté = plus proposé ; discipline respectée", function()
	local done = { "verte_petitpas", "verte_prairie" }
	local owned = {}
	for _ = 1, 40 do
		local g = goal({ done = done, coins = 1e6, owned = owned })
		if g.kind ~= "item" then
			break
		end
		H.ok(Items.Slots[g.item.slot].discipline ~= "snowboard", g.item.id)
		for _, id in owned do
			H.ok(Items.byId(id).slot ~= g.item.slot, "deux fois le même emplacement : " .. g.item.slot)
		end
		table.insert(owned, g.item.id)
	end
	H.ok(#owned >= 5, "un objet par emplacement de départ : " .. #owned)
end)

H.test("pistes faites : records de descente et pistes courues ; formes corrompues ignorées", function()
	local G = load("Shared/UI/GoalModel")
	local done = G.doneTracks({ bests = { ["descent:verte_petitpas"] = 12, ["race:x"] = 3, [4] = 1 } }, { "verte_prairie", 7 })
	H.ok(done.verte_petitpas and done.verte_prairie)
	local n = 0
	for _ in done do
		n += 1
	end
	H.eq(n, 2)
	H.eq(next(G.doneTracks("x", 3)), nil)
end)

----------------------------------------------------------------------------------------------------
-- Boutique
H.test("boutique « Tous » : à la portée du joueur d'abord, aucun objet perdu ; l'ordre ne bouge pas après l'achat", function()
	local entries = ShopModel.entries(Items, priceOf, STARTER_INV)
	local list = ShopModel.affordableFirst(entries, 573)
	H.eq(#list, #entries)
	H.ok(not list[1].owned and list[1].price <= 573, list[1].id)
	local closed, last = false, 0
	for _, e in list do
		local can = not e.owned and e.price <= 573
		H.ok(not (can and closed), e.id .. " après un objet hors de portée")
		closed = closed or not can
		if can then
			H.ok(e.price >= last)
			last = e.price
		end
	end
	local order = {}
	for i, e in list do
		order[i] = e.id
	end
	local inventory = table.clone(STARTER_INV)
	inventory[order[2]] = true
	local after = ShopModel.keepOrder(ShopModel.entries(Items, priceOf, inventory), order)
	for i, e in after do
		H.eq(e.id, order[i], "place " .. i)
	end
	H.eq(after[2].owned, true)
end)

H.test("équiper depuis la boutique : bonne clé, porté ou non, emotes sur une case libre", function()
	local helmet = Items.byId("helmet_bastion")
	local key, worn = ShopModel.wear(Items, helmet, STARTER_EQ)
	H.eq(key, "helmet")
	H.eq(worn, false)
	H.eq(select(2, ShopModel.wear(Items, helmet, { helmet = "helmet_bastion" })), true)
	for _, item in Items.List do
		if item.slot == "emote" and item.source == "shop" then
			H.eq((ShopModel.wear(Items, item, { emote1 = "emote_wave" })), "emote2")
			break
		end
	end
end)

H.finish("premiers_pas")
