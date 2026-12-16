--!strict
-- Config/Sounds : sons synthétiques du jeu (assets/src/audio_synth_ski.py), téléversés par Open Cloud sur le compte du créateur.
-- `id` = asset Roblox ; `loop` = lecture en boucle ; `vol` = volume de base (0..1). Modération Roblox : voir docs/SONS.md (tant qu'un son n'est pas Approved, il reste muet).
-- Un son dont l'id vaut 0 est ignoré silencieusement par les contrôleurs audio. Source de vérité des ids : assets/audio/ids.json.
local Sounds = {
	ambiance_montagne_loop = { id = 134503211293979, loop = true, vol = 0.3 },
	ambiance_nuit_loop = { id = 135850157477119, loop = true, vol = 0.25 },
	arrivee = { id = 131683365508964, loop = false, vol = 0.6 },
	boule_impact = { id = 126088594291110, loop = false, vol = 0.6 },
	boule_lancer = { id = 93449038589960, loop = false, vol = 0.6 },
	carre_loop = { id = 137609820946592, loop = true, vol = 0.35 },
	checkpoint = { id = 79423781987482, loop = false, vol = 0.6 },
	chute = { id = 126996434045284, loop = false, vol = 0.6 },
	cloche = { id = 110340939108136, loop = false, vol = 0.6 },
	compte_1 = { id = 137750952904824, loop = false, vol = 0.6 },
	compte_2 = { id = 132912201419819, loop = false, vol = 0.6 },
	compte_3 = { id = 92683019200145, loop = false, vol = 0.6 },
	decollage = { id = 89209430775633, loop = false, vol = 0.6 },
	depart_go = { id = 75805991321421, loop = false, vol = 0.6 },
	derapage_loop = { id = 74066505333166, loop = true, vol = 0.4 },
	elimination = { id = 118478813017757, loop = false, vol = 0.6 },
	embarquement = { id = 118214104597853, loop = false, vol = 0.6 },
	gare_ambiance_loop = { id = 99981893066762, loop = true, vol = 0.3 },
	glisse_loop = { id = 91430466803475, loop = true, vol = 0.3 },
	niveau = { id = 118478359148244, loop = false, vol = 0.6 },
	pas_neige_1 = { id = 129409829769107, loop = false, vol = 0.6 },
	pas_neige_2 = { id = 139881631943603, loop = false, vol = 0.6 },
	pas_neige_3 = { id = 114178485085589, loop = false, vol = 0.6 },
	piece = { id = 129599861417719, loop = false, vol = 0.6 },
	pylone_passage = { id = 114303600060153, loop = false, vol = 0.6 },
	reception = { id = 79037186639348, loop = false, vol = 0.6 },
	remontee_moteur_loop = { id = 134990247324287, loop = true, vol = 0.3 },
	toast = { id = 119081164162150, loop = false, vol = 0.6 },
	ui_click = { id = 70818030475757, loop = false, vol = 0.6 },
	ui_close = { id = 102254985967520, loop = false, vol = 0.6 },
	ui_erreur = { id = 77611021918877, loop = false, vol = 0.6 },
	ui_hover = { id = 101300563369530, loop = false, vol = 0.6 },
	ui_open = { id = 109457894730459, loop = false, vol = 0.6 },
	vent_fort_loop = { id = 138497590987550, loop = true, vol = 0.45 },
	vent_leger_loop = { id = 99060570701096, loop = true, vol = 0.35 },
}

return Sounds
