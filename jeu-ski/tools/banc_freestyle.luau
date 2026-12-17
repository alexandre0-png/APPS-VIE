-- Banc freestyle : sauts réels (physique) avec rotations variées, échantillonnés comme par le serveur à plusieurs
-- fréquences et gigues ; mesure l'accord client / serveur et les faux rejets. Puis triches aléatoires : taux de rejet.
-- Usage : lune run tools/banc_freestyle.luau
local Terrain = require("../tests/lib/Terrain")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local Tricks = require("../src/ReplicatedStorage/Modules/Glisse/GlisseTricks")
local Validator = require("../src/ServerScriptService/Glisse/FreestyleValidator")
local V = Terrain.V
local PI = math.pi
local tc = Config.tricks

local segs = { { 160, 14, "damee" }, { 40, 4, "artificielle" }, { 220, 32, "damee" } }
local _, baseH, snowAt = Terrain.profile(Config, segs, 4)
local function heightFor(kickH)
	return function(_, z)
		local d = -z
		local y = baseH(d)
		local u = (d - 180) / 20
		if u > 0 and u < 1 then
			y += kickH * u * u
		end
		return y
	end
end

local seed = 1
local function rnd()
	seed = (seed * 1103515245 + 12345) % 2147483648
	return seed / 2147483648
end

local CFrameT = require("@lune/roblox").CFrame
local Policy = require("../src/ServerScriptService/Glisse/GlissePolicy")

-- flipTarget : salto visé (rad, 0 = aucun) ; le serveur lit lacet et salto sur la CFrame écrite comme le client.
local function ride(disc, target, kickH, speed, rate, jitter, flipTarget)
	flipTarget = flipTarget or 0
	local hf = heightFor(kickH)
	local sample = Terrain.fromHeight(Config, hf, function(p)
		return snowAt(-p.Z)
	end)
	local ctx = Physics.newContext(Config, V, disc)
	local g = sample(V.new(0, baseH(100) + 1, -100))
	local s = Physics.newState(ctx, g.position, 0)
	s.grounded, s.normal = true, g.normal
	local f = Physics.yawVector(V, 0)
	f = f - g.normal * f:Dot(g.normal)
	s.vel = f * (speed / f.Magnitude)
	local cs = Tricks.newSession(tc)
	local run = Validator.newRun(Config, Tricks, disc, 0, "banc")
	local t, nextS, rejected = 0, 0, {}
	local crashed = false
	for _ = 1, 420 do
		local spin = if not s.grounded and not s.crashed and math.abs(s.airYaw) < target - math.rad(15) then 1 else 0
		local flip = if not s.grounded and not s.crashed and flipTarget > 0 and math.abs(s.airFlip) < flipTarget - math.rad(50) then 1 else 0
		for _, e in Physics.step(ctx, s, { steer = 0, tuck = 0, brake = 0, jump = false, spin = spin, flip = flip }, sample, 1 / 60) do
			if e.type == "takeoff" then
				Tricks.onTakeoff(cs, t)
			elseif e.type == "land" and not e.misalignIgnored then
				Tricks.onLand(cs, t, { airTime = e.airTime, airYaw = e.airYaw, airFlip = e.airFlip, switch = e.switch, quality = e.alignQuality })
			elseif e.type == "crash" then
				Tricks.onCrash(cs)
				crashed = true
			end
		end
		t += 1 / 60
		if t >= nextS then
			nextS = t + 1 / rate + (rnd() - 0.5) * jitter
			local bodyYaw = Policy.bodyYaw(Config, disc)
			-- composition EXACTE du client : base = repère physique (normale du sol, inclinaison), puis salto et bodyYaw
			local _, upV, rightV = Physics.frame(ctx, s)
			local base = CFrameT.fromMatrix(s.pos, rightV, upV)
			-- côté du corps comme SnowboardController.bodyYaw : inversé en switch (le serveur, lui, ne connaît pas le switch)
			local clientBodyYaw = if s.switch then -bodyYaw else bodyYaw
			local cf = base * CFrameT.new(0, 3, 0) * CFrameT.Angles(s.flip or 0, 0, 0) * CFrameT.Angles(0, clientBodyYaw, 0)
			local yaw, flipM = Validator.orientation(cf, bodyYaw, CFrameT, V.new(0, 1, 0))
			-- normale du sol sous le joueur (raycast serveur simulé par différences finies du terrain)
			local x, z = s.pos.X, s.pos.Z
			local e = 0.5
			local dhx = (hf(x + e, z) - hf(x - e, z)) / (2 * e)
			local dhz = (hf(x, z + e) - hf(x, z - e)) / (2 * e)
			local nrm = V.new(-dhx, 1, -dhz).Unit
			local gp = Validator.groundPitch(nrm.X, nrm.Y, nrm.Z, yaw)
			for _, e in Validator.runPush(run, { t = t, x = s.pos.X, y = s.pos.Y, z = s.pos.Z, groundY = hf(s.pos.X, s.pos.Z), yaw = yaw, flip = flipM, groundPitch = gp, crashed = s.crashed }) do
				if e.type == "rejected" then
					table.insert(rejected, e.reason)
				end
			end
		end
	end
	return Tricks.finish(cs), Validator.finishRun(run, 30, 1), rejected, crashed
end

print("Banc freestyle : sauts réels, client (indicatif) vs serveur (validé)")
print("disc       cible  tremplin  Hz  gigue  client  serveur  écart  rejets  chute")
local runs, agree, falseRej = 0, 0, 0
for _, disc in { "ski", "snowboard" } do
	for _, targetDeg in { 0, 180, 360 } do
		for _, kick in { 8, 10, 12 } do
			for _, rate in { 20, 30 } do
				local target = math.rad(targetDeg)
				local c, sv, rej, crashed = ride(disc, target, kick, 90, rate, 0.01)
				runs += 1
				local diff = if c.score > 0 then math.abs(sv.score - c.score) / c.score else (if sv.score == 0 then 0 else 1)
				if diff <= 0.15 then
					agree += 1
				end
				falseRej += #rej
				print(string.format("%-10s %5d  %8d  %2d  %5.2f  %6d  %7d  %4.0f%%  %6d  %s", disc, targetDeg, kick, rate, 0.01, c.score, sv.score, diff * 100, #rej, tostring(crashed)))
			end
		end
	end
end
print(string.format("\nAccord client/serveur (±15 %%) : %d / %d ; faux rejets (honnête) : %d", agree, runs, falseRej))

-- Saltos (backflip simple) sur gros tremplins : même accord attendu
print("\nSaltos : disc  tremplin  Hz  client  serveur  écart  rejets  chute")
local fr, fa, frej = 0, 0, 0
for _, disc in { "ski", "snowboard" } do
	for _, kick in { 12, 14, 16 } do
		for _, rate in { 20, 30 } do
			local c, sv, rej, crashed = ride(disc, 0, kick, 100, rate, 0.01, 2 * PI)
			fr += 1
			local diff = if c.score > 0 then math.abs(sv.score - c.score) / c.score else (if sv.score == 0 then 0 else 1)
			if diff <= 0.15 then
				fa += 1
			end
			frej += #rej
			print(string.format("        %-10s %4d  %2d  %6d  %7d  %4.0f%%  %6d  %s", disc, kick, rate, c.score, sv.score, diff * 100, #rej, tostring(crashed)))
		end
	end
end
print(string.format("Accord saltos (±15 %%) : %d / %d ; faux rejets : %d", fa, fr, frej))

-- Triches aléatoires : vol stationnaire, montée continue, rotation trop rapide, chute ralentie
local G = Config.world.gravity
local kinds = {
	hover = function(tt, _)
		return 6, tt * 3
	end,
	climb = function(tt, _)
		return 2 + tt * 15, tt * 4
	end,
	fastspin = function(tt, dur)
		local vy = 0.5 * G * dur
		return vy * tt - 0.5 * G * tt * tt, tt * 25
	end,
	slowfall = function(tt, dur)
		local g = G * 0.4
		local vy = 0.5 * g * dur
		return vy * tt - 0.5 * g * tt * tt, tt * 4
	end,
}
print("\nTriches (200 essais chacune) : taux de rejet et score obtenu")
for name, gen in kinds do
	local rejectedRuns, scored = 0, 0
	for _ = 1, 200 do
		local run = Validator.newRun(Config, Tricks, "snowboard", 0, "cheat")
		local dur = 0.8 + rnd() * 2
		local start = 0.5
		local any = false
		for i = 0, math.floor((start + dur + 1) * 30) do
			local t = i / 30 + (rnd() - 0.5) * 0.008
			local tt = t - start
			local y, yaw = 0, 0
			if tt > 0 and tt < dur then
				y, yaw = gen(tt, dur)
				y = math.max(1.5, y)
			end
			for _, e in Validator.runPush(run, { t = t, x = 0, y = y, z = -t * 40, groundY = 0, yaw = yaw }) do
				if e.type == "rejected" then
					any = true
				end
			end
		end
		local sum = Validator.finishRun(run, 30, 1)
		if any then
			rejectedRuns += 1
		end
		scored += sum.score
	end
	print(string.format("%-9s rejet %3d %%  score moyen %6.0f", name, rejectedRuns / 2, scored / 200))
end
