--!nocheck
-- Campagne « freestyle » : sessions libres au snowpark (zone « le_park ») à travers les vrais scripts, à 2 joueurs.
-- Les joueurs descendent le park par la vraie glisse (touches tenues) : tremplins, rails, boîtes. Figures (vrille : touche
-- « figure » + virage en l'air ; saisie : touche F + remote GlisseTrickGrab émise par le client), grinds et combos sont mesurés
-- par le serveur (FreestyleService / FreestyleValidator) à partir de la position et de l'orientation du personnage.
local Kit = require("../kit")
local C = require("../lib/competitions")
local J = require("../lib/joueur")
local E, I, P = Kit.E, Kit.I, Kit.P
local CFrame = C.CFrame

local TRACK = "snowpark_lepark"

return {
	id = "freestyle",
	title = "Freestyle libre : entrée en zone, sauts, vrilles, saisies, grinds sur rail et boîte, combos, résultat, récompense, triche",
	-- os.clock au rythme du temps de jeu (serveur non saturé) : voir tools/emu/services.luau, option virtualClock
	boot = { virtualClock = true },
	run = function(ctx)
		local a = ctx:join(1001, "Alice")
		local b = ctx:join(1002, "Bruno")
		ctx:ready()

		local TrackKit = ctx:smod("ReplicatedStorage", "Shared", "TrackKit")
		local Tracks = ctx:smod("ReplicatedStorage", "Config", "Tracks")
		local GlisseConfig = ctx:smod("ReplicatedStorage", "Modules", "Glisse", "GlisseConfig")
		local Api = ctx:smod("ServerScriptService", "Glisse", "FreestyleApi")
		local fc = GlisseConfig.freestyle
		local def = Tracks.get(TRACK)
		local prep = TrackKit.prepare(def)

		local logs = {}
		for _, pl in { a, b } do
			logs[pl] = C.listenAll(ctx, pl, { "FreestyleResult", "FreestyleState", "Notify" })
		end
		-- observation serveur : figures validées et résumés de session
		local landed, summaries = {}, {}
		ctx:onServer(function()
			Api.trickLanded:connect(function(player, trick)
				table.insert(landed, { key = tostring(player.UserId), t = ctx.w.now, trick = trick })
			end)
			Api.sessionFinished:connect(function(player, summary, plan)
				table.insert(summaries, { key = tostring(player.UserId), t = ctx.w.now, summary = summary, plan = plan })
			end)
		end)
		-- observation : journal des événements du validateur serveur (décollages, réceptions, rejets, grinds), par joueur.
		-- L'enveloppe ne change rien au résultat (mêmes arguments, même retour).
		local Validator = ctx:smod("ServerScriptService", "Glisse", "FreestyleValidator")
		local vlog, runOwner = {}, {}
		do
			-- dernier ajustement parabolique (accélération verticale, résidu, nombre d'échantillons) : explique un rejet « ballistic »
			local fit = Validator.fitParabola
			local lastFit = nil
			Validator.fitParabola = function(ts, ys)
				local result = table.pack(fit(ts, ys))
				local accel, residual = result[1], result[2]
				local rows = {}
				for i = 1, #ts do
					rows[i] = ("%.2f:%.1f"):format(ts[i] - ts[1], ys[i] - ys[1])
				end
				lastFit = ("accélération %.0f, résidu %.2f, %d points, hauteurs %s"):format(accel or 0 / 0, residual or 0 / 0, #ts, table.concat(rows, " "))
				return table.unpack(result, 1, result.n)
			end
			local inner = Validator.runPush
			Validator.runPush = function(run, s)
				local phase = run.tracker.phase
				local events = inner(run, s)
				if #events > 0 then
					local owner = runOwner[run]
					if not owner then
						local best = math.huge
						for _, pl in ctx.players do
							local pos = ctx:pos(pl)
							if pos then
								local dd = (pos.X - s.x) ^ 2 + (pos.Z - s.z) ^ 2
								if dd < best then
									best, owner = dd, C.key(pl)
								end
							end
						end
						runOwner[run] = owner
					end
					for _, e in events do
						table.insert(
							vlog,
							{ key = owner, t = ctx.w.now, e = e, x = s.x, z = s.z, fit = if e.type == "rejected" then lastFit else nil, yaw = phase and phase.airYaw, dur = phase and s.t - phase.t0 }
						)
					end
				end
				return events
			end
		end
		local function vlogOf(pl, from)
			local out = {}
			for i = from or 1, #vlog do
				local v = vlog[i]
				if v.key == C.key(pl) then
					local e = v.e
					local sAt = TrackKit.project(prep, v.x, v.z).s
					local extra = ""
					if e.air then
						extra = (" air=%.2fs vrille=%.0f° salto=%.0f° qualité=%.2f saisie=%s"):format(
							e.air.airTime,
							math.deg(e.air.airYaw),
							math.deg(e.air.airFlip),
							e.air.quality,
							tostring(e.air.grab)
						)
					elseif e.type == "crash" and v.yaw then
						extra = (" après %.2f s de vol, lacet %.0f°, %s"):format(v.dur, math.deg(v.yaw), if e.serverDetected then "réception jugée par le serveur" else "chute côté joueur")
					elseif e.reason then
						extra = (" %s (%s)"):format(tostring(e.reason), tostring(v.fit))
					elseif e.duration then
						extra = (" %s %.2fs"):format(tostring(e.kind), e.duration)
					end
					if e.type == "crash" and i > 1 and vlog[i - 1].key == v.key and vlog[i - 1].e.type == "crash" then
						continue -- état de chute répété à chaque échantillon : une seule ligne
					end
					table.insert(out, ("[s=%.0f %s%s]"):format(sAt, tostring(e.type), extra))
				end
			end
			return table.concat(out, " ")
		end
		local function live(pl)
			return Api.getLive(pl.sp)
		end
		local function landedOf(pl, from)
			local out = {}
			for i = from or 1, #landed do
				if landed[i].key == C.key(pl) then
					table.insert(out, landed[i].trick)
				end
			end
			return out
		end
		local function describe(list)
			local names = {}
			for _, t in list do
				table.insert(names, ("%s(%s)"):format(tostring(t.name or t.kind or t.id or "?"), tostring(t.points or t.score or "")))
			end
			return table.concat(names, ", ")
		end

		-- Lignes dans le park : { s, décalage latéral }. Entre deux repères, le décalage visé est interpolé.
		local function line(points)
			return function(s)
				if s <= points[1][1] then
					return points[1][2]
				end
				for i = 2, #points do
					if s <= points[i][1] then
						local p0, p1 = points[i - 1], points[i]
						local f = (s - p0[1]) / math.max(p1[1] - p0[1], 1e-3)
						return p0[2] + (p1[2] - p0[2]) * f
					end
				end
				return points[#points][2]
			end
		end
		local function placeAtStart(pl, lat)
			local pt = TrackKit.worldPoint(prep, 4, lat)
			ctx:placeOnGround(pl, pt.x, pt.z, "go_to_start")
		end

		local function hrpOfClient(pl)
			local char = ctx:character(pl)
			local seen = char and pl.client.map[char]
			return seen and I.FindFirstChild(seen, "HumanoidRootPart")
		end
		local function rejectedOf(pl, from)
			local out = {}
			for i = from or 1, #vlog do
				local v = vlog[i]
				if v.key == C.key(pl) and v.e.type == "rejected" then
					out[v.e.reason] = (out[v.e.reason] or 0) + 1
				end
			end
			return out
		end
		local function lastSummary(pl, from)
			for i = #summaries, from or 1, -1 do
				if summaries[i].key == C.key(pl) then
					return summaries[i]
				end
			end
			return nil
		end
		-- Descente du park par les pilotes donnés ; `brake(p)` peut imposer un plafond de vitesse par tronçon.
		local function descend(pilots, diag, stopWhen, brake)
			local each = C.parkEach(ctx, def, pilots, diag, fc.airHeight)
			local ok = C.pilotRun(ctx, pilots, function()
				for _, p in pilots do
					if brake then
						p.brakeAbove = brake(p)
					end
				end
				return stopWhen()
			end, 90, each, 0.05)
			for _, p in pilots do
				C.releaseKeys(ctx, p.pl)
			end
			return ok
		end

		------------------------------------------------------------------------------------------------------------------
		ctx:section("libre2", "session libre à 2 : entrée en zone, ollies sur les tremplins, saisies, vrille, boîte, score serveur, résultat, récompense", function()
			local mark = ctx:mark()
			local wallet0 = { [a] = C.wallet(ctx, a), [b] = C.wallet(ctx, b) }
			placeAtStart(a, 0)
			placeAtStart(b, 9)
			ctx:run(1.5)
			-- Bruno passe à la planche (touche 2) : lui seul peut poser un 180 en switch
			J.keyTap(ctx, b, "Two")
			ctx:run(0.4)
			-- Alice (axe de la piste) : ollie chargé + saisie tenue jusqu'à la réception sur les 3 tremplins.
			-- Bruno : bord droit, boîte 1 abordée au ralenti, puis demi-tour 180 (planche, réception en switch) sur le tremplin 3.
			local pa = C.newPilot(a, TrackKit, prep, { lateral = line({ { 0, 0 }, { 521, 0 } }), lookahead = 30 })
			local pb = C.newPilot(b, TrackKit, prep, { lateral = line({ { 0, 9 }, { 205, 9 }, { 300, 0 }, { 521, 0 } }), lookahead = 30 })
			pa.jumps, pa.grabAt = { jump1 = true, jump2 = true, jump3 = true }, { jump1 = true, jump2 = true, jump3 = true }
			pb.jumps, pb.spinAt, pb.grinds = { jump3 = true }, { jump3 = 0.5 }, { box1 = true }
			pb.noAlign = true -- réception en switch : le corps n'est pas ramené face à la pente
			-- le changement d'équipement a clos une première session vide : seuls les résultats suivants comptent
			local fromRes = { [a] = #logs[a].FreestyleResult + 1, [b] = #logs[b].FreestyleResult + 1 }
			ctx:step("Bruno est en planche", C.charAttr(ctx, b, "GlisseDiscipline") == "snowboard", tostring(C.charAttr(ctx, b, "GlisseDiscipline")))
			local diag = {}
			local entered = {}
			local okRun = descend({ pa, pb }, diag, function()
				for _, pl in { a, b } do
					if not entered[pl] and live(pl) ~= nil then
						entered[pl] = ctx.w.now
					end
				end
				return (pa.s or 0) > prep.length + 30 and (pb.s or 0) > prep.length + 30
			end, function(p)
				return if p == pb and (p.s or 0) > 150 and (p.s or 0) < 192 then 26 else nil
			end)
			ctx:step(
				"les deux descendent tout le park par la glisse",
				okRun,
				("Alice s=%.0f (glissé %.0f, marché %.0f, vmax %.0f), Bruno s=%.0f (glissé %.0f, marché %.0f, vmax %.0f)"):format(
					pa.s or -1,
					pa.glided,
					pa.walked,
					pa.maxSpeed,
					pb.s or -1,
					pb.glided,
					pb.walked,
					pb.maxSpeed
				)
			)
			for _, pl in { a, b } do
				ctx:step(("%s : session freestyle ouverte par le serveur à l'entrée en zone"):format(pl.name), entered[pl] ~= nil)
				local d = diag[pl] or { maxGap = 0, airTicks = 0, spins = 0, hops = 0, calls = {} }
				ctx:step(
					("%s : phases en l'air observées"):format(pl.name),
					d.airTicks > 0,
					("hauteur max %.1f studs, %d pas en l'air, %d vrille(s) tentée(s), appels avant rail/boîte : %s"):format(d.maxGap, d.airTicks, d.spins, table.concat(d.calls or {}, " ; "))
				)
				ctx:step(("%s : journal du validateur serveur"):format(pl.name), true, vlogOf(pl))
			end
			local results = {}
			for _, pl in { a, b } do
				local e = C.await(ctx, logs[pl].FreestyleResult, function(p)
					return type(p) == "table"
				end, fc.idleEndSeconds + 6, fromRes[pl])
				results[pl] = e and e.args[1]
				ctx:step(("%s : FreestyleResult reçu %d s après la sortie de zone"):format(pl.name, fc.idleEndSeconds), e ~= nil, C.show(e and e.args[1]))
			end
			ctx:run(1)
			local la, lb = landedOf(a), landedOf(b)
			ctx:step("Alice : figures validées par le serveur (grand saut + saisie)", #la >= 1, ("%d : %s"):format(#la, describe(la)))
			local grabbed = 0
			for _, t in la do
				if t.grab ~= nil then
					grabbed += 1
				end
			end
			ctx:step(
				"Alice : saisie tenue jusqu'à la réception comptée par le serveur dans au moins une figure",
				grabbed >= 1,
				("%d figure(s) avec saisie ; détail %s"):format(grabbed, C.show(la[1]))
			)
			local spun = false
			for _, t in lb do
				if (t.spin or 0) >= 180 then
					spun = true
				end
			end
			ctx:step("Bruno (planche) : demi-tour 180 validé par le serveur", spun, ("%d : %s"):format(#lb, describe(lb)))
			for _, pl in { a, b } do
				local sm = lastSummary(pl)
				local r = results[pl]
				if sm and r then
					ctx:step(
						("%s : le résultat envoyé au client = le résumé mesuré par le serveur"):format(pl.name),
						r.score == sm.summary.score and r.tricks == sm.summary.tricksLanded and r.combos == sm.summary.combosBanked and r.bestCombo == sm.summary.bestCombo,
						("score %s, figures %s, combos %s, meilleur combo %s ; durée %.0f s, rejets %s"):format(
							tostring(sm.summary.score),
							tostring(sm.summary.tricksLanded),
							tostring(sm.summary.combosBanked),
							tostring(sm.summary.bestCombo),
							sm.summary.durationSec,
							C.show(sm.summary.rejected)
						)
					)
					local sum = 0
					for _, t in landedOf(pl) do
						sum += t.points or 0
					end
					ctx:step(
						("%s : score ≥ somme des figures validées (multiplicateur de combo), sous le plafond de session"):format(pl.name),
						sm.summary.score >= sum and sm.summary.score <= GlisseConfig.tricks.maxRunScore,
						("somme %d, score %d"):format(sum, sm.summary.score)
					)
					local due = sm.plan ~= nil
					local text, total = C.walletGain(wallet0[pl], C.wallet(ctx, pl))
					ctx:step(
						("%s : récompense %s (seuils : %d points, %d s)"):format(pl.name, if due then "versée" else "non due", fc.minRewardScore, fc.minRunSeconds),
						r.rewarded == due and ((due and total > 0) or (not due and text == "aucun changement")),
						("rewarded=%s, portefeuille : %s"):format(tostring(r.rewarded), text)
					)
				else
					ctx:step(("%s : résumé serveur et résultat disponibles"):format(pl.name), false)
				end
			end
			local sa = lastSummary(a)
			ctx:step(
				"au moins une session récompensée (Alice)",
				sa ~= nil and sa.plan ~= nil and results[a] ~= nil and results[a].rewarded == true,
				sa and ("score %s"):format(tostring(sa.summary.score))
			)
			local flags = ctx:warningsSince(mark, "[AntiExploit]")
			ctx:step("aucun joueur honnête signalé à l'anti-triche pendant la descente", #flags == 0, ("%d alerte(s) : %s"):format(#flags, tostring(flags[1])))
		end)

		------------------------------------------------------------------------------------------------------------------
		ctx:section("depart", "deuxième descente : un joueur quitte le serveur en pleine session ; anti-enchaînement pour l'autre", function()
			local mark = ctx:mark()
			local nSum, nRes = #summaries + 1, #logs[a].FreestyleResult + 1
			local walletA = C.wallet(ctx, a)
			placeAtStart(a, 0)
			placeAtStart(b, 9)
			ctx:run(1.5)
			local pa = C.newPilot(a, TrackKit, prep, { lateral = line({ { 0, 0 }, { 521, 0 } }), lookahead = 30 })
			local pb = C.newPilot(b, TrackKit, prep, { lateral = line({ { 0, 9 }, { 521, 9 } }), lookahead = 30 })
			pa.jumps, pa.grabAt = { jump1 = true, jump2 = true, jump3 = true }, { jump2 = true, jump3 = true }
			local leftAt, hadSession = nil, false
			local charB = ctx:character(b)
			local okRun = descend({ pa, pb }, {}, function()
				if not leftAt and (pb.s or 0) > 215 then
					hadSession = live(b) ~= nil
					leftAt = pb.s
					C.pilotStop(ctx, pb)
					ctx:leave(b) -- quitte le serveur en pleine session (sur le tremplin 2)
				end
				return (pa.s or 0) > prep.length + 30
			end)
			ctx:step("Alice termine la descente ; Bruno a quitté le serveur en pleine session", okRun and leftAt ~= nil and hadSession, ("Bruno parti à s=%.0f"):format(leftAt or -1))
			ctx:step("serveur : personnage du partant détruit, plus de session freestyle pour lui", (charB == nil or rawget(charB, "_par") == nil) and Api.getLive(b.sp) == nil)
			local e = C.await(ctx, logs[a].FreestyleResult, function(p)
				return type(p) == "table"
			end, fc.idleEndSeconds + 6, nRes)
			ctx:step("Alice : FreestyleResult de la deuxième descente", e ~= nil, C.show(e and e.args[1]))
			ctx:run(1)
			ctx:step("aucun résumé ni récompense pour le joueur parti", lastSummary(b, nSum) == nil)
			local text = C.walletGain(walletA, C.wallet(ctx, a))
			local r = e and e.args[1]
			ctx:step(
				"anti-enchaînement : deuxième session d'affilée non récompensée (délai annoncé au client)",
				r ~= nil and r.rewarded == false and (r.score < fc.minRewardScore or (r.cooldownSec or 0) > 0) and text == "aucun changement",
				("cooldownSec=%s, score=%s, portefeuille : %s"):format(tostring(r and r.cooldownSec), tostring(r and r.score), text)
			)
			ctx:step("aucune erreur ni alerte au départ du joueur", #ctx:warningsSince(mark, "[Freestyle]") == 0, tostring(ctx:warningsSince(mark, "[Freestyle]")[1]))
			b = ctx:join(1002, "Bruno")
			local ok = ctx:waitFor(function()
				return ctx:pos(b) ~= nil and ctx:grounded(b)
			end, 60)
			ctx:step("Bruno revient : personnage posé, aucune session en cours", ok and Api.getLive(b.sp) == nil)
			ctx:run(6)
			logs[b] = C.listenAll(ctx, b, { "FreestyleResult", "FreestyleState", "Notify" })
		end)

		------------------------------------------------------------------------------------------------------------------
		ctx:section("triche", "score impossible : saisies déclarées en rafale, rotation et vol écrits par le client → rien n'est compté", function()
			local nSum, nV = #summaries + 1, #vlog + 1
			local nRes = #logs[b].FreestyleResult + 1
			local walletB = C.wallet(ctx, b)
			placeAtStart(b, 9)
			ctx:run(1.5)
			local pb = C.newPilot(b, TrackKit, prep, { lateral = line({ { 0, 9 }, { 521, 9 } }), lookahead = 30 })
			-- 1) descente jusqu'au milieu du park ; au sol, le client déclare des saisies en rafale (seule valeur déclarative)
			local mark = ctx:mark()
			local declared = 0
			descend({ pb }, {}, function()
				if (pb.s or 0) > 30 and declared < 12 and live(b) ~= nil then
					declared += 1
					ctx:fire(b, "GlisseTrickGrab", "method", 3)
				end
				return (pb.s or 0) > 170
			end)
			ctx:fireRaw(b, "GlisseTrickGrab", "method", 99)
			ctx:fireRaw(b, "GlisseTrickGrab", "superman", 1)
			ctx:fireRaw(b, "FreestyleResult", { score = 99999, tricks = 50, combos = 9, bestCombo = 99999, rewarded = true })
			ctx:run(0.5)
			local lv = live(b)
			ctx:step(
				"12 saisies déclarées au sol + une saisie inconnue + un maintien de 99 s : score serveur inchangé",
				lv ~= nil and lv.score == 0 and lv.combo == 0 and lv.tricksLanded == 0,
				C.show(lv)
			)
			ctx:step(
				"arguments hors bornes et remote serveur→client tirée par le client : signalés",
				#ctx:warningsSince(mark, "invalidArgs") >= 1 and #ctx:warningsSince(mark, "remote serveur->client appelée par le client") == 1,
				("%d invalidArgs"):format(#ctx:warningsSince(mark, "invalidArgs"))
			)
			-- 2) le client écrit lui-même un vol stationnaire de 2,5 s à 14 studs du sol en tournant à 4 tours par seconde
			local pos = ctx:pos(b)
			local w = ctx.w
			local t0 = w.now
			while w.now - t0 < 2.5 do
				local ang = (w.now - t0) * 8 * math.pi
				ctx:onClient(b, function()
					local hrp = hrpOfClient(b)
					if hrp then
						hrp.CFrame = CFrame.new(pos.X, pos.Y + 14, pos.Z) * CFrame.Angles(0, ang, 0)
					end
				end)
				ctx:run(w.dt)
			end
			ctx:run(1.5)
			-- 3) il termine la descente normalement et sort de la zone
			descend({ pb }, {}, function()
				return (pb.s or 0) > prep.length + 30
			end)
			local e = C.await(ctx, logs[b].FreestyleResult, function(p)
				return type(p) == "table"
			end, fc.idleEndSeconds + 6, nRes)
			ctx:run(1)
			local sm = lastSummary(b, nSum)
			local rej = rejectedOf(b, nV)
			ctx:step(
				"le vol et la rotation écrits par le client sont rejetés par le validateur serveur",
				(rej.spin_rate or 0) + (rej.ballistic or 0) + (rej.air_too_long or 0) >= 1,
				("rejets %s ; journal %s"):format(C.show(rej), vlogOf(b, nV))
			)
			ctx:step("la triche est signalée à l'anti-triche (freestyle:*)", #ctx:warningsSince(mark, "freestyle:") >= 1, tostring(ctx:warningsSince(mark, "freestyle:")[1]))
			local honest = 0
			for _, t in landedOf(b, 1) do
				honest += t.points or 0
			end
			local r = e and e.args[1]
			ctx:step(
				"résultat du tricheur : aucun point tiré de la triche, aucune récompense",
				r ~= nil and sm ~= nil and r.score == sm.summary.score and r.score < fc.minRewardScore and r.rewarded == false,
				C.show(r)
			)
			ctx:step("résumé serveur : figures suspectes comptées", sm ~= nil and (sm.summary.suspicious or 0) >= 1, sm and C.show(sm.summary.rejected))
			local text = C.walletGain(walletB, C.wallet(ctx, b))
			ctx:step("portefeuille du tricheur inchangé", text == "aucun changement", text)
			ctx:step("le tricheur n'est pas expulsé (figure refusée, pas de sanction automatique)", not b.left and #(w.kicks or {}) == 0)
			local _ = honest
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
