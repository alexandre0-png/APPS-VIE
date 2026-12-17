-- ErrorCodes : codes d'erreur de la Boutique -> clé de Locale affichable (6 langues). Logique pure.
-- Le client reçoit TOUJOURS une clé de Locale existante ("shop.err.*" ou "season.err.*") : un code interne d'un autre service
-- (Economy, PlayerData) n'est jamais exposé tel quel, il devient "unavailable".

local ErrorCodes = {}

-- Codes affichés tels quels (clé = "shop.err.<code>").
ErrorCodes.Shop = {
	unknown_item = true,
	not_for_sale = true,
	already_owned = true,
	insufficient_funds = true,
	busy = true,
	not_loaded = true,
	not_owned = true,
	bad_slot = true,
	outfit_slot = true,
	not_on_sale = true,
	already_have = true,
	over_max_balance = true,
	season_ending = true,
	no_pass = true,
	bad_color = true,
	unavailable = true,
}

-- Codes de la saison (clé = "season.err.<code>").
ErrorCodes.Season = {
	bad_tier = true,
	bad_key = true,
	locked = true,
	premium = true,
	claimed = true,
}

-- Retour : code de boutique connu ("shop.err." .. code existe toujours), sinon "unavailable".
function ErrorCodes.code(err: any): string
	if type(err) == "string" and ErrorCodes.Shop[err] then
		return err
	end
	return "unavailable"
end

-- Retour : clé de Locale. `scope` = "shop" (défaut) ou "season".
function ErrorCodes.key(err: any, scope: string?): string
	if type(err) == "string" then
		if scope == "season" and ErrorCodes.Season[err] then
			return "season.err." .. err
		end
		if ErrorCodes.Shop[err] then
			return "shop.err." .. err
		end
	end
	return "shop.err.unavailable"
end

return ErrorCodes
