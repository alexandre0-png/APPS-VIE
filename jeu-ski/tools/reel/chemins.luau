-- Monde complet construit, puis PathfindingService du moteur : un joueur à pied va-t-il du point d'apparition à chaque remontée, et du haut
-- de chaque remontée à chaque départ de piste desservi ? Pente maximale du personnage : 45°.
local SSS, RS, WS = game:GetService("ServerScriptService"), game:GetService("ReplicatedStorage"), workspace
--@inclure ServerScriptService/Tracks/MountainBootstrap.server.luau SSS.Tracks.MountainBootstrap
--@inclure ServerScriptService/Lifts/LiftService.server.luau SSS.Lifts.LiftService
task.wait(12)
local PF = game:GetService("PathfindingService")
local Lifts = require(RS.Config.Lifts)
local Tracks = require(RS.Config.Tracks)
local TrackKit = require(RS.Shared.TrackKit)
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { WS.Terrain }
local function onGround(p: Vector3): Vector3
	local h = WS:Raycast(p + Vector3.new(0, 40, 0), Vector3.new(0, -120, 0), rp)
	return (h and h.Position or p) + Vector3.new(0, 3, 0)
end
local R = {}
local function try(label: string, a: Vector3, b: Vector3)
	local path = PF:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = true, AgentMaxSlope = 45 })
	-- le moteur limite un calcul à 3000 studs : par étapes si besoin
	local ok, e = pcall(function()
		path:ComputeAsync(a, b)
	end)
	local st = if ok then path.Status.Name else tostring(e)
	local len, jumps = 0, 0
	if ok and path.Status == Enum.PathStatus.Success then
		local w = path:GetWaypoints()
		for i = 2, #w do
			len += (w[i].Position - w[i - 1].Position).Magnitude
			if w[i].Action == Enum.PathWaypointAction.Jump then
				jumps += 1
			end
		end
	end
	table.insert(R, ("%s : %s, vol d'oiseau %d, trajet %d, sauts %d"):format(label, st, (a - b).Magnitude, len, jumps))
end
local spawn: any
for _, d in WS:GetDescendants() do
	if d.Name == "VillageSpawn" then
		spawn = d
		break
	end
end
local Village = require(RS.Config.Village)
local start = if spawn then spawn.Position + Vector3.new(0, 4, 0) else onGround(Vector3.new(Village.center.x, Village.center.y, Village.center.z))
table.insert(R, "départ : " .. tostring(start) .. " " .. tostring(spawn and spawn:GetFullName()))
local function v(p)
	return Vector3.new(p.x, p.y, p.z)
end
for _, l in Lifts.list(false) do
	if l.enabled then
		try("apparition → " .. l.id, start, onGround(v(l.bottom)))
		for _, def in Tracks.list(false) do
			if def.loadAtStart then
				local prep = TrackKit.prepare(def, 4)
				local s = TrackKit.pointAt(prep, 0)
				local p = Vector3.new(s.x, s.y, s.z)
				if (p - v(l.top)).Magnitude < 700 and math.abs(p.Y - l.top.y) < 60 then
					try("  haut " .. l.id .. " → " .. def.id, onGround(v(l.top)), onGround(p))
				end
			end
		end
	end
end
-- lieux à découvrir (récompensés) : à pied depuis la gare haute la plus proche au-dessus ou au même niveau, sinon depuis le village
for _, poi in require(SSS.Descent.ExplorationPois).List do
	local p = Vector3.new(poi.pos.X, poi.pos.Y, poi.pos.Z)
	local from, best = start, (start - p).Magnitude
	for _, l in Lifts.list(false) do
		local d = (v(l.top) - p).Magnitude
		if l.enabled and l.top.y >= p.Y - 30 and d < best then
			from, best = onGround(v(l.top)), d
		end
	end
	try("lieu " .. poi.id, from, onGround(p))
end
return R
