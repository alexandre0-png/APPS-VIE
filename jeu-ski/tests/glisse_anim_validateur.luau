-- Bout en bout, liaison d'animation -> validateur freestyle du serveur.
-- La CFrame de la racine est composée par le code du client (Modules/Glisse/GlisseRootPose : inclinaison lissée, normale
-- de la racine à vitesse bornée, salto, lacet du corps), relue comme le serveur la relit (FreestyleValidator.orientation,
-- pente du sol sous le joueur) puis poussée dans le validateur. Référence : la même descente avec la composition d'avant
-- la liaison (normale du terrain non filtrée, inclinaison de la physique).
--   honnête  : aucun rejet, mêmes figures que la référence ;
--   tricheur : rejeté pour les mêmes raisons que la référence (le filtre ne masque rien).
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
local ROOT_OFFSET = 3
local DT = 1 / 60
local PI = math.pi

-- Piste : pente damée, trois tremplins (dont un pris de biais par le virage), réceptions raides, bosses entre les deux.
local segs = { { 160, 14, "damee" }, { 40, 4, "artificielle" }, { 220, 32, "damee" }, { 60, 6, "damee" }, { 200, 30, "damee" }, { 60, 8, "damee" }, { 260, 28, "damee" } }
local _, baseH, snowAt = Terrain.profile(Config, segs, 4)
local KICKS = { { 180, 20, 10 }, { 460, 20, 9 }, { 720, 18, 8 } }
local function height(_x: number, z: number): number
	local d = -z
	local y = baseH(d)
	for _, k in KICKS do
		local u = (d - k[1]) / k[2]
		if u > 0 and u < 1 then
			y += k[3] * u * u
		end
	end
	if d > 600 and d < 680 then
		y += 0.5 * math.sin((d - 600) * 0.9) -- bosses : la normale du terrain bat vite
	end
	return y
end
local terrain = Terrain.fromHeight(Config, height, function(p)
	return snowAt(-p.Z)
end)

local function bodyYaw(disc: string, st: any): number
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
-- lacet du corps supposé par le serveur (GlissePolicy.bodyYaw : appui normal)
local function serverBodyYaw(disc: string): number
	if disc ~= "snowboard" then
		return 0
	end
	local d = Config.disciplines.snowboard
	return -d.stance * (d.stanceSide or 1)
end

-- Composition d'avant la liaison : normale du terrain telle quelle, inclinaison de la physique.
local function composeOld(ctx: any, st: any, disc: string): any
	local _, up, right = Physics.frame(ctx, st)
	local base = CFrame.fromMatrix(st.pos, right, up)
	if st.crashed then
		return base * CFrame.new(0, 1.2, 0) * CFrame.Angles(math.rad(-80), 0, 0)
	end
	return base * CFrame.new(0, ROOT_OFFSET, 0) * CFrame.Angles(st.flip or 0, 0, 0) * CFrame.Angles(0, bodyYaw(disc, st), 0)
end

-- Ce que le serveur lit d'une CFrame de racine (FreestyleService.sample).
local function serverSample(t: number, cf: any, disc: string, crashed: boolean): any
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

-- Une descente. inputFn(t, s) -> entrées ; forge(t, s) -> état montré (tricheur) ou nil.
-- Retourne les échantillons serveur des deux compositions et quelques mesures.
local function ride(disc: string, inputFn: (number, any) -> any, forge: ((number, any) -> any)?, duration: number?)
	local ctx = Physics.newContext(Config, V, disc)
	local g = terrain(V.new(0, height(0, -100) + 1, -100))
	local s = Physics.newState(ctx, g.position, 0)
	s.grounded, s.normal = true, g.normal
	local f = Physics.yawVector(V, 0)
	f = f - g.normal * f:Dot(g.normal)
	s.vel = f * (70 / f.Magnitude)
	local link = Link.new()
	local d = Config.disciplines[disc]
	local new, old = {}, {}
	local stats = { takeoffs = 0, lands = 0, crashes = 0, maxFlip = 0, filteredAir = 0, airFrames = 0 }
	local t, nextSample = 0, 0
	local rate = Config.freestyle.sampleRate
	for _ = 1, math.floor((duration or 16) / DT) do
		for _, e in Physics.step(ctx, s, inputFn(t, s), terrain, DT) do
			if e.type == "takeoff" then
				stats.takeoffs += 1
			elseif e.type == "land" then
				stats.lands += 1
			elseif e.type == "crash" then
				stats.crashes += 1
			end
		end
		t += DT
		local shown = (forge and forge(t, s)) or s
		stats.maxFlip = math.max(stats.maxFlip, math.abs(s.airFlip or 0))
		if not s.grounded then
			stats.airFrames += 1
			if Link.rootFiltered(shown) then
				stats.filteredAir += 1
			end
		end
		-- client : la liaison avance à chaque image (comme GlisseAnimator:drive puis GlisseRootPose.compose)
		Link.drive(link, LC, shown, d.skidMaxAngle, Config.pose.leanMax, DT)
		local cfNew = RootPose.compose(TYPES, Physics, Link, LC, ctx, shown, link, ROOT_OFFSET, bodyYaw(disc, shown), DT)
		-- la CFrame écrite dans la racine doit rester une rotation rigide, y compris pendant le rattrapage de la normale
		local rv, uv = cfNew.RightVector, cfNew.UpVector
		local skew = math.max(math.abs(rv.Magnitude - 1), math.abs(uv.Magnitude - 1), math.abs(rv:Dot(uv)))
		if skew > 1e-4 then
			error(("CFrame de racine non orthonormée à t = %.2f s (écart %.4f)"):format(t, skew))
		end
		if t >= nextSample then
			nextSample = t + 1 / rate
			table.insert(new, serverSample(t, cfNew, disc, shown.crashed))
			table.insert(old, serverSample(t, composeOld(ctx, shown, disc), disc, shown.crashed))
		end
	end
	return new, old, stats
end

local function judge(disc: string, samples: { any }): ({ string }, { string }, any)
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
	local summary = Validator.finishRun(run, 30, 42)
	return landed, rejected, summary
end

-- Pilotes honnêtes ---------------------------------------------------------------------------------------------------
local function base(t: number): any
	return { steer = 0.35 * math.sin(t * 1.3), tuck = 0, brake = 0, jump = false }
end
-- un pilote honnête lance sa figure à la sortie d'un tremplin, pas sur un décollement de bosse
local function flying(s: any): boolean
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
		name = "sauts droits et virages",
		fn = function(t: number)
			return base(t)
		end,
	},
	{
		name = "backflip à chaque tremplin",
		flips = true,
		fn = function(t: number, s: any)
			local i = base(t)
			if flying(s) and math.abs(s.airFlip or 0) < math.rad(300) then
				i.flip, i.steer = 1, 0
			end
			return i
		end,
	},
	{
		name = "frontflip à chaque tremplin",
		flips = true,
		fn = function(t: number, s: any)
			local i = base(t)
			if flying(s) and math.abs(s.airFlip or 0) < math.rad(300) then
				i.flip, i.steer = -1, 0
			end
			return i
		end,
	},
	{
		name = "rotation 360 à chaque tremplin",
		fn = function(t: number, s: any)
			local i = base(t)
			if flying(s) and math.abs(s.airYaw or 0) < math.rad(345) then
				i.spin, i.steer = 1, 0
			end
			return i
		end,
	},
	{
		name = "backflip et rotation mêlés",
		flips = true,
		fn = function(t: number, s: any)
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
}

for _, disc in { "ski", "snowboard" } do
	for _, pilot in PILOTS do
		H.test(string.format("honnête, %s, %s : aucun rejet et mêmes figures qu'avant la liaison", disc, pilot.name), function()
			local new, old, stats = ride(disc, pilot.fn)
			H.ok(stats.takeoffs >= 2, "la descente doit comporter des sauts : " .. stats.takeoffs)
			if pilot.flips then
				H.ok(stats.maxFlip > PI, "un salto doit avoir été tourné : " .. math.deg(stats.maxFlip))
			end
			local lN, rN, sN = judge(disc, new)
			local lO, rO, sO = judge(disc, old)
			H.eq(#rN, 0, "rejets avec la liaison : " .. table.concat(rN, ","))
			H.eq(table.concat(rN, ","), table.concat(rO, ","), "mêmes rejets qu'avant")
			H.eq(table.concat(lN, " "), table.concat(lO, " "), "mêmes figures qu'avant")
			H.eq(sN.score, sO.score, "même score")
			if pilot.flips then
				H.ok(string.find(table.concat(lN, " "), "/1", 1, true) ~= nil or stats.crashes > 0, "salto compté par le serveur : " .. table.concat(lN, " "))
			end
		end)
	end
end

H.test("la normale de la racine n'est jamais filtrée pendant un salto (le serveur y lit l'angle)", function()
	H.eq(Link.rootFiltered({ grounded = false, crashed = false, flip = 0.4 }), false, "salto en cours")
	H.eq(Link.rootFiltered({ grounded = false, crashed = false, flip = 0 }), true, "vol sans salto")
	H.eq(Link.rootFiltered({ grounded = true, crashed = false, flip = 0 }), true, "au sol")
	H.eq(Link.rootFiltered({ grounded = false, crashed = true, flip = 0 }), false, "chute")
	-- pendant un salto la racine porte exactement la verticale : l'angle relu par le serveur est celui de la physique
	local ctx = Physics.newContext(Config, V, "ski")
	local link = Link.new()
	local worst = 0
	for _, start in { V.new(0.5, 0.8, 0.3), V.new(-0.6, 0.7, -0.2) } do
		local n = start * (1 / start.Magnitude)
		local st = Physics.newState(ctx, V.new(0, 50, 0), 0.4)
		st.grounded, st.normal, st.vel, st.speed = true, n, V.new(0, 0, -40), 40
		for _ = 1, 30 do
			Link.drive(link, LC, st, 0.5, Config.pose.leanMax, DT)
			RootPose.compose(TYPES, Physics, Link, LC, ctx, st, link, ROOT_OFFSET, 0, DT)
		end
		st.grounded = false
		for i = 1, 40 do
			st.flip = i * 0.15
			Link.drive(link, LC, st, 0.5, Config.pose.leanMax, DT)
			local cf = RootPose.compose(TYPES, Physics, Link, LC, ctx, st, link, ROOT_OFFSET, 0, DT)
			local _, flip = Validator.orientation(cf, 0, CFrame, Vector3.yAxis)
			worst = math.max(worst, math.abs(Physics.wrapAngle(flip - st.flip)))
		end
	end
	H.ok(worst < 1e-3, "écart de salto relu : " .. worst)
end)

H.test("la racine porte l'inclinaison lissée de la liaison (roulis), le décalage du matériel et la pose de chute", function()
	local ctx = Physics.newContext(Config, V, "ski")
	local st = Physics.newState(ctx, V.new(0, 10, 0), 0)
	st.grounded, st.normal, st.vel, st.speed = true, V.new(0, 1, 0), V.new(0, 0, -40), 40
	local link = Link.new()
	link.bank = 0.5
	local cf = RootPose.compose(TYPES, Physics, Link, LC, ctx, st, link, ROOT_OFFSET, 0, DT)
	H.ok(math.abs(cf.UpVector.Y - math.cos(0.5)) < 1e-4, "roulis de la racine = link.bank : " .. cf.UpVector.Y)
	H.ok(math.abs(math.abs(cf.UpVector.X) - math.sin(0.5)) < 1e-4, "inclinaison autour de l'axe d'avance")
	H.ok((cf.Position - (st.pos + cf.UpVector * ROOT_OFFSET)).Magnitude < 1e-4, "décalage du matériel le long du haut du corps")
	-- l'état physique n'est jamais modifié par la composition
	H.eq(st.bank, 0, "st.bank intact")
	H.eq(st.vel, V.new(0, 0, -40), "st.vel intact")
	st.crashed = true
	local fallen = RootPose.compose(TYPES, Physics, Link, LC, ctx, st, link, ROOT_OFFSET, 0, DT)
	H.ok(math.abs(fallen.Position.Y - (st.pos.Y + LC.fall.lift)) < 1e-4, "chute : corps posé à fall.lift")
	H.ok(fallen.UpVector.Y < 0.6, "chute : corps allongé (" .. fallen.UpVector.Y .. ")")
end)

-- Tricheurs : l'état montré est forgé ; la composition du client ne doit rien cacher au serveur -------------------------
local CHEATS = {
	{
		name = "salto plus rapide que la physique (3 tours par seconde)",
		forge = function(t: number, s: any)
			if s.grounded or s.crashed then
				return nil
			end
			local c = table.clone(s)
			c.flip = (s.flip or 0) + t * 6 * PI
			return c
		end,
	},
	{
		name = "réception à l'envers",
		forge = function(_t: number, s: any)
			local c = table.clone(s)
			c.flip = (s.flip or 0) + PI
			return c
		end,
	},
	{
		name = "salto simulé au sol",
		forge = function(t: number, s: any)
			if not s.grounded then
				return nil
			end
			local c = table.clone(s)
			c.flip = t * 3
			return c
		end,
	},
}
for _, cheat in CHEATS do
	H.test("tricheur, " .. cheat.name .. " : mêmes rejets et mêmes figures qu'avant la liaison, aucun salto offert", function()
		local new, old = ride("ski", PILOTS[1].fn, cheat.forge)
		local lN, rN, sN = judge("ski", new)
		local lO, rO, sO = judge("ski", old)
		H.eq(table.concat(rN, ","), table.concat(rO, ","), "mêmes rejets qu'avant")
		H.eq(table.concat(lN, " "), table.concat(lO, " "), "mêmes figures qu'avant")
		H.eq(sN.score, sO.score, "même score")
		local hs = select(3, judge("ski", (ride("ski", PILOTS[1].fn))))
		H.ok(sN.score <= hs.score, string.format("le tricheur ne gagne rien : %s contre %s honnête", tostring(sN.score), tostring(hs.score)))
	end)
end

-- Contre-revue du tour 2 (QA) : pilote honnête qui tourne (rotation seule) dès le décollage, jusqu'à un angle donné, dans
-- les deux sens. Avec la normale filtrée sur la racine (tour 2), un 360 posé avec un peu d'avance (≈ 395°) n'était plus
-- compté (37 points au lieu de 162) ; la racine porte de nouveau la normale exacte : aucun écart toléré.
for _, disc in { "ski", "snowboard" } do
	H.test("honnête, " .. disc .. ", rotation seule arrêtée de 90 à 720° dans les deux sens : mêmes figures, mêmes rejets et même score qu'avant la liaison", function()
		local diff, rides, scored = {}, 0, 0
		for _, dir in { 1, -1 } do
			for cap = 90, 720, 45 do
				for _, extra in { 0, 20 } do
					local stop = cap + extra
					local fn = function(t: number, s: any)
						local i = base(t)
						if not s.grounded and not s.crashed and math.abs(s.airYaw or 0) < math.rad(stop) then
							i.spin, i.steer = dir, 0
						end
						return i
					end
					local new, old = ride(disc, fn)
					local lN, rN, sN = judge(disc, new)
					local lO, rO, sO = judge(disc, old)
					rides += 1
					if sO.score > 0 then
						scored += 1
					end
					if sN.score ~= sO.score or table.concat(lN, " ") ~= table.concat(lO, " ") or table.concat(rN, ",") ~= table.concat(rO, ",") then
						table.insert(
							diff,
							string.format(
								"%+d×%d° : %s points (%s | %s) contre %s (%s | %s) avant",
								dir,
								stop,
								tostring(sN.score),
								table.concat(lN, " "),
								table.concat(rN, ","),
								tostring(sO.score),
								table.concat(lO, " "),
								table.concat(rO, ",")
							)
						)
					end
				end
			end
		end
		H.ok(scored >= 10, string.format("le test voit des figures notées : %d descentes sur %d", scored, rides))
		H.eq(#diff, 0, string.format("%d descentes sur %d changent de score : %s", #diff, rides, table.concat(diff, " ; ")))
	end)
end

-- La racine ne dépend que de l'état physique et de link.bank : deux mémoires de liaison au passé différent donnent la même CFrame.
H.test("la CFrame de la racine ne garde aucune mémoire (décollage, réception, cassure de pente) : normale exacte à chaque image", function()
	local ctx = Physics.newContext(Config, V, "ski")
	local a = math.rad(35)
	local worst = 0
	for _, grounded in { true, false } do
		local st = Physics.newState(ctx, V.new(0, 10, 0), 0.3)
		st.grounded, st.normal, st.vel, st.speed = grounded, V.new(0, math.cos(a), -math.sin(a)), V.new(0, 0, -40), 40
		local fresh, used = Link.new(), Link.new()
		-- mémoire « usée » : normale visuelle restée ailleurs
		Link.rootNormal(used, LC, 0.6, 0.8, 0, false, DT)
		local c1 = RootPose.compose(TYPES, Physics, Link, LC, ctx, st, fresh, ROOT_OFFSET, 0, DT)
		local c2 = RootPose.compose(TYPES, Physics, Link, LC, ctx, st, used, ROOT_OFFSET, 0, DT)
		worst = math.max(worst, (c1.UpVector - c2.UpVector).Magnitude, (c1.Position - c2.Position).Magnitude)
		local want = if grounded then st.normal else Vector3.yAxis
		worst = math.max(worst, (c1.UpVector - want).Magnitude)
	end
	H.ok(worst < 1e-5, "écart " .. worst)
end)

H.finish("glisse_anim_validateur")
