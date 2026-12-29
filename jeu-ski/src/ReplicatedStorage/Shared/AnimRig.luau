--!strict
-- AnimRig : géométrie du R15 de Roblox (tailles de pièces, C0/C1 de chaque Motor6D) et cinématique directe PURE.
-- Sert (1) aux poupées articulées sans Motor6D (PNJ, aperçus), (2) aux tests de reconstruction de pose
-- (données exportées -> pose attendue), (3) à la mise à l'échelle des jambes par avatar.
-- Source des valeurs : docs/ANIMATIONS.md (Roblox-Client-Tracker, UnificationScale.Target ; identique à assets/animations/r15.py).
-- Formule Roblox : Part1 = Part0 * C0 * Transform * C1^-1 ; les rotations de C0 et C1 sont l'identité en R15.

local AnimRig = {}

-- Articulation animable d'un avatar : `AnimationConstraint` (R15 créés par Roblox depuis l'« Avatar Joint Upgrade » de 2026, obligatoire au
-- 18 février 2027) ou `Motor6D` (R6, anciens R15). Mêmes noms, mêmes parents, même `Transform` ; C0 / C1 y sont en LECTURE SEULE.
-- Relevé sur un vrai serveur Roblox : tools/reel/rig.luau.
function AnimRig.isJoint(d: any): boolean
	return d:IsA("AnimationConstraint") or d:IsA("Motor6D")
end

-- Même ordre que AnimKit.JOINTS (vérifié par tests/animkit.luau).
AnimRig.JOINTS = { "R", "W", "N", "LS", "LE", "LW", "RS", "RE", "RW", "LH", "LK", "LA", "RH", "RK", "RA" }
AnimRig.MOTOR = {
	R = "Root",
	W = "Waist",
	N = "Neck",
	LS = "LeftShoulder",
	LE = "LeftElbow",
	LW = "LeftWrist",
	RS = "RightShoulder",
	RE = "RightElbow",
	RW = "RightWrist",
	LH = "LeftHip",
	LK = "LeftKnee",
	LA = "LeftAnkle",
	RH = "RightHip",
	RK = "RightKnee",
	RA = "RightAnkle",
}
-- Indice (1..15) de l'articulation parente ; 0 = HumanoidRootPart.
AnimRig.PARENT = { 0, 1, 2, 2, 4, 5, 2, 7, 8, 1, 10, 11, 1, 13, 14 }
AnimRig.PART = {
	"LowerTorso",
	"UpperTorso",
	"Head",
	"LeftUpperArm",
	"LeftLowerArm",
	"LeftHand",
	"RightUpperArm",
	"RightLowerArm",
	"RightHand",
	"LeftUpperLeg",
	"LeftLowerLeg",
	"LeftFoot",
	"RightUpperLeg",
	"RightLowerLeg",
	"RightFoot",
}
AnimRig.C0 = {
	{ 0, -1, 0 },
	{ 0, 0.200025, 0 },
	{ 0, 0.800017, 0 },
	{ -1, 0.563017, 0 },
	{ 0, -0.334165, 0 },
	{ 0, -0.500929, 0 },
	{ 1, 0.563017, 0 },
	{ 0, -0.334165, 0 },
	{ 0, -0.500929, 0 },
	{ -0.5, -0.199972, 0 },
	{ 0, -0.400946, 0 },
	{ 0, -0.547157, 0 },
	{ 0.5, -0.199972, 0 },
	{ 0, -0.400946, 0 },
	{ 0, -0.547157, 0 },
}
AnimRig.C1 = {
	{ 0, -0.199972, 0 },
	{ 0, -0.799986, 0 },
	{ 0, -0.5, 0 },
	{ 0.5, 0.394327, 0 },
	{ 0, 0.258579, 0 },
	{ 0, 0.125045, 0 },
	{ -0.5, 0.394327, 0 },
	{ 0, 0.258579, 0 },
	{ 0, 0.125045, 0 },
	{ 0, 0.420782, 0 },
	{ 0, 0.379174, 0 },
	{ 0, 0.10194, 0 },
	{ 0, 0.420782, 0 },
	{ 0, 0.379174, 0 },
	{ 0, 0.10194, 0 },
}
AnimRig.SIZE = {
	{ 2, 0.4, 1 },
	{ 2, 1.6, 1 },
	{ 1.2, 1.2, 1.2 },
	{ 1, 1.1687, 1 },
	{ 1, 1.0519, 1 },
	{ 1, 0.3, 1 },
	{ 1, 1.1687, 1 },
	{ 1, 1.0519, 1 },
	{ 1, 0.3, 1 },
	{ 1, 1.2166, 1 },
	{ 1, 1.1931, 1 },
	{ 1, 0.3, 1 },
	{ 1, 1.2166, 1 },
	{ 1, 1.1931, 1 },
	{ 1, 0.3, 1 },
}
AnimRig.FOOT_HALF = 0.15
AnimRig.GROUND_Y = -3 -- semelle au sol, repère de la HumanoidRootPart, pose neutre

-- Hauteur hanche -> semelle d'un R15 par défaut (sert de référence au rapport d'échelle des jambes).
AnimRig.LEG_LENGTH = 0.4208 + 0.4009 + 0.3792 + 0.5472 + 0.1019 + AnimRig.FOOT_HALF -- hanche -> semelle = 2,0

function AnimRig.newFrames(): any
	local f = {}
	for i = 1, 15 do
		f[i] = { r = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }, p = { 0, 0, 0 } }
	end
	return f
end

local function qToMat(x: number, y: number, z: number, w: number, r: { number })
	local xx, yy, zz = x * x, y * y, z * z
	r[1], r[2], r[3] = 1 - 2 * (yy + zz), 2 * (x * y - z * w), 2 * (x * z + y * w)
	r[4], r[5], r[6] = 2 * (x * y + z * w), 1 - 2 * (xx + zz), 2 * (y * z - x * w)
	r[7], r[8], r[9] = 2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (xx + yy)
end

-- Cinématique directe. pose : tampon AnimKit (q, p). hrp : { r = 9 nombres, p = 3 nombres } (identité par défaut).
-- out : tampon AnimRig.newFrames() réutilisable. rootScale : échelle de la translation de Root (jambes d'avatar).
-- Retour : out[j] = repère monde de la pièce enfant de l'articulation j (r : matrice 3x3 par lignes, p : centre).
function AnimRig.fk(pose: any, out: any?, hrp: any?, rootScale: number?): any
	local frames = out or AnimRig.newFrames()
	local R0 = if hrp then hrp.r else { 1, 0, 0, 0, 1, 0, 0, 0, 1 }
	local P0 = if hrp then hrp.p else { 0, 0, 0 }
	local q, p = pose.q, pose.p
	local C0, C1, PARENT = AnimRig.C0, AnimRig.C1, AnimRig.PARENT
	local rt = { 0, 0, 0 }
	local rs = rootScale or 1
	local tr = {}
	for j = 1, 15 do
		local o = (j - 1) * 4
		qToMat(q[o + 1], q[o + 2], q[o + 3], q[o + 4], tr)
		local par = PARENT[j]
		local pr, pp
		if par == 0 then
			pr, pp = R0, P0
		else
			pr, pp = frames[par].r, frames[par].p
		end
		local c0, c1 = C0[j], C1[j]
		local tx, ty, tz = 0, 0, 0
		if j == 1 then
			tx, ty, tz = p[1] * rs, p[2] * rs, p[3] * rs
		end
		-- p1 = pp + pr * (c0 + t) - r1 * c1, r1 = pr * Rt
		local ax, ay, az = c0[1] + tx, c0[2] + ty, c0[3] + tz
		local f = frames[j]
		local r1 = f.r
		for row = 0, 2 do
			local a, b, c = pr[row * 3 + 1], pr[row * 3 + 2], pr[row * 3 + 3]
			r1[row * 3 + 1] = a * tr[1] + b * tr[4] + c * tr[7]
			r1[row * 3 + 2] = a * tr[2] + b * tr[5] + c * tr[8]
			r1[row * 3 + 3] = a * tr[3] + b * tr[6] + c * tr[9]
		end
		rt[1], rt[2], rt[3] = c1[1], c1[2], c1[3]
		local fp = f.p
		for row = 0, 2 do
			fp[row + 1] = pp[row + 1] + pr[row * 3 + 1] * ax + pr[row * 3 + 2] * ay + pr[row * 3 + 3] * az - (r1[row * 3 + 1] * rt[1] + r1[row * 3 + 2] * rt[2] + r1[row * 3 + 3] * rt[3])
		end
	end
	return frames
end

-- Centre de la semelle d'un pied (repère monde), à partir des repères de FK : side "L" ou "R".
function AnimRig.sole(frames: any, side: string): { number }
	local f = frames[if side == "L" then 12 else 15]
	local r, p = f.r, f.p
	local h = AnimRig.FOOT_HALF
	return { p[1] - r[2] * h, p[2] - r[5] * h, p[3] - r[8] * h }
end

-- Échelle d'un avatar par rapport au R15 de référence (centre de la racine à 3 studs du sol) : hauteur réelle `HipHeight + racine / 2`.
-- L'avatar par défaut actuel de Roblox vaut 3,19 (jambes 10 % plus longues) : sans cette échelle ses skis s'enfonceraient de 0,2 stud.
-- Valeur absente ou aberrante : `fallback` (BodyHeightScale).
AnimRig.STAND = 3
function AnimRig.avatarScale(hipHeight: any, rootSizeY: any, fallback: number): number
	if type(hipHeight) == "number" and type(rootSizeY) == "number" and hipHeight > 0 then
		local k = (hipHeight + rootSizeY / 2) / AnimRig.STAND
		if k >= 0.4 and k <= 2.5 then
			return k
		end
	end
	return fallback
end

return AnimRig
