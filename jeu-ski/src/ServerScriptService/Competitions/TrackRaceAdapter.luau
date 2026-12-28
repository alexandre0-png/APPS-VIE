-- TrackRaceAdapter : dérive la section `race` (voir TrackValidator) depuis une piste de Config/Tracks (données Montagne),
-- sans dupliquer ses mesures. Logique pure ; TrackKit est injecté (Shared/TrackKit).
-- Utilise : track.start/finish (halfWidth), track.checkpoints ({ s, halfWidth }), track.medals ({ gold, bronze }),
-- et, facultatif, track.gates = { { s, halfWidth, offset? } } pour le slalom (absent : slalom indisponible sur la piste).
-- Les abscisses s sont celles de TrackKit (s = 0 à la ligne de départ, `prep.length` à l'arrivée).

local Adapter = {}

local function world(p)
	return { X = p.x, Y = p.y, Z = p.z }
end

-- Retour : section race ou nil, erreur.
function Adapter.toRace(track, trackKit, cfg)
	if type(track) ~= "table" or type(track.trace) ~= "table" then
		return nil, "piste sans trace"
	end
	local okPrep, prep = pcall(trackKit.prepare, track)
	if not okPrep then
		return nil, "trace invalide"
	end
	local race = {
		start = world(trackKit.pointAt(prep, 0)),
		checkpoints = {},
		finish = {
			pos = world(trackKit.pointAt(prep, prep.length)),
			radius = (track.finish and track.finish.halfWidth) or cfg.FinishRadius,
		},
		gates = {},
		laps = 1,
	}
	local last = -math.huge
	for _, cp in track.checkpoints or {} do
		if type(cp.s) ~= "number" or cp.s <= last or cp.s >= prep.length then
			return nil, "points de contrôle hors ordre"
		end
		last = cp.s
		table.insert(race.checkpoints, { pos = world(trackKit.pointAt(prep, cp.s)), radius = cp.halfWidth or cfg.CheckpointRadius })
	end
	for _, g in track.gates or {} do
		local c = trackKit.pointAt(prep, g.s)
		local hw = g.halfWidth or 8
		local off = g.offset or 0 -- décalage latéral du centre (Montagne : slalom en chicane)
		local a = trackKit.worldPoint(prep, g.s, off - hw)
		local b = trackKit.worldPoint(prep, g.s, off + hw)
		table.insert(race.gates, { a = { X = a.x, Z = a.z }, b = { X = b.x, Z = b.z }, y = c.y })
	end
	if track.medals and track.medals.gold and track.medals.bronze then
		race.parTime = { fast = track.medals.gold, slow = track.medals.bronze }
	end
	return race
end

-- Piste prête pour RaceCore : { id, difficulty, race }.
function Adapter.prepare(track, trackKit, cfg)
	local race, err = Adapter.toRace(track, trackKit, cfg)
	if not race then
		return nil, err
	end
	return { id = track.id, difficulty = track.difficulty, devOnly = track.devOnly, night = track.night == true, minRunSeconds = track.minRunSeconds, medals = track.medals, race = race }
end

return Adapter
