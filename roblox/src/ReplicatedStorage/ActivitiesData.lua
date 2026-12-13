-- ModuleScript : ReplicatedStorage/Shared/ActivitiesData
-- LOT 23 : ACTIVITÉS SECONDAIRES ET ÉVÉNEMENTS (audit C, section F ; suivi G P2-7). DONNÉES PURES : aucune logique, aucun service Roblox.
-- Lues par ActivitiesRules (règles pures, testées hors de Roblox), ServerScriptService/Activities (serveur) et StarterPlayerScripts/ActivitiesUi (affichage).
-- Règles d'équilibrage (décisions utilisateur du 10/12 et audit C, D.4) :
--   * AUCUN hasard payant : rien ici ne s'achète en Robux ; chaque récompense a un CONTENU FIXE, calculé par le serveur et affiché exactement avant l'action.
--   * Accélérateurs plafonnés PAR JOUR (jour UTC) : au plus 12 min de revenu par jour en pièces (coffres 6 x 1 min + boss 3 x 2 min), quelques œufs de
--     rareté <= Rare, quelques parchemins, et au plus 4 x 6 min d'éclosion gagnées à la couveuse ; récompenses débloquées après UNLOCK.played s de jeu
--     (les 20 premières minutes n'ont pas de temps mort, audit C D.2). tests/activities.luau mesure l'effet sur le rythme du lot 9/16 (bande de 25 %).
--   * Temps du SERVEUR uniquement (os.time, UTC) : le client ne fait qu'afficher les comptes à rebours reçus.
local D = {}

D.version = 1

-- Déblocage : aucune récompense d'activité avant 20 min de jeu cumulé (d.played) ; le panneau l'indique avec le temps restant.
D.UNLOCK = { played = 1200 }

-- Coffres au trésor de la carte (F.2.1) --------------------------------------------------------------------------------------------------
-- 12 emplacements FIXES vérifiés par tests/activities.luau (MapGeo : hors eau, place, arène, château, domaines gardés + 18 studs, bases, chemins,
-- secrets, plumes ; point accessible à pied, hors poche fermée). Un coffre apparaît sur un emplacement libre, reste `life` secondes, puis l'emplacement
-- est libéré ; un nouveau coffre apparaît `respawn` secondes plus tard (compte à rebours affiché). Chaque joueur ouvre un même coffre AU PLUS une fois.
D.CHEST = {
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
	-- ordre de rotation des emplacements (fixe, réparti sur la carte) : le n-ième coffre va sur order[n], ou le suivant libre
	order = { 1, 7, 11, 5, 9, 3, 12, 8, 2, 10, 6, 4 },
	active = 3, -- coffres présents en même temps sur le serveur
	life = 600, -- secondes de présence d'un coffre
	respawn = 180, -- secondes avant qu'un emplacement libéré reçoive un nouveau coffre
	perDay = 6, -- ouvertures récompensées par joueur et par jour UTC
	range = 12, -- distance serveur maximale (studs, centre du coffre)
	hold = 1, -- maintien du ProximityPrompt (s)
	cooldown = 3, -- secondes minimales entre deux ouvertures d'un même joueur
	-- contenu déterminé par le numéro d'apparition du coffre (AUCUN tirage) : n-ième coffre = kinds[cycle[(n - 1) % #cycle + 1]]
	cycle = { "coins", "coins", "scroll", "coins", "egg" },
	kinds = {
		coins = { name = "Coffre de pièces", icon = "r_coins_m", emoji = "🪙", minutes = 1, floor = 250 }, -- 1 min de revenu actuel (au moins 250 pièces)
		scroll = { name = "Coffre du savant", icon = "r_parchemin_xp", emoji = "📜", scrolls = 1, minutes = 0.5, floor = 120 }, -- 1 parchemin d'XP + 30 s de revenu
		egg = { name = "Coffre à œuf", icon = "r_coffre", emoji = "🧰", eggMin = 1, eggMax = 3 }, -- un œuf garanti : rareté = meilleure découverte - 1, bornée à [Commun, Rare]
	},
}

-- Heure des trésors (événement quotidien, UTC) : les coffres reviennent deux fois plus vite. Le plafond quotidien NE change PAS.
D.TREASURE_HOUR = { fromHour = 19, toHour = 20, respawnMul = 0.5, name = "Heure des trésors" }

-- Boss collectif « Gardien du Grand Nid » (F.2.2) -----------------------------------------------------------------------------------------
-- Planning UTC déterministe : un combat commence à chaque instant t tel que (t - offset) % period == 0 (aux minutes :15 et :45), annoncé `warn` s avant,
-- et dure `fight` s. PV partagés = hpPerPlayer x joueurs présents au début (1 à maxPlayers). Dégâts FIXES par coup, validés par le serveur
-- (phase, distance, joueur vivant, hors Château / combat / salle d'arène, délai entre deux coups). Récompense à la fin, pour chaque joueur ayant porté
-- au moins `minHits` coups : pièces = revenu x 60 x (baseMin + propMin x min(1, dégâts / hpPerPlayer)), x failMul si le boss n'est pas vaincu ;
-- + `scrolls` parchemins si le boss est vaincu. Au plus `perDay` récompenses de boss par joueur et par jour UTC.
D.BOSS = {
	name = "Gardien du Grand Nid",
	x = -54, z = 22, r = 9, -- clairière au sud-ouest de la place, entre deux routes (MapGeo : libre sur un rayon de 12 studs)
	period = 1800, offset = 900, warn = 60, fight = 180,
	hpPerPlayer = 400, maxPlayers = 8, damage = 10, cooldown = 2.5, range = 28, minHits = 5,
	baseMin = 0.5, propMin = 1.5, failMul = 0.5, scrolls = 1, perDay = 3,
	icon = "ui_epee", emoji = "⚔️",
}

-- Couveuse de base (F.2.4) -----------------------------------------------------------------------------------------------------------------
-- Une couveuse devant chaque base (position fixe hors de l'emprise maximale de la base, côté droit de l'entrée). Le propriétaire y place l'œuf de sa base
-- qui a le PLUS de temps restant : il quitte son emplacement (qui se libère) et finit d'éclore en factor x temps restant (au plus maxSave s gagnées, jamais
-- moins de minLeft s). Quand il est prêt, « Récupérer » le remet sur un emplacement libre, prêt à éclore, avec une récompense FIXE (parchemins).
-- Au plus perDay œufs placés par jour UTC ; un seul œuf à la fois.
D.INCUBATOR = {
	factor = 0.6, maxSave = 360, minLeft = 5, perDay = 4, range = 12, scrolls = 1,
	side = 44, forward = 28, -- position locale (studs) : à droite de l'entrée (côté), vers la place (avant), hors de l'emprise maximale (72 x 72)
	-- si l'endroit est pris (route coudée des bases 3 et 5) : candidats suivants, dans l'ordre (côté, avant) ; le premier libre (MapGeo) est retenu
	alt = { { -44, 28 }, { 44, 14 }, { -44, 14 }, { 44, 0 }, { -44, 0 } },
	icon = "oeuf_r1", emoji = "🐣", name = "Couveuse", -- icône : œuf de la rareté couvée (oeuf_r<t>), oeuf_r1 sans œuf
}

-- Panneau « Activités » ---------------------------------------------------------------------------------------------------------------------
D.SNAPSHOT_EVERY = 2 -- secondes entre deux instantanés envoyés à chaque joueur (et immédiatement après chaque action)

return D
