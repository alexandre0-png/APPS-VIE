-- PlayerData/Schema : forme des données joueur, version courante et migrations. Logique pure.
-- Règle : toute modification de forme incrémente VERSION et ajoute migrations[ancienne] = fonction(data) -> data.
-- Les champs absents d'une ancienne sauvegarde sont complétés par reconcile() depuis default().

local Schema = {}

Schema.VERSION = 1

-- `starting` : soldes de départ (Config.Economy.StartingBalances), injectés pour éviter une valeur en dur.
function Schema.default(starting: { [string]: number }?)
	local s = starting or {}
	return {
		wallet = { coins = s.coins or 0, tokens = s.tokens or 0, xp = s.xp or 0, reputation = s.reputation or 0 },
		inventory = {}, -- [itemId] = true (session Économie/Boutique)
		equipped = {}, -- [slot] = itemId
		progression = {}, -- session Économie/Progression
		stats = {}, -- compteurs de jeu (courses, chutes, records…)
		settings = { language = "" }, -- "" = langue du compte Roblox
		economy = {
			daily = { day = 0 }, -- compteurs anti-farm du jour UTC ([stat] = total versé)
			journal = {}, -- dernières transactions persistées
			recentTx = {}, -- identifiants de transaction déjà versés (idempotence)
		},
		receipts = {}, -- [purchaseId] = horodatage (ProcessReceipt idempotent, session Boutique)
		meta = { createdAt = 0, lastJoinAt = 0, sessions = 0 },
	}
end

-- Migrations : migrations[v] transforme des données en version v vers v + 1.
Schema.migrations = {
	-- [0] : données antérieures au versionnement (aucune en production ; exemple de forme) :
	[0] = function(data)
		return data
	end,
}

-- Complète récursivement les champs manquants (sans écraser les existants, sans toucher aux tableaux de contenu).
local function fill(target, template)
	for k, v in template do
		if target[k] == nil then
			if type(v) == "table" then
				target[k] = table.clone(v)
				fill(target[k], v)
			else
				target[k] = v
			end
		elseif type(v) == "table" and type(target[k]) == "table" then
			fill(target[k], v)
		end
	end
end

function Schema.reconcile(data, starting)
	fill(data, Schema.default(starting))
	return data
end

return Schema
