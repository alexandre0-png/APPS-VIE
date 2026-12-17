-- ModuleScript : ReplicatedStorage/Shared/ActivitiesData
-- LOT 23 : ACTIVITÉS SECONDAIRES ET ÉVÉNEMENTS (audit C, section F ; suivi G P2-7). DONNÉES PURES : aucune logique, aucun service Roblox.
-- Lues par ActivitiesRules (règles pures, testées hors de Roblox), ServerScriptService/Activities (serveur) et StarterPlayerScripts/ActivitiesUi (affichage).
-- Règles d'équilibrage (décisions utilisateur du 10/12 et audit C, D.4) :
--   * AUCUN hasard payant : rien ici ne s'achète en Robux ; chaque récompense a un CONTENU FIXE, calculé par le serveur et affiché exactement avant l'action.
--   * Accélérateurs plafonnés PAR JOUR (jour UTC) : au plus 22 min de revenu par jour en pièces (cartes au trésor 4 x 4 min + boss 3 x 2 min), quelques
--     minutes d'effet « XP ×2 » (retours 6 : remplace les parchemins, monnaie sans usage), et au plus 4 x 6 min d'éclosion gagnées à la couveuse ; récompenses débloquées après UNLOCK.played s de jeu
--     (les 20 premières minutes n'ont pas de temps mort, audit C D.2). tests/activities.luau mesure l'effet sur le rythme du lot 9/16 (bande de 25 %).
--   * Temps du SERVEUR uniquement (os.time, UTC) : le client ne fait qu'afficher les comptes à rebours reçus.
local D = {}

D.version = 1

-- Déblocage : aucune récompense d'activité avant 20 min de jeu cumulé (d.played) ; le panneau l'indique avec le temps restant.
D.UNLOCK = { played = 1200 }

-- Carte au trésor (remplace les coffres temporisés : retour Studio du 2026-12-13, « le nombre de pièces n'est pas forcément le bon ») ------------
-- Le joueur OBTIENT une carte (réclamer une mission du jour, vendre un pet ou un œuf) : au plus UNE carte active, au plus une par `cooldown` s, au plus
-- `perDay` par jour UTC. La carte désigne une ZONE dorée (centre décalé du trésor de façon déterministe, rayon `zoneR`) ; le serveur donne un indice
-- « chaud / froid » d'après SA mesure de distance ; à moins de `revealR` studs, un monticule apparaît (pour ce joueur seulement) et se creuse avec un
-- ProximityPrompt ; le serveur revalide (distance <= `range`, carte active, une seule fois). RÉCOMPENSE : pièces calculées UNE FOIS par le serveur à
-- la remise de la carte (`minutes` de revenu, plancher `floor`, plafond dur `cap`), enregistrées sur la carte, affichées et versées EXACTEMENT.
-- Aucun hasard (emplacement = numéro de la carte), rien de payant. 12 emplacements FIXES vérifiés par tests/activities.luau (MapGeo : hors eau,
-- place, arène, château, domaines gardés + 18 studs, bases, chemins, secrets, plumes ; point accessible à pied, hors poche fermée).
D.MAP = {
	spots = {
		-- REFONTE V3 (carte compacte) : 12 emplacements recalculés (libres, accessibles, >= 20 studs des territoires, >= 40 studs entre eux)
		{ id = "c1", x = -148, z = -216, name = "Rives du Moulin" },
		{ id = "c2", x = 148, z = -68, name = "Abords de l'Arène" },
		{ id = "c3", x = -148, z = -44, name = "Prairie de l'Ouest" },
		{ id = "c4", x = -72, z = -132, name = "Lisière du Nord-Ouest" },
		{ id = "c5", x = -148, z = 148, name = "Prés du Sud-Ouest" },
		{ id = "c6", x = -16, z = 60, name = "Entre les routes du Sud" },
		{ id = "c7", x = 16, z = -60, name = "Route du Nord" },
		{ id = "c8", x = 8, z = -212, name = "Rive nord de la rivière" },
		{ id = "c9", x = 116, z = -180, name = "Berge de l'Est" },
		{ id = "c10", x = 0, z = -262, name = "Entre les bois et le château" },
		{ id = "c11", x = 120, z = 44, name = "Prés de l'Est" },
		{ id = "c12", x = 148, z = 148, name = "Prés du Sud-Est" },
	},
	-- ordre fixe (réparti sur la carte) : la n-ième carte d'un joueur désigne spots[order[(n - 1) % 12 + 1]]
	order = { 1, 7, 11, 5, 9, 3, 12, 8, 2, 10, 6, 4 },
	cooldown = 3600, -- secondes minimales entre deux cartes (≈ une par heure)
	perDay = 4, -- cartes au plus par joueur et par jour UTC
	minutes = 4, floor = 150, cap = 2000000000, -- récompense = 4 min de revenu à la remise (au moins 150 pièces, plafond dur), figée sur la carte
	zoneR = 30, -- rayon (studs) de la zone dorée affichée
	zoneOffset = 18, -- décalage maximal du centre de la zone par rapport au trésor (le trésor est TOUJOURS dans la zone : zoneOffset < zoneR)
	revealR = 14, -- à cette distance (serveur), le monticule apparaît pour le joueur
	range = 10, -- distance serveur maximale pour creuser (studs, plan horizontal)
	hold = 1.2, -- maintien du ProximityPrompt « Creuser » (s)
	-- indice « chaud / froid » (texte court) : première ligne dont la distance max (studs) couvre la distance mesurée par le serveur
	hints = { { 15, "Brûlant !" }, { 35, "Chaud" }, { 70, "Tiède" }, { 140, "Froid" }, { math.huge, "Glacé" } },
	name = "Carte au trésor", icon = "r_coffre", emoji = "🗺️",
}

-- Boss collectif « Gardien du Grand Nid » (F.2.2) -----------------------------------------------------------------------------------------
-- Planning UTC déterministe : un combat commence à chaque instant t tel que (t - offset) % period == 0 (aux minutes :15 et :45), annoncé `warn` s avant,
-- et dure `fight` s. PV partagés = hpPerPlayer x joueurs présents au début (1 à maxPlayers). Dégâts FIXES par coup, validés par le serveur
-- (phase, distance, joueur vivant, hors Château / combat / salle d'arène, délai entre deux coups). Récompense à la fin, pour chaque joueur ayant porté
-- au moins `minHits` coups : pièces = revenu x 60 x (baseMin + propMin x min(1, dégâts / hpPerPlayer)), x failMul si le boss n'est pas vaincu ;
-- + effet « XP ×2 » pendant `xp2` s si le boss est vaincu (retours 6 : remplace le parchemin, monnaie sans usage ; BattleRewards.applyBoost, plafond 30 min). Au plus `perDay` récompenses de boss par joueur et par jour UTC.
D.BOSS = {
	name = "Gardien du Grand Nid",
	x = -54, z = 22, r = 9, -- clairière au sud-ouest de la place, entre deux routes (MapGeo : libre sur un rayon de 12 studs)
	period = 1800, offset = 900, warn = 60, fight = 180,
	hpPerPlayer = 400, maxPlayers = 8, damage = 10, cooldown = 2.5, range = 28, minHits = 5,
	baseMin = 0.5, propMin = 1.5, failMul = 0.5, xp2 = 600, perDay = 3,
	icon = "ui_epee", emoji = "⚔️",
}

-- Couveuse de base (F.2.4) -----------------------------------------------------------------------------------------------------------------
-- Une couveuse devant chaque base (position fixe hors de l'emprise maximale de la base, côté droit de l'entrée). Le propriétaire y place l'œuf de sa base
-- qui a le PLUS de temps restant : il quitte son emplacement (qui se libère) et finit d'éclore en factor x temps restant (au plus maxSave s gagnées, jamais
-- moins de minLeft s). Quand il est prêt, « Récupérer » le remet sur un emplacement libre, prêt à éclore, avec une récompense FIXE (effet « XP ×2 » pendant `xp2` s ; retours 6 : remplace le parchemin).
-- Au plus perDay œufs placés par jour UTC ; un seul œuf à la fois.
D.INCUBATOR = {
	factor = 0.6, maxSave = 360, minLeft = 5, perDay = 4, range = 12, xp2 = 300,
	-- Retour Studio (refonte v3, « Couveuse ? ») : la couveuse était à 44 studs SUR LE CÔTÉ de la base, à mi-chemin de la base voisine (on ne
	-- savait pas à qui elle était). Elle est maintenant DEVANT la base, juste à droite de la route qui mène à la place (on passe devant en sortant),
	-- hors de l'emprise maximale (72 x 72 : avant 44 > 36) et hors du dégagement de la route (côté 14 : bord de route 5 + dégagement 5 + rayon).
	side = 14, forward = 44, -- position locale (studs) : à droite de la route (côté), vers la place (avant)
	-- si l'endroit est pris : candidats suivants, dans l'ordre (côté, avant) ; le premier libre (MapGeo) est retenu
	alt = { { -14, 44 }, { 14, 50 }, { -14, 50 }, { 44, 28 }, { -44, 28 } },
	icon = "oeuf_r1", emoji = "🐣", name = "Couveuse", -- icône : œuf de la rareté couvée (oeuf_r<t>), oeuf_r1 sans œuf
	-- lisibilité : invite en UN appui, textes d'action par état, aide courte la première fois que le propriétaire passe à moins de helpRange studs
	actPut = "Mettre un œuf", actTake = "Récupérer", actWait = "Voir le temps", helpRange = 18,
	help = "🐣 Ta couveuse ! « Mettre un œuf » : ton œuf le plus long y éclot plus vite. Pastille verte = prêt à récupérer.",
}

-- Panneau « Activités » ---------------------------------------------------------------------------------------------------------------------
D.SNAPSHOT_EVERY = 2 -- secondes entre deux instantanés envoyés à chaque joueur (et immédiatement après chaque action)

return D
