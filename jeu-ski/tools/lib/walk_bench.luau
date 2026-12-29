-- Banc de marche : inclinaison du sol (celle que voit le skieur qui marche : angle de la normale avec la verticale) et trajets à pied sur le champ
-- composite du massif. Maille de 4 studs, comme les voxels du terrain. Sert à tests/acces_pied.luau et tools/banc_acces.luau.
local M = {}

M.CELL = 4

-- Inclinaison (degrés) du sol en (x, z), sur 4 studs de base. Hors du massif : 90.
function M.tilt(heightAt: (number, number) -> number?, x: number, z: number): number
	local a, b, c, d = heightAt(x - 2, z), heightAt(x + 2, z), heightAt(x, z - 2), heightAt(x, z + 2)
	if not (a and b and c and d) then
		return 90
	end
	local gx, gz = (b - a) / 4, (d - c) / 4
	return math.deg(math.atan(math.sqrt(gx * gx + gz * gz)))
end

-- Pire inclinaison le long d'une polyligne { {x, z}, ... }, relevée tous les 2 studs, sur l'axe et à ±`side` studs. Renvoie (degrés, x, z, longueur).
function M.along(heightAt: (number, number) -> number?, points: { { number } }, side: number): (number, number, number, number)
	local worst, wx, wz, total = 0, 0, 0, 0
	for i = 2, #points do
		local a, b = points[i - 1], points[i]
		local dx, dz = b[1] - a[1], b[2] - a[2]
		local len = math.sqrt(dx * dx + dz * dz)
		total += len
		local ux, uz = dx / len, dz / len
		for s = 0, len, 2 do
			for _, off in { -side, 0, side } do
				local x, z = a[1] + ux * s - uz * off, a[2] + uz * s + ux * off
				local t = M.tilt(heightAt, x, z)
				if t > worst then
					worst, wx, wz = t, x, z
				end
			end
		end
	end
	return worst, wx, wz, total
end

-- Grille d'inclinaisons sur un rectangle : partagée par plusieurs recherches de trajet.
function M.grid(heightAt: (number, number) -> number?, x0: number, z0: number, x1: number, z1: number): any
	local C = M.CELL
	local g = { x0 = x0, z0 = z0, nx = math.floor((x1 - x0) / C) + 1, nz = math.floor((z1 - z0) / C) + 1, tilt = {} }
	for j = 0, g.nz - 1 do
		for i = 0, g.nx - 1 do
			g.tilt[j * g.nx + i + 1] = M.tilt(heightAt, x0 + i * C, z0 + j * C)
		end
	end
	return g
end

-- Plus court trajet (8 voisins) de a à b sans dépasser `cap` degrés ; nil si aucun. Renvoie (longueur, pire inclinaison, x, z du pire point).
function M.shortest(g: any, ax: number, az: number, bx: number, bz: number, cap: number): (number?, number?, number?, number?)
	local C, nx, nz = M.CELL, g.nx, g.nz
	local function node(x: number, z: number): number
		return math.clamp(math.floor((z - g.z0) / C + 0.5), 0, nz - 1) * nx + math.clamp(math.floor((x - g.x0) / C + 0.5), 0, nx - 1) + 1
	end
	local from, to = node(ax, az), node(bx, bz)
	local dist, prev, done = { [from] = 0 }, {}, {}
	local heap = { { 0, from } }
	local function push(d: number, n: number)
		local i = #heap + 1
		heap[i] = { d, n }
		while i > 1 and heap[i // 2][1] > heap[i][1] do
			heap[i], heap[i // 2] = heap[i // 2], heap[i]
			i //= 2
		end
	end
	local function pop(): { number }
		local top, last = heap[1], table.remove(heap) :: { number }
		if #heap > 0 then
			heap[1] = last
			local i = 1
			while true do
				local l, r, m = i * 2, i * 2 + 1, i
				if heap[l] and heap[l][1] < heap[m][1] then
					m = l
				end
				if heap[r] and heap[r][1] < heap[m][1] then
					m = r
				end
				if m == i then
					break
				end
				heap[i], heap[m] = heap[m], heap[i]
				i = m
			end
		end
		return top
	end
	while #heap > 0 do
		local cur = pop()
		local n = cur[2]
		if n == to then
			break
		end
		if not done[n] then
			done[n] = true
			local i, j = (n - 1) % nx, (n - 1) // nx
			for dj = -1, 1 do
				for di = -1, 1 do
					local ii, jj = i + di, j + dj
					if (di ~= 0 or dj ~= 0) and ii >= 0 and ii < nx and jj >= 0 and jj < nz then
						local m = jj * nx + ii + 1
						if not done[m] and g.tilt[m] <= cap then
							local d = dist[n] + C * math.sqrt(di * di + dj * dj)
							if d < (dist[m] or math.huge) then
								dist[m], prev[m] = d, n
								push(d, m)
							end
						end
					end
				end
			end
		end
	end
	if not dist[to] then
		return nil
	end
	local worst, wn, n = -1, to, to
	while n do
		if g.tilt[n] > worst then
			worst, wn = g.tilt[n], n
		end
		n = prev[n]
	end
	return dist[to], worst, g.x0 + ((wn - 1) % nx) * C, g.z0 + ((wn - 1) // nx) * C
end

return M
