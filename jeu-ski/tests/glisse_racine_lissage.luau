-- Contre-revue du commit « racine exacte » (ac24727) : que lit le serveur sur la racine AVEC l'inclinaison lissée de la liaison
-- d'animation (link.bank, ce que le client écrit) et SANS lissage (inclinaison de la physique, bornée de la même façon) ?
-- La normale n'est plus filtrée dans la racine (tests/glisse_anim_validateur.luau) ; il reste link.bank, qui a une mémoire.
-- Ce test MESURE l'effet de cette mémoire sur ce que lit le serveur et le borne :
--   - les figures validées, les rejets et le score sont identiques avec et sans lissage (pilotes honnêtes, deux disciplines) ;
--   - l'écart lu reste petit : lacet < 8°, salto < 3°, position des pieds < 0,8 stud.
-- Si un réglage (bankRate, bankSlew, airSlew) ou la composition change et fait sortir de ces bornes, ce test échoue.
local roblox = require("@lune/roblox")
local H = require("./lib/harness")
local function req(p)
	return require("../" .. p)
end
local Terrain = req("tests/lib/Terrain")
local Config = req("src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local LC = req("src/ReplicatedStorage/Config/GlisseLink")
local Physics = req("src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local Tricks = req("src/ReplicatedStorage/Modules/Glisse/GlisseTricks")
local Rig = req("src/ReplicatedStorage/Shared/AnimRig")
local IK = req("src/ReplicatedStorage/Shared/AnimIK")
local Link = req("src/ReplicatedStorage/Modules/Glisse/GlisseAnimLink")
local RootPose = req("src/ReplicatedStorage/Modules/Glisse/GlisseRootPose")
local Validator = req("src/ServerScriptService/Glisse/FreestyleValidator")
Link.use(Rig, IK)
local V = Terrain.V
local CFrame, Vector3 = roblox.CFrame, roblox.Vector3
local TYPES = { CFrame = CFrame, Vector3 = Vector3, up = Vector3.yAxis }
local ROOT_OFFSET, DT, PI = 3, 1 / 60, math.pi
local segs = { { 160, 14, "damee" }, { 40, 4, "artificielle" }, { 220, 32, "damee" }, { 60, 6, "damee" }, { 200, 30, "damee" }, { 60, 8, "damee" }, { 260, 28, "damee" } }
local _, baseH, snowAt = Terrain.profile(Config, segs, 4)
local KICKS = { { 180, 20, 10 }, { 460, 20, 9 }, { 720, 18, 8 } }
local function height(_x, z)
	local d = -z
	local y = baseH(d)
	for _, k in KICKS do
		local u = (d - k[1]) / k[2]
		if u > 0 and u < 1 then
			y += k[3] * u * u
		end
	end
	return y
end
local terrain = Terrain.fromHeight(Config, height, function(p)
	return snowAt(-p.Z)
end)
local function bodyYaw(disc, st)
	if disc ~= "snowboard" then
		return 0
	end
	local d = Config.disciplines.snowboard
	local side = d.stanceSide or 1
	if st.switch then
		side = -side
	end
	return -d.stance * side
end
local function serverBodyYaw(disc)
	if disc ~= "snowboard" then
		return 0
	end
	local d = Config.disciplines.snowboard
	return -d.stance * (d.stanceSide or 1)
end
local function serverSample(t, cf, disc, crashed)
	local feet = cf.Position - Vector3.new(0, ROOT_OFFSET, 0)
	local gy = height(feet.X, feet.Z)
	local yaw, flip = Validator.orientation(cf, serverBodyYaw(disc), CFrame, Vector3.yAxis)
	local e = 0.25
	local dx = (height(feet.X + e, feet.Z) - height(feet.X - e, feet.Z)) / (2 * e)
	local dz = (height(feet.X, feet.Z + e) - height(feet.X, feet.Z - e)) / (2 * e)
	local m = math.sqrt(dx * dx + 1 + dz * dz)
	return {
		t = t,
		x = feet.X,
		y = feet.Y,
		z = feet.Z,
		groundY = if feet.Y + 3 - gy <= 60 then gy else nil,
		yaw = yaw,
		flip = flip,
		groundPitch = Validator.groundPitch(-dx / m, 1 / m, -dz / m, yaw),
		crashed = crashed,
	}
end
local function ride(disc, inputFn)
	local ctx = Physics.newContext(Config, V, disc)
	local g = terrain(V.new(0, height(0, -100) + 1, -100))
	local s = Physics.newState(ctx, g.position, 0)
	s.grounded, s.normal = true, g.normal
	local f = Physics.yawVector(V, 0)
	f = f - g.normal * f:Dot(g.normal)
	s.vel = f * (70 / f.Magnitude)
	local link = Link.new()
	local d = Config.disciplines[disc]
	local bankMax = LC.bank and LC.bank.bankMax or 1
	local A, B = {}, {}
	local m = { yaw = 0, flip = 0, pos = 0, lag = 0, bank = 0, airLag = 0 }
	local t, nextSample = 0, 0
	for _ = 1, math.floor(16 / DT) do
		Physics.step(ctx, s, inputFn(t, s), terrain, DT)
		t += DT
		Link.drive(link, LC, s, d.skidMaxAngle, Config.pose.leanMax, DT)
		local cfA = RootPose.compose(TYPES, Physics, Link, LC, ctx, s, link, ROOT_OFFSET, bodyYaw(disc, s), DT)
		local phys = math.clamp(s.bank or 0, -bankMax, bankMax)
		local raw = { bank = phys }
		setmetatable(raw, { __index = link })
		local cfB = RootPose.compose(TYPES, Physics, Link, LC, ctx, s, raw, ROOT_OFFSET, bodyYaw(disc, s), DT)
		if not s.crashed then
			m.lag = math.max(m.lag, math.abs(link.bank - phys))
			m.bank = math.max(m.bank, math.abs(link.bank))
			if not s.grounded then
				m.airLag = math.max(m.airLag, math.abs(link.bank - phys))
			end
			local ya, fa = Validator.orientation(cfA, serverBodyYaw(disc), CFrame, Vector3.yAxis)
			local yb, fb = Validator.orientation(cfB, serverBodyYaw(disc), CFrame, Vector3.yAxis)
			m.yaw = math.max(m.yaw, math.abs(Physics.wrapAngle(ya - yb)))
			m.flip = math.max(m.flip, math.abs(Physics.wrapAngle(fa - fb)))
			m.pos = math.max(m.pos, (cfA.Position - cfB.Position).Magnitude)
		end
		if t >= nextSample then
			nextSample = t + 1 / Config.freestyle.sampleRate
			table.insert(A, serverSample(t, cfA, disc, s.crashed))
			table.insert(B, serverSample(t, cfB, disc, s.crashed))
		end
	end
	return A, B, m
end
local function judge(disc, samples)
	local run = Validator.newRun(Config, Tricks, disc, 0, "test")
	local landed, rejected = {}, {}
	for _, smp in samples do
		for _, e in Validator.runPush(run, smp) do
			if e.trick then
				table.insert(landed, string.format("%s/%d/%d", tostring(e.trick.name or e.trick.id), e.trick.spin or 0, e.trick.flips or 0))
			elseif e.type == "rejected" then
				table.insert(rejected, e.reason)
			end
		end
	end
	return landed, rejected, Validator.finishRun(run, 30, 42)
end
local AMP = 0.35
local function base(t)
	return { steer = AMP * math.sin(t * 1.3), tuck = 0, brake = 0, jump = false }
end
local function flying(s)
	if s.grounded or s.crashed then
		return false
	end
	local d = -s.pos.Z
	for _, k in KICKS do
		if d > k[1] + k[2] - 2 and d < k[1] + k[2] + 90 then
			return true
		end
	end
	return false
end
local PILOTS = {
	{
		"sauts droits et virages",
		function(t)
			return base(t)
		end,
	},
	{
		"backflip",
		function(t, s)
			local i = base(t)
			if flying(s) and math.abs(s.airFlip or 0) < math.rad(300) then
				i.flip, i.steer = 1, 0
			end
			return i
		end,
	},
	{
		"rotation 360",
		function(t, s)
			local i = base(t)
			if flying(s) and math.abs(s.airYaw or 0) < math.rad(345) then
				i.spin, i.steer = 1, 0
			end
			return i
		end,
	},
	{
		"backflip + rotation",
		function(t, s)
			local i = base(t)
			if flying(s) then
				i.steer = 0
				if math.abs(s.airFlip or 0) < math.rad(300) then
					i.flip = 1
				end
				if math.abs(s.airYaw or 0) < math.rad(345) then
					i.spin = 1
				end
			end
			return i
		end,
	},
	{
		"backflip, virage tenu en l'air",
		function(t, s)
			local i = base(t)
			if flying(s) and math.abs(s.airFlip or 0) < math.rad(300) then
				i.flip = 1
			end
			return i
		end,
	},
}
local worst = { yaw = 0, flip = 0, pos = 0, lag = 0 }
local scored = 0
for _, disc in { "ski", "snowboard" } do
	for _, p in PILOTS do
		H.test(("%s, %s : mêmes figures, mêmes rejets et même score avec l'inclinaison lissée et avec celle de la physique"):format(disc, p[1]), function()
			local A, B, m = ride(disc, p[2])
			local lA, rA, sA = judge(disc, A)
			local lB, rB, sB = judge(disc, B)
			for k in worst do
				worst[k] = math.max(worst[k], m[k])
			end
			if sA.score > 0 then
				scored += 1
			end
			H.eq(table.concat(lA, " "), table.concat(lB, " "), "mêmes figures")
			H.eq(table.concat(rA, ","), table.concat(rB, ","), "mêmes rejets")
			H.eq(sA.score, sB.score, "même score")
		end)
	end
end

H.test("le lissage de l'inclinaison déplace peu ce que lit le serveur (lacet < 8°, salto < 3°, pieds < 0,8 stud)", function()
	print(
		("    mesuré : retard du lissage %.3f rad au plus ; écart lu : lacet %.2f°, salto %.2f°, position %.2f stud ; %d descentes notées"):format(
			worst.lag,
			math.deg(worst.yaw),
			math.deg(worst.flip),
			worst.pos,
			scored
		)
	)
	H.ok(scored >= 6, "le test voit des descentes notées : " .. scored)
	H.ok(worst.lag > 0.01, "le lissage est bien actif dans ces descentes (sinon le test ne mesure rien) : " .. worst.lag)
	H.ok(math.deg(worst.yaw) < 8, "lacet : " .. math.deg(worst.yaw))
	H.ok(math.deg(worst.flip) < 3, "salto : " .. math.deg(worst.flip))
	H.ok(worst.pos < 0.8, "position : " .. worst.pos)
end)

H.finish("glisse_racine_lissage")
