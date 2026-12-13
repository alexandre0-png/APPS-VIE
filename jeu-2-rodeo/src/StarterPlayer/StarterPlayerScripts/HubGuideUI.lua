-- HubGuideUI (client) : guidage d'interface du bateau et de la course (retour v95 R4). Logique pure : HubGuide.
--   * tracker d'objectif (une ligne courte, toujours visible au bateau et en course) + PULSATION du bouton utile ;
--   * accueil des menus : 7 cartes courtes, une a la fois (Suivant / Passer), anneau autour du bouton explique ;
--     vu une fois par profil (le serveur pose le drapeau « MenuIntro ») ; bouton « ? Aide » pour le revoir ;
--   * carte « premiere variante » (drapeau « VariantIntro »).
-- Cosmetique et sous pcall cote appelant : n'envoie que des demandes « Seen » au serveur (deps.onSeen).
-- NON VERIFIE hors Studio : rendu reel, lisibilite sur telephone ; structure testee sous Lune (mocks).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local HubGuide = require(WildRush:WaitForChild("HubGuide"))
local ZStack = require(WildRush:WaitForChild("ZStack"))
local UiKit = require(script.Parent:WaitForChild("UiKit"))

local HubGuideUI = {}
HubGuideUI.__index = HubGuideUI
HubGuideUI.Z = 70 -- au-dessus des panneaux (20-40) et du message (60)
HubGuideUI.PULSE_COLOR = Color3.fromRGB(255, 224, 80)

local function applyRect(obj, r)
	obj.Position = UDim2.fromOffset(r.x, r.y)
	obj.Size = UDim2.fromOffset(r.w, r.h)
end

-- deps = { getTarget = fn(id) -> GuiObject?, onSeen = fn(flag), getTop = fn() -> number (barre Roblox) }
function HubGuideUI.new(gui, deps)
	local self = setmetatable({ gui = gui, deps = deps or {}, flags = nil, intro = nil, pulseOn = nil }, HubGuideUI)
	-- tracker : pastille sombre, texte blanc >= 16 px, sans clic
	local tracker = UiKit.text(gui, "ObjectiveTracker", "", 16, UiKit.WHITE, Enum.TextXAlignment.Center)
	tracker.BackgroundTransparency = 0.3
	tracker.BackgroundColor3 = UiKit.UI.PanelEdge
	tracker.TextWrapped = true
	tracker.Visible = false
	UiKit.round(tracker, 12)
	self.tracker = tracker
	-- bouton « ? Aide »
	local help = UiKit.bigButton(gui, "HelpButton", "? Aide", "Blue", true, 20)
	help.Visible = false
	help.Activated:Connect(function()
		self:ShowIntro(true)
	end)
	self.help = help
	-- surcouche des cartes (accueil des menus, premiere variante)
	local veil = Instance.new("Frame")
	veil.Name = "GuideVeil"
	veil.BackgroundColor3 = Color3.new(0, 0, 0)
	veil.BackgroundTransparency = 0.55
	veil.Size = UDim2.fromScale(1, 1)
	veil.Active = true -- un toucher ne traverse pas vers le jeu
	veil.Visible = false
	veil.ZIndex = HubGuideUI.Z
	veil.Parent = gui
	self.veil = veil
	local ring = Instance.new("Frame")
	ring.Name = "TargetRing"
	ring.BackgroundTransparency = 1
	ring.Parent = veil
	UiKit.round(ring, 14)
	UiKit.stroke(ring, 4, HubGuideUI.PULSE_COLOR)
	self.ring = ring
	local card = UiKit.panel(veil, "GuideCard")
	self.card = card
	self.cardTitle = UiKit.text(card, "CardTitle", "", 24, UiKit.UI.TitleText)
	self.cardText = UiKit.text(card, "CardText", "", 18, UiKit.UI.Text)
	self.cardText.TextWrapped = true
	self.cardText.TextYAlignment = Enum.TextYAlignment.Top
	self.cardCount = UiKit.text(card, "CardCount", "", 16, UiKit.UI.TextMuted, Enum.TextXAlignment.Right)
	self.skip = UiKit.bigButton(card, "GuideSkip", "Passer", "Back", true, 18)
	self.next = UiKit.bigButton(card, "GuideNext", "Suivant", "Play", true, 18)
	self.skip.Activated:Connect(function()
		self:_advance("skip")
	end)
	self.next.Activated:Connect(function()
		self:_advance("next")
	end)
	ZStack.watch(veil)
	-- pulsation : epaisseur et transparence du contour jaune du bouton utile
	self.pulse = nil
	pcall(function()
		RunService.Heartbeat:Connect(function()
			if self.pulse and self.pulse.Parent then
				local k = (math.sin(os.clock() * 5) + 1) / 2
				self.pulse.Thickness = 2 + 3 * k
				self.pulse.Transparency = 0.1 + 0.5 * (1 - k)
			end
		end)
	end)
	return self
end

-- ===== tracker et pulsation =====

-- Place le tracker (rect HudLayout) et le bouton d'aide (rect ou nil = cache).
function HubGuideUI:Layout(trackerRect, textSize, helpRect)
	if trackerRect then
		applyRect(self.tracker, trackerRect)
		self.tracker.TextSize = math.max(textSize or 16, 16)
	end
	self.helpRect = helpRect
	if helpRect then
		applyRect(self.help, helpRect)
	end
end

-- Met a jour le texte et la cible a faire pulser. visible : tracker montre ; showHelp : bouton « ? Aide » montre.
function HubGuideUI:Update(progress, badges, visible, showHelp, pulse)
	local t = HubGuide.tracker(progress, badges)
	self.tracker.Text = t.Text
	self.tracker.Visible = visible == true and t.Text ~= ""
	self.help.Visible = showHelp == true and self.helpRect ~= nil and not self.veil.Visible
	self:_setPulse(pulse ~= false and visible == true and t.Target or nil)
	return t
end

function HubGuideUI:_setPulse(targetId)
	if targetId == self.pulseOn and (self.pulse == nil or self.pulse.Parent) then
		return
	end
	if self.pulse then
		pcall(self.pulse.Destroy, self.pulse)
		self.pulse = nil
	end
	self.pulseOn = targetId
	local target = targetId and self.deps.getTarget and self.deps.getTarget(targetId) or nil
	if target then
		local s = Instance.new("UIStroke")
		s.Name = "GuidePulse"
		s.Color = HubGuideUI.PULSE_COLOR
		s.Thickness = 3
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Parent = target
		self.pulse = s
	end
end

-- ===== cartes =====

function HubGuideUI:OnFlags(flags)
	if type(flags) == "table" then
		self.flags = flags
	end
end

function HubGuideUI:IsOpen()
	return self.veil.Visible
end

function HubGuideUI:_showCard(title, text, count, nextLabel, skipVisible, targetId)
	local view = self.gui.AbsoluteSize
	local target = targetId and self.deps.getTarget and self.deps.getTarget(targetId) or nil
	local tr = nil
	if target and target.Visible ~= false then
		local p, s = target.AbsolutePosition, target.AbsoluteSize
		if p and s then
			tr = { x = p.X, y = p.Y, w = s.X, h = s.Y, right = p.X + s.X, bottom = p.Y + s.Y }
		end
	end
	local top = self.deps.getTop and self.deps.getTop() or 0
	local L = HubGuide.cardRect(view.X, view.Y, top, tr)
	applyRect(self.card, L.Card)
	local m = 12
	self.cardTitle.Position = UDim2.fromOffset(m, 8)
	self.cardTitle.Size = UDim2.new(1, -2 * m - 60, 0, 32)
	self.cardTitle.Text = title
	self.cardCount.Position = UDim2.new(1, -m - 60, 0, 10)
	self.cardCount.Size = UDim2.fromOffset(60, 24)
	self.cardCount.Text = count or ""
	self.cardText.Position = UDim2.fromOffset(m, 44)
	self.cardText.Size = UDim2.new(1, -2 * m, 1, -(44 + 44 + 2 * m))
	self.cardText.Text = text
	local function rel(r)
		return { x = r.x - L.Card.x, y = r.y - L.Card.y, w = r.w, h = r.h }
	end
	applyRect(self.next, rel(L.Next))
	applyRect(self.skip, rel(L.Skip))
	self.next.Text = nextLabel
	self.skip.Visible = skipVisible
	if tr then
		self.ring.Visible = true
		applyRect(self.ring, { x = tr.x - 6, y = tr.y - 6, w = tr.w + 12, h = tr.h + 12 })
	else
		self.ring.Visible = false
	end
	self.veil.Visible = true
	self.help.Visible = false
	ZStack.fix(self.veil)
end

-- Accueil des menus. fromHelp : demande du joueur (bouton « ? Aide »), toujours montre.
function HubGuideUI:ShowIntro(fromHelp)
	self.intro = { Index = 1, Done = false, FromHelp = fromHelp == true, Kind = "menu" }
	self:_renderIntro()
end

function HubGuideUI:_renderIntro()
	local st = self.intro
	local c = HubGuide.CARDS[st.Index]
	self:_showCard(c.Title, c.Text, HubGuide.counter(st.Index), HubGuide.nextLabel(st.Index), true, c.Target)
end

function HubGuideUI:_advance(action)
	local st = self.intro
	if not st then
		self:Close()
		return
	end
	if st.Kind == "variant" then
		self:Close()
		return
	end
	local nextState = HubGuide.step(st, action)
	nextState.Kind, nextState.FromHelp = st.Kind, st.FromHelp
	self.intro = nextState
	if nextState.Done then
		self:Close()
		if self.deps.onSeen then
			self.deps.onSeen(HubGuide.FLAG_MENU) -- vu une fois (passe ou termine) : ne revient plus tout seul
		end
		if self.flags then
			self.flags[HubGuide.FLAG_MENU] = true
		end
	else
		self:_renderIntro()
	end
end

-- Carte « premiere variante ».
function HubGuideUI:ShowVariant(variant)
	self.intro = { Index = 1, Done = false, Kind = "variant" }
	self:_showCard("Variante !", HubGuide.variantText(variant), "", "OK", false, "Collection")
	if self.deps.onSeen then
		self.deps.onSeen(HubGuide.FLAG_VARIANT)
	end
	if self.flags then
		self.flags[HubGuide.FLAG_VARIANT] = true
	end
end

function HubGuideUI:Close()
	self.veil.Visible = false
	self.intro = nil
end

-- Appele par le client a chaque synchronisation du bateau : propose l'accueil si le drapeau serveur dit « pas vu ».
function HubGuideUI:MaybeOffer(tutorialFinished, inHub, panelOpen)
	if self.veil.Visible or not self.flags then
		return false
	end
	if HubGuide.shouldOffer(self.flags[HubGuide.FLAG_MENU], tutorialFinished, inHub, panelOpen) then
		self:ShowIntro(false)
		return true
	end
	return false
end

-- Premiere variante non Base capturee : carte d'explication une seule fois par profil.
function HubGuideUI:MaybeVariant(before, now, byId, inHub)
	if not self.flags or self.flags[HubGuide.FLAG_VARIANT] ~= false or self.veil.Visible or not inHub then
		return false
	end
	local v = HubGuide.newVariant(before, now, byId)
	if v then
		self:ShowVariant(v)
		return true
	end
	return false
end

return HubGuideUI
