-- WILD RUSH - CLIENT SCRIPT (prototype de départ, à corriger)
-- Emplacement : StarterPlayerScripts

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local player = Players.LocalPlayer
local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Remotes = WildRush:WaitForChild("Remotes")

local MoveRemote = Remotes:WaitForChild("Move")
local JumpRemote = Remotes:WaitForChild("Jump")
local TameRemote = Remotes:WaitForChild("Tame")
local UpdateRemote = Remotes:WaitForChild("Update")
local RunRemote = Remotes:WaitForChild("Run")

-- INTERFACE

local gui = Instance.new("ScreenGui")
gui.Name = "WildRushUI"
gui.ResetOnSpawn = false
gui.Parent = player:WaitForChild("PlayerGui")

local function createLabel(name, text, position, size)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Text = text
	label.Position = position
	label.Size = size
	label.BackgroundColor3 = Color3.fromRGB(30, 35, 30)
	label.BackgroundTransparency = 0.15
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = label

	return label
end

local function createButton(name, text, position, size, color)
	local button = Instance.new("TextButton")
	button.Name = name
	button.Text = text
	button.Position = position
	button.Size = size
	button.BackgroundColor3 = color or Color3.fromRGB(45, 115, 65)
	button.TextColor3 = Color3.new(1, 1, 1)
	button.TextScaled = true
	button.Font = Enum.Font.GothamBold
	button.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 14)
	corner.Parent = button

	return button
end

local coinsLabel = createLabel("Coins", "COINS : 0", UDim2.new(0.02, 0, 0.03, 0), UDim2.new(0.2, 0, 0.07, 0))
local distanceLabel = createLabel("Distance", "DISTANCE : 0", UDim2.new(0.39, 0, 0.03, 0), UDim2.new(0.22, 0, 0.07, 0))
local animalLabel = createLabel("Animal", "ANIMAL : BUFFLE", UDim2.new(0.75, 0, 0.03, 0), UDim2.new(0.23, 0, 0.07, 0))
local messageLabel = createLabel("Message", "BIENVENUE DANS WILD RUSH", UDim2.new(0.25, 0, 0.16, 0), UDim2.new(0.5, 0, 0.09, 0))

local playButton = createButton("Play", "JOUER", UDim2.new(0.35, 0, 0.42, 0), UDim2.new(0.3, 0, 0.13, 0))
local leftButton = createButton("Left", "◀", UDim2.new(0.04, 0, 0.77, 0), UDim2.new(0.14, 0, 0.15, 0), Color3.fromRGB(65, 85, 110))
local rightButton = createButton("Right", "▶", UDim2.new(0.20, 0, 0.77, 0), UDim2.new(0.14, 0, 0.15, 0), Color3.fromRGB(65, 85, 110))
local jumpButton = createButton("Jump", "SAUT", UDim2.new(0.77, 0, 0.76, 0), UDim2.new(0.19, 0, 0.12, 0), Color3.fromRGB(45, 125, 190))
local tameButton = createButton("Tame", "LASSO", UDim2.new(0.77, 0, 0.89, 0), UDim2.new(0.19, 0, 0.09, 0), Color3.fromRGB(180, 125, 35))

local active = false
local direction = 0

-- COMMANDES

local function updateDirection()
	MoveRemote:FireServer(direction)
end

local function jump()
	if active then JumpRemote:FireServer() end
end

local function tame()
	if active then TameRemote:FireServer() end
end

local function startGame()
	active = true
	playButton.Visible = false
	messageLabel.Text = "BONNE COURSE !"
	RunRemote:FireServer()
end

playButton.MouseButton1Click:Connect(startGame)

leftButton.MouseButton1Down:Connect(function()
	direction = -1
	updateDirection()
end)

leftButton.MouseButton1Up:Connect(function()
	if direction == -1 then
		direction = 0
		updateDirection()
	end
end)

rightButton.MouseButton1Down:Connect(function()
	direction = 1
	updateDirection()
end)

rightButton.MouseButton1Up:Connect(function()
	if direction == 1 then
		direction = 0
		updateDirection()
	end
end)

jumpButton.MouseButton1Click:Connect(jump)
tameButton.MouseButton1Click:Connect(tame)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then return end

	if input.KeyCode == Enum.KeyCode.A or input.KeyCode == Enum.KeyCode.Left then
		direction = -1
		updateDirection()
	end

	if input.KeyCode == Enum.KeyCode.D or input.KeyCode == Enum.KeyCode.Right then
		direction = 1
		updateDirection()
	end

	if input.KeyCode == Enum.KeyCode.Space then jump() end
	if input.KeyCode == Enum.KeyCode.E then tame() end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.A or input.KeyCode == Enum.KeyCode.Left
		or input.KeyCode == Enum.KeyCode.D or input.KeyCode == Enum.KeyCode.Right then
		direction = 0
		updateDirection()
	end
end)

-- INFORMATIONS SERVEUR

UpdateRemote.OnClientEvent:Connect(function(action, data)
	if action == "Loaded" then
		coinsLabel.Text = "COINS : " .. (data.Coins or 0)
		messageLabel.Text = "BIENVENUE DANS WILD RUSH"

	elseif action == "RunStarted" then
		active = true
		animalLabel.Text = "ANIMAL : BUFFLE"
		messageLabel.Text = "COURSE EN COURS"

	elseif action == "Coins" then
		coinsLabel.Text = "COINS : " .. data

	elseif action == "Distance" then
		distanceLabel.Text = "DISTANCE : " .. data

	elseif action == "Captured" then
		animalLabel.Text = "ANIMAL : " .. string.upper(data.DisplayName)
		coinsLabel.Text = "COINS : " .. data.Coins
		messageLabel.Text = "NOUVEL ANIMAL : " .. string.upper(data.DisplayName)

	elseif action == "Message" then
		messageLabel.Text = data

	elseif action == "Zone" then
		messageLabel.Text = "NOUVELLE ZONE : " .. string.upper(data)

	elseif action == "RunEnded" then
		active = false
		direction = 0
		updateDirection()

		playButton.Visible = true
		playButton.Text = "RECOMMENCER"

		distanceLabel.Text = "DISTANCE : " .. data.Distance
		coinsLabel.Text = "COINS : " .. data.Coins
		messageLabel.Text = "FIN DE COURSE ! DISTANCE : " .. data.Distance
	end
end)

print("WILD RUSH CLIENT READY")
