-- Banc de ressenti (noyau) : mesure hors ligne, déterministe, de ce que le joueur ressent sur les VRAIES pistes
-- (TrackKit + champ composite WorldField) avec la VRAIE physique (GlissePhysics) et la VRAIE chaîne de commandes
-- (GlisseInput : rampes clavier, zone morte, courbe, lissage). Utilisé par tools/banc_ressenti.luau (rapport complet)
-- et tests/glisse_ressenti.luau (garde-fous). Rien ici ne remplace un essai dans Studio : ce sont des joueurs simulés.
--
-- Déterminisme : générateur Park-Miller à graine fixe (comme tools/lib/simcore), aucun os.time / os.clock.
-- Terrain : le champ composite est échantillonné sur une grille de 1 stud (mémoïsée) puis interpolé (bilinéaire) ;
-- le terrain Roblox réel est voxélisé à 4 studs, la grille est donc plus fine que le jeu. Écart vérifié par test.
-- Limites : pas d'arbres, de filets ni d'autres joueurs (aucune chute « obstacle ») ; pilotes = lois de commande simples.
local TrackKit = require("../../src/ReplicatedStorage/Shared/TrackKit")
local WorldField = require("../../src/ReplicatedStorage/Shared/WorldField")
local Physics = require("../../src/ReplicatedStorage/Modules/Glisse/GlissePhysics")
local Input = require("../../src/ReplicatedStorage/Modules/Glisse/GlisseInput")
local Zones = require("../../src/ReplicatedStorage/Modules/Glisse/GlisseZones")
local Config = require("../../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Baseline = require("./feel_baseline")
local Terrain = require("../../tests/lib/Terrain")
local Entries = require("./world_entries")
local Registry = require("./track_registry")
local V = Terrain.V

local FB = {}
FB.DT = 1 / 60
FB.ROBLOX_GRAVITY = 196.2
FB.COLORS = { "green", "blue", "red", "black", "freeride", "snowpark" }
FB.COLOR_FR = { green = "verte", blue = "bleue", red = "rouge", black = "noire", freeride = "freeride", snowpark = "snowpark" }
FB.DISCIPLINES = { "ski", "snowboard" }

-- Configurations ---------------------------------------------------------------------------------------------------
local function deepCopy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local c = {}
	for k, x in v do
		c[k] = deepCopy(x)
	end
	return c
end
FB.deepCopy = deepCopy

local cfgCache: { [string]: any } = {}
-- "actuel" = GlisseConfig tel quel ; "origine" = GlisseConfig dont les tables de physique / commandes sont remplacées
-- EN ENTIER par l'instantané figé tools/lib/feel_baseline.luau (réglages d'avant le lot 1).
function FB.config(which: string): any
	if cfgCache[which] then
		return cfgCache[which]
	end
	local cfg
	if which == "actuel" then
		cfg = Config
	elseif which == "origine" then
		cfg = table.clone(Config)
		for k, t in Baseline do
			cfg[k] = deepCopy(t)
		end
		-- l'instantané d'origine décrit l'assistance par UNE valeur « pleine » interpolée depuis « sans aide » ;
		-- la physique lit maintenant un jeu par niveau : conversion exacte (light = mi-chemin, strong = pleine).
		local a = cfg.assist
		local neutral = { stabilityRecoverMult = 1, crashThresholdMult = 1, landYawMult = 1, airAutoAlign = 0, steerRampMult = 1, carveHelp = 0, airFlipAlign = 0 }
		local by = { off = {}, light = { speedCap = a.speedCap }, strong = { speedCap = a.speedCap } }
		for key, n in neutral do
			by.off[key] = n
			by.light[key] = n + (a[key] - n) * a.levels.light
			by.strong[key] = a[key]
		end
		a.byLevel = by
	else
		error("configuration inconnue : " .. tostring(which))
	end
	cfgCache[which] = cfg
	return cfg
end

-- Copie d'une configuration avec une autre gravité (ratio de flottement des sauts).
function FB.withGravity(cfg: any, gravity: number): any
	local c = table.clone(cfg)
	c.world = table.clone(cfg.world)
	c.world.gravity = gravity
	return c
end

-- Hasard reproductible (Park-Miller) ---------------------------------------------------------------------------------
function FB.rng(seed: number): any
	local state = seed % 2147483647
	if state <= 0 then
		state += 2147483646
	end
	local r = {}
	function r.next(): number
		state = (state * 48271) % 2147483647
		return state / 2147483647
	end
	function r.gauss(): number
		local u = math.max(r.next(), 1e-9)
		return math.sqrt(-2 * math.log(u)) * math.cos(2 * math.pi * r.next())
	end
	return r
end

-- Terrain réel : grille mémoïsée du champ composite ------------------------------------------------------------------
local worldEntries: { any }? = nil
local grid: { [number]: number } = {}
local NAN = 0 / 0

local function cell(ix: number, iz: number): number
	local key = (ix + 32768) * 65536 + (iz + 32768)
	local h = grid[key]
	if h == nil then
		if not worldEntries then
			worldEntries = Entries.build()
		end
		local v = WorldField.heightAt(worldEntries :: { any }, ix, iz)
		h = if v then v else NAN
		grid[key] = h
	end
	return h
end

-- Hauteur du massif en (x, z) : interpolation bilinéaire de la grille (NaN hors du massif).
function FB.height(x: number, z: number): number
	local fx, fz = math.floor(x), math.floor(z)
	local u, w = x - fx, z - fz
	local a, b = cell(fx, fz), cell(fx + 1, fz)
	local c, d = cell(fx, fz + 1), cell(fx + 1, fz + 1)
	return (a + (b - a) * u) * (1 - w) + (c + (d - c) * u) * w
end

function FB.exactHeight(x: number, z: number): number?
	if not worldEntries then
		worldEntries = Entries.build()
	end
	return (WorldField.heightAt(worldEntries :: { any }, x, z))
end

-- Environnement d'une piste : projection rapide (fenêtres glissantes de l'axe), neige des zones, courbure.
local WIN, MARGIN = 40, 50 -- échantillons de l'axe par fenêtre, marge de chaque côté
local envCache: { [string]: any } = {}

function FB.openTracks(): { any }
	local list = {}
	for _, t in ipairs(Registry.all()) do
		if not t.devOnly then
			table.insert(list, t)
		end
	end
	return list
end

function FB.env(track: any): any
	if envCache[track.id] then
		return envCache[track.id]
	end
	local prep = TrackKit.prepare(track, 2)
	local samples = prep.samples
	local windows = {}
	local count = math.ceil(#samples / WIN)
	for k = 0, count - 1 do
		local lo = math.max(1, k * WIN + 1 - MARGIN)
		local hi = math.min(#samples, (k + 1) * WIN + MARGIN)
		local w = table.clone(prep)
		w.samples = table.move(samples, lo, hi, 1, {})
		windows[k + 1] = w
	end
	local env = { track = track, prep = prep, windows = windows, hint = 0, s0 = samples[1].s }
	function env.pointAt(s: number): any
		return TrackKit.pointAt(prep, s)
	end
	function env.project(x: number, z: number): any
		local k = math.clamp(math.floor((env.hint - env.s0) / (WIN * prep.step)), 0, #windows - 1)
		return TrackKit.project(windows[k + 1], x, z)
	end
	-- neige : règles du jeu (GlisseZones.snowForZone) ; les zones sans règle (bosses, rochers) restent en neige de piste
	local zoneSnow = {}
	local hasZones = false
	for _, z in ipairs(track.zones or {}) do
		local snow = Zones.snowForZone(Config, z)
		if snow then
			zoneSnow[z] = snow
			hasZones = true
		end
	end
	function env.snowAt(pos: any): string
		if not hasZones then
			return "damee"
		end
		local pr = env.project(pos.X, pos.Z)
		local z = TrackKit.zoneAt(track, pr.s, pr.lateral)
		return (z and zoneSnow[z]) or "damee"
	end
	-- courbure de l'axe (1/studs) tous les 4 studs : angle entre les tangentes à s et s+12, divisé par l'arc (12 studs)
	local kappa, minR, minRs = {}, math.huge, 0
	for s = 0, prep.length, 4 do
		local c, d = TrackKit.pointAt(prep, s), TrackKit.pointAt(prep, s + 12)
		local ang = math.abs(math.asin(math.clamp(c.tx * d.tz - c.tz * d.tx, -1, 1)))
		kappa[#kappa + 1] = ang / 12
		if s <= prep.length - 12 and ang > 1e-6 and 12 / ang < minR then
			minR, minRs = 12 / ang, s
		end
	end
	env.kappa = kappa
	env.minRadius = minR
	env.minRadiusS = minRs
	function env.kappaMax(s0: number, s1: number): number
		local m = 0
		for i = math.max(1, math.floor(s0 / 4) + 1), math.min(#kappa, math.floor(s1 / 4) + 1) do
			if kappa[i] > m then
				m = kappa[i]
			end
		end
		return m
	end
	envCache[track.id] = env
	return env
end

-- Joueurs types -------------------------------------------------------------------------------------------------------
-- delay : retard de réaction (s) entre la décision et l'entrée brute ; tick : cadence de décision des touches (s) ;
-- cruise : vitesse visée (studs/s) ; look0 / lookT : regard (studs + s × vitesse) ; kh : taux de lacet voulu par radian
-- d'erreur de cap (1/s) : le pilote connaît à peu près l'autorité de virage de son équipement et dose sa commande en
-- conséquence (un joueur s'adapte au véhicule) ; overGain : sur-correction (le débutant demande trop) ; lead : part
-- du retard de réaction compensée par anticipation (le pilote arrête de tourner avant d'être aligné) ; latComfort : accélération latérale que le pilote accepte en courbe (studs/s²) -> vitesse cible en virage ;
-- sight : horizon (s) d'anticipation des courbes ; brakeMargin : dépassement de vitesse toléré avant de freiner ;
-- noise : bruit moteur sur la commande ; levels : couleurs « de son niveau ».
FB.PILOTS = {
	debutant = {
		device = "keyboard",
		assist = "strong",
		delay = 0.35,
		tick = 0.2,
		cruise = 38,
		look0 = 14,
		lookT = 0.35,
		kh = 1.8,
		overGain = 2.0,
		lead = 0.3,
		latComfort = 35,
		sight = 0.6,
		tuck = "push", -- appuie « avant » seulement à l'arrêt (poussée), jamais de recherche de vitesse
		brakeMargin = 12,
		brakeHeading = 0.6, -- freine aussi quand l'erreur de cap dépasse (rad)
		noise = 0.12,
		seeds = 5,
		levels = { green = true, blue = true },
	},
	moyen_off = {
		device = "keyboard",
		assist = "off",
		delay = 0.2,
		tick = 0.12,
		cruise = 60,
		look0 = 18,
		lookT = 0.4,
		kh = 2.0,
		overGain = 1,
		lead = 0.6,
		latComfort = 70,
		sight = 1.2,
		tuck = "straight",
		tuckMargin = 8,
		brakeMargin = 6,
		noise = 0.05,
		seeds = 3,
		levels = { green = true, blue = true, red = true },
	},
	moyen_light = {
		device = "keyboard",
		assist = "light",
		delay = 0.2,
		tick = 0.12,
		cruise = 60,
		look0 = 18,
		lookT = 0.4,
		kh = 2.0,
		overGain = 1,
		lead = 0.6,
		latComfort = 70,
		sight = 1.2,
		tuck = "straight",
		tuckMargin = 8,
		brakeMargin = 6,
		noise = 0.05,
		seeds = 3,
		levels = { green = true, blue = true, red = true },
	},
	expert = {
		device = "keyboard",
		assist = "off",
		delay = 0.1,
		tick = 0.06,
		cruise = math.huge,
		look0 = 22,
		lookT = 0.6,
		kh = 2.6,
		overGain = 1,
		lead = 0.9,
		latComfort = 120,
		sight = 2.0,
		tuck = "straight",
		tuckMargin = 2,
		brakeMargin = 0,
		brakeFactor = 1.12, -- freinage minimal : seulement au-delà de 112 % de la vitesse de virage
		noise = 0.02,
		seeds = 1,
		levels = { green = true, blue = true, red = true, black = true, freeride = true, snowpark = true },
	},
	tactile = {
		device = "touch",
		assist = "off",
		delay = 0.25,
		tick = 0,
		cruise = 60,
		look0 = 18,
		lookT = 0.4,
		kh = 2.0,
		overGain = 1,
		lead = 0.6,
		latComfort = 70,
		sight = 1.2,
		tuck = "straight",
		tuckMargin = 8,
		brakeMargin = 6,
		noise = 0.18, -- écart type du bruit de pouce sur l'axe du joystick
		quant = 1 / 6, -- quantification grossière du joystick
		overshoot = 1.3, -- dépassement (le pouce va trop loin)
		dropEvery = 3.0, -- un relâchement bref toutes les ~3 s
		dropTime = 0.12,
		seeds = 5,
		levels = { green = true, blue = true, red = true, black = true },
	},
}
FB.PILOTS.tactile_aide = table.clone(FB.PILOTS.tactile)
FB.PILOTS.tactile_aide.turnAssist = true
FB.PILOT_ORDER = { "debutant", "moyen_off", "moyen_light", "expert", "tactile", "tactile_aide" }

-- Descente d'une piste par un pilote ---------------------------------------------------------------------------------
-- Retourne time, finished, crashes (par cause), unfair (chutes sur la piste sans saut volontaire), offPiste / offPlayable
-- (fractions du temps), avgSpeed, maxSpeed, sPlateau (fraction de piste où 95 % de la vitesse max est atteinte),
-- ceilingShare (part du temps à plus de 90 % de la vitesse max), rmsHeading (tenue de cap, degrés),
-- airs (liste des vols), profile (vitesse tous les 10 studs), respawns, nan.
function FB.runTrack(cfg: any, track: any, discipline: string, pilotName: string, seed: number?, opts: any?): any
	local pilot = FB.PILOTS[pilotName]
	assert(pilot, "pilote inconnu : " .. tostring(pilotName))
	local env = FB.env(track)
	local prep = env.prep
	local b = track.bounds
	local rng = FB.rng((seed or 1) * 7919 + #track.id * 131 + #pilotName)
	env.hint = 0
	local sample = Terrain.fromHeight(cfg, FB.height, env.snowAt)
	local assist = (opts and opts.assist) or pilot.assist
	local ctx = Physics.newContext(cfg, V, discipline, assist)
	local inState = Input.new(cfg)
	inState.assist = Physics.assistLevel(cfg, assist)
	inState.turnAssist = pilot.turnAssist == true
	local p0 = TrackKit.pointAt(prep, 0)
	local g = sample(V.new(p0.x, p0.y + 1, p0.z))
	assert(g, "départ hors du sol : " .. track.id)
	local s = Physics.newState(ctx, g.position, Physics.yawOf(V.new(p0.tx, 0, p0.tz)))
	s.grounded, s.normal = true, g.normal

	local dt = FB.DT
	local delayN = math.max(0, math.floor(pilot.delay / dt + 0.5))
	local queue: { any } = {}
	local keyL, keyR, acc, tickT = false, false, 0, 0
	local braking = false
	local dropT, nextDrop = 0, (pilot.dropEvery or 0) * (0.5 + rng.next())
	local t, finished = 0, false
	local limit = math.max(240, track.avgTimeSec * 6)
	local crashes: { [string]: number } = {}
	local crashCount, unfair, respawns, nan = 0, 0, 0, 0
	local offPiste, offPlayable = 0, 0
	local maxSpeed, sum, n = 0, 0, 0
	local profile: { number } = {}
	local airs: { any } = {}
	local air: any = nil
	local lastS, lastLat = 0, 0
	local jumpFlip = false
	local headingSq = 0
	local prevErr, errRate = 0, 0
	local speeds: { number } = {}
	local disc = cfg.disciplines[discipline]

	while t < limit do
		local pr = env.project(s.pos.X, s.pos.Z)
		env.hint = pr.s
		lastS, lastLat = pr.s, pr.lateral
		local absLat = math.abs(pr.lateral)
		if absLat > b.pisteHalfWidth then
			offPiste += dt
		end
		if absLat > b.playableHalfWidth then
			offPlayable += dt
		end
		-- sortie franche de la zone jouable (ou plus de sol) : retour sur l'axe à l'arrêt, comme le recalage du jeu
		local ground = FB.height(s.pos.X, s.pos.Z)
		if absLat > b.playableHalfWidth + 25 or ground ~= ground or s.pos.Y < ground - 30 then
			local p = TrackKit.pointAt(prep, pr.s)
			local gg = sample(V.new(p.x, p.y + 1, p.z))
			if not gg then
				break
			end
			s = Physics.newState(ctx, gg.position, Physics.yawOf(V.new(p.tx, 0, p.tz)))
			s.grounded, s.normal = true, gg.normal
			respawns += 1
			air = nil
		end

		-- Décision du pilote (état courant) ----------------------------------------------------------------------
		local look = pilot.look0 + s.speed * pilot.lookT
		local ahead = TrackKit.pointAt(prep, pr.s + look)
		local desired = Physics.yawOf(V.new(ahead.x - s.pos.X, 0, ahead.z - s.pos.Z))
		local err = Physics.wrapAngle(s.yaw - desired)
		local authority = math.min(disc.maxYawRate, disc.maxLatAccel * disc.carveLatAccelBonus / math.max(s.speed, cfg.world.turnSpeedFloor))
		-- anticipation : erreur de cap prédite à l'issue du retard de réaction (dérivée filtrée de l'erreur)
		local dErr = Physics.wrapAngle(err - prevErr) / dt
		prevErr = err
		errRate += (dErr - errRate) * math.min(1, dt / 0.1)
		local errPred = err + errRate * (pilot.delay + 0.1) * pilot.lead
		local cmd = math.clamp(errPred * pilot.kh * pilot.overGain / authority + rng.gauss() * pilot.noise, -1, 1)
		headingSq += err * err
		local kmax = env.kappaMax(pr.s, pr.s + math.max(30, s.speed * pilot.sight))
		local vTurn = if kmax > 1e-6 then math.sqrt(pilot.latComfort / kmax) else math.huge
		local vTarget = math.min(pilot.cruise, vTurn)
		local wantTuck = false
		if pilot.tuck == "push" then
			wantTuck = s.speed < 12
		else
			wantTuck = s.speed < vTarget - pilot.tuckMargin and math.abs(cmd) < 0.3
		end
		local brakeAt = vTarget * (pilot.brakeFactor or 1) + pilot.brakeMargin
		if braking then
			braking = s.speed > vTarget
		else
			braking = s.speed > brakeAt or (pilot.brakeHeading ~= nil and math.abs(err) > pilot.brakeHeading and s.speed > 20)
		end

		-- Entrée brute du périphérique ---------------------------------------------------------------------------
		local raw: any
		if pilot.device == "keyboard" then
			-- touches : décision à la cadence du pilote, modulation par tapotements (sigma-delta) : le rapport
			-- cyclique suit |commande| ; un débutant (cadence lente) tient donc ses touches longtemps
			tickT -= dt
			if tickT <= 0 then
				tickT = pilot.tick
				acc += math.min(1, math.abs(cmd))
				local press = false
				if acc >= 0.5 and math.abs(cmd) > 0.08 then
					press = true
					acc -= 1
				end
				keyL, keyR = press and cmd < 0, press and cmd > 0
			end
			raw = { left = keyL, right = keyR, up = wantTuck and not braking, down = braking, source = "keyboard" }
		else
			local x = cmd * (pilot.overshoot or 1)
			local y = if braking then -0.9 elseif wantTuck then 0.85 else 0
			x += rng.gauss() * pilot.noise * 0.5
			y += rng.gauss() * pilot.noise * 0.5
			if pilot.quant then
				x = math.floor(x / pilot.quant + 0.5) * pilot.quant
				y = math.floor(y / pilot.quant + 0.5) * pilot.quant
			end
			local m = math.sqrt(x * x + y * y)
			if m > 1 then
				x, y = x / m, y / m
			end
			if pilot.dropEvery then
				nextDrop -= dt
				if nextDrop <= 0 then
					dropT = pilot.dropTime
					nextDrop = pilot.dropEvery * (0.5 + rng.next())
				end
				if dropT > 0 then
					dropT -= dt
					x, y = 0, 0
				end
			end
			raw = { stickX = x, stickY = y, source = "touch" }
		end
		-- retard de réaction : l'entrée appliquée est celle décidée `delay` secondes plus tôt
		table.insert(queue, raw)
		local applied = if #queue > delayN then table.remove(queue, 1) else { source = raw.source }
		if s.crashed then
			-- se relever : appuis répétés sur saut (un nouvel appui est exigé)
			jumpFlip = not jumpFlip
			applied = { jump = jumpFlip, source = raw.source }
		end
		local inp = Input.update(inState, applied, dt)
		if opts and opts.trace then
			opts.trace(t, pr, s, { err = err, cmd = cmd, vTarget = vTarget, braking = braking, tuck = wantTuck, inp = inp })
		end

		local wasCrashed = s.crashed
		for _, e in Physics.step(ctx, s, inp, sample, dt) do
			if e.type == "crash" then
				crashCount += 1
				crashes[e.reason] = (crashes[e.reason] or 0) + 1
				-- injuste : le pilote était sur la piste (aucun obstacle, aucun saut volontaire dans ce banc)
				if absLat <= b.pisteHalfWidth + 2 then
					unfair += 1
				end
				air = nil
			elseif e.type == "takeoff" then
				air = { s = pr.s, x = s.pos.X, z = s.pos.Z, maxHeight = 0, speed = e.speed }
			elseif e.type == "land" and air then
				air.airTime = e.airTime
				air.impact = e.impact
				air.distance = math.sqrt((s.pos.X - air.x) ^ 2 + (s.pos.Z - air.z) ^ 2)
				table.insert(airs, air)
				air = nil
			elseif e.type == "nan_recovered" then
				nan += 1
			end
		end
		if air and not s.grounded then
			local gh = FB.height(s.pos.X, s.pos.Z)
			if gh == gh then
				air.maxHeight = math.max(air.maxHeight, s.pos.Y - gh)
			end
		end
		t += dt
		if not wasCrashed then
			maxSpeed = math.max(maxSpeed, s.speed)
		end
		sum += s.speed
		n += 1
		speeds[n] = s.speed
		local bin = math.floor(math.max(pr.s, 0) / 10) + 1
		profile[bin] = s.speed
		if pr.s >= prep.length then
			finished = true
			break
		end
	end
	-- fraction de la piste où la vitesse atteint 95 % de son maximum (plafond atteint tôt = fin de piste monotone)
	local bins = math.floor(prep.length / 10)
	local sPlateau = 1
	for i = 1, bins do
		if (profile[i] or 0) >= 0.95 * maxSpeed then
			sPlateau = i / math.max(bins, 1)
			break
		end
	end
	-- part du temps passée à plus de 90 % de la vitesse max de la descente (« au plafond »)
	local atCeiling = 0
	for i = 1, n do
		if speeds[i] >= 0.9 * maxSpeed then
			atCeiling += 1
		end
	end
	return {
		time = t,
		finished = finished,
		ceilingShare = atCeiling / math.max(n, 1),
		crashCount = crashCount,
		crashes = crashes,
		unfair = unfair,
		respawns = respawns,
		nan = nan,
		offPiste = offPiste / math.max(t, dt),
		offPlayable = offPlayable / math.max(t, dt),
		avgSpeed = sum / math.max(n, 1),
		maxSpeed = maxSpeed,
		sPlateau = sPlateau,
		rmsHeading = math.deg(math.sqrt(headingSq / math.max(n, 1))),
		airs = airs,
		profile = profile,
		progress = lastS / prep.length,
		lastLateral = lastLat,
		length = prep.length,
	}
end

-- Mesures élémentaires sur pente plane -----------------------------------------------------------------------------------
local function slopeState(cfg: any, discipline: string, deg: number, snow: string?, assist: any, v0: number?): (any, any, any)
	local sample = Terrain.slope(cfg, deg, snow)
	local ctx = Physics.newContext(cfg, V, discipline, assist or "off")
	local g = sample(V.new(0, 0, 0))
	local s = Physics.newState(ctx, g.position, 0)
	s.grounded, s.normal = true, g.normal
	if v0 and v0 > 0 then
		local tn = math.tan(math.rad(deg))
		local dir = V.new(0, -tn, -1)
		s.vel = dir * (v0 / dir.Magnitude)
		s.speed = v0
	end
	return ctx, s, sample
end

-- Schuss depuis l'arrêt (recherche de vitesse tenue, virage nul). t30 / t75 : temps pour atteindre 30 / 75 studs/s
-- (nil si jamais atteint en `duration` s) ; vEnd : vitesse à la fin ; series : { t, v } toutes les 0,1 s.
function FB.schuss(cfg: any, discipline: string, deg: number, opts: any?): any
	local o = opts or {}
	local ctx, s, sample = slopeState(cfg, discipline, deg, o.snow, o.assist)
	local tuck = if o.tuck == nil then 1 else o.tuck
	local duration = o.duration or 20
	local t30, t75
	local series = {}
	local t = 0
	local nextRec = 0
	while t < duration do
		Physics.step(ctx, s, { steer = 0, tuck = tuck, brake = 0, jump = false }, sample, FB.DT)
		t += FB.DT
		if not t30 and s.speed >= 30 then
			t30 = t
		end
		if not t75 and s.speed >= 0.6 * cfg.world.maxSpeed then
			t75 = t
		end
		if t >= nextRec then
			table.insert(series, { t, s.speed })
			nextRec += 0.1
		end
	end
	return { t30 = t30, t75 = t75, vEnd = s.speed, series = series }
end

-- Rayon de virage en régime établi à vitesse imposée (sol plat, vitesse renormalisée à chaque pas).
-- Retourne radius (studs), yawRate (rad/s), latAccel (studs/s²), carving.
function FB.turnRadius(cfg: any, discipline: string, speed: number, steer: number, opts: any?): any
	local o = opts or {}
	local ctx, s, sample = slopeState(cfg, discipline, 0, o.snow, o.assist, speed)
	local inp = { steer = steer, tuck = o.tuck or 0, brake = 0, jump = false }
	local t, h0, t0 = 0, 0, 0
	local total, prev = 0, Physics.yawOf(s.vel)
	while t < 1.4 do
		Physics.step(ctx, s, inp, sample, FB.DT)
		local m = s.vel.Magnitude
		if m > 1e-6 then
			s.vel = s.vel * (speed / m)
		end
		t += FB.DT
		local h = Physics.yawOf(s.vel)
		total += Physics.wrapAngle(h - prev)
		prev = h
		if t0 == 0 and t >= 0.9 then
			t0, h0 = t, total
		end
	end
	local rate = math.abs(total - h0) / (t - t0)
	return { radius = if rate > 1e-6 then speed / rate else math.huge, yawRate = rate, latAccel = speed * rate, carving = s.carving }
end

local function rawFor(device: string, dir: number): any
	if device == "keyboard" then
		return { left = dir < 0, right = dir > 0, source = "keyboard" }
	end
	return { stickX = dir, stickY = 0, source = device }
end

-- Réponse du braquage : entrée BRUTE à fond (touche ou joystick) à t = 0 -> GlisseInput -> lacet, vitesse imposée.
-- t50 / t90 : temps pour atteindre 50 / 90 % du taux de lacet établi ; t10deg / t45deg : temps pour tourner de 10° / 45° ;
-- reversal : après 1,5 s à fond d'un côté, temps pour que le lacet s'annule (t0) puis atteigne 90 % de l'autre côté (t90).
function FB.steerResponse(cfg: any, discipline: string, device: string, speed: number, opts: any?): any
	local o = opts or {}
	local ctx, s, sample = slopeState(cfg, discipline, 0, nil, o.assist, speed)
	local inState = Input.new(cfg)
	inState.assist = Physics.assistLevel(cfg, o.assist or "off")
	inState.turnAssist = o.turnAssist == true
	local series = {}
	local function run(dir: number, duration: number, t0: number): { any }
		local out = {}
		local t = 0
		while t < duration do
			local inp = Input.update(inState, rawFor(device, dir), FB.DT)
			Physics.step(ctx, s, inp, sample, FB.DT)
			local m = s.vel.Magnitude
			if m > 1e-6 then
				s.vel = s.vel * (speed / m)
			end
			t += FB.DT
			table.insert(out, { t, s.yawRate, s.yaw })
			table.insert(series, { t0 + t, -s.yawRate })
		end
		return out
	end
	local first = run(1, 1.5, 0)
	local steady = math.abs(first[#first][2])
	local res: any = { steady = steady, series = series }
	local turned = 0
	for _, r in first do
		local a = math.abs(r[2])
		if not res.t50 and a >= 0.5 * steady then
			res.t50 = r[1]
		end
		if not res.t90 and a >= 0.9 * steady then
			res.t90 = r[1]
		end
		turned += a * FB.DT
		if not res.t10deg and turned >= math.rad(10) then
			res.t10deg = r[1]
		end
		if not res.t45deg and turned >= math.rad(45) then
			res.t45deg = r[1]
		end
	end
	local second = run(-1, 1.5, 1.5)
	-- le régime établi de l'autre côté peut différer (planche : carre pointes / talons) : on se réfère au sien
	local steadyBack = math.abs(second[#second][2])
	local rev: any = { steady = steadyBack }
	for _, r in second do
		-- à droite à fond : lacet négatif ; inversion : lacet positif
		if not rev.t0 and r[2] >= 0 then
			rev.t0 = r[1]
		end
		if not rev.t90 and r[2] >= 0.9 * steadyBack then
			rev.t90 = r[1]
		end
	end
	res.reversal = rev
	return res
end

-- Arrêt : frein tenu (touche clavier, donc avec sa rampe) depuis v0 sur une pente. Retourne stopped, time, distance,
-- minSpeed (vitesse la plus basse atteinte si pas d'arrêt), crashed.
function FB.stop(cfg: any, discipline: string, v0: number, deg: number, snow: string?, opts: any?): any
	local o = opts or {}
	local ctx, s, sample = slopeState(cfg, discipline, deg, snow, o.assist, v0)
	local inState = Input.new(cfg)
	local t, d0, minSpeed = 0, s.distance, v0
	local crashed = false
	local series = {}
	while t < 12 do
		local inp = Input.update(inState, { down = true, source = "keyboard" }, FB.DT)
		for _, e in Physics.step(ctx, s, inp, sample, FB.DT) do
			if e.type == "crash" then
				crashed = true
			end
		end
		t += FB.DT
		minSpeed = math.min(minSpeed, s.speed)
		table.insert(series, { t, s.speed })
		if s.speed < 1 then
			return { stopped = true, time = t, distance = s.distance - d0, minSpeed = minSpeed, crashed = crashed, series = series }
		end
	end
	return { stopped = false, time = t, distance = s.distance - d0, minSpeed = minSpeed, crashed = crashed, series = series }
end

-- Ollie sur pente (charge 0 = mini, 1 = à fond) à vitesse v0 : temps de vol, hauteur max au-dessus du sol, distance,
-- impact, chute éventuelle ; floatRatio = temps de vol / temps de vol du même saut sous la gravité Roblox (196,2).
function FB.ollie(cfg: any, discipline: string, charge: number, v0: number, deg: number): any
	local function jump(c: any): any
		local ctx, s, sample = slopeState(c, discipline, deg, nil, "off", v0)
		local disc = c.disciplines[discipline]
		local hold = math.max(1, math.floor(charge * disc.jumpChargeTime / FB.DT + 0.5))
		local res: any = { airTime = 0, maxHeight = 0, distance = 0, impact = 0, crashed = false, landed = false }
		local tn = math.tan(math.rad(deg))
		local startZ: number? = nil
		for i = 1, 600 do
			local events = Physics.step(ctx, s, { steer = 0, tuck = 0, brake = 0, jump = i <= hold }, sample, FB.DT)
			for _, e in events do
				if e.type == "takeoff" and not startZ then
					startZ = s.pos.Z
				elseif e.type == "land" and startZ then
					res.airTime, res.impact, res.landed = e.airTime, e.impact, true
					res.distance = math.abs(s.pos.Z - startZ) / math.cos(math.rad(deg))
				elseif e.type == "crash" then
					res.crashed = true
				end
			end
			if startZ and not s.grounded then
				res.maxHeight = math.max(res.maxHeight, (s.pos.Y - tn * s.pos.Z) * math.cos(math.rad(deg)))
			end
			if res.landed or res.crashed then
				break
			end
		end
		return res
	end
	local res = jump(cfg)
	local ref = jump(FB.withGravity(cfg, FB.ROBLOX_GRAVITY))
	res.floatRatio = if ref.airTime > 0 then res.airTime / ref.airTime else 0
	return res
end

-- Agrégats ----------------------------------------------------------------------------------------------------------------
-- Toutes les graines d'un pilote sur une piste : moyenne et pire cas.
function FB.runPilot(cfg: any, track: any, discipline: string, pilotName: string, seeds: number?): any
	local pilot = FB.PILOTS[pilotName]
	local count = seeds or pilot.seeds
	local agg: any = {
		runs = count,
		time = 0,
		worstTime = 0,
		finished = 0,
		crashes = 0,
		worstCrashes = 0,
		unfair = 0,
		respawns = 0,
		nan = 0,
		offPiste = 0,
		worstOffPiste = 0,
		offPlayable = 0,
		avgSpeed = 0,
		maxSpeed = 0,
		sPlateau = 0,
		rmsHeading = 0,
		ceilingShare = 0,
		reasons = {},
		airs = {},
		profile = nil,
	}
	for seed = 1, count do
		local r = FB.runTrack(cfg, track, discipline, pilotName, seed)
		agg.time += r.time / count
		agg.worstTime = math.max(agg.worstTime, r.time)
		agg.finished += if r.finished then 1 else 0
		agg.crashes += r.crashCount / count
		agg.worstCrashes = math.max(agg.worstCrashes, r.crashCount)
		agg.unfair += r.unfair / count
		agg.respawns += r.respawns / count
		agg.nan += r.nan
		agg.offPiste += r.offPiste / count
		agg.worstOffPiste = math.max(agg.worstOffPiste, r.offPiste)
		agg.offPlayable += r.offPlayable / count
		agg.avgSpeed += r.avgSpeed / count
		agg.maxSpeed = math.max(agg.maxSpeed, r.maxSpeed)
		agg.sPlateau += r.sPlateau / count
		agg.rmsHeading += r.rmsHeading / count
		agg.ceilingShare += r.ceilingShare / count
		for reason, c in r.crashes do
			agg.reasons[reason] = (agg.reasons[reason] or 0) + c
		end
		for _, a in r.airs do
			table.insert(agg.airs, a)
		end
		if seed == 1 then
			agg.profile = r.profile
		end
	end
	agg.finishRate = agg.finished / count
	return agg
end

return FB
