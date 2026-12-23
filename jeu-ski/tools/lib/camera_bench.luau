-- Banc caméra : rejoue la caméra de glisse (GlisseCameraMath) sur des descentes simulées (feel_bench) et mesure sa
-- stabilité (vitesse, accélération et à-coup angulaires de la direction de visée), sa position par rapport au relief
-- (jamais dans le terrain), l'écrasement contre le skieur et la visibilité de la sortie de virage.
-- Déterministe, pur Lune. Compare la caméra d'origine (tools/lib/camera_baseline.luau) à la caméra actuelle.
local FB = require("./feel_bench")
local TrackKit = require("../../src/ReplicatedStorage/Shared/TrackKit")
local CameraMath = require("../../src/ReplicatedStorage/Modules/Glisse/GlisseCameraMath")
local Baseline = require("./camera_baseline")

local CB = {}
CB.FOCUS_UP = 1.5 -- le client vise root.Position - rootOffset / 2 : environ 1,5 stud au-dessus des skis

local function wrap(a: number): number
	a = (a + math.pi) % (2 * math.pi)
	if a < 0 then
		a += 2 * math.pi
	end
	return a - math.pi
end

-- Trace d'une descente : copie des champs de l'état physique lus par la caméra, à chaque image.
function CB.record(cfg: any, track: any, discipline: string, pilot: string, seed: number?): { any }
	local frames = {}
	local prep = FB.env(track).prep
	FB.runTrack(cfg, track, discipline, pilot, seed, {
		trace = function(t: number, pr: any, s: any)
			local ahead = TrackKit.pointAt(prep, math.min(prep.length, pr.s + 40))
			table.insert(frames, {
				t = t,
				s = pr.s,
				pos = s.pos,
				vel = s.vel,
				yaw = s.yaw,
				yawRate = s.yawRate,
				speed = s.speed,
				grounded = s.grounded,
				crashed = s.crashed,
				airTime = s.airTime,
				bank = s.bank,
				bumpOffset = s.bumpOffset,
				aheadX = ahead.x,
				aheadZ = ahead.z,
			})
		end,
	})
	return frames
end

local function ground(x: number, z: number): number?
	local h = FB.height(x, z)
	if h ~= h then
		return nil
	end
	return h
end

-- Caméra d'origine : même placement que l'ancien CameraSystem (rayon skieur -> caméra, rapprochement à 0,8 stud de
-- l'impact, 2 studs au moins). Le rayon est simulé par une marche le long du segment contre la hauteur du relief.
local function placeOld(o: any, fx: number, fy: number, fz: number): (number, number, number, number, number, number, number)
	local tx, ty, tz = fx, fy + o.height * 0.45, fz
	local a = o.height * 0.55
	local cp, sp = math.cos(o.pitch), math.sin(o.pitch)
	local y = a * cp + o.distance * sp
	local zz = -a * sp + o.distance * cp
	local ox, oy, oz = zz * math.sin(o.yaw), y, zz * math.cos(o.yaw)
	local len = math.sqrt(ox * ox + oy * oy + oz * oz)
	local allowed = len
	local steps = 24
	for i = 1, steps do
		local f = i / steps
		local g = ground(tx + ox * f, tz + oz * f)
		if g and ty + oy * f < g then
			allowed = math.max(2, len * f - 0.8)
			break
		end
	end
	local k = allowed / len
	return tx + ox * k, ty + oy * k, tz + oz * k, tx, ty, tz, allowed
end

-- Rejoue une caméra sur une trace. impl = "origine" | "actuel" ; reduced = mode confort.
-- Retourne les séries par image : direction de visée (cap, tangage), position, garde au sol, distance.
function CB.replay(cfg: any, frames: { any }, impl: string, reduced: boolean): { any }
	local out = {}
	local dt = FB.DT
	local M = if impl == "origine" then Baseline.math else CameraMath
	local c = if impl == "origine" then setmetatable({ camera = Baseline.config }, { __index = cfg }) else cfg
	local cam = M.new()
	for i, f in frames do
		local o = M.update(cam, c, f, reduced, dt)
		local fx, fy, fz = f.pos.X, f.pos.Y + CB.FOCUS_UP, f.pos.Z
		local px, py, pz, tx, ty, tz, dist
		if impl == "origine" then
			px, py, pz, tx, ty, tz, dist = placeOld(o, fx, fy, fz)
		else
			px, py, pz, tx, ty, tz = M.place(cam, c, o, fx, fy, fz, nil, ground, reduced, dt)
			dist = math.sqrt((px - tx) ^ 2 + (py - ty) ^ 2 + (pz - tz) ^ 2)
		end
		local dx, dy, dz = tx - px, ty - py, tz - pz
		local h = math.sqrt(dx * dx + dz * dz)
		local g = ground(px, pz)
		-- angle entre la direction de visée et la direction du point de l'axe 40 studs plus loin (sortie de virage)
		local ax, az = f.aheadX - px, f.aheadZ - pz
		local viewYaw = math.atan2(-dx, -dz)
		out[i] = {
			t = f.t,
			yaw = viewYaw,
			pitch = math.atan2(dy, h),
			px = px,
			py = py,
			pz = pz,
			clearance = if g then py - g else math.huge,
			dist = dist,
			fov = o.fov,
			roll = o.roll,
			shake = math.sqrt(o.shakeX * o.shakeX + o.shakeY * o.shakeY),
			exitAngle = math.abs(wrap(math.atan2(-ax, -az) - viewYaw)),
			speed = f.speed,
		}
	end
	return out
end

local function percentile(sorted: { number }, q: number): number
	if #sorted == 0 then
		return 0
	end
	return sorted[math.clamp(math.ceil(q * #sorted), 1, #sorted)]
end

-- Indicateurs d'une série rejouée. Les dérivées sont prises sur la direction de visée (cap + tangage), à 60 Hz.
function CB.metrics(series: { any }): any
	local dt = FB.DT
	local n = #series
	local w, a, j = {}, {}, {}
	local prevW: { number }? = nil
	local prevA: { number }? = nil
	for i = 2, n do
		local p, q = series[i - 1], series[i]
		local wy, wp = wrap(q.yaw - p.yaw) / dt, (q.pitch - p.pitch) / dt
		table.insert(w, math.sqrt(wy * wy + wp * wp))
		if prevW then
			local ay, ap = (wy - prevW[1]) / dt, (wp - prevW[2]) / dt
			table.insert(a, math.sqrt(ay * ay + ap * ap))
			if prevA then
				local jy, jp = (ay - prevA[1]) / dt, (ap - prevA[2]) / dt
				table.insert(j, math.sqrt(jy * jy + jp * jp))
			end
			prevA = { ay, ap }
		end
		prevW = { wy, wp }
	end
	table.sort(w)
	table.sort(a)
	local j2 = 0
	for _, v in j do
		j2 += v * v
	end
	local minClear, under, squeezed, exitSum, exitN, maxShake, maxRoll, maxFov = math.huge, 0, 0, 0, 0, 0, 0, 0
	for _, q in series do
		minClear = math.min(minClear, q.clearance)
		if q.clearance < 1 then
			under += 1
		end
		if q.dist < 6 then
			squeezed += 1
		end
		if q.speed > 20 then
			exitSum += q.exitAngle
			exitN += 1
		end
		maxShake = math.max(maxShake, q.shake)
		maxRoll = math.max(maxRoll, math.abs(q.roll))
		maxFov = math.max(maxFov, q.fov)
	end
	return {
		frames = n,
		omegaMax = w[#w] or 0, -- rad/s
		omegaP99 = percentile(w, 0.99),
		alphaMax = a[#a] or 0, -- rad/s²
		alphaP99 = percentile(a, 0.99),
		jerkRms = if #j > 0 then math.sqrt(j2 / #j) else 0, -- rad/s³
		minClearance = minClear,
		underShare = under / math.max(n, 1), -- part des images à moins d'1 stud du relief (ou dessous)
		squeezedShare = squeezed / math.max(n, 1), -- part des images où la caméra est à moins de 6 studs du skieur
		exitAngleDeg = if exitN > 0 then math.deg(exitSum / exitN) else 0,
		maxShake = maxShake,
		maxRollDeg = math.deg(maxRoll),
		maxFov = maxFov,
	}
end

function CB.run(cfg: any, track: any, discipline: string, pilot: string, impl: string, reduced: boolean, seed: number?): (any, { any })
	local frames = CB.record(cfg, track, discipline, pilot, seed)
	local series = CB.replay(cfg, frames, impl, reduced)
	return CB.metrics(series), series
end

return CB
