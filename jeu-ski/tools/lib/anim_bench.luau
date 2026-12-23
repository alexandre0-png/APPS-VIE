-- Banc d'animation (noyau) : rejoue les VRAIES pistes avec la VRAIE physique et les pilotes types de tools/lib/feel_bench, fait
-- tourner à chaque image la VRAIE chaîne d'animation (GlisseAnimGraph -> contrôleur AnimKit -> clips générés) et reconstruit
-- le squelette par cinématique directe (AnimRig.fk) dans le repère monde de la HumanoidRootPart, comme GlisseClient l'écrit.
-- Mesure la distance des skis (pointe, milieu, talon de chaque ski) ou des semelles (planche) au sol, AVANT (clips seuls, pieds
-- solidaires de la racine) et APRÈS (GlisseAnimLink : inclinaison lissée, flexions, pieds posés par cinématique inverse).
-- Limites : le sol est le champ de hauteur du massif (grille de 1 stud), pas le terrain voxélisé de Roblox (4 studs) ; ni rails,
-- ni neige enfoncée ; l'avatar est le R15 par défaut. Ce banc ne voit pas l'image : il ne dit rien de l'allure des poses.
local fs = require("@lune/fs")
local FB = require("./feel_bench")
local Kit = require("../../src/ReplicatedStorage/Shared/AnimKit")
local Rig = require("../../src/ReplicatedStorage/Shared/AnimRig")
local IK = require("../../src/ReplicatedStorage/Shared/AnimIK")
local Link = require("../../src/ReplicatedStorage/Modules/Glisse/GlisseAnimLink")
local LinkCfg = require("../../src/ReplicatedStorage/Config/GlisseLink")
local AnimGraphs = require("../../src/ReplicatedStorage/Config/AnimGraphs")
local Graph = require("../../src/ReplicatedStorage/Modules/Glisse/GlisseAnimGraph")
local Physics = require("../../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local Terrain = require("../../tests/lib/Terrain")
local V = Terrain.V
Link.use(Rig, IK)

local AB = {}
AB.ROOT_OFFSET = 3 -- HipHeight 2 + demi-hauteur de la racine 1 (R15 par défaut) : semelles à -3 dans le repère de la racine
-- Tolérances (studs), justifiées dans docs/RESSENTI_GLISSE.md, lot 3 :
AB.TOL_PEN = 0.12 -- un ski enfoncé de moins que son épaisseur (0,12) montre encore sa face supérieure
AB.TOL_FLOAT = 0.3 -- ≈ 9 cm : moins que la demi-hauteur d'une chaussure (0,55), la lumière sous le ski reste peu visible

local clipCache: { [string]: any } = {}
local DIR = "src/ReplicatedStorage/Config/AnimClips/"
function AB.getClip(name: string): any?
	local c = clipCache[name]
	if c == nil then
		if fs.isFile(DIR .. name .. ".luau") then
			c = Kit.compile(require("../../src/ReplicatedStorage/Config/AnimClips/" .. name))
		else
			c = false
		end
		clipCache[name] = c
	end
	return if c == false then nil else c
end

-- Sol du massif : hauteur + normale (différences finies), ou nil hors du massif.
function AB.ground(x: number, z: number): (number?, number?, number?, number?)
	local y = FB.height(x, z)
	if y ~= y then
		return nil
	end
	local e = 0.25
	local a, b, c, d = FB.height(x + e, z), FB.height(x - e, z), FB.height(x, z + e), FB.height(x, z - e)
	if a ~= a or b ~= b or c ~= c or d ~= d then
		return y, 0, 1, 0
	end
	local nx, nz = -(a - b) / (2 * e), -(c - d) / (2 * e)
	local m = math.sqrt(nx * nx + 1 + nz * nz)
	return y, nx / m, 1 / m, nz / m
end

-- Lecteurs à portée limitée, comme les rayons du jeu (GlisseGround : départ à ref + probeUp, portée probeUp + probeDown) :
-- un sol hors de la fenêtre n'est pas lu. AB.RANGE = { up, down } est posé par AB.run depuis la configuration.
AB.RANGE = { up = 3, down = 8 }
local function inRange(y: number, ref: number): boolean
	return y == y and y <= ref + AB.RANGE.up and y >= ref - AB.RANGE.down
end
-- lèvre : (x, z, ref) -> hauteur
local function lipGround(x: number, z: number, ref: number): number?
	local y = FB.height(x, z)
	return if inRange(y, ref) then y else nil
end
-- pieds : (x, z) -> hauteur + normale, fenêtre centrée sur les pieds du skieur (AB.refY, posé à chaque image)
AB.refY = 0
local function footGround(x: number, z: number): (number?, number?, number?, number?)
	local y, nx, ny, nz = AB.ground(x, z)
	if y == nil or not inRange(y, AB.refY) then
		return nil
	end
	return y, nx, ny, nz
end

local function rot(base: { number }, flip: number, yaw: number, out: { number })
	-- base * Rx(flip) * Ry(yaw)
	local cf, sf, cy, sy = math.cos(flip), math.sin(flip), math.cos(yaw), math.sin(yaw)
	local l = { cy, 0, sy, sf * sy, cf, -sf * cy, -cf * sy, sf, cf * cy }
	IK.mul(base, l, out)
end

-- Repère monde de la racine, comme GlisseClient : base(avant, haut incliné) * décalage * salto * lacet du corps.
-- bank : inclinaison utilisée (physique = avant ; lissée = après).
-- link : mémoire de liaison (après : normale de la racine à vitesse bornée au sol, comme GlisseClient) ou nil (avant).
local function rootFrame(s: any, bank: number, bodyYaw: number, hrp: any, link: any?, dt: number?)
	local n = if s.grounded then s.normal else V.new(0, 1, 0)
	if link then
		local x, y, z = Link.rootNormal(link, LinkCfg, n.X, n.Y, n.Z, Link.rootFiltered(s), dt or FB.DT)
		if not s.crashed then
			n = V.new(x, y, z)
		end
	end
	local yv = Physics.yawVector(V, s.yaw + s.skid)
	local fwd = yv - n * yv:Dot(n)
	fwd = if fwd.Magnitude > 1e-6 then fwd.Unit else Physics.yawVector(V, s.yaw)
	local right = fwd:Cross(n)
	local b = math.clamp(bank, -1.2, 1.2)
	local up = n * math.cos(b) + right * math.sin(b)
	right = fwd:Cross(up)
	local z = right:Cross(up)
	local base = IK.fromAxes(right.X, right.Y, right.Z, up.X, up.Y, up.Z, z.X, z.Y, z.Z)
	rot(base, s.flip or 0, bodyYaw, hrp.r)
	local p = s.pos + up * AB.ROOT_OFFSET
	hrp.p[1], hrp.p[2], hrp.p[3] = p.X, p.Y, p.Z
	return up
end

local function newSide(): any
	return { frames = 0, worstPen = 0, worstFloat = 0, penFrames = 0, floatFrames = 0, sumPen = 0, maxJointStep = 0, maxKnee = 0, worstShort = 0, worstOver = 0, poses = 0, over30 = 0, over45 = 0 }
end

-- Mesure d'une image : skis (6 points) contre le terrain, ou semelles contre le dessus de la planche.
local function measure(m: any, frames: any, discipline: string, hrp: any, mode: any)
	local pen, float = 0, 0
	if discipline == "ski" then
		for _, side in { "L", "R" } do
			local a, b, c = Link.skiPoints(frames, side, mode)
			local low = math.huge
			-- 5 points : pointe, milieu, talon (lus par le solveur) et les deux quarts (jamais lus par le solveur)
			local q1 = { (a[1] + b[1]) / 2, (a[2] + b[2]) / 2, (a[3] + b[3]) / 2 }
			local q2 = { (c[1] + b[1]) / 2, (c[2] + b[2]) / 2, (c[3] + b[3]) / 2 }
			for _, pt in { a, q1, b, q2, c } do
				local g = FB.height(pt[1], pt[3])
				if g == g then
					pen = math.max(pen, g - pt[2])
					low = math.min(low, pt[2] - g)
				end
			end
			if low ~= math.huge then
				float = math.max(float, low)
			end
		end
	else
		-- planche soudée à la racine : son dessus est à ROOT_OFFSET - top sous la racine, le long du haut du corps
		local r, p = hrp.r, hrp.p
		for _, side in { "L", "R" } do
			local sole = Rig.sole(frames, side)
			local h = (sole[1] - p[1]) * r[2] + (sole[2] - p[2]) * r[5] + (sole[3] - p[3]) * r[8] + AB.ROOT_OFFSET - mode.top
			pen = math.max(pen, -h)
			float = math.max(float, h)
		end
	end
	m.frames += 1
	m.worstPen = math.max(m.worstPen, pen)
	m.worstFloat = math.max(m.worstFloat, float)
	m.sumPen += math.max(pen, 0)
	if pen > AB.TOL_PEN then
		m.penFrames += 1
	end
	if float > AB.TOL_FLOAT then
		m.floatFrames += 1
	end
end

local function qangle(a: any, b: any, o: number): number
	local d = math.abs(a[o + 1] * b[o + 1] + a[o + 2] * b[o + 2] + a[o + 3] * b[o + 3] + a[o + 4] * b[o + 4])
	return 2 * math.acos(math.min(1, d)) * 180 / math.pi
end

-- Rejoue une piste. opts : { plane = true (sol = plan de la physique, sans rayon), every = n (une image d'animation toutes les n images de physique, défaut 1), onFrame = fn }.
-- Retourne { before, after (mesures), run (résultat de feel_bench), board (planche contre le terrain), lip (prévisions) }.
function AB.run(cfg: any, track: any, discipline: string, pilot: string, seed: number?, opts: any?): any
	local every = (opts and opts.every) or 1
	AB.RANGE.up, AB.RANGE.down = cfg.world.probeUp, cfg.world.probeDown
	local graph = if discipline == "snowboard" then AnimGraphs.board else AnimGraphs.ski
	local mode = if discipline == "snowboard" then LinkCfg.ik.board else LinkCfg.ik.ski
	local disc = cfg.disciplines[discipline]
	local leanMax = cfg.pose.leanMax
	local function chain()
		return {
			ctl = Kit.newController(graph, AB.getClip),
			mem = Graph.new(),
			pose = Kit.newPose(),
			prev = Kit.newPose(),
			frames = Rig.newFrames(),
			hrp = { r = table.create(9, 0), p = { 0, 0, 0 } },
			m = newSide(),
			has = false,
		}
	end
	local A, B = chain(), chain()
	local link = Link.new()
	local board = { worstPen = 0, worstFloat = 0, frames = 0, penFrames = 0 }
	local lip = { predicted = 0, takeoffs = 0, warned = 0, streaks = 0, lead = {} :: { number }, err = {} :: { number }, last = nil :: number?, lastT = 0, startT = 0, startPred = 0 }
	local k = 0
	local wasGrounded = true
	local maxStepBank, maxStepEdge, maxStepComp, maxStepW, maxStepBankGround = 0, 0, 0, 0, 0
	local function jointStep(c: any)
		if c.has then
			local worst = 0
			for j = 10, 15 do
				worst = math.max(worst, qangle(c.pose.q, c.prev.q, (j - 1) * 4))
			end
			c.m.maxJointStep = math.max(c.m.maxJointStep, worst)
			c.m.poses += 1
			if worst > 30 then
				c.m.over30 += 1
			end
			if worst > 45 then
				c.m.over45 += 1
			end
		end
		Kit.copyPose(c.prev, c.pose)
		c.has = true
	end
	local run = FB.runTrack(cfg, track, discipline, pilot, seed, {
		trace = function(t: number, _pr: any, s: any)
			k += 1
			if (k - 1) % every ~= 0 then
				return
			end
			local dt = FB.DT * every
			local bodyYaw = 0
			if discipline == "snowboard" then
				local side = disc.stanceSide or 1
				bodyYaw = -disc.stance * (if s.switch then -side else side)
			end
			local active = s.grounded and not s.crashed and not s.grinding
			-- AVANT : clips seuls, inclinaison physique brute
			local stateA, paramsA = Graph.decide(A.mem, s, discipline, dt, leanMax, AnimGraphs.leanSign)
			for name, v in paramsA do
				A.ctl:setParam(name, v)
			end
			A.ctl:play(stateA)
			A.ctl:update(dt, A.pose)
			rootFrame(s, s.bank, bodyYaw, A.hrp)
			Rig.fk(A.pose, A.frames, A.hrp)
			-- APRÈS : liaison
			local pb, pe, pc, pw = link.bank, link.edgeL, link.comp, link.ikW
			Link.drive(link, LinkCfg, s, disc.skidMaxAngle, leanMax, dt)
			local stateB, paramsB = Graph.decide(B.mem, s, discipline, dt, leanMax, AnimGraphs.leanSign)
			local lean = math.clamp(link.lean * AnimGraphs.leanSign, -1, 1)
			if discipline == "snowboard" then
				paramsB.toe, paramsB.heel = math.clamp(lean, 0, 1), math.clamp(-lean, 0, 1)
			else
				paramsB.lean = lean
			end
			for name, v in paramsB do
				B.ctl:setParam(name, v)
			end
			B.ctl:play(stateB)
			B.ctl:update(dt, B.pose)
			-- lèvre : même suivi que GlisseClient (10 recherches par seconde, lecteur à portée limitée, deux recherches concordantes)
			local tLip = Link.lipTrack(link, LinkCfg, cfg.world, s.grounded and not s.crashed, s.pos.X, s.pos.Y, s.pos.Z, s.vel.X, s.vel.Z, lipGround, dt)
			if tLip then
				lip.predicted += 1
				if lip.last == nil or t - lip.lastT > 0.1 then
					-- nouvelle annonce : instant et temps annoncé
					lip.streaks += 1
					lip.startT, lip.startPred = t, tLip
				end
				lip.last, lip.lastT = tLip, t
			end
			if wasGrounded and not s.grounded and not s.crashed then
				lip.takeoffs += 1
				if lip.last and t - lip.lastT < 0.15 then
					lip.warned += 1
					table.insert(lip.lead, t - lip.startT) -- avance de l'annonce (s)
					table.insert(lip.err, lip.startPred - (t - lip.startT)) -- temps annoncé - temps réel (s)
				end
			end
			wasGrounded = s.grounded
			local comp = Link.compress(link, LinkCfg, s, tLip, dt)
			local up = rootFrame(s, link.bank, bodyYaw, B.hrp, link, dt)
			AB.refY = s.pos.Y
			local ground = footGround
			if opts and opts.plane and discipline ~= "snowboard" and active then
				-- budget bas (PerfBudget.Glisse[1].ikRays = false) : plan du sol lu par la physique, aucun rayon
				ground = Link.plane(s.pos.X, s.pos.Y, s.pos.Z, s.normal.X, s.normal.Y, s.normal.Z)
			end
			if discipline == "snowboard" then
				local h = B.hrp
				local o = -(AB.ROOT_OFFSET - mode.top)
				ground = Link.plane(h.p[1] + up.X * o, h.p[2] + up.Y * o, h.p[3] + up.Z * o, up.X, up.Y, up.Z)
			end
			local contact = if active then 1 else 0
			if discipline == "snowboard" then
				contact = if s.crashed then 0 else 1 -- la planche reste sous les pieds, en l'air aussi
			elseif not s.grounded and not s.crashed and s.vel.Y < 0 then
				local g = FB.height(s.pos.X, s.pos.Z)
				if g == g then
					contact = math.clamp(1 - (s.pos.Y - g) / LinkCfg.ik.airReach, 0, 1)
				end
			end
			link.keepLift = stateB == "push"
			Link.legs(link, LinkCfg, B.pose, B.hrp, ground, mode, contact, active, comp, dt)
			Rig.fk(B.pose, B.frames, B.hrp)
			maxStepBank = math.max(maxStepBank, math.abs(link.bank - pb) / dt)
			if active then
				maxStepBankGround = math.max(maxStepBankGround, math.abs(link.bank - pb) / dt)
			end
			maxStepEdge = math.max(maxStepEdge, math.abs(link.edgeL - pe) / dt)
			maxStepComp = math.max(maxStepComp, math.abs(link.comp - pc) / dt)
			if k > 1 then
				maxStepW = math.max(maxStepW, math.abs(link.ikW - pw) / dt)
			end
			jointStep(A)
			jointStep(B)
			-- mesure : au sol, debout (ni chute ni relevé : le corps est alors couché ou en appui sur les mains)
			if active and stateA ~= "getup" and stateB ~= "getup" then
				measure(A.m, A.frames, discipline, A.hrp, mode)
				measure(B.m, B.frames, discipline, B.hrp, mode)
				B.m.worstShort = math.max(B.m.worstShort, link.short)
				B.m.worstOver = math.max(B.m.worstOver, link.over)
				if discipline == "snowboard" then
					-- planche (rigide, soudée à la racine) contre le terrain : hors de portée de l'animation, mesuré pour information
					local r, p = B.hrp.r, B.hrp.p
					local pen, low = 0, math.huge
					for _, x in { -3.2, 0, 3.2 } do
						local wx = p[1] + r[1] * x - r[2] * AB.ROOT_OFFSET
						local wy = p[2] + r[4] * x - r[5] * AB.ROOT_OFFSET
						local wz = p[3] + r[7] * x - r[8] * AB.ROOT_OFFSET
						local g = FB.height(wx, wz)
						if g == g then
							pen = math.max(pen, g - wy)
							low = math.min(low, wy - g)
						end
					end
					board.frames += 1
					board.worstPen = math.max(board.worstPen, pen)
					if pen > AB.TOL_PEN then
						board.penFrames += 1
					end
					if low ~= math.huge then
						board.worstFloat = math.max(board.worstFloat, low)
					end
				end
			end
			if opts and opts.onFrame then
				opts.onFrame(t, s, link, A, B, stateB)
			end
		end,
	})
	return {
		before = A.m,
		after = B.m,
		run = run,
		board = board,
		lip = lip,
		steps = { bank = maxStepBank, bankGround = maxStepBankGround, edge = maxStepEdge, comp = maxStepComp, weight = maxStepW },
	}
end

function AB.merge(into: any, m: any)
	into.frames += m.frames
	into.worstPen = math.max(into.worstPen, m.worstPen)
	into.worstFloat = math.max(into.worstFloat, m.worstFloat)
	into.penFrames += m.penFrames
	into.floatFrames += m.floatFrames
	into.sumPen += m.sumPen
	into.maxJointStep = math.max(into.maxJointStep, m.maxJointStep)
	into.worstShort = math.max(into.worstShort, m.worstShort)
	into.worstOver = math.max(into.worstOver, m.worstOver)
	into.poses += m.poses
	into.over30 += m.over30
	into.over45 += m.over45
end
AB.newTotals = newSide

return AB
