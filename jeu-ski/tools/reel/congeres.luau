-- Congères du village sur un vrai serveur : hauteur réelle au centre de chaque bourrelet, neige qui dépasserait au travers des pavés, trajets.
local SSS, RS, WS = game:GetService("ServerScriptService"), game:GetService("ReplicatedStorage"), workspace
--@inclure ServerScriptService/Tracks/MountainBootstrap.server.luau SSS.Tracks.MountainBootstrap
task.wait(4)
local V, Kit, Life = require(RS.Config.Village), require(RS.Shared.VillageKit), require(RS.Config.WorldLife)
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { WS.Terrain }
local c = V.center
local function snow(x: number, z: number): number
	local h = WS:Raycast(Vector3.new(c.x + x, c.y + 60, c.z + z), Vector3.new(0, -100, 0), rp)
	return h and h.Position.Y - c.y or -99
end
local plan = require(RS.Shared.SnowPiles).plan(V, Kit, Life)
local lo, hi, sum, err = 99, -99, 0, 0
for _, p in plan do
	local y = snow(p.x, p.z)
	lo, hi, sum = math.min(lo, y), math.max(hi, y), sum + y
	err = math.max(err, math.abs(y - p.height))
end
local through, worst, n = 0, 0, 0
local where: { [string]: number } = {}
local rects = { Kit.plazaRect(V) }
for _, st in V.streets do
	table.insert(rects, Kit.streetRect(st))
end
for i, r in rects do
	local top = if i == 1 then 1 else 0.5
	for x = r[1] + 0.5, r[2] - 0.5, 2 do
		for z = r[3] + 0.5, r[4] - 0.5, 2 do
			n += 1
			local y = snow(x, z)
			if y > top then
				through += 1
				worst = math.max(worst, y - top)
				local key = ("%s (%d, %d)"):format(if i == 1 then "place" else V.streets[i - 1].id, math.round(x / 12) * 12, math.round(z / 12) * 12)
				where[key] = math.max(where[key] or 0, math.round((y - top) * 10) / 10)
			end
		end
	end
end
return {
	congeres = #plan,
	hauteur = ("%.2f à %.2f, moyenne %.2f, écart au plan %.2f"):format(lo, hi, sum / #plan, err),
	paves = ("%d points sur %d au travers, %.2f au plus"):format(through, n, worst),
	ou = where,
	etapes = WS:GetAttribute("WorldStages"),
}
