-- ModuleScript : ReplicatedStorage/Shared/LegacyCurrency
-- Retours 6 (2026-12-17) : conversion UNIQUE en pièces des monnaies retirées (parchemins `scrolls`, plumes du calendrier `plumes`, jetons de combat
-- `fightTokens`), qui n'avaient aucun usage. Module PUR (aucun service Roblox), appelé par Data.merge au chargement d'un profil et testé sur d'anciens
-- profils (tests/monnaies_mortes.luau). Taux fixes : Config.DEAD_CURRENCY.migrate (pièces par unité).
-- Idempotence : la conversion lit les soldes restants du profil SAUVEGARDÉ et le profil reconstruit (Data.default) ne contient plus ces champs : la
-- sauvegarde suivante les efface dans le MÊME document que les pièces créditées. Relire le profil converti ne crédite donc plus rien. Si la sauvegarde
-- échoue, le profil stocké garde ses soldes ET ses anciennes pièces : la conversion se refait une seule fois au prochain chargement (jamais de double crédit).
-- Un serveur encore sur l'ancienne version qui créditerait de nouvelles unités avant son arrêt : elles sont converties au chargement suivant (rien de perdu).
-- Marqueurs du profil : lcv = version de la conversion appliquée (Config.DEAD_CURRENCY.ver), lcN = pièces converties pas encore annoncées au joueur.
local LegacyCurrency = {}

LegacyCurrency.KEYS = { "scrolls", "plumes", "fightTokens" }

local function int(v, lo, hi)
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return 0
	end
	v = math.floor(v)
	if v < lo then
		return lo
	elseif v > hi then
		return hi
	end
	return v
end
LegacyCurrency.int = int

-- Pièces dues pour les soldes d'un profil sauvegardé : total, détail { scrolls = n, plumes = n, fightTokens = n } (soldes bornés par Config.DEAD_CURRENCY.caps).
function LegacyCurrency.value(Config, saved)
	local DC = Config.DEAD_CURRENCY
	local detail, total = {}, 0
	for _, k in ipairs(LegacyCurrency.KEYS) do
		local n = type(saved) == "table" and int(saved[k], 0, DC.caps[k] or 0) or 0
		detail[k] = n
		total = total + n * (DC.migrate[k] or 0)
	end
	return total, detail
end

-- Applique la conversion au profil reconstruit `d` (Data.merge) d'après le profil sauvegardé `saved`. Retourne les pièces créditées (0 si rien à convertir).
-- d.coins reçoit le total (borné par Config.REWARD_RULE.cap) ; d.lcv = version ; d.lcN = pièces à annoncer (cumul borné, remis à 0 par le serveur après l'annonce).
function LegacyCurrency.migrate(Config, saved, d)
	local DC = Config.DEAD_CURRENCY
	local cap = Config.REWARD_RULE and Config.REWARD_RULE.cap or 1e15
	local total = LegacyCurrency.value(Config, saved)
	local pending = type(saved) == "table" and int(saved.lcN, 0, cap) or 0
	if total > 0 then
		d.coins = math.min(cap, (type(d.coins) == "number" and d.coins or 0) + total)
	end
	d.lcv = DC.ver
	d.lcN = math.min(cap, pending + total)
	return total
end

-- Texte de l'annonce au joueur (fmt = format des nombres, Config.fmt).
function LegacyCurrency.notice(n, fmt)
	local f = type(fmt) == "function" and fmt or tostring
	return "🪙 Parchemins, plumes du calendrier et jetons de combat sont retirés du jeu : tes anciens soldes sont convertis en " .. f(n) .. " pièces."
end

return LegacyCurrency
