-- Capacite : effet propre a chaque espece (logique PURE). Les types viennent du catalogue (Catalog.lua).
-- Une seule capacite par espece. Lecture par Rules.capacityValue (valeur) et par le serveur (duree, pieces).
local Capacity = {}

Capacity.KINDS = {
	CoinBonus = true, -- +x % de pieces ramassees pendant l'exploration
	LateralSpeed = true, -- +x % de vitesse laterale
	HighJump = true, -- saut multiplie par x
	BreakWood = true, -- casse un obstacle en bois sur x
	BreakObstacle = true, -- casse un obstacle sur x
	ChargeBreak = true, -- charge : casse un obstacle sur x
	WaterCrossing = true, -- traverse les rivieres sans chute (pas d'effet tant qu'il n'y a pas d'eau)
	LeapSprint = true, -- bond et sprint : +x % pendant CapacityDuration s
	StartBoost = true, -- acceleration au depart : +x % pendant CapacityDuration s (Lion, pas encore en jeu)
}

-- Kinds qui cassent les obstacles (chance = valeur).
Capacity.BREAK_KINDS = { BreakWood = true, BreakObstacle = true, ChargeBreak = true }

function Capacity.of(animal: any)
	if type(animal) ~= "table" or type(animal.Capacity) ~= "table" then
		return nil
	end
	return animal.Capacity
end

-- Capacite valide : type connu, valeur strictement positive et au plus 2.
function Capacity.valid(animal: any): boolean
	local c = Capacity.of(animal)
	return c ~= nil and Capacity.KINDS[c.Kind] == true and type(c.Value) == "number" and c.Value > 0 and c.Value <= 2
end

-- Multiplicateur des pieces ramassees (1 si l'espece n'a pas ce type).
function Capacity.coinMultiplier(animal: any): number
	local c = Capacity.of(animal)
	if c and c.Kind == "CoinBonus" then
		return 1 + c.Value
	end
	return 1
end

return Capacity
