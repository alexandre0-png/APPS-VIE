-- Tests du modèle de HUD de bataille (client, pur) : événements serveur non fiables, projectiles, killfeed, expiration, parité balistique.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Model = require("../src/ReplicatedStorage/Shared/UI/BattleHudModel")
local SnowBallistics = require("../src/ReplicatedStorage/Shared/SnowBallistics")
local ServerBallistics = require("../src/ServerScriptService/SnowBattle/Ballistics")
local Competitions = require("../src/ReplicatedStorage/Config/Competitions")

local cfg, hud = Competitions.Battle, Competitions.BattleHud
local sb = cfg.Snowball

local function new()
	return Model.new(cfg, hud, "me", SnowBallistics)
end

local function status(extra)
	local s = { type = "status", phase = "running", hp = 80, maxHp = 100, ammo = 6, maxAmmo = 8, alive = true, score = 2, scores = { me = 2 }, round = 1, rounds = 1 }
	for k, v in extra or {} do
		s[k] = v
	end
	return s
end

H.test("parité balistique : le client affiche exactement la trajectoire que le serveur simule", function()
	local origin = { X = 1, Y = 5, Z = -3 }
	local dir = ServerBallistics.launchVelocity({ X = 0.6, Y = 0.3, Z = 0.74 }, 0.7, sb)
	for _, t in { 0.1, 0.5, 1.2, 3.9 } do
		local a = ServerBallistics.positionAt(origin, dir, t, sb)
		local b = SnowBallistics.positionAt(origin, dir, t, sb)
		H.ok(math.abs(a.X - b.X) < 1e-9 and math.abs(a.Y - b.Y) < 1e-9 and math.abs(a.Z - b.Z) < 1e-9, "t = " .. t)
	end
end)

H.test("état personnel : vie, munitions, score ; sorti du match = HUD vidé", function()
	local m = new()
	H.eq(m:healthFraction(), 0)
	m:onEvent(status(), 10)
	H.ok(m.inMatch)
	H.eq(m:healthFraction(), 0.8)
	H.eq(m.status.ammo, 6)
	H.eq(m.status.score, 2)
	m:onEvent(status({ hp = 20 }), 11)
	H.ok(m:healthFraction() < hud.LowHealthFraction)
	m:onEvent({ type = "ended", reason = "time" }, 12) -- le SEUL message de simulation que le serveur envoie à la fin
	H.ok(not m.inMatch)
	H.eq(m.status, nil)
	-- valeurs invalides : bornées, jamais d'erreur
	m:onEvent(status({ hp = 0 / 0, ammo = math.huge, maxHp = -5 }), 13)
	H.eq(m.status.hp, 0)
	H.eq(m.status.maxHp, cfg.MaxHealth)
	H.eq(m.status.ammo, 0)
end)

H.test("projectiles : tir, position prédite, impact, durée de vie, plafond visible, événements invalides ignorés", function()
	local m = new()
	m:onEvent({ type = "throw", id = 1, owner = "a", origin = { X = 0, Y = 5, Z = 0 }, vel = { X = 0, Y = 0, Z = 100 }, at = 100 }, 100)
	local list = m:projectilePositions(100.2)
	H.eq(#list, 1)
	H.ok(list[1].pos.Z > 15 and list[1].pos.Z < 21, "avance de ~20 studs en 0,2 s : " .. list[1].pos.Z)
	H.ok(list[1].pos.Y < 5, "chute")
	m:onEvent({ type = "impact", id = 1, pos = { X = 0, Y = 1, Z = 30 }, reason = "world" }, 100.4)
	H.eq(#m:projectilePositions(100.5), 0)
	H.eq(#m.impacts, 1)
	-- perte du message d'impact : expire seul
	m:onEvent({ type = "throw", id = 2, owner = "a", origin = { X = 0, Y = 5, Z = 0 }, vel = { X = 0, Y = 50, Z = 50 }, at = 200 }, 200)
	m:expire(200 + sb.MaxLifetime + 1)
	H.eq(#m.order, 0)
	-- plafond
	for i = 1, hud.MaxVisibleProjectiles + 20 do
		m:onEvent({ type = "throw", id = 1000 + i, owner = "a", origin = { X = 0, Y = 5, Z = 0 }, vel = { X = 0, Y = 0, Z = 80 }, at = 300 }, 300)
	end
	H.eq(#m.order, hud.MaxVisibleProjectiles)
	-- entrées hostiles
	for _, bad in
		{
			5,
			"x",
			{},
			{ type = 5 },
			{ type = "throw" },
			{ type = "throw", id = 0 / 0, owner = "a", origin = {}, vel = {} },
			{ type = "throw", id = 9, owner = "a", origin = { X = 0 / 0, Y = 0, Z = 0 }, vel = { X = 0, Y = 0, Z = 0 } },
		}
	do
		m:onEvent(bad, 300)
	end
	H.eq(#m.order, hud.MaxVisibleProjectiles, "aucun projectile fantôme")
end)

H.test("touches, élimination, réapparition, killfeed borné et expirant", function()
	local m = new()
	m:onEvent(status(), 10)
	m:onEvent({ type = "hit", attacker = "me", victim = "b", damage = 20, hp = 80 }, 10.1)
	H.eq(#m.hitMarkers, 1)
	H.ok(not m.hitMarkers[1].kill)
	m:onEvent({ type = "hit", attacker = "c", victim = "me", damage = 20, hp = 60 }, 10.2)
	H.eq(#m.damageFlashes, 1)
	m:onEvent({ type = "eliminated", killer = "me", victim = "b", counted = true }, 10.3)
	H.ok(m.hitMarkers[#m.hitMarkers].kill, "marqueur d'élimination")
	H.ok(not m.dead)
	m:onEvent({ type = "eliminated", killer = "c", victim = "me", counted = true }, 11)
	H.ok(m.dead)
	m:onEvent({ type = "respawn", player = "me" }, 13)
	H.ok(not m.dead)
	for i = 1, 20 do
		m:onEvent({ type = "eliminated", killer = "k" .. i, victim = "v" .. i }, 14)
	end
	H.eq(#m.killfeed, hud.KillfeedMax)
	m:expire(14 + hud.KillfeedSeconds + 1)
	H.eq(#m.killfeed, 0)
	H.eq(#m.hitMarkers, 0)
end)

H.test("mort : compte à rebours de réapparition affiché depuis l'état serveur", function()
	local m = new()
	m:onEvent(status({ alive = false, respawnAt = 25 }), 22)
	H.ok(m.dead)
	H.eq(m:respawnIn(22), 3)
	H.eq(m:respawnIn(26), 0)
	m:onEvent(status(), 26)
	H.eq(m:respawnIn(26), 0)
end)

H.test("lancer : confort local (phase, vie, cadence, munitions) ; charge bornée ; visée valide", function()
	local m = new()
	local ok, why = m:canThrow(0)
	H.ok(not ok)
	H.eq(why, "not_running")
	m:onEvent(status(), 10)
	H.ok(m:canThrow(10))
	m:markThrown(10)
	ok, why = m:canThrow(10 + sb.FireCooldown / 2)
	H.ok(not ok)
	H.eq(why, "cooldown")
	H.ok(m:canThrow(10 + sb.FireCooldown + 0.01))
	m:onEvent(status({ ammo = 0.9 }), 12)
	ok, why = m:canThrow(12)
	H.eq(why, "no_ammo")
	m:onEvent(status({ alive = false, respawnAt = 20 }), 12)
	ok, why = m:canThrow(12)
	H.eq(why, "dead")
	H.eq(Model.charge(0, hud), 0)
	H.eq(Model.charge(-1, hud), 0)
	H.eq(Model.charge(0 / 0, hud), 0)
	H.eq(Model.charge(hud.ChargeSeconds * 5, hud), 1)
	H.ok(math.abs(Model.charge(hud.ChargeSeconds / 2, hud) - 0.5) < 1e-9)
	local d = Model.aimDirection({ X = 0, Y = 3, Z = 4 })
	H.ok(math.abs(math.sqrt(d.X ^ 2 + d.Y ^ 2 + d.Z ^ 2) - 1) < 1e-9)
	H.eq(Model.aimDirection({ X = 0, Y = 0, Z = 0 }), nil)
	H.eq(Model.aimDirection({ X = 0 / 0, Y = 0, Z = 1 }), nil)
	H.eq(Model.aimDirection(nil), nil)
end)

H.test("bannières : départ, manche, fin ; expirent ; la fin vide les projectiles", function()
	local m = new()
	m:onEvent({ type = "go", round = 1 }, 5)
	H.eq(m.banner.kind, "go")
	m:onEvent({ type = "round_end", round = 1, winner = 2 }, 50)
	H.eq(m.banner.kind, "round_end")
	H.eq(m.banner.winner, 2)
	m:onEvent({ type = "throw", id = 1, owner = "a", origin = { X = 0, Y = 0, Z = 0 }, vel = { X = 0, Y = 0, Z = 1 }, at = 50 }, 50)
	m:expire(50 + hud.RoundEndBannerSeconds + 1)
	H.eq(m.banner, nil)
	m:onEvent({ type = "round_start", round = 2 }, 58)
	m:onEvent({ type = "ended", reason = "time" }, 60)
	H.eq(m.banner, nil, "la fiche de résultat prend le relais")
	H.eq(#m.order, 0)
end)

H.test("sons : uniquement des CLÉS de Config/Sounds (jamais d'id), toutes présentes dans le catalogue quand il est intégré", function()
	local keys = {}
	for name, key in hud.Sounds do
		H.eq(type(key), "string", name .. " : clé de Config/Sounds attendue (pas d'id)")
		keys[name] = key
	end
	for _, needed in { "throw", "hit", "hurt", "eliminated", "roundStart", "win", "impact", "countdown3", "countdown2", "countdown1", "go", "checkpoint", "finish" } do
		H.ok(keys[needed], "son " .. needed .. " configuré")
	end
	local path = if fs.isDir("src") then "src/ReplicatedStorage/Config/Sounds.luau" else "jeu-ski/src/ReplicatedStorage/Config/Sounds.luau"
	if fs.isFile(path) then
		local src = fs.readFile(path)
		for name, key in keys do
			H.ok(string.find(src, "\n\t" .. key .. " = {", 1, true), name .. " : clé « " .. key .. " » absente de Config/Sounds")
		end
	end
end)

H.test("retours de touche : chiffre de dégâts au point d'impact, flèche de provenance, score en manches, remise sur le terrain", function()
	local m = new()
	m:onEvent(status(), 0)
	m:onEvent({ type = "hit", attacker = "me", victim = "x", damage = 19.6, hp = 60, pos = { X = 1, Y = 2, Z = 3 } }, 1)
	H.eq(#m.damageNumbers, 1)
	H.eq(m.damageNumbers[1].damage, 20)
	H.eq(m.damageNumbers[1].pos.Y, 2)
	m:onEvent({ type = "hit", attacker = "me", victim = "x", damage = 0 / 0, pos = { X = 1, Y = 2, Z = 3 } }, 1)
	m:onEvent({ type = "hit", attacker = "me", victim = "x", damage = 5, pos = "x" }, 1)
	H.eq(#m.damageNumbers, 1, "dégâts ou position invalides : aucun chiffre")
	m:onEvent({ type = "hit", attacker = "x", victim = "y", damage = 20, pos = { X = 0, Y = 0, Z = 0 } }, 1)
	H.eq(#m.damageNumbers, 1, "le coup d'un autre n'affiche rien")
	m:onEvent({ type = "hit", attacker = "x", victim = "me", damage = 20, from = { X = 10, Y = 0, Z = 0 } }, 2)
	H.eq(m.damageFlashes[1].fromPos.X, 10)
	m:expire(2 + hud.HurtArrowSeconds + 0.1)
	H.eq(#m.damageFlashes, 0, "la flèche expire")
	m:expire(1 + hud.DamageNumberSeconds + 0.1)
	H.eq(#m.damageNumbers, 0, "le chiffre expire")
	-- fin de manche : titre gardé pendant l'entracte, manches par faction
	m:onEvent({ type = "round_end", round = 1, winner = "red", wins = { red = 2, blue = 1, bad = "x" } }, 10)
	H.eq(m.banner.wins.red, 2)
	H.eq(m.banner.wins.bad, nil)
	m:expire(10 + hud.BannerSeconds + 0.5)
	H.ok(m.banner ~= nil, "fin de manche encore affichée au-delà du délai des autres bannières")
	m:expire(10 + hud.RoundEndBannerSeconds + 0.5)
	H.eq(m.banner, nil)
	m:onEvent({ type = "recovered", player = "autre" }, 20)
	H.eq(m.banner, nil)
	m:onEvent({ type = "recovered", player = "me" }, 20)
	H.eq(m.banner.kind, "recovered")
end)

H.test("direction d'un coup : 0 devant, 90 à droite, ±180 derrière, -90 à gauche, indéterminée sur place", function()
	local b = Model.bearing
	-- caméra vers -Z (défaut Roblox) ; joueur à l'origine
	H.ok(math.abs(b(0, -1, 0, 0, 0, -10)) < 1e-6, "devant")
	H.ok(math.abs(b(0, -1, 0, 0, 10, 0) - 90) < 1e-6, "à droite")
	H.ok(math.abs(b(0, -1, 0, 0, -10, 0) + 90) < 1e-6, "à gauche")
	H.ok(math.abs(math.abs(b(0, -1, 0, 0, 0, 10)) - 180) < 1e-6, "derrière")
	-- caméra vers +X : la source en -Z est alors à gauche
	H.ok(math.abs(b(1, 0, 0, 0, 0, -10) + 90) < 1e-6)
	H.eq(b(0, -1, 5, 5, 5, 5), nil, "même position")
	H.eq(b(0, 0, 0, 0, 1, 1), nil, "caméra sans direction")
	H.eq(b(0, -1, 0, 0, 0 / 0, 1), nil, "valeur invalide")
end)

H.test("journal : révision à chaque changement, même quand le nombre de lignes est plafonné", function()
	local m = new()
	for i = 1, hud.KillfeedMax do
		m:onEvent({ type = "eliminated", killer = "k", victim = "v" .. i }, 1)
	end
	local r = m.feedRevision
	m:onEvent({ type = "eliminated", killer = "k", victim = "dernier" }, 2)
	H.eq(#m.killfeed, hud.KillfeedMax)
	H.ok(m.feedRevision ~= r, "nouvelle ligne affichée malgré la liste pleine")
	r = m.feedRevision
	m:expire(3)
	H.eq(m.feedRevision, r, "rien de nouveau : pas de reconstruction")
end)

H.finish("battle_client")
