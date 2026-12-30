-- Remotes/Definitions : déclaration UNIQUE des RemoteEvents / RemoteFunctions (noms en constantes).
-- Le serveur (ServerScriptService.RemoteRouter) crée les instances sous ReplicatedStorage.Remotes au démarrage.
-- Le client les obtient via Remotes.Client.get(Names.X).
--
-- Champs d'une définition :
--   kind      : "Event" | "Function"
--   direction : "c2s" (client -> serveur, validé et limité) | "s2c" (serveur -> client uniquement)
--   rate      : { max = N, per = secondes } (seau à jetons par joueur ; obligatoire pour c2s)
--   args      : liste ordonnée de schémas d'arguments (obligatoire pour c2s ; argument en trop = refus) :
--     { type = "number", min = a, max = b, integer = bool }
--     { type = "string", maxLen = n, enum = { ... }? }
--     { type = "boolean" }
--     { type = "Vector3", maxMagnitude = n }
--     ajouter optional = true pour un argument facultatif (uniquement en fin de liste)
-- Règle : jamais de montant de monnaie, d'XP ou de résultat décidé par le client dans les arguments.
-- Ajouter une remote : proposer la définition à l'agent central (session Technique intègre).

local Names = {
	-- s2c
	DataReady = "DataReady", -- (snapshot public) profil chargé
	WalletChanged = "WalletChanged", -- (wallet, delta, reason) soldes mis à jour
	Notify = "Notify", -- (localeKey) message système
	DescentResult = "DescentResult", -- (résultat) fin de descente libre ou découverte de point d'intérêt : gains, record, délai, raison ; counted = descente valide non payée (délai) mais comptée pour les missions
	MissionsUpdated = "MissionsUpdated", -- (vue des missions) progression ou nouvelles missions (Économie)
	ProgressionChanged = "ProgressionChanged", -- (résumé { level, rank, reputation, levelsGained, ranksReached, newLicenses }) (Économie)
	InventoryChanged = "InventoryChanged", -- (inventory, equipped) après achat/équipement (session Boutique)
	PurchaseResult = "PurchaseResult", -- (kind "gamepass"|"product", key, status "cancelled"|"pending"|"granted"|"failed", itemIds) achat Robux
	SeasonChanged = "SeasonChanged", -- (aperçu du Season Pass) points, premium ou récompense récupérée
	LiftRide = "LiftRide", -- ({ liftId, boardT, arrivalT, seat, carrier }) début de trajet en remontée (session Montagne)
	PositionCorrected = "PositionCorrected", -- (cframe: CFrame, reason: Limits.Movement.RepositionReasons) tout déplacement serveur (AntiExploit.reposition) ou recalage : le client réinitialise sa glisse à cette position, jamais ne l'écrase
	LiftEnd = "LiftEnd", -- (liftId, reason : "arrived" | "desync" | "left" | "closed" | "complet" | "licence" | "cancelled") fin de trajet ou refus
	LiftCancel = "LiftCancel", -- () c2s : annule une attente d'embarquement (avant le départ du siège ; refusé en trajet), validé par le serveur
	-- Compétitions (session Compétitions) : états et résultats poussés par le serveur
	RaceState = "RaceState", -- ({ phase = "lobby"|"countdown"|"running"|"event"|"cancelled", raceId, ... }) cycle d'une course
	RaceResult = "RaceResult", -- ({ raceId, rank, time, penalty, status, personalBest, dayBest, weekBest, reward }) résultat final
	-- BattleState : { phase = "queued"|"countdown"|"left"|"ended", matchId?, mode, ... }
	--   queued : + waiting = { count, min } (joueurs en file dans ce mode, minimum pour démarrer), renvoyé à chaque changement
	--   left   : réponse à BattleLeave (+ matchId si un match est quitté) ; reason = "not_enough_players" : file expirée
	BattleState = "BattleState",
	BattleEvent = "BattleEvent", -- (événement de simulation : throw, hit, impact, eliminated, respawn, zone_*, go, status, ended ; toujours + matchId ; envoyé aux seuls joueurs rattachés au match)
	EventAnnounce = "EventAnnounce", -- ({ type = "announce"|"countdown"|"start"|"end", id, startAt UTC, minutes?, seconds? })
	-- c2s
	RaceJoin = "RaceJoin", -- (trackId, mode) demande de participation à une course
	RaceLeave = "RaceLeave", -- () abandon
	BattleJoin = "BattleJoin", -- (mode) file d'attente de bataille
	BattleLeave = "BattleLeave", -- ()
	ThrowSnowball = "ThrowSnowball", -- (direction unitaire, charge 0..1) intention de tir ; origine, vitesse et dégâts décidés par le serveur
	ClaimMission = "ClaimMission", -- Function (missionId) -> ok, raison ; le serveur lit la récompense dans la config
	RequestMissions = "RequestMissions", -- Function () -> vue des missions
	MissionClaimed = "MissionClaimed", -- (résultat) s2c : réponse à ClaimMission avec les montants réellement versés
	MissionReady = "MissionReady", -- (mission) s2c : une mission vient d'être terminée (toast discret, jamais bloquant)
	MissionsSettled = "MissionsSettled", -- s2c { when = "yesterday"|"week"|"past", count, granted } : missions terminées d'une période écoulée, versées automatiquement (un seul message)
	RequestStreak = "RequestStreak", -- Function () -> série de connexion { count, claimedToday, rewards, next... }
	RequestLive = "RequestLive", -- Function () -> { now, xpWeekend, daily, weekly } : événements en direct (lecture seule)
	ClaimLive = "ClaimLive", -- Function ("daily" | "weekly" | "rank") -> { ok, reason, granted } : réclamation une fois par jour / semaine / semaine écoulée (rang)
	LiveReady = "LiveReady", -- s2c { daily?, weekly? } : défi du jour terminé / meilleur temps de la course hebdo amélioré
	RequestAchievements = "RequestAchievements", -- Function () -> { list = { { id, titleKey, descKey, progress, target, done, item } } }
	AchievementUnlocked = "AchievementUnlocked", -- s2c { id, titleKey, descKey, item, delivered } : toast de succès
	RequestHints = "RequestHints", -- Function () -> { [id] = true } : indices contextuels déjà vus (persistés)
	MarkHint = "MarkHint", -- (id) c2s : enregistre un indice vu (id validé contre UI.Hints.Defs)
	ClaimStreak = "ClaimStreak", -- Function () -> ok, raison, versé : réclame la récompense de série du jour
	RequestDiscoveries = "RequestDiscoveries", -- Function () -> carnet de découvertes
	FreestyleJoin = "FreestyleJoin", -- () inscription au concours de freestyle
	FreestyleLeave = "FreestyleLeave", -- ()
	-- FreestyleState (s2c) : { phase, contestId, round?, rounds?, runEndsAt?, ... } cycle du concours
	--   lobby : + waiting = { count, min } renvoyé à chaque changement ; startsAt seulement quand count >= min
	--   left  : + reason = "not_enough_players" si la sortie est automatique (QueueTimeoutSeconds) ; sans reason : départ demandé
	FreestyleState = "FreestyleState",
	RequestEvents = "RequestEvents", -- Function () -> calendrier des événements des 7 prochains jours (≤ 20)
	RequestRaceBoard = "RequestRaceBoard", -- Function (trackId, mode, period) -> liste { rank, key, value } classement global course
	RequestBattleBoard = "RequestBattleBoard", -- Function (mode, period) -> liste { rank, key, value } victoires de bataille
	RequestProfile = "RequestProfile", -- Function () -> snapshot public
	ClientPerfReport = "ClientPerfReport", -- (fps, p10, pingMs, memoryMb, quality, decorCap, touch)
	SetLanguage = "SetLanguage", -- (langCode)
	SetSetting = "SetSetting", -- (key, n) réglage joueur encodé (Interface) ; clé et valeur revalidées par PlayerSettings
	SetTutorialState = "SetTutorialState", -- (status, index) état du tutoriel
	-- Boutique / inventaire (session Boutique). Toutes les fonctions renvoient { ok = bool, err = clé de Locale "shop.err.*" }.
	ShopBuyItem = "ShopBuyItem", -- Function (itemId) achat en pièces
	EquipItem = "EquipItem", -- Function (itemId, key?) équipement
	UnequipSlot = "UnequipSlot", -- Function (key)
	SaveOutfit = "SaveOutfit", -- Function (index) enregistre l'équipement actuel
	ApplyOutfit = "ApplyOutfit", -- Function (index) -> { ok, skipped, slots, colors = couleurs effectives après application }
	PromptPurchase = "PromptPurchase", -- Event (kind, key) ouvre la fenêtre d'achat Roblox si le produit est en vente
	SeasonClaimPast = "SeasonClaimPast", -- Function (clé "<saison>:<piste>:<palier>") récupère une récompense d'une saison terminée
	SeasonClaim = "SeasonClaim", -- Function (track, tier) récupère une récompense
	SeasonPreview = "SeasonPreview", -- Function () -> aperçu des deux pistes (avant achat)
	SetColor = "SetColor", -- Function (slot "jacket"|"helmet"|"pants", id de couleur "c1".."c8" | "none") couleurs personnalisées (passe Station VIP)
	ColorsState = "ColorsState", -- Function () -> { owned = passe possédé, colors = { [slot] = id } } (palette : Config/Colors)
	OutfitsState = "OutfitsState", -- Function () -> { outfits = { ["1".."N"] = { [clé d'emplacement] = itemId } }, slots = N } tenues sauvegardées
	ProductsState = "ProductsState", -- Function () -> { owned = { [clé de produit] = true } } possession des 5 produits Robux
	PurchaseHistory = "PurchaseHistory", -- Function () -> historique d'achats Robux
	-- Glisse (session Glisse, cosmétique : aucune valeur de jeu)
	GlisseSetDiscipline = "GlisseSetDiscipline", -- (discipline) équipement et pose visibles des autres
	GlisseSetState = "GlisseSetState", -- (code) 0 glisse, 1 air, 2 chute : pose visible des autres
	GlisseRestart = "GlisseRestart", -- () demande de retour au départ (refusée si mort, à pied, en attente ou trop rapprochée)
	GlisseRestartOk = "GlisseRestartOk", -- s2c (startCFrame) départ imposé par le serveur ; le client s'y place
	GlisseRestartDenied = "GlisseRestartDenied", -- s2c (raison: string, attente: number) refus motivé (message localisé côté client)
	RequestGoToStart = "RequestGoToStart", -- c2s (trackId) « Aller au départ » : le serveur décide (licence, secteur, état) et place via AntiExploit.reposition
	GoToStartResult = "GoToStartResult", -- s2c (ok: boolean, trackIdOuRaison: string) réponse ; raisons : closed | licence | busy | area | cooldown
	GlisseTrickGrab = "GlisseTrickGrab", -- (grab, maintien s) annonce d'un grab en l'air ; le serveur décide s'il compte
	FreestyleResult = "FreestyleResult", -- s2c ({score, tricks, combos, bestCombo, rewarded}) fin de session freestyle
	PlayEmote = "PlayEmote", -- (slot 1..4) c2s : demande d'emote ; le serveur valide, puis publie les attributs SkiEmote / SkiEmoteSeq du personnage
}

local Definitions = {
	[Names.DataReady] = { kind = "Event", direction = "s2c" },
	[Names.WalletChanged] = { kind = "Event", direction = "s2c" },
	[Names.Notify] = { kind = "Event", direction = "s2c" },
	[Names.DescentResult] = { kind = "Event", direction = "s2c" },
	[Names.MissionsUpdated] = { kind = "Event", direction = "s2c" },
	[Names.ProgressionChanged] = { kind = "Event", direction = "s2c" },
	[Names.ClaimMission] = {
		kind = "Function",
		direction = "c2s",
		rate = { max = 10, per = 10 },
		args = { { type = "string", maxLen = 64 } },
	},
	[Names.MissionReady] = { kind = "Event", direction = "s2c" },
	[Names.MissionsSettled] = { kind = "Event", direction = "s2c" },
	[Names.MissionClaimed] = { kind = "Event", direction = "s2c" },
	[Names.RequestStreak] = { kind = "Function", direction = "c2s", rate = { max = 5, per = 10 }, args = {} },
	[Names.RequestLive] = { kind = "Function", direction = "c2s", rate = { max = 6, per = 30 }, args = {} },
	[Names.ClaimLive] = { kind = "Function", direction = "c2s", rate = { max = 6, per = 30 }, args = { { type = "string", maxLen = 6, enum = { "daily", "weekly", "rank" } } } },
	[Names.LiveReady] = { kind = "Event", direction = "s2c" },
	[Names.RequestAchievements] = { kind = "Function", direction = "c2s", rate = { max = 5, per = 10 }, args = {} },
	[Names.AchievementUnlocked] = { kind = "Event", direction = "s2c" },
	[Names.RequestHints] = { kind = "Function", direction = "c2s", rate = { max = 5, per = 10 }, args = {} },
	[Names.MarkHint] = { kind = "Event", direction = "c2s", rate = { max = 10, per = 10 }, args = { { type = "string", maxLen = 24 } } },
	[Names.ClaimStreak] = { kind = "Function", direction = "c2s", rate = { max = 5, per = 10 }, args = {} },
	[Names.RequestDiscoveries] = { kind = "Function", direction = "c2s", rate = { max = 5, per = 10 }, args = {} },
	[Names.RequestMissions] = {
		kind = "Function",
		direction = "c2s",
		rate = { max = 5, per = 10 },
		args = {},
	},
	[Names.InventoryChanged] = { kind = "Event", direction = "s2c" },
	[Names.SeasonChanged] = { kind = "Event", direction = "s2c" },
	[Names.PurchaseResult] = { kind = "Event", direction = "s2c" },
	-- Remontées : l'embarquement passe par un ProximityPrompt serveur, aucune requête client nécessaire.
	[Names.LiftRide] = { kind = "Event", direction = "s2c" },
	[Names.LiftEnd] = { kind = "Event", direction = "s2c" },
	[Names.LiftCancel] = { kind = "Event", direction = "c2s", rate = { max = 6, per = 10 }, args = {} },
	-- AntiExploit : recalage de position (le client propriétaire de la physique doit l'appliquer à son contrôleur).
	[Names.PositionCorrected] = { kind = "Event", direction = "s2c" },

	[Names.RaceState] = { kind = "Event", direction = "s2c" },
	[Names.RaceResult] = { kind = "Event", direction = "s2c" },
	[Names.BattleState] = { kind = "Event", direction = "s2c" },
	[Names.BattleEvent] = { kind = "Event", direction = "s2c" },
	[Names.EventAnnounce] = { kind = "Event", direction = "s2c" },

	[Names.RaceJoin] = {
		kind = "Event",
		direction = "c2s",
		rate = { max = 3, per = 10 },
		args = {
			{ type = "string", maxLen = 48 },
			{ type = "string", maxLen = 16, enum = { "classic", "slalom", "time_trial", "cross" } },
		},
	},
	[Names.RaceLeave] = { kind = "Event", direction = "c2s", rate = { max = 3, per = 10 }, args = {} },
	[Names.BattleJoin] = {
		kind = "Event",
		direction = "c2s",
		rate = { max = 3, per = 10 },
		args = {
			{ type = "string", maxLen = 16, enum = { "ffa", "teams", "fort_capture", "koth" } },
		},
	},
	[Names.BattleLeave] = { kind = "Event", direction = "c2s", rate = { max = 3, per = 10 }, args = {} },
	[Names.ThrowSnowball] = {
		kind = "Event",
		direction = "c2s",
		rate = { max = 4, per = 1 }, -- au-delà de la cadence de jeu (1 tir / 0,55 s) : la cadence réelle est imposée par BattleCore
		args = {
			{ type = "Vector3", maxMagnitude = 1.5 },
			{ type = "number", min = 0, max = 1 },
		},
	},

	[Names.FreestyleState] = { kind = "Event", direction = "s2c" },
	[Names.FreestyleJoin] = { kind = "Event", direction = "c2s", rate = { max = 3, per = 10 }, args = {} },
	[Names.FreestyleLeave] = { kind = "Event", direction = "c2s", rate = { max = 3, per = 10 }, args = {} },
	[Names.RequestEvents] = { kind = "Function", direction = "c2s", rate = { max = 6, per = 30 }, args = {} },
	[Names.RequestRaceBoard] = {
		kind = "Function",
		direction = "c2s",
		rate = { max = 6, per = 30 },
		args = {
			{ type = "string", maxLen = 48 },
			{ type = "string", maxLen = 16, enum = { "classic", "slalom", "time_trial", "cross" } },
			{ type = "string", maxLen = 8, enum = { "day", "week", "all" } },
		},
	},
	[Names.RequestBattleBoard] = {
		kind = "Function",
		direction = "c2s",
		rate = { max = 6, per = 30 },
		args = {
			{ type = "string", maxLen = 16, enum = { "ffa", "teams", "fort_capture", "koth" } },
			{ type = "string", maxLen = 8, enum = { "day", "week", "all" } },
		},
	},

	[Names.RequestProfile] = {
		kind = "Function",
		direction = "c2s",
		rate = { max = 5, per = 10 },
		args = {},
	},
	[Names.ClientPerfReport] = {
		kind = "Event",
		direction = "c2s",
		rate = { max = 2, per = 30 },
		args = {
			{ type = "number", min = 0, max = 1000 }, -- fps moyen de la période
			{ type = "number", min = 0, max = 1000 }, -- p10 des fps
			{ type = "number", min = 0, max = 60000 }, -- ping (ms)
			{ type = "number", min = 0, max = 65536 }, -- mémoire (Mo)
			{ type = "number", min = 1, max = 4, integer = true }, -- Ski_Quality
			{ type = "number", min = 1, max = 4, integer = true }, -- Ski_DecorCap
			{ type = "boolean" }, -- appareil tactile
		},
	},
	[Names.SetSetting] = {
		kind = "Event",
		direction = "c2s",
		rate = { max = 20, per = 10 },
		-- Clé : vérifiée contre Config.UI.Settings.Spec côté serveur (pas de liste recopiée ici).
		args = {
			{ type = "string", maxLen = 24 },
			{ type = "number", min = 0, max = 4 },
		},
	},
	[Names.SetTutorialState] = {
		kind = "Event",
		direction = "c2s",
		rate = { max = 20, per = 30 },
		args = {
			{ type = "string", maxLen = 8, enum = { "new", "active", "done", "skipped" } },
			{ type = "number", min = 1, max = 12, integer = true },
		},
	},
	-- Glisse
	[Names.GlisseSetDiscipline] = {
		kind = "Event",
		direction = "c2s",
		rate = { max = 4, per = 2 },
		args = {
			{ type = "string", maxLen = 10, enum = { "ski", "snowboard", "none" } },
		},
	},
	[Names.GlisseSetState] = {
		kind = "Event",
		direction = "c2s",
		rate = { max = 12, per = 1 },
		args = {
			{ type = "number", min = 0, max = 2, integer = true },
		},
	},
	[Names.GlisseRestart] = {
		kind = "Event",
		direction = "c2s",
		rate = { max = 2, per = 3 },
		args = {},
	},
	[Names.RequestGoToStart] = {
		kind = "Event",
		direction = "c2s",
		rate = { max = 1, per = 8 },
		args = {
			{ type = "string", maxLen = 40 },
		},
	},
	[Names.GoToStartResult] = { kind = "Event", direction = "s2c" },
	[Names.GlisseRestartOk] = { kind = "Event", direction = "s2c" },
	[Names.GlisseRestartDenied] = { kind = "Event", direction = "s2c" },
	[Names.GlisseTrickGrab] = {
		kind = "Event",
		direction = "c2s",
		rate = { max = 4, per = 2 },
		args = {
			{ type = "string", maxLen = 10, enum = { "mute", "indy", "nose", "tail", "method" } },
			{ type = "number", min = 0, max = 3 },
		},
	},
	[Names.FreestyleResult] = { kind = "Event", direction = "s2c" },
	-- Emotes (Config/Emotes) : cosmétique. Le débit vient de Config/Emotes.Rate (copie vérifiée par tests/emotes.luau).
	[Names.PlayEmote] = {
		kind = "Event",
		direction = "c2s",
		rate = { max = 4, per = 6 },
		args = {
			{ type = "number", min = 1, max = 4, integer = true },
		},
	},

	[Names.SetLanguage] = {
		kind = "Event",
		direction = "c2s",
		rate = { max = 3, per = 10 },
		args = {
			{ type = "string", maxLen = 2, enum = { "fr", "en", "es", "de", "pt", "it" } },
		},
	},

	[Names.ShopBuyItem] = {
		kind = "Function",
		direction = "c2s",
		rate = { max = 6, per = 10 },
		args = { { type = "string", maxLen = 40 } },
	},
	[Names.EquipItem] = {
		kind = "Function",
		direction = "c2s",
		rate = { max = 20, per = 10 },
		args = { { type = "string", maxLen = 40 }, { type = "string", maxLen = 16, optional = true } },
	},
	[Names.UnequipSlot] = {
		kind = "Function",
		direction = "c2s",
		rate = { max = 20, per = 10 },
		args = { { type = "string", maxLen = 16 } },
	},
	[Names.SaveOutfit] = {
		kind = "Function",
		direction = "c2s",
		rate = { max = 6, per = 10 },
		args = { { type = "number", min = 1, max = 12, integer = true } },
	},
	[Names.ApplyOutfit] = {
		kind = "Function",
		direction = "c2s",
		rate = { max = 6, per = 10 },
		args = { { type = "number", min = 1, max = 12, integer = true } },
	},
	[Names.PromptPurchase] = {
		kind = "Event",
		direction = "c2s",
		rate = { max = 4, per = 10 },
		args = { { type = "string", maxLen = 9, enum = { "gamepass", "product" } }, { type = "string", maxLen = 32 } },
	},
	[Names.SeasonClaim] = {
		kind = "Function",
		direction = "c2s",
		rate = { max = 10, per = 10 },
		args = {
			{ type = "string", maxLen = 7, enum = { "free", "premium" } },
			{ type = "number", min = 1, max = 100, integer = true },
		},
	},
	[Names.SeasonClaimPast] = { kind = "Function", direction = "c2s", rate = { max = 10, per = 10 }, args = { { type = "string", maxLen = 24 } } },
	[Names.SeasonPreview] = { kind = "Function", direction = "c2s", rate = { max = 5, per = 10 }, args = {} },
	[Names.SetColor] = {
		kind = "Function",
		direction = "c2s",
		rate = { max = 8, per = 10 },
		args = {
			{ type = "string", maxLen = 8, enum = { "jacket", "helmet", "pants" } },
			{ type = "string", maxLen = 8, enum = { "c1", "c2", "c3", "c4", "c5", "c6", "c7", "c8", "none" } },
		},
	},
	[Names.ColorsState] = { kind = "Function", direction = "c2s", rate = { max = 6, per = 10 }, args = {} },
	[Names.OutfitsState] = { kind = "Function", direction = "c2s", rate = { max = 6, per = 10 }, args = {} },
	[Names.ProductsState] = { kind = "Function", direction = "c2s", rate = { max = 6, per = 10 }, args = {} },
	[Names.PurchaseHistory] = { kind = "Function", direction = "c2s", rate = { max = 3, per = 10 }, args = {} },
}

return {
	Names = Names,
	Definitions = Definitions,
}
