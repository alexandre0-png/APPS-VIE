-- UIController/Theme : couleurs, polices et images du kit d'interface « Hiver » (glace + neige).
-- Les images (Config/UIAssets) sont précontrôlées en arrière-plan ; une image en échec est remplacée par un cadre uni arrondi
-- (repli propre, jamais d'écran vide). Les couleurs historiques (Theme.c) restent disponibles pour les écrans non encore refaits.
local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UI = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UI"))
local UIAssets = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UIAssets"))
local failed: { [string]: boolean } = {}
-- Icônes d'emplacement d'équipement (rendus Blender 3D, module généré Config/SlotIcons) : facultatives, repli sur le nom.
local okSlots, SlotIcons = pcall(function()
	return require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("SlotIcons"))
end)
local slotImages: { [string]: string } = if okSlots and type(SlotIcons) == "table" and type(SlotIcons.Images) == "table" then SlotIcons.Images else {}
-- Visuels de présentation (rendus Blender : fonds, bannières) : module généré, facultatif (repli si absent).
local okArt, ArtAssets = pcall(function()
	return require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("ArtAssets"))
end)
local artImages: { [string]: string } = if okArt and type(ArtAssets) == "table" and type(ArtAssets.Images) == "table" then ArtAssets.Images else {}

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

-- Visuel de présentation (rbxassetid://…) ou nil : fonds d'accueil/chargement, bannières d'écrans.
function Theme.art(name: string): string?
	local id = artImages[name]
	return if type(id) == "string" and id ~= "" and not failed[id] then id else nil
end

-- Icône d'un emplacement (id de Config/Items.Slots) ou nil : image absente, inconnue ou en échec.
function Theme.slotIcon(slotId: any): string?
	local id = if type(slotId) == "string" then slotImages[slotId] else nil
	return if type(id) == "string" and id ~= "" and not failed[id] then id else nil
end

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
local pending: { [Instance]: () -> () } = setmetatable({}, { __mode = "k" }) :: any
local preloadStarted = false

function Theme.isFailed(name: string): boolean
	return failed[Theme.image(name)] == true
end

-- Enregistre un élément image par identifiant de contenu : `fallback` est appelé si son image échoue (maintenant ou après le préchargement).
-- L'entrée est retirée quand l'instance est détruite (pas de fuite lors des reconstructions d'interface).
function Theme.trackId(inst: Instance, contentId: string, fallback: () -> ())
	if failed[contentId] then
		fallback()
		return
	end
	pending[inst] = function()
		if failed[contentId] then
			fallback()
		end
	end
	inst.Destroying:Once(function()
		pending[inst] = nil
	end)
end

-- Même chose par nom d'image du kit.
function Theme.track(inst: Instance, name: string, fallback: () -> ())
	Theme.trackId(inst, Theme.image(name), fallback)
end

-- Lance le préchargement une seule fois, en tâche de fond. Mémoire : seules les images du kit (déjà préchargées par l'écran de chargement) le
-- sont tout de suite ; les ~70 visuels de présentation (Config/ArtAssets) et icônes d'emplacements (Config/SlotIcons) arrivent plus tard, par
-- petits lots espacés (pas de PreloadAsync de masse au démarrage). Une image jamais préchargée se charge à son premier affichage.
local LATE_START = 30 -- s après le démarrage de l'interface
local LATE_BATCH = 6 -- images par lot
local LATE_GAP = 2 -- s entre deux lots

local function recheckPending()
	for inst, check in pending do
		if inst.Parent then
			check()
		end
	end
end

local function preloadBatch(ids: { string })
	local ok = pcall(function()
		ContentProvider:PreloadAsync(ids, function(contentId: string, status: Enum.AssetFetchStatus)
			if status == Enum.AssetFetchStatus.Failure or status == Enum.AssetFetchStatus.TimedOut then
				failed[contentId] = true
			end
		end)
	end)
	if ok then
		recheckPending()
	end
end

function Theme.preload()
	if preloadStarted then
		return
	end
	preloadStarted = true
	local kit = {}
	for name in UIAssets.Images do
		table.insert(kit, Theme.image(name))
	end
	local late = {}
	for _, id in artImages do
		table.insert(late, id)
	end
	for _, id in slotImages do
		table.insert(late, id)
	end
	task.spawn(function()
		preloadBatch(kit)
		task.wait(LATE_START)
		for first = 1, #late, LATE_BATCH do
			preloadBatch(table.move(late, first, math.min(first + LATE_BATCH - 1, #late), 1, {}))
			task.wait(LATE_GAP)
		end
	end)
end

-- Couleur de difficulté d'une piste (config).
function Theme.difficultyColor(difficulty: string): Color3
	local d = UI.Difficulty[difficulty]
	return if d then rgb(d.color) else Theme.c.TextDim
end

return Theme
