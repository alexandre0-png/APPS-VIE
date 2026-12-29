--!strict
-- ForestWorld : le monde vu par la forêt (Shared/ForestPlan) : hauteur du terrain (champ composite WorldField) et dégagement
-- (distance au plus proche obstacle : zone jouable des pistes, couloirs de remontée, sentiers, village, plateaux et arène).
-- Module PUR (les bibliothèques sont passées en paramètre) : identique sous Lune (tests) et dans le jeu (client ForestClient).
local ForestWorld = {}

local INDEX_CELL = 32
local RECT_MARGIN = 12 -- les rectangles (village, plateaux) comptent 12 studs de plus : lisière à 26 studs avec edge.margin = 14

-- Entrées du champ composite (même contenu que MountainBuilder.entries : un test les compare).
-- libs = { TrackKit, VillageKit, WorldField, LiftLogic, Tracks, Lifts, Village, World }
function ForestWorld.entries(libs: any, includeDev: boolean, yieldFn: (() -> ())?): { any }
	local entries = {}
	for _, def in ipairs(libs.Tracks.list(includeDev)) do
		if def.loadAtStart then
			table.insert(entries, libs.WorldField.trackEntry(libs.TrackKit, libs.TrackKit.prepare(def, 4)))
			if yieldFn then
				yieldFn()
			end
		end
	end
	table.insert(entries, libs.WorldField.villageEntry(libs.VillageKit, libs.Village))
	for _, plain in ipairs(libs.World.plains) do
		table.insert(entries, libs.WorldField.plainEntry(plain))
	end
	for _, lift in ipairs(libs.Lifts.list(includeDev)) do
		if lift.enabled then
			table.insert(entries, libs.WorldField.corridorEntry(lift, libs.World.corridor.halfWidth, libs.LiftLogic.groundClearance(lift, libs.World.corridor.clearance)))
		end
	end
	for _, path in ipairs(libs.World.paths) do
		table.insert(entries, libs.WorldField.pathEntry(path))
	end
	return entries
end

-- Environnement pour ForestPlan.generate : { heightAt, clearance, rect, bounds }.
function ForestWorld.env(libs: any, includeDev: boolean, yieldFn: (() -> ())?): any
	local entries = ForestWorld.entries(libs, includeDev, yieldFn)
	local points: { [number]: { { x: number, z: number, r: number, lift: boolean } } } = {}
	local function put(x: number, z: number, r: number, lift: boolean)
		local key = math.floor(x / INDEX_CELL) * 100003 + math.floor(z / INDEX_CELL)
		local list = points[key]
		if not list then
			list = {}
			points[key] = list
		end
		table.insert(list, { x = x, z = z, r = r, lift = lift })
	end
	for _, def in ipairs(libs.Tracks.list(includeDev)) do
		if def.loadAtStart then
			local prep = libs.TrackKit.prepare(def, 4)
			for i = 1, #prep.samples, 2 do
				put(prep.samples[i].x, prep.samples[i].z, def.bounds.playableHalfWidth, false)
			end
			if yieldFn then
				yieldFn()
			end
		end
	end
	for _, l in ipairs(libs.Lifts.list(includeDev)) do
		if l.enabled then
			local dx, dz = l.top.x - l.bottom.x, l.top.z - l.bottom.z
			local n = math.max(1, math.ceil(math.sqrt(dx * dx + dz * dz) / 8))
			for i = 0, n do
				put(l.bottom.x + dx * i / n, l.bottom.z + dz * i / n, libs.World.corridor.halfWidth, true)
			end
		end
	end
	for _, path in ipairs(libs.World.paths) do -- aucun arbre sur un sentier
		for i = 2, #path.points do
			local p, q = path.points[i - 1], path.points[i]
			local dx, dz = q.x - p.x, q.z - p.z
			local n = math.max(1, math.ceil(math.sqrt(dx * dx + dz * dz) / 8))
			for k = 0, n do
				put(p.x + dx * k / n, p.z + dz * k / n, path.halfWidth, false)
			end
		end
	end
	local rects = {}
	local v = libs.Village
	table.insert(rects, { x0 = v.center.x - v.halfSize.x, x1 = v.center.x + v.halfSize.x, z0 = v.center.z - v.halfSize.z, z1 = v.center.z + v.halfSize.z })
	for _, p in ipairs(libs.World.plains) do
		table.insert(rects, { x0 = p.cx - p.halfX, x1 = p.cx + p.halfX, z0 = p.cz - p.halfZ, z1 = p.cz + p.halfZ })
	end

	local function heightAt(x: number, z: number): number
		local h = libs.WorldField.heightAt(entries, x, z)
		return h or -1e4 -- hors massif : très bas (la densité d'altitude est alors nulle ; le dégagement l'écarte aussi)
	end
	local function clearance(x: number, z: number): number?
		local best = 1e9
		local cx, cz = math.floor(x / INDEX_CELL), math.floor(z / INDEX_CELL)
		for ix = cx - 2, cx + 2 do
			for iz = cz - 2, cz + 2 do
				local list = points[ix * 100003 + iz]
				if list then
					for _, p in ipairs(list) do
						local d = math.sqrt((p.x - x) ^ 2 + (p.z - z) ^ 2) - p.r
						if d < best then
							best = d
						end
					end
				end
			end
		end
		for _, r in ipairs(rects) do
			local dx = math.max(r.x0 - x, 0, x - r.x1)
			local dz = math.max(r.z0 - z, 0, z - r.z1)
			local d = math.sqrt(dx * dx + dz * dz) - RECT_MARGIN
			if d < best then
				best = d
			end
		end
		-- hors du massif : aucun terrain, donc interdit
		if not libs.WorldField.heightAt(entries, x, z) then
			return -1
		end
		return best
	end
	local minX, maxX, minZ, maxZ = libs.WorldField.bounds(entries)
	return {
		heightAt = heightAt,
		clearance = clearance,
		rect = { x0 = minX, z0 = minZ, x1 = maxX, z1 = maxZ },
		bounds = { minX = minX, maxX = maxX, minZ = minZ, maxZ = maxZ },
		entries = entries,
	}
end

return ForestWorld
