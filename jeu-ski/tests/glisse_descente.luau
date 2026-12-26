-- Descente libre mesurée par le serveur (DescentValidator) sur la vraie piste de test, avec la physique de glisse,
-- et cas de fin : arrivée, hors piste, saut de position, trop court ; délai entre récompenses (GlissePolicy).
local Terrain = require("./lib/Terrain")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local Descent = require("../src/ServerScriptService/Glisse/DescentValidator")
local Policy = require("../src/ServerScriptService/Glisse/GlissePolicy")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local PisteTest = require("../src/ReplicatedStorage/Config/Tracks/PisteTest")
local ProgCfg = require("../src/ReplicatedStorage/Config/Progression")
local EconomyCfg = require("../src/ReplicatedStorage/Config/Economy")
local V = Terrain.V

local passed, failed = 0, 0
local function check(name: string, cond: boolean, detail: any?)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name .. (if detail ~= nil then " -> " .. tostring(detail) else ""))
	end
end

local prep = TrackKit.prepare(PisteTest)
local ctxD = { trackDifficulty = ProgCfg.TrackDifficulty, discipline = "ski", userId = 9 }
check("seuil de durée = anti-farm Économie", Config.descent.minRunSeconds == EconomyCfg.AntiFarm.minRunSeconds)
check("seuil freestyle = règle Économie pour son temps de référence", Config.freestyle.minRunSeconds == EconomyCfg.minRunSecondsFor(Config.freestyle.refSeconds))

-- 1. Vraie descente : physique sur le terrain de piste_test, pilote qui suit l'axe
local sample = Terrain.fromHeight(Config, function(x, z)
	return (TrackKit.heightAt(prep, x, z))
end)
local function descend(disc, startS, maxSeconds, mutate)
	local ctx = Physics.newContext(Config, V, disc)
	local p0 = TrackKit.pointAt(prep, startS)
	local g = sample(V.new(p0.x, p0.y + 1, p0.z))
	local s = Physics.newState(ctx, g.position, Physics.yawOf(V.new(p0.tx, 0, p0.tz)))
	s.grounded, s.normal = true, g.normal
	local pr0 = TrackKit.project(prep, s.pos.X, s.pos.Z)
	local run = Descent.newRun(Config, TrackKit, PisteTest, prep, 0, pr0.s, "test")
	local t, nextS, reason = 0, 0, nil
	while t < maxSeconds do
		local pr = TrackKit.project(prep, s.pos.X, s.pos.Z)
		local tangentYaw = math.atan2(-pr.tx, -pr.tz)
		local steer = math.clamp(-Physics.wrapAngle(tangentYaw - s.yaw) * 2 - pr.lateral * 0.04, -1, 1)
		if s.crashed then
			Physics.step(ctx, s, { steer = 0, tuck = 0, brake = 0, jump = true }, sample, 0)
		end
		Physics.step(ctx, s, { steer = steer, tuck = 0.5, brake = 0, jump = false }, sample, 1 / 30)
		t += 1 / 30
		if mutate then
			mutate(t, s)
		end
		if t >= nextS then
			nextS = t + 1 / Config.descent.sampleRate
			reason = Descent.push(run, { t = t, x = s.pos.X, y = s.pos.Y, z = s.pos.Z })
			if reason then
				break
			end
		end
	end
	return run, reason, t
end

for _, disc in { "ski", "snowboard" } do
	local run, reason, t = descend(disc, 2, 200)
	local summary, req = Descent.finish(run, reason, ctxD)
	check(
		disc .. " : descente complète jusqu'à l'arrivée",
		reason == "finished" and summary.completed,
		tostring(reason) .. " à " .. math.floor(t) .. " s, " .. math.floor(summary.distance) .. " studs"
	)
	check(disc .. " : distance ≈ longueur de piste", summary.distance >= prep.length - 30 and summary.distance <= prep.length + 5, summary.distance)
	check(disc .. " : vitesse moyenne plausible (≤ max)", summary.avgSpeed > 5 and summary.avgSpeed <= Config.world.maxSpeed, summary.avgSpeed)
	check(disc .. " : requête Progression descent", req ~= nil and req.activity == "descent" and req.result == "finish" and req.content == PisteTest.id)
	check(disc .. " : facteur dans [0,1] et difficulté de la piste", req ~= nil and req.factor > 0 and req.factor <= 1 and req.difficulty == ProgCfg.TrackDifficulty[PisteTest.difficulty])
	check(disc .. " : txId borné", req ~= nil and #req.txId <= 64 and req.txId == "descent:test:9")
	print(string.format("%s : %.0f s, %.0f studs, %.1f studs/s, facteur %.2f", disc, summary.durationSec, summary.distance, summary.avgSpeed, req and req.factor or -1))
end

-- 2. Saut de position (retour au départ / téléportation vers l'avant) : fin AVANT le saut, progression non comptée
do
	local jumped = false
	local run, reason = descend("ski", 2, 60, function(t, s)
		if t > 8 and not jumped then
			jumped = true
			local p = TrackKit.pointAt(prep, prep.length - 50)
			s.pos = V.new(p.x, p.y + 0.5, p.z)
		end
	end)
	local summary, _ = Descent.finish(run, reason, ctxD)
	check("téléportation vers l'avant : fin « jump »", reason == "jump", reason)
	check("téléportation : progression illégale non comptée", summary.distance < prep.length * 0.6, summary.distance)
	check("téléportation lointaine : marquée suspecte, non récompensée", summary.suspicious >= 1 and not summary.valid)
end

-- 3. Sortie de piste prolongée -> fin « off_track »
do
	local run = Descent.newRun(Config, TrackKit, PisteTest, prep, 0, 0, "off")
	local reason = nil
	for i = 1, 80 do
		local t = i / 10
		local p = if t < 2 then TrackKit.pointAt(prep, t * 20) else TrackKit.worldPoint(prep, 40, PisteTest.bounds.playableHalfWidth + 60)
		local y = if t < 2 then p.y else TrackKit.heightAt(prep, p.x, p.z)
		reason = reason or Descent.push(run, { t = t, x = p.x, y = y, z = p.z })
	end
	check("hors piste prolongé : fin « off_track »", reason == "off_track" or reason == "jump", reason)
end

-- 4. Trop court -> pas de récompense ; échantillons invalides ignorés
do
	local run = Descent.newRun(Config, TrackKit, PisteTest, prep, 0, 0, "short")
	for i = 1, 50 do
		local p = TrackKit.pointAt(prep, i * 2)
		Descent.push(run, { t = i / 10, x = p.x, y = p.y, z = p.z })
	end
	check("échantillon NaN ignoré", Descent.push(run, { t = 0 / 0, x = 0, y = 0, z = 0 }) == nil)
	local _, req = Descent.finish(run, "ended", ctxD)
	check("descente courte (5 s, 100 studs) : pas de récompense", req == nil)
end

-- 4ter. Récapitulatif (Économie) : vitesse max mesurée par le serveur, figures validées comptées
do
	local run = Descent.newRun(Config, TrackKit, PisteTest, prep, 0, 0, "recap")
	for i = 1, 100 do -- 10 s à 30 studs/s le long de l'axe
		local p = TrackKit.pointAt(prep, i * 3)
		Descent.push(run, { t = i / 10, x = p.x, y = p.y, z = p.z })
	end
	Descent.addTrick(run, 600)
	Descent.addTrick(run, 1e9) -- borné
	Descent.addTrick(run, 0 / 0) -- ignoré (0 point)
	local summary = Descent.finish(run, "ended", ctxD)
	check("récap : vitesse max mesurée (≈ 30 studs/s)", summary.maxSpeed > 25 and summary.maxSpeed <= Config.world.maxSpeed, summary.maxSpeed)
	check("récap : figures comptées", summary.tricksLanded == 3, summary.tricksLanded)
	check("récap : points bornés par figure", summary.trickScore == 600 + Config.tricks.maxTrickScore, summary.trickScore)
	local fsvc = require("@lune/fs").readFile("src/ServerScriptService/Glisse/DescentService.server.luau")
	check(
		"service : descente seulement sur une piste autorisée (canEnterTrack, audit M5)",
		fsvc:find("canEnter%(player, t%.def%.id, now%)") ~= nil and fsvc:find("P%.canEnterTrack") ~= nil and fsvc:find("res%.ok == true") ~= nil
	)
	check("service : figures VALIDÉES par le serveur (FreestyleApi.trickLanded)", fsvc:find("FreestyleApi%.trickLanded:connect") ~= nil and fsvc:find("Descent%.addTrick") ~= nil)
end

-- 4bis. Arrêt immobile sur la piste : non compté dans la durée payée (QA D3)
do
	local run = Descent.newRun(Config, TrackKit, PisteTest, prep, 0, 0, "idle")
	local t = 0
	for i = 1, 50 do -- 5 s à 20 studs/s
		t = i / 10
		local p = TrackKit.pointAt(prep, i * 2)
		Descent.push(run, { t = t, x = p.x, y = p.y, z = p.z })
	end
	local p = TrackKit.pointAt(prep, 100)
	for i = 1, 1200 do -- 120 s immobile
		Descent.push(run, { t = t + i / 10, x = p.x, y = p.y, z = p.z })
	end
	local summary = Descent.finish(run, "ended", ctxD)
	check("arrêt de 120 s exclu de la durée (≈ 5 s comptées)", summary.durationSec > 4.5 and summary.durationSec < 5.5, summary.durationSec)
end

-- 5. Délai entre deux récompenses (freestyle et descente)
do
	local paid = {}
	check("première récompense autorisée", (Policy.rewardAllowed(paid, "descent", 0, 3.5, Config.rewardCycleFraction)))
	Policy.markRewarded(paid, "descent", 0)
	local ok, wait = Policy.rewardAllowed(paid, "descent", 60, 3.5, Config.rewardCycleFraction)
	check("seconde récompense trop tôt refusée", not ok and wait > 0, wait)
	check("après le délai, autorisée", (Policy.rewardAllowed(paid, "descent", 3.5 * 60 * Config.rewardCycleFraction + 1, 3.5, Config.rewardCycleFraction)))
	check("autre activité indépendante", (Policy.rewardAllowed(paid, "freestyle", 60, 4, Config.rewardCycleFraction)))
	check("temps NaN refusé", not Policy.rewardAllowed(paid, "descent", 0 / 0, 3.5, 0.75))
end

-- 6. Un seul chemin de versement : la Glisse mesure, Économie verse
do
	local fs = require("@lune/fs")
	local svc = fs.readFile("src/ServerScriptService/Glisse/DescentService.server.luau")
	local code = svc:gsub("%-%-[^\n]*", "")
	check("DescentService ne verse rien (pas de reportActivity / grant)", code:find("reportActivity") == nil and code:find("%.grant%(") == nil)
	check("DescentService émet la mesure", svc:find("Api%.descentFinished:fire%(player, summary, req%)") ~= nil)
	local api = fs.readFile("src/ServerScriptService/Glisse/DescentApi.luau")
	check("DescentApi.setHandler conservé pour Économie (seul chemin de versement)", api:find("function DescentApi%.setHandler") ~= nil)
	check("DescentService appelle le handler d'Économie", svc:find("pcall%(handler, player, summary, req%)") ~= nil)
end

-- 7. Revue Technique tour 3
do
	local fs = require("@lune/fs")
	local defs = {}
	for _, name in fs.readDir("src/ReplicatedStorage/Config/Tracks") do
		if name ~= "init.luau" and name:match("%.luau$") then
			table.insert(defs, (require("../src/ReplicatedStorage/Config/Tracks/" .. name:gsub("%.luau$", ""))))
		end
	end
	check("pistes lues", #defs >= 10, #defs)
	local okAll, worst = true, ""
	for _, def in defs do
		if def.medals and def.medals.gold then
			local m = Descent.minRunSeconds(Config, def, 1)
			if m >= def.medals.gold then
				okAll, worst = false, def.id .. " " .. m .. " >= " .. def.medals.gold
			end
		end
	end
	check("seuil par piste : une descente au temps d'or reste payable sur toutes les pistes", okAll, worst)
	-- règle Économie : max(8, min(20, floor(0,6 × or)))
	check("règle Économie : or 11 s -> 8 s", Descent.minRunSeconds(Config, { medals = { gold = 11 } }) == 8)
	check("part parcourue : or 31 s × 0,5 -> max(8, floor(9,3)) = 9 s", Descent.minRunSeconds(Config, { medals = { gold = 31 } }, 0.5) == 9)
	check("part faible : plancher 8 s", Descent.minRunSeconds(Config, { medals = { gold = 31 } }, 0.25) == 8)
	check("règle Économie : or 18 s -> 10 s", Descent.minRunSeconds(Config, { medals = { gold = 18 } }) == 10)
	check("règle Économie : or 31 s -> 18 s", Descent.minRunSeconds(Config, { medals = { gold = 31 } }) == 18)
	check("règle Économie : race.parTime.fast prioritaire", Descent.minRunSeconds(Config, { race = { parTime = { fast = 20 } }, medals = { gold = 31 } }) == 12)
	check("règle fournie par Économie utilisée", Descent.minRunSeconds(Config, { medals = { gold = 31 } }, 1, function()
		return 5
	end) == 5)
	local EconomyCfg2 = require("../src/ReplicatedStorage/Config/Economy")
	if type(EconomyCfg2.minRunSecondsFor) == "function" then
		for _, g in { 11, 18, 21, 26, 31, 60 } do
			check("même résultat qu'Economy.minRunSecondsFor (" .. g .. " s)", Descent.minRunSeconds(Config, { medals = { gold = g } }, 0.5) == math.min(20, EconomyCfg2.minRunSecondsFor(g * 0.5)))
		end
	end
	check("seuil plafonné à minRunSeconds", Descent.minRunSeconds(Config, { medals = { gold = 300 } }, 1) == Config.descent.minRunSeconds)
	check("seuil sans médailles = minRunSeconds", Descent.minRunSeconds(Config, {}, 1) == Config.descent.minRunSeconds)
	local svc = fs.readFile("src/ServerScriptService/Glisse/DescentService.server.luau")
	check("descente : délai serveur entre deux descentes récompensables", svc:find('Policy%.rewardAllowed%(paid, "descent"') ~= nil)
	check("descente : startedAtServer (GetServerTimeNow)", svc:find("startedAtServer = Workspace:GetServerTimeNow%(%)") ~= nil)
	local fsvc = fs.readFile("src/ServerScriptService/Glisse/FreestyleService.server.luau")
	check("freestyle : startedAtServer (GetServerTimeNow)", fsvc:find("startedAtServer = Workspace:GetServerTimeNow%(%)") ~= nil and fsvc:find("summary%.startedAtServer") ~= nil)
	local srv = fs.readFile("src/ServerScriptService/Glisse/GlisseServer.server.luau")
	check("accès piste : refus si Progression absent", srv:find("return false %-%- piste identifiée mais accès invérifiable") ~= nil)
end

print(string.format("glisse_descente : %d réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests en échec")
end
