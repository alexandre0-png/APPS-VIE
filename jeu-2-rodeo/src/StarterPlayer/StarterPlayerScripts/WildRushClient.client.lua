-- WILD RUSH - client : interface (PC + mobile), commandes et camera. Il n'envoie que des intentions au serveur ;
-- toutes les valeurs affichees (pieces, distance, colere, progression du lasso) viennent du serveur.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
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
gui.IgnoreGuiInset = true
gui.Parent = player:WaitForChild("PlayerGui")

local function round(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
end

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
	round(label, 12)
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
	button.AutoButtonColor = true
	button.Parent = gui
	round(button, 14)
	return button
end

local function createBar(name, position, size, color)
	local back = Instance.new("Frame")
	back.Name = name
	back.Position = position
	back.Size = size
	back.BackgroundColor3 = Color3.fromRGB(30, 35, 30)
	back.BackgroundTransparency = 0.2
	back.Parent = gui
	round(back, 8)
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.new(0, 0, 1, 0)
	fill.BackgroundColor3 = color
	fill.BorderSizePixel = 0
	fill.Parent = back
	round(fill, 8)
	local text = Instance.new("TextLabel")
	text.Name = "Text"
	text.Size = UDim2.new(1, 0, 1, 0)
	text.BackgroundTransparency = 1
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextScaled = true
	text.Font = Enum.Font.GothamBold
	text.Text = ""
	text.Parent = back
	return back, fill, text
end

local coinsLabel = createLabel("Coins", "PIÈCES : 0", UDim2.new(0.02, 0, 0.03, 0), UDim2.new(0.2, 0, 0.07, 0))
local distanceLabel = createLabel("Distance", "DISTANCE : 0", UDim2.new(0.39, 0, 0.03, 0), UDim2.new(0.22, 0, 0.07, 0))
local animalLabel =
	createLabel("Animal", "MONTURE : BUFFLE AFRICAIN", UDim2.new(0.7, 0, 0.03, 0), UDim2.new(0.28, 0, 0.07, 0))
local messageLabel =
	createLabel("Message", "BIENVENUE DANS WILD RUSH", UDim2.new(0.25, 0, 0.12, 0), UDim2.new(0.5, 0, 0.08, 0))

local angerBar, angerFill, angerText =
	createBar("Anger", UDim2.new(0.7, 0, 0.11, 0), UDim2.new(0.28, 0, 0.035, 0), Color3.fromRGB(80, 190, 80))
angerText.Text = "COLÈRE"
local tameBar, tameFill, tameText =
	createBar("TameBar", UDim2.new(0.3, 0, 0.22, 0), UDim2.new(0.4, 0, 0.04, 0), Color3.fromRGB(215, 160, 45))
tameBar.Visible = false

local playButton = createButton("Play", "JOUER", UDim2.new(0.35, 0, 0.42, 0), UDim2.new(0.3, 0, 0.13, 0))
local leftButton =
	createButton("Left", "◀", UDim2.new(0.03, 0, 0.74, 0), UDim2.new(0.15, 0, 0.18, 0), Color3.fromRGB(65, 85, 110))
local rightButton =
	createButton("Right", "▶", UDim2.new(0.2, 0, 0.74, 0), UDim2.new(0.15, 0, 0.18, 0), Color3.fromRGB(65, 85, 110))
local jumpButton =
	createButton("Jump", "SAUT", UDim2.new(0.78, 0, 0.72, 0), UDim2.new(0.19, 0, 0.12, 0), Color3.fromRGB(45, 125, 190))
local tameButton = createButton(
	"Tame",
	"LASSO",
	UDim2.new(0.78, 0, 0.86, 0),
	UDim2.new(0.19, 0, 0.11, 0),
	Color3.fromRGB(180, 125, 35)
)

local active = false
local direction = 0
local keyLeft, keyRight, btnLeft, btnRight = false, false, false, false

-- COMMANDES

local function sendDirection()
	local left = keyLeft or btnLeft
	local right = keyRight or btnRight
	local dir = 0
	if left and not right then
		dir = -1
	elseif right and not left then
		dir = 1
	end
	if dir ~= direction then
		direction = dir
		MoveRemote:FireServer(dir)
	end
end

local function jump()
	if active then
		JumpRemote:FireServer()
	end
end

local function tame()
	if active then
		TameRemote:FireServer()
	end
end

playButton.MouseButton1Click:Connect(function()
	RunRemote:FireServer()
end)

local function holdButton(button, setter)
	button.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			setter(true)
			sendDirection()
		end
	end)
	button.InputEnded:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			setter(false)
			sendDirection()
		end
	end)
end
holdButton(leftButton, function(v)
	btnLeft = v
end)
holdButton(rightButton, function(v)
	btnRight = v
end)
jumpButton.Activated:Connect(jump)
tameButton.Activated:Connect(tame)

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	local key = input.KeyCode
	if key == Enum.KeyCode.A or key == Enum.KeyCode.Left then
		keyLeft = true
		sendDirection()
	elseif key == Enum.KeyCode.D or key == Enum.KeyCode.Right then
		keyRight = true
		sendDirection()
	elseif key == Enum.KeyCode.Space then
		jump()
	elseif key == Enum.KeyCode.E or key == Enum.KeyCode.ButtonX then
		tame()
	elseif key == Enum.KeyCode.ButtonA then
		jump()
	end
end)

UserInputService.InputEnded:Connect(function(input)
	local key = input.KeyCode
	if key == Enum.KeyCode.A or key == Enum.KeyCode.Left then
		keyLeft = false
		sendDirection()
	elseif key == Enum.KeyCode.D or key == Enum.KeyCode.Right then
		keyRight = false
		sendDirection()
	end
end)

-- Manette : stick gauche
UserInputService.InputChanged:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.Thumbstick1 then
		local x = input.Position.X
		keyLeft = x < -0.35
		keyRight = x > 0.35
		sendDirection()
	end
end)

-- CAMERA : poursuite derriere et au-dessus du cavalier

local camera = workspace.CurrentCamera
RunService:BindToRenderStep("WildRushCamera", Enum.RenderPriority.Camera.Value + 1, function(dt)
	camera = workspace.CurrentCamera
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not camera then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	local focus = root.Position
	local desired = CFrame.lookAt(focus + Vector3.new(0, 13, 24), focus + Vector3.new(0, 3, -28))
	camera.CFrame = camera.CFrame:Lerp(desired, math.clamp(dt * 10, 0, 1))
end)

-- INFORMATIONS SERVEUR

local function setCoins(value)
	coinsLabel.Text = "PIÈCES : " .. tostring(value or 0)
end

local function setAnger(ratio)
	ratio = math.clamp(tonumber(ratio) or 0, 0, 1)
	angerFill.Size = UDim2.new(ratio, 0, 1, 0)
	angerFill.BackgroundColor3 = Color3.fromRGB(80, 190, 80):Lerp(Color3.fromRGB(220, 50, 40), ratio)
end

local function onRunEnded(data)
	active = false
	keyLeft, keyRight, btnLeft, btnRight = false, false, false, false
	direction = 0
	tameBar.Visible = false
	playButton.Visible = true
	playButton.Text = "REJOUER"
	local why = "FIN DE COURSE"
	if data.Reason == "AnimalAngry" then
		why = "TA MONTURE T'A ÉJECTÉ !"
	elseif data.Reason == "Boss" then
		why = "LE BUFFLE ALPHA T'A ÉCRASÉ !"
	elseif data.Reason == "Obstacle" then
		why = "CHOC CONTRE UN OBSTACLE !"
	end
	distanceLabel.Text = "DISTANCE : " .. tostring(data.Distance or 0)
	setCoins(data.Coins)
	messageLabel.Text = string.format(
		"%s  %dm  (+%d pièces)  RECORD : %d",
		why,
		data.Distance or 0,
		data.CoinsRun or 0,
		data.Best or 0
	)
end

UpdateRemote.OnClientEvent:Connect(function(action, data)
	if action == "Loaded" then
		setCoins(data.Coins)
		messageLabel.Text = data.SaveFailed and "SAUVEGARDE INDISPONIBLE : PARTIE NON ENREGISTRÉE"
			or ("BIENVENUE ! RECORD : " .. tostring(data.Best or 0))
	elseif action == "RunStarted" then
		active = true
		playButton.Visible = false
		animalLabel.Text = "MONTURE : " .. string.upper(data.DisplayName)
		setCoins(data.Coins)
		setAnger(0)
		messageLabel.Text = "BONNE COURSE ! E = LASSO, ESPACE = SAUT"
	elseif action == "Hud" then
		distanceLabel.Text = "DISTANCE : " .. tostring(data.Distance)
		setCoins(data.Coins)
		setAnger(data.Anger)
		if data.Tame then
			tameBar.Visible = true
			tameFill.Size = UDim2.new(math.clamp(data.Tame, 0, 1), 0, 1, 0)
		else
			tameBar.Visible = false
		end
	elseif action == "TameStarted" then
		tameBar.Visible = true
		tameFill.Size = UDim2.new(0, 0, 1, 0)
		tameText.Text = "APPRIVOISEMENT : " .. string.upper(data.DisplayName)
		messageLabel.Text = "LASSO LANCÉ ! RESTE À PORTÉE"
	elseif action == "TameFailed" then
		tameBar.Visible = false
		messageLabel.Text = tostring(data)
	elseif action == "Captured" then
		tameBar.Visible = false
		animalLabel.Text = "MONTURE : " .. string.upper(data.DisplayName)
		setCoins(data.Coins)
		setAnger(0)
		messageLabel.Text =
			string.format("NOUVELLE MONTURE : %s (+%d)", string.upper(data.DisplayName), data.Reward or 0)
	elseif action == "Message" then
		messageLabel.Text = tostring(data)
	elseif action == "Zone" then
		messageLabel.Text = "NOUVELLE ZONE : " .. string.upper(tostring(data))
	elseif action == "Boss" then
		if data.Phase == "Start" then
			messageLabel.Text = "⚠ " .. string.upper(tostring(data.Name)) .. " ARRIVE !"
		elseif data.Phase == "Telegraph" then
			messageLabel.Text =
				string.format("CHARGE %d/%d : QUITTE LES COULOIRS ROUGES !", data.Wave or 0, data.Waves or 0)
		elseif data.Phase == "Charge" then
			messageLabel.Text = "ÉCRASEMENT !"
		elseif data.Phase == "Defeated" then
			setCoins(data.Coins)
			messageLabel.Text = string.format("BUFFLE ALPHA VAINCU ! +%d PIÈCES", data.Reward or 0)
		end
	elseif action == "RunEnded" then
		onRunEnded(data)
	end
end)

print("WILD RUSH CLIENT READY")
