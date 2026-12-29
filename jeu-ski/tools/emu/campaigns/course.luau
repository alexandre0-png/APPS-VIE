--!nocheck
-- Campagne « course » : courses complètes par les vrais scripts (Competitions, RaceScenery, GlisseClient), à 2 puis 4 joueurs.
-- Le serveur juge tout (position de la HumanoidRootPart, horloge serveur) : il n'existe AUCUNE remote « porte » ou « arrivée ».
-- Les joueurs s'inscrivent par la vraie remote RaceJoin, sont placés et verrouillés par le serveur, puis descendent par la vraie
-- physique de GlisseClient (touches tenues, cap corrigé par gauche / droite). Aucune position n'est imposée pendant la course.
-- Les abus et le départ pendant le décompte sont dans la campagne « course_abus ».
local Kit = require("../kit")
local C = require("../lib/competitions")
local E, I, P = Kit.E, Kit.I, Kit.P

local TRACK = "verte_petitpas" -- 265 studs, 2 points de contrôle, 5 portes de slalom, or = 11 s

return {
	id = "course",
	title = "Courses à 2 puis 4 joueurs (classique, slalom, départ en pleine course)",
	-- os.clock au rythme du temps de jeu (serveur non saturé) : voir tools/emu/services.luau, option virtualClock
	boot = { virtualClock = true },
	run = function(ctx)
		local a = ctx:join(1001, "Alice")
		local b = ctx:join(1002, "Bruno")
		ctx:ready()

		local TrackKit = ctx:smod("ReplicatedStorage", "Shared", "TrackKit")
		local Tracks = ctx:smod("ReplicatedStorage", "Config", "Tracks")
		local Cfg = ctx:smod("ReplicatedStorage", "Config", "Competitions").Race
		local svc = C.raceService(ctx)
		local def = Tracks.get(TRACK)
		local prep = TrackKit.prepare(def)
		local startPt = TrackKit.pointAt(prep, 0)
		local finishPt = TrackKit.pointAt(prep, prep.length)

		local logs = {}
		local function listen(pl)
			logs[pl] = C.listenAll(ctx, pl, { "RaceState", "RaceResult", "Notify" })
		end
		listen(a)
		listen(b)

		local function isPhase(phase)
			return function(p)
				return type(p) == "table" and p.phase == phase
			end
		end
		local function isEvent(kind)
			return function(p)
				return type(p) == "table" and p.phase == "event" and type(p.event) == "table" and p.event.type == kind
			end
		end

		-- Une course complète. spec = { mode, players, lateral = { [pl] = fn }, leaveAt = { pl, s }, label }.
		-- Retour : { results = { [pl] = charge RaceResult }, from = { [pl] = indice de journal au début }, … }.
		local function race(spec)
			local players = spec.players
			local out = { results = {}, from = {}, fromResult = {}, wallet = {}, finishedAt = {} }
			local mark = ctx:mark()
			local stats0 = table.clone(svc.stats())
			for _, pl in players do
				out.from[pl] = #logs[pl].RaceState + 1
				out.fromResult[pl] = #logs[pl].RaceResult + 1
				out.wallet[pl] = C.wallet(ctx, pl)
			end
			-- 1. inscription par la vraie remote
			for _, pl in players do
				local ok, err = ctx:fire(pl, "RaceJoin", TRACK, spec.mode)
				ctx:step(("%s : RaceJoin(%s, %s) envoyé"):format(pl.name, TRACK, spec.mode), ok, err)
				ctx:run(0.4)
			end
			local raceId = nil
			for _, pl in players do
				local e = C.await(ctx, logs[pl].RaceState, isPhase("lobby"), 3, out.from[pl])
				local p = e and e.args[1]
				ctx:step(("%s : inscrit (RaceState lobby reçu)"):format(pl.name), p ~= nil and p.trackId == TRACK and p.mode == spec.mode, C.show(p))
				if p then
					raceId = raceId or p.raceId
					ctx:step(("%s : même course que les autres inscrits"):format(pl.name), p.raceId == raceId, tostring(p.raceId) .. " / " .. tostring(raceId))
				end
				ctx:step(("%s : activité serveur = race"):format(pl.name), C.activityOf(ctx, pl) == "race", tostring(C.activityOf(ctx, pl)))
			end
			out.raceId = raceId
			-- 2. décompte : placement sur la ligne, verrou, portillon fermé
			local goAt = nil
			for _, pl in players do
				local e = C.await(ctx, logs[pl].RaceState, isPhase("countdown"), Cfg.LobbySeconds + 4, out.from[pl])
				local p = e and e.args[1]
				ctx:step(("%s : décompte reçu (goAt, %d coureurs)"):format(pl.name, #players), p ~= nil and type(p.goAt) == "number" and p.runners == #players, C.show(p))
				goAt = goAt or (p and p.goAt)
			end
			ctx:run(1)
			local barrierClosedY = {}
			for i, pl in players do
				local pos = ctx:pos(pl)
				local d = pos and Kit.dist2(pos, { X = startPt.x, Z = startPt.z })
				ctx:step(("%s : placé sur la ligne de départ"):format(pl.name), d ~= nil and d < 4 * #players, d and ("à %.1f studs du centre de la ligne"):format(d))
				ctx:step(("%s : verrou de départ posé (RaceLocked, vu du client)"):format(pl.name), C.charAttr(ctx, pl, "RaceLocked") == true and C.clientCharAttr(ctx, pl, "RaceLocked") == true)
				local gap = C.groundGap(ctx, pl)
				ctx:step(("%s : posé au sol sur la ligne"):format(pl.name), gap ~= nil and gap > -1.5 and gap < 6, gap and ("écart au sol %.1f"):format(gap))
				local _ = i
			end
			-- portillon : décor client construit à proximité (boucle de 2 s) ; un joueur venu de loin le voit apparaître pendant le décompte
			for _, pl in players do
				local okBuilt = ctx:waitFor(function()
					return C.clientWs(pl, "RaceScenery_" .. TRACK, "Barrier") ~= nil
				end, 3)
				local barrier = C.clientWs(pl, "RaceScenery_" .. TRACK, "Barrier")
				ctx:step(("%s : portillon de départ construit chez le client pendant le décompte"):format(pl.name), okBuilt and barrier ~= nil)
				barrierClosedY[pl] = barrier and C.partPos(barrier).Y
			end
			-- deux coureurs ne sont pas empilés
			for i = 2, #players do
				local p1, p2 = ctx:pos(players[i - 1]), ctx:pos(players[i])
				ctx:step(
					("%s et %s ne sont pas empilés sur la ligne"):format(players[i - 1].name, players[i].name),
					p1 ~= nil and p2 ~= nil and (p1 - p2).Magnitude > 2,
					p1 and p2 and ("%.1f studs"):format((p1 - p2).Magnitude)
				)
			end
			-- un joueur impatient tient « avancer » pendant le décompte : le verrou doit le garder immobile (aucun faux départ)
			local pilots = {}
			local held = {}
			for _, pl in players do
				pilots[pl] = C.newPilot(pl, TrackKit, prep, { lateral = spec.lateral and spec.lateral[pl], brakeAbove = spec.brakeAbove and spec.brakeAbove[pl], lookahead = spec.lookahead })
				held[pl] = ctx:pos(pl)
				ctx:key(pl, "W", true)
			end
			-- 3. signal de départ
			for i, pl in players do
				if spec.mode == "slalom" and i > 1 then
					continue -- départs individuels : signal des suivants vérifié après la descente
				end
				local e = C.await(ctx, logs[pl].RaceState, isPhase("running"), Cfg.CountdownSeconds + 3, out.from[pl])
				ctx:step(("%s : signal de départ reçu (RaceState running)"):format(pl.name), e ~= nil)
				out.goT = out.goT or (e and e.t)
			end
			for _, pl in players do
				local pos = ctx:pos(pl)
				local moved = pos and held[pl] and Kit.dist2(pos, held[pl])
				ctx:step(("%s : resté immobile jusqu'au signal malgré la touche tenue"):format(pl.name), moved ~= nil and moved < Cfg.FalseStartDistance, moved and ("%.1f studs"):format(moved))
			end
			ctx:run(1.2)
			for i, pl in players do
				local barrier = C.clientWs(pl, "RaceScenery_" .. TRACK, "Barrier")
				local y = barrier and C.partPos(barrier).Y
				if spec.mode == "slalom" and i > 1 then
					ctx:step(
						("%s : portillon encore fermé (son départ est plus tard)"):format(pl.name),
						y ~= nil and barrierClosedY[pl] ~= nil and math.abs(y - barrierClosedY[pl]) < 0.1,
						("hauteur %s → %s"):format(tostring(barrierClosedY[pl]), tostring(y))
					)
					continue
				end
				ctx:step(
					("%s : portillon ouvert après le signal (barrière levée)"):format(pl.name),
					y ~= nil and barrierClosedY[pl] ~= nil and y > barrierClosedY[pl] + 1,
					("hauteur %s → %s"):format(tostring(barrierClosedY[pl]), tostring(y))
				)
			end
			for i, pl in players do
				local started = spec.mode ~= "slalom" or i == 1
				if started then
					ctx:step(
						("%s : verrou levé et attribut InRace posé au signal"):format(pl.name),
						C.charAttr(ctx, pl, "RaceLocked") ~= true and C.charAttr(ctx, pl, "InRace") == true,
						("RaceLocked=%s InRace=%s"):format(tostring(C.charAttr(ctx, pl, "RaceLocked")), tostring(C.charAttr(ctx, pl, "InRace")))
					)
				else
					-- départs individuels (slalom) : le suivant reste verrouillé jusqu'à son propre signal (startInterval)
					ctx:step(
						("%s : encore verrouillé (départ individuel %d s plus tard)"):format(pl.name, (i - 1) * Cfg.ModeRules.slalom.startInterval),
						C.charAttr(ctx, pl, "RaceLocked") == true and C.charAttr(ctx, pl, "InRace") == nil
					)
				end
			end
			-- 4. descente par la vraie glisse
			local list = {}
			for _, pl in players do
				table.insert(list, pilots[pl])
			end
			local worstGap = { lo = math.huge, hi = -math.huge }
			local leftDone = false
			local function allDone()
				for _, pl in players do
					if not pl.left and not out.finishedAt[pl] then
						local e = C.find(logs[pl].RaceState, function(p)
							return isEvent("finish")(p) or isEvent("dq")(p)
						end, out.from[pl])
						if e then
							out.finishedAt[pl] = e.t
							C.pilotStop(ctx, pilots[pl])
						else
							return false
						end
					end
				end
				return true
			end
			local okRun = C.pilotRun(ctx, list, allDone, spec.maxSeconds or 110, function()
				for _, pl in players do
					if not pl.left and not out.finishedAt[pl] then
						-- départs individuels (slalom) : le coureur encore verrouillé ne bouge pas
						local gap = C.groundGap(ctx, pl)
						if gap then
							worstGap.lo, worstGap.hi = math.min(worstGap.lo, gap), math.max(worstGap.hi, gap)
						end
					end
				end
				if spec.leaveAt and not leftDone and (pilots[spec.leaveAt.pl].s or -1) >= spec.leaveAt.s then
					leftDone = true
					out.leftAtS = pilots[spec.leaveAt.pl].s
					out.leftChar = ctx:character(spec.leaveAt.pl)
					ctx:leave(spec.leaveAt.pl)
				end
			end)
			for _, pl in players do
				C.releaseKeys(ctx, pl)
			end
			local detail = {}
			for _, pl in players do
				local p = pilots[pl]
				table.insert(detail, ("%s s=%.0f lat=%.0f vmax=%.0f glissé=%.0f marché=%.0f"):format(pl.name, p.s or -1, p.lat or 0, p.maxSpeed, p.glided, p.walked))
			end
			ctx:step("tous les coureurs présents franchissent l'arrivée (jugée par le serveur)", okRun, table.concat(detail, " | "))
			for _, pl in players do
				if not pl.left then
					local p = pilots[pl]
					ctx:step(
						("%s : la descente est faite par la glisse (pas par la marche du scénario)"):format(pl.name),
						p.glided > prep.length * 0.7 and p.walked < 40,
						("glissé %.0f, marché %.0f studs"):format(p.glided, p.walked)
					)
				end
			end
			if spec.mode == "slalom" then
				for i, pl in players do
					local e = C.find(logs[pl].RaceState, isPhase("running"), out.from[pl])
					local want = (i - 1) * Cfg.ModeRules.slalom.startInterval
					ctx:step(
						("%s : signal de départ reçu à SON départ (%d s après le premier)"):format(pl.name, want),
						e ~= nil and math.abs(e.t - out.goT - want) < 0.5 and math.abs(e.args[1].goAt - goAt - want) < 0.01,
						e and ("reçu %.1f s après le premier"):format(e.t - out.goT)
					)
				end
			end
			-- un coureur honnête, immobile jusqu'au signal, ne doit jamais être pénalisé pour faux départ
			for _, pl in players do
				local fs = C.find(logs[pl].RaceState, isEvent("false_start"), out.from[pl])
				ctx:step(("%s : aucun faux départ compté"):format(pl.name), fs == nil, fs and ("faux départ à t=%.1f (signal à t≈%.1f)"):format(fs.t, out.goT or -1))
			end
			ctx:step("les coureurs restent au contact du terrain", worstGap.lo > -6 and worstGap.hi < 40, ("écart au sol de %.1f à %.1f studs"):format(worstGap.lo, worstGap.hi))
			-- 5. résultats
			for _, pl in players do
				if not pl.left then
					local e = C.await(ctx, logs[pl].RaceResult, function(p)
						return type(p) == "table" and p.raceId == raceId
					end, Cfg.CloseAfterFirstFinishSeconds + 5, out.fromResult[pl])
					out.results[pl] = e and e.args[1]
					ctx:step(("%s : RaceResult reçu"):format(pl.name), e ~= nil, C.show(e and e.args[1]))
				end
			end
			ctx:run(2)
			out.mark = mark
			out.stats0 = stats0
			out.barrierClosedY = barrierClosedY
			out.pilots = pilots
			out.goAt = goAt
			return out
		end

		-- État résiduel après une course : registre d'activité, attributs de personnage, compteurs du contrôleur.
		local function checkClean(players, out, expectFinished: number)
			for _, pl in players do
				if not pl.left then
					ctx:step(("%s : activité serveur libérée"):format(pl.name), C.activityOf(ctx, pl) == nil, tostring(C.activityOf(ctx, pl)))
					ctx:step(
						("%s : attributs RaceLocked / InRace retirés"):format(pl.name),
						C.charAttr(ctx, pl, "RaceLocked") ~= true and C.charAttr(ctx, pl, "InRace") == nil,
						("RaceLocked=%s InRace=%s"):format(tostring(C.charAttr(ctx, pl, "RaceLocked")), tostring(C.charAttr(ctx, pl, "InRace")))
					)
				end
			end
			local s = svc.stats()
			ctx:step(
				"compteurs du contrôleur : 1 course créée, 1 terminée, aucune annulée",
				s.created - out.stats0.created == 1 and s.finished - out.stats0.finished == 1 and s.cancelled == out.stats0.cancelled,
				("créées +%d, terminées +%d, annulées +%d, récompensées +%d"):format(
					s.created - out.stats0.created,
					s.finished - out.stats0.finished,
					s.cancelled - out.stats0.cancelled,
					s.rewarded - out.stats0.rewarded
				)
			)
			ctx:step("récompenses versées = coureurs classés", s.rewarded - out.stats0.rewarded == expectFinished, ("+%d (attendu %d)"):format(s.rewarded - out.stats0.rewarded, expectFinished))
			local flagged = ctx:warningsSince(out.mark, "[AntiExploit]")
			ctx:step("aucune alerte AntiExploit sur des coureurs honnêtes", #flagged == 0, flagged[1])
		end

		local function checkRewarded(pl, out)
			local after = C.wallet(ctx, pl)
			local text, total = C.walletGain(out.wallet[pl], after)
			ctx:step(("%s : récompense versée au profil"):format(pl.name), total > 0 and out.results[pl] ~= nil and out.results[pl].reward == true, text)
		end

		local baseline = nil

		------------------------------------------------------------------------------------------------------------------
		ctx:section("classique2", "course classique à 2 : inscription, décompte, portillon, points de contrôle, arrivée, récompense, record", function()
			baseline = C.serverCounts(ctx)
			local out = race({ mode = "classic", players = { a, b }, brakeAbove = { [b] = 22 } })
			for _, pl in { a, b } do
				local cps = {}
				for i = out.from[pl], #logs[pl].RaceState do
					local p = logs[pl].RaceState[i].args[1]
					if isEvent("checkpoint")(p) then
						table.insert(cps, p.event.index)
					end
				end
				ctx:step(("%s : points de contrôle validés dans l'ordre (1, 2)"):format(pl.name), #cps == 2 and cps[1] == 1 and cps[2] == 2, table.concat(cps, ","))
				local r = out.results[pl]
				if r then
					ctx:step(
						("%s : classé, temps plausible"):format(pl.name),
						r.status == "finished" and type(r.time) == "number" and r.time > def.medals.gold * Cfg.ParFloorFactor and r.time < 90 and r.runners == 2,
						("rang %s, %.2f s, pénalité %s"):format(tostring(r.rank), r.time or -1, tostring(r.penalty))
					)
					ctx:step(("%s : premier temps = record personnel"):format(pl.name), r.personalBest == true)
				end
				checkRewarded(pl, out)
				local stats = C.profile(ctx, pl, "stats")
				local found = nil
				for k, v in (stats and stats.records) or {} do
					if string.find(tostring(k), TRACK, 1, true) then
						found = C.show(v)
					end
				end
				ctx:step(("%s : record écrit dans le profil (stats.records)"):format(pl.name), found ~= nil, found)
			end
			local ra, rb = out.results[a], out.results[b]
			if ra and rb then
				ctx:step(
					"classement : rangs 1 et 2, le premier a le meilleur temps",
					((ra.rank == 1 and rb.rank == 2 and ra.time <= rb.time) or (rb.rank == 1 and ra.rank == 2 and rb.time <= ra.time)),
					("Alice %s (%.2f), Bruno %s (%.2f)"):format(tostring(ra.rank), ra.time or -1, tostring(rb.rank), rb.time or -1)
				)
				ctx:step("podium transmis (2 classés)", type(ra.podium) == "table" and #ra.podium == 2, C.show(ra.podium))
			end
			ctx:step("podium 3D posé chez le client (PodiumScenery)", C.clientWs(a, "PodiumScenery") ~= nil)
			checkClean({ a, b }, out, 2)
			-- classement global : lecture par la vraie RemoteFunction
			local okB, board = ctx:onClient(a, function()
				local Remotes = E.require(a.peer, Kit.child(a.peer.services.ReplicatedStorage, "Remotes", "Client"))
				return Remotes.get("RequestRaceBoard"):InvokeServer(TRACK, "classic", "all")
			end)
			ctx:step("classement global lisible (RequestRaceBoard)", okB and type(board) == "table" and #board >= 1, okB and C.show(board) or tostring(board))
			ctx:run(14)
			ctx:step("podium 3D retiré après 15 s", C.clientWs(a, "PodiumScenery") == nil)
		end)

		------------------------------------------------------------------------------------------------------------------
		ctx:section("slalom2", "slalom à 2 : départs individuels, portes dans l'ordre, une porte manquée (passage hors ordre) pénalisée", function()
			-- Alice passe toutes les portes (décalage du côté de chaque porte) ; Bruno contourne la porte 2 par l'extérieur puis
			-- franchit la 3 : le serveur doit compter la 2 comme manquée au passage hors ordre de la 3.
			local gates = def.gates
			local function weave(missIndex)
				return function(_, s)
					local best, bestD = nil, math.huge
					for i, g in gates do
						local d = math.abs(g.s - (s + 10))
						if d < bestD then
							best, bestD = i, d
						end
					end
					if not best or s > gates[#gates].s + 4 then
						return 0
					end
					local g = gates[best]
					if best == missIndex then
						return g.offset + (if g.offset > 0 then -1 else 1) * (g.halfWidth + 7) -- hors de la porte, côté intérieur de la piste
					end
					return g.offset * 0.6
				end
			end
			local out = race({ mode = "slalom", players = { a, b }, lateral = { [a] = weave(nil), [b] = weave(2) }, brakeAbove = { [a] = 15, [b] = 15 }, lookahead = 12, maxSeconds = 130 })
			local function gateEvents(pl)
				local passed, missed = {}, {}
				for i = out.from[pl], #logs[pl].RaceState do
					local p = logs[pl].RaceState[i].args[1]
					if isEvent("gate_passed")(p) then
						table.insert(passed, p.event.gate)
					elseif isEvent("gate_missed")(p) then
						table.insert(missed, p.event.gate)
					end
				end
				return passed, missed
			end
			local pa, ma = gateEvents(a)
			-- limite : le pilote suit le tracé à quelques studs près ; il freine (≤ 15 studs/s) pour tenir les portes, et la porte
			-- visée « manquée » est contournée de 7 studs
			ctx:step(
				"Alice : 5 portes franchies dans l'ordre, aucune manquée",
				table.concat(pa, ",") == "1,2,3,4,5" and #ma == 0,
				("franchies %s ; manquées %s"):format(table.concat(pa, ","), table.concat(ma, ","))
			)
			local pb, mb = gateEvents(b)
			ctx:step(
				"Bruno : porte 2 comptée manquée, les 4 autres franchies",
				table.concat(pb, ",") == "1,3,4,5" and table.concat(mb, ",") == "2",
				("franchies %s ; manquées %s"):format(table.concat(pb, ","), table.concat(mb, ","))
			)
			local ra, rb = out.results[a], out.results[b]
			if ra then
				ctx:step("Alice : classée sans pénalité", ra.status == "finished" and ra.penalty == 0, C.show({ status = ra.status, time = ra.time, penalty = ra.penalty, rank = ra.rank }))
			end
			if rb then
				ctx:step(
					("Bruno : classé avec %d s de pénalité (une porte)"):format(Cfg.MissedGatePenalty),
					rb.status == "finished" and rb.penalty == Cfg.MissedGatePenalty,
					C.show({ status = rb.status, time = rb.time, penalty = rb.penalty, rank = rb.rank })
				)
			end
			for _, pl in { a, b } do
				checkRewarded(pl, out)
			end
			checkClean({ a, b }, out, 2)
		end)

		------------------------------------------------------------------------------------------------------------------
		local c, d
		ctx:section("quatre", "course classique à 4 ; un coureur quitte le serveur entre deux points de contrôle", function()
			c = ctx:join(1003, "Chloé")
			d = ctx:join(1004, "David")
			local ok = ctx:waitFor(function()
				return ctx:pos(c) ~= nil and ctx:pos(d) ~= nil and ctx:grounded(c) and ctx:grounded(d)
			end, 60)
			ctx:step("les 2 arrivants ont un personnage posé", ok)
			ctx:run(10)
			listen(c)
			listen(d)
			local cp1, cp2 = def.checkpoints[1].s, def.checkpoints[2].s
			local out = race({
				mode = "classic",
				players = { a, b, c, d },
				lateral = {
					[a] = function()
						return -6
					end,
					[b] = function()
						return -2
					end,
					[c] = function()
						return 2
					end,
					[d] = function()
						return 6
					end,
				},
				leaveAt = { pl = d, s = (cp1 + cp2) / 2 },
			})
			ctx:step("David a quitté entre le point de contrôle 1 et le 2", out.leftAtS ~= nil and out.leftAtS > cp1 and out.leftAtS < cp2, tostring(out.leftAtS))
			local cpD = C.count(logs[d].RaceState, isEvent("checkpoint"), out.from[d])
			ctx:step("David avait validé le point de contrôle 1 avant de partir", cpD == 1, tostring(cpD))
			ctx:step("serveur : personnage du partant détruit", out.leftChar == nil or rawget(out.leftChar, "_par") == nil)
			ctx:step("serveur : activité du partant libérée", svc.activity():current("1004") == nil, tostring(svc.activity():current("1004")))
			local ranks = {}
			for _, pl in { a, b, c } do
				local r = out.results[pl]
				if r then
					ctx:step(
						("%s : classé (4 inscrits, podium de 3)"):format(pl.name),
						r.status == "finished" and r.runners == 4 and type(r.podium) == "table" and #r.podium == 3,
						C.show({ rank = r.rank, time = r.time, runners = r.runners, podium = r.podium and #r.podium })
					)
					table.insert(ranks, tostring(r.rank))
					checkRewarded(pl, out)
				end
			end
			table.sort(ranks)
			ctx:step("rangs 1, 2, 3 attribués aux trois arrivants", table.concat(ranks, ",") == "1,2,3", table.concat(ranks, ","))
			ctx:step("le partant ne reçoit aucun résultat", #logs[d].RaceResult == 0, tostring(#logs[d].RaceResult))
			checkClean({ a, b, c }, out, 3)
			ctx:step("la course s'est terminée sans attendre le délai de clôture", (out.results[a] ~= nil), "")
			local n = #E.IMPL.Players.GetPlayers(ctx.server.services.Players)
			ctx:step("serveur : 3 joueurs restants", n == 3, tostring(n))
		end)

		------------------------------------------------------------------------------------------------------------------
		ctx:section("residu", "aucun état résiduel après 3 courses (connexions, tâches, instances serveur)", function()
			ctx:leave(c)
			ctx:run(12)
			local now = C.serverCounts(ctx)
			local s = svc.stats()
			ctx:step("3 courses créées, 3 terminées", s.created == 3 and s.finished == 3, C.show(s))
			ctx:step("connexions serveur revenues au niveau d'avant les courses (2 joueurs)", now.conn <= baseline.conn + 4, ("%d → %d"):format(baseline.conn, now.conn))
			ctx:step("tâches serveur en attente stables", now.tasks <= baseline.tasks + 4, ("%d → %d"):format(baseline.tasks, now.tasks))
			-- mesuré : 2 joueurs restés skis aux pieds = 2 dossiers GlisseEquipment de 17 instances (34) ; au-delà, c’est une fuite
			ctx:step("instances serveur stables", now.instances <= baseline.instances + 40, ("%d → %d"):format(baseline.instances, now.instances))
			ctx:step("aucun WaitForChild bloqué", #Kit.M.blockedWaits(ctx.w) == 0, table.concat(Kit.M.blockedWaits(ctx.w), " | "))
			local _ = { I, P }
		end)

		ctx:section("fermeture", "tous quittent, BindToClose (classements vidés)", function()
			for _, pl in table.clone(ctx.players) do
				ctx:leave(pl)
			end
			ctx:run(3)
			Kit.M.close(ctx.w)
		end)
	end,
}
