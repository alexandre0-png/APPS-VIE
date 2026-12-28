--!strict
-- MarkKit : segments de traces de ski en coordonnées du monde et index par cases (module PUR, testé sous Lune). Le plan vient de MarkPlan ;
-- World/MarkClient crée les pièces autour de la caméra seulement.
local MarkKit = {}

MarkKit.CELL = 64 -- studs : côté d'une case de l'index
MarkKit.LIFT = 0.05 -- studs au-dessus de la neige
MarkKit.DROP_FACTOR = 1.2 -- une trace créée au rayon r reste jusqu'à 1,2 r (pas de clignotement à la limite)
-- Teinte opaque équivalente à l'ancienne trace (196, 207, 222 à 25 % de transparence sur une neige proche de 240, 242, 248).
MarkKit.COLOR = { 207, 216, 229 }

export type Segment = { id: number, ax: number, ay: number, az: number, bx: number, by: number, bz: number, x: number, y: number, z: number }

-- Segments d'une piste préparée, ajoutés à `out` (un segment = une pièce).
function MarkKit.append(out: { Segment }, prep: any, TrackKit: any, MarkPlan: any)
	for _, line in ipairs(MarkPlan.lines(prep)) do
		local px: number?, py: number?, pz: number? = nil, nil, nil
		for _, pt in ipairs(line.points) do
			local w = TrackKit.worldPoint(prep, pt[1], pt[2])
			local y = TrackKit.heightAt(prep, w.x, w.z) + MarkKit.LIFT
			if px and py and pz then
				table.insert(out, {
					id = #out + 1,
					ax = px,
					ay = py,
					az = pz,
					bx = w.x,
					by = y,
					bz = w.z,
					x = (px + w.x) / 2,
					y = (py + y) / 2,
					z = (pz + w.z) / 2,
				})
			end
			px, py, pz = w.x, y, w.z
		end
	end
end

local function key(ix: number, iz: number): number
	return ix * 100003 + iz
end

function MarkKit.index(segments: { Segment }): { [number]: { Segment } }
	local grid: { [number]: { Segment } } = {}
	for _, s in ipairs(segments) do
		local k = key(math.floor(s.x / MarkKit.CELL), math.floor(s.z / MarkKit.CELL))
		local list = grid[k]
		if not list then
			list = {}
			grid[k] = list
		end
		table.insert(list, s)
	end
	return grid
end

-- Distance 3D d'un segment à un point.
function MarkKit.distance(s: Segment, x: number, y: number, z: number): number
	return math.sqrt((s.x - x) ^ 2 + (s.y - y) ^ 2 + (s.z - z) ^ 2)
end

-- Segments à créer (dans `radius`, absents de `alive`), du plus proche au plus lointain.
function MarkKit.missing(grid: { [number]: { Segment } }, x: number, y: number, z: number, radius: number, alive: { [number]: any }): { Segment }
	local found: { { s: Segment, d: number } } = {}
	local c = MarkKit.CELL
	for ix = math.floor((x - radius) / c), math.floor((x + radius) / c) do
		for iz = math.floor((z - radius) / c), math.floor((z + radius) / c) do
			for _, s in ipairs(grid[key(ix, iz)] or {}) do
				if not alive[s.id] then
					local d = MarkKit.distance(s, x, y, z)
					if d <= radius then
						table.insert(found, { s = s, d = d })
					end
				end
			end
		end
	end
	table.sort(found, function(a, b)
		return if a.d ~= b.d then a.d < b.d else a.s.id < b.s.id
	end)
	local out = table.create(#found)
	for i, f in ipairs(found) do
		out[i] = f.s
	end
	return out
end

return MarkKit
