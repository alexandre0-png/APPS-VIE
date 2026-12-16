-- Tests Ambiences : configuration valide, résolution par profil qualité, transitions, rotation déterministe,
-- frontière client/serveur (aucune remote, post-traitements possédés exclus de SettingsApply), projet Rojo.
local H = require("./lib/harness")
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Config = require("../src/ReplicatedStorage/Config/Ambiences")
local Core = require("../src/ReplicatedStorage/Shared/AmbienceCore")
local UI = require("../src/ReplicatedStorage/Config/UI")

local ROOT = "src"
local function near(a, b, eps, msg)
	H.ok(math.abs(a - b) <= eps, (msg or "") .. " : " .. tostring(a) .. " ~ " .. tostring(b))
end
local function read(rel)
	return fs.readFile(ROOT .. rel)
end

H.test("configuration valide (champs, types, bornes, rotation, profils)", function()
	local errors = Core.validate(Config)
	H.eq(#errors, 0, table.concat(errors, " ; "))
end)

H.test("six ambiances demandées par la direction artistique", function()
	for _, id in { "day", "high_altitude", "sunset", "fog", "snowfall", "night" } do
		H.ok(Config.Presets[id], id)
	end
end)

H.test("validate détecte faute de frappe, couleur invalide, hors bornes, rotation inconnue", function()
	local bad = table.clone(Config)
	bad.Presets = table.clone(Config.Presets)
	local day = table.clone(Config.Presets.day)
	day.lighting = table.clone(day.lighting)
	day.lighting.Brightnes = 2
	day.lighting.Ambient = { 300, 0, 0 }
	day.lighting.ExposureCompensation = 9
	bad.Presets.day = day
	bad.Rotation = { { id = "aurore", minutes = 5 } }
	local text = table.concat(Core.validate(bad), " | ")
	H.ok(string.find(text, "Brightnes : champ inconnu", 1, true), text)
	H.ok(string.find(text, "Ambient : couleur", 1, true), text)
	H.ok(string.find(text, "ExposureCompensation hors bornes", 1, true), text)
	H.ok(string.find(text, "aurore", 1, true), text)
end)

H.test("profils qualité alignés sur UI.Quality (4 niveaux) ; bas = aucun post-traitement", function()
	H.eq(#UI.Quality, 4)
	for q = 1, 4 do
		H.ok(Config.QualityProfiles[q], "profil " .. q)
	end
	local low = Core.resolve(Config, "day", 1, false)
	for _, g in Core.PostGroups do
		H.eq(low.post[g].enabled, false, "bas : " .. g)
	end
	local ultra = Core.resolve(Config, "day", 4, false)
	for _, g in Core.PostGroups do
		H.eq(ultra.post[g].enabled, true, "ultra : " .. g)
	end
	-- mobile (2) : correction colorimétrique seule, reflets réduits
	local mid = Core.resolve(Config, "day", 2, false)
	H.eq(mid.post.colorCorrection.enabled, true)
	H.eq(mid.post.bloom.enabled, false)
	H.ok(mid.lighting.EnvironmentSpecularScale < ultra.lighting.EnvironmentSpecularScale, "reflets réduits sur mobile")
end)

H.test("neige : densité croissante avec la qualité, réduite par l'accessibilité, nulle par grand beau", function()
	local prev = -1
	for q = 1, 4 do
		local r = Core.resolve(Config, "snowfall", q, false).snow.rate
		H.ok(r > prev, "qualité " .. q .. " : " .. r)
		prev = r
	end
	H.ok(Core.resolve(Config, "snowfall", 4, true).snow.rate < Core.resolve(Config, "snowfall", 4, false).snow.rate)
	H.eq(Core.resolve(Config, "day", 4, false).snow.rate, 0)
end)

H.test("réduire les effets : ni flou de profondeur, ni rayons, ni bloom ; correction gardée", function()
	local r = Core.resolve(Config, "sunset", 4, true)
	H.eq(r.post.depthOfField.enabled, false)
	H.eq(r.post.sunRays.enabled, false)
	H.eq(r.post.bloom.enabled, false)
	H.eq(r.post.colorCorrection.enabled, true)
end)

H.test("id ou qualité inconnus : repli sur l'ambiance par défaut et le profil mobile", function()
	local r = Core.resolve(Config, "inconnue", 99, false)
	H.eq(r.id, Config.Default)
	H.eq(r.post.bloom.enabled, Config.QualityProfiles[2].post.bloom == true)
	local r2 = Core.resolve(Config, nil, nil, nil)
	H.eq(r2.id, Config.Default)
end)

H.test("resolve renvoie des copies (modifier le résultat ne touche pas la config)", function()
	local r = Core.resolve(Config, "day", 3, false)
	r.lighting.Ambient[1] = 0
	r.lighting.Brightness = 0
	H.ok(Config.Presets.day.lighting.Ambient[1] ~= 0 and Config.Presets.day.lighting.Brightness ~= 0)
end)

H.test("blend : extrémités exactes, milieu interpolé, couleurs et ClockTime par le plus court chemin", function()
	local a = Core.resolve(Config, "sunset", 4, false)
	local b = Core.resolve(Config, "night", 4, false)
	local s0, s1, mid = Core.blend(a, b, 0), Core.blend(a, b, 1), Core.blend(a, b, 0.5)
	near(s0.lighting.Brightness, a.lighting.Brightness, 1e-9)
	near(s1.lighting.Brightness, b.lighting.Brightness, 1e-9)
	near(mid.lighting.Brightness, (a.lighting.Brightness + b.lighting.Brightness) / 2, 1e-9)
	near(mid.atmosphere.Color[1], (a.atmosphere.Color[1] + b.atmosphere.Color[1]) / 2, 1e-9)
	-- 17,6 h -> 22,5 h : milieu 20,05 h (pas de passage par midi)
	near(mid.lighting.ClockTime, 20.05, 1e-6)
	-- 22,5 h -> 13 h (nuit -> jour) avance par l'aube : milieu 5,75 h
	local c = Core.blend(b, Core.resolve(Config, "day", 4, false), 0.5)
	near(c.lighting.ClockTime, 5.75, 1e-6)
	-- 13 h -> 11,5 h (jour -> haute altitude) recule de 1,5 h au lieu de traverser la nuit : milieu 12,25 h
	local d = Core.blend(Core.resolve(Config, "day", 4, false), Core.resolve(Config, "high_altitude", 4, false), 0.5)
	near(d.lighting.ClockTime, 12.25, 1e-6)
	near(Core.blend(a, b, 2).lighting.Brightness, b.lighting.Brightness, 1e-9, "t borné à 1")
end)

H.test("blend : un post-traitement activé d'un seul côté s'estompe puis prend l'état final", function()
	local a = Core.resolve(Config, "day", 4, false) -- dof actif
	local b = Core.resolve(Config, "day", 4, true) -- dof coupé (accessibilité)
	local mid = Core.blend(a, b, 0.5)
	H.eq(mid.post.depthOfField.enabled, true)
	near(mid.post.depthOfField.values.FarIntensity, a.post.depthOfField.values.FarIntensity * 0.5, 1e-9)
	H.eq(Core.blend(a, b, 1).post.depthOfField.enabled, false)
end)

H.test("rotation déterministe : continuité, couverture du cycle, même résultat à t et t + cycle", function()
	local total = 0
	for _, s in Config.Rotation do
		total += s.minutes * 60
	end
	local base = 1765900800 -- instant fixe
	local seen = {}
	local t = base
	while t < base + total do
		local id, s, e = Core.scheduleAt(Config, t)
		H.ok(s <= t and t < e, "intervalle contient t")
		seen[id] = true
		local id2 = Core.scheduleAt(Config, t + total)
		H.eq(id2, id, "périodique")
		t += 60
	end
	for _, step in Config.Rotation do
		H.ok(seen[step.id], "atteint : " .. step.id)
	end
end)

H.test("frontière : aucune remote d'ambiance, serveur seul écrit les attributs, override borné", function()
	local defs = read("/ReplicatedStorage/Remotes/Definitions.luau")
	H.ok(not string.find(defs, "Ambience", 1, true), "aucune remote Ambience")
	local server = read("/ServerScriptService/Ambience/init.luau")
	H.ok(string.find(server, 'SetAttribute("Ski_Ambience"', 1, true))
	H.ok(string.find(server, "MAX_OVERRIDE_SECONDS", 1, true))
	H.ok(string.find(server, "Config.Presets[id]", 1, true), "override : id validé")
	local client = read("/StarterPlayer/StarterPlayerScripts/Ambience/AmbienceController.client.luau")
	H.ok(not string.find(client, "ReplicatedStorage:SetAttribute", 1, true), "le client n'écrit pas l'ambiance commune")
	local main = read("/ServerScriptService/Main.server.luau")
	H.ok(string.find(main, 'safeRequire("Ambience")', 1, true) and string.find(main, "Ambience.init()", 1, true), "démarré par Main")
end)

H.test("SettingsApply n'active ni ne coupe les post-traitements de l'ambiance (SkiAmbience)", function()
	local src = read("/StarterPlayer/StarterPlayerScripts/UIController/SettingsApply.luau")
	H.ok(string.find(src, 'GetAttribute("SkiAmbience") ~= true', 1, true))
	local client = read("/StarterPlayer/StarterPlayerScripts/Ambience/AmbienceController.client.luau")
	H.ok(string.find(client, 'SetAttribute("SkiAmbience", true)', 1, true))
end)

H.test("projet Rojo : Lighting Future, StreamingEnabled et rayons de streaming", function()
	local project = serde.decode("json", fs.readFile("default.project.json"))
	local lighting = project.tree.Lighting
	H.ok(lighting and lighting["$properties"].Technology == "Future", "Technology = Future")
	local ws = project.tree.Workspace["$properties"]
	H.eq(ws.StreamingEnabled, true)
	H.ok(ws.StreamingMinRadius < ws.StreamingTargetRadius, "min < cible")
end)

H.finish("ambience")
