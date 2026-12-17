-- ModelCache : cache de modeles borne (LRU) pour le serveur (audit D5). Logique pure : seuls les modeles evinces sont
-- detruits (model:Destroy()). Un modele « garde » (en scene, monture courante) n'est jamais evince : le cache peut alors
-- depasser sa borne le temps que ces modeles redeviennent libres.
local ModelCache = {}
ModelCache.__index = ModelCache

function ModelCache.new(max)
	return setmetatable({ Max = max, Items = {}, Tick = 0, Count = 0 }, ModelCache)
end

local function touch(self, item)
	self.Tick += 1
	item.Tick = self.Tick
end

function ModelCache:get(key)
	local item = self.Items[key]
	if item then
		touch(self, item)
		return item.Model
	end
	return nil
end

function ModelCache:put(key, model)
	local item = self.Items[key]
	if item then
		if item.Model ~= model then
			pcall(item.Model.Destroy, item.Model)
		end
		item.Model = model
	else
		item = { Model = model }
		self.Items[key] = item
		self.Count += 1
	end
	touch(self, item)
end

function ModelCache:count()
	return self.Count
end

-- Iterateur sur les modeles (ordre quelconque).
function ModelCache:each()
	local key = nil
	return function()
		local item
		key, item = next(self.Items, key)
		return item and item.Model
	end
end

local function kept(keep, model)
	if type(keep) == "function" then
		return keep(model) == true
	end
	return keep ~= nil and keep[model] == true
end

local function remove(self, key)
	local item = self.Items[key]
	self.Items[key] = nil
	self.Count -= 1
	pcall(item.Model.Destroy, item.Model)
end

-- Evince les moins recemment utilises jusqu'a la borne ; keep = ensemble { [modele] = true } ou fonction(modele) -> bool.
function ModelCache:trim(keep)
	while self.Count > self.Max do
		local oldestKey, oldestTick = nil, math.huge
		for key, item in pairs(self.Items) do
			if item.Tick < oldestTick and not kept(keep, item.Model) then
				oldestKey, oldestTick = key, item.Tick
			end
		end
		if oldestKey == nil then
			return -- tout est garde
		end
		remove(self, oldestKey)
	end
end

-- Detruit tout sauf les modeles gardes (fin de course).
function ModelCache:purge(keep)
	local keys = {}
	for key, item in pairs(self.Items) do
		if not kept(keep, item.Model) then
			table.insert(keys, key)
		end
	end
	for _, key in ipairs(keys) do
		remove(self, key)
	end
end

function ModelCache:clear()
	self:purge(nil)
end

return ModelCache
