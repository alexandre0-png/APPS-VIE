-- Liaison bataille : le VRAI contrôleur serveur (BattleController + BattleCore) relié aux VRAIS modèles client (BattleHudModel,
-- BattleModel, ThrowInput). Chaque message envoyé par le serveur est remis au client, dans l'ordre, comme par les remotes.
local H = require("./lib/harness")
local B = require("./lib/battle_fixture")
local BattleController = require("../src/ServerScriptService/SnowBattle/BattleController")
local BattleCore = require("../src/ServerScriptService/SnowBattle/BattleCore")
local BattleRewards = require("../src/ServerScriptService/SnowBattle/BattleRewards")
local RewardBridge = require("../src/ServerScriptService/Competitions/RewardBridge")
local Activity = require("../src/ServerScriptService/Competitions/Activity")
local Competitions = require("../src/ReplicatedStorage/Config/Competitions")
local Arenas = require("../src/ReplicatedStorage/Config/Arenas")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local BattleHudModel = require("../src/ReplicatedStorage/Shared/UI/BattleHudModel")
local BattleModel = require("../src/ReplicatedStorage/Shared/UI/BattleModel")
local SnowBallistics = require("../src/ReplicatedStorage/Shared/SnowBallistics")
Locale.merge(require("../src/ReplicatedStorage/Config/LocaleUI"))

local v = B.v
local hudCfg = Competitions.BattleHud

-- Client simulé : HUD (BattleHudModel) et état rejoué de l'interface (UIController : emotes verrouillées, bouton Abandonner).
local function newClient(w, key)
	local c = { hud = BattleHudModel.new(w.cfg, hudCfg, key, SnowBallistics), battle = nil, log = {}, cards = 0 }
	function c.receive(remote, payload)
		table.insert(c.log, { remote = remote, payload = payload })
		if remote == "BattleEvent" then
			c.hud:onEvent(payload, w.t)
		elseif remote == "BattleState" then
			c.hud:onState(payload)
			local n = BattleModel.normalize(payload)
			H.ok(n, "BattleState compris par le client : " .. tostring(payload.phase))
			if BattleModel.concerns(c.battle, n) then
				c.battle = if n.phase == "queued" or n.phase == "countdown" then n else nil
				if n.phase == "ended" then
					c.cards += 1
				end
			end
		end
	end
	function c.count(remote, pred, from)
		local n = 0
		for i = from or 1, #c.log do
			if c.log[i].remote == remote and pred(c.log[i].payload) then
				n += 1
			end
		end
		return n
	end
	return c
end

local function world(keys)
	local w = { t = 1000000, positions = {}, clients = {}, act = Activity.new() }
	local cfg = table.clone(Competitions.Battle)
	cfg.Arenas = { { id = "a1", modes = { "ffa", "teams", "fort_capture" }, spawns = { v(0, 0, 0), v(300, 0, 0), v(0, 0, 300), v(300, 0, 300) }, zones = Arenas[1].zones } }
	w.cfg = cfg
	for _, k in keys do
		w.clients[k] = newClient(w, k)
	end
	w.c = BattleController.new({
		now = function()
			return w.t
		end,
		cfg = cfg,
		mmCfg = Competitions.Matchmaking,
		bridgeCfg = Competitions.Bridge,
		minRunSeconds = 20,
		activity = w.act,
		modules = {
			BattleCore = BattleCore,
			ProjectilePool = B.Pool,
			Ballistics = B.Ballistics,
			ZoneControl = B.Zones,
			Matchmaker = B.Matchmaker,
			Geometry = B.Geometry,
			BattleRewards = BattleRewards,
			RewardBridge = RewardBridge,
		},
		positionOf = function(key)
			return w.positions[key]
		end,
		levelOf = function()
			return 1
		end,
		discipline = function()
			return nil
		end,
		send = function(key, remote, payload)
			w.clients[key].receive(remote, if type(payload) == "table" then table.clone(payload) else payload)
		end,
		others = function()
			return keys
		end,
		playerOf = function(key)
			return { key = key }
		end,
		raycast = B.raycaster(nil),
		respawn = function(key, pos)
			w.positions[key] = v(pos.X, pos.Y + 3, pos.Z)
		end,
		progression = {
			reportPlan = function()
				return { ok = true }
			end,
		},
	})
	function w.run(seconds, dt)
		local till = w.t + seconds
		while w.t < till - 1e-9 do
			w.t += dt or 0.05
			w.c:tick(w.t)
		end
	end
	function w.join(mode, list)
		for _, k in list or keys do
			w.t += cfg.ActionCooldown + 0.01
			H.ok(w.c:join(k, mode), "inscription " .. k)
		end
	end
	-- inscription, formation du match, signal de départ donné depuis `after` secondes
	function w.start(mode, after, list)
		w.join(mode, list)
		w.run(cfg.LobbySeconds + 0.2, 0.1)
		local m = w.c.matches[w.c.byPlayer[(list or keys)[1]]]
		H.ok(m, "match formé")
		w.run(m.core.goAt - w.t + (after or 1))
		H.eq(m.core.phase, "running")
		return m
	end
	return w
end

local function closed(c, what)
	H.eq(c.hud.inMatch, false, what .. " : HUD fermé")
	H.eq(c.hud.status, nil, what .. " : état vidé")
	H.eq(c.hud.banner, nil, what .. " : bannière retirée")
	H.eq(c.hud.dead, false, what)
	for _, list in { c.hud.order, c.hud.killfeed, c.hud.hitMarkers, c.hud.damageFlashes, c.hud.damageNumbers, c.hud.impacts } do
		H.eq(#list, 0, what .. " : listes vidées")
	end
	H.eq(next(c.hud.projectiles), nil, what)
	H.eq(c.battle, nil, what .. " : emotes et bouton rendus")
end

H.test("A : fin de match au temps — le HUD de chaque joueur se ferme avec les messages que le serveur envoie vraiment", function()
	local w = world({ "1", "2", "3" })
	w.start("ffa", 4)
	for _, k in { "1", "2", "3" } do
		H.ok(w.clients[k].hud.inMatch, "HUD ouvert pendant le match")
	end
	w.c:throw("1", v(0, 1, 0), 1)
	H.eq(#w.clients["2"].hud.order, 1, "boule en vol affichée")
	w.run(w.cfg.ModeRules.ffa.timeLimit + 1, 0.1)
	H.eq(next(w.c.matches), nil, "match fini côté serveur")
	for _, k in { "1", "2", "3" } do
		closed(w.clients[k], "joueur " .. k)
		H.eq(w.clients[k].cards, 1, "une fiche de résultat")
		H.eq(
			w.clients[k].count("BattleEvent", function(p)
				return p.type == "status" and p.phase == "ended"
			end),
			0,
			"le serveur n'envoie jamais d'état personnel « ended »"
		)
	end
end)

H.test("A : chaque message de fin suffit seul (événement `ended`, BattleState `ended`, BattleState `left`)", function()
	for _, ending in
		{
			function(m)
				m:onEvent({ type = "ended", matchId = "b1", reason = "time" }, 5)
			end,
			function(m)
				m:onState({ phase = "ended", matchId = "b1" })
			end,
			function(m)
				m:onState({ phase = "left", matchId = "b1" })
			end,
		}
	do
		local m = BattleHudModel.new(Competitions.Battle, hudCfg, "1", SnowBallistics)
		m:onState({ phase = "countdown", matchId = "b1", goAt = 1 })
		m:onEvent({ type = "status", matchId = "b1", phase = "running", hp = 10, alive = false, respawnAt = 9 }, 1)
		m:onEvent({ type = "eliminated", matchId = "b1", killer = "2", victim = "1" }, 2)
		H.ok(m.inMatch and m.dead)
		ending(m)
		H.ok(not m.inMatch and not m.dead and m.status == nil and #m.killfeed == 0)
		-- un état personnel en retard ne rouvre pas le HUD
		m:onEvent({ type = "status", matchId = "b1", phase = "running", hp = 10 }, 6)
		H.ok(not m.inMatch, "message en retard ignoré")
		-- le match suivant s'ouvre normalement
		m:onState({ phase = "countdown", matchId = "b2", goAt = 20 })
		m:onEvent({ type = "status", matchId = "b2", phase = "countdown", hp = 100 }, 15)
		H.ok(m.inMatch and m.status.hp == 100, "nouveau match")
	end
end)

H.test("B : abandon en plein match — réponse `left` au seul partant, HUD fermé, bouton et emotes rendus ; les autres continuent", function()
	local w = world({ "1", "2", "3", "4" })
	local m = w.start("ffa", 2)
	H.ok(w.clients["1"].battle, "interface occupée pendant le match")
	H.ok(w.c:requestLeave("1"))
	closed(w.clients["1"], "partant")
	local last = w.clients["1"].log[#w.clients["1"].log]
	H.eq(last.remote, "BattleState")
	H.eq(last.payload.phase, "left")
	H.eq(last.payload.matchId, m.id)
	H.eq(w.act:current("1"), nil)
	w.run(5)
	H.eq(#w.clients["1"].log > 0 and w.clients["1"].log[#w.clients["1"].log].payload, last.payload, "plus rien après l'abandon")
	H.ok(w.clients["2"].hud.inMatch and w.clients["2"].battle, "les autres jouent toujours")
end)

H.test("B : quitter la file — réponse `left`, interface rendue ; demande sans bataille en cours : réponse quand même", function()
	local w = world({ "1", "2" })
	w.join("ffa")
	H.eq(w.clients["1"].battle.phase, "queued")
	w.t += 2
	H.ok(w.c:requestLeave("1"))
	H.eq(w.clients["1"].battle, nil)
	H.eq(w.clients["1"].log[#w.clients["1"].log].payload.phase, "left")
	H.eq(w.clients["1"].log[#w.clients["1"].log].payload.reason, nil, "départ voulu : aucun motif")
	H.eq(w.clients["2"].battle.waiting.count, 1, "celui qui reste voit la file à jour")
	w.t += 2
	w.clients["1"].battle = { phase = "countdown", matchId = "perdu" } -- interface bloquée (message perdu)
	local ok, err = w.c:requestLeave("1")
	H.ok(not ok)
	H.eq(err, BattleController.Errors.NotInBattle)
	H.eq(w.clients["1"].battle, nil, "l'interface se débloque")
	-- file expirée : un seul `left`, avec son motif
	local n = w.clients["2"].count("BattleState", function(p)
		return p.phase == "left"
	end)
	w.run(w.cfg.QueueTimeoutSeconds + 1, 0.5)
	H.eq(w.clients["2"].count("BattleState", function(p)
		return p.phase == "left"
	end) - n, 1)
end)

local function notified(w, key: string, text: string): number
	return w.clients[key].count("Notify", function(p)
		return p == text
	end)
end

H.test("trois joueurs dans trois modes : files réunies, match formé, déplacés prévenus", function()
	local w = world({ "1", "2", "3" })
	w.join("ffa", { "1" })
	w.join("teams", { "2" })
	w.join("fort_capture", { "3" })
	w.run(w.cfg.MergeAfterSeconds - 8, 0.5)
	H.eq(#w.c.queues.ffa, 1, "pas avant le délai")
	w.run(w.cfg.LobbySeconds, 0.5)
	local where = w.c.byPlayer["1"]
	H.ok(w.c.matches[where], "match formé : " .. tostring(where))
	H.eq(w.c.matches[where].mode, "ffa", "seul mode possible à trois")
	H.eq(w.c.byPlayer["2"], where)
	H.eq(w.c.byPlayer["3"], where)
	H.eq(notified(w, "1", "battle.queue.merged"), 0)
	H.eq(notified(w, "2", "battle.queue.merged"), 1)
	H.eq(notified(w, "3", "battle.queue.merged"), 1)
end)

H.test("files réunies : le mode le plus demandé l'emporte ; insuffisant à eux tous, rien ne bouge", function()
	local w = world({ "1", "2", "3", "4" })
	w.join("teams", { "1", "2", "3" })
	w.join("ffa", { "4" })
	w.run(w.cfg.LobbySeconds + 2, 0.5)
	H.eq(w.c.matches[w.c.byPlayer["4"]].mode, "teams")
	local v2 = world({ "1", "2" })
	v2.join("teams", { "1" })
	v2.join("ffa", { "2" })
	v2.run(v2.cfg.MergeAfterSeconds + 5, 0.5)
	H.eq(v2.c.byPlayer["1"], "queue:teams")
	H.eq(v2.c.byPlayer["2"], "queue:ffa")
end)

H.test("appel aux joueurs libres : après 5 s d'attente, une fois par minute, jamais à un joueur occupé ni quand la file suffit", function()
	local w = world({ "1", "2", "3", "4", "5" })
	w.act:claim("3", "race")
	w.join("ffa", { "1" })
	H.eq(notified(w, "2", "battle.queue.invite"), 0, "pas dès l'entrée")
	w.run(w.cfg.InviteAfterSeconds + 1, 0.5)
	H.eq(notified(w, "1", "battle.queue.invite"), 0, "pas à celui qui attend")
	H.eq(notified(w, "2", "battle.queue.invite"), 1)
	H.eq(notified(w, "3", "battle.queue.invite"), 0, "en course")
	w.run(w.cfg.InviteCooldownSeconds + 5, 0.5)
	H.eq(notified(w, "2", "battle.queue.invite"), 1, "un même demandeur n'appelle pas toutes les minutes")
	local full = world({ "1", "2", "3", "4" })
	full.join("ffa", { "1", "2", "3" })
	full.run(full.cfg.InviteAfterSeconds + 2, 0.5)
	H.eq(notified(full, "4", "battle.queue.invite"), 0, "la file suffit : aucun appel")
end)

H.test("appel : entrer et sortir en boucle n'appelle personne ; celui qui attend vraiment garde son appel", function()
	local w = world({ "1", "2", "3" })
	for _ = 1, 100 do
		w.join("ffa", { "1" })
		w.run(1, 0.5)
		w.t += 1
		w.c:requestLeave("1")
	end
	H.eq(notified(w, "3", "battle.queue.invite"), 0)
	w.join("ffa", { "2" })
	w.run(w.cfg.InviteAfterSeconds + 1, 0.5)
	H.eq(notified(w, "3", "battle.queue.invite"), 1)
end)

H.test("trois joueurs dans un même mode à quatre : passés dans un mode à trois au lieu d'expirer", function()
	local w = world({ "1", "2", "3" })
	w.join("teams", { "1", "2", "3" })
	w.run(w.cfg.LobbySeconds + 5, 0.5)
	local m = w.c.matches[w.c.byPlayer["1"]]
	H.ok(m and m.mode == "ffa" and w.c.byPlayer["3"] == m.id, "match à trois")
end)

H.test("C : parti du match A et entré dans le match B, le joueur ne reçoit plus rien de A (tirs, touches, fin)", function()
	local w = world({ "1", "2", "3", "4", "5", "6" })
	local a = w.start("ffa", 1, { "1", "2", "3", "4" })
	H.ok(w.c:requestLeave("1"))
	local from = #w.clients["1"].log + 1
	local b = w.start("ffa", w.cfg.Respawn.ProtectionSeconds + 1, { "1", "5", "6" })
	H.ok(a.id ~= b.id)
	H.ok(w.c.matches[a.id], "le match A tourne encore")
	-- un tir et une touche dans A
	w.positions["2"], w.positions["3"] = v(0, 3, 0), v(0, 3, 12)
	w.run(0.1)
	H.ok(w.c:throw("2", B.aim(w.positions["2"], w.positions["3"]), 1))
	w.run(0.5)
	H.eq(
		w.clients["4"].count("BattleEvent", function(p)
			return p.type == "hit"
		end),
		1,
		"la touche existe bien dans A"
	)
	-- fin de A : tout le monde sauf un abandonne
	w.t += 2
	w.c:requestLeave("2")
	w.c:requestLeave("3")
	w.run(0.5)
	H.eq(w.c.matches[a.id], nil, "A terminé")
	local c1 = w.clients["1"]
	H.eq(
		c1.count("BattleEvent", function(p)
			return p.matchId ~= b.id
		end, from),
		0,
		"aucun événement hors de B"
	)
	H.eq(
		c1.count("BattleState", function(p)
			return p.phase == "ended"
		end, from),
		0,
		"la fin de A n'est pas annoncée au joueur de B"
	)
	H.eq(#c1.hud.killfeed, 0)
	H.eq(#c1.hud.order, 0)
	H.ok(c1.hud.inMatch and c1.battle and c1.battle.matchId == b.id, "B toujours affiché")
	-- filtre client : même si un message de A arrivait en retard, il serait ignoré
	c1.receive("BattleEvent", { type = "eliminated", matchId = a.id, killer = "2", victim = "1" })
	c1.receive("BattleEvent", { type = "ended", matchId = a.id, reason = "time" })
	c1.receive("BattleState", { phase = "ended", matchId = a.id, mode = "ffa" })
	H.ok(c1.hud.inMatch and not c1.hud.dead and c1.battle ~= nil and c1.cards == 0, "messages de A ignorés")
end)

H.test("D : bandeau — décompte, « Partez ! » 1,5 s après le signal, puis plus rien pendant tout le match", function()
	local w = world({ "1", "2", "3" })
	w.join("ffa")
	local c = w.clients["1"]
	H.eq(BattleModel.bannerPhase(c.battle, w.t), "waiting")
	w.run(w.cfg.LobbySeconds + 0.2, 0.1)
	H.eq(BattleModel.bannerPhase(c.battle, w.t), "countdown")
	local goAt = c.battle.goAt
	w.run(goAt - w.t + 0.1)
	H.eq(BattleModel.bannerPhase(c.battle, w.t), "go")
	w.run(1.5)
	H.eq(BattleModel.bannerPhase(c.battle, w.t), nil, "masqué 1,5 s après le signal")
	H.ok(c.battle ~= nil, "le joueur est toujours en bataille (bouton Abandonner présent)")
	w.run(60, 0.1)
	H.eq(BattleModel.bannerPhase(c.battle, w.t), nil, "toujours masqué une minute plus tard")
	H.eq(BattleModel.bannerPhase({ phase = "countdown" }, w.t), nil, "sans heure de départ : rien")
end)

H.test("F : équipes — scores des deux camps, limite, mon camp et mes alliés, tels que le serveur les envoie", function()
	local keys = { "1", "2", "3", "4", "5", "6" }
	local w = world(keys)
	local m = w.start("teams", 1)
	m.core.scores[1], m.core.scores[2] = 7, 4
	w.run(0.5)
	for _, k in keys do
		local hud = w.clients[k].hud
		local view = hud:teamView()
		H.ok(view, "vue d'équipe")
		H.eq(view.team, m.core.players[k].team)
		H.eq(view.scores[1], 7)
		H.eq(view.scores[2], 4)
		H.eq(view.limit, w.cfg.ModeRules.teams.scoreLimit)
		H.eq(#hud.status.allies, 2)
		for _, ally in hud.status.allies do
			H.ok(ally ~= k and m.core.players[ally].team == view.team, "seulement mes coéquipiers")
		end
	end
	-- mode individuel : pas de vue d'équipe, score qui décide du match
	local solo = world({ "1", "2", "3" })
	local ms = solo.start("ffa", 1)
	ms.core.scores["1"] = 3
	solo.run(0.5)
	H.eq(solo.clients["1"].hud:teamView(), nil)
	H.eq(solo.clients["1"].hud:myScore(), 3)
	H.eq(solo.clients["1"].hud:teamOf("1"), nil, "le joueur « 1 » n'est pas l'équipe 1")
end)

H.test("F : le journal des forts porte un camp et un fort nommables dans les 6 langues ; camps distincts sans la couleur", function()
	local w = world({ "1", "2", "3", "4" })
	local m = w.start("fort_capture", 0.5)
	local attacker
	for _, k in m.core.order do
		if m.core.players[k].team == 1 then
			attacker = k
			break
		end
	end
	local fort = Arenas[1].zones[2]
	H.eq(fort.initialOwner, 2)
	w.run(w.cfg.Respawn.ProtectionSeconds + 0.5)
	w.positions[attacker] = v(fort.pos.X, fort.pos.Y, fort.pos.Z)
	w.run(fort.captureSeconds + 0.3)
	local hud = w.clients["1"].hud
	local captured = nil
	for _, e in hud.killfeed do
		if e.kind == "zone_captured" then
			captured = e
		end
	end
	H.ok(captured, "capture dans le journal")
	H.eq(hud:teamOf(captured.faction), 1)
	H.eq(hud:teamOf("1"), 1, "camp reçu en texte (clé de table réseau)")
	H.ok(hud.status.zones and #hud.status.zones == #Arenas[1].zones)
	for _, arena in Arenas do
		for _, z in arena.zones do
			local entry = Locale.Strings["ui.battle.zone." .. z.id .. ".label"]
			H.ok(entry, "nom du fort " .. z.id)
			for _, lang in Locale.Languages do
				H.ok(type(entry[lang]) == "string" and not string.find(entry[lang], "_", 1, true), z.id .. " " .. lang)
			end
		end
	end
	H.ok(hudCfg.Teams[1].symbol ~= hudCfg.Teams[2].symbol, "symbole différent par camp")
	for _, def in hudCfg.Teams do
		H.ok(Locale.Strings[def.nameKey], def.nameKey)
		H.eq(#def.color, 3)
	end
end)

----------------------------------------------------------------------------------------------------
-- Commande de lancer (ThrowInput) sur l'état réel du HUD
----------------------------------------------------------------------------------------------------
local function finger(state)
	return { UserInputType = { Name = "Touch" }, UserInputState = { Name = state } }
end

H.test("G : un doigt qui glisse sur « Lancer » ne charge ni ne tire ; seul le doigt posé dessus lance, où qu'il se lève", function()
	local ThrowInput = require("../src/ReplicatedStorage/Shared/UI/ThrowInput")
	local h = ThrowInput.new()
	local sliding = finger("Change")
	H.eq(h:touchBegan(sliding), false, "doigt venu du joystick")
	H.eq(h:touchBegan({ UserInputType = { Name = "MouseMovement" }, UserInputState = { Name = "Begin" } }), false)
	sliding.UserInputState = { Name = "End" }
	H.eq(h:touchEnded(sliding), false, "sa levée ne lance rien")
	local thumb = finger("Begin")
	H.eq(h:touchBegan(thumb), true)
	H.eq(h:press(10, true), "charge")
	local other = finger("Begin")
	H.eq(h:touchBegan(other), false, "un second doigt ne prend pas la main")
	thumb.UserInputState = { Name = "Change" } -- le pouce sort du bouton en restant posé
	H.eq(h:touchEnded(other), false, "la levée d'un autre doigt ne lance pas")
	H.eq(h.pressedAt, 10, "la charge continue")
	H.eq(h:touchEnded(thumb), true)
	H.eq(h:release(), 10, "lancer à la levée du bon doigt")
	H.eq(h:release(), nil)
end)

H.test("A + G : la fin du match annule la charge en cours et la commande tenue", function()
	local ThrowInput = require("../src/ReplicatedStorage/Shared/UI/ThrowInput")
	local w = world({ "1", "2", "3" })
	w.start("ffa", 1)
	local hud = w.clients["1"].hud
	local h = ThrowInput.new()
	local thumb = finger("Begin")
	H.ok(h:touchBegan(thumb))
	H.eq(h:press(w.t, hud:canThrow(w.t)), "charge")
	H.ok(w.c:requestLeave("1"))
	H.eq(hud.inMatch, false)
	h:cancel() -- ce que fait BattleClient dès que `inMatch` retombe
	H.eq(h.pressedAt, nil)
	H.eq(h.wantThrow, false)
	H.eq(h:touchEnded(thumb), false, "le doigt encore posé ne lance rien dans la suite")
	-- réserve vide : la commande tenue attend, sans charger
	H.eq(h:press(5, false, "no_ammo"), "empty")
	H.eq(h.wantThrow, true)
	H.eq(h:press(5, false, "dead"), nil)
	H.eq(h.wantThrow, false)
end)

H.finish("battle_liaison")
