-- Tests de l'écran de chargement : modèle pur (progression, sortie, conseils, langue, palettes) et cohérence de la config / des textes.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local UI = require("../src/ReplicatedStorage/Config/UI")
local Ambiences = require("../src/ReplicatedStorage/Config/Ambiences")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local LoadingModel = require("../src/ReplicatedStorage/Shared/UI/LoadingModel")
Locale.merge(require("../src/ReplicatedStorage/Config/LocaleUI"))

local cfg = UI.Loading

H.test("config : poids = 1, durées cohérentes, 6 ambiances avec palette complète", function()
	local w = cfg.Weights
	H.ok(math.abs(w.assets + w.world + w.profile - 1) < 1e-9, "somme des poids")
	H.ok(cfg.MaxSeconds >= 10 and cfg.MaxSeconds <= 20, "sortie forcée ~15 s")
	H.ok(cfg.MinSeconds < cfg.MaxSeconds)
	H.ok(cfg.WorldMaxSeconds >= 180 and cfg.WorldMaxSeconds <= 190, "borne du monde ~185 s")
	H.ok(cfg.FadeSeconds > 0 and cfg.TipSeconds > cfg.TipFadeSeconds * 2)
	for _, step in Ambiences.Rotation do
		local pal = cfg.Palettes[step.id]
		H.ok(pal ~= nil, "palette de l'ambiance " .. step.id)
		for _, key in { "top", "bottom", "farPeak", "nearPeak" } do
			H.eq(#pal[key], 3, step.id .. "." .. key)
		end
	end
	H.ok(cfg.Palettes[cfg.DefaultAmbience] ~= nil)
end)

H.test("textes : statuts et conseils dans les 6 langues, limites de longueur, marqueurs", function()
	local keys = { "ui.loading.assets.label", "ui.loading.world.label", "ui.loading.profile.label", "ui.loading.ready.label", "ui.loading.tip.title" }
	for _, k in cfg.TipKeys do
		table.insert(keys, k)
	end
	H.ok(#cfg.TipKeys >= 8, "au moins 8 conseils")
	for _, key in keys do
		local entry = Locale.Strings[key]
		H.ok(entry ~= nil, "clé " .. key)
		local limit = if string.find(key, "%.hint$") then UI.LengthLimits.hint elseif string.find(key, "%.title$") then UI.LengthLimits.title else UI.LengthLimits.label
		for _, lang in Locale.Languages do
			local text = entry[lang]
			H.ok(type(text) == "string" and #text > 0, key .. " " .. lang)
			H.ok(utf8.len(text :: string) :: number <= limit, key .. " " .. lang .. " trop long")
		end
	end
	-- pas de doublon de conseil
	local seen = {}
	for _, k in cfg.TipKeys do
		local fr = Locale.Strings[k].fr
		H.ok(not seen[fr], "conseil en double " .. k)
		seen[fr] = true
	end
end)

H.test("progression : pondérée, monotone, bornée, assets vides = terminés", function()
	local m = LoadingModel.new(cfg, 0)
	H.eq(LoadingModel.target(m), cfg.Weights.assets) -- aucun asset connu : compte pour terminé
	m = LoadingModel.new(cfg, 0)
	LoadingModel.setAssets(m, 0, 10)
	H.eq(LoadingModel.target(m), 0)
	LoadingModel.setAssets(m, 5, 10)
	H.ok(math.abs(LoadingModel.target(m) - cfg.Weights.assets * 0.5) < 1e-9)
	LoadingModel.setWorld(m, true)
	H.ok(math.abs(LoadingModel.target(m) - (cfg.Weights.assets * 0.5 + cfg.Weights.world)) < 1e-9)
	local before = LoadingModel.target(m)
	LoadingModel.setAssets(m, 2, 10) -- recul des assets : la cible ne baisse jamais
	H.ok(LoadingModel.target(m) >= before)
	LoadingModel.finishAssets(m)
	LoadingModel.setProfile(m, true)
	H.eq(LoadingModel.target(m), 1)
	LoadingModel.setAssets(m, 99, 10) -- valeurs absurdes bornées
	H.ok(m.assetsDone <= m.assetsTotal)
	LoadingModel.setAssets(m, -5, -3)
	H.eq(m.assetsTotal, 0)
end)

H.test("affichage lissé : monotone, rejoint la cible, jamais au-delà", function()
	local m = LoadingModel.new(cfg, 0)
	LoadingModel.setAssets(m, 10, 10)
	LoadingModel.finishAssets(m)
	LoadingModel.setWorld(m, true)
	LoadingModel.setProfile(m, true)
	local prev = 0
	for _ = 1, 120 do
		local v = LoadingModel.step(m, 1 / 60)
		H.ok(v >= prev and v <= 1, "monotone et borné")
		prev = v
	end
	H.ok(prev >= 0.999, "atteint 1")
	H.eq(LoadingModel.step(m, -1), prev) -- dt négatif ignoré
end)

H.test("sortie : minimale respectée, sortie forcée à MaxSeconds, jamais d'attente infinie", function()
	local m = LoadingModel.new(cfg, 100)
	LoadingModel.finishAssets(m)
	LoadingModel.setWorld(m, true)
	LoadingModel.setProfile(m, true)
	for _ = 1, 200 do
		LoadingModel.step(m, 1 / 60)
	end
	H.eq(LoadingModel.exitReason(m, 100 + cfg.MinSeconds - 0.1), nil)
	H.eq(LoadingModel.exitReason(m, 100 + cfg.MinSeconds), "ready")
	-- profil jamais reçu : timeout forcé
	local slow = LoadingModel.new(cfg, 0)
	LoadingModel.setAssets(slow, 3, 10)
	H.eq(LoadingModel.exitReason(slow, cfg.MaxSeconds), nil, "monde pas prêt : l'écran reste")
	H.eq(LoadingModel.phase(slow, cfg.MaxSeconds - 1), "assets")
	H.eq(LoadingModel.phase(slow, cfg.MaxSeconds), "world", "La station se prépare")
	H.eq(LoadingModel.exitReason(slow, cfg.WorldMaxSeconds - 0.01), nil)
	H.eq(LoadingModel.exitReason(slow, cfg.WorldMaxSeconds), "timeout")
	-- monde prêt : images et profil n'ont que MaxSeconds
	LoadingModel.setWorld(slow, true)
	H.eq(LoadingModel.exitReason(slow, cfg.MaxSeconds - 0.01), nil)
	H.eq(LoadingModel.exitReason(slow, cfg.MaxSeconds), "timeout")
	H.eq(LoadingModel.exitReason(slow, 1e9), "timeout")
end)

H.test("phases affichées dans l'ordre assets -> world -> profile -> ready", function()
	local m = LoadingModel.new(cfg, 0)
	LoadingModel.setAssets(m, 1, 4)
	H.eq(LoadingModel.phase(m), "assets")
	LoadingModel.finishAssets(m)
	H.eq(LoadingModel.phase(m), "world")
	LoadingModel.setWorld(m, true)
	H.eq(LoadingModel.phase(m), "profile")
	LoadingModel.setProfile(m, true)
	H.eq(LoadingModel.phase(m), "ready")
end)

H.test("conseils : rotation périodique, indices valides, décalage aléatoire", function()
	local count = #cfg.TipKeys
	H.eq(LoadingModel.tipIndex(0, 0, 4, count, 0), 1)
	H.eq(LoadingModel.tipIndex(0, 3.9, 4, count, 0), 1)
	H.eq(LoadingModel.tipIndex(0, 4, 4, count, 0), 2)
	H.eq(LoadingModel.tipIndex(0, 4 * count, 4, count, 0), 1)
	H.eq(LoadingModel.tipIndex(0, 0, 4, count, 3), 4)
	H.eq(LoadingModel.tipIndex(0, 0, 4, 0, 0), 0)
	H.eq(LoadingModel.tipIndex(10, 5, 4, count, 0), 1) -- horloge en arrière : pas d'indice négatif
	for t = 0, 200, 7 do
		local i = LoadingModel.tipIndex(0, t, 4, count, count - 1)
		H.ok(i >= 1 and i <= count)
	end
end)

H.test("langue d'après la locale Roblox, repli sur le défaut", function()
	H.eq(LoadingModel.languageFromLocale("fr-fr", Locale.Languages, "fr"), "fr")
	H.eq(LoadingModel.languageFromLocale("pt_BR", Locale.Languages, "fr"), "pt")
	H.eq(LoadingModel.languageFromLocale("DE-de", Locale.Languages, "fr"), "de")
	H.eq(LoadingModel.languageFromLocale("ja-jp", Locale.Languages, "en"), "en")
	H.eq(LoadingModel.languageFromLocale(nil, Locale.Languages, "fr"), "fr")
	H.eq(LoadingModel.languageFromLocale("", Locale.Languages, "fr"), "fr")
end)

H.test("palette : ambiance connue, inconnue ou absente", function()
	H.eq(LoadingModel.palette(cfg, "night"), cfg.Palettes.night)
	H.eq(LoadingModel.palette(cfg, "inconnue"), cfg.Palettes[cfg.DefaultAmbience])
	H.eq(LoadingModel.palette(cfg, nil), cfg.Palettes[cfg.DefaultAmbience])
end)

H.test("script : ReplicatedFirst est mappé, retire l'écran par défaut, borne ses attentes, pas de wait() global", function()
	local project = fs.readFile("default.project.json")
	H.ok(string.find(project, '"ReplicatedFirst"', 1, true) ~= nil, "ReplicatedFirst dans default.project.json")
	local src = fs.readFile("src/ReplicatedFirst/LoadingScreen.client.luau")
	H.ok(string.find(src, "RemoveDefaultLoadingScreen", 1, true) ~= nil)
	H.ok(string.find(src, "MaxSeconds", 1, true) ~= nil, "sortie forcée")
	H.ok(string.find(src, "PreloadAsync", 1, true) ~= nil)
	H.ok(string.find(src, "ProfileAttribute", 1, true) ~= nil)
	H.ok(string.find(src, "WorldAttribute", 1, true) ~= nil, "attend le terrain construit")
	H.eq(cfg.WorldAttribute, "TerrainReady")
	H.ok(string.find(src, "[^%.:]wait%(") == nil, "pas de wait() déprécié")
	for name in string.gmatch(src, ":WaitForChild%(([^%)]*)%)") do
		H.ok(string.find(name, ",", 1, true) ~= nil, "WaitForChild sans délai : " .. name)
	end
end)

H.test("contraste : texte blanc sur le voile marine, sur les 6 palettes (ciel bas et sommets proches)", function()
	local src = fs.readFile("src/ReplicatedFirst/LoadingScreen.client.luau")
	local transparency = tonumber(string.match(src, "scrim%.BackgroundTransparency = ([%d%.]+)"))
	H.ok(transparency ~= nil and transparency <= 0.6, "voile présent et assez opaque")
	local function lin(c: number): number
		c = c / 255
		return if c <= 0.04045 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
	end
	local function lum(rgb: { number }): number
		return 0.2126 * lin(rgb[1]) + 0.7152 * lin(rgb[2]) + 0.0722 * lin(rgb[3])
	end
	local navy = { 14, 38, 84 } -- UIAssets.Palette.textOutline
	local alpha = 1 - (transparency :: number)
	for id, pal in cfg.Palettes do
		for _, key in { "bottom", "nearPeak", "farPeak" } do
			local base = pal[key]
			local mix = {}
			for i = 1, 3 do
				mix[i] = base[i] * (1 - alpha) + navy[i] * alpha
			end
			local ratio = 1.05 / (lum(mix) + 0.05)
			H.ok(ratio >= 4.5, id .. "." .. key .. " contraste " .. string.format("%.2f", ratio))
		end
	end
end)

H.test("script : fond dégradé sur un Frame (pas sur le CanvasGroup), tween joué, dépendances de locale attendues, entrées avalées", function()
	local src = fs.readFile("src/ReplicatedFirst/LoadingScreen.client.luau")
	H.ok(string.find(src, "sky.Parent = root", 1, true) == nil, "UIGradient sur le CanvasGroup teinterait les enfants")
	H.ok(string.find(src, "sky.Parent = skyFrame", 1, true) ~= nil)
	H.ok(string.find(src, "root.Active = true", 1, true) ~= nil, "écran actif : avale souris et tactile")
	H.ok(string.find(src, "BindActionAtPriority", 1, true) ~= nil and string.find(src, "UnbindAction", 1, true) ~= nil, "manette avalée puis déliée")
	H.ok(string.find(src, '"LocaleUI"', 1, true) ~= nil and string.find(src, '"LocaleWorld"', 1, true) ~= nil, "Locale incomplète mise en cache sinon")
	H.ok(string.find(src, "Completed:Wait()", 1, true) == nil, "attente d'un tween non joué = yield infini")
	H.ok(string.find(src, "RenderStepped", 1, true) ~= nil and string.find(src, "connection:Disconnect()", 1, true) ~= nil)
end)

H.finish("ui_loading")
