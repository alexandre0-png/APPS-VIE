--!strict
-- GENERE par assets/animations/build.py : ne pas modifier a la main (docs/ANIMATIONS.md).
-- Index des clips : metadonnees immediates, donnees chargees a la demande (require du module enfant).
local Clips = {}

Clips.meta = {
	ski_idle = { dur = 4, loop = true, partial = false, additive = false, keys = 492, usage = "Immobile sur les skis (village, file d'attente, pause en piste)" },
	ski_glide = { dur = 2.4, loop = true, partial = false, additive = false, keys = 420, usage = "Glisse normale (base de l'arbre de mélange)" },
	ski_tuck = { dur = 1.6, loop = true, partial = false, additive = false, keys = 179, usage = "Position de vitesse (mélangée à la glisse selon la vitesse)" },
	ski_push = { dur = 1, loop = true, partial = false, additive = false, keys = 340, usage = "Accélération au départ : double poussée des bâtons" },
	ski_plow = { dur = 1.8, loop = true, partial = false, additive = false, keys = 302, usage = "Freinage en chasse-neige (skis en V, pointes rapprochées)" },
	ski_skid = { dur = 1.4, loop = true, partial = false, additive = false, keys = 310, usage = "Arrêt / dérapage : skis de travers, genoux fléchis, gerbe de neige" },
	ski_carve = {
		dur = 2.4,
		loop = true,
		partial = false,
		additive = true,
		keys = 304,
		usage = "Inclinaison de virage (additif, pondération continue selon le braquage ; miroir pour l'autre côté)",
	},
	jump_prep = { dur = 0.467, loop = false, partial = false, additive = false, keys = 178, usage = "Charge d'ollie : accroupi, bras en arrière (anticipation du saut)" },
	jump_takeoff = { dur = 0.367, loop = false, partial = false, additive = false, keys = 160, usage = "Impulsion : extension des jambes, bras qui montent, pieds qui quittent la neige" },
	jump_air = { dur = 1.2, loop = true, partial = false, additive = false, keys = 155, usage = "En l'air : posture détendue, légers mouvements des bras (équilibre)" },
	jump_land = { dur = 0.7, loop = false, partial = false, additive = false, keys = 269, usage = "Réception : amorti profond puis retour à la glisse" },
	jump_spin = { dur = 0.6, loop = true, partial = false, additive = false, keys = 113, usage = "Pendant une vrille : corps gainé, bras serrés sur la poitrine" },
	jump_flip_tuck = { dur = 0.8, loop = true, partial = false, additive = false, keys = 65, usage = "Pendant un salto : position groupée, mains aux tibias" },
	ski_grind = { dur = 1.6, loop = true, partial = false, additive = false, keys = 474, usage = "Grind rail / boîte : équilibre, bras écartés, genoux souples" },
	board_idle = { dur = 4, loop = true, partial = false, additive = false, keys = 515, usage = "Immobile sur la planche" },
	board_glide = { dur = 2.4, loop = true, partial = false, additive = false, keys = 408, usage = "Glisse neutre en snowboard (base de l'arbre de mélange)" },
	board_carve_toe = { dur = 2.4, loop = true, partial = false, additive = true, keys = 294, usage = "Inclinaison de carre d orteils (additif, pondération continue selon le braquage)" },
	board_carve_heel = { dur = 2.4, loop = true, partial = false, additive = true, keys = 257, usage = "Inclinaison de carre de talons (additif, pondération continue selon le braquage)" },
	board_skid = { dur = 1.4, loop = true, partial = false, additive = false, keys = 227, usage = "Arrêt / dérapage de planche : planche en travers, carre de talons plantée, gerbe" },
	board_jump = { dur = 0.7, loop = false, partial = false, additive = false, keys = 243, usage = "Saut en snowboard : accroupi, détente, jambes qui quittent la neige" },
	board_air = { dur = 1.2, loop = true, partial = false, additive = false, keys = 187, usage = "En l'air en snowboard : genoux pliés, bras d'équilibre" },
	board_land = { dur = 0.7, loop = false, partial = false, additive = false, keys = 238, usage = "Réception snowboard : amorti, retour à la glisse" },
	board_grind = { dur = 1.6, loop = true, partial = false, additive = false, keys = 463, usage = "Boardslide : planche en travers, équilibre bras écartés" },
	grab_mute = { dur = 1, loop = false, partial = true, additive = false, keys = 285, usage = "Mute : main avant sur le bord d'orteils, entre les pieds" },
	grab_indy = { dur = 1, loop = false, partial = true, additive = false, keys = 248, usage = "Indy : main arrière sur le bord d'orteils, entre les pieds" },
	grab_nose = { dur = 1, loop = false, partial = true, additive = false, keys = 251, usage = "Nose : main avant sur la pointe de la planche" },
	grab_tail = { dur = 1, loop = false, partial = true, additive = false, keys = 245, usage = "Tail : main arrière sur la queue de la planche" },
	grab_melon = { dur = 1, loop = false, partial = true, additive = false, keys = 279, usage = "Melon : main avant sur le bord de talons, entre les pieds" },
	fall_start = { dur = 0.5, loop = false, partial = false, additive = false, keys = 210, usage = "Perte d'équilibre : bras qui battent, buste vers l'arrière, pieds qui décrochent" },
	fall_tumble = { dur = 0.8, loop = true, partial = false, additive = false, keys = 242, usage = "Roulé-boulé : groupé, membres qui flottent (la rotation du corps vient de la physique)" },
	fall_slide = { dur = 1.2, loop = true, partial = false, additive = false, keys = 145, usage = "Glisse sur le dos après la chute : bras écartés, jambes tendues" },
	fall_getup = { dur = 2.2, loop = false, partial = false, additive = false, keys = 642, usage = "Se relever : appui sur les mains, redressement, secouer la neige, clic des skis" },
	foot_idle = { dur = 5, loop = true, partial = false, additive = false, keys = 602, usage = "Immobile à pied (village, attente)" },
	foot_walk = { dur = 1, loop = true, partial = false, additive = false, keys = 288, usage = "Marche à pied (vitesse de référence 7 studs/s)" },
	foot_run = { dur = 0.633, loop = true, partial = false, additive = false, keys = 213, usage = "Course à pied (vitesse de référence 15 studs/s)" },
	foot_walk_skis = { dur = 1, loop = true, partial = false, additive = false, keys = 317, usage = "Marche avec les skis sur l'épaule droite" },
	foot_run_skis = { dur = 0.667, loop = true, partial = false, additive = false, keys = 222, usage = "Course avec les skis sur l'épaule droite" },
	foot_skate = { dur = 1.6, loop = true, partial = false, additive = false, keys = 543, usage = "Patinage sur glace : poussées latérales alternées (vitesse de référence 11 studs/s)" },
	don_skis = { dur = 1.6, loop = false, partial = false, additive = false, keys = 554, usage = "Mettre les skis : penché, clic de fixation, retour debout" },
	doff_skis = { dur = 1.4, loop = false, partial = false, additive = false, keys = 469, usage = "Enlever les skis : appui, déclic, soulèvement" },
	lift_sit = { dur = 6, loop = true, partial = false, additive = false, keys = 284, usage = "Assis sur le télésiège : regarde autour, jambes qui se balancent, bâtons sur les genoux" },
	race_ready = { dur = 1.6, loop = true, partial = false, additive = false, keys = 160, usage = "Sur la ligne de départ : accroupi, bâtons plantés, respiration tendue" },
	race_go = { dur = 0.7, loop = false, partial = false, additive = false, keys = 264, usage = "Top départ : extension, bras qui tirent vers l'arrière, passage en poussée" },
	finish_celebrate = { dur = 2, loop = true, partial = false, additive = false, keys = 384, usage = "Franchissement de la ligne : bras levés, poing serré, tête haute" },
	podium_1 = { dur = 2.4, loop = true, partial = false, additive = false, keys = 218, usage = "Podium, 1re place : bras en V, grand sourire" },
	podium_2 = { dur = 2.4, loop = true, partial = false, additive = false, keys = 162, usage = "Podium, 2e place : un bras levé, l'autre salue" },
	podium_3 = { dur = 2.4, loop = true, partial = false, additive = false, keys = 111, usage = "Podium, 3e place : poing sur la poitrine, fierté" },
	snow_aim = { dur = 1, loop = true, partial = false, additive = false, keys = 207, usage = "Viser : jambes fléchies, bras de lancer en arrière, bras libre pointé" },
	snow_throw = { dur = 0.7, loop = false, partial = false, additive = false, keys = 287, usage = "Lancer : armer, torsion, bras fouetté, suivi du geste" },
	snow_hit = { dur = 0.8, loop = false, partial = false, additive = false, keys = 302, usage = "Touché par une boule : sursaut, recul, secoue la tête" },
	emote_wave = { dur = 2.4, loop = false, partial = false, additive = false, keys = 228, usage = "Salut de la main" },
	emote_cheer = { dur = 2.6, loop = false, partial = false, additive = false, keys = 846, usage = "Cri de joie : sautillements, bras en V" },
	emote_bow = { dur = 2.2, loop = false, partial = false, additive = false, keys = 553, usage = "Révérence : buste incliné, bras devant" },
	emote_snowangel = { dur = 4, loop = false, partial = false, additive = false, keys = 1168, usage = "Ange de neige : bras et jambes balayent la neige" },
	emote_dance = { dur = 4.2, loop = false, partial = false, additive = false, keys = 1508, usage = "Danse : hanches et bras en rythme" },
	emote_flip = { dur = 1.267, loop = false, partial = false, additive = false, keys = 508, usage = "Salto : impulsion, groupé, ouverture à la réception" },
	emote_s1_toast = { dur = 3, loop = false, partial = false, additive = false, keys = 337, usage = "Trinquer : tasse levée, tchin, une gorgée" },
	emote_vip = { dur = 3, loop = false, partial = false, additive = false, keys = 337, usage = "Geste VIP : tasse levée, hochement de tête, gorgée" },
}

Clips.names = {
	"ski_idle",
	"ski_glide",
	"ski_tuck",
	"ski_push",
	"ski_plow",
	"ski_skid",
	"ski_carve",
	"jump_prep",
	"jump_takeoff",
	"jump_air",
	"jump_land",
	"jump_spin",
	"jump_flip_tuck",
	"ski_grind",
	"board_idle",
	"board_glide",
	"board_carve_toe",
	"board_carve_heel",
	"board_skid",
	"board_jump",
	"board_air",
	"board_land",
	"board_grind",
	"grab_mute",
	"grab_indy",
	"grab_nose",
	"grab_tail",
	"grab_melon",
	"fall_start",
	"fall_tumble",
	"fall_slide",
	"fall_getup",
	"foot_idle",
	"foot_walk",
	"foot_run",
	"foot_walk_skis",
	"foot_run_skis",
	"foot_skate",
	"don_skis",
	"doff_skis",
	"lift_sit",
	"race_ready",
	"race_go",
	"finish_celebrate",
	"podium_1",
	"podium_2",
	"podium_3",
	"snow_aim",
	"snow_throw",
	"snow_hit",
	"emote_wave",
	"emote_cheer",
	"emote_bow",
	"emote_snowangel",
	"emote_dance",
	"emote_flip",
	"emote_s1_toast",
	"emote_vip",
}

local registered: { [string]: any } = {}

-- Enregistre des donnees (tests, surcharges) sans passer par les modules enfants.
function Clips.register(name: string, data: any)
	registered[name] = data
end

-- Donnees brutes d'un clip (nil si inconnu).
function Clips.raw(name: string): any?
	if registered[name] then
		return registered[name]
	end
	if Clips.meta[name] == nil then
		return nil
	end
	local child = (script :: any):FindFirstChild(name)
	if child == nil then
		return nil
	end
	local data = require(child :: ModuleScript)
	registered[name] = data
	return data
end

return Clips
