--!nocheck
-- Campagne « pistes_1 » : les 6 pistes vertes (secteur débutant), une section par piste, puis secours et départ en pleine descente.
-- Voir tools/emu/lib/pistes.luau (déroulé d'une piste) et tools/emu/lib/pilote.luau (pilote type au clavier).
local Pistes = require("../lib/pistes")

return Pistes.campaign({
	id = "pistes_1",
	title = "Pistes vertes : Écureuils, Prairie, Sous-Bois, Retour, Petit Pas, Veillée",
	tracks = { "verte_ecureuils", "verte_prairie", "verte_sousbois", "verte_retour", "verte_petitpas", "verte_veillee" },
	rescueTrack = "verte_prairie",
	quitTrack = "verte_sousbois",
	userId = 2101,
	name = "Alice",
})
