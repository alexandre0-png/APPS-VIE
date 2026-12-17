-- ExplorationCore : découverte de points d'intérêt (logique pure). Le service donne la position SERVEUR et l'horloge serveur.
-- Une découverte exige d'ENTRER dans le rayon d'un point jamais visité depuis l'extérieur par un déplacement plausible
-- (vitesse 3D <= maxSpeed x tolérance), puis de rester dans le rayon pour `confirmSamples` échantillons consécutifs.
-- Une téléportation (segment invraisemblable) ou un point atteint sans entrée vérifiée ne rapporte rien.
-- La récompense est unique par point (Progression.reportActivity, oneTimePerContent), la liste des visités est persistée.
local Core = {}
Core.__index = Core

-- cfg = { geo, maxSpeed, speedTolerance, confirmSamples, defaultRadius }
function Core.new(cfg)
	return setmetatable({ cfg = cfg, state = {} }, Core)
end

function Core:forget(key)
	self.state[key] = nil
end

local function inside(geo, pois, defaultRadius, pos, visited, excludeId)
	for _, poi in pois do
		if not visited[poi.id] and poi.id ~= excludeId and geo.dist(pos, poi.pos) <= (poi.radius or defaultRadius) then
			return poi
		end
	end
	return nil
end

-- Retourne le point découvert à cet échantillon, ou nil.
function Core:sample(key, pos, t: number, pois, visited)
	local cfg = self.cfg
	local geo = cfg.geo
	local st = self.state[key]
	if not st then
		st = {}
		self.state[key] = st
	end
	if not geo.validVec(pos) or not geo.isFinite(t) then
		st.prev, st.prevT, st.candidate, st.count = nil, nil, nil, 0
		return nil
	end
	local prev, prevT = st.prev, st.prevT
	st.prev, st.prevT = pos, t
	if prev == nil or prevT == nil or t <= prevT then
		st.candidate, st.count = nil, 0
		return nil
	end
	local plausible = geo.dist(prev, pos) / (t - prevT) <= cfg.maxSpeed * cfg.speedTolerance
	local here = inside(geo, pois, cfg.defaultRadius, pos, visited, nil)
	if not here then
		st.candidate, st.count = nil, 0
		return nil
	end
	if st.candidate == here.id then
		if not plausible then
			st.candidate, st.count = nil, 0
			return nil
		end
		st.count += 1
		if st.count >= cfg.confirmSamples then
			st.candidate, st.count = nil, 0
			return here
		end
		return nil
	end
	-- entrée dans le rayon : le point précédent doit être à l'extérieur et le déplacement plausible
	local wasInside = inside(geo, pois, cfg.defaultRadius, prev, visited, nil)
	if plausible and not (wasInside and wasInside.id == here.id) then
		st.candidate, st.count = here.id, 1
		if cfg.confirmSamples <= 1 then
			st.candidate, st.count = nil, 0
			return here
		end
	else
		st.candidate, st.count = nil, 0
	end
	return nil
end

-- Carnet de découvertes (lecture seule) : un enregistrement par point, découvert ou non, avec la récompense annoncée.
-- visited = { [id] = true } ; reward(value) -> pièces de base annoncées (fonction de Config/Rewards, valeurs serveur).
-- Les positions ne sont JAMAIS envoyées pour un point non découvert (pas de carte au trésor).
function Core.book(pois, visited, reward)
	local entries, found = {}, 0
	for _, poi in pois do
		local discovered = visited[poi.id] == true
		if discovered then
			found += 1
		end
		table.insert(entries, {
			id = poi.id,
			-- Nom et secteur masqués tant que le point n'est pas découvert (lisibles sur le réseau sinon).
			nameKey = if discovered then poi.nameKey else nil,
			sector = if discovered then poi.sector else nil,
			category = poi.category or "spot",
			discovered = discovered,
			reward = reward(poi.value or 0.5),
		})
	end
	return { entries = entries, found = found, total = #pois }
end

return Core
