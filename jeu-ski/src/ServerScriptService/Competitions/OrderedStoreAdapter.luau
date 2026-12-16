-- OrderedStoreAdapter (Roblox) : adaptateur OrderedDataStore pour GlobalBoards. NON testé en Studio.
-- Studio sans accès API : repli sur une mémoire locale (rien n'est sauvegardé).
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local Adapter = {}

function Adapter.new()
	local memory = {} -- repli : [board][key] = valeur
	local useMemory = false
	local stores = {}
	local function store(board: string)
		local s = stores[board]
		if not s then
			s = DataStoreService:GetOrderedDataStore("SkiBoards_" .. board)
			stores[board] = s
		end
		return s
	end
	if RunService:IsStudio() then
		local ok = pcall(function()
			DataStoreService:GetOrderedDataStore("SkiBoards_probe"):GetSortedAsync(true, 1)
		end)
		useMemory = not ok
		if useMemory then
			warn("[GlobalBoards] DataStore indisponible en Studio : classements globaux en mémoire locale")
		end
	end
	return {
		update = function(board, key, fn)
			if useMemory then
				memory[board] = memory[board] or {}
				local new = fn(memory[board][key])
				if new ~= nil then
					memory[board][key] = new
				end
				return true
			end
			local ok = pcall(function()
				store(board):UpdateAsync(key, function(old)
					return fn(old) -- nil : aucune écriture
				end)
			end)
			return ok
		end,
		top = function(board, ascending, count)
			if useMemory then
				local rows = {}
				for k, v in memory[board] or {} do
					table.insert(rows, { key = k, value = v })
				end
				table.sort(rows, function(a, b)
					if ascending then
						return a.value < b.value
					end
					return a.value > b.value
				end)
				while #rows > count do
					table.remove(rows)
				end
				return rows
			end
			local ok, pages = pcall(function()
				return store(board):GetSortedAsync(ascending, count)
			end)
			if not ok then
				return nil
			end
			local rows = {}
			for _, e in pages:GetCurrentPage() do
				table.insert(rows, { key = e.key, value = e.value })
			end
			return rows
		end,
	}
end

return Adapter
