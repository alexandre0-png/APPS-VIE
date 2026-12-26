-- Saut honnête à la vitesse plafond sur pente raide : le validateur freestyle ne doit pas le rejeter (« ballistic »).
-- Cause du défaut : en l'air, GlissePhysics borne la vitesse à world.maxSpeed ; la part de la gravité portée par la
-- trajectoire est alors retirée, et l'accélération verticale mesurée vaut -G·cos²(pente de la trajectoire) : -90 sur une
-- trajectoire à 30° (gravité 120), hors de la tolérance de ± 20 %. Le joueur honnête perdait sa figure et recevait une
-- alerte AntiExploit « freestyle:ballistic ». Trouvé par la campagne d'émulation « ressenti » (snowpark, joueur au clavier).
-- Les tricheurs restent rejetés : vol plané à gravité réduite, à basse vitesse comme à la vitesse plafond sur trajectoire plate.
local roblox = require("@lune/roblox")
local H = require("./lib/harness")
local Terrain = require("./lib/Terrain")
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local LC = require("../src/ReplicatedStorage/Config/GlisseLink")
local Physics = require("../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local Tricks = require("../src/ReplicatedStorage/Modules/Glisse/GlisseTricks")
local Rig = require("../src/ReplicatedStorage/Shared/AnimRig")
local IK = require("../src/ReplicatedStorage/Shared/AnimIK")
local Link = require("../src/ReplicatedStorage/Modules/Glisse/GlisseAnimLink")
local RootPose = require("../src/ReplicatedStorage/Modules/Glisse/GlisseRootPose")
local Validator = require("../src/ServerScriptService/Glisse/FreestyleValidator")
Link.use(Rig, IK)
local V = Terrain.V
local CFrame, Vector3 = roblox.CFrame, roblox.Vector3
local TYPES = { CFrame = CFrame, Vector3 = Vector3, up = Vector3.yAxis }
local DT = 1 / 60
local G = Config.world.gravity

-- Descente en recherche de vitesse sur une pente régulière, un ollie toutes les 3 s. Retourne les événements du validateur
-- et l'accélération verticale ajustée de chaque vol (ce que lit le serveur).
local function ollies(disc: string, slope: number, v0: number, seconds: number)
	local _, baseH, snowAt = Terrain.profile(Config, { { 4000, slope, "damee" } }, 4)
	local function height(_x: number, z: number): number
		return baseH(-z)
	end
	local terrain = Terrain.fromHeight(Config, height, function(p)
		return snowAt(-p.Z)
	end)
	local ctx = Physics.newContext(Config, V, disc)
	local g = terrain(V.new(0, height(0, -100) + 1, -100))
	local s = Physics.newState(ctx, g.position, 0)
	s.grounded, s.normal = true, g.normal
	local f = Physics.yawVector(V, 0)
	f = f - g.normal * f:Dot(g.normal)
	s.vel = f * (v0 / f.Magnitude)
	local link = Link.new()
	local run = Validator.newRun(Config, Tricks, disc, 0, "test")
	local d = Config.disciplines[disc]
	local bodyYaw = if disc == "snowboard" then -d.stance * (d.stanceSide or 1) else 0
	local t, nextS = 0, 0
	local out = { rejected = {}, takeoffs = 0, lands = 0, accels = {}, speed = 0 }
	local ts, ys = {}, {}
	for _ = 1, math.floor(seconds / DT) do
		local ph = t % 3
		Physics.step(ctx, s, { steer = 0, tuck = 1, brake = 0, jump = ph > 2.0 and ph < 2.5 }, terrain, DT)
		t += DT
		Link.drive(link, LC, s, d.skidMaxAngle, Config.pose.leanMax, DT)
		local cf = RootPose.compose(TYPES, Physics, Link, LC, ctx, s, link, 3, bodyYaw, DT)
		if t >= nextS then
			nextS = t + 1 / Config.freestyle.sampleRate
			local feet = cf.Position - Vector3.new(0, 3, 0)
			local yaw, flip = Validator.orientation(cf, bodyYaw, CFrame, Vector3.yAxis)
			local e = 0.25
			local dz = (height(feet.X, feet.Z + e) - height(feet.X, feet.Z - e)) / (2 * e)
			local m = math.sqrt(1 + dz * dz)
			local smp = {
				t = t,
				x = feet.X,
				y = feet.Y,
				z = feet.Z,
				groundY = height(feet.X, feet.Z),
				yaw = yaw,
				flip = flip,
				groundPitch = Validator.groundPitch(0, 1 / m, -dz / m, yaw),
				crashed = s.crashed,
			}
			for _, ev in Validator.runPush(run, smp) do
				if ev.type == "rejected" then
					table.insert(out.rejected, ev.reason)
				elseif ev.type == "takeoff" then
					out.takeoffs += 1
				elseif ev.type == "land" or ev.trick then
					out.lands += 1
				end
			end
			if not s.grounded then
				table.insert(ts, t)
				table.insert(ys, feet.Y)
			elseif #ts > 0 then
				if #ts >= Config.freestyle.minAirSamples then
					table.insert(out.accels, (Validator.fitParabola(ts, ys)))
				end
				ts, ys = {}, {}
			end
		end
		out.speed = math.max(out.speed, s.speed)
	end
	return out
end

for _, disc in { "ski", "snowboard" } do
	for _, slope in { 14, 24, 30, 36 } do
		H.test(("%s, pente de %d°, ollies honnêtes à la vitesse plafond : aucun rejet du validateur"):format(disc, slope), function()
			local out = ollies(disc, slope, 100, 12)
			local lowest = 0
			for _, a in out.accels do
				lowest = math.max(lowest, G + a) -- écart à la gravité (positif = gravité apparente réduite)
			end
			H.ok(out.takeoffs >= 3, "des sauts ont eu lieu : " .. out.takeoffs)
			H.eq(
				#out.rejected,
				0,
				("%d rejet(s) (%s) ; vitesse max %.0f ; gravité apparente la plus faible %.1f (gravité %d)"):format(#out.rejected, table.concat(out.rejected, ","), out.speed, G - lowest, G)
			)
		end)
	end
end

-- Tricheurs : trajectoires synthétiques poussées dans le validateur ----------------------------------------------------
-- Vol à gravité `g`, vitesse horizontale `hs`, vitesse verticale initiale `vy0`, pendant `T` secondes.
local function synthetic(g: number, hs: number, vy0: number, T: number): { string }
	local run = Validator.newRun(Config, Tricks, "ski", 0, "test")
	local rejected = {}
	local rate = Config.freestyle.sampleRate
	local function push(t: number, x: number, y: number, ground: number)
		for _, ev in Validator.runPush(run, { t = t, x = x, y = y, z = 0, groundY = ground, yaw = -math.pi / 2, flip = 0, groundPitch = 0, crashed = false }) do
			if ev.type == "rejected" then
				table.insert(rejected, ev.reason)
			end
		end
	end
	-- au sol 1 s (stabilisation), puis le vol, puis au sol
	local t = 0
	for _ = 1, rate do
		t += 1 / rate
		push(t, hs * t, 100, 100)
	end
	local t0, x0 = t, hs * t
	for i = 1, math.floor(T * rate) do
		local u = i / rate
		push(t0 + u, x0 + hs * u, 100 + vy0 * u - 0.5 * g * u * u + 3, -1000)
	end
	local tEnd = t0 + T
	for i = 1, 10 do
		local u = i / rate
		local y = 100 + vy0 * T - 0.5 * g * T * T
		push(tEnd + u, x0 + hs * (T + u), y, y)
	end
	return rejected
end

H.test("tricheur : vol plané à 60 % de la gravité à basse vitesse -> rejeté (ballistic)", function()
	local r = synthetic(G * 0.6, 40, 20, 1.2)
	H.ok(table.find(r, "ballistic") ~= nil, "rejets : " .. table.concat(r, ","))
end)

H.test("tricheur : vol plané à 60 % de la gravité à la vitesse plafond, trajectoire presque plate -> rejeté (ballistic)", function()
	local r = synthetic(G * 0.6, Config.world.maxSpeed, 20, 1.0)
	H.ok(table.find(r, "ballistic") ~= nil, "rejets : " .. table.concat(r, ","))
end)

H.test("tricheur : chute à 40 % de la gravité à la vitesse plafond sur trajectoire à 30° -> rejeté (ballistic)", function()
	-- la physique donne au moins cos²(pente) = 75 % de la gravité sur cette trajectoire
	local v = Config.world.maxSpeed
	local r = synthetic(G * 0.4, v * math.cos(math.rad(30)), -v * math.sin(math.rad(30)), 0.8)
	H.ok(table.find(r, "ballistic") ~= nil, "rejets : " .. table.concat(r, ","))
end)

H.test("honnête : saut à gravité normale à basse vitesse -> accepté", function()
	local r = synthetic(G, 40, 30, 0.5)
	H.eq(#r, 0, "rejets : " .. table.concat(r, ","))
end)

H.test("skieur posé sur un talus à 65° : l'appui est lu dans l'axe du corps, un vrai vol et un salto restent des vols", function()
	local V = require("../src/ServerScriptService/Glisse/FreestyleValidator")
	local C = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
	H.eq(V.bodySupport(C, 3.3, 0.1, math.cos(math.rad(65))), true, "talus")
	H.eq(V.bodySupport(C, 3.3, nil, 1), false, "vol : rien dans l'axe du corps")
	H.eq(V.bodySupport(C, 3.3, 2.9, 0.9), false, "vol : sol trop loin")
	H.eq(V.bodySupport(C, 3.3, 0.5, 0.1), false, "corps couché (salto)")
	H.eq(V.bodySupport(C, 0.4, 0.1, 1), false, "déjà au sol")
end)

H.finish("freestyle_plafond_vitesse")
