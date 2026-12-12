-- Geometry : géométrie pure (tables { X, Y, Z } ou Vector3, même interface). Sans dépendance Roblox.
-- Sert aux courses (points de contrôle, portes) et aux batailles (projectiles, zones).

local Geometry = {}

function Geometry.isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

function Geometry.validVec(p: any): boolean
	local t = type(p)
	if t ~= "table" and t ~= "userdata" and t ~= "vector" then
		return false
	end
	return Geometry.isFinite(p.X) and Geometry.isFinite(p.Y) and Geometry.isFinite(p.Z)
end

function Geometry.vec(x: number, y: number, z: number)
	return { X = x, Y = y, Z = z }
end

function Geometry.dist(a, b): number
	local dx, dy, dz = a.X - b.X, a.Y - b.Y, a.Z - b.Z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

function Geometry.horizontalDist(a, b): number
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

-- Plus proche approche du point `c` sur le segment [a, b].
-- Retour : distance minimale, paramètre s ∈ [0, 1] du point le plus proche.
function Geometry.segmentPointClosest(a, b, c): (number, number)
	local abx, aby, abz = b.X - a.X, b.Y - a.Y, b.Z - a.Z
	local len2 = abx * abx + aby * aby + abz * abz
	local s = 0
	if len2 > 1e-12 then
		s = ((c.X - a.X) * abx + (c.Y - a.Y) * aby + (c.Z - a.Z) * abz) / len2
		s = math.clamp(s, 0, 1)
	end
	local px, py, pz = a.X + abx * s, a.Y + aby * s, a.Z + abz * s
	local dx, dy, dz = c.X - px, c.Y - py, c.Z - pz
	return math.sqrt(dx * dx + dy * dy + dz * dz), s
end

-- Première entrée du segment [a, b] dans la sphère (c, r). Retour : s ∈ [0, 1] ou nil.
-- Si `a` est déjà dans la sphère : 0.
function Geometry.segmentSphereEntry(a, b, c, r: number): number?
	local dx, dy, dz = b.X - a.X, b.Y - a.Y, b.Z - a.Z
	local fx, fy, fz = a.X - c.X, a.Y - c.Y, a.Z - c.Z
	local cc = fx * fx + fy * fy + fz * fz - r * r
	if cc <= 0 then
		return 0
	end
	local aa = dx * dx + dy * dy + dz * dz
	if aa < 1e-12 then
		return nil
	end
	local bb = 2 * (fx * dx + fy * dy + fz * dz)
	local disc = bb * bb - 4 * aa * cc
	if disc < 0 then
		return nil
	end
	local sq = math.sqrt(disc)
	local s = (-bb - sq) / (2 * aa)
	if s >= 0 and s <= 1 then
		return s
	end
	return nil
end

-- Intersection de deux segments dans le plan XZ. Retour : paramètre s ∈ [0, 1] sur [p1, p2] ou nil.
function Geometry.segmentsCrossXZ(p1, p2, q1, q2): number?
	local rX, rZ = p2.X - p1.X, p2.Z - p1.Z
	local sX, sZ = q2.X - q1.X, q2.Z - q1.Z
	local denom = rX * sZ - rZ * sX
	if math.abs(denom) < 1e-9 then
		return nil
	end
	local qpX, qpZ = q1.X - p1.X, q1.Z - p1.Z
	local t = (qpX * sZ - qpZ * sX) / denom
	local u = (qpX * rZ - qpZ * rX) / denom
	if t >= 0 and t <= 1 and u >= 0 and u <= 1 then
		return t
	end
	return nil
end

function Geometry.lerp(a, b, s: number)
	return { X = a.X + (b.X - a.X) * s, Y = a.Y + (b.Y - a.Y) * s, Z = a.Z + (b.Z - a.Z) * s }
end

-- Normalise (x, y, z). Retour : vecteur unitaire, longueur d'origine ; nil si longueur nulle ou non finie.
function Geometry.normalize(x: number, y: number, z: number)
	if not (Geometry.isFinite(x) and Geometry.isFinite(y) and Geometry.isFinite(z)) then
		return nil, 0
	end
	local len = math.sqrt(x * x + y * y + z * z)
	if len < 1e-9 then
		return nil, 0
	end
	return { X = x / len, Y = y / len, Z = z / len }, len
end

return Geometry
