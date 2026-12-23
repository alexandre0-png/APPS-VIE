--!strict
-- AnimIK : cinématique inverse PURE à deux os pour les jambes du R15 (hanche, genou, cheville), par-dessus une pose AnimKit.
-- Entrée : la pose du clip, ses repères de FK (AnimRig.fk) et le repère voulu du pied (centre + rotation, même espace que la FK).
-- Sortie : les quaternions de hanche / genou / cheville réécrits dans la pose (mélange `w` avec le clip), bornés aux longueurs
-- réelles du rig (AnimRig.C0 / C1) : une cible hors de portée est ramenée sur la sphère atteignable, jamais étirée.
-- Aucune API Roblox. Matrices 3x3 par lignes (9 nombres), comme AnimRig. Testé par tests/glisse_anim_liaison.luau.
local IK = {}

-- Géométrie des jambes du R15 : copie des lignes 10 à 15 d'AnimRig.C0 / C1 (un module pur ne peut pas en requérir un autre
-- sous Roblox et sous Lune avec le même chemin) ; l'égalité avec AnimRig est vérifiée par tests/glisse_anim_liaison.luau.
local C0 = { [10] = { -0.5, -0.199972, 0 }, [11] = { 0, -0.400946, 0 }, [12] = { 0, -0.547157, 0 }, [13] = { 0.5, -0.199972, 0 }, [14] = { 0, -0.400946, 0 }, [15] = { 0, -0.547157, 0 } }
local C1 = { [10] = { 0, 0.420782, 0 }, [11] = { 0, 0.379174, 0 }, [12] = { 0, 0.10194, 0 }, [13] = { 0, 0.420782, 0 }, [14] = { 0, 0.379174, 0 }, [15] = { 0, 0.10194, 0 } }
IK.C0, IK.C1 = C0, C1
-- Longueurs entre pivots (studs, R15 par défaut) : hanche -> genou, genou -> cheville.
IK.UPPER = C1[10][2] - C0[11][2]
IK.LOWER = C1[11][2] - C0[12][2]
IK.REACH = IK.UPPER + IK.LOWER
IK.HIP = { L = 10, R = 13 }

local function norm(x: number, y: number, z: number): (number, number, number, number)
	local m = math.sqrt(x * x + y * y + z * z)
	if m < 1e-9 then
		return 0, 0, 0, 0
	end
	return x / m, y / m, z / m, m
end
IK.norm = norm

-- Matrice (par lignes) à partir de trois axes colonnes X, Y, Z.
function IK.fromAxes(xx: number, xy: number, xz: number, yx: number, yy: number, yz: number, zx: number, zy: number, zz: number, out: { number }?): { number }
	local r = out or table.create(9, 0)
	r[1], r[2], r[3] = xx, yx, zx
	r[4], r[5], r[6] = xy, yy, zy
	r[7], r[8], r[9] = xz, yz, zz
	return r
end

function IK.mul(a: { number }, b: { number }, out: { number }?): { number }
	local r = out or table.create(9, 0)
	local r1, r2, r3 = a[1] * b[1] + a[2] * b[4] + a[3] * b[7], a[1] * b[2] + a[2] * b[5] + a[3] * b[8], a[1] * b[3] + a[2] * b[6] + a[3] * b[9]
	local r4, r5, r6 = a[4] * b[1] + a[5] * b[4] + a[6] * b[7], a[4] * b[2] + a[5] * b[5] + a[6] * b[8], a[4] * b[3] + a[5] * b[6] + a[6] * b[9]
	local r7, r8, r9 = a[7] * b[1] + a[8] * b[4] + a[9] * b[7], a[7] * b[2] + a[8] * b[5] + a[9] * b[8], a[7] * b[3] + a[8] * b[6] + a[9] * b[9]
	r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9] = r1, r2, r3, r4, r5, r6, r7, r8, r9
	return r
end

-- aT * b (rotation relative de b dans le repère de a).
local function mulT(a: { number }, b: { number }, r: { number })
	local r1, r2, r3 = a[1] * b[1] + a[4] * b[4] + a[7] * b[7], a[1] * b[2] + a[4] * b[5] + a[7] * b[8], a[1] * b[3] + a[4] * b[6] + a[7] * b[9]
	local r4, r5, r6 = a[2] * b[1] + a[5] * b[4] + a[8] * b[7], a[2] * b[2] + a[5] * b[5] + a[8] * b[8], a[2] * b[3] + a[5] * b[6] + a[8] * b[9]
	local r7, r8, r9 = a[3] * b[1] + a[6] * b[4] + a[9] * b[7], a[3] * b[2] + a[6] * b[5] + a[9] * b[8], a[3] * b[3] + a[6] * b[6] + a[9] * b[9]
	r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9] = r1, r2, r3, r4, r5, r6, r7, r8, r9
end

-- Rotation d'un vecteur autour d'un axe unitaire (Rodrigues), angle donné par cos / sin.
local function rotAxis(vx: number, vy: number, vz: number, ax: number, ay: number, az: number, c: number, s: number): (number, number, number)
	local d = (vx * ax + vy * ay + vz * az) * (1 - c)
	return vx * c + (ay * vz - az * vy) * s + ax * d, vy * c + (az * vx - ax * vz) * s + ay * d, vz * c + (ax * vy - ay * vx) * s + az * d
end
IK.rotAxis = rotAxis

-- out = Q * r, où Q est la plus petite rotation amenant l'axe Y de r (colonne 2) sur (bx, by, bz) unitaire.
local function swingY(r: { number }, bx: number, by: number, bz: number, out: { number })
	local ax, ay, az = r[2], r[5], r[8]
	local cx, cy, cz = ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
	local c = ax * bx + ay * by + az * bz
	local ux, uy, uz, s = norm(cx, cy, cz)
	if s < 1e-7 then
		if c > 0 then
			for i = 1, 9 do
				out[i] = r[i]
			end
			return
		end
		-- axes opposés : demi-tour autour de l'axe X du repère
		ux, uy, uz, s, c = r[1], r[4], r[7], 0, -1
	end
	for col = 1, 3 do
		local x, y, z = rotAxis(r[col], r[3 + col], r[6 + col], ux, uy, uz, c, s)
		out[col], out[3 + col], out[6 + col] = x, y, z
	end
end

-- Matrice de rotation (par lignes) -> quaternion x, y, z, w normalisé.
function IK.toQuat(r: { number }): (number, number, number, number)
	local m00, m01, m02, m10, m11, m12, m20, m21, m22 = r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9]
	local tr = m00 + m11 + m22
	local x, y, z, w
	if tr > 0 then
		local s = math.sqrt(tr + 1) * 2
		w, x, y, z = 0.25 * s, (m21 - m12) / s, (m02 - m20) / s, (m10 - m01) / s
	elseif m00 > m11 and m00 > m22 then
		local s = math.sqrt(1 + m00 - m11 - m22) * 2
		w, x, y, z = (m21 - m12) / s, 0.25 * s, (m01 + m10) / s, (m02 + m20) / s
	elseif m11 > m22 then
		local s = math.sqrt(1 + m11 - m00 - m22) * 2
		w, x, y, z = (m02 - m20) / s, (m01 + m10) / s, 0.25 * s, (m12 + m21) / s
	else
		local s = math.sqrt(1 + m22 - m00 - m11) * 2
		w, x, y, z = (m10 - m01) / s, (m02 + m20) / s, (m12 + m21) / s, 0.25 * s
	end
	local m = math.sqrt(x * x + y * y + z * z + w * w)
	return x / m, y / m, z / m, w / m
end

local function nlerpInto(q: { number }, o: number, x: number, y: number, z: number, w: number, t: number)
	local ax, ay, az, aw = q[o + 1], q[o + 2], q[o + 3], q[o + 4]
	if ax * x + ay * y + az * z + aw * w < 0 then
		x, y, z, w = -x, -y, -z, -w
	end
	local bx, by, bz, bw = ax + (x - ax) * t, ay + (y - ay) * t, az + (z - az) * t, aw + (w - aw) * t
	local m = math.sqrt(bx * bx + by * by + bz * bz + bw * bw)
	if not (m > 1e-9 and m < math.huge) then
		return -- quaternion nul, NaN ou infini : l'articulation garde sa valeur
	end
	q[o + 1], q[o + 2], q[o + 3], q[o + 4] = bx / m, by / m, bz / m, bw / m
end

local RU, RL, TMP = table.create(9, 0), table.create(9, 0), table.create(9, 0)

-- Pivot de hanche (même espace que `frames`) ; shift : décalage du bassin déjà décidé mais pas encore dans `frames`.
function IK.hipPivot(frames: any, side: string): (number, number, number)
	local lt = frames[1]
	local c0 = C0[IK.HIP[side]]
	local r, p = lt.r, lt.p
	return p[1] + r[1] * c0[1] + r[2] * c0[2] + r[3] * c0[3], p[2] + r[4] * c0[1] + r[5] * c0[2] + r[6] * c0[3], p[3] + r[7] * c0[1] + r[8] * c0[2] + r[9] * c0[3]
end

-- Pivot de cheville voulu pour un pied de centre (px, py, pz) et de rotation fr.
function IK.anklePivot(fr: { number }, px: number, py: number, pz: number, side: string): (number, number, number)
	local c1 = C1[IK.HIP[side] + 2]
	return px + fr[2] * c1[2], py + fr[5] * c1[2], pz + fr[8] * c1[2]
end

-- Résout une jambe. pose / frames : clip et sa FK ; fr, (px, py, pz) : repère voulu du pied ; w : poids 0..1 ;
-- (sx, sy, sz) : décalage du bassin à ajouter au pivot de hanche ; minReach / maxReach : fractions de la longueur de jambe.
-- Retourne (manque, excès) en studs : distance non couverte car la cible est trop loin (> 0) ou trop près (> 0).
function IK.solveLeg(
	pose: any,
	frames: any,
	side: string,
	fr: { number },
	px: number,
	py: number,
	pz: number,
	w: number,
	sx: number?,
	sy: number?,
	sz: number?,
	minReach: number?,
	maxReach: number?
): (number, number)
	local hip = IK.HIP[side]
	local knee, ankle = hip + 1, hip + 2
	local hx, hy, hz = IK.hipPivot(frames, side)
	hx, hy, hz = hx + (sx or 0), hy + (sy or 0), hz + (sz or 0)
	local ax, ay, az = IK.anklePivot(fr, px, py, pz, side)
	local dx, dy, dz, dist = norm(ax - hx, ay - hy, az - hz)
	local L1, L2 = IK.UPPER, IK.LOWER
	local lo, hi = IK.REACH * (minReach or 0.4), IK.REACH * (maxReach or 0.995)
	lo = math.max(lo, math.abs(L1 - L2) + 1e-3)
	local short, over = 0, 0
	if dist < 1e-6 then
		return 0, 0
	end
	local d = dist
	if d > hi then
		short, d = d - hi, hi
	elseif d < lo then
		over, d = lo - d, lo
	end
	-- loi des cosinus : angle à la hanche entre l'axe hanche-cheville et la cuisse
	local cosA = math.clamp((L1 * L1 + d * d - L2 * L2) / (2 * L1 * d), -1, 1)
	local sinA = math.sqrt(1 - cosA * cosA)
	-- pôle : côté où le clip plie déjà le genou ; à défaut, l'avant du bassin
	local up, lw = frames[hip], frames[knee]
	local c0k = C0[knee]
	local ur = up.r
	local kx = up.p[1] + ur[2] * c0k[2] - (hx - (sx or 0))
	local ky = up.p[2] + ur[5] * c0k[2] - (hy - (sy or 0))
	local kz = up.p[3] + ur[8] * c0k[2] - (hz - (sz or 0))
	local kd = kx * dx + ky * dy + kz * dz
	local ox, oy, oz, om = norm(kx - dx * kd, ky - dy * kd, kz - dz * kd)
	if om < 0.02 then
		local lt = frames[1].r
		local fx, fy, fz = -lt[3], -lt[6], -lt[9]
		local fd = fx * dx + fy * dy + fz * dz
		ox, oy, oz, om = norm(fx - dx * fd, fy - dy * fd, fz - dz * fd)
		if om < 1e-6 then
			ox, oy, oz = lt[2], lt[5], lt[8]
		end
	end
	-- genou, puis axes « bas » de la cuisse et du tibia
	local ux, uy, uz = dx * cosA + ox * sinA, dy * cosA + oy * sinA, dz * cosA + oz * sinA
	local gx, gy, gz = hx + ux * L1, hy + uy * L1, hz + uz * L1
	local tx, ty, tz = hx + dx * d, hy + dy * d, hz + dz * d
	local lx, ly, lz = norm(tx - gx, ty - gy, tz - gz)
	swingY(ur, -ux, -uy, -uz, RU)
	swingY(lw.r, -lx, -ly, -lz, RL)
	local q = pose.q
	mulT(frames[1].r, RU, TMP)
	local x, y, z, qw = IK.toQuat(TMP)
	nlerpInto(q, (hip - 1) * 4, x, y, z, qw, w)
	mulT(RU, RL, TMP)
	x, y, z, qw = IK.toQuat(TMP)
	nlerpInto(q, (knee - 1) * 4, x, y, z, qw, w)
	mulT(RL, fr, TMP)
	x, y, z, qw = IK.toQuat(TMP)
	nlerpInto(q, (ankle - 1) * 4, x, y, z, qw, w)
	pose.has[hip], pose.has[knee], pose.has[ankle] = true, true, true
	return short, over
end

return IK
