--!nocheck
-- Campagne « bataille » : bataille de boules de neige (mêlée générale) à travers les vrais scripts.
--   file à 2 (pas assez de joueurs) puis à 4 → décompte → manche complète jusqu'à la limite de temps → résultats et récompenses.
-- Les joueurs agissent par les vraies remotes (BattleJoin, BattleLeave, ThrowSnowball). La visée (direction du tir) est calculée
-- par le scénario avec la balistique du jeu, comme un joueur qui vise avec sa caméra ; origine, vitesse, dégâts, touches,
-- éliminations, munitions et cadence sont décidés par le serveur. Les déplacements dans l'arène sont la marche imposée de
-- l'émulateur (pas de Humanoid:Move) : voir « Limites » du rapport.
local Kit = require("../kit")
local C = require("../lib/competitions")
local Vector3 = C.Vector3

return {
	id = "bataille",
	title = "Bataille de boules de neige : file, décompte, tirs validés, éliminations, filet anti-blocage, fin de manche, récompenses",
	-- os.clock au rythme du temps de jeu (serveur non saturé) : voir tools/emu/services.luau, option virtualClock
	boot = { virtualClock = true },
	run = function(ctx)
		local a = ctx:join(1001, "Alice")
		local b = ctx:join(1002, "Bruno")
		ctx:ready()

		local Cfg = ctx:smod("ReplicatedStorage", "Config", "Competitions").Battle
		local Ballistics = ctx:smod("ServerScriptService", "SnowBattle", "Ballistics")
		local Battle = ctx:smod("ServerScriptService", "SnowBattle")
		local sb = Cfg.Snowball
		local rules = Cfg.ModeRules.ffa
		local arena = ctx:smod("ReplicatedStorage", "Config", "Arenas")[1]
		local center = { X = 3800, Z = 3600 }

		local logs = {}
		local function listen(pl)
			logs[pl] = C.listenAll(ctx, pl, { "BattleState", "BattleEvent", "Notify" })
		end
		listen(a)
		listen(b)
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
		local function lastStatus(pl)
			local log = logs[pl].BattleEvent
			for i = #log, 1, -1 do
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
		-- direction de visée d'un joueur vers un autre (ce que ferait le viseur) ; tout le reste est décidé par le serveur
		local function aim(from, to, charge)
			local pf, pt = ctx:pos(from), ctx:pos(to)
			if not pf or not pt then
				return nil
			end
			local origin = { X = pf.X, Y = pf.Y + sb.SpawnHeight, Z = pf.Z }
			local target = { X = pt.X, Y = pt.Y + sb.HitCenterHeight, Z = pt.Z }
			local speed = sb.MinSpeed + (sb.MaxSpeed - sb.MinSpeed) * charge
			local d = Ballistics.solveAim(origin, target, speed, sb)
			return d and Vector3.new(d.X, d.Y, d.Z)
		end
		local function shoot(from, to, charge)
			local dir = aim(from, to, charge or 0.5)
			if dir then
				ctx:fire(from, "ThrowSnowball", dir, charge or 0.5)
			end
			return dir ~= nil
		end
		-- salves simultanées : pairs = { { tireur, cible }, ... }, n tirs espacés de la cadence de jeu
		local function volley(pairs_, n, charge)
			for _ = 1, n do
				for _, pr in pairs_ do
					if not pr[1].left and not pr[2].left then
						shoot(pr[1], pr[2], charge)
					end
				end
				ctx:run(sb.FireCooldown + 0.07)
			end
			ctx:run(0.5)
		end
		local function distCenter(pl)
			local p = ctx:pos(pl)
			return p and Kit.dist2(p, center)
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
		-- postes de tir dégagés au centre de l'arène (ligne dz ≈ 0, aucun abri entre les postes)
		local post = {}
		local function toPosts(list)
			local moves = {}
			for _, pl in list do
				if not pl.left then
					table.insert(moves, { pl = pl, x = center.X + post[pl].dx, z = center.Z + post[pl].dz })
				end
			end
			return C.walkAll(ctx, moves, 16, 14)
		end

		------------------------------------------------------------------------------------------------------------------
		ctx:section("file2", "file d'attente à 2 : pas de manche sans le minimum de joueurs, tir hors manche refusé, sortie de file", function()
			local s0 = stats()
			local p0 = { [a] = ctx:pos(a), [b] = ctx:pos(b) }
			ctx:fire(a, "BattleJoin", "ffa")
			ctx:run(0.5)
			ctx:fire(b, "BattleJoin", "ffa")
			ctx:run(1.5)
			for _, pl in { a, b } do
				local e = C.find(logs[pl].BattleState, isPhase("queued"))
				ctx:step(("%s : inscrit en file (BattleState queued, mode ffa)"):format(pl.name), e ~= nil and e.args[1].mode == "ffa", C.show(e and e.args[1]))
				ctx:step(("%s : activité « battle » réservée"):format(pl.name), C.activityOf(ctx, pl) == "battle", tostring(C.activityOf(ctx, pl)))
			end
			local wq = logs[a].BattleState[#logs[a].BattleState]
			local waiting = wq and wq.args[1].waiting
			ctx:step("Alice voit 2 joueurs sur " .. rules.minPlayers, type(waiting) == "table" and waiting.count == 2 and waiting.min == rules.minPlayers, C.show(wq and wq.args[1]))
			-- tir en file d'attente : refusé par le serveur
			ctx:fire(a, "ThrowSnowball", Vector3.new(0, 0.3, 1).Unit, 0.5)
			ctx:run(1)
			local s1 = stats()
			ctx:step("tir en file d'attente refusé (aucun projectile)", s1.throws == s0.throws and C.find(logs[a].BattleEvent, isType("throw")) == nil, C.show(s1))
			-- double inscription refusée
			local n0 = #logs[a].Notify + 1
			ctx:run(1)
			ctx:fire(a, "BattleJoin", "teams")
			ctx:run(1)
			local busy = C.find(logs[a].Notify, function(p)
				return type(p) == "string" and string.find(p, "battle.error.", 1, true) ~= nil
			end, n0)
			ctx:step("deuxième inscription refusée (Notify battle.error.*)", busy ~= nil, busy and tostring(busy.args[1]))
			ctx:run(Cfg.LobbySeconds + 3)
			local s2 = stats()
			ctx:step(("à 2 en mêlée générale (minimum %d) : aucune manche lancée après %d s de file"):format(rules.minPlayers, Cfg.LobbySeconds), s2.matches == s0.matches, C.show(s2))
			for _, pl in { a, b } do
				local p = ctx:pos(pl)
				ctx:step(("%s : pas déplacé, pas d'attribut InMatch"):format(pl.name), p ~= nil and Kit.dist2(p, p0[pl]) < 3 and C.charAttr(ctx, pl, "InMatch") ~= true)
			end
			ctx:step("aucun décompte reçu", C.find(logs[a].BattleState, isPhase("countdown")) == nil and C.find(logs[b].BattleState, isPhase("countdown")) == nil)
			-- Bruno sort de la file (vraie remote) : activité libérée
			ctx:fire(b, "BattleLeave")
			ctx:run(1)
			ctx:step("Bruno sort de la file : activité libérée", C.activityOf(ctx, b) == nil, tostring(C.activityOf(ctx, b)))
			ctx:step("Alice toujours en file", C.activityOf(ctx, a) == "battle")
			-- seule jusqu'au délai : sortie automatique avec son motif, message et activité libérée
			local from, fromN = #logs[a].BattleState + 1, #logs[a].Notify + 1
			local out = C.await(ctx, logs[a].BattleState, isPhase("left"), Cfg.QueueTimeoutSeconds + 5, from)
			ctx:step(
				("Alice sortie de la file après %d s, motif not_enough_players"):format(Cfg.QueueTimeoutSeconds),
				out ~= nil and out.args[1].reason == "not_enough_players",
				C.show(out and out.args[1])
			)
			ctx:run(1)
			ctx:step("message proposant une autre activité, activité libérée", C.find(logs[a].Notify, function(k)
				return k == "battle.queue.timeout"
			end, fromN) ~= nil and C.activityOf(ctx, a) == nil)
		end)

		local c = ctx:join(1003, "Chloé")
		local d = ctx:join(1004, "David")
		local all = { a, b, c, d }
		post = { [a] = { dx = -36, dz = -6 }, [b] = { dx = -12, dz = -6 }, [c] = { dx = 12, dz = 6 }, [d] = { dx = 36, dz = 6 } }
		local wallet0, goT, matchFrom, sBefore = {}, nil, {}, nil

		------------------------------------------------------------------------------------------------------------------
		ctx:section("depart4", "à 4 : la manche se forme, placement dans l'arène, décompte, tir avant le signal refusé, protection de départ", function()
			local ok = ctx:waitFor(function()
				return ctx:pos(c) ~= nil and ctx:pos(d) ~= nil and ctx:grounded(c) and ctx:grounded(d)
			end, 60)
			ctx:step("Chloé et David ont rejoint le serveur", ok)
			ctx:run(6)
			listen(c)
			listen(d)
			sBefore = stats()
			for _, pl in all do
				wallet0[pl] = C.wallet(ctx, pl)
				matchFrom[pl] = { state = #logs[pl].BattleState + 1, ev = #logs[pl].BattleEvent + 1 }
			end
			ctx:fire(a, "BattleJoin", "ffa")
			ctx:fire(b, "BattleJoin", "ffa")
			ctx:fire(c, "BattleJoin", "ffa")
			ctx:fire(d, "BattleJoin", "ffa")
			local cd = {}
			for _, pl in all do
				local e = C.await(ctx, logs[pl].BattleState, isPhase("countdown"), Cfg.LobbySeconds + 5, matchFrom[pl].state)
				cd[pl] = e and e.args[1]
				ctx:step(("%s : décompte reçu (BattleState countdown)"):format(pl.name), e ~= nil and e.args[1].mode == "ffa" and type(e.args[1].goAt) == "number", C.show(e and e.args[1]))
			end
			ctx:step("une seule manche créée pour les 4", stats().matches - sBefore.matches == 1 and cd[a] and cd[d] and cd[a].matchId == cd[d].matchId, C.show(stats()))
			ctx:run(1)
			for _, pl in all do
				ctx:step(
					("%s : placé sur un point d'apparition de l'arène par le serveur"):format(pl.name),
					nearSpawn(pl) < 6,
					("à %.1f studs d'un point d'apparition, %.0f du centre"):format(nearSpawn(pl), distCenter(pl) or -1)
				)
				ctx:step(("%s : attribut InMatch posé (serveur) et répliqué (client)"):format(pl.name), C.charAttr(ctx, pl, "InMatch") == true and C.clientCharAttr(ctx, pl, "InMatch") == true)
			end
			local seen = {}
			local distinct = true
			for _, pl in all do
				local p = ctx:pos(pl)
				local id = p and ("%d:%d"):format(math.floor(p.X / 4), math.floor(p.Z / 4))
				if id and seen[id] then
					distinct = false
				end
				seen[id or "?"] = true
			end
			ctx:step("quatre points d'apparition différents", distinct)
			-- tir pendant le décompte : refusé
			local s0 = stats()
			shoot(a, b, 1)
			ctx:run(0.8)
			local s1 = stats()
			ctx:step("tir avant le signal refusé", s1.rejectedThrows - s0.rejectedThrows == 1 and s1.throws == s0.throws, C.show(s1))
			for _, pl in all do
				local e = C.await(ctx, logs[pl].BattleEvent, isType("go"), Cfg.CountdownSeconds + 2, matchFrom[pl].ev)
				ctx:step(("%s : signal de départ reçu (BattleEvent go)"):format(pl.name), e ~= nil)
				goT = goT or (e and e.t)
			end
			-- protection de départ : un tir précis sur un joueur protégé ne touche pas
			local from = #logs[b].BattleEvent + 1
			shoot(a, b, 1)
			ctx:run(1.6)
			local thrown = C.find(
				logs[b].BattleEvent,
				isType("throw", function(p)
					return p.owner == C.key(a)
				end),
				from
			)
			local hit = C.find(logs[b].BattleEvent, isType("hit"), from)
			local st = lastStatus(b)
			ctx:step("tir d'Alice accepté après le signal et diffusé à Bruno (BattleEvent throw)", thrown ~= nil, thrown and C.show({ owner = thrown.args[1].owner, id = thrown.args[1].id }))
			ctx:step("Bruno protégé au départ : aucune touche, vie intacte", hit == nil and st ~= nil and st.hp == Cfg.MaxHealth, st and ("vie %s"):format(tostring(st.hp)))
			ctx:run(Cfg.Respawn.ProtectionSeconds)
		end)

		------------------------------------------------------------------------------------------------------------------
		ctx:section("tirs", "tirs et touches validés par le serveur : dégâts, élimination, réapparition protégée, cadence, munitions, arguments", function()
			ctx:step("les 4 joueurs rejoignent leur poste de tir à pied", toPosts(all))
			ctx:run(0.5)
			local from = {}
			for _, pl in all do
				from[pl] = #logs[pl].BattleEvent + 1
			end
			-- 5 touches d'Alice sur Bruno
			volley({ { a, b } }, 5)
			local hits, hps = 0, {}
			for i = from[b], #logs[b].BattleEvent do
				local p = logs[b].BattleEvent[i].args[1]
				if type(p) == "table" and p.type == "hit" and p.victim == C.key(b) and p.attacker == C.key(a) then
					hits += 1
					table.insert(hps, tostring(p.hp))
				end
			end
			local impacts = {}
			for i = from[a], #logs[a].BattleEvent do
				local p = logs[a].BattleEvent[i].args[1]
				if type(p) == "table" and p.type == "impact" then
					table.insert(impacts, ("%s@%.0f,%.1f,%.0f"):format(tostring(p.reason), p.pos.X, p.pos.Y, p.pos.Z))
				end
			end
			local pa, pb = ctx:pos(a), ctx:pos(b)
			ctx:step(
				"5 tirs d'Alice = 5 touches comptées par le serveur sur Bruno",
				hits == 5,
				("%d touche(s), vie : %s ; impacts %s ; Alice %s, Bruno %s"):format(hits, table.concat(hps, " → "), table.concat(impacts, " "), tostring(pa), tostring(pb))
			)
			local firstHit = C.find(logs[b].BattleEvent, isType("hit"), from[b])
			ctx:step(
				("dégâts par touche = %d (valeur serveur, courte distance)"):format(sb.Damage),
				firstHit ~= nil and firstHit.args[1].damage == sb.Damage,
				firstHit and tostring(firstHit.args[1].damage)
			)
			for _, pl in all do
				local e = C.find(
					logs[pl].BattleEvent,
					isType("eliminated", function(p)
						return p.victim == C.key(b) and p.killer == C.key(a)
					end),
					from[pl]
				)
				ctx:step(("%s reçoit l'élimination de Bruno par Alice"):format(pl.name), e ~= nil and e.args[1].counted == true, C.show(e and e.args[1]))
			end
			-- un joueur éliminé ne peut pas tirer
			local s0 = stats()
			shoot(b, a, 0.5)
			ctx:run(0.6)
			local s1 = stats()
			ctx:step("tir d'un joueur éliminé refusé", s1.rejectedThrows - s0.rejectedThrows == 1 and s1.throws == s0.throws, C.show(s1))
			-- réapparition
			local resp = C.await(
				ctx,
				logs[b].BattleEvent,
				isType("respawn", function(p)
					return p.player == C.key(b)
				end),
				Cfg.Respawn.Delay + 2,
				from[b]
			)
			ctx:step(("Bruno réapparaît après %.1f s"):format(Cfg.Respawn.Delay), resp ~= nil)
			ctx:run(0.6)
			local st = lastStatus(b)
			ctx:step(
				"Bruno replacé sur un point d'apparition, vie pleine, protégé",
				nearSpawn(b) < 6 and st ~= nil and st.hp == Cfg.MaxHealth and st.alive == true and st.protectedUntil ~= nil,
				("à %.1f studs, statut %s"):format(nearSpawn(b), C.show(st and { hp = st.hp, alive = st.alive, protectedUntil = st.protectedUntil }))
			)
			local stA = lastStatus(a)
			ctx:step("score d'Alice = 1 (statut serveur)", stA ~= nil and stA.score == 1, stA and tostring(stA.score))
			-- cadence : deux tirs dans la même image = un seul accepté
			ctx:run(1)
			s0 = stats()
			shoot(c, d, 0.5)
			shoot(c, d, 0.5)
			ctx:run(0.8)
			s1 = stats()
			ctx:step("cadence imposée par le serveur : 2 tirs simultanés = 1 accepté, 1 refusé", s1.throws - s0.throws == 1 and s1.rejectedThrows - s0.rejectedThrows == 1, C.show(s1))
			-- arguments : direction nulle (refus du cœur), direction trop longue et charge hors bornes (refus du RemoteRouter)
			local mark = ctx:mark()
			s0 = stats()
			ctx:fireRaw(c, "ThrowSnowball", Vector3.new(0, 0, 0), 0.5)
			ctx:run(0.7)
			ctx:fireRaw(c, "ThrowSnowball", Vector3.new(40, 0, 0), 0.5)
			ctx:run(0.7)
			ctx:fireRaw(c, "ThrowSnowball", Vector3.new(0, 0, 1), 7)
			ctx:run(0.7)
			ctx:fireRaw(c, "ThrowSnowball", "devant", 0.5)
			ctx:run(0.7)
			s1 = stats()
			local invalid = ctx:warningsSince(mark, "invalidArgs")
			ctx:step(
				"direction nulle refusée par le serveur ; direction géante, charge 7 et texte rejetés par le RemoteRouter",
				s1.throws == s0.throws and s1.rejectedThrows - s0.rejectedThrows == 1 and #invalid == 3,
				("tirs +%d, refus +%d, alertes invalidArgs %d"):format(s1.throws - s0.throws, s1.rejectedThrows - s0.rejectedThrows, #invalid)
			)
			-- munitions : David tire à ses pieds sans s'arrêter (impact immédiat : la limite de boules en vol ne joue pas) ;
			-- le serveur compte les boules
			s0 = stats()
			local fired, t0, emptied, minAmmo = 0, ctx.w.now, false, 99
			for _ = 1, 18 do
				ctx:fire(d, "ThrowSnowball", Vector3.new(0.3, -0.95, 0), 0.2)
				fired += 1
				ctx:run(sb.FireCooldown + 0.03)
				local sd = lastStatus(d)
				if sd and sd.ammo == 0 then
					emptied = true
				end
				minAmmo = math.min(minAmmo, sd and sd.ammo or 99)
			end
			s1 = stats()
			local accepted = s1.throws - s0.throws
			local budget = sb.MaxAmmo + (ctx.w.now - t0) / sb.AmmoRegenSeconds + 1
			ctx:step(
				("munitions comptées par le serveur : %d demandes, réserve de %d + 1 boule / %.1f s"):format(fired, sb.MaxAmmo, sb.AmmoRegenSeconds),
				accepted < fired and accepted <= budget and emptied and s1.rejectedThrows > s0.rejectedThrows,
				("%d acceptés (plafond %.1f), %d refusés, réserve minimale vue %s"):format(accepted, budget, s1.rejectedThrows - s0.rejectedThrows, tostring(minAmmo))
			)
			-- tir dans le sol : impact « décor », aucune touche
			local fromC = #logs[c].BattleEvent + 1
			ctx:fire(c, "ThrowSnowball", Vector3.new(0.3, -0.95, 0), 0.5)
			ctx:run(1.2)
			local world = C.find(
				logs[c].BattleEvent,
				isType("impact", function(p)
					return p.reason == "world"
				end),
				fromC
			)
			ctx:step("tir dans le sol : impact sur le décor (raycast serveur), sans touche", world ~= nil and C.find(logs[c].BattleEvent, isType("hit"), fromC) == nil)
			ctx:step("aucun joueur expulsé pendant ces refus", #(ctx.w.kicks or {}) == 0)
		end)

		------------------------------------------------------------------------------------------------------------------
		ctx:section("filet", "filet anti-blocage : un joueur sorti de l'arène est remis sur un point d'apparition", function()
			local mark = ctx:mark()
			local from = #logs[d].BattleEvent + 1
			local p = ctx:pos(d)
			local dx, dz = p.X - center.X, p.Z - center.Z
			local len = math.max(1, math.sqrt(dx * dx + dz * dz))
			local outR = 0
			for _, s in arena.spawns do
				outR = math.max(outR, Kit.dist2(s, center))
			end
			for _, z in arena.zones or {} do
				outR = math.max(outR, Kit.dist2(z.pos, center) + (z.radius or 0))
			end
			outR += Cfg.Recovery.Margin + 8
			local tx, tz = center.X + dx / len * outR, center.Z + dz / len * outR
			local t0 = ctx.w.now
			local arrived = C.walkAll(ctx, { { pl = d, x = tx, z = tz } }, 16, 25)
			ctx:step(("David sort de l'arène à pied (%.0f studs du centre)"):format(distCenter(d) or -1), arrived and (distCenter(d) or 0) > outR - 10, ("marche de %.1f s"):format(ctx.w.now - t0))
			local rec = C.await(ctx, logs[d].BattleEvent, isType("recovered"), Cfg.Recovery.Seconds + 3, from)
			ctx:step(("le serveur le signale récupéré en moins de %d s (BattleEvent recovered)"):format(Cfg.Recovery.Seconds + 3), rec ~= nil)
			ctx:run(0.8)
			ctx:step("David est de retour sur un point d'apparition de l'arène", nearSpawn(d) < 6, ("à %.1f studs d'un point d'apparition"):format(nearSpawn(d)))
			ctx:step(
				"toujours en manche (InMatch), aucune alerte anti-triche pour ce replacement",
				C.charAttr(ctx, d, "InMatch") == true and #ctx:warningsSince(mark, "[AntiExploit] David") == 0,
				tostring(ctx:warningsSince(mark, "[AntiExploit] David")[1])
			)
			ctx:step("David rejoint son poste", toPosts({ d }))
		end)

		------------------------------------------------------------------------------------------------------------------
		local ended = {}
		ctx:section("manche", "manche jusqu'à la limite de temps : éliminations en série, plafond anti-acharnement, fin, classement, récompenses", function()
			toPosts(all)
			local cycles, capSeen = 0, false
			local feedLimit = Cfg.Scoring.FeedLimitPerVictim
			while ctx.w.now - goT < rules.timeLimit - 22 and C.find(logs[a].BattleState, isPhase("ended"), matchFrom[a].state) == nil do
				cycles += 1
				-- Alice élimine Bruno à chaque cycle ; Chloé n'élimine David que 3 fois (vainqueur net)
				local pairs_ = { { a, b } }
				if cycles <= 3 then
					table.insert(pairs_, { c, d })
				end
				volley(pairs_, 5)
				ctx:run(Cfg.Respawn.Delay + 0.6)
				toPosts(all)
				volley({ { b, a }, { d, c } }, 2) -- les autres ripostent (2 touches : personne d'autre n'est éliminé)
				ctx:run(Cfg.Respawn.ProtectionSeconds - 1)
				local stA = lastStatus(a)
				if stA and cycles > feedLimit and stA.score == feedLimit then
					capSeen = true
				end
			end
			local elimA = C.count(
				logs[a].BattleEvent,
				isType("eliminated", function(p)
					return p.killer == C.key(a)
				end),
				matchFrom[a].ev
			)
			local stA = lastStatus(a)
			ctx:step(
				("anti-acharnement : au-delà de %d éliminations de la même victime, le score ne monte plus"):format(feedLimit),
				elimA > feedLimit and stA ~= nil and stA.score == feedLimit and capSeen,
				("%d éliminations de Bruno par Alice en %d cycles, score %s"):format(elimA, cycles, tostring(stA and stA.score))
			)
			for _, pl in all do
				local e = C.await(ctx, logs[pl].BattleState, isPhase("ended"), 40, matchFrom[pl].state)
				ended[pl] = e and e.args[1]
				ctx:step(("%s : fin de manche reçue (BattleState ended)"):format(pl.name), e ~= nil, C.show(e and e.args[1]))
			end
			local endEv = C.find(logs[a].BattleEvent, isType("ended"), matchFrom[a].ev)
			ctx:step(
				"fin à la limite de temps (raison « time »)",
				endEv ~= nil and endEv.args[1].reason == "time" and math.abs((endEv.t - goT) - rules.timeLimit) < 2,
				endEv and ("raison %s, %.1f s après le signal (limite %d)"):format(tostring(endEv.args[1].reason), endEv.t - goT, rules.timeLimit)
			)
			if ended[a] and ended[b] and ended[c] and ended[d] then
				ctx:step(
					"Alice gagne (rang 1, win), Chloé 2e, personne d'autre ne gagne",
					ended[a].rank == 1 and ended[a].win == true and ended[c].rank == 2 and ended[b].win ~= true and ended[c].win ~= true and ended[d].win ~= true,
					("rangs A%s C%s B%s D%s"):format(tostring(ended[a].rank), tostring(ended[c].rank), tostring(ended[b].rank), tostring(ended[d].rank))
				)
				ctx:step(
					"scores et éliminations = comptes du serveur",
					ended[a].score == feedLimit and ended[a].eliminations == elimA and ended[c].score == 3 and ended[b].deaths == elimA,
					C.show({ a = ended[a].score, elimA = ended[a].eliminations, c = ended[c].score, mortsB = ended[b].deaths })
				)
				ctx:step("manche non interrompue, sans égalité", ended[a].aborted ~= true and ended[a].draw ~= true)
			end
			ctx:run(2)
			local s1 = stats()
			ctx:step("4 participants actifs récompensés (une récompense chacun)", s1.rewarded - sBefore.rewarded == 4 and s1.ended - sBefore.ended == 1, C.show(s1))
			local gains = {}
			for _, pl in all do
				local text, total = C.walletGain(wallet0[pl], C.wallet(ctx, pl))
				gains[pl] = total
				ctx:step(("%s : récompense annoncée et portefeuille crédité"):format(pl.name), ended[pl] ~= nil and ended[pl].reward == true and total > 0, text)
			end
			-- Les pièces ne sont pas comparées entre joueurs : d'autres versements légitimes tombent pendant la manche (par exemple
			-- la découverte d'un lieu en marchant dans l'arène). Jetons de bataille : montant de Config/Rewards selon le résultat.
			local rw = ctx:smod("ReplicatedStorage", "Config", "Rewards").Activities.battle
			local wa, wb = C.wallet(ctx, a), C.wallet(ctx, b)
			local ta, tb = (wa.tokens or 0) - (wallet0[a].tokens or 0), (wb.tokens or 0) - (wallet0[b].tokens or 0)
			ctx:step(
				("jetons : vainqueur +%d (win), dernier +%d (finish) — montants de Config/Rewards"):format(rw.tokens.win, rw.tokens.finish),
				ta == rw.tokens.win and tb == rw.tokens.finish,
				("Alice +%d, Bruno +%d"):format(ta, tb)
			)
			local _ = gains
		end)

		------------------------------------------------------------------------------------------------------------------
		ctx:section("apres", "après la manche : joueurs libérés sur place, tir refusé, nouvelle inscription possible", function()
			for _, pl in all do
				ctx:step(
					("%s : InMatch retiré (serveur et client), activité libérée"):format(pl.name),
					C.charAttr(ctx, pl, "InMatch") ~= true and C.clientCharAttr(ctx, pl, "InMatch") ~= true and C.activityOf(ctx, pl) == nil,
					("InMatch=%s activité=%s"):format(tostring(C.charAttr(ctx, pl, "InMatch")), tostring(C.activityOf(ctx, pl)))
				)
			end
			local s0 = stats()
			local from = #logs[b].BattleEvent + 1
			shoot(a, b, 0.5)
			ctx:run(1)
			local s1 = stats()
			ctx:step("tir après la manche refusé, aucune touche", s1.throws == s0.throws and C.find(logs[b].BattleEvent, isType("hit"), from) == nil, C.show(s1))
			-- les joueurs restent dans l'arène (aucun retour automatique au village) et repartent à pied sans être recalés
			local mark = ctx:mark()
			local p = ctx:pos(a)
			local okWalk = C.walkAll(ctx, { { pl = a, x = p.X - 30, z = p.Z + 30 } }, 16, 8)
			ctx:step("Alice repart à pied librement (aucun recalage, aucun replacement)", okWalk and #ctx:warningsSince(mark, "[AntiExploit]") == 0 and nearSpawn(a) > 6)
			local fromS = #logs[a].BattleState + 1
			ctx:fire(a, "BattleJoin", "ffa")
			ctx:run(1.2)
			ctx:step("nouvelle inscription acceptée tout de suite après la manche", C.find(logs[a].BattleState, isPhase("queued"), fromS) ~= nil and C.activityOf(ctx, a) == "battle")
			ctx:run(1)
			ctx:fire(a, "BattleLeave")
			ctx:run(1)
			ctx:step("sortie de file : activité libérée", C.activityOf(ctx, a) == nil)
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
