-- Lac gelé sur un vrai serveur : carte de ce qui est visible d'en haut (~ glace, - neige basse, # talus), bords de la plaque cachés, fond sous la glace.
local SSS, RS, WS = game:GetService("ServerScriptService"), game:GetService("ReplicatedStorage"), workspace
--@inclure ServerScriptService/Tracks/MountainBootstrap.server.luau SSS.Tracks.MountainBootstrap
task.wait(4)
local out = {}
for _, p in require(RS.Config.World).plains do
	if p.lake then
		local ice = WS.Landmarks[p.id].Glace
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Include
		rp.FilterDescendantsInstances = { WS.Terrain, ice }
		local n, seen, border = 0, 0, 0
		for z = p.cz - p.halfZ - 8, p.cz + p.halfZ + 8, 6 do
			local row = {}
			for x = p.cx - p.halfX - 8, p.cx + p.halfX + 8, 6 do
				local h = WS:Raycast(Vector3.new(x, p.y + 60, z), Vector3.new(0, -120, 0), rp)
				local c = if not h then "?" elseif h.Instance == ice then "~" elseif h.Position.Y < p.y + 1.5 then "-" else "#"
				n += 1
				if c == "~" then
					seen += 1
					local dx, dz = ice.Size.X / 2 - math.abs(x - ice.Position.X), ice.Size.Z / 2 - math.abs(z - ice.Position.Z)
					border += if math.min(dx, dz) < 6 then 1 else 0
				end
				table.insert(row, c)
			end
			table.insert(out, table.concat(row))
		end
		table.insert(out, ("glace visible %d %% ; points de glace au ras du bord de la plaque : %d"):format(seen / n * 100, border))
	end
end
return out
