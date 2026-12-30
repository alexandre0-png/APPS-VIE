-- Simulation de descente d'une piste de Config/Tracks avec la physique de glisse réelle (GlissePhysics) et un pilote automatique
-- qui suit l'axe. Sert à recaler avgTimeSec/médailles (tools/banc_pistes.luau) et au test tests/track_times.luau.
-- Le pilote est « bon joueur » (ni expert ni débutant) : les temps donnent l'ordre de grandeur, pas le ressenti.
local TrackKit = require("../../src/ReplicatedStorage/Shared/TrackKit")
local WorldField = require("../../src/ReplicatedStorage/Shared/WorldField")
local Physics = require("../../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local Config = require("../../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Terrain = require("../../tests/lib/Terrain")
local Entries = require("./world_entries")
local V = Terrain.V

local Bench = {}

local worldEntries: { any }? = nil

-- Hauteur : champ composite pour les pistes ouvertes, géométrie propre pour une piste de développement.
local function heightFn(prep: any): (number, number) -> number
	if prep.track.devOnly then
		return function(x, z)
			return (TrackKit.heightAt(prep, x, z))
		end
	end
	if not worldEntries then
		worldEntries = Entries.build()
	end
	local entries = worldEntries :: { any }
	local fields = false
	for _, z in ipairs(prep.track.zones) do
		fields = fields or z.kind == "moguls"
	end
	return function(x, z)
		local h = WorldField.heightAt(entries, x, z) or 0
		if fields then -- bosses telles que le moteur les restitue
			local pr = TrackKit.project(prep, x, z)
			local zone = TrackKit.zoneAt(prep.track, pr.s, pr.lateral)
			if zone and zone.kind == "moguls" then
				h -= TrackKit.mogulOffset(zone, pr.s, pr.lateral) * (1 - TrackKit.MOGUL.engine)
			end
		end
		return h
	end
end

-- Retourne { time, finished, crashes, maxSpeed, avgSpeed }.
function Bench.run(track: any, discipline: string, assist: boolean?, targetSpeed: number?, lateral: number?): any
	local prep = TrackKit.prepare(track, 2)
	local f = heightFn(prep)
	local snowAt = function(pos: any): string
		local pr = TrackKit.project(prep, pos.X, pos.Z)
		local zone = TrackKit.zoneAt(track, pr.s, pr.lateral)
		return if not zone then "damee" elseif zone.kind == "moguls" then "bosselee" else "poudreuse"
	end
	local sample = Terrain.fromHeight(Config, f, snowAt)
	local ctx = Physics.newContext(Config, V, discipline, assist or false)
	local p0 = TrackKit.pointAt(prep, 0)
	local g = sample(V.new(p0.x, p0.y + 1, p0.z))
	assert(g, "départ hors du sol : " .. track.id)
	local s = Physics.newState(ctx, g.position, Physics.yawOf(V.new(p0.tx, 0, p0.tz)))
	s.grounded, s.normal = true, g.normal
	local target = targetSpeed or 75
	local dt = 1 / 60
	local t, crashes, maxSpeed, sum, n, finished = 0, 0, 0, 0, 0, false
	local limit = math.max(240, track.avgTimeSec * 6)
	local lastS = 0
	-- champ de bosses : temps passé dedans et en l'air, stabilité la plus basse, chutes
	local mogul = { time = 0, air = 0, stability = 1, crashes = 0, height = 0 }
	while t < limit do
		local pr = TrackKit.project(prep, s.pos.X, s.pos.Z)
		lastS = pr.s
		-- cible : point de l'axe 22 studs devant (+ vitesse), pilote proportionnel sur l'erreur de cap
		local ahead = if lateral then TrackKit.worldPoint(prep, pr.s + 18 + s.speed * 0.35, lateral) else TrackKit.pointAt(prep, pr.s + 18 + s.speed * 0.35)
		local desired = Physics.yawOf(V.new(ahead.x - s.pos.X, 0, ahead.z - s.pos.Z))
		local steer = math.clamp(Physics.wrapAngle(s.yaw - desired) * 2.2, -1, 1)
		local inp = {
			steer = steer,
			tuck = if s.speed < target then 0.6 else 0,
			brake = if s.speed > target + 15 then 0.6 else 0,
			jump = false,
		}
		local z = TrackKit.zoneAt(track, pr.s, pr.lateral)
		local inMogul = z ~= nil and z.kind == "moguls"
		if inMogul then
			mogul.time += dt
			mogul.air += if s.grounded then 0 else dt
			mogul.stability = math.min(mogul.stability, s.stability or 1)
			mogul.height = math.max(mogul.height, s.pos.Y - f(s.pos.X, s.pos.Z))
		end
		for _, e in Physics.step(ctx, s, inp, sample, dt) do
			if e.type == "crash" then
				crashes += 1
				mogul.crashes += if inMogul then 1 else 0
			end
		end
		if s.crashed then
			Physics.step(ctx, s, { steer = 0, tuck = 0, brake = 0, jump = true }, sample, 0)
		end
		t += dt
		maxSpeed = math.max(maxSpeed, s.speed)
		sum += s.speed
		n += 1
		if pr.s >= prep.length then
			finished = true
			break
		end
	end
	return { time = t, finished = finished, crashes = crashes, maxSpeed = maxSpeed, avgSpeed = sum / math.max(n, 1), progress = lastS / prep.length, length = prep.length, mogul = mogul }
end

return Bench
