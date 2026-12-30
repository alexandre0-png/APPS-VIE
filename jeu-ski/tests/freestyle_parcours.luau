--!nocheck
-- Concours de freestyle de bout en bout : vrai serveur (FreestyleService + FreestyleValidator mesurent les figures, FreestyleController
-- organise, LiftService transporte) et vrais écrans, dans l'émulateur sur un monde allégé avec une neige plate au parc.
-- Banc : tests/lib/parcours.luau (EMU_ROOT : autre révision).
local B = require("./lib/parcours")
local H, Kit, C, E, I, P, M = B.H, B.Kit, B.C, B.E, B.I, B.P, B.M
local ctx, w, run, waitFor, last, hold, put = B.ctx, B.w, B.run, B.waitFor, B.last, B.hold, B.put
local child, Vector3, CFrame = B.child, B.Vector3, B.CFrame

local Cfg = B.Comp.Freestyle
local zone = ctx:smod("ReplicatedStorage", "Config", "FreestyleZones")[1]
local spawn = zone.spawns[1]
local Glisse = ctx:smod("ReplicatedStorage", "Modules", "Glisse", "GlisseConfig")
local GROUND = spawn.Y

-- Neige plate et zone de parc : 160 studs de long à partir des emplacements de départ (vers -Z).
ctx:onServer(function()
	local env = ctx.server.globals
	local floor = env.Instance.new("Part")
	floor.Name, floor.Anchored, floor.CanCollide = "TestFloor", true, true
	floor.Size = Vector3.new(400, 4, 700)
	floor.CFrame = CFrame.new(spawn.X, GROUND - 2, spawn.Z - 200)
	floor.Parent = ctx.server.services.Workspace
	local z = env.Instance.new("Part")
	z.Name, z.Anchored, z.CanCollide, z.CanQuery = zone.id, true, false, false
	z.Size = Vector3.new(200, 80, 180)
	z.CFrame = CFrame.new(spawn.X, GROUND + 30, spawn.Z - 70)
	z.Parent = ctx.server.services.Workspace
	ctx.server.services.CollectionService:AddTag(z, Glisse.freestyle.zoneTag)
end)
-- licence du parc : hors sujet ici
local Progression = ctx:smod("ServerScriptService", "Progression")
Progression.canEnterTrack = function()
	return { ok = true }
end

local a, b = B.join(1001, "Alice"), B.join(1002, "Bruno")
for i, pl in { a, b } do
	put(pl, spawn.X + 40 * i, GROUND + E.HIP, spawn.Z + 60)
end
B.open()

-- Une descente du parc : élan, saut avec un demi-tour… ou un tour complet, sortie de la zone. Durée ≈ 5 s + sortie.
local SPEED = 30
local function descend(pl, turns)
	hold[pl] = nil
	-- retour en haut par un déplacement déclaré du serveur, comme une sortie de remontée (aucune alerte AntiExploit)
	local x = spawn.X - (if pl.userId % 2 == 0 then 8 else 0)
	ctx:place(pl, x, GROUND + E.HIP, spawn.Z - 5, "lift_exit")
	local t0 = w.now
	local vy, g = 48, Glisse.gravity or Glisse.world.gravity
	local air = 2 * vy / g
	hold[pl] = function()
		local t = w.now - t0
		local z = spawn.Z - 5 - SPEED * t
		local j = t - 1.5
		local up, yaw = 0, 0
		if j > 0 and j < air then
			up = vy * j - g * j * j / 2
			yaw = 2 * math.pi * turns * j / air
		end
		if t < 7 then
			put(pl, x, GROUND + E.HIP + up, z, yaw)
		end
	end
	return 7
end

local function results(pl)
	local out = {}
	for _, e in B.logs[pl].FreestyleResult do
		table.insert(out, e.args[1].score)
	end
	return out
end

local function sum(list)
	local n = 0
	for _, v in list do
		n += v
	end
	return n
end

local contest = nil
local round1 = { [a] = 0, [b] = 0 }

H.test("F : une manche compte TOUTES les descentes du parc ; l'écran affiche le cumul, même entre deux descentes", function()
	for _, pl in { a, b } do
		ctx:fire(pl, "FreestyleJoin")
		run(0.3)
	end
	H.ok(
		waitFor(function()
			return last(a, "FreestyleState", "running") ~= nil
		end, Cfg.LobbySeconds + 5),
		"manche 1 lancée : " .. C.show(last(a, "FreestyleState") or last(a, "Notify"))
	)
	contest = last(a, "FreestyleState", "running")
	run(1)
	table.clear(B.logs[a].FreestyleResult)
	table.clear(B.logs[b].FreestyleResult)
	-- trois descentes pour Alice, une pour Bruno
	for n = 1, 3 do
		descend(a, 1)
		if n == 1 then
			descend(b, 1)
		end
		run(11)
		local scores = results(a)
		H.eq(#scores, n, "session n° " .. n .. " close par la sortie du parc")
		H.ok(scores[n] > 0, "figure validée par le serveur : " .. table.concat(scores, ","))
		local live = last(a, "FreestyleState", "live")
		H.eq(live.score, sum(scores), "score de manche affiché = somme des descentes")
		H.ok(string.find(B.texts(B.hudGui(a)), tostring(sum(scores)), 1, true), "HUD : " .. B.texts(B.hudGui(a)))
	end
	H.ok(
		waitFor(function()
			return last(a, "FreestyleState", "round_result") ~= nil
		end, Cfg.RunSeconds),
		"fin de manche"
	)
	local ra, rb = last(a, "FreestyleState", "round_result"), last(b, "FreestyleState", "round_result")
	round1[a], round1[b] = sum(results(a)), sum(results(b))
	H.eq(ra.score, round1[a], "résultat de manche d'Alice")
	H.eq(rb.score, round1[b], "résultat de manche de Bruno")
	H.ok(ra.score > rb.score and ra.rank == 1)
end)

H.test("F : sur une remontée au début de la manche suivante, le joueur est descendu au parc et reste dans le concours", function()
	-- Alice prend le tapis pendant l'entracte (vraie invite de la gare)
	local lift = ctx:smod("ReplicatedStorage", "Config", "Lifts").get("tapis_petitpas")
	hold[a], hold[b] = nil, nil
	I.SetAttribute(ctx:character(b), "GlisseDiscipline", "walk") -- Bruno déchausse : aucune session ne s'ouvrira pour lui à la manche 2
	ctx:place(a, lift.bottom.x, lift.bottom.y + 3, lift.bottom.z, "lift_exit")
	local pad = C.serverWs(ctx, "Lifts", "tapis_petitpas", "StationBottom")
	local okPrompt, why = ctx:prompt(a, I.FindFirstChildOfClass(pad, "ProximityPrompt"))
	H.ok(okPrompt, why)
	run(0.3)
	H.eq(C.charAttr(ctx, a, "OnLift"), true, "sur la remontée")
	H.ok(
		waitFor(function()
			return I.GetAttribute(a.peer.localPlayer, "LiftStatus") == "riding"
		end, 9),
		"siège parti : le client suit le câble"
	)
	H.ok(waitFor(function()
		local p = last(a, "FreestyleState", "running")
		return (p ~= nil and p.round == 2) or last(a, "FreestyleState", "left") ~= nil
	end, Cfg.IntermissionSeconds + 3))
	H.eq(last(a, "FreestyleState", "left"), nil, "pas exclue")
	H.eq(last(a, "FreestyleState", "running").round, 2)
	run(5) -- chargement de la destination (3 s au plus), puis plusieurs contrôles de la remontée (2 Hz)
	H.ok(C.charAttr(ctx, a, "OnLift") ~= true, "attribut de remontée retiré")
	H.ok(last(a, "LiftEnd") ~= nil, "client prévenu de la fin du trajet")
	local pos = ctx:pos(a)
	H.ok(pos and Kit.dist2(pos, spawn) < 40, "au départ du parc : " .. tostring(pos))
	H.eq(C.activityOf(ctx, a), "freestyle", "toujours inscrite")
end)

H.test("G : l'écran final dit si la récompense est versée ; un joueur sans descente dans une manche apprend pourquoi il n'est pas classé", function()
	descend(a, 1)
	H.ok(
		waitFor(function()
			return last(a, "FreestyleState", "ended") ~= nil and last(b, "FreestyleState", "ended") ~= nil
		end, Cfg.RunSeconds + Cfg.SummaryGraceSeconds + 5),
		"concours terminé"
	)
	run(0.5)
	local ea, eb = last(a, "FreestyleState", "ended"), last(b, "FreestyleState", "ended")
	H.eq(ea.contestId, contest.contestId)
	H.eq(ea.status, "ranked")
	H.eq(ea.rounds[1], round1[a])
	H.eq(ea.total, ea.rounds[1] + ea.rounds[2])
	H.eq(eb.status, "incomplete")
	H.eq(eb.rewardReason, "incomplete")
	local screenB = B.texts(I.FindFirstChild(ctx:gui(b), "CompetitionFeedback"))
	B.has(screenB, "ui.race.dnf.label", "Bruno : non classé")
	B.has(screenB, "ui.freestyle.why.incomplete.body", "Bruno : motif")
	local screenA = B.texts(I.FindFirstChild(ctx:gui(a), "CompetitionFeedback"))
	if ea.reward then
		B.has(screenA, "ui.race.reward.label", "Alice : récompense versée")
	else
		H.ok(ea.rewardReason ~= nil, "Alice : motif d'absence " .. C.show(ea))
	end
	print("  (Alice : " .. C.show({ reward = ea.reward, reason = ea.rewardReason, total = ea.total, rounds = ea.rounds }) .. ")")
end)

H.test("G : un disqualifié voit son écran final et son motif", function()
	ctx:onServer(function()
		E.require(ctx.server, child(ctx.server.services.ServerScriptService, "RemoteRouter")).fire("FreestyleState", a.sp, {
			phase = "ended",
			contestId = "f_test",
			status = "dq",
			total = 900,
			players = 3,
			reward = false,
			rewardReason = "dq",
			rounds = { 900, 0 },
			podium = {},
		})
	end)
	run(0.5)
	local screen = B.texts(I.FindFirstChild(ctx:gui(a), "CompetitionFeedback"))
	B.has(screen, "ui.race.dq.label")
	B.has(screen, "ui.freestyle.why.dq.body")
end)

H.test("aucune erreur de script (serveur et clients) pendant le concours", function()
	for _, e in w.errors do
		print("  " .. tostring(e.peer) .. " " .. tostring(e.script) .. " : " .. tostring(e.msg))
	end
	H.eq(#w.errors, 0)
end)

local _ = { P, M }
H.finish("freestyle_parcours")
