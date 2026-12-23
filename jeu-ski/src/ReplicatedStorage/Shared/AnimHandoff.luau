--!strict
-- AnimHandoff : passage de témoin PUR entre systèmes d'animation qui écrivent les Motor6D d'un même personnage
-- (à pied, glisse, scène, emote). Deux garanties :
--   1. un seul écrivain par image, par priorité fixe (cfg.priority : emote > scène > glisse > à pied) : un système moins
--      prioritaire est refusé tant que le plus prioritaire est actif (a écrit à l'image précédente ou à celle-ci) ; à priorité
--      égale, le premier écrivain de l'image garde la main ;
--   2. fondu : quand le système change, la dernière pose écrite est mémorisée et la pose du nouveau système part d'elle
--      (courbe douce, durée réglable par paire de systèmes) ; un fondu interrompu repart de la pose réellement affichée.
-- Une pose plus ancienne que `staleAfter` (le script Animate de Roblox a repris entre-temps) n'est pas un point de départ.
-- Poses : tampons AnimKit ({ q = 60 nombres, p = 3 nombres, has = 15 booléens, hasP }). Clés faibles : aucun nettoyage requis.
-- Adaptateur : StarterPlayerScripts/Anim/AnimBinding. Réglages : Config/GlisseLink.handoff. Tests : tests/anim_handoff.luau.
local Handoff = {}

function Handoff.new(cfg: any): any
	return { cfg = cfg, entries = setmetatable({}, { __mode = "k" }) :: any }
end

function Handoff.duration(cfg: any, from: string, to: string): number
	local p = cfg.pairs
	local d = p[from .. ">" .. to] or p["*>" .. to] or p[from .. ">*"] or cfg.default
	return math.max(0, d)
end

local function newBuf(): any
	local q = table.create(60, 0)
	for j = 0, 14 do
		q[j * 4 + 4] = 1
	end
	return { q = q, p = { 0, 0, 0 } }
end

-- Mémorise les articulations écrites par `pose` (les autres gardent leur dernière valeur connue).
local function remember(buf: any, pose: any)
	local q, bq = pose.q, buf.q
	for j = 1, 15 do
		if pose.has[j] then
			local o = (j - 1) * 4
			local m = q[o + 1] ^ 2 + q[o + 2] ^ 2 + q[o + 3] ^ 2 + q[o + 4] ^ 2
			if m > 1e-9 and m < math.huge then
				bq[o + 1], bq[o + 2], bq[o + 3], bq[o + 4] = q[o + 1], q[o + 2], q[o + 3], q[o + 4]
			end
		end
	end
	if pose.hasP ~= false then
		for i = 1, 3 do
			local v = pose.p[i]
			if v == v and v ~= math.huge and v ~= -math.huge then
				buf.p[i] = v
			end
		end
	end
end

-- pose <- mélange(from, pose, w) sur les articulations que la pose écrit ; plus court chemin, normalisé.
local function mix(from: any, pose: any, w: number)
	local q, fq = pose.q, from.q
	for j = 1, 15 do
		if pose.has[j] then
			local o = (j - 1) * 4
			local ax, ay, az, aw = fq[o + 1], fq[o + 2], fq[o + 3], fq[o + 4]
			local bx, by, bz, bw = q[o + 1], q[o + 2], q[o + 3], q[o + 4]
			if ax * bx + ay * by + az * bz + aw * bw < 0 then
				bx, by, bz, bw = -bx, -by, -bz, -bw
			end
			ax, ay, az, aw = ax + (bx - ax) * w, ay + (by - ay) * w, az + (bz - az) * w, aw + (bw - aw) * w
			local m = math.sqrt(ax * ax + ay * ay + az * az + aw * aw)
			if m > 1e-9 and m < math.huge then
				q[o + 1], q[o + 2], q[o + 3], q[o + 4] = ax / m, ay / m, az / m, aw / m
			end
		end
	end
	if pose.hasP ~= false then
		local p, fp = pose.p, from.p
		for i = 1, 3 do
			local v = fp[i] + (p[i] - fp[i]) * w
			if v == v and v ~= math.huge and v ~= -math.huge then
				p[i] = v -- départ invalide (NaN écrit par un autre système) : la translation du nouveau système est gardée
			end
		end
	end
end

-- Le système `system` veut écrire `pose` pour `key` pendant l'image `frame` (compteur d'images), à l'instant `now` (s).
-- Retourne false si un autre système a déjà écrit cette image (ne rien écrire) ; sinon true, `pose` étant fondue sur place.
function Handoff.write(h: any, key: any, system: string, frame: number, now: number, pose: any, dt: number): boolean
	local cfg = h.cfg
	local e = h.entries[key]
	if e == nil then
		e = { owner = system, frame = frame, t = now, last = newBuf(), from = newBuf(), fadeT = 0, fadeDur = 0 }
		remember(e.last, pose)
		h.entries[key] = e
		return true
	end
	local elapsed = now - e.t
	if e.owner ~= system then
		local prio = cfg.priority
		local mine, theirs = prio and prio[system] or 0, prio and prio[e.owner] or 0
		if mine == theirs then
			if e.frame == frame then
				return false -- même priorité : le premier écrivain de l'image garde la main
			end
		elseif mine < theirs and frame - e.frame <= 1 and not (elapsed > math.max(cfg.activeFor or 0.1, 2 * (if dt == dt and dt > 0 then dt else 0))) then
			if e.frame == frame then
				return false -- un système plus prioritaire a déjà écrit cette image
			end
			-- le plus prioritaire a écrit l'image précédente et n'a pas encore écrit celle-ci : écriture provisoire, collée à
			-- sa dernière pose (début du fondu), sans changer de propriétaire. S'il écrit ensuite, il la remplace ; s'il a
			-- cessé, la prise de main se fait à l'image suivante, sans image figée ni saut.
			local dur = Handoff.duration(cfg, e.owner, system)
			if dur > 0 then
				local x = math.clamp((if elapsed == elapsed and elapsed > 0 then elapsed else 0) / dur, 0, 1)
				mix(e.last, pose, x * x * (3 - 2 * x))
			end
			return true
		end
	end
	local stale = elapsed > cfg.staleAfter
	if e.owner ~= system then
		if stale then
			e.fadeDur = 0
		else
			-- départ = pose réellement écrite à la dernière image (fondu précédent compris)
			e.from, e.last = e.last, e.from
			for i = 1, 60 do
				e.last.q[i] = e.from.q[i]
			end
			e.last.p[1], e.last.p[2], e.last.p[3] = e.from.p[1], e.from.p[2], e.from.p[3]
			e.fadeT = 0
			e.fadeDur = Handoff.duration(cfg, e.owner, system)
		end
		e.owner = system
	elseif stale then
		e.fadeDur = 0
	end
	if e.fadeDur > 0 and e.fadeT < e.fadeDur then
		-- avance du temps réellement écoulé depuis la dernière écriture (dt : repli si l'horloge n'avance pas)
		local step = if elapsed == elapsed and elapsed > 0 then elapsed else dt
		e.fadeT += if step == step then math.clamp(step, 0, 0.1) else 0
		local x = math.clamp(e.fadeT / e.fadeDur, 0, 1)
		mix(e.from, pose, x * x * (3 - 2 * x))
	end
	remember(e.last, pose)
	e.frame = frame
	e.t = now
	return true
end

-- Système qui a écrit ce personnage en dernier, et part restante du fondu en cours (0 = terminé).
function Handoff.owner(h: any, key: any): (string?, number)
	local e = h.entries[key]
	if e == nil then
		return nil, 0
	end
	return e.owner, if e.fadeDur > 0 then math.clamp(1 - e.fadeT / e.fadeDur, 0, 1) else 0
end

function Handoff.forget(h: any, key: any)
	h.entries[key] = nil
end

return Handoff
