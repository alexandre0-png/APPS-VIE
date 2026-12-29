-- ArenaScenery : décor LOCAL des arènes de bataille (piquets sur la limite de la zone de jeu, tribunes, drapeaux d'équipe, lampes de
-- nuit). NON testé en Studio. Positions : Shared/SceneLayout.arena (pur, testé) ; aucune réplication ni autorité. Le décor n'a aucune
-- collision (CanCollide/CanQuery faux : il ne gêne ni la glisse ni les projectiles). Construit à moins de BuildRadius du joueur,
-- détruit au-delà (budget mobile : ≤ ~70 Parts par arène, une arène à la fois en pratique).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Arenas = require(Config.Arenas)
local Competitions = require(Config.Competitions)
local Ambiences = require(Config.Ambiences)
local Scene = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SceneLayout"))

local BUILD_RADIUS, DROP_RADIUS = 450, 650
local lampTag = Scene.lampTag(Ambiences) -- Config/Ambiences.Night.Tags.lamp (repli « NightLamp »)
local player = Players.LocalPlayer
local TEAM_COLORS = {} -- mêmes couleurs que le HUD de bataille
for team, def in Competitions.BattleHud.Teams do
	TEAM_COLORS[team] = Color3.fromRGB(def.color[1], def.color[2], def.color[3])
end
local SNOW, WOOD = Color3.fromRGB(236, 242, 250), Color3.fromRGB(120, 92, 66)

local built: { [string]: Folder } = {}
local builtDetail = ""
local function detailKey(d: any): string
	return tostring(d.stands) .. tostring(d.flags) .. tostring(d.caps)
end

local function groundY(x: number, fallback: number, z: number): number
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	local hit = Workspace:Raycast(Vector3.new(x, fallback + 120, z), Vector3.new(0, -300, 0), params)
	return if hit then hit.Position.Y else fallback
end

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.Snow
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Parent = parent
	return p
end

local function build(arena: any, detail: any): Folder?
	local d = Scene.arena(arena, Competitions.Battle.Recovery.Margin)
	if not d then
		return nil
	end
	local folder = Instance.new("Folder")
	folder.Name = "ArenaScenery_" .. arena.id
	local A = Scene.Arena
	for _, p in d.posts do
		local y = groundY(p.x, p.y, p.z)
		part(folder, "Post", Vector3.new(1.2, A.PostHeight, 1.2), CFrame.new(p.x, y + A.PostHeight / 2, p.z), SNOW)
		if detail.caps then
			part(folder, "Cap", Vector3.new(1.6, 0.6, 1.6), CFrame.new(p.x, y + A.PostHeight + 0.3, p.z), Color3.fromRGB(255, 170, 60), Enum.Material.SmoothPlastic)
		end
		-- lampe de nuit : lumière éteinte par défaut, pilotée par NightLights (tag posé APRÈS l'ajout de la lumière)
		for _, l in d.lamps do
			if l == p then
				local lamp = part(folder, "Lamp", Vector3.new(1, 1, 1), CFrame.new(p.x, y + A.PostHeight + 1.6, p.z), Color3.fromRGB(255, 244, 214), Enum.Material.Neon)
				local light = Instance.new("PointLight")
				light.Range, light.Brightness, light.Enabled = 40, 2, false
				light.Parent = lamp
				CollectionService:AddTag(lamp, lampTag)
			end
		end
	end
	for _, s in if detail.stands then d.stands else {} do
		local y = groundY(s.center.x, d.bounds.y, s.center.z)
		local base = y + s.size[2] / 2
		local look = Vector3.new(s.center.x + s.facing.x, base, s.center.z + s.facing.z)
		local size = Vector3.new(s.size[1], s.size[2], s.size[3])
		part(folder, "StandRow" .. s.row, size, CFrame.lookAt(Vector3.new(s.center.x, base, s.center.z), look), WOOD, Enum.Material.WoodPlanks)
	end
	for _, f in if detail.flags then d.flags else {} do
		local y = groundY(f.pos.x, f.pos.y, f.pos.z)
		local color = TEAM_COLORS[f.team] or Color3.new(1, 1, 1)
		part(folder, "FlagPole", Vector3.new(0.6, 14, 0.6), CFrame.new(f.pos.x, y + 7, f.pos.z), Color3.fromRGB(200, 200, 205), Enum.Material.Metal)
		part(folder, "Flag", Vector3.new(0.2, 4, 6), CFrame.new(f.pos.x, y + 12, f.pos.z + 3), color, Enum.Material.Fabric)
	end
	folder.Parent = Workspace
	return folder
end

task.spawn(function()
	while true do
		-- qualité graphique changée : on reconstruit avec le nouveau niveau de détail
		local detail = Scene.detail(player:GetAttribute("Ski_Quality"))
		if detailKey(detail) ~= builtDetail then
			builtDetail = detailKey(detail)
			for id, f in built do
				f:Destroy()
				built[id] = nil
			end
		end
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			for _, arena in Arenas do
				local b = Scene.arenaBounds(arena, 0)
				if b then
					local dist = math.sqrt((root.Position.X - b.cx) ^ 2 + (root.Position.Z - b.cz) ^ 2)
					if not built[arena.id] and dist < BUILD_RADIUS then
						local ok, folder = pcall(build, arena, detail)
						if ok and folder then
							built[arena.id] = folder
						end
					elseif built[arena.id] and dist > DROP_RADIUS then
						built[arena.id]:Destroy()
						built[arena.id] = nil
					end
				end
			end
		end
		task.wait(2)
	end
end)
