-- Tests Lune : economie du zoo (B3) : monter un habitat ne fait JAMAIS baisser le revenu reel.
local process = require("@lune/process")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")
local Layout = require("../src/ReplicatedStorage/WildRush/ZooLayout")
local Visitors = require("../src/ReplicatedStorage/WildRush/Visitors")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local T0 = 86400 * 700
local function netPerHour(species: { string }, level: number)
	local total = 0
	for seed = 1, 4 do
		local s = ZooState.new(T0)
		for _, id in ipairs(species) do
			Habitats.unlock(s, id)
			s.habitats[id].level = level
		end
		Layout.autoPlaceAll(s)
		local r = Visitors.advance(s, T0 + 7200, ZooState.rng(seed))
		total += r.revenue - r.expenses
	end
	return total / 4 / 2
end

for _, set in ipairs({
	{ name = "zoo de depart", ids = { "Buffalo", "Zebra", "Giraffe", "Elephant" } },
	{
		name = "savane complete",
		ids = { "Buffalo", "Zebra", "Giraffe", "Elephant", "Lion", "Ostrich", "Vulture", "Leopard", "Hyena", "Cheetah" },
	},
}) do
	local prev = -math.huge
	local monotone = true
	local detail = {}
	for level = 1, Habitats.MAX_LEVEL do
		local v = netPerHour(set.ids, level)
		table.insert(detail, string.format("%d:%d", level, math.floor(v)))
		if v < prev * 0.97 then -- 3 % de tolerance (hasard)
			monotone = false
		end
		prev = v
	end
	check(
		set.name .. " : le revenu net ne baisse jamais avec le niveau (" .. table.concat(detail, " ") .. ")",
		monotone
	)
end
check(
	"le prix d'un arret est borne (niveau 9 = niveau 5)",
	(function()
		local s = ZooState.new(T0)
		Habitats.unlock(s, "Buffalo")
		s.habitats.Buffalo.level = 9
		local a = ZooState.new(T0)
		Habitats.unlock(a, "Buffalo")
		a.habitats.Buffalo.level = 5
		local function fee(state)
			Layout.autoPlaceAll(state)
			local rec = Visitors.visit(
				state,
				{ type = "family", budget = 100000, duration = 30 },
				{ reachable = Layout.reachablePens(state), load = {}, satisfaction = 50, shops = {} },
				ZooState.rng(3)
			)
			return rec.stopRevenue
		end
		return fee(s) == fee(a)
	end)()
)

print(("zooeconomy : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
