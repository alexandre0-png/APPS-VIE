-- PerfStats : fenêtre glissante d'échantillons et percentiles. Logique pure.

local PerfStats = {}
PerfStats.__index = PerfStats

function PerfStats.new(capacity: number)
	return setmetatable({ capacity = capacity, values = {}, head = 0, count = 0 }, PerfStats)
end

function PerfStats:push(v: number)
	self.head = self.head % self.capacity + 1
	self.values[self.head] = v
	self.count = math.min(self.count + 1, self.capacity)
end

-- p dans [0, 100] ; nil si vide. Méthode du rang le plus proche.
function PerfStats:percentile(p: number): number?
	if self.count == 0 then
		return nil
	end
	local sorted = table.create(self.count)
	for i = 1, self.count do
		sorted[i] = self.values[i]
	end
	table.sort(sorted)
	local rank = math.clamp(math.ceil(p / 100 * self.count), 1, self.count)
	return sorted[rank]
end

function PerfStats:summary()
	return {
		n = self.count,
		p10 = self:percentile(10),
		p50 = self:percentile(50),
		p90 = self:percentile(90),
	}
end

return PerfStats
