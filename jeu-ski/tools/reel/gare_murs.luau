-- Gare haute de la télécabine et murs de neige de l'arène, posés par les scripts du jeu sur un vrai serveur : niveau du quai, relief sous l'emprise,
-- pieds plantés, cabines et câble sans contact, objets voisins ; murs alignés sur leurs pavés, pavés intacts (collision, raycasts) et invisibles.
local SSS, RS, WS = game:GetService("ServerScriptService"), game:GetService("ReplicatedStorage"), workspace
--@inclure ServerScriptService/Tracks/MountainBootstrap.server.luau SSS.Tracks.MountainBootstrap
--@inclure ServerScriptService/Lifts/LiftService.server.luau SSS.Lifts.LiftService
local lib = RS:WaitForChild("DecorModels", 20)
local t0 = os.clock()
while lib and lib:GetAttribute("Loaded") ~= true and os.clock() - t0 < 120 do
	task.wait(0.5)
end
task.wait(3)
local R = {}
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { WS.Terrain }
local lift = require(RS.Config.Lifts).get("telecabine_village")
local LiftLogic = require(RS.Shared.LiftLogic)
local P = LiftLogic.prepare(lift)
local folder = WS.Lifts.telecabine_village
local pad = folder.StationTop
local top = Vector3.new(lift.top.x, lift.top.y, lift.top.z)
local cf = CFrame.lookAt(top, top + Vector3.new(P.dirX, 0, P.dirZ)) -- -Z = amont, +X = voie de retour
local gare = folder:FindFirstChild("Gare_Telecabine_Haute")
R.gare = gare and "posée" or "ABSENTE"
R.abri_masque = pad.Transparency == 1 and pad:FindFirstChild("HutTop_Roof") ~= nil and pad.HutTop_Roof.Transparency == 1
if gare then
	local bcf, size = gare:GetBoundingBox()
	local l = cf:PointToObjectSpace(bcf.Position)
	R.boite = ("%.2f x %.2f x %.2f, centre (%.2f, %.2f), base %.2f, sommet %.2f"):format(size.X, size.Y, size.Z, l.X, l.Z, l.Y - size.Y / 2, l.Y + size.Y / 2)
	R.pieces = {}
	for _, n in { "Tapis", "Quai", "Roue", "Beton", "Soubassement", "Lanterne", "Galet" } do
		for _, d in gare:GetDescendants() do
			if d:IsA("BasePart") and string.match(d.Name, "^(.-)__") == n then
				local c = cf:PointToObjectSpace(d.Position)
				table.insert(R.pieces, ("%s x %.1f z %.1f, y %.2f à %.2f"):format(n, c.X, c.Z, c.Y - d.Size.Y / 2, c.Y + d.Size.Y / 2))
			end
		end
	end
	local solides = 0
	for _, d in gare:GetDescendants() do
		if d:IsA("BasePart") and (d.CanCollide or d.CanQuery or d.CanTouch or not d.Anchored) then
			solides += 1
		end
	end
	R.pieces_solides = solides
end
-- relief (studs par rapport au quai) : colonnes x, lignes z local (+ = aval)
R.relief = {}
for z = 28, -28, -7 do
	local row = {}
	for x = -12.5, 20.5, 5.5 do
		local h = WS:Raycast(cf * Vector3.new(x, 60, z), Vector3.new(0, -160, 0), rp)
		table.insert(row, ("%5.1f"):format(h and h.Position.Y - top.Y or -99))
	end
	table.insert(R.relief, ("z %3d : %s"):format(z, table.concat(row, " ")))
end
-- objets étrangers à la gare dans l'emprise (visibles)
local near = {}
for _, d in WS:GetDescendants() do
	if d:IsA("BasePart") and d ~= WS.Terrain and d.Transparency < 1 and not (gare and d:IsDescendantOf(gare)) then
		local l = cf:PointToObjectSpace(d.Position)
		if l.X > -13 and l.X < 21 and math.abs(l.Z) < 26 and l.Y > -12 and l.Y < 25 then
			local k = ("%s/%s (%.0f, %.0f, %.0f)"):format(d.Parent.Name, d.Name, l.X, l.Y, l.Z)
			near[k] = (near[k] or 0) + 1
		end
	end
end
R.voisins = near
-- murs
local walls = WS.BattleArenas.arene_neige.Walls
R.murs = {}
local pire = 0
for _, w in require(RS.Config.Arenas)[1].walls do
	local slab, skin = walls:FindFirstChild(w.id), walls:FindFirstChild(w.id .. "_Neige")
	if slab and skin then
		local lo, hi = Vector3.one * math.huge, -Vector3.one * math.huge
		local n, solides = 0, 0
		for _, d in skin:GetDescendants() do
			if d:IsA("BasePart") then
				n += 1
				if d.CanCollide or d.CanQuery or d.CanTouch then
					solides += 1
				end
				for _, sx in { -0.5, 0.5 } do
					for _, sy in { -0.5, 0.5 } do
						for _, sz in { -0.5, 0.5 } do
							local q = slab.CFrame:PointToObjectSpace(d.CFrame * (d.Size * Vector3.new(sx, sy, sz)))
							lo, hi = lo:Min(q), hi:Max(q)
						end
					end
				end
			end
		end
		local h = slab.Size / 2
		local ov = Vector3.new(math.max(hi.X - h.X, -lo.X - h.X), hi.Y - h.Y, math.max(hi.Z - h.Z, -lo.Z - h.Z))
		local side = Vector3.new(if slab.Size.X >= slab.Size.Z then 0 else 1, 0, if slab.Size.X >= slab.Size.Z then 1 else 0)
		local at = slab.Position + side * 12
		local hit = WS:Raycast(at, (slab.Position - at) * 1.2)
		local g = WS:Raycast(slab.Position + Vector3.new(5, 50, 5), Vector3.new(0, -100, 0), rp)
		pire = math.max(pire, ov.Y)
		table.insert(
			R.murs,
			("%s : %d pièces (solides %d), débord x %.2f y %.2f z %.2f, dissymétrie %.3f, pavé transp. %.0f collision %s cible %s (%s), sol %.2f"):format(
				w.id,
				n,
				solides,
				ov.X,
				ov.Y,
				ov.Z,
				((lo + hi) * Vector3.new(1, 0, 1)).Magnitude / 2,
				slab.Transparency,
				tostring(slab.CanCollide),
				tostring(hit ~= nil and hit.Instance == slab),
				if hit then hit.Instance:GetFullName() else "rien",
				g and g.Position.Y - (slab.Position.Y - h.Y) or -99
			)
		)
	else
		table.insert(R.murs, w.id .. " : NON HABILLÉ")
	end
end
R.pire_hauteur = pire
return R
