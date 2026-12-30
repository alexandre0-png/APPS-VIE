--!strict
-- SnowPiles : congères de déneigement au bord de la place et des rues du village (module PUR). Sculptées dans le terrain par
-- MountainBootstrap (Terrain:FillBall) : aucun triangle de décor, aucune pièce, collision naturelle et franchissable (1 à 2 studs).
-- Jamais devant une porte, dans un bâtiment, sur une rue ni contre un objet du village.
local SnowPiles = {}

-- repère relatif au centre du village ; `top` : sommet de la boule passée à FillBall ; `height` : hauteur obtenue au-dessus de la neige
export type Pile = { x: number, z: number, radius: number, top: number, height: number }

-- Mesuré sur un vrai serveur (balayage de rayons et de sommets) : la surface du moteur monte bien plus haut que la boule écrite, et par paliers
-- d'un voxel. `reach` : portée horizontale, donc distance minimale au pavé (sinon la neige le traverse : 12 % des pavés au premier essai).
SnowPiles.KINDS = {
	low = { radius = 5, top = 0, height = 0.7, reach = 5 },
	mid = { radius = 5, top = 0.5, height = 1.8, reach = 6.4 },
	corner = { radius = 6, top = 1, height = 2.3, reach = 7.4 },
}
SnowPiles.STEP = 7
SnowPiles.CLEAR = 6 -- distance gardée aux portes, bâtiments et objets

local function near(rect: { number }, x: number, z: number, m: number): boolean
	return x > rect[1] - m and x < rect[2] + m and z > rect[3] - m and z < rect[4] + m
end

-- kit : Shared/VillageKit ; life : Config/WorldLife ; seed : rend le tirage identique à chaque génération.
function SnowPiles.plan(v: any, kit: any, life: any): { Pile }
	local rects: { { number } } = {}
	local walk: { { number } } = { kit.plazaRect(v) }
	for _, st in ipairs(v.streets or {}) do
		table.insert(walk, kit.streetRect(st))
	end
	for _, b in ipairs(kit.layout(v)) do
		local x0, x1, z0, z1 = kit.footprint(b)
		table.insert(rects, { x0, x1, z0, z1 })
		local p = kit.path(v, b, 6)
		if p then
			table.insert(rects, { p.cx - p.sx / 2, p.cx + p.sx / 2, p.cz - p.sz / 2, p.cz + p.sz / 2 })
		end
	end
	local gs = v.gondolaStation
	table.insert(rects, { gs.dx - gs.sizeX / 2, gs.dx + gs.sizeX / 2, gs.dz - gs.sizeZ / 2, gs.dz + gs.sizeZ / 2 })
	for _, f in ipairs(v.flats or {}) do
		table.insert(rects, { f.dx - f.size[1] / 2, f.dx + f.size[1] / 2, f.dz - f.size[3] / 2, f.dz + f.size[3] / 2 })
	end
	for _, p in ipairs(kit.props(v, life)) do
		table.insert(rects, { p.x, p.x, p.z, p.z })
	end
	table.insert(rects, { v.spawn.dx, v.spawn.dx, v.spawn.dz, v.spawn.dz })

	local seed = 20261
	local function rand(): number
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end
	local out: { Pile } = {}
	-- (x, z) : point du bord du pavé ; (nx, nz) : direction vers l'extérieur
	local function try(x: number, z: number, nx: number, nz: number, corner: boolean)
		local pick, skip = rand(), rand()
		if not corner and skip < 0.22 then
			return
		end
		local kind = if corner then SnowPiles.KINDS.corner elseif pick < 0.4 then SnowPiles.KINDS.mid else SnowPiles.KINDS.low
		x, z = x + nx * kind.reach, z + nz * kind.reach
		for _, w in ipairs(walk) do
			if near(w, x, z, kind.reach - 0.1) then
				return
			end
		end
		for _, b in ipairs(rects) do
			if near(b, x, z, SnowPiles.CLEAR) then
				return
			end
		end
		table.insert(out, { x = x, z = z, radius = kind.radius, top = kind.top, height = kind.height })
	end
	for i, w in ipairs(walk) do
		for x = w[1] + 2, w[2] - 2, SnowPiles.STEP do
			try(x, w[3], 0, -1, false)
			try(x, w[4], 0, 1, false)
		end
		for z = w[3] + 2, w[4] - 2, SnowPiles.STEP do
			try(w[1], z, -1, 0, false)
			try(w[2], z, 1, 0, false)
		end
		if i == 1 then -- tas de déneigement aux coins de la place
			for _, sx in ipairs({ -1, 1 }) do
				for _, sz in ipairs({ -1, 1 }) do
					try(if sx < 0 then w[1] else w[2], if sz < 0 then w[3] else w[4], sx, sz, true)
				end
			end
		end
	end
	return out
end

return SnowPiles
