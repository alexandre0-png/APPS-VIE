-- ShopRotation : rotation quotidienne de la boutique (logique pure, deterministe par jour).
-- Meme jour = meme selection pour tous les joueurs. Renouvellement toutes les 24 h (jour = floor(temps / 86400)).
local ShopRotation = {}

ShopRotation.PERIOD = 86400

-- Cle de jour (entier) pour un temps Unix.
function ShopRotation.dayKey(now: number): number
	return math.floor((tonumber(now) or 0) / ShopRotation.PERIOD)
end

-- Selection de `count` elements de `items` pour un jour donne (ordre stable, sans doublon).
function ShopRotation.pick(items: { any }, day: number, count: number): { any }
	local n = #items
	local out, used = {}, {}
	if n == 0 then
		return out
	end
	local seed = (math.floor(day) * 2654435761 + 12345) % 2147483647
	local k = math.min(math.max(0, math.floor(count)), n)
	while #out < k do
		seed = (seed * 48271) % 2147483647
		local idx = (seed % n) + 1
		if not used[idx] then
			used[idx] = true
			table.insert(out, items[idx])
		end
	end
	return out
end

return ShopRotation
