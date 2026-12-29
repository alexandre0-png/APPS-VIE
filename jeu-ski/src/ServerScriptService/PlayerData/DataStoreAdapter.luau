-- DataStoreAdapter : enveloppe DataStoreService pour PlayerDataCore (Roblox uniquement).
-- Attend un budget de requêtes disponible avant UpdateAsync (évite la file d'attente et les rejets).
local DataStoreService = game:GetService("DataStoreService")
local ServerScriptService = game:GetService("ServerScriptService")

local Budget = require(ServerScriptService.DataStoreBudget)

local Adapter = {}
Adapter.__index = Adapter

function Adapter.new(storeName: string, scope: string?)
	local store = DataStoreService:GetDataStore(storeName, scope)
	return setmetatable({ store = store }, Adapter)
end

local function waitForBudget(maxWait: number)
	local waited = 0
	while Budget.update() < 1 and waited < maxWait do
		task.wait(0.5)
		waited += 0.5
	end
end

function Adapter:update(key: string, transform, userIds)
	waitForBudget(10)
	local result = self.store:UpdateAsync(key, function(old)
		local new = transform(old)
		if new == nil then
			return nil
		end
		return new, userIds
	end)
	return result
end

-- Vrai si les API DataStore répondent (faux dans Studio sans « Enable Studio Access to API Services »).
function Adapter:probe(): boolean
	local ok = pcall(function()
		self.store:GetAsync("__probe")
	end)
	return ok
end

return Adapter
