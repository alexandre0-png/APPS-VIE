-- Recovery : détection serveur d'un joueur COINCÉ ou sorti de l'arène pendant une bataille (logique pure, sans Roblox).
-- Zone de jeu = disque autour du centre des points d'apparition (rayon = plus grand écart d'un spawn + Margin) et plancher
-- (le plus bas des spawns - FallDepth). Un joueur vivant hors zone pendant `Seconds` d'affilée est remis à un point d'apparition ;
-- un délai de grâce évite les rebonds (`Cooldown`). Aucune sanction : c'est un filet de sécurité, pas une règle de jeu.

local Recovery = {}
Recovery.__index = Recovery

-- arena = { spawns = { {X,Y,Z} }, teamSpawns? } -> { cx, cz, radius, minY } ou nil sans point d'apparition.
function Recovery.bounds(arena, cfg)
	local pts = {}
	for _, s in arena.spawns or {} do
		table.insert(pts, s)
	end
	for _, list in arena.teamSpawns or {} do
		for _, s in list do
			table.insert(pts, s)
		end
	end
	if #pts == 0 then
		return nil
	end
	local sx, sz, minY = 0, 0, math.huge
	for _, s in pts do
		sx += s.X
		sz += s.Z
		minY = math.min(minY, s.Y)
	end
	local cx, cz = sx / #pts, sz / #pts
	local far = 0
	for _, s in pts do
		far = math.max(far, math.sqrt((s.X - cx) ^ 2 + (s.Z - cz) ^ 2))
	end
	-- arène à rayon déclaré (zones de capture) : on prend le plus large des deux
	for _, z in arena.zones or {} do
		if z.pos then
			far = math.max(far, math.sqrt((z.pos.X - cx) ^ 2 + (z.pos.Z - cz) ^ 2) + (z.radius or 0))
		end
	end
	return { cx = cx, cz = cz, radius = far + cfg.Margin, minY = minY - cfg.FallDepth }
end

function Recovery.new(bounds, cfg)
	return setmetatable({ b = bounds, cfg = cfg, since = {}, last = {} }, Recovery)
end

-- pos = { X, Y, Z } serveur. Retour : true quand le joueur doit être remis à un point d'apparition.
function Recovery:step(key: string, pos, now: number): boolean
	local b = self.b
	if not b or not pos then
		self.since[key] = nil
		return false
	end
	local out = math.sqrt((pos.X - b.cx) ^ 2 + (pos.Z - b.cz) ^ 2) > b.radius or pos.Y < b.minY
	if not out then
		self.since[key] = nil
		return false
	end
	self.since[key] = self.since[key] or now
	if now - self.since[key] < self.cfg.Seconds then
		return false
	end
	if self.last[key] and now - self.last[key] < self.cfg.Cooldown then
		return false
	end
	self.since[key] = nil
	self.last[key] = now
	return true
end

function Recovery:forget(key: string)
	self.since[key] = nil
	self.last[key] = nil
end

return Recovery
