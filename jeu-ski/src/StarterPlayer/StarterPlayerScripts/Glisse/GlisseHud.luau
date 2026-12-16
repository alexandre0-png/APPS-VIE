--!strict
-- GlisseHud : interface minimale du prototype de glisse (chrono local, vitesse, discipline, neige, stabilité,
-- réglages : discipline, assistance, caméra confort, recommencer ; bouton de saut et joystick visuel en tactile).
-- Le HUD définitif et la localisation relèvent de la session Interface : textes regroupés dans TEXTS.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local TEXTS = {
	best = "Meilleur : %s",
	speed = "%d km/h",
	ski = "Ski",
	snowboard = "Snowboard",
	assistOn = "Assistance : oui",
	assistOff = "Assistance : non",
	comfortOn = "Caméra confort : oui",
	comfortOff = "Caméra confort : non",
	restart = "Recommencer",
	jump = "Saut",
	crash = "Chute ! (Saut pour se relever)",
	finish = "Arrivée : %s",
	newBest = "Arrivée : %s, meilleur temps local !",
	start = "Départ !",
	switch = "Réception switch",
	walk = "À pied (G pour rechausser)",
	help = "Q/D virer · Z vitesse · S frein · Espace saut · Maj+Q/D rotation · F grab · R recommencer · 1/2 discipline · B assistance · C caméra",
	trickButton = "Figure",
	grabButton = "Grab",
	freestyle = "Session freestyle : %d pts (%d figures)%s",
	rewarded = " · récompense versée",
}

-- 1 stud ≈ 0,28 m (convention Roblox) : studs/s -> km/h
local KMH = 0.28 * 3.6

local GlisseHud = {}
GlisseHud.__index = GlisseHud

local function label(parent: Instance, props: { [string]: any }): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Font = Enum.Font.GothamBold
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextStrokeTransparency = 0.5
	for k, v in props do
		(l :: any)[k] = v
	end
	l.Parent = parent
	return l
end

local function button(parent: Instance, text: string, order: number, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(190, 34)
	b.BackgroundColor3 = Color3.fromRGB(20, 30, 45)
	b.BackgroundTransparency = 0.25
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 15
	b.Text = text
	b.LayoutOrder = order
	b.AutoButtonColor = true
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = b
	b.Activated:Connect(onClick)
	b.Parent = parent
	return b
end

function GlisseHud.new(cfg: any, controls: any, onAction: (string) -> ()): any
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "GlisseHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local chrono = label(gui, {
		Name = "Chrono",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(260, 44),
		TextSize = 36,
		Text = "0:00.00",
	})
	local best = label(gui, {
		Name = "Meilleur",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 52),
		Size = UDim2.fromOffset(260, 22),
		TextSize = 16,
		Font = Enum.Font.GothamMedium,
		Text = string.format(TEXTS.best, "--:--.--"),
	})
	local speed = label(gui, {
		Name = "Vitesse",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 20, 1, -64),
		Size = UDim2.fromOffset(220, 48),
		TextSize = 40,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "0 km/h",
	})
	local info = label(gui, {
		Name = "Info",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 20, 1, -40),
		Size = UDim2.fromOffset(320, 22),
		TextSize = 15,
		Font = Enum.Font.GothamMedium,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	})
	local barBack = Instance.new("Frame")
	barBack.Name = "Stabilite"
	barBack.AnchorPoint = Vector2.new(0, 1)
	barBack.Position = UDim2.new(0, 20, 1, -28)
	barBack.Size = UDim2.fromOffset(180, 6)
	barBack.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
	barBack.BackgroundTransparency = 0.4
	barBack.BorderSizePixel = 0
	barBack.Parent = gui
	local bar = Instance.new("Frame")
	bar.Size = UDim2.fromScale(1, 1)
	bar.BackgroundColor3 = Color3.fromRGB(90, 220, 120)
	bar.BorderSizePixel = 0
	bar.Parent = barBack

	local toast = label(gui, {
		Name = "Message",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 90),
		Size = UDim2.fromOffset(520, 30),
		TextSize = 22,
		Text = "",
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})

	local panel = Instance.new("Frame")
	panel.Name = "Reglages"
	panel.AnchorPoint = Vector2.new(1, 0)
	panel.Position = UDim2.new(1, -12, 0, 12)
	panel.Size = UDim2.fromOffset(190, 170)
	panel.BackgroundTransparency = 1
	panel.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel
	local bDisc = button(panel, TEXTS.ski, 1, function()
		onAction("switchDiscipline")
	end)
	local bAssist = button(panel, TEXTS.assistOff, 2, function()
		onAction("assist")
	end)
	local bComfort = button(panel, TEXTS.comfortOff, 3, function()
		onAction("comfort")
	end)
	button(panel, TEXTS.restart, 4, function()
		onAction("restart")
	end)

	local help = label(gui, {
		Name = "Aide",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -6),
		Size = UDim2.fromOffset(760, 18),
		TextSize = 13,
		Font = Enum.Font.Gotham,
		TextTransparency = 0.2,
		Text = TEXTS.help,
	})

	-- Tactile : bouton de saut (maintenir = charger) et joystick visuel
	local stickBase, stickKnob
	if UserInputService.TouchEnabled then
		help.Visible = false
		local jump = Instance.new("TextButton")
		jump.Name = "Saut"
		jump.AnchorPoint = Vector2.new(1, 1)
		jump.Position = UDim2.new(1, -30, 1, -40)
		jump.Size = UDim2.fromOffset(96, 96)
		jump.BackgroundColor3 = Color3.fromRGB(240, 245, 255)
		jump.BackgroundTransparency = 0.35
		jump.Text = TEXTS.jump
		jump.Font = Enum.Font.GothamBold
		jump.TextSize = 20
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = jump
		jump.InputBegan:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.Touch then
				controls.touchJump = true
			end
		end)
		jump.InputEnded:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.Touch then
				controls.touchJump = false
			end
		end)
		jump.Parent = gui
		-- boutons de figure (maintenir) : au-dessus du saut
		local function holdButton(name: string, text: string, offsetX: number, field: string)
			local b = Instance.new("TextButton")
			b.Name = name
			b.AnchorPoint = Vector2.new(1, 1)
			b.Position = UDim2.new(1, -30 - offsetX, 1, -150)
			b.Size = UDim2.fromOffset(72, 72)
			b.BackgroundColor3 = Color3.fromRGB(240, 245, 255)
			b.BackgroundTransparency = 0.45
			b.Text = text
			b.Font = Enum.Font.GothamBold
			b.TextSize = 16
			local cc = Instance.new("UICorner")
			cc.CornerRadius = UDim.new(1, 0)
			cc.Parent = b
			b.InputBegan:Connect(function(i)
				if i.UserInputType == Enum.UserInputType.Touch then
					controls[field] = true
				end
			end)
			b.InputEnded:Connect(function(i)
				if i.UserInputType == Enum.UserInputType.Touch then
					controls[field] = false
				end
			end)
			b.Parent = gui
		end
		holdButton("Figure", TEXTS.trickButton, 0, "touchTrick")
		holdButton("Grab", TEXTS.grabButton, 84, "touchGrab")
		local r = cfg.input.touchJoystickRadius
		stickBase = Instance.new("Frame")
		stickBase.Size = UDim2.fromOffset(r * 2, r * 2)
		stickBase.AnchorPoint = Vector2.new(0.5, 0.5)
		stickBase.BackgroundColor3 = Color3.new(1, 1, 1)
		stickBase.BackgroundTransparency = 0.75
		stickBase.Visible = false
		local c2 = Instance.new("UICorner")
		c2.CornerRadius = UDim.new(1, 0)
		c2.Parent = stickBase
		stickBase.Parent = gui
		stickKnob = Instance.new("Frame")
		stickKnob.Size = UDim2.fromOffset(44, 44)
		stickKnob.AnchorPoint = Vector2.new(0.5, 0.5)
		stickKnob.BackgroundColor3 = Color3.new(1, 1, 1)
		stickKnob.BackgroundTransparency = 0.3
		stickKnob.Visible = false
		local c3 = Instance.new("UICorner")
		c3.CornerRadius = UDim.new(1, 0)
		c3.Parent = stickKnob
		stickKnob.Parent = gui
	end

	gui.Parent = player:WaitForChild("PlayerGui")
	return setmetatable({
		cfg = cfg,
		controls = controls,
		gui = gui,
		chrono = chrono,
		best = best,
		speed = speed,
		info = info,
		bar = bar,
		toast = toast,
		toastTime = 0,
		bDisc = bDisc,
		bAssist = bAssist,
		bComfort = bComfort,
		stickBase = stickBase,
		stickKnob = stickKnob,
	}, GlisseHud)
end

-- Texte libre (figures) : réutilise la ligne de message éphémère.
function GlisseHud:text(txt: string)
	self.toast.Text = txt
	self.toastTime = 1.8
end

function GlisseHud:freestyleResult(res: any)
	if type(res) ~= "table" or type(res.score) ~= "number" then
		return
	end
	self.toast.Text = string.format(TEXTS.freestyle, res.score, tonumber(res.tricks) or 0, if res.rewarded == true then TEXTS.rewarded else "")
	self.toastTime = 3.5
end

function GlisseHud:message(key: string, ...: any)
	local fmt = TEXTS[key] or key
	self.toast.Text = string.format(fmt, ...)
	self.toastTime = 2.2
end

-- HUD officiel actif (attribut Ski_OfficialHud posé par l'interface) : vitesse, chrono, meilleur temps et aide sont
-- affichés UNE seule fois (HudView) ; ce HUD de prototype garde stabilité, messages, réglages et commandes tactiles,
-- repoussés hors de l'emplacement du bouton Menu / Quitter.
function GlisseHud:_applyOfficial(official: boolean)
	if self.official == official then
		return
	end
	self.official = official
	local gui = self.gui
	for _, name in { "Chrono", "Meilleur", "Vitesse", "Aide" } do
		local el = gui:FindFirstChild(name)
		if el and el:IsA("GuiObject") then
			el.Visible = not official
		end
	end
	local panel = gui:FindFirstChild("Reglages")
	if panel and panel:IsA("GuiObject") then
		local inset = Players.LocalPlayer:GetAttribute("Ski_TopRightInset")
		panel.Position = if official then UDim2.new(1, -12, 0, if type(inset) == "number" then inset else 140) else UDim2.new(1, -12, 0, 12)
	end
	local below = Players.LocalPlayer:GetAttribute("Ski_TopRightInset")
	self.toast.Position = if official then UDim2.new(0.5, 0, 0, if type(below) == "number" then below + 20 else 160) else UDim2.new(0.5, 0, 0, 90)
end

function GlisseHud:update(dt: number, s: any?, chronoText: string, bestText: string, settings: any)
	self:_applyOfficial(Players.LocalPlayer:GetAttribute("Ski_OfficialHud") == true)
	self.chrono.Text = chronoText
	self.best.Text = string.format(TEXTS.best, bestText)
	self.bDisc.Text = TEXTS[settings.discipline] or settings.discipline
	self.bAssist.Text = if settings.assist then TEXTS.assistOn else TEXTS.assistOff
	self.bComfort.Text = if settings.reduced then TEXTS.comfortOn else TEXTS.comfortOff
	if s and settings.riding then
		self.speed.Text = string.format(TEXTS.speed, math.floor(s.speed * KMH + 0.5))
		local snow = self.cfg.snowTypes[s.snow]
		local mode = if s.crashed then "chute" elseif not s.grounded then "air" elseif s.skidding then "dérapage" elseif s.carving then "carving" elseif s.plowing then "chasse-neige" else ""
		self.info.Text = string.format("%s · %s %s", TEXTS[settings.discipline] or "", if snow then snow.label else "?", if mode ~= "" then "· " .. mode else "")
		local st = math.clamp(s.stability, 0, 1)
		self.bar.Size = UDim2.fromScale(st, 1)
		self.bar.BackgroundColor3 = Color3.fromRGB(255 - math.floor(165 * st), 90 + math.floor(130 * st), 90)
	else
		self.speed.Text = ""
		self.info.Text = TEXTS.walk
	end
	-- message éphémère
	self.toastTime = math.max(0, self.toastTime - dt)
	local a = if self.toastTime > 0.5 then 0 else 1 - self.toastTime / 0.5
	self.toast.TextTransparency = a
	self.toast.TextStrokeTransparency = 0.5 + a * 0.5
	-- joystick tactile
	if self.stickBase then
		local ts = self.controls.touchStick
		self.stickBase.Visible = ts ~= nil
		self.stickKnob.Visible = ts ~= nil
		if ts then
			local inset = game:GetService("GuiService"):GetGuiInset()
			self.stickBase.Position = UDim2.fromOffset(ts.ox, ts.oy - inset.Y)
			local r = self.cfg.input.touchJoystickRadius
			local d = Vector2.new(ts.x - ts.ox, ts.y - ts.oy)
			if d.Magnitude > r then
				d = d.Unit * r
			end
			self.stickKnob.Position = UDim2.fromOffset(ts.ox + d.X, ts.oy + d.Y - inset.Y)
		end
	end
end

function GlisseHud:destroy()
	self.gui:Destroy()
end

return GlisseHud
