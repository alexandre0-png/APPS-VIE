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

-- Pistes à essayer, dans l'ordre, pour « Recommencer » (l'accès et l'existence du départ restent contrôlés par l'appelant) :
--   1. la descente en cours ; 2. la dernière descente, si le joueur est encore sur sa piste ou près de son arrivée ;
--   3. la piste sous le joueur (la plus proche de son axe si plusieurs se touchent).
-- ctx = { current: string?, last: string?, x, y, z (pieds), inVoid: boolean? } : mesures SERVEUR uniquement.
-- inVoid (chute sous le monde) : la hauteur n'est plus comparée, seule la position horizontale compte.
function GlisseZones.restartOrder(area: any, ctx: any): { string }
	local out: { string } = {}
	local function add(id: any)
		if type(id) == "string" and not table.find(out, id) then
			table.insert(out, id)
		end
	end
	add(ctx.current)
	local x, y, z = ctx.x, ctx.y, ctx.z
	if type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" or x ~= x or y ~= y or z ~= z then
		return out
	end
	local maxH = area.cfg.tracks.maxHeightAboveTrack
	local radius = area.cfg.net.restartArrivalRadius
	local under, underDist = nil, math.huge
	for _, prep in area.preps do
		local id = prep.track.id
		local dist = area.TrackKit.project(prep, x, z).dist
		local on = dist <= prep.track.bounds.playableHalfWidth and (ctx.inVoid == true or math.abs(y - area.TrackKit.heightAt(prep, x, z)) <= maxH)
		if id == ctx.last then
			local e = area.TrackKit.pointAt(prep, prep.length)
			if on or math.sqrt((x - e.x) ^ 2 + (y - e.y) ^ 2 + (z - e.z) ^ 2) <= radius then
				add(id)
			end
		end
		if on and dist < underDist then
			under, underDist = id, dist
		end
	end
	add(under)
	return out
end

return GlisseZones
