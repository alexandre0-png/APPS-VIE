-- FrostOverlay (client) : givre / buée discrète sur les bords de l'écran pendant une tempête (neige x vent).
-- Quatre Frames de bord avec un UIGradient (dégradé de transparence), aucun asset image : rien à fournir ni à téléverser.
-- Intensité fondue lentement (Frost.FadeSeconds). Désactivable : le contrôleur passe enabled = false pour la qualité 1,
-- « réduire les effets » et le réglage joueur weather_frost ; l'interface est alors détruite (aucun coût).
-- Purement visuel : les Frames ne captent aucun clic (Active = false, pas de texte), l'ordre d'affichage est sous l'interface.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Ambiences"))
local AmbienceCore = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AmbienceCore"))

local FrostOverlay = {}

local gui: ScreenGui? = nil
local edges: { Frame } = {}
local level = 0 -- niveau affiché 0..1
local shownOpacity = -1

-- Bord, rotation du dégradé (0 = gauche -> droite) : le dégradé part toujours du bord de l'écran vers l'intérieur.
local EDGES = {
	{ name = "Top", rotation = 90, position = UDim2.fromScale(0, 0), anchor = Vector2.new(0, 0), horizontal = true },
	{ name = "Bottom", rotation = 270, position = UDim2.fromScale(0, 1), anchor = Vector2.new(0, 1), horizontal = true },
	{ name = "Left", rotation = 0, position = UDim2.fromScale(0, 0), anchor = Vector2.new(0, 0), horizontal = false },
	{ name = "Right", rotation = 180, position = UDim2.fromScale(1, 0), anchor = Vector2.new(1, 0), horizontal = false },
}

local function build(): boolean
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return false
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = "Ski_Frost"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = -10
	screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local c = Config.Frost.Color
	local fraction = Config.Frost.EdgeFraction
	local sequence = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.5, 0.65),
		NumberSequenceKeypoint.new(1, 1),
	})
	for _, e in EDGES do
		local f = Instance.new("Frame")
		f.Name = e.name
		f.Active = false
		f.BorderSizePixel = 0
		f.BackgroundColor3 = Color3.fromRGB(c[1], c[2], c[3])
		f.BackgroundTransparency = 1
		f.AnchorPoint = e.anchor
		f.Position = e.position
		f.Size = if e.horizontal then UDim2.fromScale(1, fraction) else UDim2.fromScale(fraction * 0.6, 1)
		local g = Instance.new("UIGradient")
		g.Rotation = e.rotation
		g.Transparency = sequence
		g.Parent = f
		f.Parent = screen
		table.insert(edges, f)
	end
	screen.Parent = playerGui
	gui = screen
	shownOpacity = -1
	return true
end

local function destroy()
	if gui then
		gui:Destroy()
		gui = nil
	end
	table.clear(edges)
	shownOpacity = -1
end

local RunService = game:GetService("RunService")
local target = 0
local fadeConnection: RBXScriptConnection? = nil

local function stopFade()
	if fadeConnection then
		fadeConnection:Disconnect()
		fadeConnection = nil
	end
end

local function applyOpacity()
	if level <= 0.002 and target <= 0.002 then
		level = 0
		destroy() -- rien à montrer : pas d'instance conservée
		return
	end
	if not gui and not build() then
		return
	end
	local opacity = math.floor((1 - level * Config.Frost.MaxOpacity) * 100 + 0.5) / 100
	if opacity ~= shownOpacity then
		shownOpacity = opacity
		for _, f in edges do
			f.BackgroundTransparency = opacity
		end
	end
end

-- Fondu fluide image par image, seulement tant que le niveau n'a pas rejoint sa cible (aucune allocation).
local function fadeStep(dt: number)
	level = AmbienceCore.fadeVolume(level, target, dt, Config.Frost.FadeSeconds)
	applyOpacity()
	if level == target then
		stopFade()
	end
end

-- targetLevel 0..1 (AmbienceCore.frostLevel), calculé à bas débit par le contrôleur ; enabled = givre autorisé.
function FrostOverlay.update(targetLevel: number, _dt: number?, enabled: boolean)
	if not enabled then
		target, level = 0, 0
		stopFade()
		destroy()
		return
	end
	target = math.clamp(if targetLevel == targetLevel then targetLevel else 0, 0, 1)
	if level ~= target and not fadeConnection then
		fadeConnection = RunService.Heartbeat:Connect(fadeStep)
	end
end

function FrostOverlay.stop()
	level, target = 0, 0
	stopFade()
	destroy()
end

return FrostOverlay
