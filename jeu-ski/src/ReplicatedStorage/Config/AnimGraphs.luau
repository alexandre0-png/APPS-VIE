--!strict
-- Config/AnimGraphs : graphes d'animation (données) pour Shared/AnimKit.newController. Les noms de clips sont ceux de
-- Config/AnimClips. Paramètres écrits par Modules/Glisse/GlisseAnimGraph (tuck, lean, ...).
local AnimGraphs = {}

-- Valeur de lean : -1..1, positif = virage vers la DROITE (le clip additif « carve » est un virage à gauche ; miroir si > 0).
-- Le signe réel de `bank` est à valider dans Studio (docs/CHECKLIST-TEST-STUDIO.md) : inverser avec AnimGraphs.leanSign.
AnimGraphs.leanSign = -1

AnimGraphs.ski = {
	states = {
		idle = { clip = "ski_idle" },
		push = { clip = "ski_push" },
		ride = {
			blend = { param = "tuck", points = { { v = 0, clip = "ski_glide" }, { v = 1, clip = "ski_tuck" } } },
			add = { { clip = "ski_carve", param = "lean", mirrorNeg = true, sync = true } },
		},
		plow = { clip = "ski_plow" },
		skid = { clip = "ski_skid" },
		prep = { clip = "jump_prep" },
		takeoff = { clip = "jump_takeoff" },
		air = { clip = "jump_air" },
		spin = { clip = "jump_spin" },
		flip = { clip = "jump_flip_tuck" },
		land = { clip = "jump_land" },
		grind = { clip = "ski_grind" },
		crash = { clip = "fall_tumble" },
		slide = { clip = "fall_slide" },
		getup = { clip = "fall_getup" },
	},
	fade = { default = 0.18, ["*>takeoff"] = 0.05, ["*>land"] = 0.04, ["*>crash"] = 0.08, ["air>land"] = 0.04, ["ride>push"] = 0.3, ["idle>push"] = 0.25 },
	params = {
		tuck = { value = 0, min = 0, max = 1, rate = 5 },
		lean = { value = 0, min = -1, max = 1, rate = 9 },
	},
}

AnimGraphs.board = {
	states = {
		idle = { clip = "board_idle" },
		ride = {
			clip = "board_glide",
			add = {
				{ clip = "board_carve_toe", param = "toe", sync = true },
				{ clip = "board_carve_heel", param = "heel", sync = true },
			},
		},
		skid = { clip = "board_skid" },
		prep = { clip = "board_jump" },
		air = { clip = "board_air" },
		flip = { clip = "board_air" },
		spin = { clip = "board_air" },
		land = { clip = "board_land" },
		grind = { clip = "board_grind" },
		crash = { clip = "fall_tumble" },
		slide = { clip = "fall_slide" },
		getup = { clip = "fall_getup" },
	},
	fade = { default = 0.18, ["*>land"] = 0.04, ["*>crash"] = 0.08 },
	params = {
		toe = { value = 0, min = 0, max = 1, rate = 9 },
		heel = { value = 0, min = 0, max = 1, rate = 9 },
	},
}

-- Piétons et personnages à pied. Vitesse de référence de foot_walk : 7 studs/s (Controller.speed = vitesse réelle / 7).
AnimGraphs.foot = {
	states = {
		idle = { clip = "foot_idle" },
		walk = { clip = "foot_walk" },
		run = { clip = "foot_run" },
		skate = { clip = "foot_skate" }, -- patineurs de la patinoire (Ambient/Pedestrians)
		walkSkis = { clip = "foot_walk_skis" },
		runSkis = { clip = "foot_run_skis" },
		sit = { clip = "lift_sit" },
		-- scènes de course (Anim/AnimActor.pin) : départ, arrivée, podium
		raceReady = { clip = "race_ready" },
		raceGo = { clip = "race_go" },
		finish = { clip = "finish_celebrate" },
		podium1 = { clip = "podium_1" },
		podium2 = { clip = "podium_2" },
		podium3 = { clip = "podium_3" },
	},
	fade = { default = 0.2 },
	params = {},
}
-- Aperçu de la boutique (ViewportFrame) : pose de repos du skieur, boucle douce.
AnimGraphs.preview = {
	states = { idle = { clip = "ski_idle" } },
	fade = { default = 0.2 },
	params = {},
}
AnimGraphs.footWalkSpeed = 7
AnimGraphs.footRunSpeed = 15

-- Grabs du jeu (GlisseConfig.freestyle.grabs) -> clip partiel (en l'air, par-dessus l'état courant)
AnimGraphs.grabClip = {
	mute = "grab_mute",
	indy = "grab_indy",
	nose = "grab_nose",
	tail = "grab_tail",
	method = "grab_melon",
	melon = "grab_melon",
}

return AnimGraphs
