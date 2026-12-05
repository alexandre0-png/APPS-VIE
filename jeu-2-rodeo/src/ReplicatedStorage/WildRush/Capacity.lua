-- Capacite : effet propre a chaque espece (logique PURE). Trois types :
--   CoinBonus    : +x % de pieces ramassees pendant la course monte sur l'espece (valeur fractionnaire accumulee).
--   ChestChance  : chance x de trouver un coffre en fin de course monte sur l'espece (coffre = GameConfig.Capacity.ChestCoins).
--   TradeBonus   : +x % des revenus du zoo, pour chaque espece deja decouverte (passif).
local Capacity = {}

Capacity.KINDS = {
	CoinBonus = true,
	ChestChance = true,
	TradeBonus = true,
	LateralSpeed = true,
	JumpBonus = true,
	BreakChance = true,
	WaterSafe = true,
	SprintBurst = true,
}

function Capacity.of(animal: any)
	if type(animal) ~= "table" or type(animal.Capacity) ~= "table" then
		return nil
	end
	return animal.Capacity
end

-- Capacite valide : type connu, valeur entre 0 (exclu) et 1 (inclus).
function Capacity.valid(animal: any): boolean
	local c = Capacity.of(animal)
	return c ~= nil and Capacity.KINDS[c.Kind] == true and type(c.Value) == "number" and c.Value > 0 and c.Value <= 1
end

-- Multiplicateur des pieces ramassees (1 si l'espece n'a pas ce type).
function Capacity.coinMultiplier(animal: any): number
	local c = Capacity.of(animal)
	if c and c.Kind == "CoinBonus" then
		return 1 + c.Value
	end
	return 1
end

-- Coffre en fin de course : roll dans [0, 1). Retourne 1 si le coffre est trouve, sinon 0.
function Capacity.chestCount(animal: any, roll: number): number
	local c = Capacity.of(animal)
	if c and c.Kind == "ChestChance" and type(roll) == "number" and roll < c.Value then
		return 1
	end
	return 0
end

-- Multiplicateur des revenus du zoo : somme des bonus TradeBonus des especes decouvertes (sans doublon).
function Capacity.tradeMultiplier(animals: any, discovered: any): number
	local bonus = 0
	local seen = {}
	for _, name in ipairs(type(discovered) == "table" and discovered or {}) do
		if not seen[name] then
			seen[name] = true
			local c = Capacity.of(animals and animals[name])
			if c and c.Kind == "TradeBonus" then
				bonus += c.Value
			end
		end
	end
	return 1 + math.min(bonus, 0.5)
end

return Capacity
