-- Config/Emotes : source UNIQUE du système d'emotes (serveur, client, interface, tests).
-- Contrat : remote c2s `PlayEmote(slot 1..4)` ; le serveur lit PlayerData.equipped["emote" .. slot], vérifie la possession,
-- l'état du joueur (voir Shared/EmoteRules) puis publie l'emote sur le PERSONNAGE par deux attributs répliqués :
-- `SkiEmote` (itemId, "" au repos) et `SkiEmoteSeq` (entier croissant : rejouer le même emote reste détectable).
-- Les clients proches rejouent l'animation localement (Motor6D, aucun modèle d'animation externe). Cosmétique pur :
-- aucun effet sur la glisse, l'économie ou les épreuves.
local Emotes = {}

Emotes.Slots = { "emote1", "emote2", "emote3", "emote4" } -- clés de PlayerData.equipped (voir Items.Slots.emote)

-- Remote PlayEmote : limiteur du RemoteRouter (jetons par joueur) ; le cooldown ci-dessous s'ajoute côté serveur.
Emotes.Rate = { max = 4, per = 6 }

Emotes.Cooldown = 3 -- s entre deux emotes acceptés d'un même joueur (mesuré depuis le début du précédent)
Emotes.StartMaxSpeed = 3 -- studs/s : vitesse maximale du tronc pour DÉMARRER un emote
Emotes.InterruptSpeed = 6 -- studs/s : au-delà, l'emote en cours est interrompu (marge d'hystérésis contre les à-coups)
Emotes.InterruptDelay = 0.15 -- s : durée minimale au-dessus du seuil avant l'arrêt (filtre un pic isolé)

-- Attributs de personnage (seul écrivain : service serveur Emotes).
Emotes.Attr = { id = "SkiEmote", seq = "SkiEmoteSeq" }

-- Attributs existants lus par les règles (écrivains : LiftService, Compétitions, SnowBattle, Glisse).
Emotes.Blockers = {
	lift = "OnLift",
	race = "RaceLocked",
	match = "InMatch",
	glisseState = "GlisseState", -- 0 glisse, 1 air, 2 chute (seul 0 ou absent autorise un emote)
}

-- Client : limites de rendu (budget mobile).
Emotes.View = {
	radius = 80, -- studs : au-delà, l'emote d'un autre joueur n'est pas animé
	maxAnimated = 6, -- animations simultanées d'AUTRES joueurs (les plus proches d'abord)
	maxCups = 8, -- tasses (pièces) vivantes simultanément, tous joueurs confondus
	maxCupParts = 1, -- pièces par tasse
}

-- Journal serveur minimal (Emotes.stats) : anneau des derniers événements, sans donnée personnelle hors UserId.
Emotes.JournalSize = 40

-- Raccourcis. Clavier : V ouvre / ferme la barre d'emotes, 1..4 choisissent (touches captées seulement barre ouverte).
-- Manette : DPadUp ouvre / ferme, DPadLeft / DPadRight changent la sélection, ButtonA valide, ButtonB ferme.
Emotes.Keys = { keyboard = "V", gamepadToggle = "DPadUp" }

-- Une définition PAR objet de l'emplacement « emote » (tests : aucun objet sans définition, aucune définition orpheline).
--   kind     : animation procédurale (Shared/EmoteAnim.kinds)
--   clip     : (optionnel) clip AnimKit (Config/AnimClips) utilisé en R15 à la place de `kind` ; `kind` reste le repli R6
--   duration : secondes (au moins la durée de l'animation ; le serveur libère l'attribut à ce délai)
--   cup      : (optionnel) tasse tenue en main { color = {r,g,b}, glow? = bool }
Emotes.Defs = {
	emote_wave = { kind = "wave", clip = "emote_wave", duration = 2.4 },
	emote_cheer = { kind = "cheer", clip = "emote_cheer", duration = 2.6 },
	emote_bow = { kind = "bow", clip = "emote_bow", duration = 2.2 },
	emote_snowangel = { kind = "snowangel", clip = "emote_snowangel", duration = 4.0 },
	emote_dance = { kind = "dance", clip = "emote_dance", duration = 4.2 },
	emote_flip = { kind = "flip", clip = "emote_flip", duration = 1.25 },
	emote_s1_toast = { kind = "toast", clip = "emote_s1_toast", duration = 3.0, cup = { color = { 196, 138, 78 } } },
	emote_vip = { kind = "toast", clip = "emote_vip", duration = 3.0, cup = { color = { 236, 196, 92 }, glow = true } },
}

-- Tasse : cylindre simple (Shape Cylinder : axe X), soudé à la main (R15 RightHand, R6 Right Arm), jamais de collision.
Emotes.Cup = {
	size = { 0.7, 0.8, 0.8 }, -- hauteur (axe X du cylindre), diamètre, diamètre
	offsetR15 = { 0, -0.15, -0.55 }, -- décalage dans le repère de la main (à valider dans Studio)
	offsetR6 = { 0, -0.95, -0.65 },
}

-- Interface : barre d'emotes (modèle pur Shared/UI/EmoteModel, vue UIController/EmoteView).
Emotes.Hud = {
	button = 48, -- px, bouton d'ouverture (cible tactile ; l'interface applique son plancher tactile)
	slotW = 108, -- px, une case d'emote (le nom de l'emote s'y affiche sur deux lignes au plus)
	slotH = 48,
	gap = 6,
	margin = 12,
	autoCloseSeconds = 6, -- la barre se referme seule
	holdSeconds = 0.18, -- anti double-tap : délai minimal entre deux envois depuis l'interface
}

return Emotes
