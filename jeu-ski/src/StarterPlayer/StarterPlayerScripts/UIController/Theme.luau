-- UIController/Theme : couleurs, polices et conversion depuis Config/UI.Theme.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UI = require(ReplicatedStorage.Config.UI)

local Theme = {}

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

Theme.rgb = rgb
Theme.c = {}
for name, value in UI.Theme do
	Theme.c[name] = rgb(value)
end

Theme.fontRegular = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Medium)
Theme.fontBold = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)

-- Couleur de difficulté d'une piste (config).
function Theme.difficultyColor(difficulty: string): Color3
	local d = UI.Difficulty[difficulty]
	return if d then rgb(d.color) else Theme.c.TextDim
end

return Theme
