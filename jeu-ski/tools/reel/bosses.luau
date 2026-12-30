-- Champs de bosses sur le vrai terrain : creux au sommet mesurés au rayon, comparés au plan (TrackKit.mogulOffset).
local SSS, RS, WS = game:GetService("ServerScriptService"), game:GetService("ReplicatedStorage"), workspace
--@inclure ServerScriptService/Tracks/MountainBootstrap.server.luau SSS.Tracks.MountainBootstrap
task.wait(3)
local Kit = require(RS.Shared.TrackKit)
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { WS.Terrain }
local out = {}
for _, m in RS.Config.Tracks:GetChildren() do
	local t = require(m)
	for _, z in t.zones do
		if z.kind == "moguls" then
			local prep = Kit.prepare(t)
			local real, plan, sumR, sumP, cross, varR, varP, n = {}, {}, 0, 0, 0, 0, 0, 0
			local lat = (z.lat0 + z.lat1) / 2
			for s = z.s0, z.s1, 1 do
				local p = Kit.worldPoint(prep, s, lat)
				local h = WS:Raycast(Vector3.new(p.x, p.y + 30, p.z), Vector3.new(0, -60, 0), rp)
				if h then
					n += 1
					real[n] = h.Position.Y - Kit.project(prep, p.x, p.z).y
					plan[n] = Kit.mogulOffset(z, s, lat)
					sumR += real[n]
					sumP += plan[n]
				end
			end
			local lo, hi = 99, -99
			for i = 1, n do
				local a, b = real[i] - sumR / n, plan[i] - sumP / n
				lo, hi = math.min(lo, a), math.max(hi, a)
				cross += a * b
				varR += a * a
				varP += b * b
			end
			table.insert(
				out,
				("%s %s : creux au sommet %.2f (plan %.2f), corrélation %.2f, amplitude réelle/plan %.2f"):format(
					t.id,
					z.id,
					hi - lo,
					z.roughness,
					cross / math.sqrt(varR * varP),
					math.sqrt(varR / varP)
				)
			)
		end
	end
end
return out
