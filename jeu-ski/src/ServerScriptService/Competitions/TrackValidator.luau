-- TrackValidator : valide la section `race` d'une piste (Config/Tracks) et calcule les bornes physiques de temps.
-- Logique pure. `geo` = Competitions/Geometry (injecté). Format attendu de Config/Tracks.List[i].race :
--   { start = {X,Y,Z}, checkpoints = { { pos = {X,Y,Z}, radius = n? }, ... }, finish = { pos = {X,Y,Z}, radius = n? },
--     gates = { { a = {X,Z}, b = {X,Z}, y = n? }, ... }, laps = n?, parTime = { fast = s, slow = s }? }
-- Les modes autorisés se déduisent de Config/Competitions.Race.ModeRules (une piste sans portes ne propose pas de slalom).

local TrackValidator = {}

local function legBounds(race, cfg)
	-- Liste ordonnée des points à franchir : checkpoints puis arrivée (par tour).
	local pts = {}
	for _, cp in race.checkpoints or {} do
		table.insert(pts, { pos = cp.pos, radius = cp.radius or cfg.CheckpointRadius })
	end
	table.insert(pts, { pos = race.finish.pos, radius = race.finish.radius or cfg.FinishRadius })
	return pts
end

-- Temps physique minimal (secondes) entre deux franchissements successifs, borne basse (distance horizontale
-- moins les rayons, divisée par la vitesse horizontale maximale autorisée).
local function legsFrom(startPos, startR, pts, vmax, geo)
	local legs = {}
	local prevPos, prevR = startPos, startR
	for i, pt in pts do
		local d = geo.horizontalDist(prevPos, pt.pos) - prevR - pt.radius
		legs[i] = math.max(0, d) / vmax
		prevPos, prevR = pt.pos, pt.radius
	end
	return legs
end

-- Vitesse horizontale maximale retenue (glisse) : `glideMax` (GlisseConfig.world.maxSpeed) sinon repli de Config/Limits.
local function maxSpeed(cfg, limits, glideMax: number?): number
	return (glideMax or limits.GlideFallbackSpeed) * (limits.Tolerance or 1) * (cfg.SpeedSlack or 1)
end

-- Temps physique minimal (secondes) pour chaque franchissement du TOUR 1 : distance horizontale entre deux points
-- moins les rayons, divisée par la vitesse horizontale maximale autorisée (borne basse stricte).
function TrackValidator.legMinTimes(race, cfg, limits, geo, glideMax)
	return legsFrom(race.start, 0, legBounds(race, cfg), maxSpeed(cfg, limits, glideMax), geo)
end

-- Temps physique minimal d'une course complète (tours suivants : de la ligne d'arrivée au premier point).
function TrackValidator.minTime(race, cfg, limits, geo, glideMax): number
	local pts = legBounds(race, cfg)
	local vmax = maxSpeed(cfg, limits, glideMax)
	local total = 0
	for _, t in legsFrom(race.start, 0, pts, vmax, geo) do
		total += t
	end
	local laps = race.laps or 1
	if laps > 1 then
		local fin = pts[#pts]
		local loop = 0
		for _, t in legsFrom(fin.pos, fin.radius, pts, vmax, geo) do
			loop += t
		end
		total += loop * (laps - 1)
	end
	return total
end

-- Retour : ok, erreurs (liste de textes).
function TrackValidator.validate(track, mode: string, cfg, geo)
	local errors = {}
	local function err(msg)
		table.insert(errors, string.format("%s/%s : %s", tostring(track and track.id), mode, msg))
	end
	local rules = cfg.ModeRules[mode]
	if not rules then
		err("mode inconnu")
		return false, errors
	end
	local race = track and track.race
	if type(race) ~= "table" then
		err("section race absente")
		return false, errors
	end
	if not geo.validVec(race.start) then
		err("start invalide")
	end
	if type(race.finish) ~= "table" or not geo.validVec(race.finish.pos) then
		err("finish invalide")
	end
	local cps = race.checkpoints or {}
	for i, cp in cps do
		if type(cp) ~= "table" or not geo.validVec(cp.pos) then
			err("checkpoint " .. i .. " invalide")
		elseif cp.radius ~= nil and not (geo.isFinite(cp.radius) and cp.radius > 0) then
			err("checkpoint " .. i .. " rayon invalide")
		end
	end
	if (mode == "classic" or mode == "cross") and #cps < 1 then
		err("au moins un point de contrôle requis (anti-raccourci)")
	end
	local laps = race.laps or 1
	if not (geo.isFinite(laps) and laps >= 1 and laps == math.floor(laps)) then
		err("laps invalide")
	end
	if mode == "slalom" then
		local gates = race.gates
		if type(gates) ~= "table" or #gates < 3 then
			err("slalom : au moins 3 portes requises")
		else
			for i, g in gates do
				if type(g) ~= "table" or type(g.a) ~= "table" or type(g.b) ~= "table" or not (geo.isFinite(g.a.X) and geo.isFinite(g.a.Z) and geo.isFinite(g.b.X) and geo.isFinite(g.b.Z)) then
					err("porte " .. i .. " invalide")
				elseif g.a.X == g.b.X and g.a.Z == g.b.Z then
					err("porte " .. i .. " de largeur nulle")
				end
			end
		end
		if laps ~= 1 then
			err("slalom : un seul tour")
		end
	end
	return #errors == 0, errors
end

-- Modes jouables sur une piste.
function TrackValidator.modesFor(track, cfg, geo)
	local modes = {}
	for _, mode in cfg.Modes do
		if TrackValidator.validate(track, mode, cfg, geo) then
			table.insert(modes, mode)
		end
	end
	return modes
end

return TrackValidator
