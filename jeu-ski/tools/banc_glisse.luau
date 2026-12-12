-- Banc de simulation de la glisse : un pilote automatique descend le tracé de test (GlisseConfig.devTrack + un
-- tremplin) pour chaque discipline, avec et sans assistance, et sort des métriques. Option : trace CSV.
-- Usage : lune run tools/banc_glisse.luau [chemin.csv]
-- Ce banc mesure la cohérence numérique et les écarts entre disciplines ; il ne dit rien du ressenti en jeu.
local process = require("@lune/process")
local fs = require("@lune/fs")
local Terrain = require("../tests/lib/Terrain")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local V = Terrain.V

local csvPath = process.args[1]
local segments = Config.devTrack.segments
local _, baseH, snowAt, total = Terrain.profile(Config, segments, 6)
-- tremplin au milieu de la portion « artificielle » (pente raide derrière = réception)
local kickAt = 0
for i = 1, 6 do
	kickAt += segments[i][1]
end
kickAt += 30
local sample = Terrain.withKicker(Config, baseH, snowAt, kickAt, 26, 5)

local function segIndex(d)
	local acc = 0
	for i, seg in segments do
		acc += seg[1]
		if d < acc then
			return i
		end
	end
	return #segments
end

-- Pilote : virages en S réguliers le long de l'axe, recherche de vitesse sous la cible, frein au-delà.
local function pilot(t, s, targetSpeed)
	local lateral = s.pos.X
	local desired = math.sin(t * 1.1) * 14 -- slalom large
	local steer = math.clamp((desired - lateral) * 0.08 + Physics.wrapAngle(s.yaw) * 1.2, -1, 1)
	local tuck = if s.speed < targetSpeed then 0.6 else 0
	local brake = if s.speed > targetSpeed + 15 then 0.6 else 0
	return { steer = steer, tuck = tuck, brake = brake, jump = false }
end

local function simulate(disc, assist, targetSpeed, trace)
	local ctx = Physics.newContext(Config, V, disc, assist)
	local g = sample(V.new(0, 1, -2))
	local s = Physics.newState(ctx, g.position, 0)
	s.grounded = true
	s.normal = g.normal
	local dt = 1 / 60
	local t = 0
	local m = {
		time = 0,
		maxSpeed = 0,
		sumSpeed = 0,
		n = 0,
		air = 0,
		maxAir = 0,
		takeoffs = 0,
		crashes = 0,
		reasons = {},
		segSum = {},
		segN = {},
		finished = false,
		nan = 0,
		minStability = 1,
	}
	while t < 240 do
		local inp = pilot(t, s, targetSpeed)
		for _, e in Physics.step(ctx, s, inp, sample, dt) do
			if e.type == "takeoff" then
				m.takeoffs += 1
			elseif e.type == "land" then
				m.maxAir = math.max(m.maxAir, e.airTime)
			elseif e.type == "crash" then
				m.crashes += 1
				m.reasons[e.reason] = (m.reasons[e.reason] or 0) + 1
			elseif e.type == "nan_recovered" then
				m.nan += 1
			end
		end
		if s.crashed then
			-- relèvement rapide dès que possible
			Physics.step(ctx, s, { steer = 0, tuck = 0, brake = 0, jump = true }, sample, 0)
		end
		t += dt
		local d = -s.pos.Z
		local i = segIndex(d)
		m.segSum[i] = (m.segSum[i] or 0) + s.speed
		m.segN[i] = (m.segN[i] or 0) + 1
		m.maxSpeed = math.max(m.maxSpeed, s.speed)
		m.sumSpeed += s.speed
		m.n += 1
		m.minStability = math.min(m.minStability, s.stability)
		if not s.grounded and not s.crashed then
			m.air += dt
		end
		if trace and m.n % 6 == 0 then
			table.insert(
				trace,
				string.format(
					"%s,%s,%.2f,%.2f,%.2f,%.2f,%.2f,%s,%s,%s,%.2f",
					disc,
					tostring(assist),
					t,
					s.pos.X,
					s.pos.Y,
					-s.pos.Z,
					s.speed,
					snowAt(-s.pos.Z),
					tostring(s.grounded),
					tostring(s.crashed),
					s.stability
				)
			)
		end
		if d >= total then
			m.finished = true
			break
		end
	end
	m.time = t
	return m
end

local trace = if csvPath then { "discipline,assist,t,x,y,dist,speed,snow,grounded,crashed,stability" } else nil
print(string.format("Banc de glisse : tracé %d studs, %d segments, tremplin à %d studs", total, #segments, kickAt))
print("discipline   assist  fini  temps(s)  vmax  vmoy  vols  vol max(s)  chutes  stab.min  NaN")
local results = {}
for _, disc in { "ski", "snowboard" } do
	for _, assist in { false, true } do
		local m = simulate(disc, assist, 75, trace)
		results[disc .. tostring(assist)] = m
		local reasons = {}
		for r, c in m.reasons do
			table.insert(reasons, r .. "×" .. c)
		end
		print(
			string.format(
				"%-12s %-7s %-5s %8.1f  %4.0f  %4.0f  %4d  %10.2f  %6d  %8.2f  %3d  %s",
				disc,
				tostring(assist),
				tostring(m.finished),
				m.time,
				m.maxSpeed,
				m.sumSpeed / m.n,
				m.takeoffs,
				m.maxAir,
				m.crashes,
				m.minStability,
				m.nan,
				table.concat(reasons, " ")
			)
		)
	end
end

print("\nVitesse moyenne par segment (sans assistance) :")
print("seg  neige          pente   ski   snowboard")
for i, seg in segments do
	local a, b = results["skifalse"], results["snowboardfalse"]
	local va = if a.segN[i] then a.segSum[i] / a.segN[i] else 0
	local vb = if b.segN[i] then b.segSum[i] / b.segN[i] else 0
	print(string.format("%3d  %-13s %5d°  %5.1f  %8.1f", i, seg[3], seg[2], va, vb))
end

if trace and csvPath then
	fs.writeFile(csvPath, table.concat(trace, "\n") .. "\n")
	print("\nTrace CSV : " .. csvPath .. " (" .. (#trace - 1) .. " lignes)")
end

-- Signature des disciplines (mêmes exercices, mêmes neiges) ----------------------------------------------
local function startOn(samp, disc, speed, yaw)
	local ctx = Physics.newContext(Config, V, disc, false)
	local g
	for y = 600, -600, -4 do
		g = samp(V.new(0, y, 0))
		if g then
			break
		end
	end
	local s = Physics.newState(ctx, g.position, yaw or 0)
	s.grounded, s.normal, s.snow = true, g.normal, g.snow
	local f = Physics.yawVector(V, s.yaw)
	f = f - g.normal * f:Dot(g.normal)
	s.vel = f * (speed / f.Magnitude)
	s.speed = speed
	return ctx, s
end
local function runFor(ctx, s, samp, inp, secs)
	local evs = {}
	for _ = 1, math.floor(secs * 120 + 0.5) do
		for _, e in Physics.step(ctx, s, inp, samp, 1 / 120) do
			table.insert(evs, e)
		end
	end
	return evs
end
local NO = { steer = 0, tuck = 0, brake = 0, jump = false }
local rows = {}
for _, disc in { "ski", "snowboard" } do
	local r = {}
	local s22 = Terrain.slope(Config, 22)
	local c, s = startOn(s22, disc, 0)
	runFor(c, s, s22, { steer = 0, tuck = 1, brake = 0, jump = false }, 12)
	r.schuss = s.speed
	local flat = Terrain.slope(Config, 0)
	c, s = startOn(flat, disc, 55)
	runFor(c, s, flat, { steer = 0.8, tuck = 0, brake = 0, jump = false }, 0.7)
	local cb, sb = startOn(flat, disc, 55)
	runFor(cb, sb, flat, NO, 0.7)
	r.carve = s.speed / sb.speed
	r.carveYaw = math.deg(math.abs(Physics.wrapAngle(s.yaw)))
	c, s = startOn(flat, disc, 50)
	local p0 = s.pos
	runFor(c, s, flat, { steer = 0, tuck = 0, brake = 1, jump = false }, 6)
	r.stop = (s.pos - p0).Magnitude
	local s14 = Terrain.slope(Config, 14)
	c, s = startOn(s14, disc, 40)
	runFor(c, s, s14, { steer = -1, tuck = 0, brake = 0, jump = false }, 0.8)
	local y0 = s.yaw
	runFor(c, s, s14, { steer = 1, tuck = 0, brake = 0, jump = false }, 0.25)
	r.reverse = math.deg(y0 - s.yaw)
	local pow = Terrain.slope(Config, 16, "profonde")
	c, s = startOn(pow, disc, 0)
	runFor(c, s, pow, NO, 6)
	r.deep = s.speed
	local s10 = Terrain.slope(Config, 10)
	c, s = startOn(s10, disc, 25)
	local t = 0
	local evs = {}
	for _ = 1, 360 do
		for _, e in Physics.step(c, s, { steer = 0, tuck = 0, brake = 0, jump = t < 0.6 }, s10, 1 / 120) do
			table.insert(evs, e)
		end
		t += 1 / 120
	end
	r.ollie = 0
	for _, e in evs do
		if e.type == "land" then
			r.ollie = math.max(r.ollie, e.airTime)
		end
	end
	rows[disc] = r
end
print("\nSignature des disciplines :")
print("mesure                                         ski   snowboard")
local function line(label, k, fmt)
	print(string.format("%-44s " .. fmt .. "  " .. fmt, label, rows.ski[k], rows.snowboard[k]))
end
line("schuss 22° damée, vitesse à 12 s (studs/s)", "schuss", "%7.1f")
line("virage 0,7 s : vitesse conservée (fraction)", "carve", "%7.2f")
line("virage 0,7 s : angle tourné (°)", "carveYaw", "%7.0f")
line("freinage depuis 50 : distance d'arrêt", "stop", "%7.1f")
line("inversion de virage : lacet en 0,25 s (°)", "reverse", "%7.1f")
line("neige profonde 16°, vitesse à 6 s", "deep", "%7.1f")
line("ollie chargé : temps de vol (s)", "ollie", "%7.2f")
