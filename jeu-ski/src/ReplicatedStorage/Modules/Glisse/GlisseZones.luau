--!strict
-- GlisseZones : lit les zones de piste définies en données par la session Montagne (Config/Tracks, champ `zones`)
-- et en déduit un type de neige à une position (x, z). Pur : TrackKit et les définitions sont injectés (Lune).
-- Priorité appliquée par GlisseGround : attribut SnowType de la pièce > zone de piste > matériau.
-- Performance : chaque zone a une boîte englobante (monde) précalculée ; la projection exacte sur l'axe de la piste
-- (TrackKit.project, coûteuse) n'est faite que si (x, z) est dans une boîte.

local GlisseZones = {}

-- Type de neige d'une zone selon GlisseConfig.trackZones (règles triées par seuil décroissant), ou nil.
function GlisseZones.snowForZone(cfg: any, zone: any): string?
	local rules = cfg.trackZones[zone.kind]
	if not rules then
		return nil
	end
	local intensity = if type(zone.intensity) == "number" and zone.intensity == zone.intensity then zone.intensity else 0
	for _, rule in rules do
		if intensity >= rule.minIntensity then
			return rule.snow
		end
	end
	return nil
end

-- tracks : liste de définitions de pistes (Config/Tracks). Seules les pistes ayant des zones reconnues sont gardées.
function GlisseZones.new(cfg: any, TrackKit: any, tracks: { any }): any
	local entries = {}
	for _, def in tracks do
		local zones = {}
		for _, z in def.zones or {} do
			local snow = GlisseZones.snowForZone(cfg, z)
			if snow then
				table.insert(zones, { zone = z, snow = snow })
			end
		end
		if #zones > 0 then
			local ok, prep = pcall(TrackKit.prepare, def)
			if ok and prep then
				for _, e in zones do
					-- boîte englobante : échantillons de la zone en (s, latéral), marge de sécurité
					local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
					local z = e.zone
					local steps = 8
					for i = 0, steps do
						local s = z.s0 + (z.s1 - z.s0) * i / steps
						for _, lat in { z.lat0, (z.lat0 + z.lat1) / 2, z.lat1 } do
							local p = TrackKit.worldPoint(prep, s, lat)
							minX, maxX = math.min(minX, p.x), math.max(maxX, p.x)
							minZ, maxZ = math.min(minZ, p.z), math.max(maxZ, p.z)
						end
					end
					local m = cfg.trackZoneMargin
					e.box = { minX - m, maxX + m, minZ - m, maxZ + m }
				end
				table.insert(entries, { def = def, prep = prep, zones = zones })
			end
		end
	end
	return { cfg = cfg, TrackKit = TrackKit, entries = entries }
end

-- Type de neige imposé par une zone de piste en (x, z), ou nil.
function GlisseZones.snowAt(zs: any, x: number, z: number): string?
	if x ~= x or z ~= z then
		return nil
	end
	for _, entry in zs.entries do
		local projected = nil
		for _, e in entry.zones do
			local b = e.box
			if x >= b[1] and x <= b[2] and z >= b[3] and z <= b[4] then
				projected = projected or zs.TrackKit.project(entry.prep, x, z)
				local zone = e.zone
				local s, lat = projected.s, projected.lateral
				if s >= zone.s0 and s <= zone.s1 and lat >= zone.lat0 and lat <= zone.lat1 then
					return e.snow
				end
			end
		end
	end
	return nil
end

-- Zone de glisse autorisée pour un retour au départ : sur une piste (largeur jouable) et près de sa surface
-- (pas sur une remontée qui la survole). tracks : définitions Config/Tracks.
function GlisseZones.newTrackArea(cfg: any, TrackKit: any, tracks: { any }): any
	local preps = {}
	for _, def in tracks do
		local ok, prep = pcall(TrackKit.prepare, def)
		if ok and prep then
			table.insert(preps, prep)
		end
	end
	return { cfg = cfg, TrackKit = TrackKit, preps = preps }
end

-- pos : {X, Y, Z} (pieds). Vrai si sur une piste et à moins de cfg.tracks.maxHeightAboveTrack de la neige.
function GlisseZones.onTrack(area: any, x: number, y: number, z: number): boolean
	if x ~= x or y ~= y or z ~= z then
		return false
	end
	local maxH = area.cfg.tracks.maxHeightAboveTrack
	for _, prep in area.preps do
		if area.TrackKit.isInside(prep, x, z) then
			local h = area.TrackKit.heightAt(prep, x, z)
			if y - h <= maxH and y - h >= -maxH then
				return true
			end
		end
	end
	return false
end

return GlisseZones
