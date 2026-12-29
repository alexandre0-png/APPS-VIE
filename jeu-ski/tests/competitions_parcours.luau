--!nocheck
-- Compétitions de bout en bout : le VRAI serveur (Main, Competitions, Glisse, remontées, RemoteRouter) et les VRAIS scripts clients
-- (UIController, RaceOverlay, RaceScenery, RaceSounds, CompetitionFeedback) dans l'émulateur, sur un monde ALLÉGÉ (sans montagne :
-- quelques secondes). Les tests par côté ne voyaient pas les désaccords entre ce que le serveur envoie et ce que l'écran en fait.
-- Rejouer sur une autre révision (montrer qu'un défaut existait) : EMU_ROOT=<dossier jeu-ski> lune run tests/competitions_parcours.luau
-- Banc : tests/lib/parcours.luau.
local B = require("./lib/parcours")
local H = B.H
local C = B.C
local E = B.E
local I = B.I
local P = B.P
local child = B.child
local TRACK = B.TRACK
local ctx = B.ctx
local w = B.w
local TrackKit = B.TrackKit
local Cfg = B.Cfg
local prep = B.prep
local put = B.put
local run = B.run
local waitFor = B.waitFor
local logs = B.logs
local clear = B.clear
local last = B.last
local ride = B.ride
local hudGui = B.hudGui
local shown = B.shown
local timer = B.timer
local timerRuns = B.timerRuns
local emoteLocked = B.emoteLocked
local texts = B.texts
local has = B.has
local card = B.card
local banner = B.banner
local click = B.click
local scenery = B.scenery
local counter = B.counter

local a, b, c = B.join(1001, "Alice"), B.join(1002, "Bruno"), B.join(1003, "Chloé")
B.open()

local function enter(pl, mode)
	run(Cfg.ActionCooldown + 0.1)
	table.clear(logs[pl].RaceState)
	table.clear(logs[pl].RaceResult)
	ctx:fire(pl, "RaceJoin", TRACK, mode)
	run(0.5)
	return last(pl, "RaceState", "lobby")
end
local function waitPhase(pl, phase, seconds)
	return waitFor(function()
		return last(pl, "RaceState", phase) ~= nil
	end, seconds)
end
local function waitResult(pl, seconds)
	waitFor(function()
		return last(pl, "RaceResult") ~= nil
	end, seconds)
	run(0.3)
	return last(pl, "RaceResult")
end

----------------------------------------------------------------------------------------------------------------------
-- A. « Abandonner »
----------------------------------------------------------------------------------------------------------------------
H.test("A : quitter le lobby ferme l'écran du partant (bandeau, bouton, emotes) ; l'autre inscrit garde son attente", function()
	clear()
	local lobby = enter(a, "classic")
	H.ok(lobby, "inscrite")
	enter(b, "classic")
	H.ok(shown(a, "Banner") and shown(a, "Leave"), "lobby affiché")
	H.ok(emoteLocked(a), "emotes verrouillées pendant l'inscription")
	click(a, "Leave")
	run(0.5)
	local left = last(a, "RaceState")
	H.eq(left.phase, "left")
	H.eq(left.raceId, lobby.raceId)
	H.ok(not shown(a, "Banner"), "bandeau fermé : " .. banner(a))
	H.ok(not shown(a, "Leave"), "bouton retiré")
	H.ok(not emoteLocked(a), "emotes libérées")
	H.ok(shown(b, "Banner"), "l'autre inscrit attend toujours")
	click(b, "Leave")
	run(0.5)
	H.ok(not shown(b, "Banner"))
end)

H.test("A : abandonner en pleine course de groupe arrête le chrono, rend le HUD libre et le décor", function()
	clear()
	enter(a, "classic")
	enter(b, "classic")
	H.ok(waitPhase(a, "running", Cfg.LobbySeconds + Cfg.CountdownSeconds + 3), "départ")
	run(2)
	H.ok(timerRuns(a), "chrono lancé")
	H.ok(shown(a, "Checkpoint", hudGui(a)) or string.find(texts(hudGui(a)), "1/2", 1, true), "HUD de course")
	click(a, "Leave")
	run(0.6)
	H.eq(last(a, "RaceState").phase, "left")
	H.ok(not timerRuns(a), "chrono arrêté")
	H.ok(not shown(a, "Leave") and not shown(a, "Banner"))
	H.ok(not emoteLocked(a), "emotes libérées")
	local text = counter(a)
	run(1)
	H.eq(counter(a), text, "compteur du portillon arrêté")
	click(b, "Leave")
	run(1)
end)

----------------------------------------------------------------------------------------------------------------------
-- B. Course quittée puis nouvelle épreuve
----------------------------------------------------------------------------------------------------------------------
H.test("B : la fin d'une course quittée ne touche ni au verrou, ni au chrono, ni à l'écran de l'épreuve suivante", function()
	clear()
	enter(a, "classic")
	enter(b, "classic")
	H.ok(waitPhase(b, "running", Cfg.LobbySeconds + Cfg.CountdownSeconds + 3), "départ")
	click(a, "Leave")
	run(0.5)
	local solo = enter(a, "time_trial")
	H.ok(solo, "nouvelle épreuve")
	-- Bruno abandonne : la première course se ferme pendant le décompte du contre-la-montre
	H.eq(C.charAttr(ctx, a, "RaceLocked"), true, "décompte : verrouillée sur la ligne")
	click(b, "Leave")
	run(0.6)
	H.eq(C.charAttr(ctx, a, "RaceLocked"), true, "toujours verrouillée : l'ancienne course ne libère pas la ligne")
	H.eq(last(a, "RaceResult"), nil, "aucun résultat de la course quittée")
	H.ok(shown(a, "Leave"), "bouton toujours là")
	H.ok(waitPhase(a, "running", Cfg.CountdownSeconds + 2), "départ du contre-la-montre")
	run(0.5)
	H.eq(C.charAttr(ctx, a, "InRace"), true)
	-- un résultat périmé arrivé en retard (réseau) est ignoré par l'écran
	ctx:onServer(function()
		E.require(ctx.server, child(ctx.server.services.ServerScriptService, "RemoteRouter")).fire("RaceResult", a.sp, { raceId = "r_ancienne", status = "finished", rank = 1, runners = 2, time = 12 })
	end)
	run(0.5)
	H.ok(timerRuns(a), "chrono de l'épreuve en cours toujours lancé")
	H.ok(not shown(a, "Result"), "pas de fiche d'une autre course")
	H.ok(shown(a, "Leave"), "abandon toujours possible")
	click(a, "Leave")
	run(1)
end)

----------------------------------------------------------------------------------------------------------------------
-- D. Slalom : départs individuels
----------------------------------------------------------------------------------------------------------------------
H.test("D : chaque partant du slalom a SON décompte, SON départ, SA barrière et SON chrono", function()
	clear()
	local all = { a, b, c }
	for _, pl in all do
		enter(pl, "slalom")
	end
	H.ok(waitPhase(a, "countdown", Cfg.LobbySeconds + 3))
	run(0.2)
	local interval = Cfg.ModeRules.slalom.startInterval
	local goAt = {}
	for i, pl in all do
		goAt[i] = last(pl, "RaceState", "countdown").goAt
		H.ok(math.abs(goAt[i] - goAt[1] - (i - 1) * interval) < 0.01, "départ n° " .. i .. " annoncé à son heure")
	end
	H.ok(waitPhase(a, "running", Cfg.CountdownSeconds + 2), "premier départ")
	run(1.5)
	H.ok(timerRuns(a), "n° 1 : chrono lancé")
	for i = 2, 3 do
		local pl = all[i]
		H.eq(last(pl, "RaceState", "running"), nil, "n° " .. i .. " : pas encore parti")
		H.ok(not timerRuns(pl), "n° " .. i .. " : chrono à l'arrêt")
		H.eq(C.charAttr(ctx, pl, "RaceLocked"), true)
		H.ok(tonumber((string.match(banner(pl), "%d+"))) ~= nil, "n° " .. i .. " : décompte affiché : " .. banner(pl))
	end
	local y1, y2 = C.partPos(scenery(a, "Barrier")).Y, C.partPos(scenery(b, "Barrier")).Y
	H.ok(y1 > y2 + 1, ("barrière ouverte pour le n° 1 seulement (%.1f / %.1f)"):format(y1, y2))
	H.ok(waitPhase(b, "running", interval + 1), "départ du n° 2")
	local r, t = last(b, "RaceState", "running")
	H.ok(math.abs(r.goAt - goAt[2]) < 0.01 and math.abs((w.epoch + t) - goAt[2]) < 0.6, "à son signal")
	run(1.2)
	H.ok(C.partPos(scenery(b, "Barrier")).Y > y2 + 1, "sa barrière s'ouvre")
	-- chrono du n° 2 : compté depuis SON départ
	local m, s = string.match(timer(b), "(%d+):(%d+%.%d+)")
	local shownTime = tonumber(m) * 60 + tonumber(s)
	H.ok(math.abs(shownTime - (w.epoch + w.now - goAt[2])) < 0.3, "chrono du n° 2 : " .. timer(b))
	for _, pl in all do
		click(pl, "Leave")
	end
	run(1)
end)

----------------------------------------------------------------------------------------------------------------------
-- C, G, H. Résultat, motifs, classement affiché, décor
----------------------------------------------------------------------------------------------------------------------
local firstTime = nil

H.test("G : contre-la-montre payé puis rejoué moins vite : l'écran explique pourquoi rien n'est versé et quand revenir", function()
	clear()
	enter(a, "time_trial")
	local go = last(a, "RaceState", "countdown").goAt
	ride(a, go, 18)
	local r = waitResult(a, 40)
	H.eq(r and r.status, "finished", C.show(r))
	firstTime = r.time
	H.eq(r.reward, true, C.show(r))
	H.eq(r.rewardReason, nil)
	has(card(a), "ui.race.reward.label")
	clear()
	enter(a, "time_trial")
	go = last(a, "RaceState", "countdown").goAt
	ride(a, go, 14)
	r = waitResult(a, 40)
	H.eq(r.status, "finished")
	H.eq(r.reward, false)
	H.eq(r.rewardReason, "cooldown")
	H.ok(r.cooldownSec > 0 and r.cooldownSec <= Cfg.Reward.SoloCooldownSeconds, tostring(r.cooldownSec))
	has(card(a), "ui.race.noreward.cooldown.body")
	H.ok(string.find(card(a), ("%d:%02d"):format(math.floor(r.cooldownSec / 60), r.cooldownSec % 60), 1, true), "délai affiché")
end)

H.test("C : le temps du classement global est affiché en secondes (serveur → écran Classements)", function()
	clear()
	run(35) -- cache de lecture du serveur (30 s) et écriture asynchrone
	ctx:onClient(a, function()
		E.require(a.peer, child(I.FindFirstChild(a.peer.localPlayer, "PlayerScripts"), "UIController")).openMenu("leaderboards")
	end)
	run(1)
	local boards = ctx:findGui(a, "Boards")
	H.ok(boards, "écran ouvert")
	local Remotes = ctx:cmod(a, "ReplicatedStorage", "Remotes", "Client")
	local okRows, rows = ctx:onClient(a, function()
		return Remotes.get("RequestRaceBoard"):InvokeServer(TRACK, "time_trial", "all")
	end)
	H.ok(okRows and #rows == 1, "une ligne")
	H.ok(math.abs(rows[1].value - firstTime) < 0.01, "valeur du serveur en secondes : " .. tostring(rows[1].value))
	local want = ("%d:%05.2f"):format(math.floor(firstTime / 60), firstTime % 60)
	local function values()
		local out = {}
		E.forDescendants(boards, function(d)
			if P(d).Name == "Value" and rawget(d, "_c") == "TextLabel" then
				table.insert(out, P(d).Text)
			end
		end)
		return out
	end
	ctx:click(ctx:findGui(a, "Track_" .. TRACK, boards))
	run(2)
	local seen = values()
	H.eq(seen[1], want, "temps affiché")
	ctx:onClient(a, function()
		E.require(a.peer, child(I.FindFirstChild(a.peer.localPlayer, "PlayerScripts"), "UIController")).closeMenu()
	end)
end)

H.test("H : après le résultat, le compteur du portillon s'arrête et le tableau des records recommence à se rafraîchir", function()
	clear()
	-- disqualification (déplacement impossible) : aucune arrivée, donc aucun temps final pour arrêter le compteur
	enter(a, "classic")
	H.ok(waitPhase(a, "running", Cfg.LobbySeconds + Cfg.CountdownSeconds + 3))
	run(1)
	local far = TrackKit.worldPoint(prep, prep.length * 0.9, 0)
	put(a, far.x, far.y + 3, far.z)
	local r = waitResult(a, 10)
	H.eq(r and r.status, "dq", C.show(r))
	has(card(a), "ui.race.dq.label")
	has(card(a), "ui.race.why.movement.body", "motif de disqualification")
	has(card(a), "ui.race.noreward.not_finished.body", "motif d'absence de récompense")
	run(1)
	local text = counter(a)
	run(1.5)
	H.eq(counter(a), text, "compteur arrêté")
	-- arrivée d'un autre joueur : son temps doit apparaître sur le tableau d'Alice, restée près du départ
	local p = TrackKit.worldPoint(prep, 0, 3)
	put(a, p.x, p.y + 3, p.z)
	enter(b, "classic")
	H.ok(waitPhase(b, "countdown", Cfg.LobbySeconds + 3))
	ride(b, last(b, "RaceState", "countdown").goAt, 20)
	H.eq(waitResult(b, 40).status, "finished")
	run(100)
	H.ok(string.find(texts(scenery(a, "RecordBoard")), "Bruno", 1, true), "tableau des records à jour : " .. texts(scenery(a, "RecordBoard")))
end)

H.test("aucune erreur de script (serveur et clients) pendant ces parcours", function()
	for _, e in w.errors do
		print("  " .. tostring(e.peer) .. " " .. tostring(e.script) .. " : " .. tostring(e.msg))
	end
	H.eq(#w.errors, 0)
end)

H.finish("competitions_parcours")
