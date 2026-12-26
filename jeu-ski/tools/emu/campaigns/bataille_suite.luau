--!nocheck
-- Campagne « bataille_suite » : départs en pleine manche et deux manches d'affilée (aucun état résiduel).
--   manche 1 à 4 : un joueur quitte le serveur en pleine manche, deux autres abandonnent (BattleLeave) → manche interrompue,
--   aucune récompense ; le partant revient ; manche 2 à 4 tout de suite après : état neuf (vie, munitions, scores).
local Kit = require("../kit")
local C = require("../lib/competitions")
local Vector3 = C.Vector3

return {
	id = "bataille_suite",
	title = "Bataille : départ du serveur et abandons en pleine manche, interruption sans récompense, deux manches d'affilée",
	-- os.clock au rythme du temps de jeu (serveur non saturé) : voir tools/emu/services.luau, option virtualClock
	boot = { virtualClock = true },
	run = function(ctx)
		local a = ctx:join(1001, "Alice")
		local b = ctx:join(1002, "Bruno")
		local c = ctx:join(1003, "Chloé")
		local d = ctx:join(1004, "David")
		ctx:ready()

		local Cfg = ctx:smod("ReplicatedStorage", "Config", "Competitions").Battle
		local Ballistics = ctx:smod("ServerScriptService", "SnowBattle", "Ballistics")
		local Battle = ctx:smod("ServerScriptService", "SnowBattle")
		local svc = C.raceService(ctx)
		local sb = Cfg.Snowball
		local arena = ctx:smod("ReplicatedStorage", "Config", "Arenas")[1]
		local center = { X = 3800, Z = 3600 }
		local post = {}

		local logs = {}
		local function listen(pl)
			logs[pl] = C.listenAll(ctx, pl, { "BattleState", "BattleEvent", "Notify" })
		end
		for _, pl in { a, b, c, d } do
			listen(pl)
		end
		local function isPhase(phase)
			return function(p)
				return type(p) == "table" and p.phase == phase
			end
		end
		local function isType(kind, extra)
			return function(p)
				return type(p) == "table" and p.type == kind and (extra == nil or extra(p))
			end
		end
		local function lastStatus(pl, from)
			local log = logs[pl].BattleEvent
			for i = #log, from or 1, -1 do
				local p = log[i].args[1]
				if type(p) == "table" and p.type == "status" then
					return p
				end
			end
			return nil
		end
		local function stats()
			return table.clone(Battle.stats())
		end
		local function shoot(from, to, charge)
			local pf, pt = ctx:pos(from), ctx:pos(to)
			if not pf or not pt then
				return false
			end
			charge = charge or 0.5
			local origin = { X = pf.X, Y = pf.Y + sb.SpawnHeight, Z = pf.Z }
			local target = { X = pt.X, Y = pt.Y + sb.HitCenterHeight, Z = pt.Z }
			local dir = Ballistics.solveAim(origin, target, sb.MinSpeed + (sb.MaxSpeed - sb.MinSpeed) * charge, sb)
			if dir then
				ctx:fire(from, "ThrowSnowball", Vector3.new(dir.X, dir.Y, dir.Z), charge)
			end
			return dir ~= nil
		end
		local function volley(from, to, n)
			for _ = 1, n do
				shoot(from, to)
				ctx:run(sb.FireCooldown + 0.07)
			end
			ctx:run(0.5)
		end
		local function nearSpawn(pl)
			local p = ctx:pos(pl)
			local best = math.huge
			if p then
				for _, s in arena.spawns do
					best = math.min(best, Kit.dist2(p, s))
				end
			end
			return best
		end
		local function toPosts(list)
			local moves = {}
			for _, pl in list do
				if not pl.left then
					table.insert(moves, { pl = pl, x = center.X + post[pl].dx, z = center.Z + post[pl].dz })
				end
			end
			return C.walkAll(ctx, moves, 16, 14)
		end
		-- inscription des joueurs donnés puis attente du signal ; retour : index de départ des journaux
		local function startMatch(players, label)
			local from = {}
			for _, pl in players do
				from[pl] = { state = #logs[pl].BattleState + 1, ev = #logs[pl].BattleEvent + 1 }
				ctx:fire(pl, "BattleJoin", "ffa")
			end
			local ids = {}
			for _, pl in players do
				local e = C.await(ctx, logs[pl].BattleState, isPhase("countdown"), Cfg.LobbySeconds + 6, from[pl].state)
				ids[pl] = e and e.args[1].matchId
				ctx:step(("%s — %s : décompte reçu"):format(label, pl.name), e ~= nil, C.show(e and e.args[1]))
			end
			for _, pl in players do
				local e = C.await(ctx, logs[pl].BattleEvent, isType("go"), Cfg.CountdownSeconds + 2, from[pl].ev)
				ctx:step(("%s — %s : signal de départ reçu"):format(label, pl.name), e ~= nil)
			end
			return from, ids
		end

		local counts0 = C.serverCounts(ctx)
		local wallet0 = {}
		for _, pl in { a, b, c, d } do
			wallet0[pl] = C.wallet(ctx, pl)
		end

		------------------------------------------------------------------------------------------------------------------
		ctx:section("departs", "manche 1 : un joueur quitte le serveur en pleine manche, deux abandonnent, manche interrompue sans récompense", function()
			local s0 = stats()
			post = { [a] = { dx = -36, dz = -6 }, [b] = { dx = -12, dz = -6 }, [c] = { dx = 12, dz = 6 }, [d] = { dx = 36, dz = 6 } }
			local from = startMatch({ a, b, c, d }, "manche 1")
			ctx:run(Cfg.Respawn.ProtectionSeconds + 0.2)
			toPosts({ a, b, c, d })
			-- David est touché deux fois par Chloé, tire une boule, puis quitte le serveur pendant qu'elle vole
			volley(c, d, 2)
			local stD = lastStatus(d, from[d].ev)
			ctx:step("David touché deux fois avant de partir", stD ~= nil and stD.hp == Cfg.MaxHealth - 2 * sb.Damage, stD and tostring(stD.hp))
			shoot(d, c, 0)
			ctx:run(0.1)
			local mark = ctx:mark()
			local fromC = #logs[c].BattleEvent + 1
			local charD = ctx:character(d)
			ctx:leave(d)
			ctx:run(2)
			ctx:step(
				"David parti : personnage détruit côté serveur, activité libérée",
				(charD == nil or rawget(charD, "_par") == nil) and svc.activity():current("1004") == nil,
				tostring(svc.activity():current("1004"))
			)
			ctx:step("la manche continue pour les 3 autres (aucune fin annoncée)", C.find(logs[a].BattleState, isPhase("ended"), from[a].state) == nil and C.charAttr(ctx, a, "InMatch") == true)
			ctx:step("aucune touche par une boule d'un joueur parti", C.find(
				logs[c].BattleEvent,
				isType("hit", function(p)
					return p.attacker == "1004"
				end),
				fromC
			) == nil)
			ctx:step("aucune erreur de script ni alerte au départ du joueur", #ctx:warningsSince(mark, "SnowBattle") == 0, tostring(ctx:warningsSince(mark, "SnowBattle")[1]))
			-- les tirs entre joueurs restants fonctionnent toujours
			local fromB = #logs[b].BattleEvent + 1
			volley(a, b, 2)
			ctx:step("Alice touche encore Bruno après le départ de David", C.count(
				logs[b].BattleEvent,
				isType("hit", function(p)
					return p.victim == C.key(b)
				end),
				fromB
			) == 2)
			-- Chloé abandonne par la remote : libérée, la manche continue à 2
			ctx:fire(c, "BattleLeave")
			ctx:run(1)
			ctx:step("Chloé abandonne (BattleLeave) : InMatch retiré, activité libérée", C.charAttr(ctx, c, "InMatch") ~= true and C.activityOf(ctx, c) == nil)
			ctx:step("la manche continue à 2", C.find(logs[a].BattleState, isPhase("ended"), from[a].state) == nil)
			local sT = stats()
			shoot(c, a)
			ctx:run(0.8)
			ctx:step("tir d'un joueur qui a abandonné refusé", stats().throws == sT.throws, C.show(stats()))
			-- Bruno abandonne : un seul camp reste → manche interrompue
			ctx:fire(b, "BattleLeave")
			local e = C.await(ctx, logs[a].BattleState, isPhase("ended"), 5, from[a].state)
			ctx:step("un seul joueur reste : manche interrompue (BattleState ended, aborted)", e ~= nil and e.args[1].aborted == true and e.args[1].reward ~= true, C.show(e and e.args[1]))
			local endEv = C.find(logs[a].BattleEvent, isType("ended"), from[a].ev)
			ctx:step("raison de fin « not_enough_players »", endEv ~= nil and endEv.args[1].reason == "not_enough_players", endEv and tostring(endEv.args[1].reason))
			ctx:run(2)
			local s1 = stats()
			ctx:step("aucune récompense versée pour une manche interrompue", s1.rewarded == s0.rewarded and s1.ended - s0.ended == 1, C.show(s1))
			-- Les pièces peuvent bouger pour une autre raison légitime (découverte du lieu « Arène de neige » en y marchant :
			-- récompense d'exploration, sans jeton). Une récompense de bataille verse toujours au moins un jeton.
			for _, pl in { a, b, c } do
				local w1 = C.wallet(ctx, pl)
				local text = C.walletGain(wallet0[pl], w1)
				ctx:step(
					("%s : aucun jeton de bataille versé, InMatch retiré, activité libérée"):format(pl.name),
					(w1.tokens or 0) == (wallet0[pl].tokens or 0) and C.charAttr(ctx, pl, "InMatch") ~= true and C.activityOf(ctx, pl) == nil,
					text
				)
			end
		end)

		------------------------------------------------------------------------------------------------------------------
		ctx:section("retour", "le partant revient sur le serveur : aucun reste de la manche", function()
			d = ctx:join(1004, "David")
			local ok = ctx:waitFor(function()
				return ctx:pos(d) ~= nil and ctx:grounded(d)
			end, 60)
			ctx:step("David revient : personnage posé", ok)
			ctx:run(6)
			listen(d)
			local p = ctx:pos(d)
			ctx:step(
				"David réapparaît au village (pas dans l'arène), sans InMatch ni activité",
				p ~= nil and Kit.dist2(p, center) > 200 and C.charAttr(ctx, d, "InMatch") ~= true and C.activityOf(ctx, d) == nil,
				p and tostring(p)
			)
			ctx:step("aucun message de bataille reçu à son retour", #logs[d].BattleState == 0 and #logs[d].BattleEvent == 0)
		end)

		------------------------------------------------------------------------------------------------------------------
		ctx:section("enchaine", "manche 2 tout de suite après : état neuf (vie, munitions, scores), puis fin propre", function()
			local s0 = stats()
			post = { [a] = { dx = -36, dz = -6 }, [b] = { dx = -12, dz = -6 }, [c] = { dx = 12, dz = 6 }, [d] = { dx = 36, dz = 6 } }
			local from, ids = startMatch({ a, b, c, d }, "manche 2")
			ctx:step("une nouvelle manche (identifiant différent), une seule pour les 4", stats().matches - s0.matches == 1 and ids[a] ~= nil and ids[a] == ids[d], tostring(ids[a]))
			ctx:run(0.6)
			for _, pl in { a, b, c, d } do
				local st = lastStatus(pl, from[pl].ev)
				ctx:step(
					("%s : état neuf (vie pleine, réserve pleine, score 0)"):format(pl.name),
					st ~= nil and st.hp == Cfg.MaxHealth and st.ammo == sb.MaxAmmo and st.score == 0 and st.alive == true,
					C.show(st and { hp = st.hp, ammo = st.ammo, score = st.score, alive = st.alive, scores = st.scores })
				)
				ctx:step(("%s : sur un point d'apparition, InMatch posé"):format(pl.name), nearSpawn(pl) < 6 and C.charAttr(ctx, pl, "InMatch") == true)
			end
			ctx:run(Cfg.Respawn.ProtectionSeconds)
			toPosts({ a, b, c, d })
			-- Bruno, touché deux fois en manche 1, encaisse bien 5 touches avant d'être éliminé
			local fromB = #logs[b].BattleEvent + 1
			volley(a, b, 5)
			local hits = C.count(
				logs[b].BattleEvent,
				isType("hit", function(p)
					return p.victim == C.key(b)
				end),
				fromB
			)
			local elim = C.find(
				logs[b].BattleEvent,
				isType("eliminated", function(p)
					return p.victim == C.key(b) and p.killer == C.key(a)
				end),
				fromB
			)
			ctx:step("Bruno éliminé à la 5e touche (les dégâts de la manche 1 n'ont pas été conservés)", hits == 5 and elim ~= nil, ("%d touches"):format(hits))
			-- tout le monde abandonne : fin propre
			for _, pl in { b, c, d } do
				ctx:fire(pl, "BattleLeave")
			end
			local e = C.await(ctx, logs[a].BattleState, isPhase("ended"), 5, from[a].state)
			ctx:step("manche 2 close à l'abandon des autres", e ~= nil and e.args[1].aborted == true, C.show(e and e.args[1]))
			ctx:run(3)
			for _, pl in { a, b, c, d } do
				ctx:step(("%s : InMatch retiré, activité libérée"):format(pl.name), C.charAttr(ctx, pl, "InMatch") ~= true and C.activityOf(ctx, pl) == nil)
			end
		end)

		------------------------------------------------------------------------------------------------------------------
		ctx:section("residu", "aucun état résiduel après 2 manches (connexions, tâches, instances serveur)", function()
			ctx:run(8)
			local counts1 = C.serverCounts(ctx)
			local s = stats()
			ctx:step("2 manches créées, 2 closes, 0 récompense", s.matches == 2 and s.ended == 2 and s.rewarded == 0, C.show(s))
			ctx:step("connexions d'événements serveur stables", math.abs(counts1.conn - counts0.conn) <= 6, ("%d → %d"):format(counts0.conn, counts1.conn))
			ctx:step("tâches planifiées serveur stables", math.abs(counts1.tasks - counts0.tasks) <= 6, ("%d → %d"):format(counts0.tasks, counts1.tasks))
			ctx:step(
				"instances serveur stables (aucun projectile ni décor de manche oublié)",
				math.abs(counts1.instances - counts0.instances) <= 40,
				("%d → %d"):format(counts0.instances, counts1.instances)
			)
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
