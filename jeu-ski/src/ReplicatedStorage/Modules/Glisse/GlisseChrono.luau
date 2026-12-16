--!strict
-- GlisseChrono : chronomètre LOCAL d'essai (aucune valeur envoyée au serveur, aucun record sauvegardé :
-- les résultats officiels relèvent du service Compétitions, côté serveur).
-- Portes définies par un centre, une normale (sens de passage) et des demi-dimensions ; détection par
-- changement de côté du plan entre deux positions successives.

local Chrono = {}

local function finite(x: number): boolean
	return x == x and x ~= math.huge and x ~= -math.huge
end

-- gate = { center = Vec, normal = Vec (unitaire, sens de passage), right = Vec (unitaire), halfWidth, halfHeight }
function Chrono.crossed(gate: any, a: any, b: any): boolean
	local da = (a - gate.center):Dot(gate.normal)
	local db = (b - gate.center):Dot(gate.normal)
	if not (finite(da) and finite(db)) then
		return false
	end
	if not (da < 0 and db >= 0) then
		return false -- seulement dans le sens de la normale
	end
	local t = da / (da - db)
	local p = a + (b - a) * t
	local rel = p - gate.center
	local up = gate.normal:Cross(gate.right)
	return math.abs(rel:Dot(gate.right)) <= gate.halfWidth and math.abs(rel:Dot(up)) <= gate.halfHeight
end

-- Type interne ("start" | "split" | "finish") d'une porte Montagne (valeur de l'attribut Kind) ou nil.
function Chrono.kindFromTrackGate(cfg: any, kindAttrValue: any): string?
	for internal, value in cfg.tracks.gateKinds do
		if kindAttrValue == value then
			return internal
		end
	end
	return nil
end

-- Type interne d'une porte de la piste d'essai (nom de la pièce) ou nil.
function Chrono.kindFromDevName(cfg: any, name: string): string?
	for internal, value in cfg.tracks.devGateNames do
		if name == value then
			return internal
		end
	end
	return nil
end

-- Porte à partir d'une pièce (ou d'une table de même forme : Position, CFrame.LookVector/RightVector, Size).
function Chrono.gateFromPart(kind: string, position: any, look: any, right: any, size: any): any
	return {
		kind = kind,
		center = position,
		normal = look,
		right = right,
		halfWidth = size.X / 2,
		halfHeight = size.Y / 2,
	}
end

function Chrono.new(cfg: any): any
	return {
		cfg = cfg,
		state = "idle", -- idle | running | finished
		startTime = 0,
		elapsed = 0,
		last = nil :: number?,
		best = nil :: number?,
		splits = {} :: { number },
	}
end

function Chrono.start(c: any, now: number)
	c.state = "running"
	c.startTime = now
	c.elapsed = 0
	c.splits = {}
end

function Chrono.split(c: any, now: number)
	if c.state == "running" then
		table.insert(c.splits, now - c.startTime)
	end
end

-- Retourne le temps final, ou nil si ignoré (pas lancé, trop court).
function Chrono.finish(c: any, now: number): number?
	if c.state ~= "running" or not finite(now) then
		return nil
	end
	local t = now - c.startTime
	if t < c.cfg.chrono.minRunTime then
		return nil
	end
	c.state = "finished"
	c.elapsed = t
	c.last = t
	if c.best == nil or t < c.best then
		c.best = t
	end
	return t
end

function Chrono.cancel(c: any)
	c.state = "idle"
	c.elapsed = 0
end

function Chrono.update(c: any, now: number): number
	if c.state == "running" then
		c.elapsed = now - c.startTime
	end
	return c.elapsed
end

-- 83.456 -> "1:23.45"
function Chrono.format(t: number?): string
	if t == nil or not finite(t) or t < 0 then
		return "--:--.--"
	end
	local cs = math.floor(t * 100 + 0.5)
	local m = math.floor(cs / 6000)
	local sec = (cs % 6000) / 100
	return string.format("%d:%05.2f", m, sec)
end

return Chrono
