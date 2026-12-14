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
	MissionsUpdated = "MissionsUpdated", -- (vue des missions) progression ou nouvelles missions
	ProgressionChanged = "ProgressionChanged", -- (résumé { level, rank, reputation, levelsGained, ranksReached })
	-- c2s
	ClaimMission = "ClaimMission", -- Function (missionId) -> ok, raison ; le serveur lit la récompense dans la config
	RequestMissions = "RequestMissions", -- Function () -> vue des missions
	RequestProfile = "RequestProfile", -- Function () -> snapshot public
	ClientPerfReport = "ClientPerfReport", -- (fps, pingMs, memoryMb, qualityLevel)
	SetLanguage = "SetLanguage", -- (langCode)
}

local Definitions = {
	[Names.DataReady] = { kind = "Event", direction = "s2c" },
	[Names.WalletChanged] = { kind = "Event", direction = "s2c" },
	[Names.Notify] = { kind = "Event", direction = "s2c" },
	[Names.MissionsUpdated] = { kind = "Event", direction = "s2c" },
	[Names.ProgressionChanged] = { kind = "Event", direction = "s2c" },
	-- Remontées : l'embarquement passe par un ProximityPrompt serveur, aucune requête client nécessaire.
	[Names.LiftRide] = { kind = "Event", direction = "s2c" },
	[Names.LiftEnd] = { kind = "Event", direction = "s2c" },
	-- AntiExploit : recalage de position (le client propriétaire de la physique doit l'appliquer à son contrôleur).
	[Names.PositionCorrected] = { kind = "Event", direction = "s2c" },

	[Names.RequestProfile] = {
		kind = "Function",
		direction = "c2s",
		rate = { max = 5, per = 10 },
		args = {},
	},
	[Names.ClaimMission] = {
		kind = "Function",
		direction = "c2s",
		rate = { max = 10, per = 10 },
		args = { { type = "string", maxLen = 64 } },
	},
	[Names.RequestMissions] = {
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
