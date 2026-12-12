-- Shared/Util : utilitaires purs (copie profonde, contrôles numériques). Sans dépendance Roblox.

local Util = {}

function Util.deepCopy<T>(value: T): T
	if type(value) ~= "table" then
		return value
	end
	local out = {}
	for k, v in value :: any do
		out[Util.deepCopy(k)] = Util.deepCopy(v)
	end
	return out :: any
end

-- Vrai si `n` est un nombre fini (ni NaN ni infini).
function Util.isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- Vrai si `n` est un entier fini >= 0.
function Util.isNonNegativeInteger(n: any): boolean
	return Util.isFinite(n) and n >= 0 and math.floor(n) == n
end

return Util
