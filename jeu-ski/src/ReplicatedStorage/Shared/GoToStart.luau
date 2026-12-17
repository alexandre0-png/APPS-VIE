--!strict
-- GoToStart : règles PURES de « Aller au départ » (testées sous Lune) : cible de placement, zone autorisée, refus motivés.
-- Le client n'envoie que l'identifiant de piste ; tout le reste est décidé par le serveur à partir de ces règles et des données.
local GoToStart = {}

local function hdist(ax: number, az: number, bx: number, bz: number): number
	return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
end

-- Cible au départ d'une piste : pieds (x, y, z) et direction horizontale unitaire de la descente (lx, lz) ; pur (aucun Vector3) (TrackKit passé en paramètre).
-- `seed` : entier (UserId) → décalage latéral déterministe dans ± cfg.jitter.
function GoToStart.target(TrackKit: any, prep: any, cfg: any, seed: number): { x: number, y: number, z: number, lx: number, lz: number }
	local s = -cfg.spawnBack
	local h = ((seed * 2654435761) % 4294967296) / 4294967296
	local lateral = (h * 2 - 1) * cfg.jitter
	local w = TrackKit.worldPoint(prep, s, lateral)
	local p = TrackKit.pointAt(prep, 0)
	local y = TrackKit.heightAt(prep, w.x, w.z)
	local len = math.sqrt(p.tx * p.tx + p.tz * p.tz)
	if len < 1e-6 then
		return { x = w.x, y = y, z = w.z, lx = 0, lz = -1 }
	end
	return { x = w.x, y = y, z = w.z, lx = p.tx / len, lz = p.tz / len }
end

-- Plateau (Config/World.plains) contenant le départ de la piste (marge cfg.plateauMargin, altitude ± cfg.plateauYTolerance), ou nil.
function GoToStart.startPlateau(plains: { any }, startPos: { x: number, y: number, z: number }, cfg: any): any?
	for _, pl in ipairs(plains) do
		if math.abs(startPos.x - pl.cx) <= pl.halfX + cfg.plateauMargin and math.abs(startPos.z - pl.cz) <= pl.halfZ + cfg.plateauMargin and math.abs(startPos.y - pl.y) <= cfg.plateauYTolerance then
			return pl
		end
	end
	return nil
end

-- La remontée (ouverte) dessert-elle ce départ ? Même plateau d'altitude et à portée de marche de l'arrivée.
function GoToStart.liftServes(lift: any, startPos: { x: number, y: number, z: number }, cfg: any): boolean
	return lift.enabled == true and math.abs(lift.top.y - startPos.y) <= cfg.serveMaxDrop and hdist(lift.top.x, lift.top.z, startPos.x, startPos.z) <= cfg.serveMaxDistance
end

-- Le joueur (pieds en `pos`) est-il dans la zone autorisée pour aller à ce départ ?
-- Oui : à ≤ cfg.radius (3D) de l'arrivée d'une remontée ouverte qui dessert le départ, OU sur le plateau de départ de la piste.
function GoToStart.inArea(lifts: { any }, plains: { any }, startPos: { x: number, y: number, z: number }, pos: { x: number, y: number, z: number }, cfg: any): boolean
	for _, lift in ipairs(lifts) do
		if GoToStart.liftServes(lift, startPos, cfg) then
			local d = math.sqrt((lift.top.x - pos.x) ^ 2 + (lift.top.y - pos.y) ^ 2 + (lift.top.z - pos.z) ^ 2)
			if d <= cfg.radius then
				return true
			end
		end
	end
	local pl = GoToStart.startPlateau(plains, startPos, cfg)
	if pl and math.abs(pos.x - pl.cx) <= pl.halfX and math.abs(pos.z - pl.cz) <= pl.halfZ and math.abs(pos.y - pl.y) <= cfg.plateauYTolerance then
		return true
	end
	return false
end

-- Décision. `c` = {
--   trackOpen: boolean (piste existante, ouverte, hors développement), licence: boolean (Progression.canEnterTrack.ok),
--   alive, seated, onLift, inMatch, inCompetition, raceLocked, falling (GlisseState = chute) : booléens,
--   inArea: boolean, now: number, lastRequest: number? }
-- Retour : true, nil | false, raison parmi "closed" | "licence" | "busy" | "area" | "cooldown".
function GoToStart.decide(c: any, cfg: any): (boolean, string?)
	if not c.trackOpen then
		return false, "closed"
	end
	if c.lastRequest ~= nil and c.now - c.lastRequest < cfg.cooldownSeconds then
		return false, "cooldown"
	end
	if not c.alive or c.seated or c.onLift or c.inMatch or c.inCompetition or c.raceLocked or c.falling then
		return false, "busy"
	end
	if not c.licence then
		return false, "licence"
	end
	if not c.inArea then
		return false, "area"
	end
	return true, nil
end

return GoToStart
