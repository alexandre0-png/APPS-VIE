--!nocheck
-- Campagne « course_abus » : ce que le serveur doit REFUSER ou NETTOYER autour d'une course.
-- Il n'existe aucune remote « porte » ou « arrivée » (le serveur juge sur la position du personnage) : les abus possibles sont
-- donc (1) des remotes d'inscription malformées, répétées ou tirées à contresens, (2) un client qui bouge avant le signal
-- (« trop tôt »), (3) un client qui écrit lui-même sa position près de l'arrivée (« trop loin »), (4) un joueur non inscrit qui
-- descend la piste pendant la course. S'y ajoutent : inscription seule annulée, départ du serveur pendant le décompte.
local Kit = require("../kit")
local C = require("../lib/competitions")
local E, I, P = Kit.E, Kit.I, Kit.P
local Vector3, CFrame = C.Vector3, C.CFrame

local TRACK = "verte_petitpas"

return {
	id = "course_abus",
	title = "Courses : refus serveur, faux départ, téléportation, non-inscrit, départ pendant le décompte",
	-- os.clock au rythme du temps de jeu (serveur non saturé) : voir tools/emu/services.luau, option virtualClock
	boot = { virtualClock = true },
	run = function(ctx)
		local a = ctx:join(1001, "Alice")
		local b = ctx:join(1002, "Bruno")
		local c = ctx:join(1003, "Chloé")
		ctx:ready()

		local TrackKit = ctx:smod("ReplicatedStorage", "Shared", "TrackKit")
		local Tracks = ctx:smod("ReplicatedStorage", "Config", "Tracks")
		local Cfg = ctx:smod("ReplicatedStorage", "Config", "Competitions").Race
		local svc = C.raceService(ctx)
		local def = Tracks.get(TRACK)
		local prep = TrackKit.prepare(def)
		local finishPt = TrackKit.pointAt(prep, prep.length)

		local logs = {}
		local function listen(pl)
			logs[pl] = C.listenAll(ctx, pl, { "RaceState", "RaceResult", "Notify" })
		end
		listen(a)
		listen(b)
		listen(c)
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
		local function notified(pl, key, from)
			return C.find(logs[pl].Notify, function(p)
				return p == key
			end, from) ~= nil
		end
		local function hrpOfClient(pl)
			local char = ctx:character(pl)
			local seen = char and pl.client.map[char]
			return seen and I.FindFirstChild(seen, "HumanoidRootPart")
		end
		-- Un client modifié écrit lui-même la position de son personnage (il en est propriétaire réseau) pendant `seconds`.
		local function clientWritesPosition(pl, x, y, z, seconds)
			local w = ctx.w
			local tEnd = w.now + seconds
			while w.now < tEnd do
				ctx:onClient(pl, function()
					local hrp = hrpOfClient(pl)
					if hrp then
						hrp.CFrame = CFrame.new(x, y, z)
					end
				end)
				ctx:run(w.dt)
			end
		end

		------------------------------------------------------------------------------------------------------------------
		ctx:section("refus", "inscriptions refusées : arguments invalides, piste inconnue, double inscription, remote à contresens", function()
			local mark = ctx:mark()
			local s0 = table.clone(svc.stats())
			local n0 = #logs[a].Notify + 1
			local r0 = #logs[a].RaceState
			-- arguments malformés : rejetés par le RemoteRouter avant tout gestionnaire
			ctx:fireRaw(a, "RaceJoin", 12345, "classic")
			ctx:fireRaw(a, "RaceJoin", TRACK, "turbo")
			ctx:run(4) -- un jeton du seau (3 / 10 s) se recharge
			ctx:fireRaw(a, "RaceJoin", string.rep("x", 200), "classic")
			ctx:run(1)
			local invalid = ctx:warningsSince(mark, "invalidArgs")
			ctx:step(
				"3 RaceJoin malformés signalés à l'anti-triche (invalidArgs)",
				#invalid == 3,
				("%d alerte(s) : %s"):format(#invalid, table.concat(ctx:warningsSince(mark, "AntiExploit"), " | "))
			)
			ctx:step("aucune inscription créée par un RaceJoin malformé", C.activityOf(ctx, a) == nil and #logs[a].RaceState == r0)
			-- remote serveur → client tirée par le client (faux résultat)
			local mark2 = ctx:mark()
			ctx:fireRaw(a, "RaceResult", { rank = 1, time = 1, status = "finished", reward = true })
			ctx:fireRaw(a, "RaceState", { phase = "event", event = { type = "finish", time = 1 } })
			ctx:run(1)
			local s2c = ctx:warningsSince(mark2, "remote serveur->client appelée par le client")
			ctx:step("RaceResult / RaceState tirées par le client : refusées et signalées", #s2c == 2, tostring(#s2c))
			ctx:step("un faux RaceResult du client n'est renvoyé à personne", #logs[a].RaceResult == 0 and #logs[b].RaceResult == 0)
			-- piste inconnue : refus motivé
			ctx:run(11) -- le seau du RemoteRouter (3 RaceJoin / 10 s) se remplit de nouveau
			ctx:fire(a, "RaceJoin", "piste_qui_n_existe_pas", "classic")
			ctx:run(1)
			ctx:step(
				"piste inconnue : refus notifié (race.error.unknown_track)",
				notified(a, "race.error.unknown_track", n0),
				C.show(logs[a].Notify[#logs[a].Notify] and logs[a].Notify[#logs[a].Notify].args[1])
			)
			-- RaceLeave sans être inscrit : sans effet
			ctx:fire(a, "RaceLeave")
			ctx:run(1.6)
			-- inscription valable puis double inscription
			ctx:fire(a, "RaceJoin", TRACK, "classic")
			ctx:run(2)
			ctx:step("inscription valable acceptée", C.activityOf(ctx, a) == "race" and C.find(logs[a].RaceState, isPhase("lobby"), r0 + 1) ~= nil)
			ctx:fire(a, "RaceJoin", TRACK, "slalom")
			ctx:run(1)
			ctx:step("deuxième inscription refusée (race.error.already_in_race)", notified(a, "race.error.already_in_race", n0))
			-- abandon au lobby : la course vide est supprimée
			ctx:fire(a, "RaceLeave")
			ctx:run(1)
			ctx:step("abandon au lobby : activité libérée", C.activityOf(ctx, a) == nil, tostring(C.activityOf(ctx, a)))
			ctx:run(Cfg.LobbySeconds + 2)
			local s1 = svc.stats()
			ctx:step("la course vide n'a jamais démarré (aucune terminée, aucune récompense)", s1.finished == s0.finished and s1.rewarded == s0.rewarded and #logs[a].RaceResult == 0, C.show(s1))
			ctx:step("le joueur n'a pas été expulsé pour ces refus", not a.left and ctx:character(a) ~= nil and #(ctx.w.kicks or {}) == 0)
		end)

		------------------------------------------------------------------------------------------------------------------
		ctx:section("seul", "cross à un seul inscrit : annulation propre à la fin du lobby", function()
			local s0 = table.clone(svc.stats())
			local from = #logs[a].RaceState + 1
			ctx:fire(a, "RaceJoin", TRACK, "cross")
			local e = C.await(ctx, logs[a].RaceState, isPhase("cancelled"), Cfg.LobbySeconds + 5, from)
			ctx:step("course annulée faute de coureurs (RaceState cancelled)", e ~= nil)
			ctx:run(1)
			local s1 = svc.stats()
			ctx:step("compteur d'annulation +1, aucune course terminée", s1.cancelled - s0.cancelled == 1 and s1.finished == s0.finished, C.show(s1))
			ctx:step("activité libérée, joueur non verrouillé", C.activityOf(ctx, a) == nil and C.charAttr(ctx, a, "RaceLocked") ~= true)
			local pos = ctx:pos(a)
			ctx:step("le joueur n'a pas été déplacé", pos ~= nil and Kit.dist2(pos, { X = TrackKit.pointAt(prep, 0).x, Z = TrackKit.pointAt(prep, 0).z }) > 100)
		end)

		------------------------------------------------------------------------------------------------------------------
		ctx:section("decompte", "un inscrit quitte le serveur pendant le décompte ; l'autre part, abandonne, tout est libéré", function()
			local s0 = table.clone(svc.stats())
			local fromA, fromRes = #logs[a].RaceState + 1, #logs[a].RaceResult + 1
			ctx:fire(a, "RaceJoin", TRACK, "classic")
			ctx:run(0.5)
			ctx:fire(b, "RaceJoin", TRACK, "classic")
			local cd = C.await(ctx, logs[a].RaceState, isPhase("countdown"), Cfg.LobbySeconds + 4, fromA)
			ctx:step("décompte lancé pour 2 coureurs", cd ~= nil and cd.args[1].runners == 2, C.show(cd and cd.args[1]))
			ctx:run(1.5)
			ctx:step("Bruno verrouillé sur la ligne avant de partir", C.charAttr(ctx, b, "RaceLocked") == true)
			local charB = ctx:character(b)
			ctx:leave(b) -- quitte le serveur à 3,5 s du signal
			ctx:run(1)
			ctx:step("serveur : personnage du partant détruit", charB == nil or rawget(charB, "_par") == nil)
			ctx:step("serveur : activité du partant libérée", svc.activity():current("1002") == nil, tostring(svc.activity():current("1002")))
			local go = C.await(ctx, logs[a].RaceState, isPhase("running"), Cfg.CountdownSeconds + 2, fromA)
			ctx:step("Alice reçoit quand même le signal de départ", go ~= nil)
			ctx:run(0.5)
			ctx:step("Alice déverrouillée au signal", C.charAttr(ctx, a, "RaceLocked") ~= true and C.charAttr(ctx, a, "InRace") == true)
			-- Alice abandonne (vraie remote) : plus aucun coureur actif, la course se clôt tout de suite
			ctx:fire(a, "RaceLeave")
			ctx:run(3)
			ctx:step("abandon : activité libérée, attribut InRace retiré", C.activityOf(ctx, a) == nil and C.charAttr(ctx, a, "InRace") == nil)
			local s1 = svc.stats()
			ctx:step("la course est close (terminée +1), aucune récompense", s1.finished - s0.finished == 1 and s1.rewarded == s0.rewarded, C.show(s1))
			local res = logs[a].RaceResult[fromRes] and logs[a].RaceResult[fromRes].args[1]
			ctx:step(
				"résultat de l'abandon : non classé (dnf), sans récompense ni record",
				res == nil or (res.status == "dnf" and res.reward ~= true and res.personalBest ~= true and res.rank == nil),
				C.show(res)
			)
			-- le partant revient : rien ne reste de son inscription
			b = ctx:join(1002, "Bruno")
			local ok = ctx:waitFor(function()
				return ctx:pos(b) ~= nil and ctx:grounded(b)
			end, 60)
			ctx:step("Bruno revient : personnage posé", ok)
			ctx:run(8)
			listen(b)
			ctx:step("Bruno revenu : ni verrou, ni activité, ni course", C.charAttr(ctx, b, "RaceLocked") ~= true and C.charAttr(ctx, b, "InRace") == nil and C.activityOf(ctx, b) == nil)
		end)

		------------------------------------------------------------------------------------------------------------------
		ctx:section("triche", "faux départ (trop tôt), position écrite près de l'arrivée (trop loin), non-inscrit sur la piste", function()
			local s0 = table.clone(svc.stats())
			local from = { [a] = #logs[a].RaceState + 1, [b] = #logs[b].RaceState + 1 }
			local fromRes = { [a] = #logs[a].RaceResult + 1, [b] = #logs[b].RaceResult + 1 }
			ctx:fire(a, "RaceJoin", TRACK, "classic")
			ctx:run(0.5)
			ctx:fire(b, "RaceJoin", TRACK, "classic")
			local cd = C.await(ctx, logs[a].RaceState, isPhase("countdown"), Cfg.LobbySeconds + 4, from[a])
			ctx:step("décompte lancé (Alice et Bruno)", cd ~= nil and cd.args[1].runners == 2, C.show(cd and cd.args[1]))
			-- Chloé (non inscrite) est posée au départ de la même piste (placement serveur déclaré, AntiExploit.reposition). Posée
			-- après l'attente du lobby : la pente l'emporterait sinon jusqu'en bas pendant ces 20 secondes.
			local st = TrackKit.worldPoint(prep, 2, 9)
			ctx:placeOnGround(c, st.x, st.z, "go_to_start")
			ctx:run(1.3) -- les deux sont vus sur la ligne par le serveur
			local pc = ctx:pos(c)
			ctx:step("Chloé (non inscrite) est au départ de la piste", pc ~= nil and Kit.dist2(pc, { X = TrackKit.pointAt(prep, 0).x, Z = TrackKit.pointAt(prep, 0).z }) < 80, pc and tostring(pc))
			-- TROP TÔT : le client d'Alice ignore le verrou et avance de 12 studs avant le signal
			local pa = ctx:pos(a)
			local t1 = TrackKit.pointAt(prep, 14)
			local ahead = TrackKit.worldPoint(prep, 14, -2)
			clientWritesPosition(a, ahead.x, pa.Y, ahead.z, 1.0)
			local fs = C.find(logs[a].RaceState, isEvent("false_start"), from[a])
			ctx:step("Alice bouge avant le signal : faux départ compté par le serveur", fs ~= nil, fs and C.show(fs.args[1].event))
			local go = C.await(ctx, logs[a].RaceState, isPhase("running"), Cfg.CountdownSeconds + 2, from[a])
			ctx:step("signal de départ", go ~= nil)
			-- TROP LOIN : le client de Bruno écrit sa position à 10 studs de l'arrivée, juste après le signal
			local markTp = ctx:mark()
			local near = TrackKit.worldPoint(prep, prep.length - 10, 0)
			local tTp = ctx.w.now
			clientWritesPosition(b, near.x, finishPt.y + 3, near.z, 0.8)
			-- puis tout le monde descend normalement (Chloé aussi, sans être inscrite)
			local pilots = {
				[a] = C.newPilot(a, TrackKit, prep, {
					lateral = function()
						return -5
					end,
				}),
				[b] = C.newPilot(b, TrackKit, prep, {
					lateral = function()
						return 0
					end,
				}),
				[c] = C.newPilot(c, TrackKit, prep, {
					lateral = function()
						return 6
					end,
				}),
			}
			local done = {}
			local okRun = C.pilotRun(ctx, { pilots[a], pilots[b], pilots[c] }, function()
				for _, pl in { a, b } do
					if not done[pl] then
						local e = C.find(logs[pl].RaceState, function(p)
							return isEvent("finish")(p) or isEvent("dq")(p)
						end, from[pl])
						if e then
							done[pl] = e
							C.pilotStop(ctx, pilots[pl])
						else
							return false
						end
					end
				end
				return (pilots[c].s or 0) > prep.length + 6
			end, 100)
			for _, pl in { a, b, c } do
				C.releaseKeys(ctx, pl)
			end
			ctx:step(
				"Alice et Bruno terminent ou sont disqualifiés ; Chloé franchit l'arrivée",
				okRun,
				("Alice s=%.0f, Bruno s=%.0f, Chloé s=%.0f (glissé %.0f, marché %.0f)"):format(pilots[a].s or -1, pilots[b].s or -1, pilots[c].s or -1, pilots[c].glided, pilots[c].walked)
			)
			local results = {}
			for _, pl in { a, b } do
				local e = C.await(ctx, logs[pl].RaceResult, function(p)
					return type(p) == "table"
				end, Cfg.CloseAfterFirstFinishSeconds + 5, fromRes[pl])
				results[pl] = e and e.args[1]
				ctx:step(("%s : RaceResult reçu"):format(pl.name), e ~= nil, C.show(e and e.args[1]))
			end
			ctx:run(2)
			local ra, rb = results[a], results[b]
			if ra then
				ctx:step(
					("Alice : pénalité de faux départ (%d s) dans le temps final, ou disqualifiée"):format(Cfg.FalseStartPenalty),
					(ra.status == "finished" and ra.penalty == Cfg.FalseStartPenalty) or ra.status == "dq",
					C.show({ status = ra.status, reason = ra.reason, time = ra.time, penalty = ra.penalty })
				)
			end
			-- la téléportation ne doit créditer ni point de contrôle ni arrivée
			local early = C.find(logs[b].RaceState, function(p, e)
				return (isEvent("finish")(p) or isEvent("checkpoint")(p)) and e.t < tTp + 2.5
			end, from[b])
			ctx:step("Bruno : aucune arrivée ni point de contrôle crédité par la position écrite", early == nil, early and C.show(early.args[1].event))
			local corrected = ctx:warningsSince(markTp, "[AntiExploit] Bruno")
			ctx:step("Bruno : écart signalé par l'anti-triche (recalage de position)", #corrected >= 1, corrected[1])
			if rb then
				local minTime = def.medals.gold * Cfg.ParFloorFactor
				ctx:step(
					"Bruno : disqualifié, ou classé seulement avec un temps physiquement possible",
					rb.status == "dq" or (rb.status == "finished" and rb.time >= minTime),
					C.show({ status = rb.status, reason = rb.reason, time = rb.time, penalty = rb.penalty, reward = rb.reward })
				)
				ctx:step(
					"Bruno disqualifié : aucune récompense de course, aucun record",
					rb.status ~= "dq" or (rb.reward ~= true and rb.personalBest ~= true and rb.rank == nil),
					C.show({ reward = rb.reward, personalBest = rb.personalBest, rank = rb.rank })
				)
			end
			-- non-inscrit : aucune trace de la course
			ctx:step("Chloé (non inscrite) : aucun RaceState, aucun RaceResult", #logs[c].RaceState == 0 and #logs[c].RaceResult == 0, ("%d / %d"):format(#logs[c].RaceState, #logs[c].RaceResult))
			local s1 = svc.stats()
			local classed = 0
			for _, r in { ra, rb } do
				if r and r.status == "finished" then
					classed += 1
				end
			end
			ctx:step(
				"récompenses de course versées = coureurs inscrits et classés seulement",
				s1.rewarded - s0.rewarded == classed,
				("+%d pour %d classé(s)"):format(s1.rewarded - s0.rewarded, classed)
			)
			for _, pl in { a, b } do
				ctx:step(
					("%s : activité libérée, attributs retirés"):format(pl.name),
					C.activityOf(ctx, pl) == nil and C.charAttr(ctx, pl, "RaceLocked") ~= true and C.charAttr(ctx, pl, "InRace") == nil
				)
			end
			local _ = { t1, E, P, Vector3 }
		end)

		ctx:section("fermeture", "tous quittent, BindToClose", function()
			for _, pl in table.clone(ctx.players) do
				ctx:leave(pl)
			end
			ctx:run(3)
			Kit.M.close(ctx.w)
		end)
	end,
}
