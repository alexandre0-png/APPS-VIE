--!strict
-- Shared/PerfKit : logique PURE de performance client (testée sous Lune par tests/perf_client.luau, aucune instance Roblox).
--  - plafonds par qualité (forêt, LOD), estimation de triangles ;
--  - planificateur de création à budget de temps (ms par image) ;
--  - adaptation automatique de la qualité (p10 des fps, hystérésis, blocage doublé, anti-oscillation) ;
--  - sonde de diagnostic (compteurs par système) et format de ligne [PerfSys].
-- NON MESURÉ EN STUDIO : les seuils sont des plafonds de travail, pas des temps garantis.
local PerfKit = {}

local FIELDS = { "parts", "meshes", "tris", "lights", "emitters", "particles", "frameMs", "created" }
PerfKit.Fields = FIELDS

function PerfKit.clampQuality(q: any): number
	if type(q) ~= "number" or q ~= q then
		return 4
	end
	return math.clamp(math.floor(q + 0.5), 1, 4)
end

-- Plafonds de la forêt pour une qualité. `mobile` borne en plus par les plafonds mobiles de WorldLife.Forest ; q4 ne dépasse jamais les valeurs historiques.
function PerfKit.forestCaps(budget: any, quality: any, mobile: boolean, worldForest: any): any
	local src = budget.Forest[PerfKit.clampQuality(quality)]
	local caps = table.clone(src)
	caps.radius = math.min(src.radius, worldForest.radius.pc)
	caps.maxItems = math.min(src.maxItems, worldForest.maxItems.pc)
	if mobile then
		caps.radius = math.min(caps.radius, worldForest.radius.mobile)
		caps.maxItems = math.min(caps.maxItems, worldForest.maxItems.mobile)
		caps.density = math.min(caps.density, worldForest.mobileQuality)
	end
	return caps
end

-- Configuration de LOD au format attendu par ForestPlan.modelFor (cfg.lod, cfg.hasLod).
function PerfKit.forestLodCfg(caps: any, forestCfg: any): any
	return { lod = { lod1 = caps.lod1, lod2 = caps.lod2, cull = caps.radius + 64 }, hasLod = forestCfg.hasLod }
end

-- Bande de détail d'un bloc (1 = LOD0, 2 = LOD1, 3 = LOD2, 4 = hors rayon) : sert à reconstruire un bloc dont le niveau a changé.
function PerfKit.band(caps: any, dist: number): number
	if dist > caps.radius + 64 then
		return 4
	elseif dist > caps.lod2 then
		return 3
	elseif dist > caps.lod1 then
		return 2
	end
	return 1
end

-- Triangles estimés d'un modèle (par nom) ; défaut selon le suffixe _LOD1 / _LOD2.
function PerfKit.trisOf(budget: any, name: string): number
	local t = budget.Tris[name]
	if t then
		return t
	end
	local d = budget.DefaultTris
	if string.sub(name, -5) == "_LOD2" then
		return d.mesh_lod2
	elseif string.sub(name, -5) == "_LOD1" then
		return d.mesh_lod1
	end
	return d.mesh
end

function PerfKit.isLod0(name: string): boolean
	local suffix = string.sub(name, -5)
	return suffix ~= "_LOD1" and suffix ~= "_LOD2"
end

-- Percentile p (0..1) par interpolation basse (p = 0.1 : p10). Liste vide = nil.
function PerfKit.percentile(values: { number }, p: number): number?
	local n = #values
	if n == 0 then
		return nil
	end
	local sorted = table.clone(values)
	table.sort(sorted)
	local idx = math.clamp(math.floor(p * (n - 1) + 0.5) + 1, 1, n)
	return sorted[idx]
end

-- Registre des blocs vivants : totaux d'éléments, de triangles estimés et de LOD0 ; retirer un bloc l'enlève exactement une fois (jamais négatif).
function PerfKit.newLedger(): any
	local ledger = { items = 0, tris = 0, lod0 = 0, count = 0, entries = {} :: { [string]: { items: number, tris: number, lod0: number } } }
	function ledger.remove(key: string): boolean
		local e = ledger.entries[key]
		if not e then
			return false
		end
		ledger.entries[key] = nil
		ledger.items -= e.items
		ledger.tris -= e.tris
		ledger.lod0 -= e.lod0
		ledger.count -= 1
		return true
	end
	function ledger.add(key: string, items: number, tris: number, lod0: number)
		ledger.remove(key) -- un bloc reconstruit remplace l'ancien
		ledger.entries[key] = { items = items, tris = tris, lod0 = lod0 }
		ledger.items += items
		ledger.tris += tris
		ledger.lod0 += lod0
		ledger.count += 1
	end
	return ledger
end

-- Plafond atteint pour (éléments, triangles) ?
function PerfKit.atCap(caps: any, items: number, tris: number): boolean
	return items >= caps.maxItems or tris >= caps.maxTris
end

----------------------------------------------------------------------------------------------------
-- Planificateur à budget de temps : traite des éléments tant que le budget (ms) de l'image n'est pas épuisé, au moins un par appel
-- (garantie de progression). `clock` renvoie des secondes (os.clock ou horloge factice).
function PerfKit.newBudget(ms: number, clock: () -> number): any
	return { limit = math.max(ms, 0) / 1000, clock = clock, t0 = clock() }
end

function PerfKit.budgetBegin(b: any)
	b.t0 = b.clock()
end

function PerfKit.budgetExhausted(b: any): boolean
	return b.clock() - b.t0 >= b.limit
end

-- Traite list[i..] avec fn jusqu'à épuisement du budget ; renvoie le prochain indice (> #list = terminé).
function PerfKit.drain(list: { any }, i: number, b: any, fn: (any) -> ()): number
	PerfKit.budgetBegin(b)
	while i <= #list do
		fn(list[i])
		i += 1
		if PerfKit.budgetExhausted(b) then
			break
		end
	end
	return i
end

----------------------------------------------------------------------------------------------------
-- Adaptation automatique de la qualité.
-- État : cap (qualité effective maximale), base (réglage du joueur). autoFrame est appelé à chaque image avec dt ; renvoie (événement, cap).
function PerfKit.newAuto(cfg: any, base: number): any
	return {
		cfg = cfg,
		base = PerfKit.clampQuality(base),
		cap = PerfKit.clampQuality(base),
		t = 0,
		acc = 0,
		frames = 0,
		samples = {}, -- { t = number, fps = number }
		lastChange = 0,
		noRaiseUntil = 0,
		hold = cfg.holdStartSec,
		changes = 0,
	}
end

local function windowFps(state: any, seconds: number): ({ number }, boolean)
	local cfg = state.cfg
	local out = {}
	local from = state.t - seconds
	for _, s in ipairs(state.samples) do
		if s.t >= from then
			table.insert(out, s.fps)
		end
	end
	-- fenêtre couverte à 80 % au moins (jamais de décision sur quelques échantillons)
	local enough = #out >= math.floor(seconds / cfg.sampleSec * 0.8)
	return out, enough
end

local function prune(state: any)
	local keep = math.max(state.cfg.raiseAfterSec, state.cfg.windowSec) + 5
	local from = state.t - keep
	local i = 1
	while state.samples[i] and state.samples[i].t < from do
		i += 1
	end
	if i > 1 then
		state.samples = table.move(state.samples, i, #state.samples, 1, {})
	end
end

-- Réglage du joueur modifié : jamais au-dessus de sa demande ; s'il monte, la limite automatique est levée (le joueur décide).
function PerfKit.autoSetBase(state: any, base: number): number
	local b = PerfKit.clampQuality(base)
	if b == state.base then
		return state.cap
	end
	local raised = b > state.base
	state.base = b
	if raised then
		state.cap = b
	else
		state.cap = math.min(state.cap, b)
	end
	state.lastChange = state.t
	state.samples = {}
	return state.cap
end

-- paused : fenêtre inactive / chargement : l'image n'est pas comptée. Les dt > 1 s sont ignorés (gel de l'onglet).
function PerfKit.autoFrame(state: any, dt: number, paused: boolean): (string?, number)
	local cfg = state.cfg
	state.t += dt
	if paused or dt > 1 or dt <= 0 then
		state.acc, state.frames = 0, 0
		return nil, state.cap
	end
	state.acc += dt
	state.frames += 1
	if state.acc < cfg.sampleSec then
		return nil, state.cap
	end
	local fps = state.frames / state.acc
	state.acc, state.frames = 0, 0
	table.insert(state.samples, { t = state.t, fps = fps })
	prune(state)
	if state.t < cfg.warmupSec then
		return nil, state.cap
	end
	-- baisse : p10 sur la fenêtre courte sous le seuil
	if state.cap > cfg.minQuality and state.t - state.lastChange >= cfg.windowSec then
		local w, enough = windowFps(state, cfg.windowSec)
		local p10 = PerfKit.percentile(w, 0.1)
		if enough and p10 and p10 < cfg.lowFps then
			state.cap -= 1
			state.lastChange = state.t
			state.noRaiseUntil = state.t + state.hold
			state.hold = math.min(state.hold * 2, cfg.holdMaxSec)
			state.samples = {}
			state.changes += 1
			return "down", state.cap
		end
	end
	-- remontée : stable depuis raiseAfterSec, hors blocage, p10 sur toute la période >= seuil
	if state.cap < state.base and state.t - state.lastChange >= cfg.raiseAfterSec and state.t >= state.noRaiseUntil then
		local w, enough = windowFps(state, cfg.raiseAfterSec)
		local p10 = PerfKit.percentile(w, 0.1)
		if enough and p10 and p10 >= cfg.raiseFps then
			state.cap += 1
			state.lastChange = state.t
			state.samples = {}
			state.changes += 1
			return "up", state.cap
		end
	end
	return nil, state.cap
end

-- Qualité effective = min(réglage du joueur, limite automatique).
function PerfKit.effectiveQuality(base: any, cap: any): number
	return math.min(PerfKit.clampQuality(base), PerfKit.clampQuality(cap))
end

----------------------------------------------------------------------------------------------------
-- Sonde de diagnostic : temps par système (os.clock autour des boucles), éléments créés, jauges. Inerte tant que `enabled` est faux
-- (un test de booléen par appel, aucune horloge lue).
function PerfKit.newProbe(clock: () -> number): any
	local probe = { enabled = false, clock = clock }
	local frameSec: { [string]: number } = {}
	local created: { [string]: number } = {}
	local gauges: { [string]: { [string]: number } } = {}

	function probe.start(): number
		if not probe.enabled then
			return 0
		end
		return clock()
	end

	function probe.stop(sys: string, t0: number)
		if not probe.enabled or t0 == 0 then
			return
		end
		frameSec[sys] = (frameSec[sys] or 0) + (clock() - t0)
	end

	function probe.created(sys: string, n: number)
		if probe.enabled then
			created[sys] = (created[sys] or 0) + n
		end
	end

	function probe.gauge(sys: string, field: string, value: number)
		if probe.enabled then
			local g = gauges[sys]
			if not g then
				g = {}
				gauges[sys] = g
			end
			g[field] = value
		end
	end

	-- Relevé et remise à zéro des cumuls : frameMs = temps cumulé / nombre d images (ms moyennes par image).
	function probe.drain(frames: number): { [string]: { [string]: number } }
		local out: { [string]: { [string]: number } } = {}
		local function row(sys: string)
			local r = out[sys]
			if not r then
				r = {}
				out[sys] = r
			end
			return r
		end
		for sys, g in pairs(gauges) do
			local r = row(sys)
			for f, v in pairs(g) do
				r[f] = v
			end
		end
		for sys, s in pairs(frameSec) do
			row(sys).frameMs = if frames > 0 then s * 1000 / frames else 0 -- ms moyennes par image
		end
		for sys, n in pairs(created) do
			row(sys).created = n
		end
		table.clear(frameSec)
		table.clear(created)
		return out
	end

	return probe
end

-- Ligne unique [PerfSys] : `[PerfSys] t=<s> sys=<nom> parts=.. meshes=.. tris=.. lights=.. emitters=.. frameMs=.. created=..`
function PerfKit.formatLine(t: number, sys: string, row: { [string]: number }): string
	local parts = { "[PerfSys]", string.format("t=%d", math.floor(t)), "sys=" .. sys }
	for _, f in ipairs(FIELDS) do
		local v = row[f] or 0
		if f == "frameMs" then
			table.insert(parts, string.format("%s=%.2f", f, v))
		else
			table.insert(parts, string.format("%s=%d", f, math.floor(v + 0.5)))
		end
	end
	return table.concat(parts, " ")
end

-- Ligne de synthèse (même préfixe) : mémoire Lua / totale / graphique, fps (moyenne, p10, p50, p90), qualité de base et limite automatique.
function PerfKit.formatSummary(t: number, m: { [string]: number }): string
	return string.format(
		"[PerfSys] t=%d sys=_total luaMb=%.1f totalMb=%.0f gfxMeshMb=%.0f gfxTexMb=%.0f fps=%.1f p10=%.1f p50=%.1f p90=%.1f quality=%d cap=%d",
		math.floor(t),
		m.luaMb or 0,
		m.totalMb or 0,
		m.gfxMeshMb or 0,
		m.gfxTexMb or 0,
		m.fps or 0,
		m.p10 or 0,
		m.p50 or 0,
		m.p90 or 0,
		m.quality or 0,
		m.cap or 0
	)
end

return PerfKit
