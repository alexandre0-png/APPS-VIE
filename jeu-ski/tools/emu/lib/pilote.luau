--!nocheck
-- Pilote type de l'émulateur (campagnes pistes_1 / pistes_2 / pistes_3) : un « joueur moyen » au clavier.
-- Il LIT : le tracé de la piste (Config/Tracks, préparé par Shared/TrackKit), la position de son personnage, et l'état de glisse
-- que le client publie (GlisseRuntime.getState : cap, vitesse, chute), comme un joueur lit l'écran.
-- Il AGIT uniquement par des touches tenues ou relâchées (UserInputService:IsKeyDown) : gauche (A), droite (D), avancer (W),
-- freiner (S), se relever (Espace). Aucune position n'est imposée : c'est la physique de GlisseClient qui descend.
-- Temps de réaction : une décision toutes les `tick` secondes (0,1 s par défaut). Rien de ceci n'est un test Studio.
local Kit = require("../kit")
local E, I, P, M = Kit.E, Kit.I, Kit.P, Kit.M

local Pilote = {}

Pilote.KEYS = { left = "A", right = "D", forward = "W", brake = "S", jump = "Space" }

Pilote.DEFAULTS = {
	tick = 0.1, -- s entre deux décisions
	targetSpeed = 45, -- studs/s : au-dessous, le pilote pousse / se met en recherche de vitesse (touche « avancer »)
	brakeOver = 40, -- il freine au-delà de targetSpeed + brakeOver (85 studs/s) ; entre les deux, il laisse glisser
	lookBase = 18, -- point visé sur l'axe : lookBase + vitesse × lookGain studs devant (même règle que tools/lib/ski_bench)
	lookGain = 0.35,
	deadband = 0.07, -- rad (4°) : en dessous de cet écart de cap, aucune touche de virage
	release = 0.03, -- rad : la touche de virage est relâchée sous cet écart (hystérésis)
	brakeErr = 0.6, -- rad : au-delà de cet écart de cap, à plus de brakeErrSpeed, le pilote freine (il est de travers)
	brakeErrSpeed = 40,
	airGap = 3, -- studs au-dessus du sol : au-delà, l'échantillon compte comme « en l'air »
}

local function wrap(a: number): number
	return (a + math.pi) % (2 * math.pi) - math.pi
end
Pilote.wrap = wrap

-- Lacet d'une direction horizontale : même convention que GlissePhysics.yawOf (0 = vers -Z, virage à droite = lacet décroissant).
local function yawOf(dx: number, dz: number): number
	return math.atan2(-dx, -dz)
end
Pilote.yawOf = yawOf

function Pilote.releaseAll(ctx, pl)
	for _, key in Pilote.KEYS do
		ctx:key(pl, key, false)
	end
end

-- Appui bref d'une touche d'ACTION (R = retour au départ, G = déchausser…) : UserInputService.InputBegan puis InputEnded, comme
-- un vrai appui (gameProcessedEvent = false). L'émulateur n'émettait pas ces signaux ; l'InputObject est créé par le moteur.
function Pilote.tap(ctx, pl, keyName: string)
	local peer = pl.peer
	local uis = peer:service("UserInputService")
	local Enum = E.Enum
	local input = E.rawNew(peer, "InputObject")
	local p = P(input)
	p.KeyCode = Enum.KeyCode[keyName]
	p.UserInputType = Enum.UserInputType.Keyboard
	p.UserInputState = Enum.UserInputState.Begin
	local sigs = rawget(uis, "_sig") or {}
	ctx:key(pl, keyName, true)
	if sigs.InputBegan then
		sigs.InputBegan:_fire(input, false)
	end
	ctx:run(0.1)
	p.UserInputState = Enum.UserInputState.End
	ctx:key(pl, keyName, false)
	if sigs.InputEnded then
		sigs.InputEnded:_fire(input, false)
	end
	ctx.w:flushDeferred()
end

-- État de glisse publié par le client (nil : à pied, sur une remontée, ou glisse pas encore installée).
function Pilote.rideState(ctx, pl)
	pl._runtime = pl._runtime or ctx:cmod(pl, "PlayerScripts", "Glisse", "GlisseRuntime")
	return pl._runtime.getState()
end

-- Écart vertical entre les pieds du joueur et le sol à sa verticale (rayon serveur tiré 6 studs au-dessus de la tête).
-- 9999 : aucun sol dessous (vide).
function Pilote.groundGap(ctx, pl, pos): (number, number?)
	local h, inst = M.groundAt(ctx.w, pos.X, pos.Z, pos.Y + 6, { P(pl.sp).Character })
	if not h then
		return 9999, nil, nil
	end
	return (pos.Y - E.HIP) - h, h, inst
end

local function pathOf(inst): string
	local names = {}
	local cur = inst
	while cur and #names < 4 do
		local p = P(cur)
		table.insert(names, 1, tostring(p.Name))
		cur = p.Parent
	end
	return table.concat(names, ".")
end

-- Descend la piste préparée `prep` (TrackKit.prepare) jusqu'à ce que `done()` soit vrai, que le personnage disparaisse ou que
-- `maxSeconds` soient écoulées. `TrackKit` : le module du jeu. opts : DEFAULTS surchargés + onTick(tel, pos, st) (observation)
-- + steerBias(tel, pos, st) -> "left" | "right" | nil (le scénario force une touche de virage : sortie de piste volontaire).
-- Retourne la télémesure : { t0, t1, ticks, lost, timedOut, minGap, maxGap, maxAir, maxLateral, maxSpeed, crashes, notRiding,
--   lastS, lastLateral, trace = { "t s lat v" … } }.
function Pilote.descend(ctx, pl, TrackKit, prep, done: () -> boolean, maxSeconds: number, opts)
	local o = table.clone(Pilote.DEFAULTS)
	for k, v in opts or {} do
		o[k] = v
	end
	local K = Pilote.KEYS
	local w = ctx.w
	local tel = {
		t0 = w.now,
		ticks = 0,
		lost = false,
		timedOut = false,
		minGap = math.huge,
		maxGap = -math.huge,
		maxAir = 0,
		maxLateral = 0,
		maxSpeed = 0,
		crashes = 0,
		notRiding = 0,
		lastS = 0,
		lastLateral = 0,
		trace = {},
		worst = "",
	}
	local steerKey = nil
	local wasCrashed, jumpDown = false, false
	local airSince = nil
	local nextTrace = w.now
	local deadline = w.now + maxSeconds
	while not done() do
		if w.now >= deadline then
			tel.timedOut = true
			break
		end
		local pos = ctx:pos(pl)
		if not pos then
			tel.lost = true
			break
		end
		local st = Pilote.rideState(ctx, pl)
		local pr = TrackKit.project(prep, pos.X, pos.Z)
		tel.ticks += 1
		tel.lastS, tel.lastLateral = pr.s, pr.lateral
		tel.maxLateral = math.max(tel.maxLateral, math.abs(pr.lateral))
		local gap, ground, groundInst = Pilote.groundGap(ctx, pl, pos)
		tel.minGap, tel.maxGap = math.min(tel.minGap, gap), math.max(tel.maxGap, gap)
		if gap > o.airGap then
			airSince = airSince or w.now
			tel.maxAir = math.max(tel.maxAir, w.now - airSince + o.tick)
		else
			airSince = nil
		end
		if (gap < -2 or gap > 25) and #tel.worst < 700 then
			tel.worstPos = tel.worstPos or pos
			tel.worst ..= ("\n        t=%.1f s=%.0f lat=%.1f pos=(%.0f, %.1f, %.0f) sol=%s (%s) écart=%.1f"):format(
				w.now - tel.t0,
				pr.s,
				pr.lateral,
				pos.X,
				pos.Y,
				pos.Z,
				ground and ("%.1f"):format(ground) or "aucun",
				if groundInst then pathOf(groundInst) else "-",
				gap
			)
		end
		local want = { [K.left] = false, [K.right] = false, [K.forward] = false, [K.brake] = false, [K.jump] = false }
		if not st then
			-- pas (encore) en glisse : le pilote ne peut rien faire au clavier de la glisse ; il attend
			tel.notRiding += 1
			steerKey = nil
		else
			local speed = st.speed or 0
			tel.maxSpeed = math.max(tel.maxSpeed, speed)
			if st.crashed then
				if not wasCrashed then
					tel.crashes += 1
				end
				-- chute : tout relâché, appuis répétés sur « saut » pour se relever
				jumpDown = not jumpDown
				want[K.jump] = jumpDown
				steerKey = nil
			else
				local ahead = TrackKit.pointAt(prep, pr.s + o.lookBase + speed * o.lookGain)
				local err = wrap(st.yaw - yawOf(ahead.x - pos.X, ahead.z - pos.Z))
				local a = math.abs(err)
				if a > o.deadband then
					steerKey = if err > 0 then K.right else K.left
				elseif a < o.release then
					steerKey = nil
				end
				local forced = o.steerBias and o.steerBias(tel, pos, st, pr)
				if forced then
					steerKey = K[forced]
				end
				if steerKey then
					want[steerKey] = true
				end
				local offLine = a > o.brakeErr and speed > o.brakeErrSpeed
				if speed > o.targetSpeed + o.brakeOver or offLine then
					want[K.brake] = true
				elseif speed < o.targetSpeed and a < o.brakeErr then
					want[K.forward] = true
				end
			end
			wasCrashed = st.crashed == true
		end
		for key, down in want do
			ctx:key(pl, key, down)
		end
		if w.now >= nextTrace then
			nextTrace = w.now + 1
			table.insert(
				tel.trace,
				("%.0f:s%.0f/l%.0f/v%.0f%s"):format(w.now - tel.t0, pr.s, pr.lateral, st and st.speed or -1, if st and st.crashed then "!" elseif st and not st.grounded then "^" else "")
			)
		end
		if o.onTick then
			o.onTick(tel, pos, st, pr)
		end
		ctx:run(o.tick)
	end
	Pilote.releaseAll(ctx, pl)
	tel.t1 = w.now
	return tel
end

-- Après l'arrivée : frein tenu jusqu'à l'arrêt (ou maxSeconds), comme un joueur qui s'arrête sur l'aire d'arrivée.
function Pilote.stop(ctx, pl, maxSeconds: number?)
	local K = Pilote.KEYS
	local deadline = ctx.w.now + (maxSeconds or 8)
	ctx:key(pl, K.brake, true)
	while ctx.w.now < deadline do
		local st = Pilote.rideState(ctx, pl)
		if not st or (st.speed or 0) < 1.5 then
			break
		end
		ctx:run(0.1)
	end
	Pilote.releaseAll(ctx, pl)
end

return Pilote
