-- Config/Limits : seuils techniques de sécurité (pas de valeur économique). Ajustables par Glisse/Technique.

local Limits = {}

Limits.Movement = {
	SampleInterval = 0.5, -- secondes entre deux échantillons serveur de position
	-- Hors glisse (marche, course à pied, gares) : plafond bas. En glisse, la limite est DÉRIVÉE du modèle de glisse
	-- (Modules.Glisse.GlisseConfig.world.maxSpeed, vitesse plafond de la physique) : voir Plausibility.horizontalLimit.
	MaxHorizontalSpeed = 40, -- studs/s hors glisse (Humanoid ≈ 16 + sprint, marge incluse)
	GlideAttribute = "GlisseDiscipline", -- attribut du personnage posé par le serveur Glisse ; "none" ou absent = pas de glisse
	GlideConfigPath = { "Modules", "Glisse", "GlisseConfig" }, -- sous ReplicatedStorage ; absent = repli GlideFallbackSpeed
	GlideFallbackSpeed = 125, -- studs/s si GlisseConfig est introuvable (même valeur que world.maxSpeed au 2026-12-12)
	MaxUpwardSpeed = 60, -- studs/s ; sauts et tremplins
	MaxTeleportDistance = 150, -- studs entre deux échantillons ; au-delà = téléportation non autorisée
	Tolerance = 1.25, -- multiplicateur de tolérance (latence, physique), appliqué à toutes les limites
	StrikesBeforeCorrection = 2, -- échantillons suspects consécutifs avant de remettre le joueur à la dernière position valide
	-- Contrat de repositionnement serveur (AntiExploit.reposition, docs/INTERFACES.md) : après un déplacement serveur
	-- déclaré, les échantillons encore issus de l'ancien état client (en vol réseau) sont ignorés sans infraction jusqu'à
	-- ce que le client soit vu près de la nouvelle position (accusé), au plus RepositionGraceSeconds.
	-- Limite de glisse conditionnée au sol (audit sécurité M4) : la discipline déclarée n'ouvre la limite haute que si
	-- le serveur trouve un sol à moins de GlideGroundProbe studs sous le joueur, ou s'il est en l'air depuis moins de
	-- GlideMaxAirborne s (sauts, tremplins, falaises). Au-delà : limite « à pied » (vol au-dessus de la carte recalé).
	GlideGroundProbe = 60,
	GlideMaxAirborne = 6,
	RepositionGraceSeconds = 1.5,
	RepositionAckRadius = 12, -- studs : le client est considéré comme repositionné à moins de cette distance
	-- Raisons acceptées (le client reçoit la raison dans PositionCorrected ; toute autre valeur est refusée).
	RepositionReasons = {
		"speed", -- recalages AntiExploit (vraisemblance)
		"upward",
		"teleport",
		"glisse_restart", -- retour au départ (Glisse)
		"lift_board", -- embarquement / débarquement / sortie forcée d'une remontée (Montagne)
		"lift_exit",
		"race_start", -- ligne de départ, repositionnement de course (Compétitions)
		"battle_spawn", -- apparition / réapparition en bataille (Compétitions)
		"contest_place", -- placement d'un concours freestyle (Compétitions)
		"spawn", -- réapparition générique (village)
		"go_to_start", -- « Aller au départ » depuis la carte ou le panneau Départs (Glisse)
	},
}

-- Zones où la glisse n'a pas lieu d'être (village, arènes de bataille) : parts taguées côté serveur. Dedans, la limite
-- « à pied » s'applique quelle que soit la discipline déclarée. Attribut de personnage InMatch = true : idem (batailles).
Limits.NoGlideTag = "NoGlide"
Limits.InMatchAttribute = "InMatch"

-- Tag CollectionService posé côté serveur sur les sièges de confiance (remontées) : contrôle de mouvement suspendu.
Limits.TrustedSeatTag = "TrustedSeat"

-- Points d'infraction : décroissance par minute, expulsion au seuil (désactivable).
Limits.Strikes = {
	invalidArgs = 1,
	rateLimited = 0.2,
	movement = 1,
	DecayPerMinute = 2,
	KickThreshold = 20,
	KickOnRemoteAbuse = true,
	KickOnMovement = false, -- glisse rapide : correction de position seulement, pas d'expulsion
}

return Limits
