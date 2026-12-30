-- Config/Competitions : paramètres techniques des courses et batailles de neige (session Compétitions).
-- AUCUN montant de récompense ici : les montants viennent de Config/Rewards (via Progression.reportPlan).
-- Ce module ne contient que des seuils de règles, de sécurité et de réglage de jeu (valeurs de test à caler en Studio).

local Competitions = {}

----------------------------------------------------------------------------------------------------
-- COURSES
----------------------------------------------------------------------------------------------------
Competitions.Race = {
	Modes = { "classic", "slalom", "time_trial", "cross" },

	-- Par mode : départ groupé ou individuel, nombre de joueurs, tours, pénalités.
	ModeRules = {
		classic = {
			massStart = true,
			minRunners = 1,
			maxRunners = 12,
			rewardKey = "race",
			podiumRewardKey = "race_podium",
		},
		slalom = {
			massStart = false,
			minRunners = 1,
			maxRunners = 12,
			rewardKey = "slalom",
			gates = true,
			startInterval = 6,
		},
		time_trial = {
			massStart = false,
			minRunners = 1,
			maxRunners = 1,
			rewardKey = "race",
			solo = true,
			startInterval = 0,
		},
		cross = {
			massStart = true,
			minRunners = 2,
			maxRunners = 12,
			rewardKey = "race",
			podiumRewardKey = "race_podium",
		},
	},

	LobbySeconds = 20, -- attente des inscrits avant le compte à rebours
	CountdownSeconds = 5, -- compte à rebours de départ (horloge serveur)
	MaxRaceSeconds = 600, -- durée maximale d'une course : au-delà, les non-arrivés sont DNF
	CloseAfterFirstFinishSeconds = 60, -- clôture après l'arrivée du premier ou, s'il est plus tardif, le dernier départ (slalom) : les autres ont ce délai

	-- Contrôle de vraisemblance des temps (anti-triche). Facteurs appliqués à Config/Limits.Movement.
	SpeedSlack = 1.0, -- multiplicateur de la vitesse horizontale maximale autorisée (1.0 = valeur de Limits)
	ParFloorFactor = 0.6, -- plancher : un temps < parTime.fast × ce facteur est refusé (record impossible)
	MinTimeFraction = 0.9, -- le temps final ne peut pas être inférieur à ce ratio du temps physique minimal
	MaxImplausibleSamples = 2, -- échantillons implausibles (téléportation/vitesse) tolérés avant disqualification
	IncidentDedupSeconds = 1, -- une correction AntiExploit dans cette fenêtre d'un incident déjà compté par un échantillon n'est pas recomptée
	MaxSampleGap = 3, -- secondes : écart maximal entre deux échantillons pour raccorder un segment (sinon « trou »)
	MaxGapsAllowed = 3, -- trous d'échantillonnage tolérés (déconnexion/lag) avant disqualification

	-- Départ
	FalseStartDistance = 6, -- studs parcourus avant le signal = faux départ
	FalseStartPenalty = 2, -- secondes ajoutées
	StartSettleSeconds = 1.5, -- après le placement sur la ligne : délai pendant lequel l'ancienne position renvoyée par le client (latence) n'est pas un faux départ

	-- Points de contrôle et portes
	CheckpointRadius = 12, -- rayon par défaut si la piste n'en précise pas
	FinishRadius = 12,
	GateHeightTolerance = 14, -- studs de tolérance verticale pour franchir une porte
	PhotoFinishGap = 0.15, -- s : écart à la ligne sous lequel l'arrivée est un photo-finish
	MissedGatePenalty = 5, -- secondes par porte manquée (slalom)
	MaxMissedGates = 4, -- au-delà : disqualifié (slalom)

	-- Records
	SampleInterval = 0.2, -- secondes entre deux échantillons serveur de position d'une course (5 Hz)
	MaxConcurrentRaces = 8, -- courses ouvertes simultanément sur un serveur
	ActionCooldown = 1.5, -- secondes minimales entre deux demandes de même type (join/leave) d'un joueur
	LeaderboardSize = 50, -- taille des classements jour/semaine tenus en mémoire par serveur

	-- Qualité de récompense (0..1) : interpolation dans la fourchette de Config/Rewards
	Reward = {
		MinFieldForPodium = 3, -- arrivants minimum pour obtenir la récompense de podium
		PodiumRanks = 3,
		SoloQualityCap = 0.7, -- course solo : qualité plafonnée (anti-farm)
		SoloCooldownSeconds = 300, -- récompense solo : au plus une fois par piste/mode et par fenêtre
		SoloImproveBypass = true, -- un nouveau record personnel débloque la récompense malgré le délai
		MinFinishersForRewards = 1,
	},
}

----------------------------------------------------------------------------------------------------
-- BATAILLES DE NEIGE
----------------------------------------------------------------------------------------------------
Competitions.Battle = {
	Modes = { "ffa", "teams", "fort_capture", "koth" },

	ModeRules = {
		ffa = { teams = 0, minPlayers = 3, maxPlayers = 16, timeLimit = 240, scoreLimit = 20 },
		teams = { teams = 2, minPlayers = 4, maxPlayers = 16, timeLimit = 120, scoreLimit = 15, rounds = 3 }, -- limites PAR MANCHE ; 2 manches gagnantes
		fort_capture = {
			teams = 2,
			minPlayers = 4,
			maxPlayers = 16,
			timeLimit = 360,
			scoreLimit = 300,
			zoneScoring = true,
		},
		koth = { teams = 0, minPlayers = 3, maxPlayers = 16, timeLimit = 300, scoreLimit = 200, zoneScoring = true },
	},

	LobbySeconds = 25,
	QueueTimeoutSeconds = 90, -- file sans assez de joueurs : sortie automatique (motif not_enough_players)
	MergeAfterSeconds = 20, -- files incomplètes de modes différents : regroupées si, ensemble, elles suffisent à un mode
	InviteAfterSeconds = 5, -- attente réelle avant d'appeler les joueurs libres
	InviteRepeatSeconds = 300, -- délai entre deux appels pour un même demandeur
	InviteCooldownSeconds = 60, -- un appel « quelqu'un cherche une bataille » au plus par minute et par serveur
	CountdownSeconds = 5,
	Rounds = { IntermissionSeconds = 8 }, -- entracte entre deux manches (modes à plusieurs manches)

	-- Personnage
	MaxHealth = 100,
	RegenDelay = 6, -- secondes sans dégât avant régénération
	RegenPerSecond = 8,

	-- Boule de neige (aucune arme payante : mêmes valeurs pour tous)
	Snowball = {
		Damage = 20, -- 5 touches pour éliminer (dégâts modérés)
		MinDamageFraction = 0.6, -- fraction des dégâts à portée maximale (décroissance linéaire)
		FalloffStart = 40, -- studs : dégâts pleins en dessous
		FalloffEnd = 140, -- studs : dégâts minimaux au-dessus
		MinSpeed = 70, -- studs/s à charge 0
		MaxSpeed = 140, -- studs/s à charge 1
		Gravity = 45, -- studs/s² (valeur de jeu : trajectoire tendue, plus légère que workspace.Gravity)
		Drag = 0.15, -- amortissement linéaire par seconde
		Radius = 0.8, -- rayon de collision du projectile
		MaxLifetime = 4, -- secondes
		MaxRange = 220, -- studs depuis le point de tir
		FireCooldown = 0.55, -- secondes entre deux tirs d'un joueur
		MaxAmmo = 8,
		AmmoRegenSeconds = 1.6, -- une boule de neige tous les 1,6 s
		ChargeMin = 0, -- charge acceptée (0..1)
		ChargeMax = 1,
		-- Volume touché : capsule verticale. Hauteurs mesurées depuis la HumanoidRootPart (la position connue du serveur), qui est à
		-- 3 studs du sol en R6 comme en R15 : pieds à -3, sommet du crâne vers +2,4.
		HitRadius = 2.2, -- rayon de la capsule (largeur du joueur)
		HitCenterHeight = -0.3, -- milieu du corps
		HitBodyHeight = 5.4, -- des pieds au sommet de la tête
		SpawnHeight = 3.2, -- hauteur d'émission au-dessus de la HumanoidRootPart (juste au-dessus de la tête)
	},

	Pool = {
		Size = 96, -- projectiles préallouées par match (réutilisés)
		MaxActivePerPlayer = 4,
	},

	-- Réapparition rapide + protection
	Respawn = {
		Delay = 2.5,
		ProtectionSeconds = 3,
		ProtectionEndsOnThrow = true,
		MinProtectionAfterThrow = 0.4, -- secondes avant fin de protection après un tir
	},

	-- Score
	Scoring = {
		PointsPerElimination = 1,
		FeedLimitPerVictim = 5, -- éliminations de la même victime par le même tueur comptant pour le score
		ZonePointsPerSecond = 1, -- points d'équipe/joueur par seconde de zone tenue (fort_capture, koth)
		ElimPointsInZoneModes = 1,
	},

	-- Zones (forts, colline)
	Zones = {
		DefaultRadius = 18,
		DefaultHeightTolerance = 12,
		DefaultCaptureSeconds = 12,
		MaxCapturers = 3, -- au-delà de 3 présents, la capture n'accélère plus
		DecayFactor = 0.5, -- vitesse de retombée de la jauge quand personne n'est en train de capturer
	},

	-- Filet de sécurité « joueur coincé / sorti de l'arène » : remis à un point d'apparition après `Seconds` hors zone de jeu
	-- (disque autour des points d'apparition + Margin, plancher = spawn le plus bas - FallDepth). Aucune pénalité.
	Recovery = { Margin = 90, FallDepth = 120, Seconds = 3, Cooldown = 6 },

	-- Zone qui rétrécit (mêlée générale) : cercle sûr autour de l'arène ; hors du cercle, dégâts continus modérés.
	Ring = {
		Modes = { ffa = true },
		StartFraction = 0.3, -- fraction de la durée de manche avant le début du rétrécissement
		MinRadiusFraction = 0.35, -- rayon final / rayon initial
		DamagePerSecond = 6,
		DefaultMargin = 20, -- rayon initial par défaut = point d'apparition le plus éloigné + marge
	},
	StatusInterval = 0.25, -- diffusion de l'état personnel (vie, munitions, scores, zone) aux joueurs du match

	-- Équipes
	AllowFriendlyFire = false,

	-- Exploitation serveur
	MaxConcurrentMatches = 3,
	NoGlideMargin = 30, -- studs autour des points d'apparition et des zones de l'arène couverts par la boîte NoGlide
	NoGlideHeadroom = 40, -- studs au-dessus de l'arène couverts par la boîte NoGlide (le personnage est ~3 studs au-dessus du sol)
	ActionCooldown = 1.5, -- join/leave : délai minimal par joueur
	UpdateInterval = 1 / 30, -- pas de simulation serveur

	-- Arènes (décor : session Montagne/Environnement). Format : { id, modes = {...}, spawns = { {X,Y,Z}, ... },
	-- zones = { { id, pos = {X,Y,Z}, radius?, captureSeconds?, initialOwner? } } }. Aucune arène livrée : BattleJoin renvoie
	-- « no_arena » tant que la liste est vide.
	Arenas = {},

	-- Récompenses : conditions de participation (anti-AFK/anti-farm). Les montants restent dans Config/Rewards.
	Reward = {
		MinActiveSeconds = 45,
		MinThrows = 3,
		MinPlayersForReward = 3, -- = plus petit minPlayers de ModeRules : un match qui démarre peut toujours payer
		MinMatchSeconds = 60,
		RewardKey = "battle",
		WinRewardKey = "battle", -- même activité ; le résultat « win » est transmis séparément (contrat Progression)
		MinQuality = 0.25, -- qualité d'un participant sans contribution notable
	},
}

----------------------------------------------------------------------------------------------------
-- CONCOURS DE FREESTYLE (le score de tricks est mesuré par Glisse : FreestyleApi ; ici seulement l'organisation)
----------------------------------------------------------------------------------------------------
Competitions.Freestyle = {
	Rounds = 2, -- manches par concours ; le total des scores valides classe
	RunSeconds = 90, -- durée d'une manche
	IntermissionSeconds = 10,
	LobbySeconds = 20,
	QueueTimeoutSeconds = 90, -- inscription sans assez de joueurs : sortie automatique (motif not_enough_players)
	ReadySeconds = 10, -- préavis minimal avant le départ quand le nombre de joueurs requis est atteint tard
	SummaryGraceSeconds = 6, -- attente du résumé de session de Glisse après la fin d'une manche (sinon score 0)
	MinPlayers = 2,
	MaxPlayers = 12,
	MinPlayersForRewards = 3, -- en dessous : traité comme solo (qualité plafonnée, pas de rang) — même règle que les courses
	SuspiciousReasons = { spin_rate = true, air_too_long = true }, -- rejets de Glisse comptés comme tricherie (pas les rejets « ballistic »)
	RequireSummaryStart = false, -- refuser aussi un résumé SANS startedAtServer (à activer quand Glisse le fournit toujours)
	MaxSuspicious = 2, -- figures suspectes cumulées avant disqualification du concours
	MaxRunScore = 20000, -- plafond de score par manche (cohérent avec Glisse tricks.maxRunScore)
	MaxConcurrentContests = 2,
	ActionCooldown = 1.5,
	SoloQualityCap = 0.7,
	-- Zones de concours (parc à figures, session Montagne) : { id, spawns = { {X,Y,Z}, ... } }. Aucune zone livrée :
	-- FreestyleJoin répond « no_zone » tant que la liste est vide.
	Zones = {},
	-- Jury (notes détaillées affichées dans l'écran de résultats ; le classement reste celui du score mesuré par Glisse).
	Jury = {
		DefaultEvent = "slopestyle",
		MaxSpin = 1440,
		MaxAirTime = 8,
		MaxFlips = 2, -- |trick.flips| accepté (Glisse : 0..±2) ; au-delà : 0
		ComboBonus = 2, -- points de note d'enchaînement (sur 10) quand TOUTES les figures associent ≥ 2 éléments (vrille / salto / saisie)
		MaxTricksPerRound = 40,
		SketchyWeight = 1.5, -- une réception douteuse pèse 1,5 fois sa part dans la perte de note d'exécution
		Difficulty = { SpinDivisor = 1080, SpinWeight = 6, GrabBonus = 1.5, SwitchBonus = 1, FlipBonus = 2.5, AirBonus = 1.5, TopN = 3 },
		Events = {
			slopestyle = { targetAir = 1.6, targetTricks = 6, weights = { difficulty = 0.30, execution = 0.25, amplitude = 0.15, chaining = 0.30 } },
			bigair = { targetAir = 2.6, targetTricks = 2, weights = { difficulty = 0.35, execution = 0.25, amplitude = 0.35, chaining = 0.05 } },
			halfpipe = { targetAir = 1.8, targetTricks = 5, weights = { difficulty = 0.25, execution = 0.25, amplitude = 0.30, chaining = 0.20 } },
		},
	},
}

----------------------------------------------------------------------------------------------------
-- PONT VERS PROGRESSION (contexte de Progression.reportPlan ; aucun montant)
----------------------------------------------------------------------------------------------------
Competitions.Bridge = {
	DefaultDiscipline = "ski", -- discipline transmise à Progression (jamais lue d'un attribut déclaré par le client)
	MaxContentLength = 64,
}

----------------------------------------------------------------------------------------------------
-- HUD DE BATAILLE (client : affichage seulement, aucune autorité)
----------------------------------------------------------------------------------------------------
Competitions.BattleHud = {
	ChargeSeconds = 0.9, -- temps de maintien pour une charge pleine
	MaxVisibleProjectiles = 48,
	MaxImpacts = 24,
	KillfeedMax = 5,
	KillfeedSeconds = 6,
	HitMarkerSeconds = 0.35,
	DamageFlashSeconds = 0.6,
	DamageNumberSeconds = 0.9, -- chiffre de dégâts flottant (tireur)
	HurtArrowSeconds = 1.1, -- flèche de provenance du coup (victime)
	ImpactSeconds = 0.8,
	BannerSeconds = 2.5,
	RoundEndBannerSeconds = 6, -- fin de manche : titre + score en manches visibles pendant l'entracte
	LowHealthFraction = 0.3, -- barre de vie en alerte en dessous
	-- Camps : couleur (RVB, aussi celle des drapeaux de l'arène) ET symbole, pour ne jamais dépendre de la couleur seule.
	Teams = {
		[1] = { nameKey = "ui.battle.hud.team1.label", symbol = "●", color = { 74, 168, 255 } },
		[2] = { nameKey = "ui.battle.hud.team2.label", symbol = "▲", color = { 255, 110, 100 } },
	},
	AllyMarkerDistance = 120, -- studs : au-delà, le repère au-dessus d'un coéquipier disparaît (jamais visible à travers le décor)
	-- Sons : CLÉS de Config/Sounds (jamais d'id ici ; clé absente ou id 0 / non approuvé = silencieux, sans erreur).
	Sounds = {
		throw = "boule_lancer",
		empty = "ui_erreur", -- tir sans munition
		hit = "boule_impact",
		hurt = "boule_impact",
		eliminated = "elimination",
		roundStart = "cloche",
		win = "arrivee",
		impact = "boule_impact",
		countdown3 = "compte_3",
		countdown2 = "compte_2",
		countdown1 = "compte_1",
		go = "depart_go",
		checkpoint = "checkpoint",
		finish = "arrivee",
	},
	-- Animation de lancer (code, sans asset) : angles en degrés du bras droit
	ThrowAnimation = { WindUpDegrees = -70, ReleaseDegrees = 40, Seconds = 0.28 },
}

----------------------------------------------------------------------------------------------------
-- MATCHMAKING PAR NIVEAU (optionnel)
----------------------------------------------------------------------------------------------------
Competitions.Matchmaking = {
	Enabled = false, -- désactivé par défaut : file d'attente simple
	LevelWindow = 5, -- écart de niveau accepté au départ
	WindowGrowthPerSeconds = 10, -- toutes les N secondes d'attente...
	WindowGrowthAmount = 3, -- ...l'écart accepté augmente de ce nombre
	MaxWaitSeconds = 90, -- au-delà : tout niveau accepté
}

----------------------------------------------------------------------------------------------------
-- ÉVÉNEMENTS AUTOMATIQUES (exécution ; les horaires sont dans Config/Events)
----------------------------------------------------------------------------------------------------
Competitions.EventRuntime = {
	AnnounceMinutes = { 10, 5, 1 }, -- annonces avant le départ (minutes)
	CountdownFromSeconds = 10, -- compte à rebours affiché sur les 10 dernières secondes
	LateJoinMinRemainingSeconds = 120, -- serveur démarré en cours d'événement : on le suit s'il reste au moins ce temps
	LateStartGraceSeconds = 30, -- retard toléré pour lancer quand même le départ
}

-- Téléportations (départ de course, apparition de bataille, placement de concours) : la destination est chargée chez le client
-- avant le déplacement (StreamingEnabled). MaxWaitSeconds + Race.StartSettleSeconds reste sous les comptes à rebours : un joueur
-- au réseau lent est quand même sur la ligne avant le signal (tests/teleport_streaming.luau).
Competitions.Teleport = {
	StreamTimeout = 5, -- secondes accordées à RequestStreamAroundAsync
	MaxWaitSeconds = 3, -- au-delà, le joueur est déplacé même si le chargement continue
	SkipDistance = 192, -- studs : plus près, la zone est déjà chargée (StreamingMinRadius = 256), déplacement immédiat
}

return Competitions
