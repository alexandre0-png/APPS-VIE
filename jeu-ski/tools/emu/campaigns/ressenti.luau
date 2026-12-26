--!nocheck
-- Campagne « ressenti » : contre-revue du commit « racine exacte » (ac24727) par exécution, avec un joueur R15 complet.
-- Ce qu'elle prouve : à chaque image, UN seul module écrit chaque articulation (Motor6D.Transform / C0 / C1) et la racine
-- (HumanoidRootPart.CFrame), à pied, en emote, en remontée, en descente et pendant les figures ; les passations d'un système
-- à l'autre ne laissent aucune articulation hors de sa pose de repos ; le serveur lit exactement la racine écrite par le
-- client ; les sauts honnêtes au snowpark sont validés par le serveur sans alerte.
-- Ce qu'elle ne prouve pas : l'ordre réel entre l'Animator de Roblox et les scripts (l'émulateur ne calcule pas les poses
-- des AnimationTrack) ni l'aspect des poses : à juger dans Studio.
local roblox = require("@lune/roblox")
local process = require("@lune/process")
local Kit = require("../kit")
local J = require("../lib/joueur")
local E, I, P = Kit.E, Kit.I, Kit.P
local Vector3 = roblox.Vector3

local function errText(ctx, mark)
	local out = {}
	for _, e in ctx:errorsSince(mark) do
		table.insert(out, tostring(e))
	end
	return J.short(out, 3)
end

return {
	id = "ressenti",
	title = "contre-revue ac24727 : un seul écrivain par articulation, racine lue par le serveur, figures honnêtes",
	boot = { clockSansCpu = true }, -- horloge des scripts = temps virtuel (voir services.luau, os.clock)
	run = function(ctx)
		J.trace(ctx)
		local a = ctx:join(4001, "Nora")
		ctx:ready()
		local verbose = ctx.opts.verbose

		local function notHandover(key: string): boolean
			return not string.find(key, "HumanoidRootPart%.CFrame : LiftClient puis GlisseClient$")
		end
		local function writers(when: string)
			local lines = J.traceDoubles(ctx, notHandover)
			ctx:step(("un seul module écrit chaque articulation et la racine, à chaque image (%s)"):format(when), #lines == 0, J.short(lines, 8))
			if verbose then
				for _, l in J.traceTotals(ctx) do
					print("       [écritures] " .. when .. " — " .. l)
				end
			end
		end

		J.section(ctx, "pied", "à pied : marche, saut, arrêt", function()
			local mark = ctx:mark()
			J.traceReset(ctx)
			local p0 = ctx:pos(a)
			ctx:step("marche de 20 studs", ctx:walk(a, p0.X + 16, p0.Z + 12, 16, 12))
			ctx:run(1.5)
			local d = J.poseDefects(ctx, a)
			ctx:step("pose sans défaut détectable", #d == 0, J.short(d))
			writers("à pied")
			ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0, errText(ctx, mark))
		end)

		J.section(ctx, "emote", "emote puis reprise de l'animation à pied", function()
			local mark = ctx:mark()
			J.traceReset(ctx)
			local sc = ctx:character(a)
			ctx:fire(a, "PlayEmote", 1)
			local played = ctx:waitFor(function()
				local id = I.GetAttribute(sc, "SkiEmote")
				return type(id) == "string" and id ~= ""
			end, 2)
			ctx:step("le serveur publie l'emote", played)
			ctx:run(0.8)
			local dev = J.maxTransform(ctx, a)
			ctx:step("le corps est animé pendant l'emote", dev > 0.05, ("écart max %.2f"):format(dev))
			-- marcher interrompt l'emote : passation emote → à pied
			local p0 = ctx:pos(a)
			ctx:walk(a, p0.X + 10, p0.Z, 16, 4)
			local ended = ctx:waitFor(function()
				return I.GetAttribute(sc, "SkiEmote") == ""
			end, 4)
			ctx:step("la marche interrompt l'emote (décision du serveur)", ended, tostring(I.GetAttribute(sc, "SkiEmote")))
			ctx:run(1)
			writers("emote puis marche")
			ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0, errText(ctx, mark))
		end)

		J.section(ctx, "remontee", "remontée : passation à pied → siège → glisse", function()
			local mark = ctx:mark()
			J.traceReset(ctx)
			local def, pad, prompt = J.pickLift(ctx, ctx:pos(a))
			ctx:step("une remontée libre d'accès existe", def ~= nil and prompt ~= nil)
			if not (def and prompt) then
				return
			end
			ctx:step("marche jusqu'au socle", J.walkToLift(ctx, a, pad))
			local okT, why = ctx:prompt(a, prompt)
			ctx:step("invite « Monter » déclenchée", okT, why)
			if okT then
				local top = Vector3.new(def.top.x, def.top.y, def.top.z)
				local length = (top - Vector3.new(def.bottom.x, def.bottom.y, def.bottom.z)).Magnitude
				local reached = ctx:waitFor(function()
					local p = ctx:pos(a)
					return p ~= nil and Kit.dist2(p, top) < 40 and I.GetAttribute(a.sp, "OnLift") ~= true
				end, length / math.max(def.speed or 5, 1) + 60)
				ctx:step("arrivée en gare haute", reached, tostring(ctx:pos(a)))
				ctx:run(2)
			end
			writers("remontée")
			local handover = J.traceDoubles(ctx, function(k)
				return not notHandover(k)
			end)
			ctx:step(
				"fin de remontée : au plus une image de passation LiftClient → GlisseClient sur la racine",
				#handover <= 1 and (handover[1] == nil or string.find(handover[1], " 1 image", 1, true) ~= nil),
				J.short(handover)
			)
			ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0, errText(ctx, mark))
		end)

		J.section(ctx, "descente", "descente à ski : racine écrite par le client = racine lue par le serveur", function()
			local mark = ctx:mark()
			J.traceReset(ctx)
			local def = J.pickTrack(ctx, nil, "verte_sousbois")
			local okG, why, p0 = J.goToStart(ctx, a, def)
			ctx:step("« Aller au départ » de " .. def.id, okG, why)
			if not okG then
				return
			end
			J.key(a, "W", true)
			local sc = ctx:character(a)
			local worstPos, worstRot, n = 0, 0, 0
			local defects = {}
			for i = 1, 600 do
				ctx:run(1 / 30)
				if i == 150 then
					J.key(a, "A", true)
				elseif i == 240 then
					J.key(a, "A", false)
					J.key(a, "D", true)
				elseif i == 330 then
					J.key(a, "D", false)
				end
				-- la copie serveur de la racine suit celle du client propriétaire (réplication de la physique, sans latence ici)
				local sroot = I.FindFirstChild(sc, "HumanoidRootPart")
				local croot = a.client.map[sroot]
				if sroot and croot then
					local rel = P(croot).CFrame:ToObjectSpace(P(sroot).CFrame)
					local _, angle = rel:ToAxisAngle()
					worstPos, worstRot = math.max(worstPos, rel.Position.Magnitude), math.max(worstRot, math.abs(angle))
					n += 1
				end
				if i % 15 == 0 then
					for _, d in J.poseDefects(ctx, a) do
						if #defects < 6 then
							table.insert(defects, d)
						end
					end
				end
			end
			J.key(a, "W", false)
			local p1 = ctx:pos(a)
			ctx:step(
				"la glisse descend (≥ 150 studs, altitude en baisse)",
				p1 ~= nil and Kit.dist2(p1, p0) >= 150 and p1.Y < p0.Y - 10,
				p1 and ("%.0f studs, altitude %.0f → %.0f"):format(Kit.dist2(p1, p0), p0.Y, p1.Y) or ""
			)
			ctx:step(
				"le serveur lit la racine écrite par le client (écart ≤ 1 image de déplacement)",
				n > 500 and worstRot < 0.35 and worstPos < 6,
				("%d images comparées, écart max %.2f studs et %.3f rad"):format(n, worstPos, worstRot)
			)
			ctx:step("aucune pose cassée pendant la descente", #defects == 0, J.short(defects))
			local flagged = ctx:warningsSince(mark, "AntiExploit")
			ctx:step("aucune alerte AntiExploit", #flagged == 0, flagged[1] or "")
			writers("descente à ski")
			ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0, errText(ctx, mark))
		end)

		J.section(ctx, "figures", "snowpark : sauts honnêtes validés par le serveur, sans alerte", function()
			local mark = ctx:mark()
			J.traceReset(ctx)
			local park = J.pickTrack(ctx, nil, nil, true)
			ctx:step("un snowpark existe", park ~= nil)
			if not park then
				return
			end
			ctx:step("profil au niveau de la licence du snowpark (mise en état par Economy.grant)", J.unlockTrack(ctx, a, park.id))
			local okG, why = J.goToStart(ctx, a, park)
			ctx:step("« Aller au départ » du snowpark", okG, why)
			if not okG then
				return
			end
			local Api = ctx:smod("ServerScriptService", "Glisse", "FreestyleApi")
			local Validator = ctx:smod("ServerScriptService", "Glisse", "FreestyleValidator")
			local GConfig = ctx:smod("ReplicatedStorage", "Modules", "Glisse", "GlisseConfig")
			local landed = {}
			local conn = Api.trickLanded:connect(function(_, trick)
				table.insert(landed, ("%d pts rotation %d salto %d%s"):format(trick.points, trick.spin, trick.flips, trick.grab and " grab " .. trick.grab or ""))
			end)
			-- Observation : chaque phase en l'air jugée par le VRAI validateur du serveur (son ajustement parabolique est écouté,
			-- pas remplacé) : nombre d'échantillons, durée, accélération verticale ajustée, résidu.
			local phases = {}
			local realFit = Validator.fitParabola
			Validator.fitParabola = function(ts, ys)
				local accel, residual, slope, mid = realFit(ts, ys)
				local last = phases[#phases]
				if not (last and last.t == ctx.w.now) then -- (les contrôles suivants du validateur refont le même ajustement)
					table.insert(phases, { n = #ts, T = ts[#ts] - ts[1], accel = accel, residual = residual, t = ctx.w.now, line = 0 })
				end
				return accel, residual, slope, mid
			end
			local realVel, realLine = Validator.fitVelocityAt, Validator.lineResidual
			Validator.fitVelocityAt = function(ts, ys, t0)
				local v = realVel(ts, ys, t0)
				local last = phases[#phases]
				if last then
					last.vy0 = v
				end
				return v
			end
			Validator.lineResidual = function(ts, xs)
				local r = realLine(ts, xs)
				local last = phases[#phases]
				if last then
					last.line = math.max(last.line, r)
				end
				return r
			end
			local rejected = {}
			local realPush = Validator.runPush
			Validator.runPush = function(run, smp)
				local events = realPush(run, smp)
				if process.env.EMU_DEBUG_VOL and smp.groundY and (smp.y - smp.groundY > 0.6 or #events > 0) then
					local cc = ctx:character(a)
					print(
						("       [éch] t=%.2f pieds %.1f %.2f %.1f sol %.2f hauteur %.2f pente %.2f état client %s rail %s %s"):format(
							smp.t,
							smp.x,
							smp.y,
							smp.z,
							smp.groundY,
							smp.y - smp.groundY,
							smp.groundPitch or 0 / 0,
							tostring(cc and I.GetAttribute(cc, "GlisseState")),
							tostring(smp.rail and smp.rail.id),
							events[1] and events[1].type or ""
						)
					)
				end
				for _, e in events do
					if e.type == "rejected" then
						table.insert(rejected, ("%s à t=%.1f"):format(tostring(e.reason), ctx.w.now))
					end
				end
				return events
			end
			J.key(a, "W", true)
			local speedMax = 0
			local function tick()
				local p0 = ctx:pos(a)
				ctx:run(1 / 30)
				local p1 = ctx:pos(a)
				if p0 and p1 then
					speedMax = math.max(speedMax, (p1 - p0).Magnitude * 30)
				end
			end
			-- 3 passages de 2 sauts (le snowpark est court : après deux sauts le joueur en sort). Saut 1 : ollie droit. Saut 2 :
			-- ollie chargé + rotation (Maj + virage tenus du décollage à la réception ; « avant » relâché, sinon c'est un salto).
			for pass = 1, 3 do
				if pass > 1 then
					J.key(a, "W", false)
					local okP = J.goToStart(ctx, a, park)
					if not okP then
						break
					end
					J.key(a, "W", true)
				end
				for jump = 1, 2 do
					for _ = 1, 60 do
						tick()
					end
					local spin = jump == 2
					if spin then
						J.key(a, "W", false)
					end
					J.key(a, "Space", true)
					for _ = 1, 15 do
						tick()
					end
					if spin then
						J.key(a, "LeftShift", true)
						J.key(a, if pass % 2 == 0 then "A" else "D", true)
					end
					J.key(a, "Space", false)
					for _ = 1, 13 do
						tick()
					end
					J.key(a, "LeftShift", false)
					J.key(a, "A", false)
					J.key(a, "D", false)
					J.key(a, "W", true)
					for _ = 1, 15 do
						tick()
					end
				end
			end
			J.key(a, "W", false)
			ctx:run(2)
			conn.disconnect()
			Validator.fitParabola, Validator.runPush = realFit, realPush
			Validator.fitVelocityAt, Validator.lineResidual = realVel, realLine
			local G = GConfig.world.gravity
			local lines = {}
			for i, ph in phases do
				local line = ("vol %d à t=%.1f : %d échantillons, %.2f s, accélération %.1f (gravité %.0f), résidu %.2f, vitesse verticale au décollage %.1f, écart à la droite %.2f"):format(
					i,
					ph.t,
					ph.n,
					ph.T,
					ph.accel or 0 / 0,
					-G,
					ph.residual or 0 / 0,
					ph.vy0 or 0 / 0,
					ph.line
				)
				table.insert(lines, line)
				if verbose then
					print("       [vol] " .. line)
				end
			end
			ctx:step("des vols ont été jugés par le serveur", #phases >= 3, ("%d vol(s), vitesse max %.0f studs/s"):format(#phases, speedMax))
			ctx:step("aucun vol honnête rejeté par le validateur", #rejected == 0, ("%d rejet(s) : %s ; %s"):format(#rejected, J.short(rejected, 4), J.short(lines, 8)))
			local live = Api.getLive(a.sp)
			ctx:step(
				"au moins une figure validée par le serveur",
				#landed >= 1,
				("%d figure(s) : %s ; en direct : %s"):format(#landed, J.short(landed, 4), live and tostring(live.score) or "aucune session")
			)
			local flagged = ctx:warningsSince(mark, "AntiExploit")
			ctx:step("aucune alerte AntiExploit sur un joueur honnête", #flagged == 0, ("%d alerte(s) ; %s"):format(#flagged, flagged[1] or ""))
			writers("figures")
			ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0, errText(ctx, mark))
		end)

		J.section(ctx, "retour", "déchausser : passation glisse → à pied sans pose figée", function()
			local mark = ctx:mark()
			J.traceReset(ctx)
			J.keyTap(ctx, a, "G")
			ctx:run(1.2)
			ctx:step("le joueur est à pied (attribut Ski_Riding du client)", I.GetAttribute(a.peer.localPlayer, "Ski_Riding") == false, tostring(I.GetAttribute(a.peer.localPlayer, "Ski_Riding")))
			writers("déchaussage")
			-- une pose figée = des articulations hors repos que plus personne n'écrit
			J.traceReset(ctx)
			ctx:run(0.5)
			local dev, joint = J.maxTransform(ctx, a)
			local alive = #J.traceTotals(ctx, a.name) > 0
			ctx:step(
				"aucune pose figée : les articulations sont au repos ou encore pilotées par l'animation à pied",
				dev < 0.02 or alive,
				("écart %.2f sur %s, écrivains : %s"):format(dev, tostring(joint), J.short(J.traceTotals(ctx, a.name), 2))
			)
			ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0, errText(ctx, mark))
		end)
	end,
}
