-- UIController/Theme : couleurs, polices et images du kit d'interface « Hiver » (glace + neige).
-- Les images (Config/UIAssets) sont précontrôlées en arrière-plan ; une image en échec est remplacée par un cadre uni arrondi
-- (repli propre, jamais d'écran vide). Les couleurs historiques (Theme.c) restent disponibles pour les écrans non encore refaits.
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UI = require(ReplicatedStorage.Config.UI)
local UIAssets = require(ReplicatedStorage.Config.UIAssets)

local Theme = {}

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

Theme.rgb = rgb
Theme.c = {}
for name, value in UI.Theme do
	Theme.c[name] = rgb(value)
end

-- Palette du kit (texte blanc contouré bleu nuit sur glace, texte bleu sur cartes claires).
Theme.p = {}
for name, value in UIAssets.Palette do
	Theme.p[name] = rgb(value)
end

-- Polices : BuilderSans pour le texte courant, FredokaOne (arrondie, épaisse) pour titres et chiffres.
Theme.fontRegular = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium)
Theme.fontBold = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold)
Theme.fontExtra = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
Theme.fontTitle = Font.new("rbxasset://fonts/families/" .. UIAssets.Fonts.title .. ".json", Enum.FontWeight.Regular)
Theme.fontNumber = Font.new("rbxasset://fonts/families/" .. UIAssets.Fonts.number .. ".json", Enum.FontWeight.Regular)

-- Police d'un style de texte : "title" | "number" (FredokaOne), "extrabold" (BuilderSans ExtraBold), "body" (BuilderSans Medium).
function Theme.fontFor(key: string): Font
	if key == "title" then
		return Theme.fontTitle
	elseif key == "number" then
		return Theme.fontNumber
	elseif key == "extrabold" then
		return Theme.fontExtra
	end
	return Theme.fontRegular
end

-- Style de texte centralisé (Config/UI.Typography.Styles) ou nil.
function Theme.textStyle(name: string?): any
	return if name then UI.Typography.Styles[name] else nil
end

-- Séquence verticale haut -> bas d'un dégradé de style ({ {r,g,b}, {r,g,b} }).
function Theme.gradient(colors: { { number } }): ColorSequence
	return ColorSequence.new(rgb(colors[1]), rgb(colors[2]))
end

-- Définition d'une image du kit (id, size, slice, padTop, pressedOffset) ou nil.
function Theme.def(name: string): any
	return UIAssets.Images[name]
end

function Theme.image(name: string): string
	local def = UIAssets.Images[name]
	return if def then "rbxassetid://" .. tostring(def.id) else ""
end

-- Icônes en rendu 3D aux couleurs propres : jamais teintées (ImageColor3 reste blanc).
Theme.untinted = { icon_crown = true, icon_coin = true }

-- Couleur du cadre de repli quand l'image d'un élément est indisponible.
local FALLBACK = {
	{ "panel_ice", Color3.fromRGB(62, 128, 205) },
	{ "panel_frost", Color3.fromRGB(214, 232, 248) },
	{ "panel_dark", Color3.fromRGB(18, 44, 96) },
	{ "toast", Color3.fromRGB(40, 92, 165) },
	{ "title_bar", Color3.fromRGB(62, 132, 212) },
	{ "button_gold", Color3.fromRGB(240, 190, 60) },
	{ "button_red", Color3.fromRGB(200, 70, 80) },
	{ "button_", Color3.fromRGB(70, 140, 215) },
	{ "tab_on", Color3.fromRGB(122, 192, 250) },
	{ "tab_off", Color3.fromRGB(80, 140, 210) },
	{ "input", Color3.fromRGB(225, 240, 252) },
	{ "bar_track", Color3.fromRGB(14, 38, 84) },
	{ "bar_fill_gold", Color3.fromRGB(255, 204, 80) },
	{ "bar_fill_red", Color3.fromRGB(214, 62, 72) },
	{ "bar_fill", Color3.fromRGB(90, 182, 242) },
	{ "round", Color3.fromRGB(70, 140, 215) },
	{ "toggle_on", Color3.fromRGB(90, 182, 242) },
	{ "toggle_off", Color3.fromRGB(14, 38, 84) },
}

function Theme.fallbackColor(name: string): Color3
	for _, entry in FALLBACK do
		if string.sub(name, 1, #entry[1]) == entry[1] then
			return entry[2]
		end
	end
	return Theme.p.iceBottom
end

-- Luminance perçue 0..1 (décide du contour de texte).
function Theme.luminance(color: Color3): number
	return 0.299 * color.R + 0.587 * color.G + 0.114 * color.B
end

----------------------------------------------------------------------------------------------------
-- Préchargement non bloquant + repli des images en échec.
local failed: { [string]: boolean } = {}
local pending: { [Instance]: () -> () } = setmetatable({}, { __mode = "k" }) :: any
local preloadStarted = false

function Theme.isFailed(name: string): boolean
	return failed[Theme.image(name)] == true
end

-- Enregistre un élément image : `fallback` est appelé si son image échoue (maintenant ou après le préchargement).
function Theme.track(inst: Instance, name: string, fallback: () -> ())
	if failed[Theme.image(name)] then
		fallback()
		return
	end
	pending[inst] = function()
		if failed[Theme.image(name)] then
			fallback()
		end
	end
	-- La fermeture capture `fallback` (donc l'instance) : retirer l'entrée à la destruction évite de retenir les vues reconstruites.
	inst.Destroying:Connect(function()
		pending[inst] = nil
	end)
end

-- Lance le préchargement une seule fois, en tâche de fond.
function Theme.preload()
	if preloadStarted then
		return
	end
	preloadStarted = true
	local ids = {}
	for name in UIAssets.Images do
		table.insert(ids, Theme.image(name))
	end
	task.spawn(function()
		local ok = pcall(function()
			ContentProvider:PreloadAsync(ids, function(contentId: string, status: Enum.AssetFetchStatus)
				if status == Enum.AssetFetchStatus.Failure or status == Enum.AssetFetchStatus.TimedOut then
					failed[contentId] = true
				end
			end)
		end)
		if not ok then
			return
		end
		for inst, check in pending do
			if inst.Parent then
				check()
			end
		end
	end)
end

-- Couleur de difficulté d'une piste (config).
function Theme.difficultyColor(difficulty: string): Color3
	local d = UI.Difficulty[difficulty]
	return if d then rgb(d.color) else Theme.c.TextDim
end

return Theme
