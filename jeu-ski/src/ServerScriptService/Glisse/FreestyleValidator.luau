--!strict
-- FreestyleValidator : score freestyle MESURÉ PAR LE SERVEUR, logique pure (tests/glisse_freestyle.luau).
-- Entrée : échantillons serveur de la HumanoidRootPart { t, x, y, z, groundY, yaw, crashed } (yaw = orientation
-- de déplacement, déjà corrigée de la posture du corps). Aucune valeur de score ne vient du client.
-- Contrôles anti-triche par phase en l'air :
--   - durée bornée (freestyle.maxAirTime) et assez d'échantillons (sinon pas de figure, sans sanction) ;
--   - trajectoire verticale ajustée par une parabole : accélération ≈ -gravité de glisse, résidu borné
--     (un vol stationnaire, une montée continue ou une téléportation sont rejetés) ;
--   - vitesse de rotation bornée par (airSpinRate + airYawRate) de la discipline × tolérance ;
--   - grab : seulement s'il est annoncé PENDANT une phase en l'air vue par le serveur, une fois par phase, maintien
--     borné par la durée observée.
-- Score : GlisseTricks (combos bornés, plafond de session). Récompense : plan pour Progression.reportPlan.

local Validator = {}

local PI = math.pi

local function finite(x: any): boolean
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

local function wrap(a: number): number
	a = (a + PI) % (2 * PI)
	if a < 0 then
		a += 2 * PI
	end
	return a - PI
end

-- Ajustement y = a + b t + c t² (moindres carrés). Retour : accélération 2c, résidu max ; nil si mal conditionné.
function Validator.fitParabola(ts: { number }, ys: { number }): (number?, number?)
	local n = #ts
	if n < 3 then
		return nil, nil
	end
	-- centrage du temps pour la stabilité numérique
	local tm = 0
	for i = 1, n do
		tm += ts[i]
	end
	tm /= n
	local S0, S1, S2, S3, S4, Y0, Y1, Y2 = n, 0, 0, 0, 0, 0, 0, 0
	for i = 1, n do
		local t = ts[i] - tm
		local t2 = t * t
		S1 += t
		S2 += t2
		S3 += t2 * t
		S4 += t2 * t2
		Y0 += ys[i]
		Y1 += ys[i] * t
		Y2 += ys[i] * t2
	end
	-- résolution 3x3 par Cramer
	local function det3(a, b, c, d, e, f, g, h, i)
		return a * (e * i - f * h) - b * (d * i - f * g) + c * (d * h - e * g)
	end
	local D = det3(S0, S1, S2, S1, S2, S3, S2, S3, S4)
	if math.abs(D) < 1e-9 or not finite(D) then
		return nil, nil
	end
	local A = det3(Y0, S1, S2, Y1, S2, S3, Y2, S3, S4) / D
	local B = det3(S0, Y0, S2, S1, Y1, S3, S2, Y2, S4) / D
	local C = det3(S0, S1, Y0, S1, S2, Y1, S2, S3, Y2) / D
	local maxRes = 0
	for i = 1, n do
		local t = ts[i] - tm
		maxRes = math.max(maxRes, math.abs(ys[i] - (A + B * t + C * t * t)))
	end
	-- 3e valeur : vitesse verticale de la parabole ajustée à l'instant `atT` (s'il est fourni)
	return 2 * C, maxRes, B, tm
end

-- Vitesse verticale (studs/s) de la parabole ajustée à l'instant t.
function Validator.fitVelocityAt(ts: { number }, ys: { number }, t: number): number?
	local _, _, B, tm = Validator.fitParabola(ts, ys)
	local accel = (Validator.fitParabola(ts, ys))
	if B == nil or accel == nil then
		return nil
	end
	return B + accel * (t - tm)
end

-- Pente du sol le long de la trajectoire (rad, + = montée), à partir de la normale (raycast serveur) et du lacet :
-- même convention que le salto lu par orientation (un corps posé sur ce sol « lit » cet angle).
function Validator.groundPitch(nx: number, ny: number, nz: number, yaw: number): number
	local fx, fz = -math.sin(yaw), -math.cos(yaw)
	return math.atan2(-(nx * fx + nz * fz), ny)
end

-- Écart max à la droite des moindres carrés v(t) = a + b t (déplacement horizontal en l'air).
function Validator.lineResidual(ts: { number }, vs: { number }): number
	local n = #ts
	if n < 3 then
		return 0
	end
	-- temps centré (comme fitParabola) : sinon un os.clock() serveur élevé ruine la précision (QA G4)
	local t0 = 0
	for i = 1, n do
		t0 += ts[i]
	end
	t0 /= n
	local st, sv, stt, stv = 0, 0, 0, 0
	for i = 1, n do
		local t = ts[i] - t0
		st += t
		sv += vs[i]
		stt += t * t
		stv += t * vs[i]
	end
	local d = n * stt - st * st
	if math.abs(d) < 1e-12 then
		return 0
	end
	local b = (n * stv - st * sv) / d
	local a = (sv - b * st) / n
	local m = 0
	for i = 1, n do
		m = math.max(m, math.abs(vs[i] - (a + b * (ts[i] - t0))))
	end
	return m
end

-- Vitesse de rotation aérienne maximale tolérée (rad/s) pour une discipline.
function Validator.maxSpinRate(cfg: any, discipline: string): number
	local d = cfg.disciplines[discipline] or cfg.disciplines.ski
	return (d.airSpinRate + d.airYawRate) * (1 + cfg.freestyle.spinRateTolerance)
end

-- Vitesse de salto maximale tolérée (rad/s).
function Validator.maxFlipRate(cfg: any, discipline: string): number
	local d = cfg.disciplines[discipline] or cfg.disciplines.ski
	return (d.airFlipRate or 0) * (1 + cfg.freestyle.spinRateTolerance)
end

-- Orientation d'un corps de glisseur à partir de la CFrame de sa HumanoidRootPart, écrite par le client comme
--   base(lacet, inclinaison) * décalage * Angles(salto, 0, 0) * Angles(0, bodyYaw, 0).
-- Retire bodyYaw (planche de profil) puis lit le lacet sur l'axe DROIT (horizontal pendant un salto, contrairement à
-- l'axe avant) et le salto comme l'angle du haut du corps autour de cet axe (+ = vers l'arrière).
-- CFrameT / up : type CFrame et vecteur vertical (injectés : testable sous Lune).
function Validator.orientation(rootCf: any, bodyYaw: number, CFrameT: any, up: any): (number, number)
	local travel = rootCf * CFrameT.Angles(0, -(if finite(bodyYaw) then bodyYaw else 0), 0)
	local r = travel.RightVector
	local f = up:Cross(r)
	if f.Magnitude < 1e-6 then
		local lv = travel.LookVector
		return math.atan2(-lv.X, -lv.Z), 0
	end
	f = f.Unit
	local u = travel.UpVector
	return math.atan2(-f.X, -f.Z), math.atan2(-u:Dot(f), u:Dot(up))
end

-- Vol à la vitesse plafond. En l'air, GlissePhysics borne la vitesse à world.maxSpeed : la part de la gravité portée par
-- la trajectoire est retirée, l'accélération verticale vaut alors -G·cos²(pente de la trajectoire) au lieu de -G (-90 pour
-- une trajectoire à 30°, gravité 120). Retourne la part de gravité ainsi retirée, moyennée sur la phase (0 = aucune) :
-- sin²(pente) des tronçons DESCENDANTS parcourus à au moins capSpeedShare × maxSpeed, bornée par capReliefMax.
-- Un vol plané (trajectoire plate ou montante, ou vitesse sous le plafond) n'obtient rien.
function Validator.capRelief(cfg: any, ts: { number }, xs: { number }, ys: { number }, zs: { number }): number
	local fc = cfg.freestyle
	local share, maxRelief = fc.capSpeedShare, fc.capReliefMax
	if not (finite(share) and finite(maxRelief)) or #ts < 2 then
		return 0
	end
	local floor2 = (cfg.world.maxSpeed * share) ^ 2
	local sum, n = 0, 0
	for i = 2, #ts do
		local dt = ts[i] - ts[i - 1]
		if dt > 1e-4 then
			local vx, vy, vz = (xs[i] - xs[i - 1]) / dt, (ys[i] - ys[i - 1]) / dt, (zs[i] - zs[i - 1]) / dt
			local v2 = vx * vx + vy * vy + vz * vz
			n += 1
			if vy < 0 and v2 >= floor2 and finite(v2) then
				sum += vy * vy / v2
			end
		end
	end
	if n == 0 then
		return 0
	end
	return math.clamp(sum / n, 0, maxRelief)
end

-- Appui sur une pente raide : le corps est perpendiculaire à la neige, donc la verticale sous la racine tombe à côté des skis et
-- mesure jusqu'à 3-4 studs de vide sur un talus à 65°. `vertical` : hauteur des pieds mesurée à la verticale ; `along` : hauteur
-- mesurée dans l'axe du corps (nil si rien) ; `upY` : composante verticale de l'axe du corps. Retourne vrai si l'axe du corps donne
-- un appui que la verticale manque. Corps couché ou à l'envers (salto) : la verticale fait foi.
function Validator.bodySupport(cfg: any, vertical: number, along: number?, upY: number): boolean
	local fc = cfg.freestyle
	return along ~= nil and vertical > fc.airHeight and upY >= fc.bodySupportMinUp and along <= fc.airHeight
end

-- Angle de salto d'un échantillon (rad) : absent = 0 (anciens appelants, tests).
local function flipOf(s: any): number
	return if finite(s._flip) then s._flip elseif finite(s.flip) then s.flip else 0
end

-- Salto atteignable en T secondes de vol : mise en rotation (airFlipAccel), vitesse max, assistance, marge.
function Validator.maxFlipFor(cfg: any, discipline: string, T: number): number
	local d = cfg.disciplines[discipline] or cfg.disciplines.ski
	local rate, accel = d.airFlipRate or 0, math.max(1, d.airFlipAccel or 1)
	local reach = rate * math.max(0, T - rate / (2 * accel)) + cfg.assist.airFlipAlign * T
	return reach * cfg.freestyle.flipReachMargin + cfg.freestyle.flipReachSlack
end

-- Suivi des phases en l'air --------------------------------------------------------------------------------------
function Validator.newTracker(cfg: any, discipline: string): any
	return {
		cfg = cfg,
		discipline = discipline,
		inAir = false,
		phase = nil :: any,
		last = nil :: any,
		-- stabilisation : aucune phase en l'air ne commence avant un échantillon AU SOL vu à partir de cet instant.
		-- Début de session et téléportation serveur (place() d'un concours, retour au départ, correction AntiExploit) :
		-- la chute de placement et le cap rétabli par le client ne comptent jamais comme une figure.
		settleUntil = -math.huge,
		settling = true,
	}
end

-- Téléportation serveur : abandonne la phase en cours (sans figure) et repasse en stabilisation.
-- Retour : raison de rejet déjà constatée sur la phase abandonnée (à compter par l'appelant : une correction
-- AntiExploit provoquée en plein vol ne doit pas effacer une rotation ou une durée impossibles).
function Validator.settle(tr: any, untilT: number): string?
	local bad = if tr.inAir and tr.phase then tr.phase.bad else nil
	tr.inAir, tr.phase, tr.last = false, nil, nil
	tr.settling = true
	tr.settleUntil = if finite(untilT) then untilT else -math.huge
	return bad
end

-- Pousse un échantillon. Retour : liste d'événements
--   { type = "takeoff", t } | { type = "land", t, air = {airTime, airYaw, switch, quality, grab?, grabHold?} }
--   | { type = "rejected", t, reason } | { type = "crash", t }
function Validator.push(tr: any, s: any): { any }
	local events = {}
	local cfg = tr.cfg
	local fc = cfg.freestyle
	if not (finite(s.t) and finite(s.x) and finite(s.y) and finite(s.z) and finite(s.yaw)) then
		return events -- échantillon invalide ignoré
	end
	if tr.last and s.t <= tr.last.t then
		return events -- horloge non croissante
	end
	if s.crashed then
		if tr.inAir then
			tr.inAir, tr.phase = false, nil
		end
		table.insert(events, { type = "crash", t = s.t })
		tr.last = s
		return events
	end
	local height = if finite(s.groundY) then s.y - s.groundY else math.huge
	local airborne = height > fc.airHeight
	-- au sol, le corps suit la pente : l'angle lu est retiré pour ne pas compter la pente comme un salto
	s = table.clone(s)
	-- (près du sol, le client peut être déjà droit, en l'air : on garde la lecture la plus proche de 0 entre « posé sur la
	-- pente » et « droit » ; l'écart possible est borné par la pente, sans intérêt pour un tricheur)
	local raw = if finite(s.flip) then s.flip else 0
	if not airborne and finite(s.groundPitch) then
		local onSlope = wrap(raw - s.groundPitch)
		raw = if math.abs(onSlope) < math.abs(raw) then onSlope else raw
	end
	s._flip = raw
	if tr.settling then
		if not airborne and s.t >= tr.settleUntil then
			tr.settling = false -- référence au sol acquise : le prochain décollage est un vrai saut
		end
		tr.last = s
		return events
	end
	if airborne and not tr.inAir then
		tr.inAir = true
		local t0 = if tr.last then tr.last.t else s.t
		-- la rotation commence au décollage physique, avant le seuil de hauteur : départ au lacet du dernier sol
		local yaw0 = if tr.last then tr.last.yaw else s.yaw
		local flip0 = if tr.last then flipOf(tr.last) else flipOf(s)
		tr.phase = {
			yaw0 = yaw0,
			-- pente de lèvre : sol du dernier échantillon avant le décollage (mesuré par le serveur)
			lip = if tr.last and finite(tr.last.groundPitch) then tr.last.groundPitch else nil,
			flip = flipOf(s),
			airFlip = wrap(flipOf(s) - flip0),
			t0 = t0,
			ts = { s.t },
			ys = { s.y },
			xs = { s.x },
			zs = { s.z },
			yaw = s.yaw,
			airYaw = wrap(s.yaw - yaw0),
			grab = nil,
			grabHold = 0,
			bad = nil,
		}
		table.insert(events, { type = "takeoff", t = t0 })
	elseif airborne and tr.inAir then
		local p = tr.phase
		local dt = s.t - tr.last.t
		local d = wrap(s.yaw - p.yaw)
		-- saut de lacet impossible entre deux échantillons
		if math.abs(d) > Validator.maxSpinRate(cfg, tr.discipline) * dt * 1.5 + 0.35 then
			p.bad = p.bad or "spin_rate"
		end
		p.airYaw += d
		p.yaw = s.yaw
		-- salto : même contrôle de vitesse entre deux échantillons
		local df = wrap(flipOf(s) - p.flip)
		if math.abs(df) > Validator.maxFlipRate(cfg, tr.discipline) * dt * 1.5 + 0.35 then
			p.bad = p.bad or "spin_rate"
		end
		p.airFlip += df
		p.flip = flipOf(s)
		table.insert(p.ts, s.t)
		table.insert(p.ys, s.y)
		table.insert(p.xs, s.x)
		table.insert(p.zs, s.z)
		if s.t - p.t0 > fc.maxAirTime then
			p.bad = p.bad or "air_too_long"
		end
	elseif not airborne and tr.inAir then
		local p = tr.phase
		tr.inAir, tr.phase = false, nil
		p.airYaw += wrap(s.yaw - p.yaw) -- fin de rotation sous le seuil de hauteur, jusqu'au contact
		p.airFlip += wrap(flipOf(s) - p.flip)
		-- planche en switch au décollage : le serveur (qui ne connaît pas le switch) lit le salto inversé ; le sens de la
		-- trajectoire par rapport au corps tranche (backflip = vers l'arrière de la trajectoire, toujours +)
		do
			local n = #p.xs
			local vx, vz = p.xs[n] - p.xs[1], p.zs[n] - p.zs[1]
			if vx * vx + vz * vz > 1 and math.abs(wrap(math.atan2(-vx, -vz) - (p.yaw0 or p.yaw))) > math.pi / 2 then
				p.airFlip = -p.airFlip
			end
		end
		local airTime = s.t - p.t0
		local reason = p.bad
		if not reason and airTime > fc.maxAirTime then
			reason = "air_too_long"
		end
		if not reason and math.abs(p.airYaw) / math.max(airTime, 1e-3) > Validator.maxSpinRate(cfg, tr.discipline) then
			reason = "spin_rate"
		end
		if not reason and math.abs(p.airFlip) > Validator.maxFlipFor(cfg, tr.discipline, airTime) then
			reason = "spin_rate" -- plus de salto que la physique ne permet en ce temps de vol
		end
		if not reason then
			if #p.ts < fc.minAirSamples then
				-- trop peu d'échantillons : saut trop court ou réseau lent. Pas de figure, pas de sanction.
				tr.last = s
				return events
			end
			local accel, residual = Validator.fitParabola(p.ts, p.ys)
			local G = cfg.world.gravity
			-- gravité apparente attendue : -G ± tolérance ; à la vitesse plafond, la borne basse descend de la part de gravité
			-- que le plafond retire (Validator.capRelief) : un saut honnête lancé à pleine vitesse sur pente raide est accepté
			local low = G * (1 - fc.gravityTolerance) * (1 - Validator.capRelief(cfg, p.ts, p.xs, p.ys, p.zs))
			if accel == nil or -accel < low or -accel > G * (1 + fc.gravityTolerance) or (residual or math.huge) > fc.fitMaxResidual then
				reason = "ballistic"
			end
			-- décollage atteignable : vitesse verticale <= ollie max + apport de la pente de lèvre (sol mesuré par le serveur)
			-- (contrôle appliqué quand la pente est mesurée : FreestyleService la fournit toujours, raycast serveur ;
			-- les appelants sans mesure de sol, comme certains tests de synthèse, en sont exemptés)
			if not reason and p.lip ~= nil then
				local vy0 = Validator.fitVelocityAt(p.ts, p.ys, p.t0)
				local n = #p.ts
				local span = math.max(1e-3, p.ts[n] - p.ts[1])
				local hs = math.sqrt(((p.xs[n] - p.xs[1]) / span) ^ 2 + ((p.zs[n] - p.zs[1]) / span) ^ 2)
				local d = cfg.disciplines[tr.discipline] or cfg.disciplines.ski
				local lip = math.max(0, p.lip or 0)
				local maxVy = d.jumpMax * fc.jumpTolerance + hs * math.sin(math.min(lip + fc.lipSlack, math.rad(80))) + fc.vySlack
				if vy0 == nil or vy0 > maxVy then
					reason = "ballistic"
				end
			end
			-- en l'air, le déplacement horizontal suit presque une droite (traînée et contrôle aérien faibles)
			if not reason and (Validator.lineResidual(p.ts, p.xs) > fc.horizontalMaxResidual or Validator.lineResidual(p.ts, p.zs) > fc.horizontalMaxResidual) then
				reason = "ballistic"
			end
		end
		if reason then
			table.insert(events, { type = "rejected", t = s.t, reason = reason })
		else
			-- réception : orientation vs direction de déplacement (horizontale) juste avant le contact
			local switched, quality = false, 1
			local prev = tr.last
			if prev then
				local vx, vz = s.x - prev.x, s.z - prev.z
				if vx * vx + vz * vz > 1e-4 then
					local travel = math.atan2(-vx, -vz)
					local mis = math.abs(wrap(travel - s.yaw))
					local d = cfg.disciplines[tr.discipline] or cfg.disciplines.ski
					if d.allowSwitchLanding and mis > PI / 2 then
						mis = PI - mis
						switched = true
					end
					quality = math.max(0, 1 - mis / d.maxLandYaw)
				end
			end
			-- salto : réception à l'envers constatée par le serveur (angle résiduel hors tolérance)
			local d = cfg.disciplines[tr.discipline] or cfg.disciplines.ski
			if math.abs(wrap(p.airFlip)) > (d.maxLandFlip or math.rad(40)) * fc.flipLandTolerance then
				quality = 0
			end
			if quality <= 0 then
				-- réception de travers : chute constatée par le serveur (indépendante de l'état déclaré par le client)
				table.insert(events, { type = "crash", t = s.t, serverDetected = true })
				tr.last = s
				return events
			end
			table.insert(events, {
				type = "land",
				t = s.t,
				air = {
					airTime = airTime,
					airYaw = p.airYaw,
					airFlip = p.airFlip,
					switch = switched,
					quality = quality,
					grab = p.grab,
					grabHold = p.grabHold,
				},
			})
		end
	end
	tr.last = s
	return events
end

-- Grab annoncé par le client : accepté seulement pendant une phase en l'air observée, une fois par phase.
function Validator.claimGrab(tr: any, name: any, hold: any, now: number): (boolean, string?)
	local tc = tr.cfg.tricks
	if type(name) ~= "string" or tc.grabs[name] == nil then
		return false, "unknown_grab"
	end
	if not tr.inAir or tr.phase == nil then
		return false, "not_airborne"
	end
	local p = tr.phase
	if p.grab ~= nil then
		return false, "already_grabbed"
	end
	if not finite(hold) or hold < 0 then
		return false, "invalid_hold"
	end
	-- Le serveur voit le décollage APRÈS le client (seuil de hauteur, cadence, réseau) : sans tolérance, une saisie pressée dès
	-- l'envol serait retenue sous le maintien minimal et ne compterait jamais. Déclaratif de toute façon : borné, une par vol.
	local observed = math.max(0, now - p.t0) + tr.cfg.freestyle.grabObserveSlack
	p.grab = name
	p.grabHold = math.min(hold, observed)
	return true, nil
end

-- Session freestyle ----------------------------------------------------------------------------------------------
-- Tricks : module GlisseTricks (injecté). runId : identifiant unique serveur (txId de la récompense).
function Validator.newRun(cfg: any, Tricks: any, discipline: string, now: number, runId: string): any
	return {
		cfg = cfg,
		Tricks = Tricks,
		tracker = Validator.newTracker(cfg, discipline),
		session = Tricks.newSession(cfg.tricks),
		startedAt = now,
		lastActivity = now,
		runId = runId,
		discipline = discipline,
		rejected = {} :: { [string]: number },
		landed = {} :: { any },
	}
end

-- Pousse un échantillon dans la session. Retour : événements (avec trick évalué pour « land »).
-- Points d'un grind (même formule que GlisseGrind.points côté client, vérifiée par les tests).
function Validator.grindPoints(cfg: any, duration: any, kind: any): number
	local gc = cfg.grind
	if not finite(duration) or duration < gc.minDuration then
		return 0
	end
	local rate = if kind == "box" then gc.boxPointsPerSecond else gc.railPointsPerSecond
	return math.floor(math.min(duration, gc.maxDuration) * rate + 0.5)
end

-- Suivi des grinds : échantillons dont le raycast SERVEUR touche un rail (s.rail = { id, kind, along }).
-- Un grind compte s'il dure assez, progresse le long du rail (pas de station immobile) à une vitesse plausible.
-- Retour : événements { type = "grind", t, duration, kind } | { type = "rejected", reason = "grind_speed" | "grind_stall" }.
-- Clôture d'un grind (après le délai de reprise) : figure, ou refus motivé, ou rien.
local function grindClose(run: any, g: any, crashed: boolean, out: { any })
	local gc = run.cfg.grind
	local duration = g.lastT - g.t0
	local progress = math.abs(g.lastAlong - g.along0)
	run.railLast = run.railLast or {}
	if duration >= gc.minDuration then
		run.railLast[g.id] = g.lastT -- délai par rail (pas d'allers-retours)
	end
	if g.bad then
		table.insert(out, { type = "rejected", t = g.lastT, reason = g.bad })
	elseif not (g.noScore or crashed) and duration >= gc.minDuration then
		-- (même rail repris dans le délai, ou chute : aucun point, rien de suspect)
		if progress < gc.minProgressSpeed * duration then
			table.insert(out, { type = "rejected", t = g.lastT, reason = "grind_stall" })
		else
			table.insert(out, { type = "grind", t = g.lastT, duration = duration, kind = g.kind })
		end
	end
end

local function grindTrack(run: any, s: any): { any }
	local out = {}
	local cfg = run.cfg
	local gc = cfg.grind
	local r = s.rail
	-- stabilisation (placement de concours, correction AntiExploit) : aucun grind compté
	local valid = type(r) == "table" and type(r.id) == "string" and finite(r.along) and not s.crashed and finite(s.t) and not run.tracker.settling
	-- grind en cours qui s'arrête : mis en attente le temps de la reprise possible (saut de sortie retombé dessus)
	local g = run.grind
	if g and (not valid or r.id ~= g.id) then
		run.grind = nil
		if s.crashed then
			grindClose(run, g, true, out)
		else
			run.grindHold = g
		end
		g = nil
	end
	-- grind en attente : repris (même rail, dans le délai) ou clos
	local held = run.grindHold
	if held then
		if valid and r.id == held.id and s.t - held.lastT <= gc.mergeGap then
			run.grind = held
			run.grindHold = nil
			g = held
		elseif s.crashed or not finite(s.t) or s.t - held.lastT > gc.mergeGap or (valid and r.id ~= held.id) then
			run.grindHold = nil
			grindClose(run, held, s.crashed == true, out)
		end
	end
	if valid then
		if g == nil and run.grindHold == nil then
			-- entrée : depuis les airs, au-dessus de la neige, ou depuis la neige à hauteur du dessus (boîte basse), comme GlisseGrind.canEnter
			local prev = run.tracker.last
			local fromAbove = run.tracker.inAir
				or (
					prev ~= nil
					and (
						(finite(prev.groundY) and prev.y - prev.groundY > gc.entryAboveSnow)
						or (finite(prev.y) and finite(s.groundY) and s.groundY - prev.y <= gc.captureBelow + gc.serverBelow) -- s.groundY : dessus du rail
					)
				)
			local last = run.railLast and run.railLast[r.id]
			run.grind = {
				id = r.id,
				kind = if r.kind == "box" then "box" else "rail",
				t0 = s.t,
				along0 = r.along,
				lastT = s.t,
				lastAlong = r.along,
				dir = nil,
				slope = r.slope,
				minV = nil,
				bad = if fromAbove then nil else "grind_entry",
				noScore = last ~= nil and s.t - last < gc.railCooldown,
			}
		elseif g then
			local dt = s.t - g.lastT
			if dt > 0 then
				local d = r.along - g.lastAlong
				local v = math.abs(d) / dt
				if v > cfg.world.maxSpeed * gc.maxSpeedTolerance + 4 / dt then
					g.bad = g.bad or "grind_speed"
				end
				-- sens de marche fixé au premier vrai déplacement ; demi-tour sur le rail = refus
				if math.abs(d) > 0.5 then
					local sgn = if d > 0 then 1 else -1
					if g.dir == nil then
						g.dir = sgn
					elseif sgn ~= g.dir then
						g.bad = g.bad or "grind_reverse"
					end
				end
				-- vitesse minimale à chaque échantillon (après la mise en place)
				if s.t - g.t0 > gc.settleTime and v < gc.minSpeed * gc.minSampleSpeedFrac then
					g.bad = g.bad or "grind_stall"
				end
				-- en montée, la vitesse ne peut pas dépasser la plus faible mesurée (friction + gravité)
				if g.dir and finite(r.slope) and r.slope * g.dir > 0.05 and g.minV and v > g.minV + gc.climbSlack then
					g.bad = g.bad or "grind_climb"
				end
				if s.t - g.t0 > 0.05 then
					g.minV = if g.minV then math.min(g.minV, v) else v
				end
				g.lastT, g.lastAlong = s.t, r.along
			end
		end
	end
	return out
end

function Validator.runPush(run: any, s: any): { any }
	local out = {}
	for _, e in grindTrack(run, s) do
		if e.type == "grind" then
			local trick = run.Tricks.onGrind(run.session, e.t, e.duration, e.kind, Validator.grindPoints(run.cfg, e.duration, e.kind))
			if trick then
				e.trick = trick
				run.lastActivity = e.t
				table.insert(run.landed, trick)
			end
		elseif e.type == "rejected" then
			run.rejected[e.reason] = (run.rejected[e.reason] or 0) + 1
		end
		table.insert(out, e)
	end
	for _, e in Validator.push(run.tracker, s) do
		if e.type == "takeoff" then
			run.Tricks.onTakeoff(run.session, e.t)
		elseif e.type == "land" then
			local trick = run.Tricks.onLand(run.session, e.t, e.air)
			if trick then
				e.trick = trick
				run.lastActivity = e.t
				table.insert(run.landed, trick)
			end
		elseif e.type == "crash" then
			run.Tricks.onCrash(run.session)
		elseif e.type == "rejected" then
			run.rejected[e.reason] = (run.rejected[e.reason] or 0) + 1
		end
		table.insert(out, e)
	end
	if finite(s.t) then
		run.Tricks.tick(run.session, s.t)
	end
	return out
end

-- Fin de session : résumé et plan de récompense (nil si rien à récompenser).
-- plan = { rewardKey = "freestyle", quality = factor, result = "finish", txId } pour Progression.reportPlan.
function Validator.finishRun(run: any, now: number, userId: number): (any, any?)
	-- grind en cours ou en attente : clos avant le résumé
	for _, g in { run.grind, run.grindHold } do
		local out = {}
		grindClose(run, g, false, out)
		for _, e in out do
			if e.type == "grind" then
				local trick = run.Tricks.onGrind(run.session, e.t, e.duration, e.kind, Validator.grindPoints(run.cfg, e.duration, e.kind))
				if trick then
					table.insert(run.landed, trick)
				end
			elseif e.type == "rejected" then
				run.rejected[e.reason] = (run.rejected[e.reason] or 0) + 1
			end
		end
	end
	run.grind, run.grindHold = nil, nil
	local summary = run.Tricks.finish(run.session)
	summary.durationSec = math.max(0, now - run.startedAt)
	summary.startedAt = run.startedAt
	summary.rejected = run.rejected
	summary.discipline = run.discipline
	local fc = run.cfg.freestyle
	local suspicious = 0
	for reason, n in run.rejected do
		if reason ~= "undersampled" then
			suspicious += n
		end
	end
	summary.suspicious = suspicious
	if summary.durationSec < fc.minRunSeconds or summary.score < fc.minRewardScore then
		return summary, nil
	end
	return summary, {
		rewardKey = "freestyle",
		quality = summary.factor,
		result = "finish",
		txId = string.sub(string.format("freestyle:%s:%d", run.runId, userId), 1, 64),
	}
end

return Validator
