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
	LiftRide = "LiftRide", -- ({ liftId, boardT, arrivalT, seat, carrier }) début de trajet en remontée (session Montagne)
	PositionCorrected = "PositionCorrected", -- (cframe: CFrame, reason: "speed"|"upward"|"teleport") recalage AntiExploit : le client réinitialise sa glisse à cette position
	LiftEnd = "LiftEnd", -- (liftId, reason : "arrived" | "desync" | "left" | "closed") fin de trajet
	-- Compétitions (session Compétitions) : états et résultats poussés par le serveur
	RaceState = "RaceState", -- ({ phase = "lobby"|"countdown"|"running"|"event"|"cancelled", raceId, ... }) cycle d'une course
	RaceResult = "RaceResult", -- ({ raceId, rank, time, penalty, status, personalBest, dayBest, weekBest, reward }) résultat final
	BattleState = "BattleState", -- ({ phase = "queued"|"countdown"|"ended", matchId, mode, ... })
	BattleEvent = "BattleEvent", -- (événement de simulation : throw, hit, impact, eliminated, respawn, zone_*, go, ended)
	EventAnnounce = "EventAnnounce", -- ({ type = "announce"|"countdown"|"start"|"end", id, startAt UTC, minutes?, seconds? })
	-- c2s
	RaceJoin = "RaceJoin", -- (trackId, mode) demande de participation à une course
	RaceLeave = "RaceLeave", -- () abandon
	BattleJoin = "BattleJoin", -- (mode) file d'attente de bataille
	BattleLeave = "BattleLeave", -- ()
	ThrowSnowball = "ThrowSnowball", -- (direction unitaire, charge 0..1) intention de tir ; origine, vitesse et dégâts décidés par le serveur
	RequestProfile = "RequestProfile", -- Function () -> snapshot public
	ClientPerfReport = "ClientPerfReport", -- (fps, pingMs, memoryMb, qualityLevel)
	SetLanguage = "SetLanguage", -- (langCode)
}

local Definitions = {
	[Names.DataReady] = { kind = "Event", direction = "s2c" },
	[Names.WalletChanged] = { kind = "Event", direction = "s2c" },
	[Names.Notify] = { kind = "Event", direction = "s2c" },
	-- Remontées : l'embarquement passe par un ProximityPrompt serveur, aucune requête client nécessaire.
	[Names.LiftRide] = { kind = "Event", direction = "s2c" },
	[Names.LiftEnd] = { kind = "Event", direction = "s2c" },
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
			{ type = "number", min = 0, max = 1000 },
			{ type = "number", min = 0, max = 60000 },
			{ type = "number", min = 0, max = 65536 },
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
}

return {
	Names = Names,
	Definitions = Definitions,
}
