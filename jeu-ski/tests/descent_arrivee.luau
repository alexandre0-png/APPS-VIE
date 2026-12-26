-- Aire d'arrivée : un skieur arrêté après la ligne ne doit pas déclencher de « descentes » de 0 stud (avis « trop courte »
-- en boucle). Rejoue la boucle d'échantillonnage de DescentService (10 Hz) avec DescentValidator sur une vraie piste.
local H = require("./lib/harness")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Descent = require("../src/ServerScriptService/Glisse/DescentValidator")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local Track = require("../src/ReplicatedStorage/Config/Tracks/VerteSousBois")

local prep = TrackKit.prepare(Track)

-- Même décision que DescentService : pas de descente en cours -> en commencer une si le skieur est sur la piste.
local function sampleLoop(positionAt: (number) -> { x: number, y: number, z: number }, seconds: number)
	local run, finished = nil, {}
	local t = 0
	while t < seconds do
		t += 1 / Config.descent.sampleRate
		local p = positionAt(t)
		local pr = TrackKit.project(prep, p.x, p.z)
		if not run then
			if pr.dist <= Track.bounds.playableHalfWidth and Descent.canStart(Config, prep, pr.s) then
				run = Descent.newRun(Config, TrackKit, Track, prep, t, pr.s, "t")
			end
		else
			local reason = Descent.push(run, { t = t, x = p.x, y = p.y, z = p.z })
			if reason then
				table.insert(finished, (Descent.finish(run, reason, { userId = 1, discipline = "ski" })))
				run = nil
			end
		end
	end
	return finished, run
end

H.test("skieur arrêté 8 studs après la ligne d'arrivée : aucune descente mesurée", function()
	local last = TrackKit.pointAt(prep, prep.length)
	local len = math.sqrt(last.tx * last.tx + last.tz * last.tz)
	local x, z = last.x + last.tx / len * 8, last.z + last.tz / len * 8
	local finished, run = sampleLoop(function()
		return { x = x, y = last.y, z = z }
	end, 5)
	H.eq(#finished, 0, "descentes parasites en 5 s")
	H.ok(run == nil, "aucune descente en cours")
end)

H.test("skieur arrêté juste avant la ligne (dans la zone d'arrivée) : aucune descente commencée", function()
	local p = TrackKit.pointAt(prep, prep.length - Config.descent.finishZone * 0.5)
	local finished, run = sampleLoop(function()
		return { x = p.x, y = p.y, z = p.z }
	end, 5)
	H.eq(#finished, 0)
	H.ok(run == nil)
end)

H.test("une descente commence toujours au départ et en milieu de piste", function()
	H.ok(Descent.canStart(Config, prep, 0), "départ")
	H.ok(Descent.canStart(Config, prep, prep.length * 0.5), "milieu")
	H.ok(Descent.canStart(Config, prep, prep.length - Config.descent.finishZone - 1), "juste avant la zone")
	H.ok(not Descent.canStart(Config, prep, prep.length), "fin de l'axe")
	H.ok(not Descent.canStart(Config, prep, 0 / 0), "abscisse invalide")
end)

H.test("une descente en cours se termine normalement à l'arrivée (inchangé)", function()
	local run = Descent.newRun(Config, TrackKit, Track, prep, 0, 0, "t")
	local reason, t, s = nil, 0, 0
	while not reason and t < 60 do
		t += 0.1
		s += 4
		local p = TrackKit.pointAt(prep, math.min(s, prep.length))
		local over = math.max(0, s - prep.length) -- après la ligne : le skieur continue tout droit
		local len = math.sqrt(p.tx * p.tx + p.tz * p.tz)
		reason = Descent.push(run, { t = t, x = p.x + p.tx / len * over, y = p.y, z = p.z + p.tz / len * over })
	end
	H.eq(reason, "finished")
end)

H.test("arrivée à pied (fin de piste en zone piétonne) : descente terminée, distance jusqu'à la fin de l'axe", function()
	local run = Descent.newRun(Config, TrackKit, Track, prep, 0, 0, "t")
	local t, s = 0, 0
	while s < prep.length - 60 do
		t += 0.1
		s += 4
		local p = TrackKit.pointAt(prep, s)
		H.eq(Descent.push(run, { t = t, x = p.x, y = p.y, z = p.z }), nil)
	end
	H.eq(Descent.reachFinish(run, t + 0.2), true)
	local summary, req = Descent.finish(run, nil, { userId = 1, discipline = "ski", trackDifficulty = { green = 0.1 } })
	H.eq(summary.reason, "finished")
	H.eq(summary.completed, true)
	H.ok(math.abs(summary.distance - prep.length) < 1e-6, "distance " .. tostring(summary.distance))
	H.ok(req ~= nil, "récompensable")
	-- sans effet sur une descente déjà terminée autrement
	local run2 = Descent.newRun(Config, TrackKit, Track, prep, 0, 0, "t")
	run2.ended = "jump"
	H.eq(Descent.reachFinish(run2, 0), false)
	H.eq(run2.ended, "jump")
	H.eq(run2.maxS, 0)
end)

H.test("tricheur : 50 studs parcourus puis téléporté dans le village → aucune arrivée, descente non récompensée", function()
	local run = Descent.newRun(Config, TrackKit, Track, prep, 0, 0, "t")
	local t, s = 0, 0
	while s < 50 do
		t += 0.5
		s += 1.5
		local p = TrackKit.pointAt(prep, s)
		H.eq(Descent.push(run, { t = t, x = p.x, y = p.y, z = p.z }), nil)
	end
	H.eq(Descent.reachFinish(run, t + 0.1), false, "trop loin de la fin")
	H.eq(run.ended, nil)
	local _, req = Descent.finish(run, "ended", { userId = 1, discipline = "ski", trackDifficulty = { green = 0.1 } })
	H.eq(req, nil, "aucune récompense")
	-- près de la fin mais perdu de vue depuis longtemps : refusé aussi
	local run2 = Descent.newRun(Config, TrackKit, Track, prep, 0, prep.length - 60, "t")
	H.eq(Descent.reachFinish(run2, 5), false, "dernier point trop ancien")
end)

H.test("glisse interrompue par un déplacement imposé (« Aller au départ ») : aucun avis « trop courte »", function()
	local DescentRewards = require("../src/ServerScriptService/Descent/DescentRewards")
	local moved = { trackId = "verte_sousbois", distance = 21, durationSec = 0.3, valid = true, completed = false, reason = "jump" }
	H.eq(DescentRewards.result(moved, nil, nil), nil, "déplacement serveur : silence")
	-- inchangé : une vraie descente trop courte reste annoncée, un délai en cours aussi
	local short = { trackId = "verte_sousbois", distance = 120, durationSec = 4, valid = true, completed = false, reason = "off_track" }
	H.eq((DescentRewards.result(short, nil, nil) or {}).reason, "too_short")
	local cooling = { trackId = "verte_sousbois", distance = 700, durationSec = 20, valid = true, reason = "jump", cooldownSec = 30 }
	H.eq((DescentRewards.result(cooling, nil, nil) or {}).reason, "cooldown")
end)

H.finish("descent_arrivee")
