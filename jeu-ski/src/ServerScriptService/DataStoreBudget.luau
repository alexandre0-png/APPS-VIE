-- DataStoreBudget : budget de requêtes DataStore restant sur ce serveur, avec les types de 2026 de Enum.DataStoreRequestType
-- (StandardRead / StandardWrite / OrderedWrite) ; les anciens noms (UpdateAsync, SetIncrementSortedAsync…) sont déconseillés et
-- ne servent plus que de repli quand un nouveau nom n'existe pas. Documentation : cloud-services/data-stores/error-codes-and-limits.
--   update()       : UpdateAsync consomme une LECTURE et une ÉCRITURE : le plus petit des deux budgets ;
--   orderedWrite() : écriture d'un magasin ordonné (30 + 5 × joueurs par minute ; la lecture associée est bien plus large) ;
--   takeList()     : GetSortedAsync. OrderedList n'est PAS interrogé (il peut répondre 0 alors que la lecture passe, ce qui
--                    couperait les classements) : quota local, égal à la limite documentée (5 + 2 × joueurs par minute).
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local Budget = {}

Budget.List = { Base = 5, PerPlayer = 2, Burst = 15 } -- lectures triées par minute ; Burst : réserve au démarrage du serveur

local listTokens = Budget.List.Burst
local listAt = os.clock()

local function requestType(name: string): any?
	local ok, item = pcall(function()
		return (Enum.DataStoreRequestType :: any)[name]
	end)
	return if ok then item else nil
end

-- Budget d'un type ; repli sur l'ancien nom. Illisible : 1 (on laisse partir la requête, Roblox la met en file au besoin).
local function left(name: string, legacy: string): number
	local item = requestType(name) or requestType(legacy)
	if item == nil then
		return 1
	end
	local ok, n = pcall(function()
		return DataStoreService:GetRequestBudgetForRequestType(item)
	end)
	return if ok and type(n) == "number" then n else 1
end

function Budget.update(): number
	return math.min(left("StandardRead", "UpdateAsync"), left("StandardWrite", "UpdateAsync"))
end

function Budget.orderedWrite(): number
	return left("OrderedWrite", "SetIncrementSortedAsync")
end

-- Réserve une lecture triée. Faux : quota de la minute épuisé, l'appelant garde son cache et réessaie plus tard.
function Budget.takeList(): boolean
	local now = os.clock()
	local rate = Budget.List.Base + Budget.List.PerPlayer * #Players:GetPlayers()
	if listTokens < rate then
		listTokens = math.min(rate, listTokens + rate / 60 * (now - listAt))
	end
	listAt = now
	if listTokens < 1 then
		return false
	end
	listTokens -= 1
	return true
end

return Budget
