-- Tests SettingsCore : décodage serveur des réglages (toggle, choix, curseur) et état du tutoriel.
local H = require("./lib/harness")
local SC = require("../src/ServerScriptService/PlayerSettings/SettingsCore")

-- Même forme que Config.UI.Settings.Spec (session Interface).
local SPEC = {
	volume_music = { kind = "slider", min = 0, max = 1, step = 0.05, default = 0.6 },
	camera_sensitivity = { kind = "slider", min = 0.25, max = 2, step = 0.05, default = 1 },
	assist = { kind = "choice", options = { "off", "light", "strong" }, default = "light" },
	reduce_effects = { kind = "toggle", default = false },
}

H.test("toggle : 0/1 seulement", function()
	H.eq(SC.decode(SPEC, "reduce_effects", 1), true, "1")
	H.eq(SC.decode(SPEC, "reduce_effects", 0), false, "0")
	H.eq(SC.decode(SPEC, "reduce_effects", 0.5), nil, "0.5")
end)

H.test("choix : indice entier dans la liste", function()
	H.eq(SC.decode(SPEC, "assist", 3), "strong", "3")
	H.eq(SC.decode(SPEC, "assist", 4), nil, "hors liste")
	H.eq(SC.decode(SPEC, "assist", 1.5), nil, "décimal")
	H.eq(SC.decode(SPEC, "assist", 0), nil, "zéro")
end)

H.test("curseur : bornes et arrondi au pas", function()
	H.ok(math.abs(SC.decode(SPEC, "volume_music", 0.52) - 0.5) < 1e-9, "arrondi au pas")
	H.eq(SC.decode(SPEC, "volume_music", 1.2), nil, "au-dessus du max")
	H.eq(SC.decode(SPEC, "camera_sensitivity", 0.1), nil, "sous le min")
	H.eq(SC.decode(SPEC, "camera_sensitivity", 2), 2, "max exact")
	H.eq(SC.decode(SPEC, "volume_music", 0 / 0), nil, "NaN")
end)

H.test("clé inconnue ou spécification absente refusée", function()
	H.eq(SC.decode(SPEC, "coins", 1), nil, "clé inconnue")
	H.eq(SC.decode(nil, "assist", 1), nil, "sans Config.UI")
end)

H.test("tutoriel : statut connu, étape entière dans les bornes", function()
	local st = SC.tutorialState("active", 4, 12)
	H.ok(st and st.status == "active" and st.index == 4, "valide")
	H.eq(SC.tutorialState("hacked", 1, 12), nil, "statut inconnu")
	H.eq(SC.tutorialState("done", 13, 12), nil, "étape trop grande")
	H.eq(SC.tutorialState("done", 2.5, 12), nil, "décimal")
end)

H.test("tutoriel monotone : jamais de retour en arrière, done à la dernière étape", function()
	local function adv(cur, status, index)
		return SC.advanceTutorial(cur, status, index, 12)
	end
	local st = adv(nil, "active", 1)
	H.ok(st and st.status == "active" and st.index == 1, "départ")
	H.ok(adv({ status = "active", index = 3 }, "active", 4), "étape suivante")
	H.ok(adv({ status = "active", index = 3 }, "active", 3), "même étape")
	H.ok(adv({ status = "active", index = 3 }, "active", 6), "regroupement : 3 étapes d'un coup")
	H.ok(adv({ status = "active", index = 3 }, "active", 9), "un envoi perdu n'empêche pas d'avancer (monotonie seule)")
	H.eq(adv({ status = "active", index = 5 }, "active", 2), nil, "retour en arrière refusé")
	H.eq(adv({ status = "active", index = 5 }, "new", 1), nil, "retour à new refusé")
	H.eq(adv({ status = "done", index = 12 }, "new", 1), nil, "done -> new refusé")
	H.eq(adv({ status = "done", index = 12 }, "active", 3), nil, "done -> active refusé")
	H.eq(adv({ status = "skipped", index = 4 }, "active", 5), nil, "skipped terminal")
	H.eq(adv({ status = "done", index = 12 }, "done", 12), nil, "done répété ignoré")
	H.ok(adv({ status = "active", index = 3 }, "done", 12), "done après des envois perdus : accepté (monotone)")
	H.ok(adv({ status = "active", index = 10 }, "done", 12), "done depuis une étape proche (regroupement)")
	H.ok(adv({ status = "active", index = 12 }, "done", 12), "done à la dernière étape")
	H.eq(adv({ status = "active", index = 12 }, "done", 11), nil, "done à une étape intermédiaire refusé")
	H.ok(adv({ status = "active", index = 4 }, "skipped", 4), "skipped sans changer d'étape")
	H.eq(adv({ status = "active", index = 4 }, "skipped", 9), nil, "skipped avec étape modifiée refusé")
	H.ok(adv(nil, "done", 12), "done sans début accepté (la prime exige une action observée serveur)")
	H.ok(adv({ status = "hack", index = "x" }, "active", 1), "état stocké corrompu : repart de new")
	H.eq(adv(nil, "hacked", 1), nil, "statut inconnu")
	H.eq(adv(nil, "active", 0 / 0), nil, "NaN")
	H.eq(adv({ status = "done", index = 12 }, "active", 1), nil, "Revoir le tutoriel n'altère pas l'état serveur terminal")
end)

H.test("PlayerSettings : la clé SetSetting du client n'est jamais journalisée, rejets comptés", function()
	local fs = require("@lune/fs")
	local src = fs.readFile((if fs.isDir("src") then "src" else "jeu-ski/src") .. "/ServerScriptService/PlayerSettings/init.luau")
	H.ok(not string.find(src, "SetSetting(%s)", 1, true), "clé fournie par le client absente des logs")
	local hasWarnWithKey = false
	for line in string.gmatch(src, "[^\n]+") do
		if string.find(line, "warn(", 1, true) and string.find(line, "key", 1, true) then
			hasWarnWithKey = true
		end
	end
	H.eq(hasWarnWithKey, false, "aucun warn() ne contient la clé")
	H.ok(string.find(src, "PlayerSettings.rejected += 1", 1, true) ~= nil, "compteur de rejets")
end)

H.test("compatibilité avec l'encodage client réel (Shared/UI/Settings + Config/UI)", function()
	local UI = require("../src/ReplicatedStorage/Config/UI")
	local ClientSettings = require("../src/ReplicatedStorage/Shared/UI/Settings")
	for _, key in UI.Settings.Order do
		local spec = UI.Settings.Spec[key]
		local candidates = { spec.default }
		if spec.kind == "choice" then
			candidates = spec.options
		elseif spec.kind == "toggle" then
			candidates = { true, false }
		elseif spec.kind == "slider" then
			candidates = { spec.min, spec.max, spec.default }
		end
		for _, value in candidates do
			local n = ClientSettings.encode(UI.Settings, key, value)
			H.ok(n ~= nil, key .. " encodable")
			H.ok(n >= 0 and n <= 4, key .. " dans les bornes de la remote (0..4) : " .. tostring(n))
			local back = SC.decode(UI.Settings.Spec, key, n)
			if spec.kind == "slider" then
				H.ok(type(back) == "number" and math.abs(back - value) < 1e-6, key .. " aller-retour")
			else
				H.eq(back, value, key .. " aller-retour")
			end
		end
	end
	H.ok(#UI.Tutorial.Steps <= 12, "étapes du tutoriel <= borne de la remote")
end)

H.test("text_scale : spec réelle, bornes 0,85 à 1,3, défaut 1, pas de 0,05", function()
	local real = require("../src/ReplicatedStorage/Config/UI").Settings.Spec
	local spec = real.text_scale
	H.ok(spec ~= nil and spec.kind == "slider", "déclaré")
	H.eq(spec.default, 1, "défaut")
	H.eq(SC.decode(real, "text_scale", 1), 1, "défaut accepté")
	H.ok(math.abs(SC.decode(real, "text_scale", 0.85) - 0.85) < 1e-9, "min")
	H.ok(math.abs(SC.decode(real, "text_scale", 1.3) - 1.3) < 1e-9, "max")
	H.ok(math.abs(SC.decode(real, "text_scale", 1.12) - 1.1) < 1e-9, "arrondi au pas")
	H.eq(SC.decode(real, "text_scale", 0.8), nil, "sous le min")
	H.eq(SC.decode(real, "text_scale", 1.31), nil, "au-dessus du max")
	H.eq(SC.decode(real, "text_scale", 0 / 0), nil, "NaN")
	H.eq(SC.decode(real, "text_scale", math.huge), nil, "infini")
	local R = require("../src/ReplicatedStorage/Remotes/Definitions")
	local arg = R.Definitions[R.Names.SetSetting].args[2]
	H.ok(arg.min <= 0.85 and arg.max >= 1.3, "bornes de la remote SetSetting couvrent text_scale")
end)

H.finish("settings")
