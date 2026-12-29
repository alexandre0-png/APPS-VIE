-- ZoneControl : zones à capturer (forts) ou à tenir (colline du roi de la montagne). Logique pure.
-- « Faction » = identifiant d'équipe (nombre) ou clé de joueur (chaîne) selon le mode. Une zone :
--   { id, pos = {X,Y,Z}, radius?, heightTolerance?, captureSeconds? (0 = contrôle instantané sans mémoire),
--     points? (multiplicateur de points/s), initialOwner? }
-- captureSeconds > 0 : jauge de capture (fort). Un seul camp présent la remplit ; un camp adverse la vide d'abord ;
-- plusieurs camps présents = zone contestée (jauge figée) ; personne = retombée lente.
-- captureSeconds = 0 : le contrôle appartient au seul camp présent ; contestée ou vide = personne ne marque.

local Zones = {}
Zones.__index = Zones

-- teams : nombre d'équipes du mode. En individuel (0), aucun propriétaire de départ : les deux forts de l'arène marquaient sinon des points pour
-- deux camps qui n'existent pas, et finissaient le « roi de la montagne » à 200 s sans vainqueur.
function Zones.new(zoneDefs, cfg, teams: number?)
	local self = setmetatable({ cfg = cfg, zones = {}, order = {} }, Zones)
	for i, d in zoneDefs do
		local z = {
			id = d.id or ("zone" .. i),
			pos = d.pos,
			radius = d.radius or cfg.DefaultRadius,
			heightTolerance = d.heightTolerance or cfg.DefaultHeightTolerance,
			captureSeconds = if d.captureSeconds ~= nil then d.captureSeconds else cfg.DefaultCaptureSeconds,
			points = d.points or 1,
			owner = if teams == 0 then nil else d.initialOwner,
			initialOwner = if teams == 0 then nil else d.initialOwner,
			progress = 0,
			capturer = nil,
		}
		self.zones[z.id] = z
		table.insert(self.order, z)
	end
	return self
end

function Zones:reset()
	for _, z in self.order do
		z.owner = z.initialOwner
		z.progress = 0
		z.capturer = nil
	end
end

function Zones:contains(zone, pos): boolean
	local dx, dz = pos.X - zone.pos.X, pos.Z - zone.pos.Z
	if dx * dx + dz * dz > zone.radius * zone.radius then
		return false
	end
	return math.abs(pos.Y - zone.pos.Y) <= zone.heightTolerance
end

-- entrants : liste { faction, pos }. Retour : occupants[zoneId] = { [faction] = nombre }.
function Zones:occupants(entrants)
	local out = {}
	for _, z in self.order do
		local counts
		for _, e in entrants do
			if self:contains(z, e.pos) then
				counts = counts or {}
				counts[e.faction] = (counts[e.faction] or 0) + 1
			end
		end
		out[z.id] = counts
	end
	return out
end

local function distinct(counts)
	local list = {}
	if counts then
		for f in counts do
			table.insert(list, f)
		end
	end
	return list
end

-- Avance de dt secondes. Retour : événements { type = "captured"|"lost"|"neutral", zone, faction? }, points accumulés
-- { [faction] = points } (points/s × dt pour chaque zone tenue).
function Zones:tick(dt: number, occupants)
	local events, accrued = {}, {}
	for _, z in self.order do
		local counts = occupants[z.id]
		local present = distinct(counts)
		if z.captureSeconds <= 0 then
			local newOwner = if #present == 1 then present[1] else nil
			if newOwner ~= z.owner then
				table.insert(events, { type = if newOwner then "captured" else "neutral", zone = z.id, faction = newOwner })
				z.owner = newOwner
			end
		else
			local rate = dt / z.captureSeconds
			if #present == 1 then
				local f = present[1]
				local n = math.min(counts[f], self.cfg.MaxCapturers)
				if z.owner == f then
					if z.capturer ~= nil then -- défense : vide la jauge de l'attaquant
						z.progress -= rate * n
						if z.progress <= 0 then
							z.progress, z.capturer = 0, nil
						end
					end
				else
					if z.capturer ~= f then
						if z.capturer ~= nil and z.progress > 0 then
							z.progress -= rate * n -- vide d'abord la jauge de l'ancien attaquant
							if z.progress <= 0 then
								z.progress, z.capturer = 0, f
							end
						else
							z.capturer, z.progress = f, 0
						end
					end
					if z.capturer == f then
						z.progress += rate * n
						if z.progress >= 1 then
							local previous = z.owner
							z.owner, z.progress, z.capturer = f, 0, nil
							if previous ~= nil then
								table.insert(events, { type = "lost", zone = z.id, faction = previous })
							end
							table.insert(events, { type = "captured", zone = z.id, faction = f })
						end
					end
				end
			elseif #present == 0 and z.capturer ~= nil then
				z.progress -= rate * self.cfg.DecayFactor
				if z.progress <= 0 then
					z.progress, z.capturer = 0, nil
				end
			end
		end
		if z.owner ~= nil then
			accrued[z.owner] = (accrued[z.owner] or 0) + z.points * dt
		end
	end
	return events, accrued
end

function Zones:snapshot()
	local out = {}
	for _, z in self.order do
		table.insert(out, { id = z.id, owner = z.owner, capturer = z.capturer, progress = z.progress })
	end
	return out
end

return Zones
