local E = require("./lib/world_entries")
local F = require("../src/ReplicatedStorage/Shared/WorldField")
local e = E.build()
for z = 1980, 2200, 8 do
	local r = {}
	for x = 3850, 4100, 8 do
		local h = F.heightAt(e, x, z)
		table.insert(r, if not h then "." elseif h < 478.9 then "~" elseif h < 480.6 then "-" elseif h < 484 then "+" else "#")
	end
	print(z, table.concat(r))
end
