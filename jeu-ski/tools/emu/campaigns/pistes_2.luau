--!nocheck
-- Campagne « pistes_2 » : les 4 pistes bleues, le snowpark et la rouge Panorama, une section par piste, puis secours et départ
-- en pleine descente. Voir tools/emu/lib/pistes.luau (déroulé d'une piste) et tools/emu/lib/pilote.luau (pilote type au clavier).
local Pistes = require("../lib/pistes")

return Pistes.campaign({
	id = "pistes_2",
	title = "Pistes bleues (Mélèze, Cime, Combe, Vallée), snowpark Le Park, rouge Panorama",
	tracks = { "bleue_meleze", "bleue_cime", "bleue_combe", "bleue_vallee", "snowpark_lepark", "rouge_panorama" },
	rescueTrack = "bleue_cime",
	quitTrack = "snowpark_lepark",
	userId = 2201,
	name = "Bruno",
})
