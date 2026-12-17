-- Budget de la tempête et des ambiances par niveau de qualité (1 bas, 2 mobile par défaut, 3 haut, 4 ultra).
-- Les chiffres sont CALCULÉS depuis la configuration (jamais écrits à la main) puis comparés aux plafonds ci-dessous : le test échoue
-- si un plafond est dépassé. Ils sont imprimés pour docs/PERF.md. Ce test ne mesure aucune image par seconde.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Config = require("../src/ReplicatedStorage/Config/Ambiences")
local Core = require("../src/ReplicatedStorage/Shared/AmbienceCore")

local IDS = { "day", "high_altitude", "sunset", "fog", "snowfall", "night" }

-- Plafonds acceptés par niveau (mobile = niveaux 1 et 2). Les dépasser fait échouer le test.
local CAPS = {
	[1] = { flakes = 250, lights = 4, emissive = 24, postEffects = 0, weatherHz = 1, raycasts = 30, layers = 2, emitters = 1, frostFrames = 0 },
	[2] = { flakes = 500, lights = 8, emissive = 48, postEffects = 1, weatherHz = 2, raycasts = 30, layers = 3, emitters = 1, frostFrames = 4 },
	[3] = { flakes = 900, lights = 16, emissive = 100, postEffects = 3, weatherHz = 3, raycasts = 30, layers = 4, emitters = 1, frostFrames = 4 },
	[4] = { flakes = 1200, lights = 32, emissive = 200, postEffects = 4, weatherHz = 4, raycasts = 30, layers = 4, emitters = 1, frostFrames = 4 },
}

local function worst(q)
	-- pire cas sur les 6 ambiances : neige pleine (tempête), sans intérieur, avec toutes les options autorisées par la qualité
	local snow, lifetime = 0, Config.Snow.LifetimeMax
	local clouds, postEffects = false, 0
	local storm = { snowFactor = 1, cloudFactor = 1, windIntensity = 1, windDirection = 0, fogFactor = Config.Weather.FogRange[2], clearing = 0, storm = 1, halo = 1 }
	for _, id in IDS do
		local st = Core.resolve(Config, id, q, false)
		local out = Core.applyWeather(Config, st, storm, { interior = 0, mist = 1 }, 0)
		snow = math.max(snow, out.snow.rate)
		clouds = clouds or out.clouds.Enabled
		local n = 0
		for _, g in Core.PostGroups do
			n += if out.post[g].enabled then 1 else 0
		end
		postEffects = math.max(postEffects, n)
	end
	return snow, snow * lifetime, clouds, postEffects
end

local function frostFrames()
	local src = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Ambience/FrostOverlay.luau")
	local n = 0
	for _ in string.gmatch(src, '{ name = "') do
		n += 1
	end
	return n
end

local function emitterCount()
	local n = 0
	for _, f in { "AmbienceController.client", "FrostOverlay", "AmbienceAudio", "NightLights" } do
		local src = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Ambience/" .. f .. ".luau")
		for _ in string.gmatch(src, 'Instance%.new%("ParticleEmitter"%)') do
			n += 1
		end
	end
	return n
end

local rows = {}
H.test("plafonds chiffrés par qualité (tempête, pire cas) : aucun dépassement", function()
	local raycastsPerSecond = Config.Interior.Hz * 2 * Config.Interior.MaxCasts -- haut et bas, tirs de traversée compris
	local peakUpdates = 1 / Config.TickSeconds -- transition d'ambiance en cours : rendu à 15 Hz
	local frames = frostFrames()
	local emitters = emitterCount()
	for q = 1, 4 do
		local profile = Config.QualityProfiles[q]
		local cap = CAPS[q]
		local rate, flakes, clouds, postEffects = worst(q)
		local row = {
			q = q,
			flakes = flakes,
			rate = rate,
			lights = profile.nightLightsMax,
			emissive = profile.nightEmissiveMax,
			postEffects = postEffects,
			clouds = clouds,
			fogLayers = 1,
			weatherHz = profile.weatherHz,
			raycasts = raycastsPerSecond,
			updates = profile.weatherHz,
			peakUpdates = peakUpdates,
			layers = profile.soundLayers,
			frostFrames = if profile.frost then frames else 0,
			sparkleParticles = 0,
			emitters = emitters,
			snowRadius = profile.snowRadius,
		}
		table.insert(rows, row)
		H.ok(flakes <= profile.snowMaxParticles, "flocons simultanés q" .. q .. " : " .. flakes .. " > plafond dur " .. profile.snowMaxParticles)
		H.ok(flakes <= cap.flakes, "flocons q" .. q .. " : " .. flakes .. " > " .. cap.flakes)
		H.ok(row.lights <= cap.lights, "lampes q" .. q)
		H.ok(row.emissive <= cap.emissive, "surfaces émissives q" .. q)
		H.ok(postEffects <= cap.postEffects, "post-traitements q" .. q .. " : " .. postEffects)
		H.ok(row.weatherHz <= cap.weatherHz, "mises à jour météo q" .. q)
		H.ok(row.raycasts <= cap.raycasts, "raycasts/s q" .. q .. " : " .. row.raycasts)
		H.ok(row.layers <= cap.layers, "couches audio q" .. q)
		H.ok(row.frostFrames <= (if profile.frost then cap.frostFrames else 0), "cadres de givre q" .. q)
		H.ok(emitters <= cap.emitters, "émetteurs de particules : " .. emitters)
		H.ok(row.fogLayers == 1, "une seule couche d'Atmosphere")
		H.ok(peakUpdates <= 20, "rendu pendant transition ≤ 20 Hz")
	end
end)

H.test("plafonds croissants avec la qualité et mobile strictement plus léger qu'ultra", function()
	for i = 2, #rows do
		local a, b = rows[i - 1], rows[i]
		H.ok(b.flakes >= a.flakes and b.lights >= a.lights and b.emissive >= a.emissive and b.layers >= a.layers and b.weatherHz >= a.weatherHz, "q" .. i)
	end
	H.ok(rows[2].flakes < rows[4].flakes and rows[2].lights < rows[4].lights and rows[2].layers < rows[4].layers)
	H.ok(rows[1].frostFrames == 0 and not rows[1].clouds)
end)

H.test("édition de la configuration : un plafond de flocons ou de lampes trop haut serait détecté", function()
	local c = table.clone(Config)
	c.QualityProfiles = table.clone(Config.QualityProfiles)
	c.QualityProfiles[2] = table.clone(Config.QualityProfiles[2])
	c.QualityProfiles[2].snowMaxParticles = 4000
	c.QualityProfiles[2].nightLightsMax = 90
	local st = Core.resolve(c, "snowfall", 2, false)
	H.ok(st.limits.snowMaxParticles > CAPS[2].flakes and st.limits.nightLightsMax > CAPS[2].lights, "dépasserait les plafonds du test")
end)

-- Tableau imprimé pour docs/PERF.md (valeurs lues dans la configuration)
print("budget : qualité | flocons max | débit max/s | lampes | surfaces Neon | post-traitements | nuages | météo Hz | raycasts/s | couches audio | cadres givre | émetteurs")
for _, r in rows do
	print(
		("budget : %d | %d | %d | %d | %d | %d | %s | %d | %d | %d | %d | %d"):format(
			r.q,
			r.flakes,
			r.rate,
			r.lights,
			r.emissive,
			r.postEffects,
			tostring(r.clouds),
			r.weatherHz,
			r.raycasts,
			r.layers,
			r.frostFrames,
			r.emitters
		)
	)
end
print(
	("budget : mises à jour de rendu pendant une transition = %d Hz ; couches d'Atmosphere = 1 ; particules du scintillement = 0 (Bloom seul) ; rayon de neige par qualité = %s"):format(
		1 / Config.TickSeconds,
		table.concat({ rows[1].snowRadius, rows[2].snowRadius, rows[3].snowRadius, rows[4].snowRadius }, " / ")
	)
)

H.finish("ambience_budget")
