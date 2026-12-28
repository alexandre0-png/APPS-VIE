--!nocheck
-- Campagne « remontees » : chaque remontée ouverte, prise de la gare basse à la gare haute par un vrai joueur (marche, invite
-- « Monter », trajet sur le câble, sortie), puis les cas qui se passent mal : licence manquante, attente annulée, départ à
-- deux, mort en trajet, déconnexion en trajet, joueur qui quitte le câble.
-- Ce qu'elle ne prouve pas : le confort du trajet et l'aspect du siège (à juger dans Studio).
local roblox = require("@lune/roblox")
local Kit = require("../kit")
local J = require("../lib/joueur")
local Pistes = require("../lib/pistes")
local E, I, P = Kit.E, Kit.I, Kit.P
local Vector3 = roblox.Vector3

return {
	id = "remontees",
	title = "toutes les remontées, puis licence, annulation, mort et déconnexion en trajet",
	run = function(ctx)
		local ProgCfg = ctx:smod("ReplicatedStorage", "Config", "Progression")
		Pistes.seedProfile(ctx, 2401, ProgCfg.totalXpForLevel(30), 500)
		Pistes.seedProfile(ctx, 2402, ProgCfg.totalXpForLevel(30), 500)
		local a = ctx:join(2401, "Alice")
		local b = ctx:join(2402, "Bruno")
		local n = ctx:join(2403, "Nina") -- débutante, aucune licence
		Pistes.seedProfile(ctx, 2404, ProgCfg.totalXpForLevel(3), 0)
		local p3 = ctx:join(2404, "Paul") -- niveau 3 : licence « park » seulement
		ctx:ready()
		local lifts = {}
		for _, def in ctx:smod("ReplicatedStorage", "Config", "Lifts").list(false) do
			if def.enabled then
				table.insert(lifts, def)
			end
		end
		local ends = {}
		for _, pl in { a, b, n, p3 } do
			ends[pl] = ctx:listen(pl, "LiftEnd")
		end

		local function station(def)
			local folder = Kit.child(ctx.server.services.Workspace, "Lifts", def.id)
			local pad = folder and I.FindFirstChild(folder, "StationBottom")
			return pad, pad and I.FindFirstChildOfClass(pad, "ProximityPrompt")
		end
		local function onLift(pl): boolean
			local char = ctx:character(pl)
			return char ~= nil and I.GetAttribute(char, "OnLift") == true
		end
		local function status(pl): string
			return tostring(I.GetAttribute(pl.peer.localPlayer, "LiftStatus"))
		end
		local function lastEnd(pl): string
			local log = ends[pl]
			local e = log[#log]
			return if e then tostring(e.args[2] or (type(e.args[1]) == "table" and e.args[1].reason) or e.args[1]) else "aucune"
		end
		local function board(pl, def, label: string): boolean
			local pad, prompt = station(def)
			ctx:step(label .. " : gare basse et invite « Monter » présentes", pad ~= nil and prompt ~= nil)
			if not (pad and prompt) then
				return false
			end
			local walked
			if def.type == "gondola" then
				-- gare fermée (bâtiment du village) : arrivée à pied par l'entrée, côté opposé à la montée
				local dx, dz = def.top.x - def.bottom.x, def.top.z - def.bottom.z
				local len = math.sqrt(dx * dx + dz * dz)
				ctx:placeOnGround(pl, def.bottom.x - dx / len * 45, def.bottom.z - dz / len * 45, "lift_board")
				ctx:run(1.5)
				walked = ctx:walk(pl, def.bottom.x - dx / len * 3, def.bottom.z - dz / len * 3, 14, 20)
				ctx:run(1)
			else
				walked = J.walkToLift(ctx, pl, pad)
			end
			ctx:step(label .. " : marche jusqu'au socle", walked, tostring(ctx:pos(pl)))
			local ok, why = ctx:prompt(pl, prompt)
			ctx:step(label .. " : invite déclenchée", ok, why)
			ctx:run(1)
			return ok
		end
		local function rideTime(def): number
			local top = Vector3.new(def.top.x, def.top.y, def.top.z)
			return (top - Vector3.new(def.bottom.x, def.bottom.y, def.bottom.z)).Magnitude / math.max(def.speed or 5, 1)
		end

		for _, def in lifts do
			if not J.want(def.id) then
				continue
			end
			J.section(ctx, def.id, ("« %s » : embarquer, monter, sortir du côté piste"):format(def.id), function()
				local mark = ctx:mark()
				if not board(a, def, def.id) then
					return
				end
				ctx:step("le serveur a réservé un siège", onLift(a), "fin : " .. lastEnd(a))
				if not onLift(a) then
					return
				end
				local riding = ctx:waitFor(function()
					return status(a) == "riding"
				end, 40)
				ctx:step("le siège part (attente ≤ 40 s)", riding, status(a))
				local top = Vector3.new(def.top.x, def.top.y, def.top.z)
				local lowest, lowAt = math.huge, nil
				local limit = ctx.w.now + rideTime(def) * 1.6 + 30
				while ctx.w.now < limit and onLift(a) do
					ctx:run(0.5)
					local gap = J.groundGap(ctx, a)
					if gap and status(a) == "riding" then
						if gap < lowest then
							lowest, lowAt = gap, ctx:pos(a)
						end
					end
				end
				ctx:run(2)
				local p = ctx:pos(a)
				ctx:step("arrivée en gare haute", p ~= nil and Kit.dist2(p, top) < 45 and lastEnd(a) == "arrived", ("%s, fin : %s"):format(Pistes.fmtPos(p), lastEnd(a)))
				ctx:step("jamais sous le sol pendant le trajet", lowest > -2, ("%.1f studs au plus bas, en %s"):format(lowest, Pistes.fmtPos(lowAt)))
				local gap = J.groundGap(ctx, a)
				ctx:step("posé au sol à la sortie", gap ~= nil and gap > -1.5 and gap < 3, ("%.2f studs"):format(gap or 0 / 0))
				ctx:step("interface revenue au repos", status(a) == "idle", status(a))
				local flagged = ctx:warningsSince(mark, "AntiExploit")
				ctx:step("aucune alerte AntiExploit", #flagged == 0, flagged[1] or "")
				ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0)
			end)
		end

		J.section(ctx, "licence", "débutante refusée proprement sur chaque remontée à licence", function()
			for _, def in lifts do
				if def.license or def.anyLicense or def.gateTrack then
					local before = #ends[n]
					board(n, def, "Nina, " .. def.id)
					ctx:step(def.id .. " : refus « licence », aucun siège réservé", not onLift(n) and #ends[n] > before and lastEnd(n) == "licence", lastEnd(n))
					local expected = ctx:smod("ServerScriptService", "Progression").liftMinLevel(def)
					local shown = I.GetAttribute(n.peer.localPlayer, "LiftDeniedMinLevel")
					ctx:step(def.id .. " : niveau minimal réel publié", type(shown) == "number" and shown == expected, tostring(shown))
					if def.id == "telecabine_village" then
						ctx:step("télécabine : niveau 3 affiché", shown == 3, tostring(shown))
					end
				end
			end
		end)

		J.section(ctx, "parc", "niveau 3 : télécabine puis télésiège du snowpark ; télésiège des bleues toujours refusé", function()
			for _, id in { "telecabine_village", "telesiege_park", "telesiege_melezes" } do
				local def = ctx:smod("ReplicatedStorage", "Config", "Lifts").get(id)
				board(p3, def, "Paul, " .. id)
				if id == "telesiege_melezes" then
					ctx:step(id .. " : refusé au niveau 3, niveau 5 publié", not onLift(p3) and I.GetAttribute(p3.peer.localPlayer, "LiftDeniedMinLevel") == 5)
				else
					ctx:step(id .. " : siège réservé au niveau 3", onLift(p3), lastEnd(p3))
					ctx:waitFor(function()
						return not onLift(p3)
					end, rideTime(def) * 1.6 + 60)
					ctx:run(2)
					ctx:step(id .. " : arrivé", lastEnd(p3) == "arrived", lastEnd(p3))
				end
			end
		end)

		local first = lifts[1]
		for _, def in lifts do
			if def.id == "teleski_ecureuils" then
				first = def
			end
		end

		J.section(ctx, "deux", "deux joueurs à la suite : deux sièges, deux arrivées", function()
			board(a, first, "Alice")
			board(b, first, "Bruno")
			ctx:step("les deux ont un siège", onLift(a) and onLift(b))
			local both = ctx:waitFor(function()
				return status(a) == "riding" and status(b) == "riding"
			end, 60)
			if both then
				local d = (ctx:pos(a) - ctx:pos(b)).Magnitude
				ctx:step("sièges distincts sur le câble", d > 2, ("%.1f studs"):format(d))
			end
			ctx:waitFor(function()
				return not onLift(a) and not onLift(b)
			end, rideTime(first) * 2 + 60)
			ctx:run(1.5)
			ctx:step("les deux arrivent", lastEnd(a) == "arrived" and lastEnd(b) == "arrived", lastEnd(a) .. " / " .. lastEnd(b))
			local d = (ctx:pos(a) - ctx:pos(b)).Magnitude
			ctx:step("les deux ne sont pas encastrés à la sortie", d > 0.5, ("%.1f studs"):format(d))
		end)

		J.section(ctx, "annuler", "attente annulée (LiftCancel), puis nouvel embarquement", function()
			board(a, first, "Alice")
			local waiting = onLift(a) and status(a) ~= "riding"
			ctx:fire(a, "LiftCancel")
			ctx:run(1)
			if waiting then
				ctx:step("annulation acceptée pendant l'attente", not onLift(a) and lastEnd(a) == "cancelled", lastEnd(a))
			else
				ctx:step("déjà parti : annulation refusée, le trajet continue", onLift(a), lastEnd(a))
			end
			ctx:run(4)
			if not onLift(a) then
				board(a, first, "Alice (2e fois)")
				ctx:step("nouvel embarquement accepté", onLift(a), lastEnd(a))
			end
			ctx:waitFor(function()
				return status(a) == "riding"
			end, 40)
			ctx:fire(a, "LiftCancel")
			ctx:run(1)
			ctx:step("annulation refusée une fois parti", onLift(a), lastEnd(a))
			ctx:waitFor(function()
				return not onLift(a)
			end, rideTime(first) * 1.6 + 40)
			ctx:run(1.5) -- le message de fin arrive avec la latence
			ctx:step("trajet terminé normalement", lastEnd(a) == "arrived", lastEnd(a))
		end)

		J.section(ctx, "mort", "mort en plein trajet : corps libéré, réapparition, remontée réutilisable", function()
			local mark = ctx:mark()
			board(a, first, "Alice")
			ctx:waitFor(function()
				return status(a) == "riding"
			end, 40)
			ctx:run(4)
			local old = ctx:character(a)
			local hum = ctx:humanoid(a)
			ctx:onServer(function()
				hum.Health = 0
			end)
			ctx:run(2)
			ctx:step("le client cesse de déplacer le corps", status(a) == "idle", status(a))
			local back = ctx:waitFor(function()
				local c = ctx:character(a)
				return c ~= nil and c ~= old and ctx:pos(a) ~= nil and ctx:grounded(a)
			end, 25)
			ctx:step("réapparition au sol", back, Pistes.fmtPos(ctx:pos(a)))
			ctx:run(4)
			ctx:step("nouveau personnage libre (OnLift effacé)", not onLift(a))
			local pp = ctx:pos(a)
			ctx:step("le nouveau personnage marche", pp ~= nil and ctx:walk(a, pp.X + 8, pp.Z + 4, 16, 10))
			board(a, first, "Alice (après la mort)")
			ctx:step("embarque de nouveau", onLift(a), lastEnd(a))
			ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0)
		end)

		J.section(ctx, "depart", "déconnexion en trajet : siège libéré, les autres montent", function()
			local mark = ctx:mark()
			ctx:waitFor(function()
				return status(a) == "riding"
			end, 40)
			ctx:leave(a)
			ctx:run(3)
			board(b, first, "Bruno")
			ctx:step("Bruno obtient un siège", onLift(b), lastEnd(b))
			ctx:waitFor(function()
				return not onLift(b)
			end, rideTime(first) * 1.6 + 60)
			ctx:step("Bruno arrive", lastEnd(b) == "arrived", lastEnd(b))
			ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0)
		end)
		local _ = { E, P }
	end,
}
