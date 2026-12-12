-- MockDataStore : faux DataStore en mémoire, même sémantique que UpdateAsync. Sert aux tests Lune et de repli
-- dans Studio quand l'accès aux API DataStore est désactivé (rien n'est alors persisté).
-- Injection de pannes : failNext(n, message) ; mode concurrence : yieldInUpdate = true -> coroutine.yield()
-- entre la lecture et l'écriture (permet de simuler deux écritures entrelacées).

local Mock = {}
Mock.__index = Mock

local function copy(v)
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[k] = copy(x)
	end
	return out
end

-- shared : table partagée entre plusieurs instances pour simuler plusieurs serveurs sur le même DataStore.
function Mock.new(shared)
	return setmetatable({
		data = shared or {},
		failures = 0,
		failMessage = "502: API Services rejected request",
		calls = 0,
		writes = 0,
		yieldInUpdate = false,
		onUpdate = nil, -- hook(key) appelé avant transform (simulation de réentrance)
	}, Mock)
end

function Mock:failNext(n: number, message: string?)
	self.failures = n
	if message then
		self.failMessage = message
	end
end

function Mock:update(key, transform, _userIds)
	self.calls += 1
	if self.failures > 0 then
		self.failures -= 1
		error(self.failMessage)
	end
	if self.onUpdate then
		self.onUpdate(key)
	end
	local current = copy(self.data[key])
	if self.yieldInUpdate and coroutine.isyieldable() then
		coroutine.yield("in_update", key)
		current = copy(self.data[key]) -- UpdateAsync relit et rejoue transform si la valeur a changé
	end
	local new = transform(current)
	if new == nil then
		return nil
	end
	self.data[key] = copy(new)
	self.writes += 1
	return copy(new)
end

function Mock:peek(key)
	return copy(self.data[key])
end

return Mock
