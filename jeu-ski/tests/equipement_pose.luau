-- Poses avec le matériel : pieds dans l'axe de la planche et regard vers la descente (clips board_*, saisies), bâtons jamais vers l'avant, hors de
-- la neige, du buste, des jambes et de la tête (clips à ski et à pied). Cinématique directe du R15 sur les clips réels ; rien n'est vu à l'écran.
local H = require("./lib/harness")
local Kit = require("../src/ReplicatedStorage/Shared/AnimKit") :: any
local Rig = require("../src/ReplicatedStorage/Shared/AnimRig") :: any
local Pole = require("../src/ReplicatedStorage/Shared/PoleGrip") :: any
local Clips = {
	get = function(name: string): any
		return Kit.compile(require("../src/ReplicatedStorage/Config/AnimClips/" .. name) :: any)
	end,
}

local HAND = { L = 6, R = 9 }
local function each(name: string, fn: (any, number) -> ())
	local clip = Clips.get(name)
	local pose, frames = Kit.newPose(), Rig.newFrames()
	for i = 0, 20 do
		Kit.resetPose(pose)
		Kit.sample(clip, clip.dur * i / 20 * 0.999, pose)
		Rig.fk(pose, frames)
		fn(frames, i)
	end
end

local BOARD = { "board_idle", "board_glide", "board_jump", "board_air", "board_land", "board_skid", "board_grind" }
local GRABS = { "grab_mute", "grab_indy", "grab_nose", "grab_tail", "grab_melon" }

H.test("snowboard : pieds sur les fixations (x = ±0,85), dans l'axe de la planche, orteils en travers", function()
	for _, list in { BOARD, GRABS } do
		for _, name in list do
			each(name, function(f)
				for _, s in { { 12, -0.85 }, { 15, 0.85 } } do
					local p, r = f[s[1]].p, f[s[1]].r
					H.ok(math.abs(p[1] - s[2]) < 0.12 and math.abs(p[3]) < 0.12, ("%s : pied en (%.2f, %.2f)"):format(name, p[1], p[3]))
					H.ok(-r[9] < -0.9, name .. " : orteils vers -Z")
				end
			end)
		end
	end
end)

H.test("snowboard : buste ouvert et regard vers la pointe (-X), hors dérapage", function()
	for _, name in { "board_glide", "board_jump", "board_air", "board_land", "board_grind" } do
		each(name, function(f)
			H.ok(-f[3].r[3] < -0.8, ("%s : regard %.2f"):format(name, -f[3].r[3]))
			H.ok(-f[2].r[3] < -0.4, ("%s : buste %.2f"):format(name, -f[2].r[3]))
		end)
	end
	-- à l'arrêt, le regard balaie : jamais vers l'amont
	each("board_idle", function(f)
		H.ok(-f[3].r[3] < -0.5, "board_idle : regard")
	end)
end)

H.test("snowboard : carres d'orteils (-Z) et de talons (+Z) penchées du bon côté", function()
	for name, sign in { board_carve_toe = -1, board_carve_heel = 1 } do
		local base, add, frames = Kit.newPose(), Kit.newPose(), Rig.newFrames()
		Kit.sample(Clips.get("board_glide"), 0, base)
		Rig.fk(base, frames)
		local z0 = frames[3].p[3]
		Kit.resetPose(add)
		Kit.sample(Clips.get(name), 0, add)
		Kit.add(base, add, 1)
		Rig.fk(base, frames)
		H.ok((frames[3].p[3] - z0) * sign > 0.3, ("%s : tête déplacée de %.2f"):format(name, frames[3].p[3] - z0))
	end
end)

-- Distance signée minimale d'un point à une boîte (négative dedans).
local function inside(f: any, size: any, x: number, y: number, z: number): number
	local r, p = f.r, f.p
	local dx, dy, dz = x - p[1], y - p[2], z - p[3]
	local lx = r[1] * dx + r[4] * dy + r[7] * dz
	local ly = r[2] * dx + r[5] * dy + r[8] * dz
	local lz = r[3] * dx + r[6] * dy + r[9] * dz
	return math.max(math.abs(lx) - size[1] / 2, math.abs(ly) - size[2] / 2, math.abs(lz) - size[3] / 2)
end
local BODY = { [1] = "bassin", [2] = "buste", [3] = "tête", [10] = "cuisse G", [11] = "mollet G", [12] = "pied G", [13] = "cuisse D", [14] = "mollet D", [15] = "pied D" }
local worstBody: { [string]: number } = {}

local function poles(name: string, snow: number, clip: any?)
	each(name, function(f, i)
		local ut = f[2].r
		local fold = Pole.fold(ut[5], ut[8])
		for side, j in HAND do
			local h = f[j].p
			local sg = if side == "L" then -1 else 1
			local x, y, z = Pole.direction(sg, h[1], h[2], snow, fold, "R15")
			H.ok(z >= 0.2 and math.abs(x * x + y * y + z * z - 1) < 1e-6, name .. " : jamais vers l'avant")
			H.ok(h[2] + y * Pole.Length > snow - 0.02 or h[2] < snow + 0.5, ("%s : pointe dans la neige (%.2f)"):format(name, h[2] + y * Pole.Length))
			for k = 6, 20 do -- au-delà de la main et du poignet
				local d = Pole.Length * k / 20
				for part, label in BODY do
					local v = inside(f[part], Rig.SIZE[part], h[1] + x * d, h[2] + y * d, h[3] + z * d)
					worstBody[name] = math.min(worstBody[name] or math.huge, v)
					H.ok(v > -0.06, ("%s image %d, bâton %s : %.2f stud dans %s à %.1f de la main"):format(name, i, side, -v, label, d))
				end
			end
		end
	end)
end

H.test("bâtons à ski : en arrière, hors du corps et de la neige, dans tous les états de glisse", function()
	for _, name in { "ski_idle", "ski_glide", "ski_tuck", "ski_push", "ski_plow", "ski_skid", "jump_prep", "jump_takeoff", "jump_air", "jump_spin", "jump_land" } do
		poles(name, -3.12)
		print(("  [bâtons] %-14s marge au corps %.2f"):format(name, worstBody[name]))
	end
end)

H.test("bâtons : pendus en glisse, repliés sous les bras en recherche de vitesse", function()
	local function dirOf(name: string): (number, number)
		local yy, zz = 0, 0
		each(name, function(f)
			local r = f[2].r
			local _, y, z = Pole.direction(1, f[9].p[1], f[9].p[2], -3.12, Pole.fold(r[5], r[8]), "R15")
			yy += y / 21
			zz += z / 21
		end)
		return yy, zz
	end
	local gy = dirOf("ski_glide")
	local ty, tz = dirOf("ski_tuck")
	H.ok(gy < -0.7, ("glisse : %.2f"):format(gy))
	H.ok(ty > -0.35 and tz > 0.85, ("schuss : %.2f, %.2f"):format(ty, tz))
end)

H.test("bâtons R6 et mains basses : la pointe se couche au lieu de traverser la neige", function()
	for _, hy in { -0.8, -1.2, -1.8, -2.4 } do
		for fold = 0, 1.2, 0.1 do
			local _, y, z = Pole.direction(-1, -1.5, hy, -3, fold, "R6")
			H.ok(hy + y * Pole.Length >= -3 and z > 0, ("main à %.1f"):format(hy))
		end
	end
	H.eq(Pole.fold(1, 0.2), 0, "buste en arrière : aucun pli")
end)

H.test("switch : le bout qui mène change avec la glisse, gardé à basse vitesse", function()
	local Link = require("../src/ReplicatedStorage/Modules/Glisse/GlisseAnimLink") :: any
	local m = {}
	H.eq(Link.leadSide(m, 1, { switch = false }), 1)
	H.eq(Link.leadSide(m, 1, { switch = true }), -1)
	H.eq(Link.leadSide(m, -1, { switch = false }), -1, "goofy")
	local o = {}
	H.eq(Link.leadSide(o, 1, { along = -30 }), 1, "autre joueur vers la pointe")
	H.eq(Link.leadSide(o, 1, { along = 30 }), -1)
	H.eq(Link.leadSide(o, 1, { along = 0 / 0 }), -1, "valeur illisible : gardé")
	H.eq(Link.leadSide(o, 1, { along = -3 }), -1, "lent : gardé")
end)

H.finish("equipement_pose")
