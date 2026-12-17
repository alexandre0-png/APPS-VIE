-- Tests événements d'ambiance : cycle réglable, ordre naturel, planificateur (lever, coucher, tempête annoncée, éclaircie),
-- reprise à l'arrivée, service serveur (annonce unique, idempotence, override), validate Audio durci, contrôleur.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local H = require("./lib/harness")
local Config = require("../src/ReplicatedStorage/Config/Ambiences")
local Core = require("../src/ReplicatedStorage/Shared/AmbienceCore")
local Sounds = require("../src/ReplicatedStorage/Config/Sounds")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
Locale.merge(require("../src/ReplicatedStorage/Config/LocaleUI"))

local NAN, INF = 0 / 0, math.huge
local BASE = 1765900800
local function near(a, b, eps, msg)
	H.ok(math.abs(a - b) <= eps, (msg or "") .. " : " .. tostring(a) .. " ~ " .. tostring(b))
end
local function read(rel)
	return fs.readFile("src" .. rel)
end
local function deep(t)
	if type(t) ~= "table" then
		return t
	end
	local o = {}
	for k, v in t do
		o[k] = deep(v)
	end
	return o
end
local function rejects(mut, catalog): boolean
	local c = deep(Config)
	mut(c)
	local ok, res = pcall(Core.validate, c, catalog)
	return ok and #res > 0
end
local function cycleSeconds()
	local sum = 0
	for _, s in Config.Rotation do
		sum += s.minutes * 60
	end
	return sum * Core.cycleScale(Config)
end
local function stormStart(after)
	-- début de la prochaine tempête après l'instant `after` (parcours par pas de 1 s)
	local t = after
	while true do
		for _, ev in Core.eventsBetween(Config, t, t + 600) do
			if ev.id == "storm_start" then
				return ev.at
			end
		end
		t += 600
	end
end

-- Service serveur avec faux moteur (même méthode que ambience_start) ----------------------------------------------
local function boot(serverTime)
	local attrs, loops, warnings, toasts = {}, {}, {}, {}
	local clock = { t = serverTime }
	local RS = { Config = { Ambiences = { __module = Config } }, Shared = { AmbienceCore = { __module = Core } } }
	function RS:SetAttribute(k, v)
		attrs[k] = v
	end
	local WS = {}
	function WS:GetServerTimeNow()
		return clock.t
	end
	local game = {}
	function game:GetService(name)
		return if name == "ReplicatedStorage" then RS elseif name == "Workspace" then WS else error("service " .. name)
	end
	local env = {
		game = game,
		require = function(m)
			return assert(m.__module, "module factice")
		end,
		task = {
			spawn = function(fn)
				table.insert(loops, fn)
			end,
			wait = function() end,
		},
		warn = function(msg)
			table.insert(warnings, msg)
		end,
		math = math,
		type = type,
		table = table,
		tostring = tostring,
		string = string,
		pcall = pcall,
	}
	local src = fs.readFile("src/ServerScriptService/Ambience/init.luau")
	local Ambience = luau.load(luau.compile(src), { debugName = "Ambience", environment = env })()
	Ambience.setNotifier(function(key)
		table.insert(toasts, { key = key, at = clock.t })
	end)
	return Ambience, attrs, clock, toasts, warnings
end

-- Cycle réglable ---------------------------------------------------------------------------------------------------------
H.test("configuration complète valide avec le catalogue de sons (cycle, événements, audio)", function()
	H.eq(#Core.validate(Config, Sounds), 0, table.concat(Core.validate(Config, Sounds), " ; "))
	H.eq(Config.CycleMinutes, 58)
	H.eq(Core.cycleScale(Config), 1)
end)

H.test("CycleMinutes : mise à l'échelle de la rotation, proportions conservées, périodicité du nouveau cycle", function()
	local c = deep(Config)
	c.CycleMinutes = 29
	near(Core.cycleScale(c), 0.5, 1e-9)
	local total = 29 * 60
	local id1, s1, e1 = Core.scheduleAt(c, BASE)
	local minutes = 0
	for _, st in c.Rotation do
		if st.id == id1 then
			minutes = st.minutes
		end
	end
	near(e1 - s1, minutes * 60 * 0.5, 1e-6, "durée de l'étape divisée par deux")
	for i = 0, 29 * 60 - 1, 30 do
		H.eq((Core.scheduleAt(c, BASE + i)), (Core.scheduleAt(c, BASE + i + total)), "périodique " .. i)
	end
	local seen = {}
	for i = 0, total, 15 do
		seen[(Core.scheduleAt(c, BASE + i))] = true
	end
	for _, s in Config.Rotation do
		H.ok(seen[s.id], s.id .. " atteinte dans le cycle réduit")
	end
	c.CycleMinutes = 116
	near(Core.cycleScale(c), 2, 1e-9)
end)

H.test("CycleMinutes invalide (NaN, hors 10..240, étapes de moins de 60 s) refusé ; valeur ignorée à l'exécution", function()
	for _, v in { NAN, INF, 5, 241, -3, "x" :: any } do
		H.ok(
			rejects(function(c)
				c.CycleMinutes = v
			end),
			"CycleMinutes " .. tostring(v)
		)
	end
	H.ok(
		rejects(function(c)
			c.CycleMinutes = 10
			c.Rotation[1].minutes = 1
		end),
		"étape trop courte après mise à l'échelle"
	)
	local c = deep(Config)
	c.CycleMinutes = NAN
	H.eq(Core.cycleScale(c), 1, "valeur invalide = rotation telle quelle")
	c.CycleMinutes = nil
	H.eq(Core.cycleScale(c), 1)
end)

H.test("ordre naturel : brume matinale, jour, haute altitude, neige, coucher, nuit ; une journée complète de soleil", function()
	local order = {}
	for _, s in Config.Rotation do
		table.insert(order, s.id)
	end
	H.eq(table.concat(order, ">"), "day>high_altitude>snowfall>sunset>night>fog")
	local sum = 0
	for i, id in order do
		local nextId = order[i % #order + 1]
		local a, b = Config.Presets[id].lighting.ClockTime, Config.Presets[nextId].lighting.ClockTime
		local d = (b - a) % 24
		if d > 16 then
			d -= 24
		end
		sum += d
	end
	near(sum, 24, 1e-9, "tour d'horloge par cycle")
	H.ok(Config.Presets.fog.lighting.ClockTime < Config.Presets.day.lighting.ClockTime, "la brume précède le plein jour")
	H.ok(Config.Presets.night.lighting.ClockTime > Config.Presets.sunset.lighting.ClockTime, "la nuit suit le coucher")
end)

-- Planificateur ----------------------------------------------------------------------------------------------------------
H.test("eventsBetween : lever, coucher, avertissement, début de tempête et éclaircie une fois par cycle", function()
	local total = cycleSeconds()
	local count = {}
	for _, ev in Core.eventsBetween(Config, BASE, BASE + total) do
		count[ev.id] = (count[ev.id] or 0) + 1
	end
	for _, id in { "sunrise", "sunset", "storm_warning", "storm_start", "clearing_start" } do
		H.eq(count[id], 1, id)
	end
end)

H.test("eventsBetween : fenêtres consécutives sans doublon ni perte (intervalle ouvert à gauche, fermé à droite)", function()
	local total = cycleSeconds()
	local whole = Core.eventsBetween(Config, BASE, BASE + total * 2)
	local pieces = {}
	local t = BASE
	local seed = 7
	while t < BASE + total * 2 do
		seed = (seed * 1103515245 + 12345) % 2147483648
		local step = 1 + seed % 700
		local nxt = math.min(t + step, BASE + total * 2)
		for _, ev in Core.eventsBetween(Config, t, nxt) do
			table.insert(pieces, ev)
		end
		t = nxt
	end
	H.eq(#pieces, #whole)
	for i, ev in whole do
		H.eq(pieces[i].id, ev.id)
		H.eq(pieces[i].at, ev.at)
	end
end)

H.test("eventsBetween : entrées invalides, intervalle inversé ou énorme = aucun événement, jamais d'erreur", function()
	for _, pair in { { NAN, 5 }, { 5, NAN }, { INF, INF }, { 10, 5 }, { 5, 5 }, { 0, 1e9 }, { "a" :: any, "b" :: any } } do
		local ok, res = pcall(Core.eventsBetween, Config, pair[1], pair[2])
		H.ok(ok and #res == 0, tostring(pair[1]) .. "," .. tostring(pair[2]))
	end
end)

H.test("préavis : l'avertissement précède la tempête de warningSeconds, l'éclaircie commence clearingSeconds avant la fin", function()
	local E = Config.Events.Storm
	local at = {}
	for _, ev in Core.eventsBetween(Config, BASE, BASE + cycleSeconds()) do
		at[ev.id] = ev.at
	end
	near(at.storm_start - at.storm_warning, E.warningSeconds, 1e-9)
	local id, s, e = Core.scheduleAt(Config, at.storm_start + 1)
	H.eq(id, E.ambience)
	near(at.storm_start, s, 1e-9)
	near(e - at.clearing_start, E.clearingSeconds, 1e-9)
end)

H.test("stormPhaseAt : none -> warning -> storm -> clearing -> none, durées exactes sur un cycle", function()
	local E = Config.Events.Storm
	local total = cycleSeconds()
	local last, order, dur = nil, {}, {}
	for i = 0, total - 1 do
		local phase = Core.stormPhaseAt(Config, BASE + i)
		if phase ~= last then
			table.insert(order, phase)
			last = phase
		end
		dur[phase] = (dur[phase] or 0) + 1
	end
	local text = table.concat(order, ",")
	H.ok(text == "none,warning,storm,clearing,none" or text == "storm,clearing,none,warning" or string.find(text, "warning,storm,clearing", 1, true), text)
	H.eq(dur.warning, E.warningSeconds)
	H.eq(dur.clearing, E.clearingSeconds)
	local _, _, e = Core.scheduleAt(Config, stormStart(BASE) + 1)
	H.eq(dur.storm + dur.clearing, e - stormStart(BASE))
end)

H.test("stormLevel : 0 en alerte, monte en rampSeconds, 1 en pleine tempête, redescend à 0 sans saut, jamais NaN", function()
	local E = Config.Events.Storm
	local start = stormStart(BASE)
	local _, _, e = Core.scheduleAt(Config, start + 1)
	H.eq(Core.stormLevel(Config, "warning", start - 10, start, e), 0)
	H.eq(Core.stormLevel(Config, "none", start, start, e), 0)
	near(Core.stormLevel(Config, "storm", start, start, e), 0, 1e-9)
	near(Core.stormLevel(Config, "storm", start + E.rampSeconds, start, e), 1, 1e-9)
	near(Core.stormLevel(Config, "storm", start + E.rampSeconds / 2, start, e), 0.5, 1e-9)
	local cs = e - E.clearingSeconds
	near(Core.stormLevel(Config, "storm", cs - 0.001, start, e), 1, 1e-6)
	near(Core.stormLevel(Config, "clearing", cs, start, e), 1, 1e-9, "continuité à l'éclaircie")
	near(Core.stormLevel(Config, "clearing", e, start, e), 0, 1e-9)
	local prev = 2
	for i = 0, E.clearingSeconds do
		local v = Core.stormLevel(Config, "clearing", cs + i, start, e)
		H.ok(v <= prev and v >= 0 and v <= 1)
		prev = v
	end
	for _, bad in { NAN, INF, -INF } do
		local v = Core.stormLevel(Config, "storm", bad, bad, bad)
		H.ok(v == v and v >= 0 and v <= 1)
		local h = Core.haloLevel(Config, "clearing", bad, bad)
		H.ok(h == h and h >= 0 and h <= 1)
	end
end)

H.test("halo : seulement pendant l'éclaircie, nul aux extrémités, maximal au milieu", function()
	local E = Config.Events.Storm
	local _, _, e = Core.scheduleAt(Config, stormStart(BASE) + 1)
	local cs = e - E.clearingSeconds
	near(Core.haloLevel(Config, "clearing", cs, e), 0, 1e-9)
	near(Core.haloLevel(Config, "clearing", e, e), 0, 1e-9)
	near(Core.haloLevel(Config, "clearing", cs + E.clearingSeconds / 2, e), 1, 1e-9)
	for _, phase in { "storm", "warning", "none", nil :: any } do
		H.eq(Core.haloLevel(Config, phase, cs + 10, e), 0)
	end
end)

H.test("météo de tempête : vent fort, neige pleine, brouillard renforcé, plus d'éclaircie périodique ; storm = 0 sans effet", function()
	local E = Config.Events.Storm
	for _, id in { "snowfall", "day", "night" } do
		local calm = Core.weatherAt(Config, id, BASE + 33, 0, 0)
		local plain = Core.weatherAt(Config, id, BASE + 33)
		for k, v in plain do
			H.eq(calm[k], v, id .. "." .. k)
		end
		local w = Core.weatherAt(Config, id, BASE + 33, 1, 0)
		H.ok(w.windIntensity >= E.wind - 1e-9, id .. " vent")
		near(w.snowFactor, 1, 1e-9)
		H.ok(w.fogFactor >= calm.fogFactor and w.fogFactor <= Config.Weather.FogRange[2] + 1e-9)
		H.eq(w.clearing, 0)
		H.ok(w.cloudFactor >= calm.cloudFactor - 1e-9)
	end
	local mid = Core.weatherAt(Config, "snowfall", BASE, 0.5, 0)
	H.ok(mid.windIntensity <= 1 and mid.windIntensity >= Core.weatherAt(Config, "snowfall", BASE, 0, 0).windIntensity)
	for _, bad in { NAN, INF, -INF, 9, -9 } do
		for k, v in Core.weatherAt(Config, "snowfall", BASE, bad, bad) do
			H.ok(v == v and v ~= INF and v ~= -INF, k .. " pour " .. tostring(bad))
		end
	end
end)

H.test("halo appliqué : sunRays, bloom, saturation et teinte seulement aux qualités 3-4, jamais avec réduire les effets, bornés", function()
	local w = { snowFactor = 1, cloudFactor = 1, windIntensity = 0, windDirection = 0, fogFactor = 1, clearing = 0, halo = 1, storm = 0 }
	local env = { interior = 0, mist = 0 }
	local q4 = Core.resolve(Config, "sunset", 4, false)
	local on = Core.applyWeather(Config, q4, w, env, BASE)
	H.ok(on.post.sunRays.values.Intensity > q4.post.sunRays.values.Intensity)
	H.ok(on.post.sunRays.values.Intensity - q4.post.sunRays.values.Intensity <= Config.Events.Halo.MaxSunRays + 1e-9)
	H.ok(on.post.bloom.values.Intensity > q4.post.bloom.values.Intensity)
	H.ok(on.post.colorCorrection.values.Saturation > q4.post.colorCorrection.values.Saturation)
	H.ok(on.post.colorCorrection.values.TintColor[3] < q4.post.colorCorrection.values.TintColor[3], "teinte chaude")
	for _, g in Core.PostGroups do
		H.ok(on.post[g].values.Intensity == nil or (on.post[g].values.Intensity <= 1 and on.post[g].values.Intensity >= 0))
	end
	H.eq(q4.post.sunRays.values.Intensity, Config.Presets.sunset.sunRays.Intensity, "état d'entrée intact")
	for _, q in { 1, 2 } do
		local st = Core.resolve(Config, "sunset", q, false)
		local out = Core.applyWeather(Config, st, w, env, BASE)
		H.eq(out.halo, 0, "qualité " .. q)
		H.eq(out.post.colorCorrection.values.Saturation, st.post.colorCorrection.values.Saturation)
	end
	local reduced = Core.applyWeather(Config, Core.resolve(Config, "sunset", 4, true), w, env, BASE)
	H.eq(reduced.post.sunRays.enabled, false)
	H.eq(reduced.post.bloom.enabled, false)
end)

H.test("transitionSeconds : lever et coucher plus lents que la transition par défaut", function()
	local E = Config.Events
	H.eq(Core.transitionSeconds(Config, "night", E.Sunrise.ambience), E.Sunrise.transitionSeconds)
	H.eq(Core.transitionSeconds(Config, "snowfall", E.Sunset.ambience), E.Sunset.transitionSeconds)
	H.eq(Core.transitionSeconds(Config, "day", "high_altitude"), Config.TransitionSeconds)
	H.eq(Core.transitionSeconds(Config, "fog", "fog"), Config.TransitionSeconds)
	H.ok(E.Sunrise.transitionSeconds > Config.TransitionSeconds and E.Sunset.transitionSeconds > Config.TransitionSeconds)
	H.eq(Core.transitionSeconds(Config, nil, nil), Config.TransitionSeconds)
end)

H.test("resume : reprise à n'importe quel instant du cycle, sans saut, état identique à celui des joueurs déjà présents", function()
	local total = cycleSeconds()
	local transitions = 0
	for i = 0, total * 2, 7 do
		local t = BASE + i
		local id = Core.scheduleAt(Config, t)
		local r = Core.resume(Config, id, t)
		H.eq(r.id, id)
		if r.prevId then
			transitions += 1
			H.ok(r.prevId ~= id and r.elapsed >= 0 and r.elapsed < r.duration, "avancement valide")
			local _, s = Core.scheduleAt(Config, t)
			near(r.elapsed, t - s, 1e-6, "même avancement que les clients déjà présents")
			H.eq(r.duration, Core.transitionSeconds(Config, r.prevId, id))
		else
			H.eq(r.elapsed, INF)
		end
	end
	H.ok(transitions > 10, "des transitions rencontrées")
end)

H.test("resume : juste après un changement (progression 0), à mi-transition, après la transition, override et valeurs invalides", function()
	local _, s, e = Core.scheduleAt(Config, BASE)
	local id = Core.scheduleAt(Config, s + 1)
	local at0 = Core.resume(Config, id, s)
	H.ok(at0.prevId ~= nil and at0.elapsed == 0, "progression nulle au changement")
	local mid = Core.resume(Config, id, s + at0.duration / 2)
	near(mid.elapsed / mid.duration, 0.5, 1e-9)
	local after = Core.resume(Config, id, s + at0.duration + 1)
	H.eq(after.prevId, nil)
	local other = if id == "night" then "day" else "night"
	H.eq(Core.resume(Config, other, s + 3).elapsed, INF, "ambiance imposée par le serveur : état direct")
	H.eq(Core.resume(Config, other, s + 3).id, other)
	local bad = Core.resume(Config, nil, NAN)
	H.ok(Config.Presets[bad.id] ~= nil)
	local unknown = Core.resume(Config, "aurore", s + 5)
	H.ok(Config.Presets[unknown.id] ~= nil and e > s)
end)

-- Service serveur -----------------------------------------------------------------------------------------------------------
H.test("serveur : annonce de tempête envoyée une seule fois par cycle (ticks d'une seconde), clé de Config", function()
	local start = stormStart(BASE)
	local warn = start - Config.Events.Storm.warningSeconds
	local Ambience, _, clock, toasts = boot(warn - 600)
	Ambience.init()
	for t = warn - 599, warn + cycleSeconds() - 1 do
		clock.t = t
		Ambience.tick(t)
	end
	H.eq(#toasts, 1, "un seul toast sur un cycle complet")
	H.eq(toasts[1].key, Config.Events.Storm.noticeKey)
	H.ok(toasts[1].at >= warn and toasts[1].at < warn + 2, "au bon instant : " .. toasts[1].at - warn)
end)

H.test("serveur : tick répété ou à l'identique, ou en retard de plusieurs secondes, n'envoie rien de plus", function()
	local warn = stormStart(BASE) - Config.Events.Storm.warningSeconds
	local Ambience, _, clock, toasts = boot(warn - 5)
	Ambience.init()
	for _, t in { warn - 3, warn + 0.5, warn + 0.5, warn + 0.5, warn + 1, warn + 1 } do
		clock.t = t
		Ambience.tick(t)
	end
	H.eq(#toasts, 1)
	clock.t = warn + 300
	Ambience.tick(warn + 300) -- gros saut en avant : pas de nouvel avertissement
	H.eq(#toasts, 1)
end)

H.test("serveur : arrivée tardive ou serveur lancé en pleine alerte = aucun toast rejoué, attributs de phase publiés", function()
	local start = stormStart(BASE)
	local Ambience, attrs, clock, toasts = boot(start - 60)
	Ambience.init()
	H.eq(#toasts, 0, "pas d'annonce après coup")
	H.eq(attrs.Ski_Storm, "warning")
	H.eq(attrs.Ski_StormAt, start)
	clock.t = start + 100
	Ambience.tick(start + 100)
	H.eq(attrs.Ski_Storm, "storm")
	local _, _, e = Core.scheduleAt(Config, start + 1)
	H.eq(attrs.Ski_StormUntil, e)
	clock.t = e - 10
	Ambience.tick(e - 10)
	H.eq(attrs.Ski_Storm, "clearing")
	clock.t = e + 5
	Ambience.tick(e + 5)
	H.eq(attrs.Ski_Storm, "none")
	H.eq(attrs.Ski_StormAt, 0)
	H.eq(#toasts, 0)
end)

H.test("serveur : événements publiés (Ski_Event / Ski_EventAt) dans l'ordre, lever et coucher compris", function()
	local Ambience, attrs, clock = boot(BASE)
	Ambience.init()
	local seen = {}
	for t = BASE + 1, BASE + cycleSeconds() do
		clock.t = t
		Ambience.tick(t)
		if attrs.Ski_Event and seen[#seen] ~= attrs.Ski_Event .. "@" .. attrs.Ski_EventAt then
			table.insert(seen, attrs.Ski_Event .. "@" .. attrs.Ski_EventAt)
		end
	end
	local ids = {}
	for _, s in seen do
		table.insert(ids, (string.match(s, "^(.-)@")))
	end
	local text = table.concat(ids, ",")
	for _, id in { "sunrise", "sunset", "storm_warning", "storm_start", "clearing_start" } do
		H.ok(string.find(text, id, 1, true), id .. " dans " .. text)
	end
end)

H.test("serveur : override = phase none et aucun événement rejoué après clearOverride ; échec du notifieur sans erreur", function()
	local warn = stormStart(BASE) - Config.Events.Storm.warningSeconds
	local Ambience, attrs, clock, toasts, warnings = boot(warn - 20)
	Ambience.init()
	Ambience.setOverride("night", 600)
	for t = warn - 19, warn + 20 do
		clock.t = t
		Ambience.tick(t)
	end
	H.eq(attrs.Ski_Storm, "none")
	H.eq(#toasts, 0, "aucun toast pendant l'override")
	Ambience.clearOverride()
	clock.t = warn + 21
	Ambience.tick(warn + 21)
	H.eq(#toasts, 0, "pas de rattrapage")
	Ambience.setNotifier(function()
		error("remote indisponible")
	end)
	local warn2 = warn + cycleSeconds()
	clock.t = warn2 - 2
	Ambience.tick(warn2 - 2)
	local ok = pcall(Ambience.tick, warn2 + 1)
	H.ok(ok, "tick résiste à une erreur d'envoi")
	H.ok(#warnings >= 1, "erreur journalisée")
end)

-- Texte et canal de l'annonce ---------------------------------------------------------------------------------------------
H.test("toast : clé de Locale dans 6 langues, texte aligné sur le préavis configuré, remote Notify existante sans nouvelle remote", function()
	local E = Config.Events.Storm
	local entry = Locale.Strings[E.noticeKey]
	H.ok(entry, "clé " .. E.noticeKey)
	local minutes = tostring(math.floor(E.warningSeconds / 60))
	H.eq(E.warningSeconds % 60, 0, "préavis en minutes entières pour le texte")
	for _, lang in Locale.Languages do
		H.ok(type(entry[lang]) == "string" and entry[lang] ~= "", lang)
		H.ok(string.find(entry[lang], minutes, 1, true), lang .. " mentionne " .. minutes .. " : " .. entry[lang])
	end
	local defs = read("/ReplicatedStorage/Remotes/Definitions.luau")
	H.ok(string.find(defs, 'Notify = "Notify"', 1, true), "Notify existe")
	H.ok(not string.find(defs, "Storm", 1, true) and not string.find(defs, "Ambience", 1, true), "aucune remote nouvelle")
	local server = read("/ServerScriptService/Ambience/init.luau")
	H.ok(string.find(server, 'FindFirstChild("Notify")', 1, true) and string.find(server, "FireAllClients", 1, true))
end)

-- validate Audio durci ------------------------------------------------------------------------------------------------------
H.test("validate Audio : clé dupliquée, nom de couche inconnu, clé absente du catalogue, id invalide, volume hors 0..1, fondu hors bornes", function()
	H.ok(
		rejects(function(c)
			c.Audio.Layers.ventFort.key = c.Audio.Layers.ventLeger.key
		end),
		"clé dupliquée"
	)
	H.ok(
		rejects(function(c)
			c.Audio.Layers.pluie = { key = "vent_fort_loop" }
		end),
		"couche inconnue"
	)
	H.ok(
		rejects(function(c)
			c.Audio.Layers.montagne.key = "son_inexistant"
		end, Sounds),
		"clé absente du catalogue"
	)
	for _, id in { NAN, -4, 12.5, INF, "12" :: any } do
		local cat = deep(Sounds)
		cat.vent_fort_loop.id = id
		H.ok(rejects(function() end, cat), "id " .. tostring(id))
	end
	local zero = deep(Sounds)
	zero.vent_fort_loop.id = 0
	H.ok(not rejects(function() end, zero), "id 0 = silence autorisé")
	local loud = deep(Sounds)
	loud.vent_fort_loop.vol = 1.5
	H.ok(rejects(function() end, loud), "volume > 1")
	loud.vent_fort_loop.vol = NAN
	H.ok(rejects(function() end, loud), "volume NaN")
	for _, f in { 0, -1, NAN, INF, 31, 0.1 } do
		H.ok(
			rejects(function(c)
				c.Audio.FadeSeconds = f
			end),
			"FadeSeconds " .. tostring(f)
		)
	end
	H.ok(rejects(function(c)
		c.Audio.Weights.day.montagne = 2
	end))
	H.eq(#Core.validate(Config), 0, "sans catalogue : inchangé")
end)

H.test("validate : événements (noticeKey, ambiance inconnue, durées, étape de tempête trop courte, Halo)", function()
	H.ok(rejects(function(c)
		c.Events.Storm.ambience = "aurore"
	end))
	H.ok(rejects(function(c)
		c.Events.Storm.noticeKey = ""
	end))
	H.ok(rejects(function(c)
		c.Events.Storm.warningSeconds = -1
	end))
	H.ok(rejects(function(c)
		c.Events.Storm.clearingSeconds = 5000
	end))
	H.ok(rejects(function(c)
		c.Events.Sunrise.transitionSeconds = 0
	end))
	H.ok(rejects(function(c)
		c.Events.Sunset.ambience = nil
	end))
	H.ok(rejects(function(c)
		c.Events.Halo.MaxSunRays = 5
	end))
	H.ok(rejects(function(c)
		c.Events.Halo.Tint = { 1 }
	end))
	H.ok(
		rejects(function(c)
			c.CycleMinutes = 12
		end),
		"étape de tempête de moins de rampe + éclaircie"
	)
	H.ok(rejects(function(c)
		c.Events = nil
	end))
	H.ok(rejects(function(c)
		c.QualityProfiles[3].halo = nil
	end))
end)

H.test("intérieur : sol d'une zone taguée sous la caméra (gare couverte) compte jusqu'à FloorHeight", function()
	local i = Config.Interior
	H.eq(Core.interiorCovered(Config, nil, false, 3), true)
	H.eq(Core.interiorCovered(Config, nil, false, i.FloorHeight), true)
	H.eq(Core.interiorCovered(Config, nil, false, i.FloorHeight + 1), false)
	H.eq(Core.interiorCovered(Config, nil, false, nil), false)
	for _, bad in { NAN, -1, "x" :: any } do
		H.eq(Core.interiorCovered(Config, nil, false, bad), false)
	end
	H.eq(Core.interiorCovered(Config, 5, false, nil), true)
end)

-- Contrôleur et modules ---------------------------------------------------------------------------------------------------------
H.test("contrôleur : signature applySnow à 3 arguments, écritures conditionnelles, rayons qui traversent le non solide, reprise", function()
	local ctrl = read("/StarterPlayer/StarterPlayerScripts/Ambience/AmbienceController.client.luau")
	H.ok(string.find(ctrl, "local applySnow: (any, number, any) -> ()", 1, true), "signature")
	H.ok(string.find(ctrl, "if cache[k] ~= value then", 1, true), "setProps n'écrit que les changements")
	H.ok(string.find(ctrl, "local function castSolid", 1, true) and string.find(ctrl, "inst.CanCollide and inst.Transparency < 0.9", 1, true), "traverse CanCollide faux et transparent")
	H.ok(string.find(ctrl, "Config.Interior.MaxCasts", 1, true))
	H.ok(string.find(ctrl, "AmbienceCore.resume(", 1, true) and string.find(ctrl, "AmbienceCore.transitionSeconds(", 1, true))
	H.ok(string.find(ctrl, "Ski_Storm", 1, true) and string.find(ctrl, "stormLevel", 1, true) and string.find(ctrl, "haloLevel", 1, true))
	H.ok(string.find(ctrl, "for _ = 1, 10 do", 1, true), "tag Interior cherché sur 10 ancêtres")
	H.ok(not string.find(ctrl, "FireServer", 1, true))
end)

H.test("fondus audio et givre : Heartbeat connecté seulement pendant un fondu, déconnecté ensuite, sans allocation par frame", function()
	for _, f in { "AmbienceAudio", "FrostOverlay" } do
		local src = read("/StarterPlayer/StarterPlayerScripts/Ambience/" .. f .. ".luau")
		H.ok(string.find(src, "RunService.Heartbeat:Connect(fadeStep)", 1, true), f .. " Heartbeat")
		H.ok(string.find(src, "Disconnect()", 1, true), f .. " déconnexion")
		local a, b = string.find(src, "local function fadeStep", 1, true), string.find(src, "function %w+%.update")
		H.ok(a and b, f .. " fadeStep")
		local body = string.sub(src, a, b)
		H.ok(not string.find(body, "Vector3.new", 1, true) and not string.find(body, "Instance.new", 1, true) and not string.find(body, "{}", 1, true), f .. " fadeStep sans allocation")
	end
end)

H.test("NightLights : Model tagué (fenêtres, enseignes) piloté par ses pièces ; lampe Part avec Light enfant ou Model avec Light", function()
	local src = read("/StarterPlayer/StarterPlayerScripts/Ambience/NightLights.luau")
	H.ok(string.find(src, 'inst:IsA("Model")', 1, true) and string.find(src, "GetDescendants()", 1, true) and string.find(src, "#found < 60", 1, true))
	H.ok(string.find(src, 'FindFirstChildWhichIsA("Light", true)', 1, true), "Light enfant, y compris sous un Model")
	H.ok(string.find(src, "GetPivot()", 1, true), "position d'un Model")
	local tags = {
		{ "/ServerScriptService/Village/VillageBuilder.luau", { "NightWindow", "NightSign", "NightLamp", "Interior" } },
		{ "/ServerScriptService/Tracks/DecorSwap.luau", { "NightWindow", "NightLamp", "Interior" } },
		{ "/ServerScriptService/Tracks/SignBuilder.luau", { "NightLamp" } },
		{ "/ServerScriptService/Lifts/LiftService.server.luau", { "Interior" } },
	}
	for _, f in tags do
		local text = read(f[1])
		for _, tag in f[2] do
			H.ok(string.find(text, '"' .. tag .. '"', 1, true), f[1] .. " pose " .. tag)
		end
	end
	for _, tag in { Config.Night.Tags.lamp, Config.Night.Tags.window, Config.Night.Tags.sign, Config.Interior.Tag } do
		H.ok(#tag > 0)
	end
end)

H.finish("ambience_events")
