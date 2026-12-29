-- Relief réel sous l'emprise (18 × 22) du modèle Gare_Remontee, en bas et en haut de chaque remontée ouverte hors télécabine :
-- hauteur du terrain par rapport à la base du modèle (positif = neige dans le modèle), aux coins, sur l'axe et sous la cabine.
-- N'utilise que le terrain et Config/Lifts : marche sur une version de la place antérieure au modèle.
local SSS, RS, WS = game:GetService("ServerScriptService"), game:GetService("ReplicatedStorage"), workspace
--@inclure ServerScriptService/Tracks/MountainBootstrap.server.luau SSS.Tracks.MountainBootstrap
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { WS.Terrain }
local R = {}
for _, l in require(RS.Config.Lifts).list(false) do
	if l.enabled and l.type ~= "gondola" then
		local b, t = Vector3.new(l.bottom.x, l.bottom.y, l.bottom.z), Vector3.new(l.top.x, l.top.y, l.top.z)
		local dir = Vector3.new(t.X - b.X, 0, t.Z - b.Z).Unit
		for side, at in { bas = b, haut = t } do
			local cf = CFrame.lookAt(at, at + dir)
			local row = {}
			for _, q in { { "aval", 0, 11 }, { "centre", 0, 0 }, { "amont", 0, -11 }, { "cabine", -7.5, 0 }, { "poteau aval", -7.5, 8.2 }, { "poteau amont", -7.5, -8.2 }, { "droite", 8, 0 } } do
				local p = cf * Vector3.new(q[2], 0, q[3])
				local h = WS:Raycast(p + Vector3.new(0, 60, 0), Vector3.new(0, -160, 0), rp)
				table.insert(row, ("%s %.1f"):format(q[1], h and h.Position.Y - at.Y or -99))
			end
			table.insert(R, l.id .. " " .. side .. " : " .. table.concat(row, ", "))
		end
	end
end
return R
