-- Shared/UI/MapModel : données de la carte plein écran (pistes, difficultés, remontées, points d'intérêt, zones découvertes). Pur.
-- Aucune minimap : cet objet alimente uniquement l'écran Carte du menu.

local MapModel = {}

local function validPoint(p: any): boolean
	return type(p) == "table" and type(p[1]) == "number" and type(p[2]) == "number" and p[1] >= 0 and p[1] <= 1 and p[2] >= 0 and p[2] <= 1
end

-- Retourne la liste des erreurs de cohérence entre pistes, tracés et listes (vide = OK).
function MapModel.validate(tracks, layout, uiCfg): { string }
	local errors = {}
	local trackIds = {}
	for _, t in tracks.List do
		trackIds[t.id] = true
		if not uiCfg.Difficulty[t.difficulty] then
			table.insert(errors, "difficulté inconnue : " .. t.id)
		end
	end
	for id, path in layout.TrackPaths do
		if not trackIds[id] then
			table.insert(errors, "tracé sans piste : " .. id)
		end
		if type(path) ~= "table" or #path < 2 then
			table.insert(errors, "tracé trop court : " .. id)
		else
			for _, p in path do
				if not validPoint(p) then
					table.insert(errors, "point hors 0..1 : " .. id)
					break
				end
			end
		end
	end
	local liftTypes, poiTypes = {}, {}
	for _, t in uiCfg.LiftTypes do
		liftTypes[t] = true
	end
	for _, t in uiCfg.PoiTypes do
		poiTypes[t] = true
	end
	for _, l in layout.Lifts do
		if not liftTypes[l.type] or not validPoint(l.from) or not validPoint(l.to) then
			table.insert(errors, "remontée invalide : " .. tostring(l.id))
		end
	end
	for _, p in layout.Pois do
		if not poiTypes[p.type] or not validPoint(p.pos) then
			table.insert(errors, "point d'intérêt invalide : " .. tostring(p.id))
		end
	end
	for _, z in layout.Zones do
		local r = z.rect
		if type(r) ~= "table" or not (r.x and r.y and r.w and r.h) or r.x < 0 or r.y < 0 or r.x + r.w > 1 or r.y + r.h > 1 then
			table.insert(errors, "zone invalide : " .. tostring(z.id))
		end
	end
	return errors
end

-- Construit les entités affichables. discovered : { [zoneId] = true }.
-- Une piste sans tracé est listée mais non dessinée (drawable = false).
function MapModel.build(tracks, layout, uiCfg, discovered)
	discovered = discovered or {}
	local runs = {}
	for _, t in tracks.List do
		local path = layout.TrackPaths[t.id]
		table.insert(runs, {
			kind = "track",
			id = t.id,
			nameKey = t.nameKey,
			difficulty = t.difficulty,
			glyph = uiCfg.Difficulty[t.difficulty] and uiCfg.Difficulty[t.difficulty].glyph or "",
			path = path,
			drawable = path ~= nil and #path >= 2,
		})
	end
	local lifts = {}
	for _, l in layout.Lifts do
		table.insert(lifts, { kind = "lift", id = l.id, nameKey = l.nameKey, liftType = l.type, from = l.from, to = l.to })
	end
	local pois = {}
	for _, p in layout.Pois do
		table.insert(pois, { kind = "poi", id = p.id, nameKey = p.nameKey, poiType = p.type, pos = p.pos })
	end
	local zones, found = {}, 0
	for _, z in layout.Zones do
		local isFound = discovered[z.id] == true
		if isFound then
			found += 1
		end
		table.insert(zones, { kind = "zone", id = z.id, nameKey = z.nameKey, rect = z.rect, discovered = isFound })
	end
	return { runs = runs, lifts = lifts, pois = pois, zones = zones, discoveredCount = found, zoneCount = #zones }
end

-- Filtre de pistes par difficulté (set { [difficulty] = true } ; nil ou vide = toutes).
function MapModel.filterRuns(model, difficultySet)
	if not difficultySet or next(difficultySet) == nil then
		return model.runs
	end
	local out = {}
	for _, r in model.runs do
		if difficultySet[r.difficulty] then
			table.insert(out, r)
		end
	end
	return out
end

-- Les lieux dans une zone non découverte restent masqués (pas de spoiler) ; les lieux hors zone sont toujours visibles.
local function inRect(pos, rect): boolean
	return pos[1] >= rect.x and pos[1] <= rect.x + rect.w and pos[2] >= rect.y and pos[2] <= rect.y + rect.h
end

function MapModel.visiblePois(model)
	local out = {}
	for _, p in model.pois do
		local hidden = false
		for _, z in model.zones do
			if not z.discovered and inRect(p.pos, z.rect) then
				hidden = true
				break
			end
		end
		if not hidden then
			table.insert(out, p)
		end
	end
	return out
end

local function distToSegment(px, py, a, b): number
	local dx, dy = b[1] - a[1], b[2] - a[2]
	local len2 = dx * dx + dy * dy
	local t = if len2 == 0 then 0 else math.clamp(((px - a[1]) * dx + (py - a[2]) * dy) / len2, 0, 1)
	local cx, cy = a[1] + t * dx, a[2] + t * dy
	return math.sqrt((px - cx) ^ 2 + (py - cy) ^ 2)
end

-- Entité la plus proche du point touché (px, py) d'une carte de w × h pixels, dans le rayon `radiusPx`. En PIXELS : la zone utile d'un point ou d'un tracé est la même dans toutes les directions et sur tous les écrans
-- (radiusPx = 20 : 40 px de large). Un lieu l'emporte sur le tracé qui passe près de lui.
function MapModel.hitTest(model, px: number, py: number, w: number, h: number, radiusPx: number)
	local best, bestDist = nil, math.huge
	local function consider(entity, d: number, weight: number)
		if d <= radiusPx and d * weight < bestDist then
			best, bestDist = entity, d * weight
		end
	end
	local function line(a, b): number
		return distToSegment(px, py, { a[1] * w, a[2] * h }, { b[1] * w, b[2] * h })
	end
	for _, r in model.runs do
		if r.drawable then
			for i = 1, #r.path - 1 do
				consider(r, line(r.path[i], r.path[i + 1]), 1)
			end
		end
	end
	for _, l in model.lifts do
		consider(l, line(l.from, l.to), 1)
	end
	for _, p in MapModel.visiblePois(model) do
		consider(p, math.sqrt((px - p.pos[1] * w) ^ 2 + (py - p.pos[2] * h) ^ 2), 0.5)
	end
	return best
end

-- Marque une zone découverte (le serveur est l'autorité ; ceci met à jour la vue locale). Retourne vrai si nouveau.
function MapModel.markDiscovered(discovered, zoneId: string): boolean
	if discovered[zoneId] then
		return false
	end
	discovered[zoneId] = true
	return true
end

return MapModel
