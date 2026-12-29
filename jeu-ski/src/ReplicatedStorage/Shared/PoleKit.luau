--!strict
-- PoleKit : piquets de limite jouable instanciés localement par rayon. Module PUR (testé sous Lune).
-- Plan = positions le long des pistes ouvertes ; sélection = les plus proches de la caméra sous un plafond de PIÈCES.
local PoleKit = {}

export type Item = { id: string, trackId: string, s: number, lateral: number, kind: string, difficulty: string? }

-- Une paire de piquets (gauche/droite de la limite jouable) tous les `cfg.spacing` studs, comme l'ancien balisage serveur.
-- `samples` : pour chaque piste { id, first, total, playableHalfWidth }.
function PoleKit.plan(tracks: { { id: string, first: number, total: number, playableHalfWidth: number, pisteHalfWidth: number?, difficulty: string?, unmarked: boolean? } }, cfg: any): { Item }
	local out: { Item } = {}
	for _, t in ipairs(tracks) do
		local s = t.first + 6
		local i = 0
		while s < t.total - 6 do
			table.insert(out, { id = t.id .. ":L" .. i, trackId = t.id, s = s, lateral = -t.playableHalfWidth, kind = "limit" })
			table.insert(out, { id = t.id .. ":R" .. i, trackId = t.id, s = s, lateral = t.playableHalfWidth, kind = "limit" })
			s += cfg.spacing
			i += 1
		end
		-- Piquets de bord de piste (couleur de difficulté), pas sur les itinéraires freeride non balisés.
		if not t.unmarked and t.pisteHalfWidth and cfg.edgeSpacing then
			local e = t.first + 6
			local j = 0
			while e < t.total - 6 do
				table.insert(out, { id = t.id .. ":eL" .. j, trackId = t.id, s = e, lateral = -t.pisteHalfWidth, kind = "edge", difficulty = t.difficulty })
				table.insert(out, { id = t.id .. ":eR" .. j, trackId = t.id, s = e, lateral = t.pisteHalfWidth, kind = "edge", difficulty = t.difficulty })
				e += cfg.edgeSpacing
				j += 1
			end
		end
	end
	return out
end

-- Vrai si (x, z) n'est pas dans l'ouverture d'un sentier `open` (Config/World.paths) : la bordure y est aplanie sur deux fois sa demi-largeur, un
-- piquet y flotterait et barrerait le passage.
function PoleKit.clearOfPaths(paths: { any }, x: number, z: number): boolean
	for _, path in ipairs(paths) do
		if path.open then
			for i = 2, #path.points do
				local a, b = path.points[i - 1], path.points[i]
				local dx, dz = b.x - a.x, b.z - a.z
				local u = math.clamp(((x - a.x) * dx + (z - a.z) * dz) / math.max(dx * dx + dz * dz, 1e-6), 0, 1)
				if (x - a.x - dx * u) ^ 2 + (z - a.z - dz * u) ^ 2 < (2 * path.halfWidth) ^ 2 then
					return false
				end
			end
		end
	end
	return true
end

-- Piquets vivants max pour un plafond de pièces.
function PoleKit.maxPoles(maxParts: number, partsPerPole: number): number
	return math.max(0, math.floor(maxParts / math.max(1, partsPerPole)))
end

-- Sélection : `cands` = { { id, dist } } ; garde (hystérésis 1,15 pour les existants) dans `radius`, les plus proches d'abord, au plus `max`.
function PoleKit.select(cands: { { id: string, dist: number } }, max: number, radius: number, current: { [string]: boolean }): { [string]: boolean }
	local list = {}
	for _, c in ipairs(cands) do
		if c.dist <= (if current[c.id] then radius * 1.15 else radius) then
			table.insert(list, c)
		end
	end
	table.sort(list, function(a, b)
		if a.dist ~= b.dist then
			return a.dist < b.dist
		end
		return a.id < b.id
	end)
	local out: { [string]: boolean } = {}
	for i = 1, math.min(math.floor(max), #list) do
		out[list[i].id] = true
	end
	return out
end

return PoleKit
