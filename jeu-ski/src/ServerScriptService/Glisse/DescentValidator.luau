--!strict
-- DescentValidator : descente libre MESURÉE PAR LE SERVEUR, logique pure (tests/glisse_descente.luau).
-- Entrée : échantillons serveur des pieds { t, x, y, z } ; la piste est projetée par TrackKit (injecté).
-- Mesures : progression le long de l'axe (s), distance utile = s max atteint - s de départ, temps, vitesse moyenne.
-- Validité :
--   - le joueur reste dans la largeur jouable de la piste et près de sa surface (sauts tolérés jusqu'à
--     descent.maxHeightAboveTrack) ; hors piste plus de descent.offTrackSeconds -> fin de descente ;
--   - progression par échantillon bornée par la vitesse max de glisse (× tolérance) : un saut de position
--     (retour au départ, téléportation, triche) termine la descente AVANT ce saut, sans compter la progression illégale ;
--   - vitesse moyenne ≤ world.maxSpeed ; distance et durée minimales pour une récompense.
-- Sortie : résumé + requête prête pour Progression.reportActivity (activité « descent »).

local Descent = {}

local function finite(x: any): boolean
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

local function clamp(x: number, a: number, b: number): number
	if x < a then
		return a
	elseif x > b then
		return b
	end
	return x
end

-- Une descente ne commence pas sur l'aire d'arrivée : au-delà de la ligne, la projection sur l'axe reste collée à la fin de
-- piste, donc une « descente » y finirait à l'échantillon suivant avec 0 stud parcouru, et le joueur arrêté après sa vraie
-- descente recevrait en boucle l'avis « descente trop courte ». s0 : abscisse projetée du skieur (TrackKit.project).
function Descent.canStart(cfg: any, prep: any, s0: any): boolean
	return finite(s0) and s0 < prep.length - cfg.descent.finishZone
end

-- Une descente commence quand un skieur est sur une piste ; tracks = { { def, prep } }.
function Descent.newRun(cfg: any, TrackKit: any, track: any, prep: any, now: number, s0: number, runId: string): any
	return {
		cfg = cfg,
		TrackKit = TrackKit,
		track = track,
		prep = prep,
		startedAt = now,
		lastT = now,
		lastS = s0,
		startS = s0,
		maxS = s0,
		offSince = nil :: number?,
		ended = nil :: string?,
		lastValidT = now,
		movingTime = 0, -- durée comptée : seulement les intervalles où le skieur progresse (QA D3)
		maxSpeed = 0, -- vitesse max mesurée entre deux positions valides (studs/s, bornée à world.maxSpeed)
		lastValidPos = nil :: any,
		tricksLanded = 0, -- figures VALIDÉES par le serveur pendant la descente (FreestyleApi.trickLanded)
		trickScore = 0,
		runId = runId,
		suspicious = 0,
	}
end

-- Échantillon ; retour : nil (continue) ou raison de fin : "finished" | "off_track" | "jump" | "timeout".
function Descent.push(run: any, s: any): string?
	if run.ended then
		return run.ended
	end
	local dc = run.cfg.descent
	if not (finite(s.t) and finite(s.x) and finite(s.y) and finite(s.z)) or s.t <= run.lastT then
		return nil
	end
	local pr = run.TrackKit.project(run.prep, s.x, s.z)
	local inside = pr.dist <= run.track.bounds.playableHalfWidth
	if inside then
		local h = run.TrackKit.heightAt(run.prep, s.x, s.z)
		inside = s.y - h <= dc.maxHeightAboveTrack and s.y - h >= -dc.maxHeightAboveTrack
	end
	run.lastT = s.t
	-- saut de position le long de l'axe, mesuré seulement sur la piste (hors piste, la projection n'est pas fiable)
	-- et borné par le temps écoulé depuis la dernière position valide : fin AVANT le saut
	if inside then
		local maxStep = run.cfg.world.maxSpeed * (s.t - run.lastValidT) * dc.speedTolerance + dc.stepSlack
		if math.abs(pr.s - run.lastS) > maxStep then
			run.ended = "jump"
			if math.abs(pr.s - run.lastS) > maxStep * 3 then
				run.suspicious += 1
			end
			return run.ended
		end
	end
	if inside then
		run.offSince = nil
		local dt = s.t - run.lastValidT
		local lp = run.lastValidPos
		if lp and dt > 0 then
			local dx, dy, dz = s.x - lp.x, s.y - lp.y, s.z - lp.z
			local v = math.sqrt(dx * dx + dy * dy + dz * dz) / dt
			run.maxSpeed = math.max(run.maxSpeed, math.min(v, run.cfg.world.maxSpeed))
		end
		run.lastValidPos = { x = s.x, y = s.y, z = s.z }
		if pr.s - run.lastS >= dc.minProgressSpeed * dt then
			run.movingTime += dt
		end
		run.lastS = pr.s
		if pr.s > run.maxS then
			run.maxS = pr.s
		end
		run.lastValidT = s.t
		if pr.s >= run.prep.length then
			run.ended = "finished"
			return run.ended
		end
	else
		run.offSince = run.offSince or s.t
		if s.t - run.offSince > dc.offTrackSeconds then
			run.ended = "off_track"
			return run.ended
		end
	end
	if s.t - run.startedAt > dc.maxRunSeconds then
		run.ended = "timeout"
		return run.ended
	end
	return nil
end

-- Temps d'or d'une piste : race.parTime.fast, sinon medals.gold, sinon nil.
function Descent.goldSeconds(track: any): number?
	local race = track.race
	local fast = race and race.parTime and race.parTime.fast
	if finite(fast) and fast > 0 then
		return fast
	end
	local gold = track.medals and track.medals.gold
	if finite(gold) and gold > 0 then
		return gold
	end
	return nil
end

-- Durée minimale d'une descente récompensable, PAR PISTE (arbitrage final Économie 2026-12-16) :
-- Economy.minRunSecondsFor(or × part parcourue) = max(8, min(20, floor(0,6 × or × part))) ; Payout revalide avec le
-- même goldSeconds (= or × part, transmis dans summary.goldSeconds). descent.minRunSeconds est le plafond.
-- economyRule : Config/Economy.minRunSecondsFor si disponible (même formule en repli).
function Descent.minRunSeconds(cfg: any, track: any, fraction: number?, economyRule: ((number) -> number)?): number
	local dc = cfg.descent
	local full = Descent.goldSeconds(track)
	if full == nil then
		return dc.minRunSeconds
	end
	local gold = full * clamp(if finite(fraction) then fraction :: number else 1, 0, 1)
	local rule = economyRule or function(g: number): number
		return math.max(dc.minRunFloor, math.min(dc.minRunSeconds, math.floor(dc.minRunGoldFraction * g)))
	end
	return math.min(dc.minRunSeconds, rule(gold))
end

-- Figure validée par le serveur pendant la descente (FreestyleApi.trickLanded) : comptée pour le récapitulatif.
-- Points bornés par tricks.maxTrickScore ; aucun effet sur la récompense de descente.
function Descent.addTrick(run: any, points: any)
	if run.ended then
		return
	end
	local p = if finite(points) then clamp(math.floor(points), 0, run.cfg.tricks.maxTrickScore) else 0
	run.tricksLanded += 1
	run.trickScore += p
end

-- Arrivée à pied : la fin de certaines pistes est dans une zone piétonne (village) où la glisse s'arrête d'elle-même avant
-- la fin de l'axe. Le service appelle ceci quand la descente s'interrompt DANS la zone piétonne qui contient l'arrivée :
-- la descente est alors terminée (« finished ») et la distance utile va jusqu'à la fin de l'axe. Refusé (false) si la descente
-- est déjà finie, ou si le dernier point MESURÉ sur la piste est loin de la fin ou trop ancien : la position du personnage vient
-- du client, être dans le village ne prouve pas que la piste a été descendue.
function Descent.reachFinish(run: any, now: number): boolean
	local dc = run.cfg.descent
	if run.ended or run.prep.length - run.lastS > dc.footFinishZone or now - run.lastValidT > dc.footFinishSeconds then
		return false
	end
	run.ended = "finished"
	run.maxS = math.max(run.maxS, run.prep.length)
	return true
end

-- Suite d'une descente déjà comptée : même piste, et le joueur repart à peu près de l'endroit où il s'était arrêté, sans être
-- remonté d'au moins la moitié de la part minimale. Sinon une piste découpée en quatre arrêts compterait quatre fois pour les
-- missions. previous = { trackId, endS } (dernière descente valide du joueur) ou nil.
function Descent.isContinuation(run: any, previous: any): boolean
	if previous == nil or previous.trackId ~= run.track.id then
		return false
	end
	return run.startS > previous.endS - run.prep.length * run.cfg.descent.minFraction * 0.5
end

-- Résumé et requête Progression.reportActivity (nil si non récompensable). summary.countable = true quand la descente est VALIDE.
function Descent.finish(run: any, reason: string?, ctx: any): (any, any?)
	local dc = run.cfg.descent
	local length = math.max(1, run.prep.length)
	local distance = math.max(0, run.maxS - run.startS)
	local duration = math.max(0, run.movingTime) -- arrêts immobiles exclus de la durée payée
	local avgSpeed = if duration > 0 then distance / duration else 0
	local fraction = clamp(distance / length, 0, 1)
	local completed = (reason or run.ended) == "finished" and run.startS <= dc.startWindow
	local summary = {
		trackId = run.track.id,
		distance = distance,
		durationSec = duration,
		maxSpeed = math.floor(run.maxSpeed * 10 + 0.5) / 10,
		tricksLanded = run.tricksLanded,
		trickScore = run.trickScore,
		avgSpeed = avgSpeed,
		fraction = fraction,
		completed = completed,
		reason = reason or run.ended or "ended",
		suspicious = run.suspicious,
		valid = avgSpeed <= run.cfg.world.maxSpeed and run.suspicious == 0,
	}
	summary.minRunSeconds = Descent.minRunSeconds(run.cfg, run.track, fraction, ctx.economyRule)
	local fullGold = Descent.goldSeconds(run.track)
	summary.goldSeconds = if fullGold then fullGold * fraction else nil -- référence de Payout (or × part parcourue)
	if not summary.valid or fraction < dc.minFraction or duration < summary.minRunSeconds then
		return summary, nil
	end
	-- qualité : part de piste parcourue × régularité (temps moyen de la piste / temps réel, borné)
	local par = if finite(run.track.avgTimeSec) and run.track.avgTimeSec > 0 then run.track.avgTimeSec * fraction else duration
	local pace = clamp(par / math.max(duration, 1), dc.minPace, 1)
	local factor = clamp(fraction * pace, 0, 1)
	local req = {
		activity = "descent",
		difficulty = (ctx.trackDifficulty or {})[run.track.difficulty or ""] or 0,
		factor = factor,
		result = "finish",
		content = string.sub(tostring(run.track.id), 1, 64),
		durationSec = math.floor(duration),
		discipline = ctx.discipline,
		txId = string.sub(string.format("descent:%s:%d", run.runId, ctx.userId or 0), 1, 64),
	}
	summary.factor = factor
	summary.countable = true
	summary.discipline = ctx.discipline
	return summary, req
end

return Descent
