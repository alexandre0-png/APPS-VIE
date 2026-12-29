--!nocheck
-- Campagne « r6 » : un joueur R6 (6 pièces, RootJoint) et un joueur R15 SANS Motor6D « Root » (LowerTorso soudé à la racine).
-- Ce qu'elle prouve : démarrage, marche, remontée, descente par la vraie physique, figures de freestyle, emotes et tenues
-- tournent sans erreur sur ces avatars ; aucune articulation absente n'est écrite ; aucune pose cassée détectable (valeur non
-- finie, pièce loin du corps, tête couchée sur l'épaule) ; à chaque image un seul module écrit chaque articulation.
-- Ce qu'elle ne prouve pas : l'aspect réel des poses (les angles sont calculés, pas regardés) : à juger dans Studio.
local roblox = require("@lune/roblox")
local Kit = require("../kit")
local J = require("../lib/joueur")
local C = require("../lib/competitions")
local E, I, P, M = Kit.E, Kit.I, Kit.P, Kit.M
local Vector3, Enum = roblox.Vector3, Kit.E.Enum

local function errText(ctx, mark)
	local out = {}
	for _, e in ctx:errorsSince(mark) do
		table.insert(out, tostring(e))
	end
	return J.short(out, 3)
end

return {
	id = "r6",
	title = "avatar R6 et avatar sans Motor6D Root",
	boot = { clockSansCpu = true }, -- horloge des scripts = temps virtuel (voir services.luau, os.clock)
	run = function(ctx)
		local T = J.trace(ctx)
		local a = ctx:join(3001, "Rémi", { rig = "R6" })
		local b = ctx:join(3002, "Sacha", { rig = "R15-sans-root" })
		ctx:ready()
		local both = { a, b }

		local function clientChar(pl)
			local sc = ctx:character(pl)
			return sc and pl.client.map[sc]
		end
		-- Posture R6 en glisse, dans le repère de la racine : jambes d'aplomb, pieds à leur hauteur de repos (-3), buste penché vers
		-- l'avant (la tête passe devant les hanches), bras décollés du corps. Retourne les mesures, ou nil hors R6.
		local function r6Posture(pl)
			local cc = clientChar(pl)
			local root, torso = cc and I.FindFirstChild(cc, "HumanoidRootPart"), cc and I.FindFirstChild(cc, "Torso")
			if not (root and torso) then
				return nil
			end
			local inv = E.partCF(root):Inverse()
			local out = { leg = 0, foot = 0, lean = 0, arm = math.huge }
			for _, side in { "Left", "Right" } do
				local leg = inv * E.partCF(I.FindFirstChild(cc, side .. " Leg"))
				out.leg = math.max(out.leg, math.deg(math.acos(math.clamp(leg.UpVector.Y, -1, 1))))
				out.foot = math.max(out.foot, math.abs((leg * Vector3.new(0, -1, 0)).Y + 3))
				local arm = E.partCF(torso):Inverse() * E.partCF(I.FindFirstChild(cc, side .. " Arm"))
				out.arm = math.min(out.arm, math.deg(math.acos(math.clamp(arm.UpVector.Y, -1, 1))))
			end
			local up = (inv * E.partCF(torso)).UpVector
			out.lean = math.deg(math.atan2(-up.Z, up.Y)) -- > 0 : vers l'avant (-Z)
			return out
		end
		local function poseStep(pl, when: string)
			local d = J.poseDefects(ctx, pl)
			ctx:step(("%s : pose sans défaut détectable (%s)"):format(pl.name, when), #d == 0, J.short(d))
			local tilt, why = J.headTilt(ctx, pl)
			ctx:step(("%s : tête droite sur le buste (%s)"):format(pl.name, when), tilt < 40, ("%.0f° %s"):format(tilt, why or ""))
		end
		-- Passation admise : en fin de remontée, LiftClient écrit sa dernière position puis la glisse se replace à la sortie
		-- imposée par le serveur, dans la même image et dans cet ordre (LiftClient n'écrit plus ensuite).
		local function notHandover(key: string): boolean
			return not string.find(key, "HumanoidRootPart%.CFrame : LiftClient puis GlisseClient$")
		end
		local function doublesStep(when: string)
			local lines = J.traceDoubles(ctx, notHandover)
			ctx:step(("un seul module écrit chaque articulation et la racine, à chaque image (%s)"):format(when), #lines == 0, J.short(lines, 6))
		end

		J.section(ctx, "avatars", "les deux avatars démarrent : rig attendu, interface, aucune erreur", function()
			local mark = ctx:mark()
			local ra, rb = clientChar(a), clientChar(b)
			local ha = ra and I.FindFirstChildOfClass(ra, "Humanoid")
			ctx:step(
				"Rémi : Humanoid.RigType = R6, Torso présent, pas de LowerTorso",
				ha ~= nil and P(ha).RigType == Enum.HumanoidRigType.R6 and I.FindFirstChild(ra, "Torso") ~= nil and I.FindFirstChild(ra, "LowerTorso") == nil
			)
			local rootMotor = false
			if rb then
				E.forDescendants(rb, function(d)
					if (rawget(d, "_c") == "Motor6D" or rawget(d, "_c") == "AnimationConstraint") and P(d).Name == "Root" then
						rootMotor = true
					end
				end)
			end
			ctx:step("Sacha : R15 sans Motor6D « Root »", rb ~= nil and I.FindFirstChild(rb, "LowerTorso") ~= nil and not rootMotor)
			for _, pl in both do
				local gui = ctx:gui(pl)
				ctx:step(pl.name .. " : interface construite", gui ~= nil and #rawget(gui, "_ch") > 0)
				poseStep(pl, "au repos")
			end
			ctx:step("aucun WaitForChild bloqué", #M.blockedWaits(ctx.w) == 0, table.concat(M.blockedWaits(ctx.w), " | "))
			ctx:step("aucune erreur de script depuis le démarrage", #ctx.w.errors == 0, #ctx.w.errors > 0 and tostring(ctx.w.errors[1].msg) or "")
			local _ = mark
		end)

		J.section(ctx, "marche", "marche au village", function()
			local mark = ctx:mark()
			J.traceReset(ctx)
			for _, pl in both do
				local p0 = ctx:pos(pl)
				local ok = ctx:walk(pl, p0.X + 14, p0.Z + 10, 16, 12)
				ctx:step(pl.name .. " : marche de 17 studs", ok, tostring(ctx:pos(pl)))
				poseStep(pl, "en marche")
			end
			ctx:run(1)
			doublesStep("marche")
			ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0, errText(ctx, mark))
		end)

		J.section(ctx, "emotes", "emote de départ par la vraie remote : joué, animé, arrêté proprement", function()
			local mark = ctx:mark()
			J.traceReset(ctx)
			for _, pl in both do
				local sc = ctx:character(pl)
				ctx:fire(pl, "PlayEmote", 1)
				local played = ctx:waitFor(function()
					local id = I.GetAttribute(sc, "SkiEmote")
					return type(id) == "string" and id ~= ""
				end, 2)
				ctx:step(pl.name .. " : le serveur publie l'emote (attribut SkiEmote)", played, tostring(I.GetAttribute(sc, "SkiEmote")))
				ctx:run(0.8)
				local dev, joint = J.maxTransform(ctx, pl)
				ctx:step(pl.name .. " : le corps est animé pendant l'emote (au moins une articulation écrite)", dev > 0.05, ("écart max %.2f sur %s"):format(dev, tostring(joint)))
				poseStep(pl, "pendant l'emote")
				local ended = ctx:waitFor(function()
					return I.GetAttribute(sc, "SkiEmote") == ""
				end, 6)
				ctx:run(0.6)
				local rest = J.maxTransform(ctx, pl)
				ctx:step(pl.name .. " : fin de l'emote, articulations revenues au repos", ended and rest < 0.02, ("écart restant %.3f"):format(rest))
			end
			doublesStep("emotes")
			ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0, errText(ctx, mark))
		end)

		J.section(ctx, "tenues", "tenues : enregistrer puis appliquer par les vraies remotes", function()
			local mark = ctx:mark()
			for _, pl in both do
				local ok, saved, applied = ctx:onClient(pl, function()
					local Remotes = E.require(pl.peer, Kit.child(pl.peer.services.ReplicatedStorage, "Remotes", "Client"))
					local s = Remotes.get("SaveOutfit"):InvokeServer(1)
					local r = Remotes.get("ApplyOutfit"):InvokeServer(1)
					return s, r
				end)
				ctx:step(
					pl.name .. " : SaveOutfit(1) accepté",
					ok and type(saved) == "table" and saved.ok == true,
					ok and (type(saved) == "table" and tostring(saved.err) or tostring(saved)) or tostring(saved)
				)
				ctx:step(
					pl.name .. " : ApplyOutfit(1) accepté",
					ok and type(applied) == "table" and applied.ok == true,
					ok and (type(applied) == "table" and tostring(applied.err) or tostring(applied)) or ""
				)
			end
			ctx:run(2)
			for _, pl in both do
				poseStep(pl, "après la tenue")
			end
			ctx:step("aucune erreur (rendu de l'avatar compris)", #ctx:errorsSince(mark) == 0, errText(ctx, mark))
		end)

		J.section(ctx, "remontee", "remontée mécanique avec l'avatar R6", function()
			local mark = ctx:mark()
			J.traceReset(ctx)
			local def, pad, prompt = J.pickLift(ctx, ctx:pos(a))
			ctx:step("une remontée libre d'accès existe", def ~= nil and prompt ~= nil)
			if not (def and prompt) then
				return
			end
			ctx:step(("%s : marche jusqu'au socle"):format(def.id), J.walkToLift(ctx, a, pad))
			local okT, why = ctx:prompt(a, prompt)
			ctx:step(("%s : invite « Monter » déclenchée"):format(def.id), okT, why)
			if okT then
				local top = Vector3.new(def.top.x, def.top.y, def.top.z)
				local length = (top - Vector3.new(def.bottom.x, def.bottom.y, def.bottom.z)).Magnitude
				ctx:run(6)
				poseStep(a, "sur la remontée")
				local reached = ctx:waitFor(function()
					local p = ctx:pos(a)
					return p ~= nil and Kit.dist2(p, top) < 40 and I.GetAttribute(a.sp, "OnLift") ~= true
				end, length / math.max(def.speed or 5, 1) + 60)
				ctx:step(("%s : arrivée en gare haute"):format(def.id), reached, tostring(ctx:pos(a)))
				ctx:run(2)
				poseStep(a, "à l'arrivée")
			end
			doublesStep("remontée")
			ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0, errText(ctx, mark))
		end)

		for _, discipline in { { key = "One", name = "ski" }, { key = "Two", name = "snowboard" } } do
			J.section(ctx, "descente_" .. discipline.name, ("descente à %s par la vraie physique"):format(discipline.name), function()
				local mark = ctx:mark()
				J.traceReset(ctx)
				for _, pl in both do
					local def = J.pickTrack(ctx, nil, "verte_sousbois")
					local okG, why = J.goToStart(ctx, pl, def)
					ctx:step(("%s : « Aller au départ » de %s"):format(pl.name, def.id), okG, why)
					J.keyTap(ctx, pl, discipline.key)
					ctx:run(0.5)
				end
				local p0 = { [a] = ctx:pos(a), [b] = ctx:pos(b) }
				for _, pl in both do
					J.key(pl, "W", true)
				end
				local worstTilt = { [a] = 0, [b] = 0 }
				local defects = { [a] = {}, [b] = {} }
				local seen = { [a] = "?", [b] = "?" }
				local posture = nil
				for i = 1, 40 do
					ctx:run(0.5)
					if i == 8 then
						posture = r6Posture(a)
					end
					if i == 10 then
						for _, pl in both do
							J.key(pl, "A", true)
						end
					elseif i == 16 then
						for _, pl in both do
							J.key(pl, "A", false)
							J.key(pl, "D", true)
						end
					elseif i == 22 then
						for _, pl in both do
							J.key(pl, "D", false)
						end
					end
					if i == 8 then
						for _, pl in both do
							local sc = ctx:character(pl)
							seen[pl] = sc and tostring(I.GetAttribute(sc, "GlisseDiscipline")) or "?"
						end
					end
					for _, pl in both do
						local tilt = J.headTilt(ctx, pl)
						worstTilt[pl] = math.max(worstTilt[pl], tilt)
						for _, d in J.poseDefects(ctx, pl) do
							if #defects[pl] < 6 then
								table.insert(defects[pl], d)
							end
						end
					end
				end
				for _, pl in both do
					J.key(pl, "W", false)
				end
				for _, pl in both do
					local p1 = ctx:pos(pl)
					ctx:step(("%s : discipline %s publiée par le serveur pendant la descente"):format(pl.name, discipline.name), seen[pl] == discipline.name, seen[pl])
					ctx:step(
						("%s : la glisse descend (≥ 40 studs, altitude en baisse)"):format(pl.name),
						p1 ~= nil and Kit.dist2(p1, p0[pl]) >= 40 and p1.Y < p0[pl].Y - 3,
						p1 and ("%.0f studs, altitude %.0f → %.0f"):format(Kit.dist2(p1, p0[pl]), p0[pl].Y, p1.Y) or "plus de personnage"
					)
					ctx:step(("%s : aucune pose cassée pendant la descente"):format(pl.name), #defects[pl] == 0, J.short(defects[pl]))
					ctx:step(("%s : tête droite sur le buste pendant la descente"):format(pl.name), worstTilt[pl] < 40, ("%.0f° au pire"):format(worstTilt[pl]))
				end
				ctx:step(
					"Rémi (R6) : jambes d'aplomb, pieds sur la neige, buste penché en avant, bras écartés",
					posture ~= nil and posture.leg < 25 and posture.foot < 0.3 and posture.lean > 8 and posture.arm > 10,
					posture and ("jambes %.0f°, pieds à %.2f stud, buste %.0f°, bras %.0f°"):format(posture.leg, posture.foot, posture.lean, posture.arm) or "non mesuré"
				)
				local flagged = ctx:warningsSince(mark, "AntiExploit")
				ctx:step("aucune alerte AntiExploit sur des joueurs honnêtes", #flagged == 0, flagged[1] or "")
				-- l'avatar sans Motor6D « Root » : la glisse n'en a ni créé ni écrit
				local rootMotor = false
				local cb = clientChar(b)
				if cb then
					E.forDescendants(cb, function(d)
						if (rawget(d, "_c") == "Motor6D" or rawget(d, "_c") == "AnimationConstraint") and (P(d).Name == "Root" or P(d).Name == "RootJoint") then
							rootMotor = true
						end
					end)
				end
				ctx:step("Sacha : aucun Motor6D de racine créé par le jeu", not rootMotor)
				local wrote = false
				for _, l in J.traceTotals(ctx, b.name) do
					if string.find(l, "Motor6D.Transform", 1, true) then
						wrote = true
					end
				end
				ctx:step("Sacha : le repli anime bien les articulations présentes", wrote, J.short(J.traceTotals(ctx, b.name)))
				doublesStep("descente à " .. discipline.name)
				ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0, errText(ctx, mark))
				if ctx.opts.verbose then
					for _, l in J.traceTotals(ctx) do
						print("       [écritures] " .. l)
					end
				end
			end)
		end

		J.section(ctx, "figures", "figures de freestyle au snowpark (tremplins, saisies)", function()
			local mark = ctx:mark()
			J.traceReset(ctx)
			local park = J.pickTrack(ctx, nil, nil, true)
			ctx:step("un snowpark existe", park ~= nil)
			if not park then
				return
			end
			local Api = ctx:smod("ServerScriptService", "Glisse", "FreestyleApi")
			local landed = {}
			local conn = Api.trickLanded:connect(function(player, trick)
				table.insert(landed, { who = P(player).Name, points = trick.points, spin = trick.spin, flips = trick.flips, grab = trick.grab })
			end)
			-- pilote au clavier (lib/competitions) : ollie chargé et saisie sur chaque tremplin
			local TrackKit = ctx:smod("ReplicatedStorage", "Shared", "TrackKit")
			local GConfig = ctx:smod("ReplicatedStorage", "Modules", "Glisse", "GlisseConfig")
			local prep = TrackKit.prepare(park)
			local defects = {}
			for _, pl in both do
				ctx:step(("%s : profil au niveau de la licence du snowpark (mise en état par Economy.grant)"):format(pl.name), J.unlockTrack(ctx, pl, park.id))
			end
			-- l'un APRÈS l'autre : la pente emporterait le premier jusqu'en bas pendant la préparation du second
			for i, pl in both do
				local okG, why = J.goToStart(ctx, pl, park, 1) -- sans marche d'approche : skis aux pieds, elle ferait manquer les deux premiers tremplins
				ctx:step(("%s : « Aller au départ » du snowpark"):format(pl.name), okG, why)
				J.keyTap(ctx, pl, "One")
				local p = C.newPilot(pl, TrackKit, prep, {
					lateral = function()
						return (i - 1) * 5
					end,
					lookahead = 30,
				})
				p.jumps = { jump1 = true, jump2 = true, jump3 = true }
				p.grabAt = p.jumps
				local each = C.parkEach(ctx, park, { p }, {}, GConfig.freestyle.airHeight)
				C.pilotRun(
					ctx,
					{ p },
					function()
						return (p.s or 0) >= prep.length + 20
					end,
					60,
					function()
						each()
						for _, seen in both do
							for _, d in J.poseDefects(ctx, seen) do
								if #defects < 6 then
									table.insert(defects, seen.name .. " : " .. d)
								end
							end
						end
					end,
					0.05
				)
				C.releaseKeys(ctx, pl)
			end
			ctx:run(2)
			conn.disconnect()
			local per = { [a.name] = 0, [b.name] = 0 }
			for _, t in landed do
				per[t.who] = (per[t.who] or 0) + 1
			end
			for _, pl in both do
				local live = Api.getLive(pl.sp)
				ctx:step(
					("%s : au moins une figure validée par le serveur"):format(pl.name),
					per[pl.name] >= 1,
					("%d figure(s), score en direct %s"):format(per[pl.name], live and tostring(live.score) .. " + combo " .. tostring(live.combo) or "aucune session")
				)
			end
			ctx:step("aucune pose cassée pendant les figures", #defects == 0, J.short(defects))
			local flagged = ctx:warningsSince(mark, "AntiExploit")
			ctx:step("aucune alerte AntiExploit", #flagged == 0, flagged[1] or "")
			doublesStep("figures")
			ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0, errText(ctx, mark))
		end)
	end,
}
