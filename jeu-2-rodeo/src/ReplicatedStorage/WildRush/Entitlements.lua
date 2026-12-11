-- Entitlements : avantages des Game Passes possedes (logique pure). Possession verifiee cote serveur
-- (MarketplaceService:UserOwnsGamePassAsync) puis transformee ici en multiplicateurs. Valeurs = DEFAUT (spec).
local Entitlements = {}

-- Effet de chaque Game Pass (cle = ShopCatalog.Key).
Entitlements.EFFECTS = {
	VIP = { CoinsMult = 1.05 }, -- bonus modere de pieces : +5 % (DEFAUT)
	DoubleXP = { XPMult = 2 }, -- x2 points de saison en exploration
	DoubleZoo = { ZooMult = 2 }, -- x2 revenus eligibles du zoo (branchement zoo a faire cote session zoo)
	MountSlot = { ExtraMounts = 1 }, -- +1 emplacement de monture
	DailyBonus = { DailyMult = 1.10 }, -- +10 % recompenses quotidiennes (DEFAUT)
	SeasonPremium = { Season = true }, -- pass saisonnier premium
}

-- ownedKeys : ensemble { [key] = true } des Game Passes possedes. Renvoie les multiplicateurs combines.
function Entitlements.fromOwned(ownedKeys): { [string]: any }
	local out = { CoinsMult = 1, XPMult = 1, ZooMult = 1, ExtraMounts = 0, DailyMult = 1, Season = false }
	for key, effect in pairs(Entitlements.EFFECTS) do
		if ownedKeys and ownedKeys[key] then
			if effect.CoinsMult then
				out.CoinsMult *= effect.CoinsMult
			end
			if effect.XPMult then
				out.XPMult *= effect.XPMult
			end
			if effect.ZooMult then
				out.ZooMult *= effect.ZooMult
			end
			if effect.ExtraMounts then
				out.ExtraMounts += effect.ExtraMounts
			end
			if effect.DailyMult then
				out.DailyMult *= effect.DailyMult
			end
			if effect.Season then
				out.Season = true
			end
		end
	end
	return out
end

return Entitlements
