--!strict
-- LiftHud : retour d'embarquement minimal (session Montagne, en attendant l'habillage de la session Interface) :
--  - bandeau « Prochain siège dans X s » + bouton Annuler pendant l'attente (LiftCancel, validé par le serveur) ;
--  - texte localisé du ProximityPrompt « Monter » (la propriété est locale au client : le serveur ne peut pas localiser par joueur).
-- Langue : attribut `Ski_Language` du joueur local (à publier par UIController) sinon Locale.Default. Les toasts d'erreur
-- (complet, licence, trop loin, désynchronisation, annulation) arrivent par Notify → UIController. NON TESTÉ DANS STUDIO.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Locale = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Locale")) :: any
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Client")) :: any
local Lifts = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Lifts")) :: any

local player = Players.LocalPlayer

local function lang(): string
	local l = player:GetAttribute("Ski_Language")
	return if type(l) == "string" then l else Locale.Default
end
local function text(key: string, n: number?): string
	local s = Locale.get(key, lang())
	if n then
		s = string.gsub(s, "{n}", tostring(n))
	end
	return s
end

-- ProximityPrompt localisés (côté client uniquement).
local function localize(pad: Instance)
	local prompt = pad:FindFirstChildOfClass("ProximityPrompt")
	if prompt then
		prompt.ActionText = text("lift.board")
		local lift = Lifts.get(tostring(prompt:GetAttribute("LiftId")))
		if lift then
			prompt.ObjectText = text(lift.nameKey)
		end
	end
end
for _, pad in ipairs(CollectionService:GetTagged("LiftBoard")) do
	localize(pad)
end
CollectionService:GetInstanceAddedSignal("LiftBoard"):Connect(localize)

-- Bandeau d'attente
local gui = Instance.new("ScreenGui")
gui.Name = "LiftHud"
gui.ResetOnSpawn = false
gui.DisplayOrder = 20
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local frame = Instance.new("Frame")
frame.AnchorPoint = Vector2.new(0.5, 1)
frame.Position = UDim2.fromScale(0.5, 0.82)
frame.Size = UDim2.fromOffset(340, 56)
frame.BackgroundColor3 = Color3.fromRGB(18, 24, 36)
frame.BackgroundTransparency = 0.25
frame.BorderSizePixel = 0
frame.Parent = gui
Instance.new("UICorner").Parent = frame

local label = Instance.new("TextLabel")
label.BackgroundTransparency = 1
label.Size = UDim2.new(1, -120, 1, 0)
label.Position = UDim2.fromOffset(12, 0)
label.TextXAlignment = Enum.TextXAlignment.Left
label.Font = Enum.Font.GothamMedium
label.TextSize = 18
label.TextColor3 = Color3.fromRGB(240, 245, 250)
label.Parent = frame

local cancel = Instance.new("TextButton")
cancel.AnchorPoint = Vector2.new(1, 0.5)
cancel.Position = UDim2.new(1, -10, 0.5, 0)
cancel.Size = UDim2.fromOffset(96, 36)
cancel.BackgroundColor3 = Color3.fromRGB(200, 70, 60)
cancel.Font = Enum.Font.GothamBold
cancel.TextSize = 16
cancel.TextColor3 = Color3.new(1, 1, 1)
cancel.AutoButtonColor = true
cancel.Parent = frame
Instance.new("UICorner").Parent = cancel

task.spawn(function()
	local ok, remote = pcall(Remotes.get, Remotes.Names.LiftCancel)
	if not ok then
		return
	end
	cancel.Activated:Connect(function()
		(remote :: RemoteEvent):FireServer()
	end)
end)

RunService.Heartbeat:Connect(function()
	local boardAt = player:GetAttribute("LiftBoardAt")
	local status = player:GetAttribute("LiftStatus")
	local remaining = if type(boardAt) == "number" then boardAt - Workspace:GetServerTimeNow() else nil
	-- visible seulement pendant l'attente (le siège n'est pas encore parti)
	if remaining and remaining > 0 and status ~= "riding" then
		gui.Enabled = true
		label.Text = text("lift.hud.next", math.ceil(remaining))
		cancel.Text = text("lift.cancel.btn")
	else
		gui.Enabled = false
	end
end)
