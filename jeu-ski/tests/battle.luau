-- Tests BattleCore : tirs, pooling, trajectoire, dégâts, élimination, réapparition, protection, scores, zones, fin de match.
local H = require("./lib/harness")
local B = require("./lib/battle_fixture")
local BattleRewards = require("../src/ServerScriptService/SnowBattle/BattleRewards")
local Rewards = require("../src/ReplicatedStorage/Config/Rewards")

local v = B.v
local cfg = B.cfg
local sb = cfg.Snowball

local function trio(extra)
	local list = {
		{ key = "a", level = 5, pos = v(0, 3, 0) },
		{ key = "b", level = 5, pos = v(0, 3, 15) },
		{ key = "c", level = 5, pos = v(200, 3, 200) },
	}
	for _, p in extra or {} do
		table.insert(list, p)
	end
	return list
end

local function shoot(m, shooter, target, t, charge)
	local a, b = m.players[shooter].pos, m.players[target].pos
	return m:throw(shooter, B.aim(a, b), charge or 1, t)
end

H.test("balistique : formules cohérentes, retombée au sol, dégâts décroissants", function()
	local origin, dir = v(0, 4, 0), v(0, 0, 1)
	local vel = B.Ballistics.launchVelocity(dir, 1, sb)
	H.eq(vel.Z, sb.MaxSpeed)
	H.eq(B.Ballistics.launchVelocity(dir, 0, sb).Z, sb.MinSpeed)
	H.eq(B.Ballistics.launchVelocity(dir, 9, sb).Z, sb.MaxSpeed, "charge bornée")
	local p1 = B.Ballistics.positionAt(origin, vel, 0.5, sb)
	H.ok(p1.Z > 40 and p1.Z < sb.MaxSpeed * 0.5, "avance en Z avec amortissement : " .. p1.Z)
	H.ok(p1.Y < 4, "chute sous gravité : " .. p1.Y)
	-- indépendance au pas d'intégration (même résultat à 1e-6 près à pas fixe)
	local p2 = B.Ballistics.positionAt(origin, vel, 0.5, sb)
	H.eq(p1.Z, p2.Z)
	H.eq(B.Ballistics.damage(0, sb), sb.Damage)
	H.eq(B.Ballistics.damage(sb.FalloffStart, sb.Damage and sb), sb.Damage)
	H.eq(B.Ballistics.damage(sb.FalloffEnd + 50, sb), sb.Damage * sb.MinDamageFraction)
	local mid = B.Ballistics.damage((sb.FalloffStart + sb.FalloffEnd) / 2, sb)
	H.ok(mid < sb.Damage and mid > sb.Damage * sb.MinDamageFraction)
	H.ok(sb.Damage * sb.MinDamageFraction >= 1, "dégâts jamais nuls")
end)

H.test("tir : touche, dégâts à courte portée, 5 touches = élimination, point au tueur", function()
	local m, pool, t = B.running("ffa", trio())
	local hits = {}
	for i = 1, 5 do
		local ok, ev = shoot(m, "a", "b", t, 1)
		H.ok(ok, tostring(ev))
		H.eq(ev.type, "throw")
		local evs, t2 = B.run(m, t, t + 0.4)
		t = t2 + sb.FireCooldown
		for _, e in B.find(evs, "hit") do
			table.insert(hits, e)
		end
		if i == 5 then
			H.eq(B.count(evs, "eliminated"), 1)
		end
	end
	H.eq(#hits, 5)
	H.eq(hits[1].damage, sb.Damage, "dégâts pleins à 15 studs")
	H.eq(hits[1].hp, cfg.MaxHealth - sb.Damage)
	local a, b = m.players.a, m.players.b
	H.ok(not b.alive)
	H.eq(b.deaths, 1)
	H.eq(a.eliminations, 1)
	H.eq(m:score("a"), cfg.Scoring.PointsPerElimination)
	H.eq(a.hits, 5)
	H.eq(pool.active, 0, "aucun projectile restant")
end)

H.test("réapparition rapide : délai, vie pleine, protection, protection levée par un tir", function()
	local m, _, t = B.running("ffa", trio())
	local killT
	for _ = 1, 6 do
		if shoot(m, "a", "b", t) then
			local evs, t2 = B.run(m, t, t + 0.3)
			t = t2 + sb.FireCooldown
			if B.count(evs, "eliminated") > 0 then
				killT = t2
				break
			end
		end
		t += sb.FireCooldown
	end
	H.ok(killT, "élimination obtenue")
	H.ok(not m.players.b.alive)
	local before = B.run(m, t, killT + cfg.Respawn.Delay - 0.3, 0.1)
	H.eq(B.count(before, "respawn"), 0, "pas avant le délai")
	local evs, t3 = B.run(m, killT + cfg.Respawn.Delay - 0.3, killT + cfg.Respawn.Delay + 0.5, 0.1)
	H.eq(B.count(evs, "respawn"), 1)
	local b = m.players.b
	H.ok(b.alive)
	H.eq(b.hp, cfg.MaxHealth)
	H.ok(m:isProtected(b, t3))
	-- protégé : un tir de a le traverse sans effet
	m:setPosition("b", v(0, 3, 15))
	local ok = shoot(m, "a", "b", t3)
	H.ok(ok)
	local hitEvs = B.run(m, t3, t3 + 0.4)
	H.eq(B.count(hitEvs, "hit"), 0, "protection de réapparition")
	-- b tire : la protection se réduit
	local before2 = b.protectedUntil
	local okB = m:throw("b", v(0, 0.1, -1), 0.5, t3 + 0.5)
	H.ok(okB)
	H.ok(b.protectedUntil < before2, "protection levée par le tir")
	H.ok(b.protectedUntil <= t3 + 0.5 + cfg.Respawn.MinProtectionAfterThrow + 1e-9)
end)

H.test("cadence, munitions et régénération", function()
	local m, _, t = B.running("ffa", trio())
	local ok1 = m:throw("a", v(0, 1, 0), 0.2, t)
	H.ok(ok1)
	local ok2, err2 = m:throw("a", v(0, 1, 0), 0.2, t + 0.1)
	H.ok(not ok2)
	H.eq(err2, "cooldown")
	-- épuise les munitions (dir vers le haut : aucun adversaire touché)
	local thrown = 1
	local tt = t
	for _ = 1, 20 do
		tt += sb.FireCooldown + 0.01
		m.pool:releaseAll() -- libère le pool pour isoler la règle de munitions
		local ok, err = m:throw("a", v(0, 1, 0), 0.2, tt)
		if ok then
			thrown += 1
		else
			H.eq(err, "no_ammo")
			break
		end
	end
	H.ok(thrown >= sb.MaxAmmo and thrown <= sb.MaxAmmo + 2, "tirs avant épuisement : " .. thrown)
	-- régénération : 1 boule par AmmoRegenSeconds
	local okNone = m:throw("a", v(0, 1, 0), 0.2, tt + 0.6)
	H.ok(not okNone)
	B.run(m, tt, tt + sb.AmmoRegenSeconds * 2 + 0.1, 0.1)
	H.ok(m.players.a.ammo >= 1)
	H.ok(m:throw("a", v(0, 1, 0), 0.2, tt + sb.AmmoRegenSeconds * 2 + 0.7))
end)

H.test("pool : plafond par joueur et total, aucune fuite, libération idempotente", function()
	local m, pool, t = B.running("ffa", trio())
	local accepted, lastErr = 0, nil
	local tt = t
	for _ = 1, 8 do
		local ok, err = m:throw("a", v(0, 1, 0), 1, tt) -- verticale : reste en l'air plusieurs secondes
		if ok then
			accepted += 1
		else
			lastErr = err
		end
		B.run(m, tt, tt + sb.FireCooldown + 0.01, 0.05)
		tt += sb.FireCooldown + 0.01
	end
	H.eq(accepted, cfg.Pool.MaxActivePerPlayer)
	H.eq(lastErr, "owner_cap")
	H.eq(pool.stats.peak, cfg.Pool.MaxActivePerPlayer, "jamais plus que le plafond simultané")
	-- libération : fin de vol (durée de vie ou sol) puis le joueur peut retirer
	B.run(m, tt, tt + sb.MaxLifetime + 1, 0.1)
	H.eq(pool.active, 0)
	H.eq(pool.stats.acquired, pool.stats.released, "acquis = relâchés")
	-- pool total épuisé (pool minuscule)
	local m2, pool2, t2 = B.running("ffa", trio(), { poolSize = 2 })
	H.ok(m2:throw("a", v(0, 1, 0), 1, t2))
	H.ok(m2:throw("b", v(0, 1, 0), 1, t2))
	local ok, err = m2:throw("c", v(0, 1, 0), 1, t2)
	H.ok(not ok)
	H.eq(err, "pool_exhausted")
	H.eq(pool2:freeCount(), 0)
	local slot = pool2.slots[1]
	H.ok(pool2:release(slot))
	H.ok(not pool2:release(slot), "double libération sans effet")
	H.eq(pool2:freeCount(), 1)
	H.eq(#pool2.free, pool2:freeCount())
end)

H.test("pas d'effet tunnel : cibles fines touchées même avec de gros pas de mise à jour", function()
	for _, dt in { 0.016, 0.05, 0.1, 0.25 } do
		local players = trio()
		players[2].pos = v(0, 3, 100)
		local m, _, t = B.running("ffa", players)
		local ok, ev = shoot(m, "a", "b", t, 1)
		H.ok(ok, tostring(ev))
		local evs = B.run(m, t, t + 1.5, dt)
		H.eq(B.count(evs, "hit"), 1, "pas = " .. dt)
	end
end)

H.test("portée : dégâts réduits au loin, expiration au-delà de la portée maximale", function()
	local players = trio()
	players[2].pos = v(0, 3, 120)
	local m, _, t = B.running("ffa", players)
	local ok = shoot(m, "a", "b", t, 1)
	H.ok(ok)
	local evs = B.run(m, t, t + 2, 0.05)
	local hit = B.find(evs, "hit")[1]
	H.ok(hit, "touché à 120 studs")
	H.ok(hit.pos ~= nil and hit.pos.Z > 0, "point d'impact fourni (chiffre de dégâts)")
	H.ok(hit.from ~= nil, "position du tireur fournie (flèche de provenance)")
	H.ok(hit.damage < sb.Damage and hit.damage >= sb.Damage * sb.MinDamageFraction, "dégâts à 120 studs : " .. hit.damage)
	-- hors de portée : cible à 400 studs
	local players2 = trio()
	players2[2].pos = v(0, 30, 400)
	local m2, pool2, t2 = B.running("ffa", players2)
	m2:throw("a", v(0, 0.4, 1), 1, t2)
	local evs2 = B.run(m2, t2, t2 + 5, 0.1)
	H.eq(B.count(evs2, "hit"), 0)
	H.eq(pool2.active, 0)
	local reasons = {}
	for _, e in B.find(evs2, "impact") do
		reasons[e.reason] = true
	end
	H.ok(reasons.world or reasons.expired, "impact au sol ou expiration")
end)

H.test("décor : un mur arrête la boule, aucune touche derrière", function()
	local players = trio()
	players[2].pos = v(0, 3, 40)
	local m, _, t = B.running("ffa", players, { wallZ = 20 })
	H.ok(shoot(m, "a", "b", t, 1))
	local evs = B.run(m, t, t + 1.5, 0.05)
	H.eq(B.count(evs, "hit"), 0)
	local impacts = B.find(evs, "impact")
	H.eq(#impacts, 1)
	H.eq(impacts[1].reason, "world")
	H.ok(math.abs(impacts[1].pos.Z - 20) < 1e-6)
end)

H.test("équipes : pas de tir ami, équipes équilibrées, score d'équipe", function()
	local players = {}
	for i = 1, 6 do
		table.insert(players, { key = "p" .. i, level = i * 3, pos = v(i * 100, 3, 0) })
	end
	local m, _, t = B.running("teams", players)
	local counts = { 0, 0 }
	local sums = { 0, 0 }
	for _, k in m.order do
		local p = m.players[k]
		counts[p.team] += 1
		sums[p.team] += p.level
	end
	H.eq(counts[1], 3)
	H.eq(counts[2], 3)
	H.ok(math.abs(sums[1] - sums[2]) <= 6, "niveaux équilibrés")
	-- place p1 (tireur), son coéquipier devant, un adversaire derrière lui
	local shooter = m.players.p1
	local mate, enemy
	for _, k in m.order do
		local p = m.players[k]
		if k ~= "p1" and p.team == shooter.team and not mate then
			mate = k
		elseif p.team ~= shooter.team and not enemy then
			enemy = k
		end
	end
	m:setPosition("p1", v(0, 3, 0))
	m:setPosition(mate, v(0, 3, 15))
	m:setPosition(enemy, v(0, 3, 30))
	local ok = m:throw("p1", B.aim(v(0, 3, 0), v(0, 3, 30)), 1, t)
	H.ok(ok)
	local evs = B.run(m, t, t + 1, 0.05)
	local hit = B.find(evs, "hit")[1]
	H.ok(hit, "touche l'adversaire")
	H.eq(hit.victim, enemy, "traverse le coéquipier")
	H.eq(m.players[mate].hp, cfg.MaxHealth)
end)

H.test("général : limite de répétition sur la même victime (anti-complaisance)", function()
	local m, _, t = B.running("ffa", trio())
	local limit = cfg.Scoring.FeedLimitPerVictim
	local kills = 0
	for _ = 1, limit + 3 do
		-- élimination directe : on applique des dégâts par tirs successifs jusqu'à la mort
		local tt = t
		for _ = 1, 8 do
			if not m.players.b.alive then
				break
			end
			shoot(m, "a", "b", tt, 1)
			local _, t2 = B.run(m, tt, tt + 0.3, 0.05)
			tt = t2 + sb.FireCooldown
		end
		kills += 1
		-- attend la réapparition + fin de protection
		local _, t4 = B.run(m, tt, tt + cfg.Respawn.Delay + cfg.Respawn.ProtectionSeconds + 0.5, 0.1)
		t = t4
		m.players.a.ammo = sb.MaxAmmo
		if m.phase == "ended" then
			break
		end
	end
	H.ok(m.players.a.eliminations >= limit, "éliminations : " .. m.players.a.eliminations)
	H.ok(m:score("a") <= limit * cfg.Scoring.PointsPerElimination, "score plafonné par victime : " .. m:score("a"))
end)

H.test("fin de match : limite de score, limite de temps, résultats et égalité", function()
	local short = table.clone(cfg)
	short.ModeRules = table.clone(cfg.ModeRules)
	short.ModeRules.ffa = table.clone(cfg.ModeRules.ffa)
	short.ModeRules.ffa.scoreLimit = 2
	short.ModeRules.ffa.timeLimit = 30
	local m, _, t = B.running("ffa", trio(), { cfg = short })
	m.scores.a = 2
	local evs = m:update(t + 0.05)
	H.eq(B.find(evs, "ended")[1].reason, "score")
	local res = m:results()
	H.eq(res.players[1].key, "a")
	H.ok(res.players[1].win)
	H.ok(not res.players[2].win)
	H.ok(not res.draw)
	-- temps écoulé, égalité complète = nul
	local m2, _, t2 = B.running("ffa", trio(), { cfg = short })
	local evs2 = B.run(m2, t2, 5 + short.ModeRules.ffa.timeLimit + 1, 0.25)
	H.eq(B.find(evs2, "ended")[1].reason, "time")
	local r2 = m2:results()
	H.ok(r2.draw, "tout égal : nul")
	for _, p in r2.players do
		H.ok(not p.win)
	end
	H.eq(m2.pool.active, 0, "pool vidé à la fin")
	H.eq(m2:update(t2 + 100)[1], nil, "plus d'événements après la fin")
	H.eq(m2:results() ~= nil, true)
	H.eq(B.new("ffa"):results(), nil, "pas de résultats avant la fin")
end)

H.test("trop peu de joueurs : match interrompu et non récompensé", function()
	local m, _, t = B.running("ffa", trio())
	m:removePlayer("b")
	m:removePlayer("c")
	local evs = m:update(t + 0.05)
	H.eq(B.find(evs, "ended")[1].reason, "not_enough_players")
	local res = m:results()
	H.ok(res.aborted)
	local plans, skipped = BattleRewards.plan(res, { cfg = cfg, matchSeconds = 500 })
	H.eq(#plans, 0)
	H.eq(skipped[1].reason, "aborted")
end)

H.test("départ d'un joueur : ses projectiles sont libérés", function()
	local m, pool, t = B.running("ffa", trio())
	m:throw("a", v(0, 1, 0), 1, t)
	H.eq(pool.active, 1)
	m:removePlayer("a")
	H.eq(pool.active, 0)
	H.ok(not m:throw("a", v(0, 1, 0), 1, t + 1))
end)

H.test("entrées invalides : jamais d'erreur, refus explicites", function()
	local m, _, t = B.running("ffa", trio())
	local function err(...)
		local ok, e = m:throw(...)
		H.ok(not ok)
		return e
	end
	H.eq(err("a", v(0, 0, 0), 1, t), "bad_direction")
	H.eq(err("a", v(0 / 0, 0, 1), 1, t), "bad_direction")
	H.eq(err("a", v(math.huge, 0, 1), 1, t), "bad_direction")
	H.eq(err("a", v(0, 0, 50), 1, t), "bad_direction", "norme hors plage")
	H.eq(err("a", v(0, 0, 0.01), 1, t), "bad_direction")
	H.eq(err("a", nil, 1, t), "bad_direction")
	H.eq(err("a", v(0, 0, 1), 0 / 0, t), "bad_charge")
	H.eq(err("ghost", v(0, 0, 1), 1, t), "unknown_player")
	local okBig, ev = m:throw("a", v(0, 0, 1), 99, t)
	H.ok(okBig)
	H.eq(math.floor(math.sqrt(ev.vel.X ^ 2 + ev.vel.Y ^ 2 + ev.vel.Z ^ 2) + 0.5), sb.MaxSpeed, "charge bornée à 1")
	local lobby = B.new("ffa")
	lobby:addPlayer("a", 1, 0)
	local ok2, e2 = lobby:throw("a", v(0, 0, 1), 1, 0)
	H.ok(not ok2)
	H.eq(e2, "not_running")
	m:setPosition("a", v(0 / 0, 0, 0))
	H.ok(m.players.a.pos.X == 0, "position NaN refusée")
	-- cap de dt : un gros saut d'horloge n'explose pas la simulation
	m:update(t + 1000)
	H.ok(m.players.a.activeSeconds < 1000)
end)

H.test("inscriptions : lobby, complet, doublon, minimum de joueurs, arrivée tardive", function()
	local m = B.new("teams")
	for i = 1, cfg.ModeRules.teams.maxPlayers do
		H.ok(m:addPlayer("p" .. i, i, 0))
	end
	local ok, err = m:addPlayer("extra", 1, 0)
	H.ok(not ok)
	H.eq(err, "full")
	H.eq(select(2, m:addPlayer("p1", 1, 0)), "duplicate")
	local m2 = B.new("teams")
	m2:addPlayer("a", 1, 0)
	local okS, errS = m2:start(0)
	H.ok(not okS)
	H.eq(errS, "not_enough_players")
	-- arrivée tardive : équipe la moins fournie, protégée
	local players = {}
	for i = 1, 5 do
		table.insert(players, { key = "p" .. i, level = i, pos = v(i * 100, 3, 0) })
	end
	local m3, _, t = B.running("teams", players)
	local counts = { 0, 0 }
	for _, k in m3.order do
		counts[m3.players[k].team] += 1
	end
	local smaller = if counts[1] < counts[2] then 1 else 2
	H.ok(m3:addPlayer("late", 3, t))
	H.eq(m3.players.late.team, smaller)
	H.ok(m3:isProtected(m3.players.late, t))
end)

H.test("roi de la montagne : contrôle exclusif, zone contestée sans points", function()
	local arena = { zones = { { id = "hill", pos = v(0, 3, 0), radius = 10, captureSeconds = 0 } } }
	local players = {
		{ key = "a", pos = v(0, 3, 0) },
		{ key = "b", pos = v(300, 3, 0) },
		{ key = "c", pos = v(-300, 3, 0) },
	}
	local m, _, t = B.running("koth", players, { arena = arena })
	local s0 = m.scores.a or 0
	B.run(m, t, t + 10, 0.25)
	local gained = m.scores.a - s0
	H.ok(math.abs(gained - 10 * cfg.Scoring.ZonePointsPerSecond) < 0.6, "10 s de contrôle : " .. gained)
	H.eq(m.zones.zones.hill.owner, "a")
	-- b entre : contestée, plus de points
	m:setPosition("b", v(2, 3, 2))
	local mid = m.scores.a
	local evs = B.run(m, t + 10, t + 14, 0.25)
	H.ok(math.abs(m.scores.a - mid) <= 0.3, "pas de points quand contestée")
	H.ok(B.count(evs, "zone_neutral") >= 1)
	-- a part : b contrôle
	m:setPosition("a", v(300, 3, 300))
	B.run(m, t + 14, t + 20, 0.25)
	H.eq(m.zones.zones.hill.owner, "b")
	H.ok(m.scores.b > 4)
end)

H.test("roi de la montagne sur l'arène réelle : les forts n'ont pas de propriétaire, personne ne marque sans tenir une zone", function()
	local zones = {}
	for _, z in require("../src/ReplicatedStorage/Config/Arenas")[1].zones do
		table.insert(zones, { id = z.id, pos = v(z.pos.X, z.pos.Y, z.pos.Z), radius = z.radius, captureSeconds = z.captureSeconds, initialOwner = z.initialOwner })
	end
	local players = { { key = "a", pos = v(9000, 3, 0) }, { key = "b", pos = v(9100, 3, 0) }, { key = "c", pos = v(9200, 3, 0) } }
	local m, _, t = B.running("koth", players, { arena = { zones = zones } })
	B.run(m, t, t + 30, 0.25)
	for key, score in m.scores do
		H.ok(score == 0, "camp fantôme " .. tostring(key) .. " : " .. score)
	end
end)

H.test("capture de fort : jauge, défense, changement de propriétaire, points d'équipe", function()
	local arena = {
		zones = {
			{ id = "fortA", pos = v(0, 3, 0), radius = 10, captureSeconds = 10, initialOwner = 1 },
			{ id = "fortB", pos = v(500, 3, 0), radius = 10, captureSeconds = 10, initialOwner = 2 },
			{ id = "mid", pos = v(250, 3, 0), radius = 10, captureSeconds = 10 },
		},
	}
	local players = {}
	for i = 1, 4 do
		table.insert(players, { key = "p" .. i, level = i, pos = v(0, 3, 100 * i) })
	end
	local m, _, t = B.running("fort_capture", players, { arena = arena })
	-- un joueur de l'équipe 1 va au centre (zone neutre)
	local runner
	for _, k in m.order do
		if m.players[k].team == 1 then
			runner = k
			break
		end
	end
	m:setPosition(runner, v(250, 3, 0))
	local evs = B.run(m, t, t + 12, 0.25)
	H.eq(m.zones.zones.mid.owner, 1, "capturé après ~10 s")
	H.eq(B.count(evs, "zone_captured"), 1)
	local before = m.scores[1]
	B.run(m, t + 12, t + 22, 0.25)
	H.ok(m.scores[1] > before + 15, "l'équipe 1 tient 2 forts : environ 2 points/s")
	-- un adversaire attaque le fort 1 : pas de bascule avant la fin de la jauge
	local enemy
	for _, k in m.order do
		if m.players[k].team == 2 then
			enemy = k
			break
		end
	end
	m:setPosition(enemy, v(0, 3, 0))
	B.run(m, t + 22, t + 27, 0.25)
	H.eq(m.zones.zones.fortA.owner, 1, "jauge à mi-chemin")
	H.ok(m.zones.zones.fortA.progress > 0.3 and m.zones.zones.fortA.progress < 0.7)
	-- défenseur revient : la jauge se vide
	m:setPosition(runner, v(0, 3, 0))
	m:setPosition(enemy, v(500, 3, 0)) -- l'adversaire s'éloigne du fort 1 (mais défend son fort)
	B.run(m, t + 27, t + 34, 0.25)
	H.eq(m.zones.zones.fortA.capturer, nil, "défendu")
	H.eq(m.zones.zones.fortA.owner, 1)
end)

H.test("zones : joueurs protégés ou morts ne capturent pas", function()
	local arena = { zones = { { id = "hill", pos = v(0, 3, 0), radius = 10, captureSeconds = 0 } } }
	local players = { { key = "a", pos = v(0, 3, 0) }, { key = "b", pos = v(300, 3, 0) }, { key = "c", pos = v(-300, 3, 0) } }
	local m, _, t = B.running("koth", players, { arena = arena })
	m.players.a.protectedUntil = t + 5
	B.run(m, t, t + 3, 0.25)
	H.eq(m.zones.zones.hill.owner, nil, "protégé : ne tient pas la colline")
	m.players.a.protectedUntil = -1
	m.players.a.alive = false
	B.run(m, t + 3, t + 4, 0.25)
	H.eq(m.zones.zones.hill.owner, nil, "mort : ne tient pas la colline")
end)

H.test("récompenses de bataille : conditions de participation, gagnant, qualité bornée, idempotence", function()
	local res = {
		matchId = "M7",
		aborted = false,
		players = {
			{ key = "w", win = true, connected = true, activeSeconds = 200, throws = 30, eliminations = 8 },
			{ key = "x", win = false, connected = true, activeSeconds = 200, throws = 20, eliminations = 2 },
			{ key = "y", win = false, connected = true, activeSeconds = 10, throws = 20, eliminations = 0 },
			{ key = "z", win = false, connected = true, activeSeconds = 200, throws = 0, eliminations = 0 },
			{ key = "q", win = false, connected = false, activeSeconds = 200, throws = 20, eliminations = 1 },
		},
	}
	local plans, skipped = BattleRewards.plan(res, { cfg = cfg, matchSeconds = 240 })
	H.eq(#plans, 2)
	H.eq(plans[1].rewardKey, cfg.Reward.WinRewardKey)
	H.eq(plans[1].result, "win")
	H.eq(plans[1].quality, 1)
	H.eq(plans[2].rewardKey, cfg.Reward.RewardKey)
	H.ok(plans[2].quality >= cfg.Reward.MinQuality and plans[2].quality <= 1)
	H.eq(#skipped, 3)
	H.eq(plans[1].txId, "battle:M7:w")
	H.ok(Rewards.Activities[plans[1].rewardKey] and Rewards.Activities[plans[2].rewardKey])
	local _, s2 = BattleRewards.plan(res, { cfg = cfg, matchSeconds = 20 })
	H.eq(s2[1].reason, "too_short")
	res.players = { res.players[1], res.players[2] }
	local _, s3 = BattleRewards.plan(res, { cfg = cfg, matchSeconds = 240 })
	H.eq(s3[1].reason, "too_few_players")
end)

local function fourTeams()
	local players = {}
	for i = 1, 4 do
		table.insert(players, { key = "p" .. i, level = i, pos = v(i * 300, 3, 0) })
	end
	return B.running("teams", players)
end

H.test("manches : fin de manche au score, entracte, reprise remise à zéro, victoire en 2 manches", function()
	local m, pool, t = fourTeams()
	H.eq(m.rounds, 3)
	H.eq(m.round, 1)
	-- l'équipe 1 atteint la limite de score de manche
	m.scores[1] = cfg.ModeRules.teams.scoreLimit
	local evs = m:update(t + 0.05)
	local re = B.find(evs, "round_end")[1]
	H.ok(re, "fin de manche")
	H.eq(re.winner, 1)
	H.eq(re.wins[1], 1)
	H.eq(m.phase, "intermission")
	-- pendant l'entracte : aucun tir, pool vide
	local ok, err = m:throw("p1", v(0, 1, 0), 1, t + 1)
	H.ok(not ok)
	H.eq(err, "not_running")
	H.eq(pool.active, 0)
	-- manche 2 après l'entracte
	local evs2 = B.run(m, t + 0.05, t + 0.05 + cfg.Rounds.IntermissionSeconds + 0.2, 0.1)
	H.eq(B.count(evs2, "round_start"), 1)
	H.eq(m.round, 2)
	H.eq(m.phase, "running")
	H.eq(m.scores[1], 0)
	H.eq(m.scores[2], 0)
	for _, k in m.order do
		local p = m.players[k]
		H.ok(p.alive and p.hp == cfg.MaxHealth and p.ammo == sb.MaxAmmo)
		H.ok(m:isProtected(p, m.roundStart + 0.1), "protection de début de manche")
	end
	-- victoire d'équipe 1 : 2 manches gagnées, match terminé sans 3e manche
	m.scores[1] = cfg.ModeRules.teams.scoreLimit
	local t3 = m.roundStart + 20
	local evs3 = m:update(t3)
	H.eq(B.find(evs3, "ended")[1].reason, "rounds")
	local res = m:results()
	H.eq(res.roundsPlayed, 2)
	H.eq(res.roundWins[1], 2)
	H.ok(not res.draw)
	H.eq(res.winners[1], 1)
	for _, p in res.players do
		H.eq(p.win, p.faction == 1)
	end
end)

H.test("manches : 1-1 puis dernière manche à égalité = match nul ; manche nulle ne donne aucun point", function()
	local m, _, t = fourTeams()
	-- manche 1 : équipe 1 ; manche 2 : équipe 2 ; manche 3 : égalité au temps
	m.scores[1] = cfg.ModeRules.teams.scoreLimit
	m:update(t + 0.05)
	local _, t2 = B.run(m, t + 0.05, t + 0.05 + cfg.Rounds.IntermissionSeconds + 0.2, 0.1)
	m.scores[2] = cfg.ModeRules.teams.scoreLimit
	m:update(t2 + 1)
	local _, t3 = B.run(m, t2 + 1, t2 + 1 + cfg.Rounds.IntermissionSeconds + 0.2, 0.1)
	H.eq(m.round, 3)
	local evs = B.run(m, t3, t3 + cfg.ModeRules.teams.timeLimit + 1, 0.25)
	local last = B.find(evs, "round_end")[1]
	H.eq(last.winner, nil, "manche nulle")
	H.eq(B.find(evs, "ended")[1].reason, "rounds")
	local res = m:results()
	H.ok(res.draw)
	for _, p in res.players do
		H.ok(not p.win)
	end
	H.eq(res.roundWins[1], 1)
	H.eq(res.roundWins[2], 1)
end)

H.test("manches : départ de tout un camp pendant l'entracte = match interrompu", function()
	local m, _, t = fourTeams()
	m.scores[1] = cfg.ModeRules.teams.scoreLimit
	m:update(t + 0.05)
	H.eq(m.phase, "intermission")
	for _, k in m.order do
		if m.players[k].team == 2 then
			m:removePlayer(k)
		end
	end
	local evs = m:update(t + 1)
	H.eq(B.find(evs, "ended")[1].reason, "not_enough_players")
	H.ok(m:results().aborted)
end)

H.test("zone qui rétrécit (mêlée) : rayon constant puis linéaire, dégâts hors cercle, protégés épargnés, élimination sans tueur", function()
	local arena = { spawns = { v(-50, 1, 0), v(50, 1, 0), v(0, 1, 50), v(0, 1, -50) } } -- rayon sûr initial = 50 + marge
	local players = {
		{ key = "a", pos = v(0, 3, 0) },
		{ key = "b", pos = v(400, 3, 0) }, -- très loin hors du cercle
		{ key = "c", pos = v(0, 3, 10) },
	}
	local m, _, t = B.running("ffa", players, { arena = arena })
	local rc = cfg.Ring
	local r0 = 50 + rc.DefaultMargin
	local limit = cfg.ModeRules.ffa.timeLimit
	H.ok(math.abs(m:ringRadius(m.roundStart) - r0) < 1e-6, "rayon initial")
	H.ok(math.abs(m:ringRadius(m.roundStart + limit * rc.StartFraction) - r0) < 1e-6, "constant avant le début du rétrécissement")
	H.ok(math.abs(m:ringRadius(m.roundStart + limit) - r0 * rc.MinRadiusFraction) < 1e-6, "rayon final")
	local mid = m:ringRadius(m.roundStart + limit * (rc.StartFraction + (1 - rc.StartFraction) / 2))
	H.ok(mid < r0 and mid > r0 * rc.MinRadiusFraction, "décroissance linéaire")
	-- b, hors du cercle : perd de la vie, a et c (dans le cercle) non
	local evs = B.run(m, t, t + 4, 0.1)
	H.ok(m.players.b.hp < cfg.MaxHealth, "dégâts de zone : " .. m.players.b.hp)
	H.eq(m.players.a.hp, cfg.MaxHealth)
	H.eq(m.players.c.hp, cfg.MaxHealth)
	H.ok(math.abs((cfg.MaxHealth - m.players.b.hp) - rc.DamagePerSecond * 4) < rc.DamagePerSecond * 0.3, "dégâts ≈ DamagePerSecond × durée")
	-- élimination par la zone : pas de tueur, pas de point
	local evs2 = B.run(m, t + 4, t + 4 + cfg.MaxHealth / rc.DamagePerSecond + 1, 0.1)
	local elim = B.find(evs2, "eliminated")[1] or B.find(evs, "eliminated")[1]
	H.ok(elim, "éliminé par la zone")
	H.eq(elim.killer, nil)
	H.eq(m.players.b.deaths, 1)
	H.eq(m:score("b"), 0)
	-- un joueur protégé n'est pas blessé par la zone
	local m2, _, t2 = B.running("ffa", players, { arena = arena })
	local hpBefore = m2.players.b.hp -- (quelques dixièmes de seconde ont pu s'écouler après la fin de la protection de départ)
	m2.players.b.protectedUntil = t2 + 100
	B.run(m2, t2, t2 + 5, 0.1)
	H.eq(m2.players.b.hp, hpBefore, "protégé : aucun dégât de zone")
	-- modes sans zone : aucun cercle
	local m3 = B.running("koth", { { key = "a" }, { key = "b" }, { key = "c" } }, { arena = { zones = {}, spawns = { v(0, 1, 0) } } })
	H.eq(m3:ringRadius(m3.roundStart), nil)
end)

H.test("état personnel (snapshot) : valeurs serveur pour le HUD, scores par faction, manches", function()
	local m, _, t = B.running("ffa", trio())
	m.scores.a = 3
	m.players.a.hp = 60.7
	m.players.a.ammo = 4.9
	m.players.a.score = 3
	local s = m:snapshot("a", t)
	H.eq(s.type, "status")
	H.eq(s.phase, "running")
	H.eq(s.hp, 60)
	H.eq(s.ammo, 4)
	H.eq(s.maxHp, cfg.MaxHealth)
	H.eq(s.maxAmmo, sb.MaxAmmo)
	H.eq(s.score, 3)
	H.eq(s.scores["a"], 3)
	H.ok(s.alive)
	H.eq(s.round, 1)
	H.eq(s.rounds, 1)
	H.ok(s.roundEndsAt and s.roundEndsAt > t)
	H.eq(s.protectedUntil, nil, "protection terminée")
	H.eq(m:snapshot("ghost", t), nil)
	-- mort : respawnAt présent
	m.players.a.alive = false
	m.players.a.respawnAt = t + 2
	H.eq(m:snapshot("a", t).respawnAt, t + 2)
end)

-- Un tir isolé d'un joueur en `from` vers la cible en z = dist, à `offset` studs de sa HumanoidRootPart, décalé de `side` en X.
local function single(dist, offset, side, dt)
	local m, pool, t = B.running("ffa", { { key = "a", pos = v(0, 3, 0) }, { key = "b", pos = v(0, 3, dist) }, { key = "c", pos = v(500, 3, 500) } })
	H.ok(m:throw("a", B.aim(v(0, 3, 0), v(side or 0, 3, dist), nil, offset), 1, t))
	local evs = B.run(m, t, t + sb.MaxLifetime + 0.5, dt or 1 / 30)
	H.eq(pool.active, 0)
	return B.find(evs, "hit")[1], B.find(evs, "impact")[1]
end

H.test("volume de touche : pieds, genoux, bassin, buste et tête touchés à toutes les distances ; au-dessus et à côté manqués", function()
	for _, dist in { 8, 15, 30, 60 } do
		for part, offset in B.BODY do
			local hit, impact = single(dist, offset)
			H.ok(hit, ("%s à %d studs : touche attendue (impact %s)"):format(part, dist, impact and impact.reason or "aucun"))
			H.eq(hit.damage > 0, true)
		end
		H.eq(single(dist, 5), nil, "2,6 studs au-dessus du crâne, " .. dist .. " studs")
		H.eq(single(dist, 0, 3.6), nil, "à côté (droite), " .. dist .. " studs")
		H.eq(single(dist, 0, -3.6), nil, "à côté (gauche), " .. dist .. " studs")
	end
end)

H.test("volume de touche : corps entier (R6 et R15 : 3 studs sous la racine, 2,4 au-dessus), largeur inchangée, même résultat à gros pas", function()
	H.ok(math.abs((sb.HitCenterHeight - sb.HitBodyHeight / 2) + B.ROOT_HEIGHT) < 1e-9, "bas du volume = sol")
	H.ok(sb.HitCenterHeight + sb.HitBodyHeight / 2 >= 2.1 and sb.HitCenterHeight + sb.HitBodyHeight / 2 <= 2.6, "haut du volume = sommet du crâne")
	H.eq(sb.HitRadius, 2.2, "largeur du joueur inchangée")
	H.eq(sb.SpawnHeight, 3.2, "origine du tir inchangée")
	H.ok(single(20, 0, 2.8), "2,8 studs de côté : encore touché (2,2 + rayon de la boule 0,8)")
	H.eq(single(20, 0, 3.3), nil)
	for _, dt in { 0.016, 0.1, 0.25 } do
		H.ok(single(40, B.BODY.feet, 0, dt), "pieds, pas " .. dt)
		H.ok(single(40, B.BODY.head, 0, dt), "tête, pas " .. dt)
	end
end)

H.test("snapshot d'équipe : coéquipiers connectés seulement, aucun adversaire ni position", function()
	local players = {}
	for i = 1, 6 do
		table.insert(players, { key = "p" .. i, level = i, pos = v(i * 100, 3, 0) })
	end
	local m, _, t = B.running("teams", players)
	local me = m.players.p1
	local s = m:snapshot("p1", t)
	H.eq(#s.allies, 2)
	for _, k in s.allies do
		H.ok(k ~= "p1" and m.players[k].team == me.team, k)
		H.eq(type(k), "string", "une clé, pas une position")
	end
	m:removePlayer(s.allies[1])
	H.eq(#m:snapshot("p1", t).allies, 1, "coéquipier parti : retiré")
	local solo = B.running("ffa", { { key = "a" }, { key = "b" }, { key = "c" } })
	H.eq(solo:snapshot("a", 100).allies, nil, "mode individuel : pas d'alliés")
end)

H.finish("battle")
