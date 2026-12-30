--!strict
-- GlisseHud : éléments de HUD propres à la glisse. Textes localisés (Config/LocaleUI, clés ui.glisse.*, 6 langues).
--   - messages éphémères en file avec priorité et fondu (GlisseMessages) : départ, arrivée, chute, refus, figures ;
--   - barre de stabilité et ligne d'état (neige, carving, dérapage…) ;
--   - boutons Recommencer et À pied / Chausser (tous supports), boutons tactiles Saut / Figure / Grab et Ski / Snowboard ;
--   - aide des commandes selon le dernier périphérique utilisé (clavier ou manette ; en tactile, les boutons suffisent).
-- Chrono, vitesse et discipline : affichés par le HUD de la session Interface (UIController.Hud), alimenté par
-- GlisseClient ; les libellés du prototype ne servent qu'en mode dégradé (UIController absent).

local Players = game:GetService("Players")
local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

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

local function roundButton(parent: Instance, name: string, size: number, pos: UDim2, transparency: number): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.AnchorPoint = Vector2.new(1, 1)
	b.Position = pos
	b.Size = UDim2.fromOffset(size, size)
	b.BackgroundColor3 = Color3.fromRGB(240, 245, 255)
	b.BackgroundTransparency = transparency
	b.TextColor3 = Color3.fromRGB(20, 30, 45)
	b.Font = Enum.Font.GothamBold
	b.TextScaled = true
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingRight = UDim.new(0, 8)
	pad.Parent = b
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = b
	b.Parent = parent
	return b
end

local function pill(parent: Instance, name: string, order: number, onClick: () -> ()): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = UDim2.fromOffset(150, 34)
	b.BackgroundColor3 = Color3.fromRGB(20, 30, 45)
	b.BackgroundTransparency = 0.25
	b.TextColor3 = Color3.new(1, 1, 1)
	b.Font = Enum.Font.GothamMedium
	b.TextSize = 15
	b.LayoutOrder = order
	b.AutoButtonColor = true
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = b
	b.Activated:Connect(onClick)
	b.Parent = parent
	return b
end

-- deps = { cfg, controls, onAction, Messages, t = fn(key, params) -> texte, external = bool (HUD Interface présent) }
function GlisseHud.new(deps: any): any
	local cfg, controls, onAction = deps.cfg, deps.controls, deps.onAction
	local player = Players.LocalPlayer
	local gui = Instance.new("ScreenGui")
	gui.Name = "GlisseHud"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 6 -- au-dessus du HUD Interface (5) : messages et boutons de glisse
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	-- Mode dégradé uniquement : chrono, meilleur temps et vitesse du prototype
	local legacy = Instance.new("Frame")
	legacy.Name = "Prototype"
	legacy.BackgroundTransparency = 1
	legacy.Size = UDim2.fromScale(1, 1)
	legacy.Visible = not deps.external
	legacy.Parent = gui
	local chrono = label(legacy, {
		Name = "Chrono",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 8),
		Size = UDim2.fromOffset(260, 44),
		TextSize = 36,
		Text = "0:00.00",
	})
	local best = label(legacy, {
		Name = "Meilleur",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 52),
		Size = UDim2.fromOffset(260, 22),
		TextSize = 16,
		Font = Enum.Font.GothamMedium,
		Text = "",
	})
	local speed = label(legacy, {
		Name = "Vitesse",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 20, 1, -64),
		Size = UDim2.fromOffset(220, 48),
		TextSize = 40,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	})

	local info = label(gui, {
		Name = "Etat",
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
		Position = UDim2.new(0.5, 0, 0, 96),
		Size = UDim2.new(0.8, 0, 0, 32),
		TextSize = 24,
		Text = "",
		TextTransparency = 1,
		TextStrokeTransparency = 1,
	})
	local toastSize = Instance.new("UITextSizeConstraint")
	toastSize.MaxTextSize = 24
	toastSize.MinTextSize = 14
	toastSize.Parent = toast
	toast.TextScaled = true

	-- Actions toujours disponibles (souris, tactile, manette par sélection) : Recommencer, À pied / Chausser
	local panel = Instance.new("Frame")
	panel.Name = "Actions"
	panel.AnchorPoint = Vector2.new(1, 0)
	panel.Position = UDim2.new(1, -12, 0, 56)
	panel.Size = UDim2.fromOffset(150, 80)
	panel.BackgroundTransparency = 1
	panel.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 6)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = panel
	local bRestart = pill(panel, "Recommencer", 1, function()
		onAction("restart")
	end)
	local bRide = pill(panel, "Chausser", 2, function()
		onAction("toggleRide")
	end)

	-- Tactile : changer de discipline sans ouvrir le menu (touches 1 / 2 au clavier, Y à la manette). Le texte est celui de la discipline
	-- où le bouton emmène, comme « À pied » / « Chausser ».
	local bDisc = pill(gui, "Discipline", 3, function()
		onAction("switchDiscipline")
	end)
	bDisc.TextScaled = true
	local discText = Instance.new("UITextSizeConstraint")
	discText.MaxTextSize = 15
	discText.MinTextSize = 9
	discText.Parent = bDisc
	local discPad = Instance.new("UIPadding")
	discPad.PaddingLeft = UDim.new(0, 6)
	discPad.PaddingRight = UDim.new(0, 6)
	discPad.Parent = bDisc
	bDisc.Visible = false

	local help = label(gui, {
		Name = "Aide",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -6),
		Size = UDim2.new(0.9, 0, 0, 34),
		TextSize = 13,
		Font = Enum.Font.Gotham,
		TextTransparency = 0.2,
		TextWrapped = true,
		TextYAlignment = Enum.TextYAlignment.Bottom,
		Text = "",
	})

	-- Tactile : saut (maintenir = charger), figure et grab (maintenir), joystick visuel
	local touchFrame = Instance.new("Frame")
	touchFrame.Name = "Tactile"
	touchFrame.BackgroundTransparency = 1
	touchFrame.Size = UDim2.fromScale(1, 1)
	touchFrame.Visible = false
	touchFrame.Parent = gui
	-- Le doigt doit être POSÉ sur le bouton (Begin) : un pouce qui tourne la caméra et traverse « Saut » ne fait pas sauter. Le bouton suit ce
	-- doigt jusqu'à ce qu'il se lève, où qu'il soit ; tout est relâché quand le cadre disparaît doigt posé (zone, remontée, menu).
	local held: { [string]: InputObject } = {}
	local function hold(b: TextButton, field: string)
		b.InputBegan:Connect(function(i)
			if i.UserInputType == Enum.UserInputType.Touch and i.UserInputState == Enum.UserInputState.Begin and held[field] == nil then
				held[field] = i
				controls[field] = true
			end
		end)
	end
	UserInputService.InputEnded:Connect(function(i)
		for field, finger in held do
			if finger == i then
				held[field] = nil
				controls[field] = false
			end
		end
	end)
	local function releaseTouch()
		for field in held do
			controls[field] = false
		end
		table.clear(held)
	end
	local jump = roundButton(touchFrame, "Saut", 96, UDim2.new(1, -30, 1, -40), 0.35)
	hold(jump, "touchJump")
	local trick = roundButton(touchFrame, "Figure", 72, UDim2.new(1, -30, 1, -150), 0.45)
	hold(trick, "touchTrick")
	local grab = roundButton(touchFrame, "Grab", 72, UDim2.new(1, -114, 1, -150), 0.45)
	hold(grab, "touchGrab")
	local r = cfg.input.touchJoystickRadius
	local stickBase = Instance.new("Frame")
	stickBase.Size = UDim2.fromOffset(r * 2, r * 2)
	stickBase.AnchorPoint = Vector2.new(0.5, 0.5)
	stickBase.BackgroundColor3 = Color3.new(1, 1, 1)
	stickBase.BackgroundTransparency = 0.75
	stickBase.Visible = false
	local c2 = Instance.new("UICorner")
	c2.CornerRadius = UDim.new(1, 0)
	c2.Parent = stickBase
	stickBase.Parent = touchFrame
	local stickKnob = Instance.new("Frame")
	stickKnob.Size = UDim2.fromOffset(44, 44)
	stickKnob.AnchorPoint = Vector2.new(0.5, 0.5)
	stickKnob.BackgroundColor3 = Color3.new(1, 1, 1)
	stickKnob.BackgroundTransparency = 0.3
	stickKnob.Visible = false
	local c3 = Instance.new("UICorner")
	c3.CornerRadius = UDim.new(1, 0)
	c3.Parent = stickKnob
	stickKnob.Parent = touchFrame

	-- Score : chiffres flottants (pool borné, mobile) et combo en cours
	local scoreLayer = Instance.new("Frame")
	scoreLayer.Name = "Score"
	scoreLayer.BackgroundTransparency = 1
	scoreLayer.AnchorPoint = Vector2.new(0.5, 0.5)
	scoreLayer.Position = UDim2.fromScale(0.5, 0.4)
	scoreLayer.Size = UDim2.fromOffset(320, 200)
	scoreLayer.Parent = gui
	local pool = {}
	for i = 1, cfg.scoreFx.maxPopups do
		local l = label(scoreLayer, {
			Name = "Points" .. i,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.7),
			Size = UDim2.fromOffset(260, 40),
			TextSize = 30,
			TextTransparency = 1,
			TextStrokeTransparency = 1,
			Visible = false,
		})
		local sc = Instance.new("UIScale")
		sc.Parent = l
		table.insert(pool, { label = l, scale = sc, popup = nil :: any, x = 0 })
	end
	local combo = label(scoreLayer, {
		Name = "Combo",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.fromScale(0.5, 1),
		Size = UDim2.fromOffset(320, 28),
		TextSize = 20,
		Text = "",
		Visible = false,
	})

	gui.Parent = player:WaitForChild("PlayerGui")
	return setmetatable({
		ScoreFx = deps.ScoreFx,
		HudLayout = deps.HudLayout,
		layoutKey = "",
		scoreLayer = scoreLayer,
		pool = pool,
		poolNext = 1,
		combo = combo,
		comboInfo = nil :: any,
		cfg = cfg,
		controls = controls,
		Messages = deps.Messages,
		queue = deps.Messages.new(cfg),
		t = deps.t,
		external = deps.external == true,
		gui = gui,
		legacy = legacy,
		chrono = chrono,
		best = best,
		speed = speed,
		info = info,
		bar = bar,
		barBack = barBack,
		toast = toast,
		panel = panel,
		panelLayout = layout,
		official = nil :: boolean?,
		inset = nil :: number?,
		bottomInset = 0,
		bRestart = bRestart,
		bRide = bRide,
		bDisc = bDisc,
		help = help,
		touchFrame = touchFrame,
		releaseTouch = releaseTouch,
		jump = jump,
		trick = trick,
		grab = grab,
		stickBase = stickBase,
		stickKnob = stickKnob,
		lastText = {} :: { [Instance]: string },
	}, GlisseHud)
end

-- Le HUD Interface apparaît après coup : les libellés du prototype disparaissent.
function GlisseHud:setExternal(on: boolean)
	self.external = on
	self.official = nil -- réévalué à la prochaine image
end

function GlisseHud:_set(obj: any, text: string)
	if self.lastText[obj] ~= text then
		self.lastText[obj] = text
		obj.Text = text
	end
end

-- kind : clé de priorité (GlisseConfig.hudMessages) ; key/params : texte localisé.
function GlisseHud:message(kind: string, key: string?, params: { [string]: any }?)
	self.Messages.push(self.queue, kind, os.clock(), key, params, nil)
end

-- Texte déjà formé (nom de figure).
function GlisseHud:text(txt: string)
	self.Messages.push(self.queue, "trick", os.clock(), nil, nil, txt)
end

-- Figure réussie : chiffre flottant « +points » (couleur et taille selon le palier) et combo en cours.
-- info = { name, count, mult, value } (TrickSystem).
-- scored = false (hors snowpark) : nom de la figure seulement.
function GlisseHud:trickLanded(trick: any, info: any, scored: boolean?)
	self:text(info.name)
	if scored == false then
		return
	end
	self:_popup(trick.points, nil)
	self.comboInfo = self.ScoreFx.comboText(info.count, info.mult, info.value)
end

-- Combo encaissé (fin de fenêtre au sol) : grand chiffre et message ; combo perdu (chute) : message rouge.
-- Grind en cours : points qui montent en continu (nil = fin du grind).
function GlisseHud:grindLive(points: number?)
	self.grindPoints = points
end

function GlisseHud:comboBanked(value: number)
	self.comboInfo = nil
	self:_popup(value, "banked")
	self:message("combo", "ui.glisse.combo_banked.hint", { score = math.floor(value) })
end

function GlisseHud:comboLost(value: number)
	self.comboInfo = nil
	self:message("crash", "ui.glisse.combo_lost.hint", { score = math.floor(value) })
end

function GlisseHud:_popup(points: number, kind: string?)
	local slot = self.pool[self.poolNext]
	self.poolNext = self.poolNext % #self.pool + 1
	slot.popup = self.ScoreFx.newPopup(self.cfg, points, os.clock())
	slot.kind = kind
	slot.x = (self.poolNext % 3 - 1) * 40 -- léger décalage horizontal entre chiffres successifs
	local tier = self.cfg.scoreFx.tiers[slot.popup.tier]
	local rgb = if kind == "banked" then { 120, 255, 140 } else tier.rgb
	slot.label.TextColor3 = Color3.fromRGB(rgb[1], rgb[2], rgb[3])
	slot.label.Text = "+" .. tostring(slot.popup.points)
	slot.label.Visible = true
end

function GlisseHud:_updateScore()
	local now = os.clock()
	for _, slot in self.pool do
		local p = slot.popup
		if p then
			local a = self.ScoreFx.popupAt(self.cfg, p, now)
			if a.done then
				slot.popup = nil
				slot.label.Visible = false
			else
				slot.scale.Scale = a.scale * (if slot.kind == "banked" then 1.25 else 1)
				slot.label.Position = UDim2.new(0.5, slot.x, 0.7, -a.rise)
				slot.label.TextTransparency = 1 - a.alpha
				slot.label.TextStrokeTransparency = 1 - a.alpha * 0.6
			end
		end
	end
	local c = self.comboInfo
	if self.grindPoints then
		self.combo.Visible = true
		self:_set(self.combo, self.t("ui.glisse.grind.label", { score = self.grindPoints }))
		return
	end
	self.combo.Visible = c ~= nil and c.count > 1
	if c and c.count > 1 then
		self:_set(self.combo, self.t("ui.glisse.combo.label", { mult = c.mult, score = c.value, n = c.count }))
	end
end

function GlisseHud:clearMessages()
	self.Messages.clear(self.queue)
	self.comboInfo = nil
end

function GlisseHud:freestyleResult(res: any)
	if type(res) ~= "table" or type(res.score) ~= "number" then
		return
	end
	local key = if res.rewarded == true then "ui.glisse.freestyle_rewarded.hint" else "ui.glisse.freestyle.hint"
	self:message("freestyle", key, { score = math.floor(res.score), tricks = math.floor(tonumber(res.tricks) or 0) })
end

local MODE = { crash = "ui.glisse.mode_crash.tag", air = "ui.glisse.mode_air.tag", skid = "ui.glisse.mode_skid.tag", carve = "ui.glisse.mode_carve.tag", plow = "ui.glisse.mode_plow.tag" }

-- view = { state, riding, discipline, chronoText, bestText, source ("keyboard"|"gamepad"|"touch"), walkKey }
-- HUD officiel (attribut Ski_OfficialHud posé par Interface) : vitesse, chrono, meilleur temps et aide n'y sont affichés
-- qu'une fois (HudView) ; ici restent stabilité, messages, actions et commandes tactiles, placés sous les boutons
-- Menu / Quitter (attribut Ski_TopRightInset = y de leur bord inférieur).
function GlisseHud:_applyOfficial()
	local lp = Players.LocalPlayer
	local official = lp:GetAttribute("Ski_OfficialHud") == true or self.external
	local insetAttr = lp:GetAttribute("Ski_TopRightInset")
	local inset = if type(insetAttr) == "number" and insetAttr == insetAttr then math.clamp(insetAttr, 0, 600) else nil
	local bottomAttr = lp:GetAttribute("Ski_BottomInset") -- haut de la carte de vitesse officielle, mesuré depuis le bas
	local bottom = if official and type(bottomAttr) == "number" and bottomAttr == bottomAttr then math.clamp(bottomAttr, 0, 300) else 0
	if official == self.official and inset == self.inset and bottom == self.bottomInset then
		return
	end
	self.official, self.inset, self.bottomInset = official, inset, bottom
	self.legacy.Visible = not official
end

-- Placement de tous les éléments (GlisseHudLayout, testé) : recalculé quand la taille d'écran, l'inset d'Interface,
-- l'affichage tactile ou l'aide changent. Positions en pixels, ancres en haut à gauche.
function GlisseHud:_applyLayout(touch: boolean, help: boolean, finger: boolean?)
	if not self.HudLayout then
		return
	end
	local size = self.gui.AbsoluteSize
	if size == nil then
		return
	end
	local w, h = size.X, size.Y
	if w < 50 or h < 50 then
		return
	end
	local key = string.format("%d:%d:%s:%s:%s:%s:%s", w, h, tostring(self.bottomInset), tostring(self.inset), tostring(touch), tostring(help), tostring(finger))
	if key == self.layoutKey then
		return
	end
	self.layoutKey = key
	local L = self.HudLayout.compute(self.cfg, w, h, self.inset, { touch = touch, help = help, finger = finger, bottomInset = self.bottomInset })
	local function place(obj: GuiObject, r: any)
		obj.AnchorPoint = Vector2.zero
		obj.Position = UDim2.fromOffset(r.x, r.y)
		obj.Size = UDim2.fromOffset(r.w, r.h)
	end
	place(self.toast, L.toast)
	place(self.panel, L.panel)
	self.panelLayout.FillDirection = if L.panel.row then Enum.FillDirection.Horizontal else Enum.FillDirection.Vertical
	self.bRestart.Size = UDim2.fromOffset(L.panel.button.w, L.panel.button.h)
	self.bRide.Size = UDim2.fromOffset(L.panel.button.w, L.panel.button.h)
	place(self.scoreLayer, L.score)
	self.info.AnchorPoint = Vector2.zero
	self.info.Position = UDim2.fromOffset(L.info.x, L.info.y)
	self.info.Size = UDim2.fromOffset(L.info.w, 22)
	self.barBack.AnchorPoint = Vector2.zero
	self.barBack.Position = UDim2.fromOffset(L.info.x, L.info.y + L.info.h - 6)
	self.barBack.Size = UDim2.fromOffset(math.min(180, L.info.w), 6)
	if L.disc then
		place(self.bDisc, L.disc)
	end
	if L.help then
		place(self.help, L.help)
	end
	if L.jump then
		place(self.jump, L.jump)
		place(self.trick, L.trick)
		place(self.grab, L.grab)
	end
end

function GlisseHud:update(_dt: number, view: any)
	self:_applyOfficial()
	self:_updateScore()
	local t = self.t
	local s = view.state
	local riding = view.riding and s ~= nil
	-- prototype (mode dégradé)
	if not self.external then
		self:_set(self.chrono, view.chronoText)
		self:_set(self.best, t("ui.glisse.best.label", { time = view.bestText }))
		self:_set(self.speed, if riding then string.format("%d km/h", math.floor(s.speed * KMH + 0.5)) else "")
	end
	-- état et stabilité
	self.barBack.Visible = riding
	if riding then
		local mode = if s.crashed then "crash" elseif not s.grounded then "air" elseif s.skidding then "skid" elseif s.carving then "carve" elseif s.plowing then "plow" else nil
		-- neige absente ou inconnue : celle par défaut (jamais de clé brute à l'écran)
		local snowId = if s.snow ~= nil and self.cfg.snowTypes[s.snow] then s.snow else self.cfg.defaultSnow
		local snow = t("ui.glisse.snow_" .. snowId .. ".tag")
		self:_set(self.info, if mode then snow .. " · " .. t(MODE[mode]) else snow)
		local st = math.clamp(s.stability, 0, 1)
		self.bar.Size = UDim2.fromScale(st, 1)
		self.bar.BackgroundColor3 = Color3.fromRGB(255 - math.floor(165 * st), 90 + math.floor(130 * st), 90)
	else
		-- remontée / siège : rien à proposer (G y est sans effet)
		self:_set(self.info, if view.canToggle == false then "" else t("ui.glisse.walking.label", { key = view.walkKey }))
	end
	-- actions
	self:_set(self.bRestart, t("ui.glisse.restart.btn"))
	self.bRestart.Visible = riding
	self:_set(self.bRide, t(if view.riding then "ui.glisse.walk.btn" else "ui.glisse.ride.btn"))
	self.bRide.Visible = view.canToggle ~= false
	-- aide selon le périphérique
	local src = view.source
	-- HUD officiel : aide affichée pendant les premières descentes (attribut Ski_KeyHelp, UIController), en glisse, puis masquée.
	local learning = riding and Players.LocalPlayer:GetAttribute("Ski_KeyHelp") == true
	self.help.Visible = src ~= "touch" and (not self.official or learning)
	if src == "gamepad" then
		self:_set(self.help, t("ui.glisse.help_pad.hint") .. "\n" .. t("ui.glisse.help_pad2.hint"))
	else
		self:_set(self.help, t("ui.glisse.help_kb.hint") .. "\n" .. t("ui.glisse.help_kb2.hint"))
	end
	-- tactile : boutons de glisse seulement en glisse (à pied, le saut Roblox reprend la main)
	local touch = UserInputService.TouchEnabled and (src == "touch" or not UserInputService.KeyboardEnabled)
	self.touchFrame.Visible = touch and riding
	if not self.touchFrame.Visible then
		self.releaseTouch()
	end
	self:_applyLayout(touch and riding, self.help.Visible, touch)
	-- jamais sur une remontée ou un siège : rien n'y change de discipline
	self.bDisc.Visible = touch and (riding or view.canToggle ~= false)
	if self.bDisc.Visible then
		self:_set(self.bDisc, t(if view.discipline == "snowboard" then "ui.discipline.ski.btn" else "ui.discipline.snowboard.btn"))
	end
	if self.touchFrame.Visible then
		self:_set(self.jump, t("ui.glisse.jump.btn"))
		self:_set(self.trick, t("ui.glisse.trick.btn"))
		self:_set(self.grab, t("ui.glisse.grab.btn"))
		local ts = self.controls.touchStick
		self.stickBase.Visible = ts ~= nil
		self.stickKnob.Visible = ts ~= nil
		if ts then
			local inset = GuiService:GetGuiInset()
			self.stickBase.Position = UDim2.fromOffset(ts.ox, ts.oy - inset.Y)
			local r = self.cfg.input.touchJoystickRadius
			local d = Vector2.new(ts.x - ts.ox, ts.y - ts.oy)
			if d.Magnitude > r then
				d = d.Unit * r
			end
			self.stickKnob.Position = UDim2.fromOffset(ts.ox + d.X, ts.oy + d.Y - inset.Y)
		end
	end
	-- message éphémère (file, fondu)
	local msg, alpha = self.Messages.update(self.queue, os.clock())
	if msg then
		self:_set(self.toast, msg.text or t(msg.key, msg.params))
	end
	local a = 1 - alpha
	self.toast.TextTransparency = a
	self.toast.TextStrokeTransparency = 0.5 + a * 0.5
end

function GlisseHud:destroy()
	self.gui:Destroy()
end

return GlisseHud
