-- DescentCore : descente libre chronométrée côté serveur (logique pure, sans API Roblox).
-- Le service lui donne la position SERVEUR du personnage et l'horloge SERVEUR ; le client ne fournit rien.
-- Une descente valide franchit, dans l'ordre, le départ, tous les points de contrôle puis l'arrivée d'une piste
-- (sections `race` de Config/Tracks), sans téléportation, sans remontée, sans match ni zone NoGlide, dans un temps
-- plausible (au moins MinTimeFraction x temps de référence rapide, au plus MaxSeconds).
--
-- opts = { geo = Competitions/Geometry, tracks = { { id, race, difficulty, night? } }, cfg = Config/Descent, maxSpeed }

local Core = {}
Core.__index = Core

function Core.new(opts)
	local self = setmetatable({}, Core)
	self.geo = opts.geo
	self.tracks = opts.tracks
	self.cfg = opts.cfg
	self.maxSpeed = opts.maxSpeed
	self.state = {} -- [key] = { prev, prevT, active? }
	return self
end

function Core:forget(key)
	self.state[key] = nil
end

local function pathLength(geo, race): number
	local total, last = 0, race.start
	for _, cp in race.checkpoints do
		total += geo.dist(last, cp.pos)
		last = cp.pos
	end
	return total + geo.dist(last, race.finish.pos)
end

-- Échantillon : pos = { X, Y, Z } ou Vector3 ; t = secondes serveur ; allowed = false si le joueur est en remontée,
-- en match, en zone NoGlide ou ne glisse pas (la descente en cours est alors abandonnée).
-- Retour : événement { trackId, durationSec, distance } à l'arrivée d'une descente valide, sinon nil.
function Core:sample(key, pos, t: number, allowed: boolean)
	local geo = self.geo
	local st = self.state[key]
	if not st then
		st = {}
		self.state[key] = st
	end
	if not allowed or not geo.validVec(pos) or not geo.isFinite(t) then
		st.prev, st.prevT, st.active = nil, nil, nil
		return nil
	end
	local prev, prevT = st.prev, st.prevT
	st.prev, st.prevT = pos, t
	if prev == nil or prevT == nil or t <= prevT then
		return nil
	end
	-- déplacement invraisemblable (téléportation) : descente abandonnée
	if geo.horizontalDist(prev, pos) / (t - prevT) > self.maxSpeed * self.cfg.SpeedTolerance then
		st.active = nil
		return nil
	end
	local active = st.active
	if active then
		if t - active.startT > self.cfg.MaxSeconds then
			st.active = nil
			active = nil
		else
			local race = active.track.race
			local cp = race.checkpoints[active.nextCp]
			if cp then
				if geo.segmentSphereEntry(prev, pos, cp.pos, cp.radius) then
					active.nextCp += 1
				end
			elseif geo.segmentSphereEntry(prev, pos, race.finish.pos, race.finish.radius) then
				st.active = nil
				local duration = t - active.startT
				local minTime = race.parTime.fast * self.cfg.MinTimeFraction
				if duration >= minTime and duration >= self.cfg.MinSeconds then
					return { trackId = active.track.id, durationSec = duration, distance = pathLength(geo, race) }
				end
				return nil
			end
		end
	end
	-- (re)départ : franchir le point de départ d'une piste lance (ou relance) la descente
	for _, track in self.tracks do
		if geo.segmentSphereEntry(prev, pos, track.race.start, self.cfg.StartRadius) then
			st.active = { track = track, nextCp = 1, startT = t }
			break
		end
	end
	return nil
end

return Core
