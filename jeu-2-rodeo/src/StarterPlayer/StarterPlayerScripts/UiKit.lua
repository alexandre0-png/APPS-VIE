-- UiKit : briques d'interface communes du client (police, couleurs, contour, coins arrondis, etiquettes, boutons).
-- Habillage seul : aucune regle de jeu ici. Partage par WildRushClient et ses ecrans (ReviveUI, EndScreenUI, HubPanel...).
-- Regles de lisibilite (sortie) : cibles tactiles >= 44 px (MIN_TOUCH), texte mis a l'echelle jamais sous 14 px (MIN_TEXT).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Theme = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("Theme"))

local UiKit = {}

UiKit.MIN_TOUCH = 44
UiKit.MIN_TEXT = 14

UiKit.FONT = (function()
	local ok, font = pcall(function()
		return Enum.Font[Theme.Font]
	end)
	return ok and font or Enum.Font.GothamBold
end)()

function UiKit.rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end

UiKit.WHITE = UiKit.rgb(Theme.Palette.White)
UiKit.DARK = UiKit.rgb(Theme.Palette.Outline)

function UiKit.styleText(obj)
	obj.Font = UiKit.FONT
	obj.TextStrokeColor3 = UiKit.DARK
	obj.TextStrokeTransparency = Theme.TextStrokeTransparency
end

function UiKit.round(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
	return corner
end

function UiKit.stroke(instance, thickness, color)
	local s = Instance.new("UIStroke")
	s.Color = color or UiKit.DARK
	s.Thickness = thickness or 2
	s.Parent = instance
	return s
end

-- Texte mis a l'echelle, borne : jamais sous MIN_TEXT (lisible sur telephone), jamais enorme.
function UiKit.limitText(obj, minSize, maxSize)
	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize = minSize or UiKit.MIN_TEXT
	limit.MaxTextSize = maxSize or 40
	limit.Parent = obj
	return limit
end

-- Etiquette sur fond sombre arrondi (texte blanc a contour).
function UiKit.label(parent, name, text, position, size)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Text = text
	label.Position = position
	label.Size = size
	label.BackgroundColor3 = UiKit.DARK
	label.BackgroundTransparency = 0.15
	label.TextColor3 = UiKit.WHITE
	label.TextScaled = true
	UiKit.styleText(label)
	UiKit.limitText(label)
	label.Parent = parent
	UiKit.round(label, 12)
	return label
end

-- Texte de HUD sans cadre : contour noir de 2 px, taille fixe (donnee par HudLayout).
function UiKit.hudText(parent, name, text, align)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Text = text
	label.BackgroundTransparency = 1
	label.TextColor3 = UiKit.WHITE
	label.TextScaled = false
	label.TextXAlignment = align or Enum.TextXAlignment.Left
	label.Font = UiKit.FONT
	label.TextStrokeTransparency = 1
	label.Active = false
	UiKit.stroke(label, 2)
	label.Parent = parent
	return label
end

function UiKit.button(parent, name, text, position, size, color)
	local button = Instance.new("TextButton")
	button.Name = name
	button.Text = text
	button.Position = position
	button.Size = size
	button.BackgroundColor3 = color or UiKit.rgb(Theme.Button.Green)
	button.TextColor3 = UiKit.WHITE
	button.TextScaled = true
	UiKit.styleText(button)
	UiKit.limitText(button)
	button.AutoButtonColor = true
	button.Parent = parent
	UiKit.round(button, 14)
	return button
end

return UiKit
