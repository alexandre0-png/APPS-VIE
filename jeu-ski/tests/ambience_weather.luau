-- Tests météo vivante : weatherAt (déterminisme, bornes, continuité, éclaircies, rafales), lissage, vent, intérieur, brume basse,
-- scintillement, givre, aurore, mixage audio, validation des nouveaux champs, réglage weather_frost, NightLights (défauts bas).
local H = require("./lib/harness")
local fs = require("@lune/fs")
local Config = require("../src/ReplicatedStorage/Config/Ambiences")
local Core = require("../src/ReplicatedStorage/Shared/AmbienceCore")
local UI = require("../src/ReplicatedStorage/Config/UI")
local Sounds = require("../src/ReplicatedStorage/Config/Sounds")
local Settings = require("../src/ReplicatedStorage/Shared/UI/Settings")

local IDS = { "day", "high_altitude", "sunset", "fog", "snowfall", "night" }
local NAN, INF = 0 / 0, math.huge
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
local function rejects(mut): boolean
	local c = deep(Config)
	mut(c)
	local ok, res = pcall(Core.validate, c)
	return ok and #res > 0
end
local BASE = 1765900800

H.test("configuration météo complète valide (météo, vent, intérieur, brume, givre, aurore, audio, profils)", function()
	H.eq(#Core.validate(Config), 0, table.concat(Core.validate(Config), " ; "))
	for _, id in IDS do
		H.ok(Config.Weather.Profiles[id] and Config.Audio.Weights[id], id)
	end
end)

H.test("weatherAt : déterministe (mêmes entrées = mêmes sorties) pour les 6 ambiances", function()
	for _, id in IDS do
		for _, t in { 0, 1, 77.5, BASE, BASE + 1234.5 } do
			local a, b = Core.weatherAt(Config, id, t), Core.weatherAt(Config, id, t)
			for k, v in a do
				H.eq(b[k], v, id .. "." .. k)
			end
		end
	end
end)

H.test("weatherAt : toutes valeurs finies et bornées sur 6 ambiances x 2 jours (pas de 7 s)", function()
	local fr = Config.Weather.FogRange
	for _, id in IDS do
		for i = 0, 24700 do
			local w = Core.weatherAt(Config, id, BASE + i * 7)
			H.ok(w.snowFactor >= 0 and w.snowFactor <= 1, id .. " snow")
			H.ok(w.cloudFactor >= 0 and w.cloudFactor <= 1, id .. " cloud")
			H.ok(w.windIntensity >= 0 and w.windIntensity <= 1, id .. " wind")
			H.ok(w.windDirection >= 0 and w.windDirection < 360, id .. " dir " .. w.windDirection)
			H.ok(w.fogFactor >= fr[1] and w.fogFactor <= fr[2], id .. " fog")
			H.ok(w.clearing >= 0 and w.clearing <= 1, id .. " clearing")
		end
	end
end)

H.test("weatherAt : t NaN, infini, négatif ou chaîne ne produit ni NaN ni erreur ; id inconnu = ambiance par défaut", function()
	for _, t in { NAN, INF, -INF, -1, -1e15, 1e300, "x" :: any, nil :: any } do
		local w = Core.weatherAt(Config, "snowfall", t)
		for k, v in w do
			H.ok(v == v and v ~= INF and v ~= -INF, k .. " pour t=" .. tostring(t))
		end
	end
	local a, b = Core.weatherAt(Config, "inconnue", 500), Core.weatherAt(Config, Config.Default, 500)
	H.eq(a.windIntensity, b.windIntensity)
	H.eq(Core.weatherAt(Config, nil, 500).fogFactor, b.fogFactor)
end)

H.test("weatherAt : continuité (aucun saut brutal d'une seconde à l'autre ; le lissage client adoucit les rafales) sur une heure", function()
	for _, id in IDS do
		local prev = Core.weatherAt(Config, id, BASE)
		for i = 1, 3600 do
			local w = Core.weatherAt(Config, id, BASE + i)
			H.ok(math.abs(w.snowFactor - prev.snowFactor) < 0.06, id .. " snow saut à " .. i)
			H.ok(math.abs(w.windIntensity - prev.windIntensity) < 0.3, id .. " vent saut à " .. i)
			H.ok(math.abs(w.fogFactor - prev.fogFactor) < 0.06, id .. " brouillard saut à " .. i)
			H.ok(math.abs(w.clearing - prev.clearing) < 0.1, id .. " éclaircie saut à " .. i)
			local d = math.abs(w.windDirection - prev.windDirection)
			H.ok(math.min(d, 360 - d) < 2, id .. " direction saut")
			prev = w
		end
	end
end)

H.test("rafales : l'intensité du vent n'est jamais sous la base et dépasse la base pendant une rafale", function()
	for _, id in IDS do
		local base, gust = Config.Weather.Profiles[id].wind.base, Config.Weather.Profiles[id].wind.gust
		local top, anyGust = 0, false
		for i = 0, 7200 do
			local w = Core.weatherAt(Config, id, BASE + i)
			H.ok(w.windIntensity >= base - 1e-9, id .. " sous la base")
			top = math.max(top, w.windIntensity)
			anyGust = anyGust or w.windIntensity > base + gust * 0.3
		end
		H.ok(top <= math.min(1, base + gust) + 1e-9, id .. " au-dessus de base + rafale")
		H.ok(anyGust, id .. " aucune rafale en 2 h")
	end
end)

H.test("éclaircies : la neige baisse pendant une éclaircie (snowfall), jamais en dehors, nuages aussi", function()
	local minDuring, maxOutside, sawClear = 1, 0, false
	local p = Config.Weather.Profiles.snowfall
	for i = 0, 3600 do
		local w = Core.weatherAt(Config, "snowfall", BASE + i)
		if w.clearing > 0.99 then
			sawClear = true
			minDuring = math.min(minDuring, w.snowFactor)
			H.ok(w.cloudFactor <= 1 - p.clearing.cloudDepth * 0.99, "nuages")
			H.ok(w.snowFactor <= (1 - p.clearing.depth * 0.99) + 1e-9, "neige sous 1 - depth")
		elseif w.clearing == 0 then
			maxOutside = math.max(maxOutside, 1 - w.snowFactor)
		end
	end
	H.ok(sawClear, "aucune éclaircie en 1 h")
	H.ok(minDuring < 0.3, "neige pendant éclaircie : " .. minDuring)
	H.ok(maxOutside <= p.snow.amplitude + 1e-9, "hors éclaircie la baisse reste dans l'amplitude de la vague")
	for _, id in { "day", "high_altitude", "sunset", "night" } do
		for i = 0, 3600, 5 do
			H.eq(Core.weatherAt(Config, id, BASE + i).clearing, 0, id)
		end
	end
end)

H.test("brouillard : le facteur monte et descend nettement dans fog et reste modéré le jour", function()
	local lo, hi = 9, 0
	for i = 0, 3600 do
		local f = Core.weatherAt(Config, "fog", BASE + i).fogFactor
		lo, hi = math.min(lo, f), math.max(hi, f)
	end
	H.ok(hi - lo > 0.4, "amplitude " .. (hi - lo))
	local lo2, hi2 = 9, 0
	for i = 0, 3600 do
		local f = Core.weatherAt(Config, "day", BASE + i).fogFactor
		lo2, hi2 = math.min(lo2, f), math.max(hi2, f)
	end
	H.ok(hi2 - lo2 < hi - lo)
end)

H.test("smoothWeather : converge sans dépasser, direction par le plus court arc, en place, dt/tau invalides sûrs", function()
	local cur = { windIntensity = 0, windDirection = 350, snowFactor = 1 }
	local goal = { windIntensity = 1, windDirection = 10, snowFactor = 0 }
	local same = Core.smoothWeather(cur, goal, 1, 6)
	H.ok(same == cur, "modifié en place")
	H.ok(cur.windIntensity > 0 and cur.windIntensity < 1)
	H.ok(cur.windDirection > 350 or cur.windDirection < 10, "arc court via 0 : " .. cur.windDirection)
	for _ = 1, 200 do
		Core.smoothWeather(cur, goal, 1, 6)
	end
	near(cur.windIntensity, 1, 1e-6)
	near(cur.snowFactor, 0, 1e-6)
	local c2 = { windIntensity = 0.5, windDirection = 90 }
	Core.smoothWeather(c2, { windIntensity = 1, windDirection = 270 }, NAN, NAN)
	H.ok(c2.windIntensity == c2.windIntensity and c2.windDirection == c2.windDirection)
	Core.smoothWeather(c2, { windIntensity = 0, windDirection = 270 }, -5, 0)
	H.ok(c2.windIntensity <= 0.5 + 1e-9 and c2.windIntensity >= 0)
	local copy = Core.smoothWeather(nil, goal, 1, 6)
	H.ok(copy ~= goal and copy.windIntensity == 1)
end)

H.test("windVector : orientation, intensité 0..1, valeurs invalides = calme", function()
	local x, z = Core.windVector(1, 90, 28)
	near(x, 28, 1e-9)
	near(z, 0, 1e-9)
	local x2, z2 = Core.windVector(0.5, 0, 28)
	near(x2, 0, 1e-9)
	near(z2, -14, 1e-9)
	local x3, z3 = Core.windVector(9, 0, 28)
	near(math.sqrt(x3 * x3 + z3 * z3), 28, 1e-9, "intensité bornée à 1")
	for _, bad in { NAN, INF, -INF, -1 } do
		local a, b = Core.windVector(bad, bad, 28)
		H.ok(a == a and b == b and math.abs(a) <= 28 and math.abs(b) <= 28)
	end
	local z0, z1 = Core.windVector(1, 45, -5)
	H.eq(z0, 0)
	H.eq(z1 == 0 or z1 == -0, true)
end)

H.test("applyWeather : neige toujours sous le plafond dur, éclaircie réduit la neige, copie sans modifier l'état", function()
	for q = 1, 4 do
		local st = Core.resolve(Config, "snowfall", q, false)
		local rate0 = st.snow.rate
		local clear = { snowFactor = 0.1, cloudFactor = 0.5, windIntensity = 0.4, windDirection = 90, fogFactor = 1, clearing = 1 }
		local full = { snowFactor = 1, cloudFactor = 1, windIntensity = 0.4, windDirection = 90, fogFactor = 1, clearing = 0 }
		local a = Core.applyWeather(Config, st, full, { interior = 0, mist = 0 }, BASE)
		local b = Core.applyWeather(Config, st, clear, { interior = 0, mist = 0 }, BASE)
		H.eq(a.snow.rate, rate0)
		H.ok(b.snow.rate < a.snow.rate, "éclaircie réduit la neige q" .. q)
		H.ok(a.snow.rate * Config.Snow.LifetimeMax <= Config.QualityProfiles[q].snowMaxParticles)
		H.ok(b.clouds.Cover < a.clouds.Cover)
		H.eq(st.snow.rate, rate0, "état d'entrée intact")
		-- facteurs hostiles (NaN, > 1, négatif) : jamais plus que le débit de base
		for _, f in { NAN, 7, -3, INF } do
			local w = Core.applyWeather(Config, st, { snowFactor = f, cloudFactor = f, fogFactor = f, windIntensity = 0, windDirection = 0 }, { interior = f, mist = f }, BASE)
			H.ok(w.snow.rate <= rate0 and w.snow.rate >= 0, "snowFactor " .. tostring(f))
			H.ok(w.atmosphere.Haze >= 0 and w.atmosphere.Haze <= Config.Bounds.Haze[2])
			H.ok(w.atmosphere.Density >= 0 and w.atmosphere.Density <= 1)
			H.ok(w.clouds.Cover >= 0 and w.clouds.Cover <= 1)
		end
	end
end)

H.test("applyWeather : intérieur coupe la neige, brouillard module Density/Haze, brume basse renforce selon le profil mobile", function()
	local st = Core.resolve(Config, "snowfall", 4, false)
	local w = { snowFactor = 1, cloudFactor = 1, windIntensity = 0, windDirection = 0, fogFactor = 1, clearing = 0 }
	H.eq(Core.applyWeather(Config, st, w, { interior = 1, mist = 0 }, BASE).snow.rate, 0)
	local half = Core.applyWeather(Config, st, w, { interior = 0.5, mist = 0 }, BASE).snow.rate
	H.ok(half > 0 and half < st.snow.rate)
	local dense = Core.applyWeather(Config, st, { snowFactor = 1, cloudFactor = 1, windIntensity = 0, windDirection = 0, fogFactor = 1.4, clearing = 0 }, { interior = 0, mist = 0 }, BASE)
	local thin = Core.applyWeather(Config, st, { snowFactor = 1, cloudFactor = 1, windIntensity = 0, windDirection = 0, fogFactor = 0.6, clearing = 0 }, { interior = 0, mist = 0 }, BASE)
	H.ok(dense.atmosphere.Haze > thin.atmosphere.Haze and dense.atmosphere.Density > thin.atmosphere.Density)
	local ultra = Core.applyWeather(Config, st, w, { interior = 0, mist = 1 }, BASE)
	local mobile = Core.applyWeather(Config, Core.resolve(Config, "snowfall", 2, false), w, { interior = 0, mist = 1 }, BASE)
	local plain = Core.applyWeather(Config, st, w, { interior = 0, mist = 0 }, BASE)
	H.ok(ultra.atmosphere.Haze > plain.atmosphere.Haze, "brume basse renforcée")
	H.ok(mobile.atmosphere.Haze / Core.resolve(Config, "snowfall", 2, false).atmosphere.Haze < ultra.atmosphere.Haze / st.atmosphere.Haze, "profil mobile plus léger")
end)

H.test("lowFogFactor : 1 au ras du sol, 0 en altitude, monotone décroissant, entrées invalides = 0", function()
	local lf = Config.LowFog
	H.eq(Core.lowFogFactor(Config, 0), 1)
	H.eq(Core.lowFogFactor(Config, lf.LowHeight), 1)
	H.eq(Core.lowFogFactor(Config, lf.HighHeight), 0)
	H.eq(Core.lowFogFactor(Config, 1e9), 0)
	H.eq(Core.lowFogFactor(Config, -50), 1)
	local prev = 2
	for h = 0, 60 do
		local f = Core.lowFogFactor(Config, h)
		H.ok(f <= prev and f >= 0 and f <= 1)
		prev = f
	end
	H.eq(Core.lowFogFactor(Config, nil), 0)
	H.eq(Core.lowFogFactor(Config, NAN), 0)
end)

H.test("intérieur : décision (distance, tag), hystérésis à N lectures, aucune bascule sur lecture isolée", function()
	local i = Config.Interior
	H.eq(Core.interiorCovered(Config, nil, false), false)
	H.eq(Core.interiorCovered(Config, 5, false), true)
	H.eq(Core.interiorCovered(Config, i.RoofDistance + 1, false), false, "arbre ou toit haut sans tag")
	H.eq(Core.interiorCovered(Config, i.RoofDistance + 1, true), true, "zone taguée Interior")
	H.eq(Core.interiorCovered(Config, i.RayLength + 1, true), false)
	for _, bad in { NAN, -1, INF, "x" :: any } do
		H.eq(Core.interiorCovered(Config, bad, true), false)
	end
	local st = { covered = false, streak = 0 }
	Core.interiorUpdate(st, true, i.Confirm)
	H.eq(st.covered, false, "une lecture ne suffit pas")
	Core.interiorUpdate(st, false, i.Confirm)
	Core.interiorUpdate(st, true, i.Confirm)
	H.eq(st.covered, false, "lecture opposée remet le compteur à zéro")
	for _ = 1, i.Confirm do
		Core.interiorUpdate(st, true, i.Confirm)
	end
	H.eq(st.covered, true)
	local flips, prev = 0, st.covered
	for k = 1, 100 do
		local now = Core.interiorUpdate(st, k % 2 == 0, i.Confirm) -- lectures alternées : bruit
		if now ~= prev then
			flips += 1
		end
		prev = now
	end
	H.eq(flips, 0, "bruit alterné sans bascule")
end)

H.test("scintillement : seulement jour dégagé, soleil haut, sans neige, qualité autorisée ; borné 0..1", function()
	H.eq(Core.sparkleLevel(Config, 13, 0.1, 0, false), 0, "qualité 1-2 / réduire-effets")
	H.ok(Core.sparkleLevel(Config, 13, 0.1, 0, true) > 0.5, "grand beau")
	H.eq(Core.sparkleLevel(Config, 22.5, 0.1, 0, true), 0, "nuit")
	H.eq(Core.sparkleLevel(Config, 17.6, 0.1, 0, true), 0, "coucher : soleil bas")
	H.eq(Core.sparkleLevel(Config, 13, 1, 0, true), 0, "ciel couvert")
	H.eq(Core.sparkleLevel(Config, 13, 0.1, Config.Sparkle.SnowCutoff, true), 0, "neige qui tombe")
	for _, bad in { NAN, INF, -INF, -5 } do
		local v = Core.sparkleLevel(Config, bad, bad, bad, true)
		H.ok(v == v and v >= 0 and v <= 1)
	end
	local day = Core.resolve(Config, "day", 4, false)
	local r = { snowFactor = 1, cloudFactor = 1, windIntensity = 0, windDirection = 0, fogFactor = 1, clearing = 0 }
	local lit = Core.applyWeather(Config, day, r, { interior = 0, mist = 0 }, BASE)
	H.ok(lit.post.bloom.values.Intensity > day.post.bloom.values.Intensity)
	H.ok(lit.post.bloom.values.Intensity <= Config.Bounds.Intensity[2])
	H.ok(lit.post.bloom.values.Intensity - day.post.bloom.values.Intensity <= Config.Sparkle.MaxBloom + 1e-9)
	H.eq(Core.applyWeather(Config, Core.resolve(Config, "day", 2, false), r, { interior = 0, mist = 0 }, BASE).sparkle, 0, "qualité 2")
	H.eq(Core.applyWeather(Config, Core.resolve(Config, "day", 4, true), r, { interior = 0, mist = 0 }, BASE).sparkle, 0, "réduire les effets")
end)

H.test("givre : neige x vent x (1 - intérieur), nul sans vent ou sans neige, borné 0..1", function()
	local cap = 200
	H.eq(Core.frostLevel(Config, 0, cap, 1, 0), 0)
	H.eq(Core.frostLevel(Config, 180, cap, Config.Frost.WindThreshold, 0), 0)
	H.ok(Core.frostLevel(Config, 180, cap, 1, 0) > 0.9)
	H.eq(Core.frostLevel(Config, 180, cap, 1, 1), 0, "intérieur")
	H.ok(Core.frostLevel(Config, 180, cap, 0.65, 0) < Core.frostLevel(Config, 180, cap, 1, 0))
	H.ok(Core.frostLevel(Config, 90, cap, 1, 0) < Core.frostLevel(Config, 180, cap, 1, 0) + 1e-9)
	for _, bad in { NAN, INF, -INF, -3, 1e300 } do
		local v = Core.frostLevel(Config, bad, bad, bad, bad)
		H.ok(v == v and v >= 0 and v <= 1, tostring(bad))
	end
	-- accueil des ambiances : beau temps = aucun givre ; chute de neige forte = givre
	local sf = Core.resolve(Config, "snowfall", 4, false)
	H.eq(Core.frostLevel(Config, Core.resolve(Config, "day", 4, false).snow.rate, 200, 1, 0), 0)
	H.ok(Core.frostLevel(Config, sf.snow.rate, sf.limits.snowMaxParticles / Config.Snow.LifetimeMax, 0.9, 0) > 0.3)
end)

H.test("aurore : nuit seulement, mélange borné par Strength, désactivée aux qualités basses", function()
	local night = Core.resolve(Config, "night", 4, false)
	local day = Core.resolve(Config, "day", 4, false)
	local r = { snowFactor = 1, cloudFactor = 1, windIntensity = 0, windDirection = 0, fogFactor = 1, clearing = 0 }
	local env = { interior = 0, mist = 0 }
	local a = Core.applyWeather(Config, night, r, env, BASE)
	H.ok(a.atmosphere.Decay[2] ~= night.atmosphere.Decay[2], "Decay teinté la nuit")
	for k = 1, 3 do
		local maxShift = Config.Aurora.Strength * 255 + 1e-6
		H.ok(math.abs(a.atmosphere.Decay[k] - night.atmosphere.Decay[k]) <= maxShift, "teinte discrète")
	end
	H.eq(Core.applyWeather(Config, day, r, env, BASE).atmosphere.Decay[2], day.atmosphere.Decay[2], "jour inchangé")
	local low = Core.applyWeather(Config, Core.resolve(Config, "night", 1, false), r, env, BASE)
	H.eq(low.atmosphere.Decay[2], Config.Presets.night.atmosphere.Decay[2], "qualité 1 : aucune aurore")
	local c1, c2 = Core.auroraColor(Config, 0), Core.auroraColor(Config, Config.Aurora.PeriodSeconds / 4)
	H.ok(c1[2] ~= c2[2], "la teinte glisse lentement")
	for _, bad in { NAN, INF } do
		local c = Core.auroraColor(Config, bad)
		H.ok(c[1] == c[1] and c[3] == c[3])
	end
end)

H.test("cohérence cycle/lampes : lampes allumées seulement quand le soleil est bas (coucher 0,6, nuit 1)", function()
	for _, id in IDS do
		local p = Config.Presets[id]
		local el = Core.sunElevationDeg(p.lighting.ClockTime)
		if p.lamps > 0 then
			H.ok(el <= 12, id .. " lampes allumées avec soleil à " .. el)
		else
			H.ok(el > 12, id .. " lampes éteintes soleil bas " .. el)
		end
	end
	H.ok(Config.Presets.night.lamps > Config.Presets.sunset.lamps and Config.Presets.sunset.lamps > 0)
	H.eq(Config.Night.Tags.lamp, "NightLamp")
	H.eq(Config.Night.Tags.window, "NightWindow")
	H.eq(Config.Night.Tags.sign, "NightSign")
end)

H.test("ombres longues au coucher : soleil bas (< 12 degrés), ombres douces mais lisibles, nuit sans soleil", function()
	local s = Config.Presets.sunset
	H.ok(Core.sunElevationDeg(s.lighting.ClockTime) < 12 and Core.sunElevationDeg(s.lighting.ClockTime) > 0)
	H.ok(s.lighting.ShadowSoftness <= 0.3)
	H.ok(Core.sunElevationDeg(Config.Presets.night.lighting.ClockTime) < 0)
	near(Core.sunElevationDeg(12), 90, 1e-9)
	near(Core.sunElevationDeg(6), 0, 1e-9)
	H.ok(Core.sunElevationDeg(NAN) == Core.sunElevationDeg(12))
	H.ok(Core.sunElevationDeg(30) == Core.sunElevationDeg(6))
end)

H.test("mixage audio : ambiances, vent léger puis fort selon l'intensité, nuit presque silencieuse", function()
	local calm = Core.mixSounds(Config, Sounds, "day", { windIntensity = 0.1 }, 0, 4).volumes
	local gale = Core.mixSounds(Config, Sounds, "day", { windIntensity = 1 }, 0, 4).volumes
	H.ok(calm.ambiance_montagne_loop > 0.2, "montagne le jour")
	H.ok(calm.vent_leger_loop > 0 and calm.vent_fort_loop == 0, "vent léger seul")
	H.ok(gale.vent_fort_loop > 0 and gale.vent_leger_loop == 0, "vent fort seul")
	H.eq(calm.ambiance_nuit_loop, 0)
	local night = Core.mixSounds(Config, Sounds, "night", { windIntensity = 0.05 }, 0, 4).volumes
	H.ok(night.ambiance_nuit_loop > 0 and night.ambiance_nuit_loop <= 0.25 * 0.4 + 1e-9, "nuit très basse")
	H.eq(night.ambiance_montagne_loop, 0)
	H.ok(night.ambiance_nuit_loop < calm.ambiance_montagne_loop)
	-- fondu enchaîné vent léger -> fort : somme jamais nulle au milieu
	for i = 0, 100 do
		local v = Core.mixSounds(Config, Sounds, "snowfall", { windIntensity = i / 100 }, 0, 4).volumes
		if i >= 30 then
			H.ok(v.vent_leger_loop + v.vent_fort_loop > 0.05, "creux de vent à " .. i)
		end
	end
end)

H.test("mixage audio : intérieur étouffe, plafond de couches, volumes bornés 0..1 (valeurs hostiles)", function()
	local out = Core.mixSounds(Config, Sounds, "snowfall", { windIntensity = 0.7 }, 0, 4).volumes
	local inn = Core.mixSounds(Config, Sounds, "snowfall", { windIntensity = 0.7 }, 1, 4).volumes
	for k, v in out do
		H.ok(inn[k] <= v * Config.Audio.InteriorGain + 1e-9, k)
	end
	for layers = 0, 4 do
		local m = Core.mixSounds(Config, Sounds, "snowfall", { windIntensity = 0.7 }, 0, layers).volumes
		local n = 0
		for _, v in m do
			n += if v > 0 then 1 else 0
		end
		H.ok(n <= layers, "couches " .. n .. " > " .. layers)
	end
	for _, bad in { NAN, INF, -INF, -2, 99 } do
		for _, v in Core.mixSounds(Config, Sounds, "day", { windIntensity = bad }, bad, bad).volumes do
			H.ok(v == v and v >= 0 and v <= 1)
		end
	end
	H.eq(next(Core.mixSounds(Config, Sounds, "inconnue", nil, nil, 4).volumes) ~= nil, true, "id inconnu = ambiance par défaut")
end)

H.test("mixage audio : clé absente, id 0, catalogue vide ou invalide = silence sans erreur, jamais d'id inventé", function()
	local broken = { ambiance_montagne_loop = { id = 0, loop = true, vol = 0.3 }, vent_leger_loop = { id = NAN, vol = 0.3 }, vent_fort_loop = { id = 12.5, vol = 1 }, ambiance_nuit_loop = "x" }
	local m = Core.mixSounds(Config, broken, "day", { windIntensity = 0.5 }, 0, 4)
	H.eq(next(m.volumes), nil, "aucune couche valide")
	for _, cat in { {}, nil :: any, "x" :: any, 5 :: any } do
		local ok, res = pcall(Core.mixSounds, Config, cat, "day", { windIntensity = 0.5 }, 0, 4)
		H.ok(ok and next(res.volumes) == nil, "catalogue " .. tostring(cat))
	end
	H.eq(Core.soundId(Sounds, "clef_absente"), nil)
	H.eq(Core.soundId(Sounds, nil), nil)
	H.ok(Core.soundId(Sounds, "vent_fort_loop") ~= nil)
	for _, layer in Config.Audio.Layers do
		H.ok(Sounds[layer.key] ~= nil, "clé existante dans Config/Sounds : " .. layer.key)
	end
	local src = read("/StarterPlayer/StarterPlayerScripts/Ambience/AmbienceAudio.luau")
	H.ok(not string.find(src, "rbxassetid://%d"), "aucun id codé en dur")
end)

H.test("fadeVolume : fondu linéaire borné, instantané impossible, valeurs invalides sûres", function()
	near(Core.fadeVolume(0, 1, 1, 4), 0.25, 1e-9)
	near(Core.fadeVolume(1, 0, 2, 4), 0.5, 1e-9)
	near(Core.fadeVolume(0.9, 1, 100, 4), 1, 1e-9)
	near(Core.fadeVolume(NAN, 0.5, 1, 4), 0.25, 1e-9)
	near(Core.fadeVolume(0.5, 0.5, 1, 4), 0.5, 1e-9)
	near(Core.fadeVolume(0, 1, -3, 4), 0, 1e-9)
	near(Core.fadeVolume(0, 1, 1, 0), 1, 1e-9)
end)

H.test("validate refuse des paramètres météo invalides (périodes, bornes, couleurs, tags, disable, HeightAbove)", function()
	H.ok(rejects(function(c)
		c.Weather.Profiles.day.wind.gustPeriod = 0
	end))
	H.ok(rejects(function(c)
		c.Weather.Profiles.snowfall.snow.amplitude = 2
	end))
	H.ok(rejects(function(c)
		c.Weather.Profiles.snowfall.clearing.durationSeconds = 9999
	end))
	H.ok(rejects(function(c)
		c.Weather.Profiles.fog.fog.periodSeconds = NAN
	end))
	H.ok(rejects(function(c)
		c.Weather.Profiles.night = nil
	end))
	H.ok(rejects(function(c)
		c.Weather.Profiles.aurore = c.Weather.Profiles.day
	end))
	H.ok(rejects(function(c)
		c.Weather.FogRange = { 2, 1 }
	end))
	H.ok(rejects(function(c)
		c.Interior.RoofDistance = 99
	end))
	H.ok(rejects(function(c)
		c.Interior.Confirm = 0
	end))
	H.ok(rejects(function(c)
		c.LowFog.HighHeight = c.LowFog.LowHeight
	end))
	H.ok(rejects(function(c)
		c.Sparkle.FullElevation = 1
	end))
	H.ok(rejects(function(c)
		c.Frost.Color = { 1, 2 }
	end))
	H.ok(rejects(function(c)
		c.Aurora.Strength = 1
	end))
	H.ok(rejects(function(c)
		c.Audio.Layers.montagne.key = ""
	end))
	H.ok(rejects(function(c)
		c.Audio.Weights.day.montagne = 3
	end))
	H.ok(rejects(function(c)
		c.Audio.StrongFull = c.Audio.StrongFrom
	end))
	H.ok(
		rejects(function(c)
			c.Snow.HeightAbove = NAN
		end),
		"HeightAbove NaN"
	)
	H.ok(rejects(function(c)
		c.Snow.HeightAbove = 9999
	end))
	H.ok(
		rejects(function(c)
			c.Night.Tags.sign = c.Night.Tags.lamp
		end),
		"tags en double"
	)
	H.ok(rejects(function(c)
		c.Night.Tags.window = ""
	end))
	H.ok(rejects(function(c)
		c.ReduceEffects.disable.godrays = true
	end))
	H.ok(rejects(function(c)
		c.ReduceEffects.disable.bloom = "oui"
	end))
	H.ok(rejects(function(c)
		c.Presets.day.aurora = 2
	end))
end)

H.test("validate refuse des champs de profil qualité invalides (frost, sparkle, weatherHz, soundLayers, lowFog)", function()
	H.ok(rejects(function(c)
		c.QualityProfiles[1].frost = 1
	end))
	H.ok(rejects(function(c)
		c.QualityProfiles[2].sparkle = nil
	end))
	H.ok(rejects(function(c)
		c.QualityProfiles[3].weatherHz = 30
	end))
	H.ok(rejects(function(c)
		c.QualityProfiles[3].weatherHz = NAN
	end))
	H.ok(rejects(function(c)
		c.QualityProfiles[4].soundLayers = 2.5
	end))
	H.ok(rejects(function(c)
		c.QualityProfiles[4].soundLayers = 0
	end))
	H.ok(rejects(function(c)
		c.QualityProfiles[1].lowFog = 2
	end))
	H.ok(rejects(function(c)
		c.QualityProfiles[1].aurora = "oui"
	end))
end)

H.test("profils 1..4 : givre coupé au niveau 1, scintillement 3-4, fréquences et couches croissantes, aurore coupée niveau 1", function()
	local P = Config.QualityProfiles
	H.eq(P[1].frost, false)
	H.eq(P[2].frost and P[3].frost and P[4].frost, true)
	H.eq(P[1].sparkle or P[2].sparkle, false)
	H.eq(P[3].sparkle and P[4].sparkle, true)
	H.eq(P[1].aurora, false)
	for q = 2, 4 do
		H.ok(P[q].weatherHz >= P[q - 1].weatherHz and P[q].soundLayers >= P[q - 1].soundLayers and P[q].lowFog >= P[q - 1].lowFog)
	end
	for q = 1, 4 do
		H.ok(P[q].weatherHz <= 4, "météo <= 4 Hz")
		H.ok(1 / P[q].weatherHz >= 0.25)
	end
	H.ok(P[2].soundLayers < P[4].soundLayers or P[2].lowFog < P[4].lowFog)
end)

H.test("réglage weather_frost : toggle par défaut vrai, groupe graphismes, 6 langues, attribut posé par SettingsApply", function()
	local spec = UI.Settings.Spec.weather_frost
	H.ok(spec and spec.kind == "toggle" and spec.default == true)
	H.ok(table.find(UI.Settings.Order, "weather_frost"))
	local found = false
	for _, g in UI.Settings.Groups do
		if table.find(g.keys, "weather_frost") then
			found = true
			H.eq(g.id, "graphics")
		end
	end
	H.ok(found, "dans un groupe")
	local locale = read("/ReplicatedStorage/Config/LocaleUI.luau")
	H.ok(string.find(locale, '"ui.settings.weather_frost.label"', 1, true), "clé de langue")
	local defaults = Settings.defaults(UI.Settings)
	H.eq(defaults.weather_frost, true)
	H.eq(Settings.sanitizeValue(UI.Settings, "weather_frost", "oui"), true, "valeur invalide = défaut")
	H.eq(Settings.sanitizeValue(UI.Settings, "weather_frost", false), false)
	local apply = read("/StarterPlayer/StarterPlayerScripts/UIController/SettingsApply.luau")
	H.ok(string.find(apply, 'SetAttribute("Ski_WeatherFrost"', 1, true))
end)

H.test("contrôleur : raycasts <= 4 Hz filtrés, tag Interior, givre et sons coupés selon réglages, aucune remote", function()
	local ctrl = read("/StarterPlayer/StarterPlayerScripts/Ambience/AmbienceController.client.luau")
	for _, needle in
		{
			"RaycastParams.new()",
			"Config.Interior.Hz",
			"FilterDescendantsInstances",
			"CollectionService:HasTag",
			"Ski_WeatherFrost",
			"Ski_ReduceEffects",
			"FrostOverlay.update",
			"AmbienceAudio.update",
			"interiorUpdate",
			"windVector",
		}
	do
		H.ok(string.find(ctrl, needle, 1, true), needle)
	end
	H.ok(not string.find(ctrl, "FireServer", 1, true) and not string.find(ctrl, "InvokeServer", 1, true))
	local defs = read("/ReplicatedStorage/Remotes/Definitions.luau")
	H.ok(not string.find(defs, "Weather", 1, true) and not string.find(defs, "Frost", 1, true))
	local frost = read("/StarterPlayer/StarterPlayerScripts/Ambience/FrostOverlay.luau")
	H.ok(string.find(frost, "UIGradient", 1, true) and not string.find(frost, "ImageLabel", 1, true) and not string.find(frost, "rbxassetid", 1, true), "dégradés seuls")
	H.ok(string.find(frost, "Active = false", 1, true), "aucun clic capté")
	local audio = read("/StarterPlayer/StarterPlayerScripts/Ambience/AmbienceAudio.luau")
	H.ok(string.find(audio, "SoundGroup", 1, true) and string.find(audio, "Looped = true", 1, true) and string.find(audio, ":Pause()", 1, true))
end)

H.test("NightLights : défauts bas corrigés (Ski_Night initial faux, lampe déjà allumée ignorée, instance à plusieurs tags)", function()
	local src = read("/StarterPlayer/StarterPlayerScripts/Ambience/NightLights.luau")
	H.ok(string.find(src, 'SetAttribute("Ski_Night", false)', 1, true), "Ski_Night initialisé")
	H.ok(string.find(src, "if light.Enabled then", 1, true), "lampe allumée par le décor non pilotée")
	H.ok(string.find(src, "tagSets", 1, true) and string.find(src, "onUntagged", 1, true), "plusieurs tags")
	H.ok(string.find(src, "table.clear(tagSets)", 1, true), "nettoyage")
end)

H.finish("ambience_weather")
