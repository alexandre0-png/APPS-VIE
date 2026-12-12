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
	-- c2s
	RequestProfile = "RequestProfile", -- Function () -> snapshot public
	ClientPerfReport = "ClientPerfReport", -- (fps, pingMs, memoryMb, qualityLevel)
	SetLanguage = "SetLanguage", -- (langCode)
	-- Glisse (session Glisse, cosmétique : aucune valeur de jeu)
	GlisseSetDiscipline = "GlisseSetDiscipline", -- (discipline) équipement et pose visibles des autres
	GlisseSetState = "GlisseSetState", -- (code) 0 glisse, 1 air, 2 chute : pose visible des autres
	GlisseRestart = "GlisseRestart", -- () demande de retour au départ (téléportation autorisée par AntiExploit)
	GlisseRestartOk = "GlisseRestartOk", -- s2c () le serveur a autorisé la téléportation
}

local Definitions = {
	[Names.DataReady] = { kind = "Event", direction = "s2c" },
	[Names.WalletChanged] = { kind = "Event", direction = "s2c" },
	[Names.Notify] = { kind = "Event", direction = "s2c" },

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
	[Names.GlisseRestartOk] = { kind = "Event", direction = "s2c" },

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
