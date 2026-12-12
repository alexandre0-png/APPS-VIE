-- Terrains analytiques pour les tests et le banc : simulent un raycast vertical (portée identique au jeu).
local roblox = require("@lune/roblox")
local V = roblox.Vector3

local Terrain = {}
Terrain.V = V

-- Construit un échantillonneur à partir d'une fonction de hauteur f(x, z) et d'une fonction de neige.
function Terrain.fromHeight(cfg, f, snowAt)
	local up, down = cfg.world.probeUp, cfg.world.probeDown
	return function(pos)
		local y = f(pos.X, pos.Z)
		if y ~= y then
			return nil
		end
		if pos.Y + up < y or pos.Y - down > y then
			return nil -- hors de portée du rayon
		end
		local e = 0.25
		local dx = (f(pos.X + e, pos.Z) - f(pos.X - e, pos.Z)) / (2 * e)
		local dz = (f(pos.X, pos.Z + e) - f(pos.X, pos.Z - e)) / (2 * e)
		local n = V.new(-dx, 1, -dz)
		n = n * (1 / n.Magnitude)
		return { position = V.new(pos.X, y, pos.Z), normal = n, snow = if snowAt then snowAt(pos) else "damee" }
	end
end

-- Pente plane de `deg` degrés descendant vers -Z (direction du lacet 0).
function Terrain.slope(cfg, deg, snow)
	local t = math.tan(math.rad(deg))
	return Terrain.fromHeight(cfg, function(_, z)
		return t * z
	end, function()
		return snow or "damee"
	end)
end

-- Profil le long de -Z : segments { longueur, pente°, neige }, raccords adoucis sur `blend` studs.
-- Retourne sample, height(d), snowAt(d), longueur totale.
function Terrain.profile(cfg, segments, blend)
	blend = blend or 6
	local starts, heights = {}, {}
	local d, y = 0, 0
	for i, seg in segments do
		starts[i] = d
		heights[i] = y
		d += seg[1]
		y -= seg[1] * math.tan(math.rad(seg[2]))
	end
	local total = d
	local function slopeAt(dist)
		for i = #segments, 1, -1 do
			if dist >= starts[i] then
				return math.tan(math.rad(segments[i][2])), i
			end
		end
		return math.tan(math.rad(segments[1][2])), 1
	end
	local function rawH(dist)
		if dist <= 0 then
			return -dist * math.tan(math.rad(segments[1][2]))
		end
		local _, i = slopeAt(dist)
		return heights[i] - (dist - starts[i]) * math.tan(math.rad(segments[i][2]))
	end
	local function h(dist)
		-- moyenne glissante pour adoucir les cassures (la vraie piste aura des raccords arrondis)
		local acc, k = 0, 0
		for o = -blend, blend, blend / 4 do
			acc += rawH(dist + o)
			k += 1
		end
		return acc / k
	end
	local function snowAt(dist)
		local _, i = slopeAt(dist)
		return segments[i][3] or "damee"
	end
	local sample = Terrain.fromHeight(cfg, function(_, z)
		return h(-z)
	end, function(pos)
		return snowAt(-pos.Z)
	end)
	return sample, h, snowAt, total
end

-- Ajoute un tremplin (bosse lisse en cosinus) et une réception à un profil de hauteur existant.
function Terrain.withKicker(cfg, baseH, snowAt, at, length, height)
	local function f(_, z)
		local d = -z
		local y = baseH(d)
		local u = (d - at) / length
		if u > 0 and u < 1 then
			-- montée progressive puis lèvre nette (pas de redescente : la réception est la pente qui suit)
			y += height * (1 - math.cos(u * math.pi / 2)) ^ 1.5
		end
		return y
	end
	return Terrain.fromHeight(cfg, f, function(pos)
		return snowAt(-pos.Z)
	end)
end

return Terrain
