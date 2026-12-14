-- Multipliers : applique les multiplicateurs de passes (Boutique.GamePasses.multiplier) aux montants d'une activité.
-- Logique pure (testée sous Lune). Intégration Technique (2026-12-14) : le TYPE D'ACTIVITÉ est toujours transmis,
-- car un passe ne s'applique qu'aux activités de son `appliesTo` (Config/Products) ; sans activité, multiplicateur 1.
-- multiplierFn(currency, activity) -> nombre >= 1 (borné par Economy.MaxMultiplier côté Boutique).

local Multipliers = {}

Multipliers.Currencies = { "coins", "xp" } -- les jetons et la réputation ne sont jamais multipliés par un passe

function Multipliers.apply(amounts, activity: string?, multiplierFn)
	local out = table.clone(amounts)
	if not multiplierFn or type(activity) ~= "string" then
		return out, {}
	end
	local applied = {}
	for _, currency in Multipliers.Currencies do
		local n = out[currency]
		if type(n) == "number" and n > 0 then
			local m = multiplierFn(currency, activity)
			if type(m) == "number" and m == m and m > 1 then
				out[currency] = math.floor(n * m)
				applied[currency] = m
			end
		end
	end
	return out, applied
end

return Multipliers
