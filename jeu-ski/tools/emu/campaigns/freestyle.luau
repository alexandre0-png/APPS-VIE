--!nocheck
-- Campagne « freestyle » : sessions libres au snowpark (zone « le_park ») à travers les vrais scripts, à 2 joueurs.
-- Les joueurs descendent le park par la vraie glisse (touches tenues) : tremplins, rails, boîtes. Figures (vrille : touche
-- « figure » + virage en l'air ; saisie : touche F + remote GlisseTrickGrab émise par le client), grinds et combos sont mesurés
-- par le serveur (FreestyleService / FreestyleValidator) à partir de la position et de l'orientation du personnage.
local Kit = require("../kit")
local C = require("../lib/competitions")
local E, I, P = Kit.E, Kit.I, Kit.P
local CFrame = C.CFrame

local TRACK = "snowpark_lepark"

return {
	id = "freestyle",
	title = "Freestyle libre : entrée en zone, sauts, vrilles, saisies, grinds sur rail et boîte, combos, résultat, récompense, triche",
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
		-- Pilotage des figures : en l'air (écart au sol > airHeight) → touche figure + virage (vrille) et saisie ; au sol → rien.
		local function tricksEach(pilots, diag)
			return function()
				for _, p in pilots do
					local pl = p.pl
					if not pl.left and not p.stopped then
						local gap = C.groundGap(ctx, pl) or 0
						local air = gap > fc.airHeight + 0.6
						diag[pl] = diag[pl] or { maxGap = 0, airTicks = 0 }
						diag[pl].maxGap = math.max(diag[pl].maxGap, gap)
						if air then
							diag[pl].airTicks += 1
						end
						ctx:key(pl, "LeftShift", air and p.spin ~= false)
						ctx:key(pl, "F", air and p.grab == true)
						if air and p.spin ~= false then
							ctx:key(pl, "D", true)
							ctx:key(pl, "A", false)
						end
						-- impulsion de saut sur la rampe des tremplins
						local jump = false
						for _, f in def.features or {} do
							if f.kind == "tabletop" and p.s and p.s > f.s - (f.rampLength or 18) and p.s < f.s and math.abs(p.lat or 99) < (f.halfWidth or 10) then
								jump = true
							end
						end
						ctx:key(pl, "Space", jump and not air)
					end
				end
			end
		end
		local function placeAtStart(pl, lat)
			local pt = TrackKit.worldPoint(prep, 4, lat)
			ctx:placeOnGround(pl, pt.x, pt.z)
		end

		------------------------------------------------------------------------------------------------------------------
		ctx:section("libre2", "session libre à 2 : entrée en zone, sauts, vrilles, saisie, grinds rail et boîte, combos, résultat et récompense", function()
			local wallet0 = { [a] = C.wallet(ctx, a), [b] = C.wallet(ctx, b) }
			placeAtStart(a, -3)
			placeAtStart(b, 5)
			ctx:run(1.5)
			-- Alice : tremplin 1, boîte 1, rail 2, tremplin 3, rail 4. Bruno : rail 1, tremplin 2, rail 3, boîte 2.
			local pa = C.newPilot(a, TrackKit, prep, { lateral = line({ { 60, 0 }, { 120, 0 }, { 165, 9 }, { 300, 9 }, { 318, 0 }, { 400, 0 }, { 460, 8 }, { 521, 8 } }), lookahead = 14 })
			local pb = C.newPilot(b, TrackKit, prep, { lateral = line({ { 60, 5 }, { 140, -9 }, { 182, -9 }, { 200, 0 }, { 262, 0 }, { 300, -9 }, { 330, -9 }, { 395, 0 }, { 521, 0 } }), lookahead = 14 })
			pa.grab, pb.grab = true, false
			local diag = {}
			local each = tricksEach({ pa, pb }, diag)
			local entered = {}
			local okRun = C.pilotRun(ctx, { pa, pb }, function()
				for _, pl in { a, b } do
					if not entered[pl] and live(pl) ~= nil then
						entered[pl] = ctx.w.now
					end
				end
				return (pa.s or 0) > prep.length + 30 and (pb.s or 0) > prep.length + 30
			end, 120, each)
			for _, pl in { a, b } do
				C.releaseKeys(ctx, pl)
			end
			ctx:step("les deux descendent tout le park par la glisse", okRun, ("Alice s=%.0f (glissé %.0f, marché %.0f, vmax %.0f), Bruno s=%.0f (glissé %.0f, marché %.0f, vmax %.0f)"):format(pa.s or -1, pa.glided, pa.walked, pa.maxSpeed, pb.s or -1, pb.glided, pb.walked, pb.maxSpeed))
			for _, pl in { a, b } do
				ctx:step(("%s : session freestyle ouverte par le serveur à l'entrée en zone"):format(pl.name), entered[pl] ~= nil)
				local d = diag[pl] or { maxGap = 0, airTicks = 0 }
				ctx:step(("%s : phases en l'air observées"):format(pl.name), d.airTicks > 0, ("hauteur max %.1f studs, %d pas en l'air"):format(d.maxGap, d.airTicks))
				local list = landedOf(pl)
				ctx:step(("%s : figures validées par le serveur"):format(pl.name), #list > 0, ("%d : %s"):format(#list, describe(list)))
				if list[1] then
					ctx:step(("%s : détail de la première figure"):format(pl.name), true, C.show(list[1]))
				end
			end
			for _, pl in { a, b } do
				local e = C.await(ctx, logs[pl].FreestyleResult, function(p)
					return type(p) == "table"
				end, fc.idleEndSeconds + 6)
				ctx:step(("%s : FreestyleResult reçu à la sortie de zone"):format(pl.name), e ~= nil, C.show(e and e.args[1]))
			end
			ctx:run(1)
			for _, s in summaries do
				ctx:step(("résumé serveur de %s"):format(s.key), true, C.show(s.summary, 1) .. " | plan " .. C.show(s.plan))
			end
			for _, pl in { a, b } do
				local text = C.walletGain(wallet0[pl], C.wallet(ctx, pl))
				ctx:step(("%s : portefeuille"):format(pl.name), true, text)
			end
			local _ = { E, I, P, CFrame }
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
