--!nocheck
-- Campagne « premiers_pas » : première descente guidée au clavier, au doigt (téléphone couché et debout) et à la manette. Chaque leçon de
-- glisse (tourner, freiner, finir) est mesurée : au moins 2,5 s visible, validée par un geste tenu SUR la piste, jamais bloquante. Puis le
-- contre-la-montre proposé à l'étape 10, et la descente finie sans tourner ni freiner.
-- Le pilote donne des entrées de périphérique (touches, joystick tactile, stick et gâchettes) ; la glisse est celle du client.
local Kit = require("../kit")
local J = require("../lib/joueur")
local Pilote = require("../lib/pilote")
local E, I, P = Kit.E, Kit.I, Kit.P

local LESSONS = { turn = "Tourner", brake = "Freiner", finish_run = "Finir la descente" }

return {
	id = "premiers_pas",
	title = "leçons de la première descente au clavier, au doigt et à la manette ; course de l'étape 10",
	boot = { clockSansCpu = true },
	run = function(ctx)
		local TrackKit, prep
		local nextId = 2900
		local function drive(id: string, copts, label: string, lazy: boolean)
			J.section(ctx, id, label, function()
				local mark = ctx:mark()
				nextId += 1
				local pl = ctx:join(nextId, "Eleve_" .. id, table.clone(copts))
				ctx:ready()
				ctx:run(3)
				TrackKit = TrackKit or ctx:smod("ReplicatedStorage", "Shared", "TrackKit")
				prep = prep or TrackKit.prepare(J.pickTrack(ctx, nil, "verte_petitpas"), 2)
				local lp = pl.peer.localPlayer
				local function tuto(name: string)
					local g = I.FindFirstChild(ctx:gui(pl), "SkiTutorial")
					return g and ctx:findGui(pl, name, g)
				end
				local function title(): string?
					local card = tuto("Card")
					return if card and E.Layout.shown(card) then P(tuto("Title")).Text else nil
				end
				local seen, during, riding = {}, {}, false
				local t0, history = ctx.w.now, {}
				local base = ctx._tick
				local last = ctx.w.now
				rawset(ctx, "_tick", function(self)
					base(self)
					local dt = self.w.now - last
					last = self.w.now
					local now = title()
					if history[#history - 1] ~= tostring(now) then
						table.insert(history, tostring(now))
						table.insert(history, ("à %.1f s"):format(self.w.now - t0))
					end
					for lesson, text in LESSONS do
						if now and string.find(now, text, 1, true) then
							seen[lesson] = (seen[lesson] or 0) + dt
							if riding then
								during[lesson] = (during[lesson] or 0) + dt
							end
						end
					end
				end)
				-- entrées : x (-1 gauche, 1 droite), y (1 avancer, -1 freiner)
				local touch = nil
				local vp = pl.peer.viewport
				local function input(x: number, y: number)
					if copts.touch then
						if x == 0 and y == 0 then
							if touch then
								E.Input.touchEnd(pl.peer, touch)
								touch = nil
							end
							return
						end
						if not touch then
							touch = E.Input.touchBegin(pl.peer, vp.X * 0.2, vp.Y * 0.8)
							ctx:run(0.05)
						end
						E.Input.touchMove(pl.peer, touch, vp.X * 0.2 + x * 60, vp.Y * 0.8 - y * 60)
					elseif copts.gamepad then
						J.stick(pl, "Thumbstick1", x, 0)
						J.trigger(pl, "ButtonR2", math.max(0, y))
						J.trigger(pl, "ButtonL2", math.max(0, -y))
					else
						ctx:key(pl, "A", x < -0.4)
						ctx:key(pl, "D", x > 0.4)
						ctx:key(pl, "W", y > 0.4)
						ctx:key(pl, "S", y < -0.4)
					end
				end
				if copts.gamepad then
					J.padTap(ctx, pl, "ButtonL1") -- première touche : l'interface passe à la manette
					ctx:run(1.5)
				end
				J.press(ctx, pl, tuto("Start"))
				ctx:run(1)
				local start = TrackKit.pointAt(prep, 0)
				ctx:placeOnGround(pl, start.x, start.z - 25)
				ctx:run(2)
				if I.GetAttribute(lp, "Ski_Riding") ~= true then
					J.press(ctx, pl, ctx:findGui(pl, "Chausser", I.FindFirstChild(ctx:gui(pl), "GlisseHud")))
					ctx:run(1)
				end
				ctx:step("skis aux pieds en haut du Petit Pas", I.GetAttribute(lp, "Ski_Riding") == true)
				local results = ctx:listen(pl, "DescentResult")
				local deadline = ctx.w.now + 60
				riding = true
				local held, gesture, side = 0, nil, 1
				while #results == 0 and ctx.w.now < deadline do
					local st = Pilote.rideState(ctx, pl)
					local pos = ctx:pos(pl)
					local pr = TrackKit.project(prep, pos.X, pos.Z)
					local ahead = TrackKit.pointAt(prep, pr.s + 25)
					local err = if st then Pilote.wrap(st.yaw - Pilote.yawOf(ahead.x - pos.X, ahead.z - pos.Z)) else 0
					local x, y = 0, if st and st.speed < 22 then 1 else 0
					if math.abs(err) > 0.12 then
						x = math.sign(err) * (if copts.touch or copts.gamepad then 0.45 else 1) -- petites corrections : pas encore une leçon
					end
					if y == 0 and x == 0 and copts.touch then
						y = 0.2
					end
					if not lazy and pr.s > 5 then
						local now = title() or ""
						local want = if string.find(now, LESSONS.turn, 1, true) then "turn" elseif string.find(now, LESSONS.brake, 1, true) then "brake" else nil
						if want ~= gesture then
							gesture, held, side = want, 0, if pr.lateral > 0 then -1 else 1
						end
						-- geste de 0,8 s vers l'intérieur de la piste, répété une seconde plus tard si la carte ne dit rien
						if gesture then
							held += 0.1
							if held % 1.8 < 0.85 then
								x, y = if gesture == "turn" then side else 0, if gesture == "brake" then -1 else 0
							elseif held % 1.8 > 1.7 then
								side = if pr.lateral > 0 then -1 else 1
							end
						end
					end
					input(x, y)
					ctx:run(0.1)
				end
				input(0, 0)
				riding = false
				ctx:step("descente finie, résultat reçu", #results > 0)
				local passed = ctx:waitFor(function()
					local now = title()
					return now ~= nil and (string.find(now, "Sauter", 1, true) ~= nil)
				end, 20)
				rawset(ctx, "_tick", base)
				ctx:step("leçons passées seules, étape « Sauter » (aucun blocage)", passed, table.concat(history, " "))
				for lesson, text in LESSONS do
					ctx:step(("« %s » lisible au moins 2,5 s"):format(text), (seen[lesson] or 0) >= 2.45, ("%.2f s"):format(seen[lesson] or 0))
				end
				if not lazy then
					ctx:step("« Finir la descente » affichée PENDANT la descente", (during.finish_run or 0) > 0.5, table.concat(history, " "))
				end
				if id == "clavier" then
					ctx:waitFor(function()
						return tuto("Next") ~= nil
					end, 15)
					J.press(ctx, pl, tuto("Next"))
					ctx:run(1)
					local finishes = ctx:listen(pl, "RaceResult")
					local coins = select(
						2,
						ctx:onServer(function()
							return ctx:smod("ServerScriptService", "Economy").getBalance(pl.sp).coins
						end)
					)
					local ok, why = J.press(ctx, pl, tuto("Try"))
					ctx:step("étape 10 : « Essayer La Prairie »", ok, why)
					ctx:run(5.5)
					local prairie = TrackKit.prepare(J.pickTrack(ctx, nil, "verte_prairie"), 2)
					Pilote.descend(ctx, pl, TrackKit, prairie, function()
						return #finishes > 0
					end, 60)
					Pilote.stop(ctx, pl, 8)
					ctx:run(8)
					local after = select(
						2,
						ctx:onServer(function()
							return ctx:smod("ServerScriptService", "Economy").getBalance(pl.sp).coins
						end)
					)
					ctx:step("contre-la-montre fini et payé", #finishes > 0 and finishes[1].args[1].status == "finished" and after > coins, ("%d → %d pièces"):format(coins, after))
					ctx:step("une course = une descente : l'aide des touches reste pour la suivante", I.GetAttribute(lp, "Ski_KeyHelp") == true)
				end
				ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0)
				ctx:leave(pl)
				ctx:run(1)
			end)
		end
		drive("clavier", J.PROFILES.clavier.copts, "clavier : gestes faits dès l'affichage", false)
		drive("tel_paysage", J.PROFILES.tel_paysage.copts, "téléphone couché : gestes au joystick", false)
		drive("tel_portrait", J.PROFILES.tel_portrait.copts, "téléphone debout : ni virage ni frein, la descente finit avant les leçons", true)
		drive("manette", J.PROFILES.manette.copts, "manette : stick et gâchettes", false)
	end,
}
