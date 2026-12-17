-- LocalScript : StarterPlayer/StarterPlayerScripts/ProtectionsUi (LOT 22 : boutique des protections de la base)
-- Ouverture : menu de la base (ligne « Protections de la base » de Client.client.lua, via l'événement local ReplicatedStorage.OpenProtections) ou invite locale
-- « Protections » sur le comptoir de sécurité du marché (tag ProtShop ; REFONTE V3, le panneau de la base n'est plus qu'un état). AFFICHAGE SEULEMENT : l'état vient des attributs du joueur publiés
-- par le serveur (Defense.view) ; chaque bouton envoie une intention (protBuy, protRobux, protRepair) que le serveur revalide entièrement.
-- Aperçu de chaque protection dans un ViewportFrame (petit modèle en Parts) + icône PNG de Config.ICONS si elle est publiée. Souris, tactile, manette (sélection
-- automatique du premier bouton, B / Échap pour fermer). Ajuste aussi la barre de maintien des invites « Voler l'œuf » d'une base protégée (attribut ProtHold).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Defense = require(Shared:WaitForChild("Defense"))
local UiStyle = require(Shared:WaitForChild("UiStyle"))
local RAction = ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Action")

local C = Config.PROTECTIONS
local COL = UiStyle.palette(Color3)
local UI = { open = false, rows = {} }

---------------------------------------------------------------- Barre de maintien du vol (invites des bases protégées)
-- Client.client.lua règle HoldDuration au temps de base ; on ajoute ProtHold par-dessus, sans jamais l'ajouter deux fois.
local holdBase = setmetatable({}, { __mode = "k" }) -- [invite] = { base, set }
local function fixHold(pr)
	local extra = pr:GetAttribute("ProtHold")
	local cur = pr.HoldDuration
	local rec = holdBase[pr]
	if rec and math.abs(cur - rec.set) > 1e-3 then
		rec = nil -- quelqu'un d'autre a reposé le temps de base
	end
	local base = rec and rec.base or cur
	if type(extra) ~= "number" or extra <= 0 then
		if rec then
			holdBase[pr] = nil
			pr.HoldDuration = base
		end
		return
	end
	local v = base + extra
	holdBase[pr] = { base = base, set = v }
	if math.abs(cur - v) > 1e-3 then
		pr.HoldDuration = v
	end
end
local function watchPrompt(pr)
	if not pr:IsA("ProximityPrompt") then
		return
	end
	pr:GetPropertyChangedSignal("HoldDuration"):Connect(function()
		fixHold(pr)
	end)
	pr:GetAttributeChangedSignal("ProtHold"):Connect(function()
		fixHold(pr)
	end)
	fixHold(pr)
end
for _, pr in ipairs(CollectionService:GetTagged("StealPrompt")) do
	watchPrompt(pr)
end
CollectionService:GetInstanceAddedSignal("StealPrompt"):Connect(watchPrompt)

---------------------------------------------------------------- Aperçus 3D (ViewportFrame)
local function vpPart(parent, size, pos, color, material, shape)
	local p = Instance.new("Part")
	p.Anchored = true
	p.Size = size
	p.CFrame = CFrame.new(pos)
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end
local WOOD, METAL, RED = Color3.fromRGB(139, 98, 60), Color3.fromRGB(96, 100, 112), Color3.fromRGB(255, 60, 60)
local PREVIEW = {
	fence = function(m)
		for _, x in ipairs({ -2, 0, 2 }) do
			vpPart(m, Vector3.new(0.4, 2.4, 0.4), Vector3.new(x, 1.2, 0), WOOD, Enum.Material.Wood)
		end
		for _, y in ipairs({ 0.8, 1.7 }) do
			vpPart(m, Vector3.new(4.8, 0.3, 0.25), Vector3.new(0, y, 0), WOOD, Enum.Material.Wood)
		end
	end,
	door = function(m)
		vpPart(m, Vector3.new(0.7, 3.4, 0.7), Vector3.new(-1.6, 1.7, 0), METAL, Enum.Material.Metal)
		vpPart(m, Vector3.new(0.7, 3.4, 0.7), Vector3.new(1.6, 1.7, 0), METAL, Enum.Material.Metal)
		vpPart(m, Vector3.new(4, 0.6, 0.8), Vector3.new(0, 3.5, 0), METAL, Enum.Material.Metal)
		vpPart(m, Vector3.new(2.4, 2.8, 0.25), Vector3.new(0, 1.4, 0), WOOD, Enum.Material.WoodPlanks)
	end,
	alarm = function(m)
		vpPart(m, Vector3.new(1.4, 2.6, 1.4), Vector3.new(0, 1.3, 0), METAL, Enum.Material.Metal)
		vpPart(m, Vector3.new(1.6, 1.6, 1.6), Vector3.new(0, 3.2, 0), RED, Enum.Material.Neon, Enum.PartType.Ball)
	end,
	camera = function(m)
		vpPart(m, Vector3.new(0.4, 3, 0.4), Vector3.new(0, 1.5, 0), METAL, Enum.Material.Metal)
		vpPart(m, Vector3.new(1.4, 1, 2.2), Vector3.new(0, 3.2, 0), Color3.fromRGB(40, 42, 50), Enum.Material.Metal)
		vpPart(m, Vector3.new(0.7, 0.7, 0.7), Vector3.new(0, 3.2, -1.2), RED, Enum.Material.Neon, Enum.PartType.Ball)
	end,
	laser = function(m)
		vpPart(m, Vector3.new(0.5, 3.4, 0.5), Vector3.new(-2, 1.7, 0), METAL, Enum.Material.Metal)
		vpPart(m, Vector3.new(0.5, 3.4, 0.5), Vector3.new(2, 1.7, 0), METAL, Enum.Material.Metal)
		for _, y in ipairs({ 0.9, 1.8, 2.7 }) do
			vpPart(m, Vector3.new(4, 0.12, 0.12), Vector3.new(0, y, 0), RED, Enum.Material.Neon)
		end
	end,
	efence = function(m)
		for _, x in ipairs({ -2, 0, 2 }) do
			vpPart(m, Vector3.new(0.4, 2.6, 0.4), Vector3.new(x, 1.3, 0), METAL, Enum.Material.Metal)
			vpPart(m, Vector3.new(0.6, 0.6, 0.6), Vector3.new(x, 2.8, 0), Color3.fromRGB(90, 200, 255), Enum.Material.Neon, Enum.PartType.Ball)
		end
		vpPart(m, Vector3.new(4.4, 0.1, 0.1), Vector3.new(0, 2, 0), Color3.fromRGB(90, 200, 255), Enum.Material.Neon)
	end,
	guard = function(m)
		vpPart(m, Vector3.new(1.2, 1.4, 0.7), Vector3.new(0, 0.7, 0), Color3.fromRGB(40, 50, 90))
		vpPart(m, Vector3.new(1.6, 1.6, 0.9), Vector3.new(0, 2.2, 0), Color3.fromRGB(60, 80, 160))
		vpPart(m, Vector3.new(1.1, 1.1, 1.1), Vector3.new(0, 3.5, 0), Color3.fromRGB(240, 200, 160), nil, Enum.PartType.Ball)
		vpPart(m, Vector3.new(1.3, 0.45, 1.3), Vector3.new(0, 4.1, 0), Color3.fromRGB(190, 190, 205), Enum.Material.Metal)
	end,
}
local function preview(parent, key)
	local vp = Instance.new("ViewportFrame")
	vp.Name = "Preview"
	vp.Size = UDim2.fromOffset(64, 64)
	vp.Position = UDim2.fromOffset(8, 8)
	vp.BackgroundColor3 = COL.pill
	vp.BorderSizePixel = 0
	vp.Ambient = Color3.fromRGB(200, 200, 200)
	vp.LightColor = Color3.fromRGB(255, 255, 255)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, UiStyle.RADIUS.icon)
	corner.Parent = vp
	local model = Instance.new("Model")
	if PREVIEW[key] then
		PREVIEW[key](model)
	end
	model.Parent = vp
	local cam = Instance.new("Camera")
	cam.FieldOfView = 40
	cam.CFrame = CFrame.lookAt(Vector3.new(5, 4.5, -8), Vector3.new(0, 1.8, 0))
	cam.Parent = vp
	vp.CurrentCamera = cam
	vp.Parent = parent
	-- icône PNG (Config.ICONS) publiée par le serveur, en pastille dans le coin de l'aperçu
	local icons = ReplicatedStorage:FindFirstChild("Icons")
	local url = icons and UiStyle.icon(Config, C.kinds[key].icon) and icons:GetAttribute(C.kinds[key].icon)
	if type(url) == "string" and url ~= "" then
		local img = Instance.new("ImageLabel")
		img.Size = UDim2.fromOffset(22, 22)
		img.Position = UDim2.new(1, -24, 1, -24)
		img.BackgroundTransparency = 1
		img.Image = url
		img.Parent = vp
	end
	return vp
end

---------------------------------------------------------------- Panneau
local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function corner(o, r)
	make("UICorner", { CornerRadius = UDim.new(0, r) }, o)
end

local gui = make("ScreenGui", { Name = "ProtectionsGui", ResetOnSpawn = false, IgnoreGuiInset = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 6, Enabled = false }, player:WaitForChild("PlayerGui"))
local frame = make("Frame", { Name = "Panel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(560, 470), BackgroundColor3 = COL.bg, BorderSizePixel = 0 }, gui)
corner(frame, UiStyle.RADIUS.panel)
make("UIStroke", { Color = COL.yellow, Thickness = UiStyle.STROKE.panel }, frame)
local scale = make("UIScale", { Scale = 1 }, frame)
make("TextLabel", { Name = "Title", BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 10), Size = UDim2.new(1, -70, 0, 28), Font = UiStyle.font(Enum, "title"), TextSize = UiStyle.TEXT.title, TextColor3 = COL.yellow, TextXAlignment = Enum.TextXAlignment.Left, Text = "Protections de la base" }, frame)
local sub = make("TextLabel", { Name = "Sub", BackgroundTransparency = 1, Position = UDim2.fromOffset(16, 40), Size = UDim2.new(1, -70, 0, 34), Font = UiStyle.font(Enum, "desc"), TextSize = UiStyle.TEXT.desc, TextColor3 = COL.muted, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = "" }, frame)
UiStyle.fit(Instance, sub, UiStyle.TEXT.desc, 9) -- polish : les deux phrases d'aide débordaient sur la liste
-- refonte v3 : même croix de fermeture que le menu principal (44 x 44 px, ✕, coin rond, à 10 px du bord)
local closeBtn = make("TextButton", { Name = "Close", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 4), Size = UDim2.fromOffset(UiStyle.CLOSE, UiStyle.CLOSE), BackgroundColor3 = COL.red, TextColor3 = COL.dark, Font = UiStyle.font(Enum, "body"), TextSize = 18, Text = "✕", AutoButtonColor = true }, frame)
corner(closeBtn, UiStyle.CLOSE / 2)
-- retours Studio 4 : même langage visuel que les menus v4 (UiKit) : cadre de fenêtre en dégradé, liseré d'accent (couveuse / défense : cyan), croix dessinée
pcall(function()
	local Kit = require(script.Parent:WaitForChild("UiKit", 5))
	Kit.identity(frame, "protections", { headH = 40, ruleY = 40 }) -- refonte v5 : identité « remparts » (créneaux, coins francs, damier)
	Kit.watch(frame, "protections")
	if Kit.icon(closeBtn, "cross", 22, { position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5), tint = { 30, 30, 40 }, name = "CloseIcon" }) then
		closeBtn.Text = "" -- « ✕ » s'affichait « ▯ »
	end
end)
local list = make("ScrollingFrame", { Name = "List", Position = UDim2.fromOffset(12, 80), Size = UDim2.new(1, -24, 1, -102), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 8, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, Selectable = false }, frame) -- polish : 10 px de plus en bas, la ligne d'aide ne recouvre plus la liste
make("UIListLayout", { Padding = UDim.new(0, UiStyle.SPACING.sm), SortOrder = Enum.SortOrder.LayoutOrder }, list)

local function fitScreen()
	local cam = workspace.CurrentCamera
	local vs = cam and cam.ViewportSize or Vector2.new(1280, 720)
	scale.Scale = math.clamp(math.min((vs.X - 24) / 560, (vs.Y - 40) / 470), 0.45, 1.15) -- téléphone : le panneau entier reste visible (<= 88 % de la hauteur, refonte v3), gouttière 12 px
end

local function attr(k, d)
	local v = player:GetAttribute(k)
	return type(v) == "number" and v or d
end
-- Profil reconstruit depuis les attributs (affichage des états des boutons seulement ; le serveur décide).
local function viewProt()
	local p = { lv = {}, wear = {}, rb = {}, day = os.time() // 86400, rn = C.robuxPerDay - attr("ProtRobuxLeft", C.robuxPerDay) }
	for _, key in ipairs(Defense.ORDER) do
		p.lv[key] = attr("ProtLv_" .. key, 0)
		p.wear[key] = attr("ProtWear_" .. key, 0)
		p.rb[key] = attr("ProtRb_" .. key, 0)
	end
	return p
end

local function button(parent, text, color, x, w, onClick, enabled)
	local b = make("TextButton", { Size = UDim2.fromOffset(w, 44), Position = UDim2.new(0, x, 1, -50), -- lot 26 (P4-6) : 44 px (était 30)
 BackgroundColor3 = enabled and color or COL.dis, TextColor3 = enabled and COL.dark or COL.disText, Font = UiStyle.font(Enum, "body"), TextSize = UiStyle.TEXT.button, TextScaled = false, Text = text, AutoButtonColor = enabled, Selectable = true }, parent)
	corner(b, UiStyle.RADIUS.button)
	b.Activated:Connect(function()
		onClick(enabled)
	end)
	return b
end

local toastLabel = make("TextLabel", { Name = "Hint", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -4), Size = UDim2.new(1, -24, 0, 0), BackgroundTransparency = 1, Font = UiStyle.font(Enum, "desc"), TextSize = UiStyle.TEXT.small, TextColor3 = COL.muted, Text = "" }, frame)
UiStyle.fit(Instance, toastLabel, UiStyle.TEXT.small, 8)
local function hint(t)
	toastLabel.Size = UDim2.new(1, -24, 0, t ~= "" and 16 or 0)
	toastLabel.Text = t
end

local function render()
	for _, r in ipairs(UI.rows) do
		r:Destroy()
	end
	UI.rows = {}
	local p = viewProt()
	local houseLv = attr("ProtHouse", 1)
	local coins = attr("Coins", 0)
	sub.Text = "Niveaux installés : " .. attr("ProtPoints", 0) .. "/" .. attr("ProtMax", C.points[1]) .. " (maison niveau " .. houseLv .. ") · achats Robux restants aujourd'hui : " .. attr("ProtRobuxLeft", C.robuxPerDay)
		.. "\nUne protection retarde ou décourage un voleur, sans jamais rendre le vol impossible. Le niveau 3 s'achète en pièces seulement."
	local first
	for i, key in ipairs(Defense.ORDER) do
		local k = C.kinds[key]
		local n = p.lv[key]
		local row = make("Frame", { Name = "Row_" .. key, LayoutOrder = i, Size = UDim2.new(1, -10, 0, 128), BackgroundColor3 = COL.panel, BorderSizePixel = 0 }, list)
		corner(row, UiStyle.RADIUS.card)
		UI.rows[#UI.rows + 1] = row
		preview(row, key)
		make("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(82, 6), Size = UDim2.new(1, -90, 0, 20), Font = UiStyle.font(Enum, "body"), TextSize = UiStyle.TEXT.rowTitle, TextColor3 = COL.text, TextXAlignment = Enum.TextXAlignment.Left, Text = k.name .. " · niveau " .. n .. "/" .. C.maxLevel }, row)
		local nxt = math.min(C.maxLevel, n + 1)
		local desc = k.desc .. "\n" .. (n > 0 and ("Actuel : " .. Defense.effectText(Config, key, n) .. ". ") or "") .. (n < C.maxLevel and ("Niveau " .. nxt .. " : " .. Defense.effectText(Config, key, nxt) .. " (maison niv. " .. k.house[nxt] .. ")") or "Niveau maximum.")
		make("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(82, 26), Size = UDim2.new(1, -90, 0, 44), Font = UiStyle.font(Enum, "desc"), TextSize = UiStyle.TEXT.small, TextColor3 = COL.muted, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = desc }, row)
		if n > 0 then -- usure
			local wmax = math.max(1, attr("ProtWearMax_" .. key, n * C.wearPerLevel))
			local w = attr("ProtWear_" .. key, wmax)
			local bar = make("Frame", { Position = UDim2.fromOffset(8, 76), Size = UDim2.fromOffset(64, 6), BackgroundColor3 = COL.pill, BorderSizePixel = 0 }, row)
			corner(bar, 3)
			local fill = make("Frame", { Size = UDim2.fromScale(math.clamp(w / wmax, 0, 1), 1), BackgroundColor3 = w > 0 and COL.green or COL.red, BorderSizePixel = 0 }, bar)
			corner(fill, 3)
			if w <= 0 then
				make("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(4, 82), Size = UDim2.fromOffset(72, 14), Font = UiStyle.font(Enum, "desc"), TextSize = UiStyle.TEXT.small, TextColor3 = COL.red, Text = "Usée (x0,5)" }, row)
			end
		end
		local okC, whyC = Defense.canBuy(Config, p, nil, key, "coins", { coins = coins, house = houseLv, day = p.day })
		local cText = n >= C.maxLevel and "Maximum" or ("Pièces : " .. Config.fmt(k.coins[nxt]))
		local b1 = button(row, cText, COL.yellow, 82, 150, function(en)
			if en then
				RAction:FireServer("protBuy", { key = key })
			else
				hint(Defense.refusal(Config, whyC, key, p, nil, houseLv))
			end
		end, okC)
		first = first or (okC and b1 or nil)
		local def = Config.PROTECTION_PRODUCTS[k.product]
		local okR, whyR = Defense.canBuy(Config, p, nil, key, "robux", { house = houseLv, day = p.day, purchasable = type(def) == "table" and Config.purchasable(def) })
		local rText = (type(def) == "table" and Config.purchasable(def)) and ("Robux : R$ " .. k.robux) or "Robux : bientôt"
		button(row, rText, COL.green, 238, 140, function(en)
			if en then
				RAction:FireServer("protRobux", { key = key })
			else
				hint(Defense.refusal(Config, whyR, key, p, nil, houseLv))
			end
		end, okR)
		local rep = attr("ProtRepair_" .. key, 0)
		if rep > 0 then
			local b3 = button(row, "Entretien : " .. Config.fmt(rep), COL.yellow, 384, 120, function(en)
				if en then
					RAction:FireServer("protRepair", { key = key })
				else
					hint(string.format(Defense.MSG.repairCoins, Config.fmt(rep)))
				end
			end, coins >= rep)
			first = first or b3
		end
	end
	if UserInputService.GamepadEnabled and UI.open then
		GuiService.SelectedObject = first or closeBtn
	end
end

local function close()
	if not UI.open then
		return
	end
	UI.open = false
	gui.Enabled = false
	UiStyle.releaseModal(player, "protections") -- refonte v3 : les étiquettes 3D réapparaissent
	ContextActionService:UnbindAction("ProtClose")
	if GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(gui) then
		GuiService.SelectedObject = nil
	end
end
local function open()
	UI.open = true
	UiStyle.claimModal(player, "protections") -- polish : une seule fenêtre à la fois (le menu principal se ferme)
	fitScreen()
	hint("")
	gui.Enabled = true
	render()
	ContextActionService:BindAction("ProtClose", function(_, state)
		if state == Enum.UserInputState.Begin then
			close()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.KeyCode.ButtonB, Enum.KeyCode.Escape)
end
closeBtn.Activated:Connect(close)
UiStyle.watchModal(player, "protections", close) -- une autre fenêtre s'ouvre : celle-ci se ferme
if workspace.CurrentCamera then -- polish : rotation de l'écran ou fenêtre redimensionnée : le panneau reste entier
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		if UI.open then
			fitScreen()
		end
	end)
end

-- rafraîchissement quand l'état publié change (achat, usure, entretien, pièces)
local pending = false
player.AttributeChanged:Connect(function(name)
	if UI.open and not pending and (string.sub(name, 1, 4) == "Prot" or name == "Coins") then
		pending = true
		task.delay(0.15, function()
			pending = false
			if UI.open then
				render()
			end
		end)
	end
end)

-- ouverture depuis le menu de la base (Client.client.lua)
local ev = Instance.new("BindableEvent")
ev.Name = "OpenProtections"
ev.Event:Connect(function()
	if UI.open then
		close()
	else
		open()
	end
end)
ev.Parent = ReplicatedStorage

-- invite locale sur le comptoir de sécurité du marché (tag ProtShop, jamais vue par le serveur). REFONTE V3 : le panneau posé devant la base
-- (tag ProtSign) n'est plus qu'un panneau d'ÉTAT : l'achat se fait au marché (ou par le menu de la base).
local function watchSign(part)
	if not part:IsA("BasePart") or part:FindFirstChild("ProtOpen") then
		return
	end
	local pr = Instance.new("ProximityPrompt")
	pr.Name = "ProtOpen"
	pr.ActionText = "Acheter"
	pr.ObjectText = "Protections de ma base"
	pr.HoldDuration = 0
	pr.MaxActivationDistance = 10
	pr.RequiresLineOfSight = false
	pr.Triggered:Connect(open)
	pr.Parent = part
end
for _, p in ipairs(CollectionService:GetTagged("ProtShop")) do
	watchSign(p)
end
CollectionService:GetInstanceAddedSignal("ProtShop"):Connect(watchSign)
