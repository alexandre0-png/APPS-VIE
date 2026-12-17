-- ErrorText : table UNIQUE des textes de refus et de la mise au propre des messages du serveur (logique PURE, Lune).
-- Le serveur envoie parfois une raison brute (« not_enough_coins », « SKIN : skin non possede », « NOUVELLE ZONE : AQUATIC »).
-- Le client convertit TOUT ici avant affichage : aucune raison brute n'est jamais montree au joueur. Le serveur ne change pas.
-- Vocabulaire : « pièces », « caisse d'argent » (course), « récompense de niveau », « Album », « Saison »,
-- « Seconde chance » (pièces) / « Revive » (Robux). Messages courts (<= 60 caracteres).
local Strings = (function()
	if script and script.Parent then
		return require(script.Parent:WaitForChild("Strings"))
	end
	return require("./Strings")
end)()

local ErrorText = {}

ErrorText.MAX_LEN = 60
ErrorText.FALLBACK = "Action impossible pour le moment."

-- code -> phrase. Codes du zoo (ZooActions), des revives (Revive), des skins (Skins / Progress), de l'album (Album),
-- des missions (Missions / MissionCycle), des caisses (LevelCrates), des achats (Purchases) et des recus Robux.
ErrorText.REASONS = {
	-- zoo
	unknown_action = "Action inconnue.",
	bad_time = "Horloge du serveur invalide.",
	locked = "Habitat verrouillé : capture d’abord cette espèce.",
	unknown_species = "Espèce inconnue.",
	max_level = "Niveau maximum atteint.",
	not_enough_coins = "Pièces insuffisantes.",
	not_owned = "Tu ne possèdes pas cet objet.",
	bad_item = "Objet invalide ici.",
	bad_args = "Position invalide.",
	bad_qty = "Quantité invalide.",
	inventory_full = "Inventaire plein pour cet objet.",
	robux_only = "Objet payant : pas encore en vente.",
	not_for_sale = "Cet objet n’est pas en vente.",
	habitat_full = "Cet habitat est plein.",
	bad_index = "Décoration introuvable.",
	out_of_bounds = "Hors de la grille du zoo.",
	occupied = "Cet emplacement est occupé.",
	too_many_items = "Trop d’objets dans le zoo.",
	gate_exists = "Le zoo a déjà une entrée.",
	gate_fixed = "L’entrée reste à sa place.",
	gate_required = "L’entrée ne peut pas être supprimée.",
	pen_exists = "Cet habitat est déjà posé.",
	not_found = "Objet introuvable.",
	no_space = "Plus de place : ouvre une nouvelle île.",
	no_gate = "Le zoo n’a pas d’entrée.",
	locked_island = "Atteins d’abord l’île demandée.",
	bad_price = "Prix du billet invalide (0 à 50).",
	already_clean = "Le zoo est déjà propre.",
	bad_day = "Jour invalide.",
	not_yet = "Ce jour n’est pas encore ouvert.",
	not_free = "Cet objet n’est pas gratuit.",
	free_item = "Cet objet est gratuit : réclame-le.",
	already_claimed = "Déjà réclamé.",
	already_bought = "Déjà acheté.",
	save_unavailable = "Sauvegarde indisponible : réessaie plus tard.",
	save_failed = "Sauvegarde impossible, réessaie.",
	credits_paused = "Un instant… réessaie dans quelques secondes.",
	server_error = "Erreur du serveur, réessaie.",
	left = "Joueur parti.",
	bad_style = "Style inconnu.",
	style_locked = "Style verrouillé : pose d’abord une décoration de ce style.",
	name_invalid = "Nom invalide.",
	name_length = "Le nom doit faire 1 à 20 caractères.",
	name_chars = "Lettres, chiffres, espaces, tiret, apostrophe, point, !",
	name_banned = "Ce nom n’est pas autorisé.",
	name_filtered = "Ce nom est refusé par le filtre de Roblox.",
	name_filter_unavailable = "Filtre indisponible : réessaie dans un instant.",
	name_same = "C’est déjà le nom de ton zoo.",
	name_not_paid = "Le changement de nom n’est pas débloqué.",
	purchase_started = "Termine l’achat : le nom sera appliqué ensuite.",
	busy = "Une action est déjà en cours.",
	no_token = "Aucun jeton d’amélioration pour cette île.",
	token_max_level = "Un jeton monte un habitat jusqu’au niveau 4 seulement.",
	-- recus Robux, mode test
	already_rewarded = "Récompense déjà reçue.",
	bad_receipt = "Achat non reconnu, réessaie.",
	ephemeral = "Mode test : action indisponible.",
	unknown_product = "Article inconnu.",
	zoo_unavailable = "Zoo indisponible pour le moment.",
	-- seconde chance (pieces)
	solde_insuffisant = "Pas assez de pièces pour une seconde chance.",
	limite_course = "Limite de secondes chances atteinte (3 par course).",
	deja_utilisee = "Une seule seconde chance en pièces par course.",
	-- revive Robux (IMPL-REVIVE) : jamais de silence apres un achat
	revive_stocke = "Seconde chance gardée : elle servira à ta prochaine chute.",
	revive_attente = "Sauvegarde indisponible : achat livré plus tard.",
	revive_studio = "Mode test Studio : achat de test, rien n’est sauvegardé.",
	achat_annule = "Achat annulé.",
	error = "Réessaie dans un instant.",
	-- profil, cadence
	profil_absent = "Profil non chargé, réessaie.",
	["profil absent"] = "Profil non chargé, réessaie.",
	["trop rapide"] = "Réessaie dans un instant.",
	-- skins
	["skin inconnu"] = "Ce skin n’existe pas.",
	["espece invalide"] = "Cet animal n’existe pas.",
	["espece inconnue"] = "Cet animal n’existe pas.",
	["skin non possede"] = "Tu ne possèdes pas ce skin.",
	["non equipable"] = "Ce skin ne s’équipe pas ici.",
	["autre espece"] = "Ce skin va sur une autre espèce.",
	["trop d'especes equipees"] = "Trop d’espèces équipées.",
	-- album
	["espece non decouverte"] = "Espèce pas encore découverte.",
	["photo introuvable"] = "Photo introuvable.",
	["action inconnue"] = "Action inconnue.",
	["pas de course en cours"] = "Disponible seulement en course.",
	-- missions
	inconnue = "Mission inconnue.",
	deja_reclamee = "Récompense déjà réclamée.",
	incomplete = "Cette mission n’est pas encore terminée.",
	-- caisses de niveau
	aucune_caisse = "Plus aucune caisse de ce type.",
	caisse_inconnue = "Caisse inconnue.",
	-- achats
	deja_achete = "Déjà acheté.",
	fenetre_expiree = "Offre expirée.",
	premiere_connexion_inconnue = "Offre indisponible.",
}

-- Prefixes de refus envoyes par le serveur : « <prefixe> : <raison brute> » -> phrase seule (la raison dit tout).
local REFUSAL_PREFIXES = {
	"SKIN",
	"ALBUM",
	"Seconde chance impossible",
	"Revive",
	"Amélioration impossible",
	"Mission non réclamable",
	"Refusé",
}

-- Bavardage de course : jamais affiche (le HUD de course ne garde que distance et pieces).
local RUN_CHATTER = {
	["CHARGE !"] = true,
	["MIAM !"] = true,
	["Obstacle détruit !"] = true,
}

-- Messages longs ou techniques : remplacement exact.
local REWRITE = {
	["Récompenses en pause (synchronisation de ta session), réessaie dans un instant."] = ErrorText.REASONS.credits_paused,
	["Récompense du boss en attente (synchronisation de ta session) : elle sera versée dans un instant."] = "Récompense du boss en route : elle arrive bientôt.",
	["Sauvegarde du zoo impossible, réessaie dans un instant."] = ErrorText.REASONS.save_failed,
	["Sauvegarde indisponible : cette partie ne sera pas enregistrée."] = false, -- la pastille du bateau le dit deja
	["BONUS DE DÉPART : TU PEUX PAYER TA PREMIÈRE AMÉLIORATION"] = "Bonus de départ : des pièces pour ta 1re amélioration !",
}

local function trim(s: string): string
	return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- Texte d'une raison (code brut) ; fallback si inconnue (jamais le code lui-meme).
function ErrorText.text(code: any, fallback: string?): string
	if type(code) == "string" then
		local phrase = ErrorText.REASONS[code] or ErrorText.REASONS[trim(code)]
		if phrase then
			return phrase
		end
	end
	return fallback or ErrorText.FALLBACK
end

-- Raccourcit un texte trop long au dernier mot entier (avec « … »), en caracteres UTF-8.
function ErrorText.shorten(text: string, maxLen: number?): string
	local limit = maxLen or ErrorText.MAX_LEN
	local len = utf8.len(text) or #text
	if len <= limit then
		return text
	end
	local cut = utf8.offset(text, limit) or (limit + 1)
	local head = text:sub(1, cut - 1)
	local lastSpace = head:match("^.*()%s")
	if lastSpace and lastSpace > #head * 0.5 then
		head = head:sub(1, lastSpace - 1)
	end
	return trim(head) .. "…"
end

-- Nom francais d'une zone du bateau a partir de son identifiant (insensible a la casse) ; zones = Hub.Zones.
local function zoneName(id: string, zones: any): string?
	local wanted = string.lower(id)
	for _, zone in ipairs(type(zones) == "table" and zones or {}) do
		if type(zone) == "table" and type(zone.Id) == "string" and string.lower(zone.Id) == wanted then
			return zone.Name
		end
	end
	return nil
end

-- Une chaine contient-elle encore un code brut (mot avec « _ ») ?
function ErrorText.hasRawCode(text: string): boolean
	return text:find("[%a%d]_[%a%d]") ~= nil
end

-- Message du serveur (action « Message ») -> texte a afficher, ou nil pour ne rien afficher.
-- ctx = { InRun = bool (course en cours), Zones = Hub.Zones }.
local function serverMessageRaw(raw: any, ctx: any): string?
	if type(raw) ~= "string" then
		return nil
	end
	ctx = type(ctx) == "table" and ctx or {}
	local text = trim(raw)
	if text == "" or RUN_CHATTER[text] then
		return nil
	end
	local rewritten = REWRITE[text]
	if rewritten == false then
		return nil
	elseif rewritten then
		return rewritten
	end
	-- « NOUVELLE ZONE : AQUATIC — LE BATEAU ÉVOLUE ! » -> « NOUVELLE ZONE : ZONE AQUATIQUE »
	local zoneId = text:match("^NOUVELLE ZONE : ([%w_]+)")
	if zoneId then
		local name = zoneName(zoneId, ctx.Zones)
		return "NOUVELLE ÎLE : " .. Strings.upper(name or "OUVERTE")
	end
	-- « Zone impossible : objectifs de l'île non terminés : Jungle » -> phrase courte
	local zoneWhy = text:match("^Zone impossible : (.+)$")
	if zoneWhy then
		local island = zoneWhy:match("^objectifs de l'île non terminés : (.+)$")
		if island then
			return "Termine d’abord l’île " .. island .. "."
		end
		return ErrorText.shorten("Île fermée : " .. zoneWhy)
	end
	for _, prefix in ipairs(REFUSAL_PREFIXES) do
		local reason = text:match("^" .. prefix:gsub("%p", "%%%0") .. "%s*:%s*(.+)$")
		if reason then
			return ErrorText.text(reason)
		end
	end
	-- « NIVEAU 2 VALIDÉ (Savane) : +250 pièces + caisse Améliorée (à ouvrir sur la carte) » -> version courte
	local level, coins, rest = text:match("^NIVEAU (%d+) VALIDÉ %b() : %+(%d+) pièces(.*)$")
	if level then
		return string.format("NIVEAU %s VALIDÉ : +%s pièces%s", level, coins, rest ~= "" and " + caisse" or "")
	end
	-- missions de course pendant la course : le resume de fin les compte deja
	if ctx.InRun and text:find("^MISSION") then
		return nil
	end
	text = text:gsub(" x(%d)", " ×%1")
	if ErrorText.hasRawCode(text) then
		local fixed = text:gsub("[%a%d_]+", function(word)
			if word:find("_") then
				return ErrorText.REASONS[word] or nil
			end
			return nil
		end)
		if ErrorText.hasRawCode(fixed) then
			return ErrorText.FALLBACK
		end
		text = fixed
	end
	return ErrorText.shorten(text)
end

-- Les messages du serveur sont compares sous leur forme brute (apostrophe droite, espaces normales : le serveur et les
-- tables de raisons n'ont pas tous la typographie finale) ; le texte affiche passe ensuite par Strings.typo.
function ErrorText.serverMessage(raw: any, ctx: any): string?
	if type(raw) ~= "string" then
		return nil
	end
	local plain = raw:gsub("’", "'"):gsub(Strings.NBSP, " ")
	local out = serverMessageRaw(plain, ctx)
	return out and Strings.typo(out) or nil
end

return ErrorText
