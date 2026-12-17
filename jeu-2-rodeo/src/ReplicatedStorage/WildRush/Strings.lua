-- Strings : regles d'ecriture des textes du jeu (volet « ecritures », 2026-12-16, doc Jeu-2-Rodeo-IMPL-ECRITURES.md).
-- Module PUR (aucune API Roblox, testable sous Lune) :
--   * Strings.typo(text) : typographie francaise appliquee a un texte affiche (idempotente) ;
--   * Strings.plural(n, un, plusieurs) : accord simple ;
--   * Strings.Button : libelles de boutons repetes (un seul endroit) ;
--   * Strings.GLOSSARY : un terme par concept (verifie par tests/ecritures.luau sur toutes les chaines du joueur).
-- Les sources des textes affiches sont DEJA ecrites selon ces regles (le test verifie typo(s) == s) ; typo sert aussi a
-- normaliser les messages composes a la volee (messages du serveur : ErrorText.serverMessage).
local Strings = {}

-- Espace insecable U+00A0 : rendue par toutes les polices Roblox (la fine insecable U+202F n'existe pas dans la
-- Fredoka One et s'afficherait en carre).
Strings.NBSP = "\u{00A0}"
local NBSP = Strings.NBSP

-- Typographie francaise :
--   espace normale -> insecable avant ; : ! ? » et apres « ; entre un nombre et son unite (m, s, h, min, %) ;
--   apostrophe typographique ’ entre deux lettres ; « ... » -> « … » ; espaces doubles interieurs -> une espace.
-- Les espaces en tete et en fin sont gardees (fragments concatenes : « +12 » .. " pièces").
local LETTER = "[%a\128-\255]"
function Strings.typo(text: any): string
	local s = tostring(text or "")
	s = s:gsub("%.%.%.", "…")
	-- espaces doubles a l'interieur (pas en tete ni en fin)
	s = s:gsub("(%S)  +(%S)", "%1 %2")
	s = s:gsub("(%S)  +(%S)", "%1 %2")
	-- apostrophe droite entre deux lettres (ou avant un %s de format : « d'%s »)
	s = s:gsub("(" .. LETTER .. ")'(" .. LETTER .. ")", "%1’%2")
	s = s:gsub("(" .. LETTER .. ")'(%%)", "%1’%2")
	-- ponctuation haute : espace normale -> insecable ; colle -> insecable ajoutee
	s = s:gsub(" ([;:!?])", NBSP .. "%1")
	s = s:gsub(" »", NBSP .. "»") -- pas dans une classe [...] : « » » fait deux octets UTF-8
	s = s:gsub("« ", "«" .. NBSP)
	-- nombre + unite (« 447 m », « 50 % », « 3 s ») ; formats « %d m », « %s %% »
	s = s:gsub("(%d) (%%)", "%1" .. NBSP .. "%2")
	s = s:gsub("(%%%d*[ds]) (%%%%)", "%1" .. NBSP .. "%2")
	s = s:gsub("(%d) ([mshp][%a]*)", function(n, unit)
		if unit == "m" or unit == "s" or unit == "h" or unit == "min" or unit == "pts" then
			return n .. NBSP .. unit
		end
		return nil
	end)
	s = s:gsub("(%%%d*[ds]) ([mshp][%a]*)", function(n, unit)
		if unit == "m" or unit == "s" or unit == "h" or unit == "min" or unit == "pts" then
			return n .. NBSP .. unit
		end
		return nil
	end)
	return s
end

-- MAJUSCULES francaises : string.upper de Luau ne touche pas aux lettres accentuees (UTF-8).
local UPPER = {
	["é"] = "É",
	["è"] = "È",
	["ê"] = "Ê",
	["ë"] = "Ë",
	["à"] = "À",
	["â"] = "Â",
	["ô"] = "Ô",
	["î"] = "Î",
	["ï"] = "Ï",
	["û"] = "Û",
	["ù"] = "Ù",
	["ü"] = "Ü",
	["ç"] = "Ç",
	["œ"] = "Œ",
}
function Strings.upper(text: any): string
	return (
		string.upper(tostring(text or "")):gsub("[\195-\197][\128-\191]", function(ch)
			return UPPER[ch] or ch
		end)
	)
end

-- Nombre entier en groupes de trois chiffres separes par l'espace insecable (« 12 500 ») : format unique du jeu.
function Strings.number(n: any): string
	local v = math.floor(tonumber(n) or 0)
	local neg = v < 0
	local digits = tostring(math.abs(v))
	-- separateur ASCII provisoire (\1) : inverser une chaine UTF-8 casserait les octets de l'espace insecable
	local out = digits:reverse():gsub("(%d%d%d)", "%1\1"):reverse():gsub("^\1", "")
	return (neg and "-" or "") .. (out:gsub("\1", NBSP))
end

-- Accord simple : 1 -> un, sinon plusieurs (0 compte au pluriel ? non : en francais 0 et 1 sont au singulier).
function Strings.plural(n: number, one: string, many: string): string
	return (math.abs(tonumber(n) or 0) < 2) and one or many
end

-- Libelles de boutons repetes (verbes d'action, MAJUSCULES reservees aux boutons et titres courts).
Strings.Button = {
	Play = "JOUER",
	Replay = "REJOUER",
	Back = "RETOUR",
	Claim = "RÉCLAMER",
	Collect = "RÉCUPÉRER",
	Upgrade = "AMÉLIORER",
	Equip = "ÉQUIPER",
	Decorate = "DÉCORER",
	Retry = "Réessayer",
	Later = "Plus tard",
	Soon = "BIENTÔT",
	InProgress = "EN COURS",
	Locked = "VERROUILLÉ",
	Owned = "POSSÉDÉ",
	Ready = "PRÊT",
	MyZoo = "MON ZOO",
	BackToZoo = "RETOUR AU ZOO",
}

-- GLOSSAIRE : un terme par concept. `Banned` = formes refusees dans les textes du joueur (motifs Lua sur le texte en
-- minuscules, bornes de mot), `Use` = terme retenu. Exceptions documentees : noms propres d'iles et d'animaux.
Strings.GLOSSARY = {
	{ Concept = "lieu de vie d'une espece au zoo", Use = "habitat", Banned = { "enclos" } },
	{
		Concept = "une partie jouee (de la plaine a la chute)",
		Use = "course",
		Banned = { "partie", "exploration", "run" },
	},
	{ Concept = "monnaie du jeu", Use = "pièces", Banned = { "pièces d’or", "argent", "coins", "or" } },
	{
		Concept = "obtenir un animal pour le zoo",
		Use = "capturer",
		Banned = { "dompter", "dompté", "domptés", "apprivoiser" },
	},
	{
		Concept = "meme animal, autre couleur",
		Use = "variante",
		Banned = { "pelage", "pelages", "variété", "variétés" },
	},
	{ Concept = "reprise apres une chute", Use = "seconde chance", Banned = { "revive", "revivre", "réapparition" } },
	{ Concept = "biome de progression", Use = "île", Banned = { "monde", "zone" } },
	{ Concept = "etape d'une ile", Use = "niveau", Banned = { "niveau d’exploration", "palier", "lv" } },
	{ Concept = "taches avec recompense", Use = "mission", Banned = { "quête", "quêtes", "défi", "défis" } },
	{
		Concept = "collection des especes et variantes",
		Use = "album",
		Banned = { "dex", "encyclopédie", "collection" },
	},
	{ Concept = "points de progression saisonniers", Use = "points de saison", Banned = { "xp" } },
}

-- CONSEILS DE L'ECRAN DE CHARGEMENT (LoadingPlan.tipsFor, rotation toutes les 3,5 s, aleatoire sans repetition) :
-- tutoiement, <= 70 caracteres, vocabulaire du glossaire. Une entree en table varie selon le support (Pc / Touch / Pad) et
-- ne cite que les commandes reellement gerees (DeviceProfile.TEXT, Controls) : sur tactile, on SAUTE en glissant vers
-- le haut et on PLONGE en touchant l'ecran en l'air.
Strings.LoadingTips = {
	{
		Pc = "Appuie sur Espace pour sauter d’un animal à l’autre.",
		Touch = "Glisse vers le haut pour sauter d’un animal à l’autre.",
		Pad = "Appuie sur A pour sauter d’un animal à l’autre.",
	},
	"Saute pour attraper un nouvel animal en pleine course.",
	"Reste en selle jusqu’au bout pour capturer ta monture.",
	"Une variante compte comme une espèce dans ton album.",
	{
		Pc = "Clique sur un habitat du bateau pour l’améliorer.",
		Touch = "Touche un habitat du bateau pour l’améliorer.",
		Pad = "Choisis un habitat et appuie sur A pour l’améliorer.",
	},
	{
		Pc = "En l’air, appuie sur Espace pour plonger sur la cible.",
		Touch = "En l’air, touche l’écran pour plonger sur la cible.",
		Pad = "En l’air, appuie sur X pour plonger sur la cible.",
	},
	"Si tu rates ton atterrissage, la course s’arrête !",
	"Évite les rochers, les arbres et les murs de falaise.",
	"Ne fonce pas dans un animal : saute dessus !",
	"Plus tu vas loin, plus tu gagnes de pièces.",
	"Chaque île cache de nouvelles espèces à capturer.",
	"Réclame tes missions du jour pour gagner des pièces.",
	"Ramasse les caisses de pièces pendant la course.",
	"Améliore tes habitats : ton zoo rapporte plus de pièces.",
	"Remplis les objectifs d’une île pour affronter son boss.",
	{
		Pc = "A / D ou les flèches : esquive rochers et animaux.",
		Touch = "Glisse à gauche ou à droite pour esquiver.",
		Pad = "Stick ou croix : esquive rochers et animaux.",
	},
}

return Strings
