-- WILD RUSH - SERVER SCRIPT (prototype de départ, à corriger)
-- Emplacement : ServerScriptService

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local DataStoreService = game:GetService("DataStoreService")
local RunService = game:GetService("RunService")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Config = require(WildRush:WaitForChild("AnimalConfig"))

local Store = DataStoreService:GetDataStore("WildRush_PlayerData_V1")

-- REMOTE EVENTS

local Remotes = Instance.new("Folder")
Remotes.Name = "Remotes"
Remotes.Parent = WildRush

local function createRemote(name)
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = Remotes
	return remote
end

local MoveRemote = createRemote("Move")
local JumpRemote = createRemote("Jump")
local TameRemote = createRemote("Tame")
local UpdateRemote = createRemote("Update")
local RunRemote = createRemote("Run")

-- WORLD

local World = workspace:FindFirstChild("WildRushWorld")
if World then World:Destroy() end

World = Instance.new("Folder")
World.Name = "WildRushWorld"
World.Parent = workspace

local AnimalsFolder = Instance.new("Folder")
AnimalsFolder.Name = "Animals"
AnimalsFolder.Parent = World

local ObstaclesFolder = Instance.new("Folder")
ObstaclesFolder.Name = "Obstacles"
ObstaclesFolder.Parent = World

local CoinsFolder = Instance.new("Folder")
CoinsFolder.Name = "Coins"
CoinsFolder.Parent = World

local playersData = {}
local playerRuns = {}

-- ANIMAL MODELS
-- Modèles temporaires en attendant Blender.

local function createAnimal(name, position)
	local data = Config.Animals[name]
	if not data then return nil end

	local model = Instance.new("Model")
	model.Name = name

	local body = Instance.new("Part")
	body.Name = "Body"
	body.Size = Vector3.new(4, 2.5, 5)
	body.Position = position
	body.Color = data.Color
	body.Material = Enum.Material.SmoothPlastic
	body.Anchored = true
	body.CanCollide = false
	body.Parent = model

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Shape = Enum.PartType.Ball
	head.Size = Vector3.new(2, 2, 2)
	head.Position = position + Vector3.new(0, 1.4, -2.5)
	head.Color = data.Color
	head.Anchored = true
	head.CanCollide = false
	head.Parent = model

	for i = 1, 4 do
		local leg = Instance.new("Part")
		leg.Name = "Leg" .. i
		leg.Size = Vector3.new(0.7, 1.8, 0.7)
		leg.Color = data.Color
		leg.Anchored = true
		leg.CanCollide = false

		local x = (i <= 2) and -1.2 or 1.2
		local z = (i % 2 == 0) and -1.5 or 1.5

		leg.Position = position + Vector3.new(x, -1.8, z)
		leg.Parent = model
	end

	model.PrimaryPart = body
	model:SetAttribute("AnimalName", name)
	model:SetAttribute("Tameable", true)
	model.Parent = AnimalsFolder

	return model
end

-- TERRAIN

local function createGround(zone, zPosition)
	local ground = Instance.new("Part")
	ground.Name = zone .. "_Ground"
	ground.Size = Vector3.new(100, 2, 200)
	ground.Position = Vector3.new(0, -2, zPosition)
	ground.Anchored = true
	ground.Material = Enum.Material.Grass
	ground.Color = zone == "Savanna"
		and Color3.fromRGB(190, 160, 85)
		or Color3.fromRGB(55, 110, 55)
	ground.Parent = World
end

for i = 0, 9 do
	createGround("Savanna", -100 - (i * 200))
end

-- OBSTACLES

local function createObstacle(position)
	local obstacle = Instance.new("Part")
	obstacle.Name = "Obstacle"
	obstacle.Size = Vector3.new(math.random(4, 8), math.random(3, 6), 4)
	obstacle.Position = position
	obstacle.Anchored = true
	obstacle.Material = Enum.Material.Wood
	obstacle.Color = Color3.fromRGB(100, 70, 40)
	obstacle.Parent = ObstaclesFolder
end

-- COINS

local function createCoin(position)
	local coin = Instance.new("Part")
	coin.Name = "Coin"
	coin.Shape = Enum.PartType.Cylinder
	coin.Size = Vector3.new(0.4, 2, 2)
	coin.Position = position
	coin.Orientation = Vector3.new(0, 0, 90)
	coin.Anchored = true
	coin.CanCollide = false
	coin.Material = Enum.Material.Neon
	coin.Color = Color3.fromRGB(255, 210, 0)
	coin.Parent = CoinsFolder
end

-- INITIAL CONTENT

local savannaAnimals = { "Zebra", "Elephant", "Giraffe" }

for i = 1, 3 do
	createAnimal(savannaAnimals[i], Vector3.new((i - 2) * 12, 1, -60 - i * 70))
end

for _ = 1, 35 do
	local z = -math.random(100, 1800)
	createObstacle(Vector3.new(math.random(-35, 35), 1, z))
end

for _ = 1, 100 do
	createCoin(Vector3.new(math.random(-25, 25), 2, -math.random(30, 1800)))
end

-- PLAYER DATA

local function saveData(player)
	local data = playersData[player]
	if not data then return end

	local success, err = pcall(function()
		Store:SetAsync("Player_" .. player.UserId, data)
	end)

	if not success then
		warn("Wild Rush save error:", err)
	end
end

local function loadData(player)
	local data

	local success, result = pcall(function()
		return Store:GetAsync("Player_" .. player.UserId)
	end)

	if success and type(result) == "table" then
		data = result
	else
		data = {
			Coins = 0,
			Discovered = { "Buffalo" },
			BestDistance = 0,
			ZoneUnlocked = { "Savanna" },
		}
	end

	data.Coins = tonumber(data.Coins) or 0
	data.BestDistance = tonumber(data.BestDistance) or 0
	data.Discovered = data.Discovered or { "Buffalo" }
	data.ZoneUnlocked = data.ZoneUnlocked or { "Savanna" }

	playersData[player] = data
end

-- PLAYER CHARACTER

local function setupCharacter(player, character)
	local humanoid = character:WaitForChild("Humanoid")
	local root = character:WaitForChild("HumanoidRootPart")

	humanoid.WalkSpeed = 0
	humanoid.JumpPower = 0
	humanoid.AutoRotate = false

	root.Anchored = true
	root.CFrame = CFrame.new(0, 5, 0)

	playerRuns[player] = {
		Active = false,
		Position = Vector3.new(0, 5, 0),
		Direction = 0,
		Jumping = false,
		Distance = 0,
		Anger = 0,
		CurrentAnimal = "Buffalo",
		LastMove = 0,
		Mount = nil,
		LastTame = 0,
	}

	playerRuns[player].Mount = createAnimal("Buffalo", Vector3.new(0, 3, 0))
end

local function startRun(player)
	local run = playerRuns[player]
	if not run then return end

	if run.Mount then
		run.Mount:Destroy()
	end

	run.Active = true
	run.Distance = 0
	run.Anger = 0
	run.Direction = 0
	run.Position = Vector3.new(0, 5, 0)
	run.CurrentAnimal = "Buffalo"

	local character = player.Character
	if not character then return end

	local root = character:FindFirstChild("HumanoidRootPart")
	if not root then return end

	root.CFrame = CFrame.new(0, 5, 0)

	run.Mount = createAnimal("Buffalo", Vector3.new(0, 3, 0))

	UpdateRemote:FireClient(player, "RunStarted", {
		Animal = "Buffalo",
		Coins = playersData[player].Coins,
	})
end

RunRemote.OnServerEvent:Connect(startRun)

-- MOVEMENT

MoveRemote.OnServerEvent:Connect(function(player, direction)
	local run = playerRuns[player]
	if not run or not run.Active then return end
	if typeof(direction) ~= "number" then return end

	run.Direction = math.clamp(direction, -1, 1)
	run.LastMove = os.clock()
end)

JumpRemote.OnServerEvent:Connect(function(player)
	local run = playerRuns[player]
	if not run or not run.Active or run.Jumping then return end

	run.Jumping = true

	task.delay(0.65, function()
		if playerRuns[player] then
			playerRuns[player].Jumping = false
		end
	end)
end)

-- CAPTURE

TameRemote.OnServerEvent:Connect(function(player)
	local run = playerRuns[player]
	if not run or not run.Active then return end

	if os.clock() - run.LastTame < 1 then return end
	run.LastTame = os.clock()

	local nearest
	local nearestDistance = 18

	for _, animal in ipairs(AnimalsFolder:GetChildren()) do
		if animal:GetAttribute("Tameable") and animal.PrimaryPart then
			local distance = (animal.PrimaryPart.Position - run.Position).Magnitude

			if distance < nearestDistance then
				nearest = animal
				nearestDistance = distance
			end
		end
	end

	if not nearest then
		UpdateRemote:FireClient(player, "Message", "Aucun animal à proximité !")
		return
	end

	local name = nearest:GetAttribute("AnimalName")
	local data = Config.Animals[name]
	if not data then return end

	nearest:SetAttribute("Tameable", false)

	local oldMount = run.Mount
	if oldMount then oldMount:Destroy() end

	nearest:Destroy()

	run.CurrentAnimal = name
	run.Anger = 0
	run.Mount = createAnimal(name, run.Position - Vector3.new(0, 2, 0))

	local playerData = playersData[player]

	if not table.find(playerData.Discovered, name) then
		table.insert(playerData.Discovered, name)
	end

	playerData.Coins += data.Reward

	UpdateRemote:FireClient(player, "Captured", {
		Animal = name,
		DisplayName = data.DisplayName,
		Coins = playerData.Coins,
		Reward = data.Reward,
	})

	saveData(player)
end)

-- GAME LOOP

RunService.Heartbeat:Connect(function(deltaTime)
	for player, run in pairs(playerRuns) do
		if run.Active and player.Character then
			local root = player.Character:FindFirstChild("HumanoidRootPart")

			if root then
				local data = Config.Animals[run.CurrentAnimal]
				if not data then continue end

				local speed = data.Speed

				run.Position += Vector3.new(run.Direction * speed * deltaTime, 0, -speed * deltaTime)

				if run.Jumping then
					local jumpHeight = math.abs(math.sin(os.clock() * math.pi)) * 5
					root.CFrame = CFrame.new(run.Position + Vector3.new(0, jumpHeight, 0))
				else
					root.CFrame = CFrame.new(run.Position)
				end

				if run.Mount then
					run.Mount:PivotTo(CFrame.new(run.Position - Vector3.new(0, 2, 0)))
				end

				run.Distance += speed * deltaTime
				run.Anger += deltaTime

				-- COIN COLLECTION

				for _, coin in ipairs(CoinsFolder:GetChildren()) do
					if coin:IsA("BasePart") and (coin.Position - run.Position).Magnitude < 5 then
						coin:Destroy()
						playersData[player].Coins += 1
						UpdateRemote:FireClient(player, "Coins", playersData[player].Coins)
					end
				end

				-- OBSTACLE COLLISION

				if not run.Jumping then
					for _, obstacle in ipairs(ObstaclesFolder:GetChildren()) do
						if obstacle:IsA("BasePart") and (obstacle.Position - run.Position).Magnitude < 5 then
							run.Active = false
							playersData[player].BestDistance = math.max(
								playersData[player].BestDistance,
								math.floor(run.Distance)
							)

							UpdateRemote:FireClient(player, "RunEnded", {
								Distance = math.floor(run.Distance),
								Coins = playersData[player].Coins,
							})

							saveData(player)
							break
						end
					end
				end

				-- ANGER

				if run.Anger >= data.AngerTime then
					run.Active = false

					UpdateRemote:FireClient(player, "RunEnded", {
						Distance = math.floor(run.Distance),
						Coins = playersData[player].Coins,
						Reason = "AnimalAngry",
					})

					saveData(player)
				end

				-- DISTANCE

				if math.floor(run.Distance) % 100 == 0 then
					UpdateRemote:FireClient(player, "Distance", math.floor(run.Distance))
				end

				-- ZONE TRANSITION

				if run.Distance >= 1500 then
					UpdateRemote:FireClient(player, "Zone", "Jungle")
				end
			end
		end
	end
end)

-- PLAYER CONNECTION

Players.PlayerAdded:Connect(function(player)
	loadData(player)

	player.CharacterAdded:Connect(function(character)
		task.wait(1)
		setupCharacter(player, character)
		UpdateRemote:FireClient(player, "Loaded", playersData[player])
	end)
end)

Players.PlayerRemoving:Connect(function(player)
	saveData(player)

	if playerRuns[player] and playerRuns[player].Mount then
		playerRuns[player].Mount:Destroy()
	end

	playersData[player] = nil
	playerRuns[player] = nil
end)

game:BindToClose(function()
	for player in pairs(playersData) do
		saveData(player)
	end
end)

print("WILD RUSH SERVER READY")
