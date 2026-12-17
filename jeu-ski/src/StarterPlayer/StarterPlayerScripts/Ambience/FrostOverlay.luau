-- FrostOverlay (client) : givre / buée discrète sur les bords de l'écran pendant une tempête (neige x vent).
-- Quatre Frames de bord avec un UIGradient (dégradé de transparence), aucun asset image : rien à fournir ni à téléverser.
-- Intensité fondue lentement (Frost.FadeSeconds). Désactivable : le contrôleur passe enabled = false pour la qualité 1,
-- « réduire les effets » et le réglage joueur weather_frost ; l'interface est alors détruite (aucun coût).
-- Purement visuel : les Frames ne captent aucun clic (Active = false, pas de texte), l'ordre d'affichage est sous l'interface.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.Ambiences)
local AmbienceCore = require(ReplicatedStorage.Shared.AmbienceCore)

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

-- target 0..1 (AmbienceCore.frostLevel) ; dt secondes depuis le dernier appel ; enabled = givre autorisé.
function FrostOverlay.update(target: number, dt: number, enabled: boolean)
	if not enabled then
		level = 0
		if gui then
			destroy()
		end
		return
	end
	level = AmbienceCore.fadeVolume(level, target, dt, Config.Frost.FadeSeconds)
	if level <= 0.002 then
		if gui then
			destroy() -- rien à montrer : pas d'instance conservée
		end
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

function FrostOverlay.stop()
	level = 0
	destroy()
end

return FrostOverlay
