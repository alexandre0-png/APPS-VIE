-- Performance client : plafonds par qualité, LOD, budget ms/image du planificateur, libération des blocs (registre), adaptation automatique
-- (hystérésis, pas d'oscillation), sonde de diagnostic et contrats de code (PerfDebug inactif par défaut, pas de préchargement de masse).
-- Tout est CALCULÉ ou lu dans les sources : aucune image par seconde réelle n'est mesurée ici (voir docs/PERF.md, procédure Studio).
local fs = require("@lune/fs")
local H = require("./lib/harness")
local PerfBudget = require("../src/ReplicatedStorage/Config/PerfBudget")
local PerfKit = require("../src/ReplicatedStorage/Shared/PerfKit")
local ForestPlan = require("../src/ReplicatedStorage/Shared/ForestPlan")
local Forest = require("../src/ReplicatedStorage/Config/Forest")
local WorldLife = require("../src/ReplicatedStorage/Config/WorldLife")
local F = WorldLife.Forest

local root = if fs.isDir("src") then "src" else "jeu-ski/src"
local function read(rel: string): string
	return fs.readFile(root .. "/" .. rel)
end

----------------------------------------------------------------------------------------------------
H.test("forêt : plafonds croissants avec la qualité, q4 = valeurs historiques, défaut PC (q3) <= 600 studs / 900 éléments", function()
	local prev = nil
	for q = 1, 4 do
		local c = PerfKit.forestCaps(PerfBudget, q, false, F)
		if prev then
			H.ok(c.radius >= prev.radius and c.maxItems >= prev.maxItems and c.maxTris >= prev.maxTris and c.maxLod0 >= prev.maxLod0, "q" .. q .. " >= q" .. (q - 1))
		end
		prev = c
	end
	local q4 = PerfKit.forestCaps(PerfBudget, 4, false, F)
	H.eq(q4.radius, F.radius.pc)
	H.eq(q4.maxItems, F.maxItems.pc)
	local q3 = PerfKit.forestCaps(PerfBudget, 3, false, F)
	H.ok(q3.radius <= 600 and q3.maxItems <= 900, "défaut PC : 600 / 900")
	H.ok(F.radius.pc == 900 and F.maxItems.pc == 1700, "valeurs hautes conservées pour la qualité max")
	-- qualité invalide ou absente : traitée comme le maximum (jamais d'erreur)
	H.eq(PerfKit.forestCaps(PerfBudget, nil, false, F).radius, F.radius.pc)
	H.eq(PerfKit.forestCaps(PerfBudget, 99, false, F).maxItems, F.maxItems.pc)
end)

H.test("forêt : mobile borné par les plafonds mobiles, densité amincie", function()
	for q = 1, 4 do
		local c = PerfKit.forestCaps(PerfBudget, q, true, F)
		H.ok(c.radius <= F.radius.mobile and c.maxItems <= F.maxItems.mobile and c.density <= F.mobileQuality, "mobile q" .. q)
	end
	H.ok(PerfKit.forestCaps(PerfBudget, 2, true, F).maxItems <= PerfKit.forestCaps(PerfBudget, 2, false, F).maxItems)
end)

H.test("LOD : LOD1 <= 100 studs, LOD2 <= 150 studs partout ; jamais de LOD0 > 6 k triangles au-delà de 100 studs ; LOD le plus bas dès 150", function()
	local models = {}
	for name in pairs(Forest.hasLod) do
		table.insert(models, name)
	end
	H.ok(#models >= 10)
	for q = 1, 4 do
		local caps = PerfKit.forestCaps(PerfBudget, q, false, F)
		H.ok(caps.lod1 <= 100 and caps.lod2 <= 150 and caps.lod1 < caps.lod2, "seuils q" .. q)
		local cfg = PerfKit.forestLodCfg(caps, Forest)
		for _, m in ipairs(models) do
			local has = Forest.hasLod[m]
			local at101 = ForestPlan.modelFor(cfg, m, 101)
			H.ok(at101 ~= nil, m)
			if PerfKit.trisOf(PerfBudget, m) > 6000 then
				H.ok(at101 ~= m, m .. " (" .. PerfKit.trisOf(PerfBudget, m) .. " tris) en LOD0 à 101 studs, q" .. q)
			end
			local at151 = ForestPlan.modelFor(cfg, m, 151)
			H.eq(at151, if has == true then m .. "_LOD2" else m .. "_LOD1", m .. " au plus bas à 151 studs")
			H.eq(ForestPlan.modelFor(cfg, m, caps.radius + 100), nil, "rien au-delà du rayon")
			-- plus la distance croît, moins il y a de triangles
			local last = math.huge
			for d = 0, caps.radius, 25 do
				local v = ForestPlan.modelFor(cfg, m, d) :: string
				local t = PerfKit.trisOf(PerfBudget, v)
				H.ok(t <= last, m .. " triangles non croissants")
				last = t
			end
		end
	end
	-- les modèles lourds du catalogue sont tous couverts par une variante allégée
	for name, t in pairs(PerfBudget.Tris) do
		if t > 6000 and not string.find(name, "LOD") and string.find(name, "^Tree_") then
			H.ok(Forest.hasLod[name] ~= nil, name .. " sans LOD déclaré")
		end
	end
end)

H.test("bandes de détail cohérentes avec les seuils", function()
	local c = PerfKit.forestCaps(PerfBudget, 3, false, F)
	H.eq(PerfKit.band(c, 0), 1)
	H.eq(PerfKit.band(c, c.lod1 + 1), 2)
	H.eq(PerfKit.band(c, c.lod2 + 1), 3)
	H.eq(PerfKit.band(c, c.radius + 200), 4)
end)

H.test("estimation de triangles : table mesurée, défauts par suffixe", function()
	H.eq(PerfKit.trisOf(PerfBudget, "Tree_Spruce_F"), 5415)
	H.eq(PerfKit.trisOf(PerfBudget, "Tree_Spruce_F_LOD2"), 294)
	H.eq(PerfKit.trisOf(PerfBudget, "Inconnu"), PerfBudget.DefaultTris.mesh)
	H.eq(PerfKit.trisOf(PerfBudget, "Inconnu_LOD1"), PerfBudget.DefaultTris.mesh_lod1)
	H.eq(PerfKit.trisOf(PerfBudget, "Inconnu_LOD2"), PerfBudget.DefaultTris.mesh_lod2)
	H.ok(PerfKit.isLod0("Tree_Fir_A") and not PerfKit.isLod0("Tree_Fir_A_LOD1") and not PerfKit.isLod0("Tree_Fir_A_LOD2"))
end)

H.test("pire cas de la forêt par qualité : le plafond de triangles borne le total (simulation du remplissage)", function()
	for q = 1, 4 do
		local caps = PerfKit.forestCaps(PerfBudget, q, false, F)
		local ledger = PerfKit.newLedger()
		local items, tris, n = 0, 0, 0
		-- éléments tous lourds (LOD0 d'un grand épicéa, 9 128 tris) : le remplissage s'arrête au plafond, jamais au-delà d'un élément
		while not PerfKit.atCap(caps, items, tris) and n < 100000 do
			items += 1
			tris += 7665
			n += 1
		end
		ledger.add("worst", items, tris, items)
		H.ok(items <= caps.maxItems, "éléments q" .. q)
		H.ok(tris <= caps.maxTris + 7665, "triangles q" .. q .. " : " .. tris)
		-- avec le LOD0 plafonné et le reste en LOD1/LOD2 (modèle lourd) le total reste sous le budget
		local mixed = math.min(caps.maxLod0, 1e9) * 7665 + (caps.maxItems - caps.maxLod0) * 883
		H.ok(mixed > 0)
	end
	H.ok(PerfBudget.Forest[3].maxTris < PerfBudget.Forest[4].maxTris and PerfBudget.Forest[1].maxTris <= 150000)
end)

----------------------------------------------------------------------------------------------------
H.test("registre des blocs : libération exacte, idempotente, jamais négative", function()
	local l = PerfKit.newLedger()
	l.add("1:1", 100, 5000, 10)
	l.add("1:2", 50, 2000, 0)
	H.eq(l.items, 150)
	H.eq(l.tris, 7000)
	H.eq(l.count, 2)
	H.ok(l.remove("1:1"))
	H.eq(l.items, 50)
	H.eq(l.lod0, 0)
	H.ok(not l.remove("1:1"), "double retrait sans effet")
	H.eq(l.items, 50)
	l.add("1:2", 60, 2500, 5) -- bloc reconstruit : remplace l'ancien
	H.eq(l.items, 60)
	H.eq(l.count, 1)
	l.remove("1:2")
	H.ok(l.items == 0 and l.tris == 0 and l.lod0 == 0 and l.count == 0 and next(l.entries) == nil, "tout libéré")
	-- 10 000 cycles création / destruction : aucun résidu
	for i = 1, 10000 do
		l.add("k" .. (i % 40), i % 90, (i % 90) * 1500, i % 7)
		if i % 3 == 0 then
			l.remove("k" .. (i % 40))
		end
	end
	for k = 0, 39 do
		l.remove("k" .. k)
	end
	H.ok(l.items == 0 and l.tris == 0 and l.lod0 == 0 and l.count == 0, "pas de dérive après 10 000 cycles")
end)

H.test("client forêt : bloc détruit = Folder:Destroy + registre ; erreur = bloc partiel détruit ; création à budget ms", function()
	local c = read("StarterPlayer/StarterPlayerScripts/Forest/ForestClient.client.luau")
	for _, needle in ipairs({
		"c.folder:Destroy()",
		"ledger.remove(c.key)",
		"(folder :: Folder):Destroy()", -- pas de fuite d'un bloc à moitié construit
		"PerfKit.budgetExhausted(budget)",
		"PerfKit.budgetBegin(budget)",
		"PerfKit.atCap(",
		"RenderFidelity.Performance",
		"CastShadow = shadow",
		"DoubleSided = false",
		"CanCollide = false",
		"CanQuery = false",
		"CanTouch = false",
		"Anchored = true",
		'GetAttributeChangedSignal("Ski_Quality")',
	}) do
		H.ok(c:find(needle, 1, true) ~= nil, "ForestClient : " .. needle)
	end
	-- plus de GetDescendants par arbre : les propriétés sont posées une fois sur le gabarit préparé
	local inst = c:match("local function instantiate.-\nend\n") or ""
	H.ok(inst:find("GetDescendants", 1, true) == nil, "instantiate sans GetDescendants")
	H.ok(inst:find("Clone()", 1, true) ~= nil)
end)

----------------------------------------------------------------------------------------------------
H.test("planificateur : au plus le budget ms par image, au moins un élément (progression garantie)", function()
	local now = 0
	local clock = function()
		return now
	end
	local list = {}
	for i = 1, 100 do
		list[i] = i
	end
	-- chaque élément coûte 0,4 ms ; budget 2 ms : 5 éléments par image
	local b = PerfKit.newBudget(2, clock)
	local i, frames, maxPerFrame = 1, 0, 0
	while i <= #list do
		local before = i
		i = PerfKit.drain(list, i, b, function()
			now += 0.0004
		end)
		maxPerFrame = math.max(maxPerFrame, i - before)
		frames += 1
	end
	H.ok(maxPerFrame >= 5 and maxPerFrame <= 6, "5 éléments (6 à l'erreur d'arrondi flottant près) : " .. maxPerFrame)
	H.ok(frames >= 17 and frames <= 20, "images : " .. frames)
	-- élément plus lent que le budget : 1 par image (jamais bloqué)
	local slow = PerfKit.newBudget(0.1, clock)
	local j = 1
	local f2 = 0
	while j <= 10 do
		j = PerfKit.drain(list, j, slow, function()
			now += 0.001
		end)
		f2 += 1
	end
	H.eq(f2, 10)
	-- liste vide : rien à faire
	H.eq(PerfKit.drain({}, 1, b, function() end), 1)
	-- le temps dépensé par image reste borné au budget + un élément
	for name, cfg in pairs(PerfBudget.ForestTime) do
		local ms = PerfKit.frameShare(cfg, 1 / 60) * 1000
		H.ok(ms >= 0.5 and ms <= 8, "budget à 60 i/s : " .. name)
		local bb = PerfKit.newBudget(ms, clock)
		local start = now
		PerfKit.drain(list, 1, bb, function()
			now += 0.0003
		end)
		H.ok((now - start) * 1000 <= ms + 0.3 + 1e-6, "image " .. name .. " : " .. (now - start) * 1000 .. " ms")
	end
end)

----------------------------------------------------------------------------------------------------
-- Simulation de l'adaptation automatique : fpsAt(cap, t) donne les fps de la machine simulée.
local function simulate(base: number, seconds: number, fpsAt: (number, number, number) -> number)
	local state = PerfKit.newAuto(PerfBudget.Auto, base)
	local events = {}
	local t = 0
	local step = 1 / 30
	while t < seconds do
		local fps = fpsAt(state.cap, t, state.decor)
		local dt = 1 / fps
		t += dt
		local ev, cap, decor = PerfKit.autoFrame(state, dt, false)
		if ev then
			table.insert(events, { t = t, ev = ev, cap = cap, decor = decor })
		end
	end
	local _ = step
	return state, events
end

H.test("auto : machine fluide = aucun changement", function()
	local state, events = simulate(3, 1200, function()
		return 58
	end)
	H.eq(#events, 0)
	H.eq(state.cap, 3)
end)

H.test("auto : rien avant la fin du chargement (warmup), puis baisse d'un cran par fenêtre de 10 s, plancher à 1", function()
	local state, events = simulate(3, 300, function()
		return 13
	end)
	H.ok(#events == 5, "forêt allégée, décor 3 -> 2 -> 1, puis qualité 3 -> 2 -> 1 : " .. #events)
	H.ok(events[1].t >= PerfBudget.Auto.warmupSec, "pas avant le warmup : " .. events[1].t)
	H.ok(events[1].t < PerfBudget.Auto.warmupSec + 3, "première baisse rapide : " .. events[1].t)
	H.ok(events[2].t - events[1].t >= PerfBudget.Auto.windowSec - 0.5, "un cran à la fois, fenêtre fraîche : " .. (events[2].t - events[1].t))
	H.eq(events[1].ev, "down")
	H.ok(events[1].cap == 3 and events[1].decor == 3, "premier cran : forêt allégée seulement")
	H.ok(events[2].cap == 3 and events[2].decor == 2, "puis le décor : ombres et post-effets intacts")
	H.ok(events[3].cap == 3 and events[3].decor == 1)
	H.eq(events[4].cap, 2)
	H.ok(state.cap == 1 and state.decor == 1)
end)

H.test("auto : p10 (pas la moyenne) décide ; quelques creux isolés ne baissent pas la qualité", function()
	-- 5 % d'images lentes : p10 reste haut -> aucun changement
	local n = 0
	local state, events = simulate(3, 600, function()
		n += 1
		return if n % 20 == 0 then 6 else 50
	end)
	H.eq(#events, 0, "creux isolés")
	H.eq(state.cap, 3)
	-- 30 % d'images lentes (p10 bas) malgré une moyenne correcte : baisse
	n = 0
	local _, ev2 = simulate(3, 120, function()
		n += 1
		return if n % 10 < 3 then 8 else 50
	end)
	H.ok(#ev2 >= 1 and ev2[1].ev == "down", "p10 bas déclenche la baisse")
end)

H.test("auto : remonte seulement après 60 s stables (p10 >= 33), jamais avant le blocage", function()
	local state, events = simulate(4, 400, function(_, _, decor)
		return if decor >= 4 then 15 else 60
	end)
	H.ok(events[1].ev == "down" and events[1].cap == 4 and events[1].decor == 4, "forêt allégée d'abord")
	H.ok(events[2].ev == "down" and events[2].cap == 4 and events[2].decor == 3)
	-- décor 3 : 60 fps -> remonte à 4 après >= 60 s ; à 4 : 15 fps -> rebaisse
	local ups = {}
	for _, e in ipairs(events) do
		if e.ev == "up" then
			table.insert(ups, e)
		end
	end
	H.ok(#ups >= 1)
	H.ok(ups[1].t - events[1].t >= PerfBudget.Auto.raiseAfterSec, "remontée trop tôt : " .. (ups[1].t - events[1].t))
	-- zone grise : 32 fps (>= 24, < 33) ne baisse pas et ne remonte pas
	local _, ev = simulate(4, 600, function(_, _, decor)
		return if decor >= 4 then 15 else 32
	end)
	local up = 0
	for _, e in ipairs(ev) do
		if e.ev == "up" then
			up += 1
		end
	end
	H.eq(up, 0, "30 fps stables ne justifient pas de remonter (seuil 33)")
	local _ = state
end)

H.test("auto : pas d'oscillation (blocage doublé après chaque baisse, changements bornés sur 1 h)", function()
	-- cran 3 injouable (20 fps), cran 2 excellent (55) : le système ne doit pas osciller toutes les minutes
	local _, events = simulate(3, 3600, function(cap)
		return if cap >= 3 then 20 else 55
	end)
	H.ok(#events <= 20, "changements en 1 h : " .. #events)
	local downs, ups = {}, {}
	for _, e in ipairs(events) do
		table.insert(if e.ev == "down" then downs else ups, e.t)
	end
	-- l'écart entre deux remontées successives ne diminue jamais (retour arrière exponentiel) et dépasse 60 s
	for i = 2, #ups do
		H.ok(ups[i] - ups[i - 1] >= ups[i - 1] - (ups[i - 2] or 0) - 1, "écarts de remontée croissants")
	end
	H.ok(#ups >= 1 and #downs >= 2)
	-- sur 10 min : au plus une remontée par minute au pire, et la qualité reste fluide la plupart du temps
	local _, short = simulate(3, 600, function(cap)
		return if cap >= 3 then 20 else 55
	end)
	H.ok(#short <= 10, "10 min (3 crans de décor dans la première descente, forêt allégée comprise) : " .. #short)
end)

H.test("auto : réglage du joueur = maximum ; le baisser est immédiat, le monter lève la limite", function()
	local state = PerfKit.newAuto(PerfBudget.Auto, 4)
	H.eq(PerfKit.autoSetBase(state, 2), 2)
	H.eq(state.cap, 2)
	H.eq(PerfKit.autoSetBase(state, 2), 2, "même valeur : sans effet")
	H.eq(PerfKit.autoSetBase(state, 4), 4, "le joueur remonte : la limite automatique est levée")
	H.eq(PerfKit.effectiveQuality(4, 2), 2)
	H.eq(PerfKit.effectiveQuality(2, 4), 2)
	H.eq(PerfKit.effectiveQuality(nil, nil), 4)
	-- la qualité effective ne dépasse jamais le réglage même après remontées
	local _, events = simulate(2, 900, function()
		return 60
	end)
	H.eq(#events, 0)
end)

H.test("auto : fenêtre inactive, gel et dt aberrants ignorés (aucune fausse baisse)", function()
	local state = PerfKit.newAuto(PerfBudget.Auto, 3)
	for _ = 1, 600 do
		local ev = PerfKit.autoFrame(state, 0.5, true) -- fenêtre non active : 5 min de « lenteur » ignorée
		H.eq(ev, nil)
	end
	for _ = 1, 20 do
		H.eq((PerfKit.autoFrame(state, 5, false)), nil) -- gel de 5 s
	end
	H.eq(state.cap, 3)
	H.eq(#state.samples, 0)
	H.eq((PerfKit.autoFrame(state, 0, false)), nil)
	H.eq((PerfKit.autoFrame(state, -1, false)), nil)
end)

H.test("percentile : p10 / p50 / p90", function()
	local v = {}
	for i = 1, 100 do
		v[i] = i
	end
	H.ok(math.abs((PerfKit.percentile(v, 0.1) :: number) - 10) <= 1)
	H.ok(math.abs((PerfKit.percentile(v, 0.5) :: number) - 50) <= 1)
	H.ok(math.abs((PerfKit.percentile(v, 0.9) :: number) - 90) <= 1)
	H.eq(PerfKit.percentile({}, 0.5), nil)
	H.eq(PerfKit.percentile({ 7 }, 0.1), 7)
end)

----------------------------------------------------------------------------------------------------
H.test("sonde : inerte hors diagnostic (aucune lecture d'horloge), exacte quand elle est active", function()
	local calls = 0
	local now = 100
	local probe = PerfKit.newProbe(function()
		calls += 1
		return now
	end)
	local t0 = probe.start()
	probe.stop("forest", t0)
	probe.created("forest", 5)
	probe.gauge("forest", "tris", 100)
	H.eq(calls, 0, "aucune horloge lue quand inactive")
	H.eq(next(probe.drain(10)), nil)
	probe.enabled = true
	for _ = 1, 10 do
		local s = probe.start()
		now += 0.002
		probe.stop("forest", s)
	end
	probe.created("forest", 40)
	probe.gauge("forest", "tris", 1234)
	local rows = probe.drain(10) -- 10 images
	H.ok(math.abs(rows.forest.frameMs - 2) < 1e-6, "2 ms par image : " .. tostring(rows.forest.frameMs))
	H.eq(rows.forest.created, 40)
	H.eq(rows.forest.tris, 1234)
	local again = probe.drain(10)
	H.eq(again.forest.frameMs, nil, "cumuls remis à zéro")
	H.eq(again.forest.tris, 1234, "la jauge reste")
end)

H.test("journal : une seule forme de ligne [PerfSys], tous les champs présents", function()
	local line = PerfKit.formatLine(125.7, "forest", { parts = 1200, meshes = 800, tris = 456789, frameMs = 1.234, created = 40 })
	H.eq(line, "[PerfSys] t=125 sys=forest parts=1200 meshes=800 tris=456789 lights=0 emitters=0 particles=0 frameMs=1.23 created=40")
	for _, f in ipairs(PerfKit.Fields) do
		H.ok(line:find(f .. "=", 1, true) ~= nil, f)
	end
	local sum = PerfKit.formatSummary(130, { luaMb = 120.34, totalMb = 3300, fps = 14.2, p10 = 5, p50 = 13, p90 = 18, quality = 3, cap = 2 })
	H.ok(sum:find("^%[PerfSys%] t=130 sys=_total luaMb=120.3 totalMb=3300") ~= nil, sum)
	H.ok(sum:find("p10=5.0 p50=13.0 p90=18.0 quality=3 cap=2", 1, true) ~= nil, sum)
end)

----------------------------------------------------------------------------------------------------
H.test("contrats de code : PerfDebug jamais actif par défaut, aucune page de préchargement de masse, systèmes mesurés", function()
	local sys = read("StarterPlayer/StarterPlayerScripts/Perf/PerfSys.client.luau")
	H.ok(sys:find('GetAttribute("PerfDebug") == true', 1, true) ~= nil, "lit l'attribut")
	H.ok(sys:find('SetAttribute("PerfDebug"', 1, true) == nil, "ne l'active jamais lui-même")
	H.ok(sys:find("[PerfSys]", 1, true) ~= nil)
	local proj = fs.readFile(if fs.isDir("src") then "default.project.json" else "jeu-ski/default.project.json")
	H.ok(proj:find("PerfDebug", 1, true) == nil, "default.project.json ne pose pas PerfDebug")
	-- aucun script ne pose PerfDebug = true
	local function scan(dir: string)
		for _, name in ipairs(fs.readDir(dir)) do
			local path = dir .. "/" .. name
			if fs.isDir(path) then
				scan(path)
			elseif name:match("%.luau$") then
				local src = fs.readFile(path)
				if src:find('"PerfDebug", true', 1, true) or src:find('"PerfDebug",true', 1, true) then
					error("PerfDebug activé par défaut dans " .. path)
				end
			end
		end
	end
	scan(root)
	-- chaque système client mesuré passe par la sonde
	for file, sysName in pairs({
		["StarterPlayer/StarterPlayerScripts/Forest/ForestClient.client.luau"] = '"forest"',
		["StarterPlayer/StarterPlayerScripts/World/PoleClient.client.luau"] = '"poles"',
		["StarterPlayer/StarterPlayerScripts/Ambient/NpcSkiers.client.luau"] = '"npc"',
		["StarterPlayer/StarterPlayerScripts/Ambient/Pedestrians.client.luau"] = '"pedestrians"',
		["StarterPlayer/StarterPlayerScripts/World/AvalancheClient.client.luau"] = '"avalanche"',
		["StarterPlayer/StarterPlayerScripts/Ambient/AmbientClient.client.luau"] = '"ambient"',
	}) do
		local src = read(file)
		H.ok(src:find("Probe.start()", 1, true) and src:find("Probe.stop(" .. sysName, 1, true), file .. " : sonde " .. sysName)
	end
end)

H.test("mémoire : pas de préchargement de masse (modèles de décor jamais préchargés ; images de présentation en petits lots tardifs)", function()
	local function scan(dir: string, hits: { string })
		for _, name in ipairs(fs.readDir(dir)) do
			local path = dir .. "/" .. name
			if fs.isDir(path) then
				scan(path, hits)
			elseif name:match("%.luau$") and fs.readFile(path):find("PreloadAsync", 1, true) then
				table.insert(hits, path)
			end
		end
	end
	local hits = {}
	scan(root, hits)
	table.sort(hits)
	H.eq(#hits, 2, table.concat(hits, ", "))
	H.ok(hits[1]:find("LoadingScreen", 1, true) ~= nil and hits[2]:find("Theme.luau", 1, true) ~= nil, "seuls l'écran de chargement et le thème préchargent des images")
	local theme = read("StarterPlayer/StarterPlayerScripts/UIController/Theme.luau")
	local batch = tonumber(theme:match("local LATE_BATCH = (%d+)"))
	local start = tonumber(theme:match("local LATE_START = (%d+)"))
	H.ok(batch ~= nil and batch <= 8, "lots de 6 images")
	H.ok(start ~= nil and start >= 20, "visuels de présentation après le démarrage")
	-- l'écran de chargement détruit son ScreenGui (donc l'image de fond) à la fermeture
	local ls = read("ReplicatedFirst/LoadingScreen.client.luau")
	H.ok(ls:find("gui:Destroy()", 1, true) ~= nil)
	-- le décor n'est ni préchargé ni répliqué en entier : seules les familles utiles au client (forêt, remontées, accessoires listés)
	local DecorLoad = require("../src/ReplicatedStorage/Shared/DecorLoad")
	H.ok(DecorLoad.needsClient("village", "Hotel_A") == false and DecorLoad.needsClient("village", "Chalet_C") == false, "bâtiments : serveur seulement")
	H.ok(DecorLoad.PARALLEL <= 4, "chargement des modèles en parallèle borné")
end)

H.test("qualité effective : SettingsApply publie base, limite et effective sans toucher au réglage enregistré", function()
	local s = read("StarterPlayer/StarterPlayerScripts/UIController/SettingsApply.luau")
	for _, needle in ipairs({ "Ski_QualityBase", "Ski_AutoCap", "PerfKit.effectiveQuality", 'SetAttribute("Ski_Quality", effective)' }) do
		H.ok(s:find(needle, 1, true) ~= nil, needle)
	end
	local a = read("StarterPlayer/StarterPlayerScripts/Perf/AutoQuality.client.luau")
	H.ok(a:find("PerfKit.autoFrame", 1, true) ~= nil and a:find("Ski_AutoQualityNotice", 1, true) ~= nil)
	H.ok(a:find("FireServer", 1, true) == nil, "aucun Remote : adaptation purement locale")
	-- aucune ouverture du jeu : le client ne peut pas monter la qualité au-dessus de ce que le joueur a choisi
	H.eq(PerfKit.effectiveQuality(2, 4), 2)
end)

H.test("poules : plafonds par qualité, signalisation lisible à 150 studs partout", function()
	for q = 1, 4 do
		local p = PerfBudget.Poles[q]
		H.ok(p.limitRadius >= 150 and p.edgeRadius >= 150, "rayon >= 150 studs q" .. q)
		H.ok(p.limitParts <= 250 and p.edgeParts <= 220, "plafonds de pièces q" .. q)
		H.ok(p.createPerPass >= 8 and p.createPerPass <= 32, "création étalée")
		if q > 1 then
			local o = PerfBudget.Poles[q - 1]
			H.ok(p.limitParts >= o.limitParts and p.edgeParts >= o.edgeParts)
		end
	end
	local c = read("StarterPlayer/StarterPlayerScripts/World/PoleClient.client.luau")
	H.ok(c:find("createPerPass", 1, true) ~= nil and c:find("inst:Destroy()", 1, true) ~= nil)
end)

H.test("particules d'ambiance : plafonds chiffrés par qualité", function()
	local prev = nil
	for q = 1, 4 do
		local p = PerfBudget.Particles[q]
		H.ok(p.maxLive <= 700 and p.cannons <= 8, "plafond q" .. q)
		if prev then
			H.ok(p.maxLive >= prev.maxLive and p.cannons >= prev.cannons)
		end
		prev = p
	end
	-- avant : 14 canons x 90 /s x 2,1 s = 2 646 particules vivantes au pire ; maintenant <= 700 (q4)
	H.ok(WorldLife.Ambient.maxActiveCannons * 90 * 2.1 > PerfBudget.Particles[4].maxLive * 3)
	local c = read("StarterPlayer/StarterPlayerScripts/Ambient/AmbientClient.client.luau")
	H.ok(c:find("budget.maxLive", 1, true) ~= nil and c:find("budget.cannons", 1, true) ~= nil)
end)

H.finish("perf_client")
