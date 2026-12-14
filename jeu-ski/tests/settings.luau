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

H.finish("settings")
