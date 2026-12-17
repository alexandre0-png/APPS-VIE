--!strict
-- PoleKit : piquets de limite jouable instanciés localement par rayon. Module PUR (testé sous Lune).
-- Plan = positions le long des pistes ouvertes ; sélection = les plus proches de la caméra sous un plafond de PIÈCES.
local PoleKit = {}

export type Item = { id: string, trackId: string, s: number, lateral: number }

-- Une paire de piquets (gauche/droite de la limite jouable) tous les `cfg.spacing` studs, comme l'ancien balisage serveur.
-- `samples` : pour chaque piste { id, first, total, playableHalfWidth }.
function PoleKit.plan(tracks: { { id: string, first: number, total: number, playableHalfWidth: number } }, cfg: any): { Item }
	local out: { Item } = {}
	for _, t in ipairs(tracks) do
		local s = t.first + 6
		local i = 0
		while s < t.total - 6 do
			table.insert(out, { id = t.id .. ":L" .. i, trackId = t.id, s = s, lateral = -t.playableHalfWidth })
			table.insert(out, { id = t.id .. ":R" .. i, trackId = t.id, s = s, lateral = t.playableHalfWidth })
			s += cfg.spacing
			i += 1
		end
	end
	return out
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
