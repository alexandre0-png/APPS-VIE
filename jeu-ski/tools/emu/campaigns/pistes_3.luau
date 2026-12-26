--!nocheck
-- Campagne « pistes_3 » : rouges Chamois et Lac, noires Couloir et Bosses, freeride Combe et Marmottes, une section par piste,
-- puis secours et départ en pleine descente. Voir tools/emu/lib/pistes.luau et tools/emu/lib/pilote.luau.
local Pistes = require("../lib/pistes")

return Pistes.campaign({
	id = "pistes_3",
	title = "Pistes rouges (Chamois, Lac), noires (Couloir, Bosses), freeride (Combe, Marmottes)",
	tracks = { "rouge_chamois", "rouge_lac", "noire_couloir", "noire_bosses", "freeride_combe", "freeride_marmottes" },
	rescueTrack = "noire_bosses",
	quitTrack = "freeride_combe",
	userId = 2301,
	name = "Chloé",
})
