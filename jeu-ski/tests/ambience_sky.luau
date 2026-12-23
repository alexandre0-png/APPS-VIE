-- Tests ciel, nuages, neige bornée, nuit : champs sky/clouds/lamps des 6 ambiances, blend, budget de particules,
-- sélection des éclairages, profils mobile/ultra, frontière client (aucune remote, NightLights).
local H = require("./lib/harness")
local fs = require("@lune/fs")
local Config = require("../src/ReplicatedStorage/Config/Ambiences")
local Core = require("../src/ReplicatedStorage/Shared/AmbienceCore")

local IDS = { "day", "high_altitude", "sunset", "fog", "snowfall", "night" }
local function near(a, b, eps, msg)
	H.ok(math.abs(a - b) <= eps, (msg or "") .. " : " .. tostring(a) .. " ~ " .. tostring(b))
end
local function read(rel)
	return fs.readFile("src" .. rel)
end
local function cloneWith(mut)
	local bad = table.clone(Config)
	bad.Presets = table.clone(Config.Presets)
	for id, p in Config.Presets do
		bad.Presets[id] = table.clone(p)
		for _, g in Core.Groups do
			bad.Presets[id][g] = table.clone(p[g])
		end
	end
	mut(bad)
	return table.concat(Core.validate(bad), " | ")
end

H.test("configuration complète toujours valide (ciel, nuages, lamps, neige, nuit)", function()
	H.eq(#Core.validate(Config), 0, table.concat(Core.validate(Config), " ; "))
end)

H.test("chaque ambiance définit sky.CelestialBodiesShown, un groupe clouds complet et lamps 0..1", function()
	for _, id in IDS do
		local p = Config.Presets[id]
		H.eq(type(p.sky.CelestialBodiesShown), "boolean", id)
		H.ok(p.clouds.Cover >= 0 and p.clouds.Cover <= 1 and p.clouds.Density >= 0 and p.clouds.Density <= 1, id .. " nuages")
		H.eq(type(p.clouds.Enabled), "boolean", id)
		H.ok(Core.isColor(p.clouds.Color), id .. " couleur nuages")
		H.ok(p.lamps >= 0 and p.lamps <= 1, id .. " lamps")
	end
end)

H.test("validate refuse champ ciel/nuage inconnu, booléen invalide, Cover hors bornes, lamps invalide", function()
	local text = cloneWith(function(c)
		c.Presets.day.clouds.Cove = 0.2
		c.Presets.day.clouds.Cover = 4
		c.Presets.fog.sky.CelestialBodiesShown = "oui"
		c.Presets.night.lamps = 3
		c.Presets.sunset.clouds.Color = { 0, 0 }
	end)
	H.ok(string.find(text, "clouds.Cove : champ inconnu", 1, true), text)
	H.ok(string.find(text, "clouds.Cover hors bornes", 1, true), text)
	H.ok(string.find(text, "CelestialBodiesShown : booléen", 1, true), text)
	H.ok(string.find(text, "night.lamps", 1, true), text)
	H.ok(string.find(text, "clouds.Color : couleur", 1, true), text)
end)

H.test("textures de ciel : un cubemap complet par ambiance, ids issus de assets/sky/ids.json, format et clés validés", function()
	local fs = require("@lune/fs")
	local serde = require("@lune/serde")
	local ids = serde.decode("json", fs.readFile("assets/sky/ids.json"))
	local seen: { [string]: boolean } = {}
	for id in pairs(Config.Presets) do
		local set = Config.SkyTextures[id]
		H.ok(set ~= nil, "ciel manquant pour l'ambiance " .. id)
		for _, face in ipairs({ "Bk", "Dn", "Ft", "Lf", "Rt", "Up" }) do
			local value = set["Skybox" .. face]
			local entry = ids[id .. "_" .. face]
			H.ok(entry ~= nil and entry.id ~= nil, "face non téléversée : " .. id .. "_" .. face)
			H.eq(value, "rbxassetid://" .. tostring(entry.id), id .. "." .. face)
			H.ok(not seen[value], "id de face en double : " .. value)
			seen[value] = true
		end
		H.eq(set.SunTextureId, nil, "soleil du moteur conservé")
	end
	H.ok(type(Config.SkyYawDegrees) == "number" and Config.SkyYawDegrees >= -180 and Config.SkyYawDegrees <= 360, "lacet du ciel")
	local text = cloneWith(function(c)
		c.SkyTextures = { day = { SkyboxBk = "rbxassetid://12345", SkyboxXx = "rbxassetid://1" }, inconnue = {} }
		c.SkyTextures.night = { SkyboxUp = "http://exemple" }
	end)
	H.ok(string.find(text, "SkyboxXx : champ inconnu", 1, true), text)
	H.ok(string.find(text, "SkyTextures.inconnue", 1, true), text)
	H.ok(string.find(text, "SkyboxUp : format", 1, true), text)
	H.ok(not string.find(text, "SkyboxBk", 1, true), "id valide accepté")
end)

H.test("ambiances : nuages denses en neige/brouillard, dégagés en jour/haute altitude, étoiles et lune la nuit", function()
	local P = Config.Presets
	H.ok(P.snowfall.clouds.Cover >= 0.8 and P.fog.clouds.Cover >= 0.8)
	H.ok(P.day.clouds.Cover <= 0.35 and P.high_altitude.clouds.Cover <= 0.2)
	H.ok(P.night.sky.StarCount >= 1000 and P.night.sky.MoonAngularSize > 0 and P.night.sky.CelestialBodiesShown)
	H.ok(P.sunset.clouds.Cover <= 0.35, "peu de nuages au coucher")
	H.eq(P.day.sky.StarCount, 0)
	H.ok(P.snowfall.sky.CelestialBodiesShown == false and P.fog.sky.CelestialBodiesShown == false)
end)

H.test("niveau de lampes par ambiance : nuit = 1, coucher = 0,6, le reste = 0", function()
	local expected = { day = 0, high_altitude = 0, fog = 0, snowfall = 0, sunset = 0.6, night = 1 }
	for id, v in expected do
		near(Core.resolve(Config, id, 3, false).lamps, v, 1e-9, id)
	end
end)

H.test("blend nuages et lamps : alpha 0, 1 et 0,5 ; Enabled bascule à mi-course", function()
	local a = Core.resolve(Config, "day", 4, false)
	local b = Core.resolve(Config, "snowfall", 4, false)
	near(Core.blend(a, b, 0).clouds.Cover, a.clouds.Cover, 1e-9)
	near(Core.blend(a, b, 1).clouds.Cover, b.clouds.Cover, 1e-9)
	near(Core.blend(a, b, 0.5).clouds.Cover, (a.clouds.Cover + b.clouds.Cover) / 2, 1e-9)
	near(Core.blend(a, b, 0.5).clouds.Color[3], (a.clouds.Color[3] + b.clouds.Color[3]) / 2, 1e-9)
	local n = Core.resolve(Config, "night", 4, false)
	near(Core.blend(a, n, 0.25).lamps, 0.25, 1e-9)
	near(Core.blend(n, a, 1).lamps, 0, 1e-9)
	local off = Core.resolve(Config, "day", 1, false) -- nuages coupés au profil bas
	H.eq(off.clouds.Enabled, false)
	H.eq(Core.blend(a, off, 0.25).clouds.Enabled, true)
	H.eq(Core.blend(a, off, 0.75).clouds.Enabled, false)
end)

H.test("blend ciel : CelestialBodiesShown bascule, étoiles interpolées, horloge circulaire inchangée", function()
	local s = Core.resolve(Config, "sunset", 4, false)
	local f = Core.resolve(Config, "fog", 4, false)
	H.eq(Core.blend(s, f, 0.2).sky.CelestialBodiesShown, true)
	H.eq(Core.blend(s, f, 0.8).sky.CelestialBodiesShown, false)
	local n = Core.resolve(Config, "night", 4, false)
	near(Core.blend(s, n, 0.5).sky.StarCount, math.floor((200 + 3000) / 2 + 0.5), 0)
	near(Core.blend(n, Core.resolve(Config, "day", 4, false), 0.5).lighting.ClockTime, 5.75, 1e-6)
end)

H.test("snowBudget : jamais au-dessus du plafond, quelles que soient les valeurs (NaN, négatif, infini, énorme)", function()
	local nan, inf = 0 / 0, math.huge
	local weird = { nan, -5, -inf, inf, 1e308, 0, 1, 180, 400, "x", true }
	for _, rate in weird do
		for _, scale in { nan, -1, inf, 0.5, 1, 7 } do
			for _, life in { nan, -3, 0, 6, inf, 1e-9 } do
				for _, cap in { nan, -10, 0, 240, 1200, inf } do
					local r = Core.snowBudget(rate, scale, life, cap)
					H.ok(r == r and r >= 0 and r < math.huge, "valide")
					local l = if type(life) == "number" and life == life and life ~= inf then math.max(life, 0.1) else 6
					local c = if type(cap) == "number" and cap == cap and cap >= 0 then math.min(cap, 1e9) else 0
					H.ok(r * l <= c + 1e-6, ("rate=%s scale=%s life=%s cap=%s -> %s"):format(tostring(rate), tostring(scale), tostring(life), tostring(cap), tostring(r)))
				end
			end
		end
	end
end)

H.test("snowBudget : valeurs nominales conservées sous le plafond, bridées au-dessus", function()
	H.eq(Core.snowBudget(180, 1, 6, 1200), 180)
	H.eq(Core.snowBudget(180, 0.5, 6, 1200), 90)
	H.eq(Core.snowBudget(180, 1, 6, 300), 50) -- 300 / 6
	H.eq(Core.snowBudget(0, 1, 6, 1200), 0)
end)

H.test("resolve : neige bornée par le profil et par Ski_ParticleScale, sans double réduction", function()
	for q = 1, 4 do
		for _, id in IDS do
			local r = Core.resolve(Config, id, q, false)
			H.ok(r.snow.rate * Config.Snow.LifetimeMax <= Config.QualityProfiles[q].snowMaxParticles, id .. q)
		end
	end
	local full = Core.resolve(Config, "snowfall", 4, false, nil).snow.rate
	local scaled = Core.resolve(Config, "snowfall", 4, false, 0.25).snow.rate
	H.eq(scaled, math.floor(full * 0.25))
	H.eq(Core.resolve(Config, "snowfall", 4, false, 0 / 0).snow.rate, full, "NaN ignoré")
	-- qualité 2 (0,45) et Ski_ParticleScale 0,5 : c'est le plus bas qui s'applique, pas le produit
	H.eq(Core.resolve(Config, "snowfall", 2, false, 0.5).snow.rate, Core.resolve(Config, "snowfall", 2, false, nil).snow.rate)
	H.ok(Core.resolve(Config, "snowfall", 4, true).snow.rate < full)
end)

H.test("mobile vs ultra : brume, nuages, neige et plafonds d'éclairage plus légers sur mobile", function()
	local mob, ultra = Core.resolve(Config, "fog", 2, false), Core.resolve(Config, "fog", 4, false)
	H.ok(mob.atmosphere.Haze < ultra.atmosphere.Haze)
	near(ultra.atmosphere.Haze, Config.Presets.fog.atmosphere.Haze, 1e-9)
	H.ok(mob.limits.snowRadius < ultra.limits.snowRadius)
	H.ok(mob.limits.snowMaxParticles < ultra.limits.snowMaxParticles)
	H.ok(mob.limits.nightLightsMax < ultra.limits.nightLightsMax)
	H.ok(mob.limits.nightEmissiveMax < ultra.limits.nightEmissiveMax)
	local prev = -1
	for q = 1, 4 do
		local l = Config.QualityProfiles[q].nightLightsMax
		H.ok(l >= prev and l > 0, "croissant " .. q)
		prev = l
	end
	H.eq(Core.resolve(Config, "day", 1, false).clouds.Enabled, false)
	H.eq(Core.resolve(Config, "day", 2, false).clouds.Enabled, true)
end)

H.test("brume mobile bornée : Haze résolu reste dans les bornes pour les 6 ambiances et 4 profils", function()
	for _, id in IDS do
		for q = 1, 4 do
			local h = Core.resolve(Config, id, q, false).atmosphere.Haze
			H.ok(h >= 0 and h <= Config.Bounds.Haze[2], id .. q)
		end
	end
end)

H.test("selectNearest : les N plus proches, N = 0, moins d'éléments que N, égalités et distances invalides", function()
	local d = { 50, 10, 30, 20, 40 }
	local lit = Core.selectNearest(d, 2)
	H.ok(lit[2] and lit[4] and not lit[1] and not lit[3] and not lit[5], "10 et 20 allumés")
	local none = Core.selectNearest(d, 0)
	for i = 1, #d do
		H.eq(none[i], false)
	end
	local all = Core.selectNearest(d, 99)
	for i = 1, #d do
		H.eq(all[i], true)
	end
	H.eq(#Core.selectNearest({}, 5), 0)
	local tie = Core.selectNearest({ 5, 5, 5 }, 2)
	H.ok(tie[1] and tie[2] and not tie[3], "égalité : index croissant")
	local bad = Core.selectNearest({ 0 / 0, -1, math.huge, 7 }, 3)
	H.ok(bad[4] and not bad[1] and not bad[2] and not bad[3], "NaN, négatif et infini jamais allumés")
	local frac = Core.selectNearest({ 1, 2, 3 }, 1.9)
	H.ok(frac[1] and not frac[2], "N fractionnaire arrondi vers le bas")
	local neg = Core.selectNearest({ 1, 2 }, -4)
	H.ok(not neg[1] and not neg[2])
	local nan = Core.selectNearest({ 1, 2 }, 0 / 0)
	H.ok(not nan[1] and not nan[2])
end)

H.test("selectNearest : jamais plus de N allumés sur 500 éléments", function()
	local d = {}
	for i = 1, 500 do
		d[i] = (i * 37) % 211
	end
	for _, n in { 0, 4, 8, 32, 499, 500, 900 } do
		local count = 0
		for _, v in Core.selectNearest(d, n) do
			if v then
				count += 1
			end
		end
		H.eq(count, math.min(n, 500))
	end
end)

H.test("stepToward : fondu borné, sans dépassement, valeurs invalides sûres", function()
	near(Core.stepToward(0, 1, 0.25), 0.25, 1e-9)
	near(Core.stepToward(0.9, 1, 0.25), 1, 1e-9)
	near(Core.stepToward(1, 0, 0.4), 0.6, 1e-9)
	near(Core.stepToward(0.1, 0, 0.4), 0, 1e-9)
	near(Core.stepToward(0 / 0, 1, 0.5), 0.5, 1e-9)
	near(Core.stepToward(0.5, 0.5, -2), 0.5, 1e-9)
end)

H.test("isNight : hystérésis (pas de scintillement autour du seuil)", function()
	local on, off = Config.Night.OnThreshold, Config.Night.OffThreshold
	H.eq(Core.isNight(1, false, on, off), true)
	H.eq(Core.isNight(0, true, on, off), false)
	H.eq(Core.isNight((on + off) / 2, true, on, off), true)
	H.eq(Core.isNight((on + off) / 2, false, on, off), false)
	H.eq(Core.isNight(0 / 0, true, on, off), false)
	-- coucher (0,6) allume Ski_Night depuis l'état éteint ; la sortie de nuit vers le jour l'éteint
	H.eq(Core.isNight(Config.Presets.sunset.lamps, false, on, off), true)
end)

H.test("NightLights : tags, signaux, plafonds par qualité, nettoyage, attributs, aucune remote", function()
	local src = read("/StarterPlayer/StarterPlayerScripts/Ambience/NightLights.luau")
	for _, needle in { "GetTagged", "GetInstanceAddedSignal", "GetInstanceRemovedSignal", "Ski_Night", "selectNearest", "restore(rec)", "Disconnect" } do
		H.ok(string.find(src, needle, 1, true), needle)
	end
	H.ok(not string.find(src, "WaitForChild", 1, true), "aucun WaitForChild bloquant")
	H.ok(not string.find(src, "FireServer", 1, true) and not string.find(src, "InvokeServer", 1, true), "aucune remote")
	H.ok(not string.find(src, "wait(", 1, true) or string.find(src, "task.wait(", 1, true), "task.wait")
	for key in Config.Night.Tags do
		H.ok(string.find(src, "NIGHT.Tags." .. key, 1, true), key)
	end
	H.eq(Config.Night.Tags.lamp, "NightLamp")
	H.eq(Config.Night.Tags.window, "NightWindow")
	H.eq(Config.Night.Tags.sign, "NightSign")
	local signs = read("/ServerScriptService/Tracks/SignBuilder.luau")
	H.ok(string.find(signs, 'AddTag(post, "NightLamp")', 1, true), "SignBuilder pose NightLamp")
	local defs = read("/ReplicatedStorage/Remotes/Definitions.luau")
	H.ok(not string.find(defs, "Night", 1, true), "aucune remote de nuit")
	local ctrl = read("/StarterPlayer/StarterPlayerScripts/Ambience/AmbienceController.client.luau")
	H.ok(string.find(ctrl, "NightLights.setLevel(state.lamps)", 1, true) and string.find(ctrl, "NightLights.start()", 1, true))
end)

H.test("contrôleur : neige sans allocation par frame, plaque détruite au changement de caméra, texture intégrée", function()
	local ctrl = read("/StarterPlayer/StarterPlayerScripts/Ambience/AmbienceController.client.luau")
	H.ok(string.find(ctrl, "snowPart:Destroy()", 1, true))
	H.ok(string.find(ctrl, "snow.rate ~= lastSnow.rate", 1, true), "écritures conditionnelles")
	H.ok(string.find(ctrl, "Config.Snow.Texture", 1, true))
	H.ok(not string.find(ctrl, "rbxassetid", 1, true), "aucun asset inventé dans le contrôleur")
	H.ok(string.find(ctrl, "Clouds", 1, true) and string.find(ctrl, "applySkyTextures", 1, true))
	H.ok(string.match(Config.Snow.Texture, "^rbxasset://"), "texture du moteur")
end)

H.test("aucun texte joueur ajouté : aucune clé de Locale requise (6 langues inchangées)", function()
	for _, f in { "/StarterPlayer/StarterPlayerScripts/Ambience/NightLights.luau", "/StarterPlayer/StarterPlayerScripts/Ambience/AmbienceController.client.luau" } do
		local src = read(f)
		H.ok(not string.find(src, "Locale", 1, true) and not string.find(src, "TextLabel", 1, true), f)
	end
end)

H.test("selectNearest partielle : même résultat qu'un tri complet sur 800 éléments, N variés", function()
	local d = {}
	for i = 1, 800 do
		d[i] = ((i * 7919) % 313) + (i % 3) * 0.5
	end
	for _, n in { 1, 8, 32, 200, 800 } do
		local order = {}
		for i = 1, #d do
			order[i] = i
		end
		table.sort(order, function(x, y)
			if d[x] ~= d[y] then
				return d[x] < d[y]
			end
			return x < y
		end)
		local lit = Core.selectNearest(d, n)
		for k = 1, #order do
			H.eq(lit[order[k]], k <= n, ("n=%d rang %d"):format(n, k))
		end
	end
end)

H.test("plafond d'éléments suivis : canRegister borne par Night.MaxRecords, valeurs invalides refusées", function()
	local max = Config.Night.MaxRecords
	H.ok(max >= 100 and max <= 5000)
	H.eq(Core.canRegister(0, max), true)
	H.eq(Core.canRegister(max - 1, max), true)
	H.eq(Core.canRegister(max, max), false)
	H.eq(Core.canRegister(0, 0 / 0), false)
	H.eq(Core.canRegister(0, nil), false)
	local text = cloneWith(function(c)
		c.Night = table.clone(Config.Night)
		c.Night.MaxRecords = 0
	end)
	H.ok(string.find(text, "MaxRecords", 1, true), text)
end)

H.test("NightLights : plafond, attente des lumières tardives, restauration conditionnelle (source)", function()
	local src = read("/StarterPlayer/StarterPlayerScripts/Ambience/NightLights.luau")
	H.ok(string.find(src, "canRegister(recordCount, NIGHT.MaxRecords)", 1, true), "plafond de records")
	H.ok(string.find(src, "warnedFull", 1, true), "avertissement unique")
	H.ok(string.find(src, "pending[inst] = kind", 1, true) and string.find(src, "retryPending()", 1, true), "lampe sans lumière en attente puis relancée")
	H.ok(string.find(src, "next(pending) ~= nil", 1, true), "relance dans la boucle 2 Hz")
	H.ok(string.find(src, "shouldRestoreNeon(true", 1, true) and string.find(src, "rec.neonApplied = true", 1, true), "restauration seulement du Neon posé par nous")
	H.ok(string.find(src, "rec.lit = false -- hors portée", 1, true), "filtrage par distance avant sélection")
	H.ok(string.find(src, "table.clear(pending)", 1, true) and string.find(src, "recordCount = 0", 1, true), "nettoyage à l'arrêt")
end)

H.test("restauration du Neon : seulement si posé par nous et toujours Neon", function()
	H.eq(Core.shouldRestoreNeon(true, true), true)
	H.eq(Core.shouldRestoreNeon(true, false), false, "matériau changé par un autre script")
	H.eq(Core.shouldRestoreNeon(false, true), false, "Neon d'origine")
	H.eq(Core.shouldRestoreNeon(false, false), false)
end)

H.test("neige : reconstruction de la plaque seulement si active, caméra présente et parent différent", function()
	H.eq(Core.snowNeedsRebuild(true, true, false), true)
	H.eq(Core.snowNeedsRebuild(true, true, true), false)
	H.eq(Core.snowNeedsRebuild(false, true, false), false)
	H.eq(Core.snowNeedsRebuild(true, false, false), false)
	local ctrl = read("/StarterPlayer/StarterPlayerScripts/Ambience/AmbienceController.client.luau")
	H.ok(string.find(ctrl, "snowNeedsRebuild", 1, true) and string.find(ctrl, "lastSnowState", 1, true), "reconstruction + réapplication des réglages")
end)

H.test("resolve/blend : aurore (nuit seulement, coupée au niveau 1) et limites météo par profil", function()
	near(Core.resolve(Config, "night", 3, false).aurora, 1, 1e-9)
	near(Core.resolve(Config, "night", 1, false).aurora, 0, 1e-9, "aurore coupée en qualité 1")
	near(Core.resolve(Config, "day", 4, false).aurora, 0, 1e-9)
	near(Core.blend(Core.resolve(Config, "day", 4, false), Core.resolve(Config, "night", 4, false), 0.5).aurora, 0.5, 1e-9)
	for q = 1, 4 do
		local l = Core.resolve(Config, "day", q, false).limits
		H.eq(l.frost, Config.QualityProfiles[q].frost)
		H.eq(l.weatherHz, Config.QualityProfiles[q].weatherHz)
		H.eq(l.soundLayers, Config.QualityProfiles[q].soundLayers)
	end
end)

H.test("fenêtres : teinte chaude dès le coucher (lamps 0,6), continue de 0 à 1, monotone", function()
	H.eq(Core.windowWarmth(0), 0)
	H.eq(Core.windowWarmth(1), 1)
	H.ok(Core.windowWarmth(0.6) >= 0.85, "coucher : " .. Core.windowWarmth(0.6))
	local prev = 0
	for i = 1, 100 do
		local w = Core.windowWarmth(i / 100)
		H.ok(w >= prev and w <= 1)
		prev = w
	end
	H.eq(Core.windowWarmth(-3), 0)
	H.eq(Core.windowWarmth(7), 1)
end)

H.finish("ambience_sky")
