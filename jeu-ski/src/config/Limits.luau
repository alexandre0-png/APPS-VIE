-- Config/Limits : seuils techniques de sécurité (pas de valeur économique). Ajustables par Glisse/Technique.

local Limits = {}

Limits.Movement = {
	SampleInterval = 0.5, -- secondes entre deux échantillons serveur de position
	MaxHorizontalSpeed = 130, -- studs/s ; >= GlisseConfig.world.maxSpeed (125), vérifié par tests/glisse_modules.luau
	MaxUpwardSpeed = 60, -- studs/s ; sauts et tremplins
	MaxTeleportDistance = 150, -- studs entre deux échantillons ; au-delà = téléportation non autorisée
	Tolerance = 1.25, -- multiplicateur de tolérance (latence, physique)
	StrikesBeforeCorrection = 2, -- échantillons suspects consécutifs avant de remettre le joueur à la dernière position valide
}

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
