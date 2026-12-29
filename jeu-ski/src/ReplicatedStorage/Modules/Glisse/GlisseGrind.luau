--!strict
-- GlisseGrind : glisse sur rails et boîtes du snowpark (grind), logique PURE testée sous Lune.
-- Contrat de décor : pièce taguée cfg.grind.tag (CollectionService), attribut Kind = "rail" | "box" (défaut rail).
-- La ligne de glisse est le dessus de la pièce, le long de son plus grand axe horizontal.
--   railFromPart(cfg, V, cframeLike, size, kind, id) -> rail { id, kind, p0, p1, dir (unitaire), length, halfWidth, up }
--   project(rail, pos)       -> t (0..1 le long), lateral (studs), height (au-dessus de la ligne), along (studs)
--   canEnter(cfg, rail, pos, vel) -> sens (+1 / -1) ou nil
--   step(cfg, V, g, inp, dt) -> événement de sortie ou nil ; g = état de grind { rail, dir, along, speed, balance, time }
-- Score (GlisseTricks.onGrind) : points par seconde de glisse, bornés ; validé par le serveur (FreestyleValidator).

local Grind = {}

local function clamp(x: number, a: number, b: number): number
	return if x < a then a elseif x > b then b else x
end

local function finite(x: any): boolean
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

-- cf : { Position, RightVector, UpVector, LookVector } (CFrame Roblox ou équivalent) ; size : Vector3.
function Grind.railFromPart(cfg: any, V: any, cf: any, size: any, kind: any, id: any): any?
	local up = cf.UpVector
	local axis, len, halfW
	if size.Z >= size.X then
		axis, len, halfW = cf.LookVector, size.Z, size.X / 2
	else
		axis, len, halfW = cf.RightVector, size.X, size.Z / 2
	end
	if len < cfg.grind.minLength or up.Y < 0.7 then
		return nil -- trop court ou pas posé à plat : pas un rail
	end
	local top = cf.Position + up * (size.Y / 2)
	local p0 = top - axis * (len / 2)
	local p1 = top + axis * (len / 2)
	local k = if kind == "box" then "box" else "rail"
	return {
		id = tostring(id or "rail"),
		kind = k,
		p0 = p0,
		p1 = p1,
		dir = axis,
		length = len,
		halfWidth = math.max(if k == "box" then halfW else cfg.grind.railHalfWidth, 0.2),
		up = up,
		V = V,
	}
end

function Grind.project(rail: any, pos: any): (number, number, number, number)
	local r = pos - rail.p0
	local along = r:Dot(rail.dir)
	local onLine = rail.p0 + rail.dir * along
	local d = pos - onLine
	local height = d:Dot(rail.up)
	local lateralV = d - rail.up * height
	return along / rail.length, lateralV.Magnitude, height, along
end

-- Entrée : au-dessus de la ligne (ou juste dessous), dans la largeur, en descendant ou à plat, vitesse alignée.
function Grind.canEnter(cfg: any, rail: any, pos: any, vel: any): number?
	local gc = cfg.grind
	local t, lateral, height = Grind.project(rail, pos)
	if t < gc.edgeMargin or t > 1 - gc.edgeMargin then
		return nil
	end
	if lateral > rail.halfWidth + gc.captureRadius or height < -gc.captureBelow or height > gc.captureAbove then
		return nil
	end
	local sp = vel.Magnitude
	if sp < gc.minSpeed or vel:Dot(rail.up) > gc.maxRiseSpeed then
		return nil
	end
	local h = vel - rail.up * vel:Dot(rail.up)
	if h.Magnitude < 1e-6 then
		return nil
	end
	local c = h.Unit:Dot(rail.dir)
	if math.abs(c) < gc.entryCos then
		return nil -- arrivée trop en travers
	end
	return if c >= 0 then 1 else -1
end

function Grind.newState(cfg: any, rail: any, dir: number, pos: any, vel: any): any
	local _, _, _, along = Grind.project(rail, pos)
	local sp = math.abs(vel:Dot(rail.dir))
	return {
		rail = rail,
		dir = dir,
		along = clamp(along, 0, rail.length),
		speed = math.max(sp, cfg.grind.minSpeed * 0.8),
		balance = 0,
		drift = 0,
		time = 0,
	}
end

-- Avance de dt. inp = { steer, jump } ; noise : -1..1 (perturbation d'équilibre, injectée pour rester déterministe).
-- Retour : nil (continue) ou { reason = "end" | "jump" | "balance" | "slow" }.
-- cap : plafond de vitesse (assistance débutant comprise), sinon world.maxSpeed.
function Grind.step(cfg: any, g: any, inp: any, dt: number, noise: number?, cap: number?): any?
	local gc = cfg.grind
	dt = if finite(dt) then clamp(dt, 0, 0.1) else 0
	local rail = g.rail
	-- pente le long du rail (dans le sens de marche) : la gravité accélère en descente
	local slope = rail.dir.Y * g.dir -- composante verticale du sens de marche (négative en descente)
	local accel = -cfg.world.gravity * slope - gc.friction - gc.dragK * g.speed * g.speed
	g.speed = math.min(g.speed + accel * dt, if finite(cap) then cap :: number else cfg.world.maxSpeed)
	g.along += g.speed * g.dir * dt
	g.time += dt
	-- équilibre : dérive naturelle (croît avec le temps et la vitesse), corrigée par le virage
	local n = if finite(noise) then clamp(noise :: number, -1, 1) else 0
	g.drift = clamp(g.drift + n * gc.driftNoise * dt, -1, 1)
	local steer = if finite(inp and inp.steer) then clamp(inp.steer, -1, 1) else 0
	g.balance += (g.drift * gc.driftRate * (1 + g.time * gc.driftGrowth) + steer * gc.balanceControl) * dt
	g.balance = clamp(g.balance, -1.5, 1.5)
	-- saut de sortie sur un NOUVEL appui (la touche tenue à l'arrivée ne fait pas rebondir)
	local jump = inp ~= nil and inp.jump == true
	local pressed = jump and not g.jumpHeld
	-- saut déjà chargé sur la neige en arrivant : il part au RELÂCHEMENT, comme partout ailleurs
	local released = g.charged == true and g.jumpHeld and not jump
	if not jump then
		g.charged = false
	end
	g.jumpHeld = jump
	if pressed or released then
		return { reason = "jump" }
	end
	if math.abs(g.balance) >= 1 then
		return { reason = "balance" }
	end
	if g.along <= 0 or g.along >= rail.length then
		return { reason = "end" }
	end
	if g.speed < gc.minSpeed * 0.4 then
		return { reason = "slow" }
	end
	return nil
end

-- Position des pieds et vitesse pendant le grind.
function Grind.pose(g: any): (any, any)
	local rail = g.rail
	local pos = rail.p0 + rail.dir * clamp(g.along, 0, rail.length)
	return pos, rail.dir * (g.speed * g.dir)
end

-- Points d'un grind de `duration` secondes (avant combo) ; 0 sous la durée minimale.
function Grind.points(cfg: any, duration: any, kind: any): number
	local gc = cfg.grind
	if not finite(duration) or duration < gc.minDuration then
		return 0
	end
	local rate = if kind == "box" then gc.boxPointsPerSecond else gc.railPointsPerSecond
	return math.floor(math.min(duration, gc.maxDuration) * rate + 0.5)
end

return Grind
