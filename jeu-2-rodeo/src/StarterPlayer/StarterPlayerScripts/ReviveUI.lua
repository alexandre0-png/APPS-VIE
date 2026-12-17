-- ReviveUI : panneau « Continuer ? » (client). Apparait a chaque defaite (3 revives par course au plus). Deux voies :
-- Revive (produit Robux, valide par recu) a gauche et Seconde chance en PIECES (une par course ; le serveur decide :
-- solde, limites, debit et reapparition ensemble) a droite, croix pour refuser. Contenu mis en forme par ReviveView (pur).
-- Fond assombri (voile) + flou temporaire de la camera, animation d'entree (UIScale, Enum.EasingStyle.Back).
-- Les refus du serveur (« Pas assez de pièces… ») s'affichent DANS le panneau (jamais caches dessous).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local MenuSkin = require(WildRush:WaitForChild("MenuSkin")) -- identite des menus
local Theme = require(WildRush:WaitForChild("Theme"))
local ReviveView = require(WildRush:WaitForChild("ReviveView"))
local Revive = require(WildRush:WaitForChild("Revive"))
local HudText = require(WildRush:WaitForChild("HudText"))
local ButtonGuard = require(WildRush:WaitForChild("ButtonGuard"))
local UiKit = require(script.Parent:WaitForChild("UiKit"))

local ReviveUI = {}
ReviveUI.__index = ReviveUI

local GREY = Color3.fromRGB(90, 90, 90)
local GOLD = Color3.fromRGB(205, 150, 40)

local function text(parent, name, position, size, color)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Position = position
	label.Size = size
	label.TextColor3 = color or UiKit.WHITE
	label.TextScaled = false
	label.TextWrapped = true
	label.TextStrokeTransparency = 1
	label.Font = UiKit.FONT
	label.ZIndex = 21
	UiKit.stroke(label, 2)
	label.Parent = parent
	return label
end

local function actionButton(parent, name, color, round)
	local b = Instance.new("TextButton")
	b.Name = name
	b.BackgroundColor3 = color
	b.TextColor3 = UiKit.WHITE
	b.TextScaled = false
	b.TextYAlignment = Enum.TextYAlignment.Bottom
	b.Font = UiKit.FONT
	b.AutoButtonColor = true
	b.Active = true
	b.ZIndex = 21
	b.Parent = parent
	UiKit.round(b, 12)
	UiKit.stroke(b, 2)
	local caption = Instance.new("TextLabel")
	caption.Name = "Caption"
	caption.BackgroundTransparency = 1
	caption.Position = UDim2.new(0, 4, 0, 3)
	caption.Size = UDim2.new(1, -8, 0.5, -3) -- deux lignes possibles (« SECONDE CHANCE » sur un telephone)
	caption.TextColor3 = UiKit.WHITE
	caption.TextScaled = false
	caption.TextSize = UiKit.minText() -- 16 px, 18 px sur console
	caption.Font = UiKit.FONT
	caption.TextWrapped = true
	caption.ZIndex = 22
	caption.Parent = b
	-- icone dessinee (aucune police speciale) : disque dore (pieces) ou losange vert (Robux)
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 30)
	pad.Parent = b
	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.AnchorPoint = Vector2.new(0, 0.5)
	badge.Position = UDim2.new(0, -26, 0.62, 0)
	badge.Size = UDim2.fromOffset(20, 20)
	badge.BackgroundColor3 = round and Color3.fromRGB(255, 210, 60) or Color3.fromRGB(90, 200, 100)
	badge.Rotation = round and 0 or 45
	badge.ZIndex = 22
	badge.Parent = b
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(round and 0.5 or 0, round and 0 or 4)
	corner.Parent = badge
	UiKit.stroke(badge, 2)
	return b, caption
end

-- deps = { onBuy(productId), onCoins(), onSkip() }
function ReviveUI.new(gui, deps)
	local self = setmetatable({ deps = deps, token = 0, blurToken = 0, productId = nil }, ReviveUI)
	self.guard = ButtonGuard.new() -- anti-rebond des deux offres (retour v103 : double clic = deux demandes)
	self.gui = gui
	local frame = Instance.new("Frame")
	frame.Name = "ReviveOffer"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.new(0.5, 0, 0.6, 0)
	frame.Size = UDim2.new(0, 400, 0, 260)
	frame.BackgroundColor3 = UiKit.UI.Panel -- identite : planches (etait violet)
	frame.BackgroundTransparency = 0 -- retour v98 S3 : panneau plein, jamais translucide
	frame.Visible = false
	frame.ZIndex = 20
	frame.Parent = gui
	UiKit.round(frame, Theme.Radius.Panel)
	UiKit.stroke(frame, Theme.Stroke.Panel, UiKit.UI.PanelEdge) -- style unique des menus (refonte C2)
	MenuSkin.panel(frame) -- identite : planches, cadre a equerres de laiton
	self.frame = frame
	self.title = text(frame, "ReviveTitle", UDim2.new(0.1, 0, 0.02, 0), UDim2.new(0.8, 0, 0.2, 0))
	self.count = text(frame, "ReviveCount", UDim2.new(0.3, 0, 0.2, 0), UDim2.new(0.4, 0, 0.26, 0))
	self.sub = text(frame, "ReviveSub", UDim2.new(0.05, 0, 0.46, 0), UDim2.new(0.9, 0, 0.12, 0))
	self.buy, self.buyCaption = actionButton(frame, "ReviveBuy", Color3.fromRGB(150, 95, 215), false)
	self.coins, self.coinsCaption = actionButton(frame, "ReviveCoins", Color3.fromRGB(70, 130, 210), true)
	local skip = Instance.new("TextButton") -- croix rouge dans le coin, DANS le panneau (jamais hors ecran)
	skip.Name = "ReviveSkip"
	skip.Text = "X"
	skip.AnchorPoint = Vector2.new(0.5, 0.5)
	skip.Position = UDim2.new(1, -26, 0, 26)
	skip.Size = UDim2.new(0, 48, 0, 48)
	skip.BackgroundColor3 = UiKit.rgb(Theme.Buttons.Red.Face)
	skip.TextColor3 = UiKit.WHITE
	skip.TextScaled = true
	UiKit.limitText(skip, UiKit.MIN_TEXT, 32) -- croix lisible, jamais sous la police minimale
	skip.Font = UiKit.FONT
	skip.Active = true
	skip.ZIndex = 23
	skip.Parent = frame
	UiKit.round(skip, 24)
	UiKit.stroke(skip, 2)
	self.skip = skip

	local veil = Instance.new("Frame")
	veil.Name = "ReviveVeil"
	veil.Size = UDim2.new(1, 0, 1, 0)
	veil.BackgroundColor3 = Color3.fromRGB(20, 14, 34)
	veil.BackgroundTransparency = 1
	veil.BorderSizePixel = 0
	veil.Active = true -- avale les touches : le jeu derriere est fige visuellement
	veil.Visible = false
	veil.ZIndex = 19
	veil.Parent = gui
	self.veil = veil
	self.scale = Instance.new("UIScale")
	self.scale.Parent = frame
	local blur = Instance.new("BlurEffect")
	blur.Name = "WRReviveBlur"
	blur.Size = 0
	blur.Enabled = false
	blur.Parent = game:GetService("Lighting")
	self.blur = blur

	self.buy.Activated:Connect(function()
		if self.productId and self.guard:try("Buy", ButtonGuard.WINDOW.Revive) then
			deps.onBuy(self.productId)
		end
	end)
	self.coins.Activated:Connect(function()
		if not self.guard:try("Coins", ButtonGuard.WINDOW.Revive) then
			return
		end
		deps.onCoins() -- demande seulement : le serveur controle et debite
	end)
	skip.Activated:Connect(function()
		self:Hide()
		deps.onSkip()
	end)
	return self
end

function ReviveUI:IsVisible()
	return self.frame.Visible
end

function ReviveUI:SetBackdrop(on)
	self.blurToken += 1
	local token = self.blurToken
	local info = TweenInfo.new(on and 0.35 or 0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	if on then
		self.veil.Active = true
		self.veil.Visible = true
		self.blur.Enabled = true
		TweenService:Create(self.veil, info, { BackgroundTransparency = 0.5 }):Play()
		TweenService:Create(self.blur, info, { Size = 16 }):Play()
		self.scale.Scale = 0.8
		TweenService:Create(self.scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Scale = 1,
		}):Play()
	else
		-- retour v103 (IMPL-BOUTONS) : pendant le fondu de sortie (0,25 s), le voile presque transparent restait Active et
		-- avalait les touches (saut perdu juste apres la seconde chance ou la croix) : il n'intercepte plus rien
		self.veil.Active = false
		TweenService:Create(self.veil, info, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(self.blur, info, { Size = 0 }):Play()
		task.delay(0.25, function()
			if self.blurToken == token then
				-- etat final force (retour v98 S3) : voile et flou retires meme si leurs tweens ont ete interrompus
				self.veil.BackgroundTransparency = 1
				self.veil.Visible = false
				self.blur.Size = 0
				self.blur.Enabled = false
			end
		end)
	end
end

-- Tailles en pixels selon l'ecran (portrait : presque toute la largeur) ; appele aussi a chaque changement de taille.
function ReviveUI:Layout()
	local size = self.gui.AbsoluteSize
	local view = ReviveView.layout(size.X, size.Y)
	self.frame.Size = UDim2.new(0, view.Panel.w, 0, view.Panel.h)
	self.title.TextSize = view.TitleSize
	self.count.TextSize = view.CountSize
	self.sub.TextSize = math.max(16, math.floor(view.Panel.h * 0.065))
	local bh = view.ButtonH
	self.buy.Position = UDim2.new(0.04, 0, 1, -(bh + 12))
	self.buy.Size = UDim2.new(0.44, 0, 0, bh)
	self.coins.Position = UDim2.new(0.52, 0, 1, -(bh + 12))
	self.coins.Size = UDim2.new(0.44, 0, 0, bh)
end

function ReviveUI:Hide()
	self.token += 1
	if self.frame.Visible then
		self:SetBackdrop(false)
	end
	self.frame.Visible = false
	self.feedback = nil
end

-- Refus du serveur pendant l'offre (ex. pieces insuffisantes) : remplace le sous-titre quelques secondes.
function ReviveUI:Feedback(message)
	self.feedback = message
	self.feedbackUntil = os.clock() + 3
	self.sub.Text = message
end

function ReviveUI:Show(info)
	if not self.frame.Visible then
		self.guard = ButtonGuard.new() -- nouvelle offre : aucun anti-rebond herite de la precedente
	end
	self:Layout()
	self.productId = info.ProductId
	self.deadline = os.clock() + (tonumber(info.Seconds) or 10)
	self.buying = false
	local frame = self.frame
	local function render()
		local view = ReviveView.model(info, ReviveView.remaining(self.deadline, os.clock()))
		self.title.Text = view.Title
		self.count.Text = view.CountText
		self.count.TextColor3 = view.Urgent and Color3.fromRGB(255, 120, 100) or UiKit.WHITE
		if self.feedback and os.clock() < (self.feedbackUntil or 0) then
			self.sub.Text = self.feedback
		elseif self.buying then
			self.sub.Text = ReviveView.BuyingSub -- fenetre d'achat Roblox ouverte : l'offre attend
		else
			self.sub.Text = view.Sub
		end
		self.buy.Visible = view.Buy.Visible
		self.buy.Text = view.Buy.Text
		self.buyCaption.Text = view.Buy.Caption
		-- prix en pieces affiche AVANT confirmation ; grise (et refusee par le serveur) si le solde ou les limites l'interdisent
		self.coins.Visible = view.Coins.Visible
		self.coins.Text = HudText.coins(tonumber(view.Coins.Text) or 0) .. " PIÈCES"
		self.coinsCaption.Text = view.Coins.Caption
		self.coins.BackgroundColor3 = view.Coins.Enabled and GOLD or GREY
		self.coinsEnabled = view.Coins.Enabled -- manette : A vise le bouton achetable (IMPL-REVIVE)
		-- le texte du bouton ne deborde jamais : taille bornee par la largeur du bouton (44 % du panneau)
		local buttonW = frame.Size.X.Offset * 0.44 - 12 - 30 -- moins le rembourrage de l'icone
		for _, b in ipairs({ self.buy, self.coins }) do
			local chars = math.max(utf8.len(b.Text) or #b.Text, 1)
			b.TextSize = math.clamp(
				math.floor(buttonW / (chars * 0.62)),
				16,
				math.clamp(math.floor(frame.Size.Y.Offset * 0.14), 18, 30)
			)
		end
		return view.Count
	end
	self.render = render
	render()
	if not frame.Visible then
		self:SetBackdrop(true)
	end
	frame.Visible = true
	self:Tick()
end

-- Boucle du compte a rebours (relancee quand le serveur prolonge ou raccourcit l'offre).
function ReviveUI:Tick()
	self.token += 1
	local token, frame, render = self.token, self.frame, self.render
	task.spawn(function()
		while self.token == token and frame.Visible and render do
			if render() <= 0 then
				break
			end
			task.wait(0.25)
		end
	end)
end

-- Le serveur a change la duree de l'offre (message « ReviveWait ») : fenetre d'achat Robux ouverte (prolongee, « Achat en
-- cours… ») ou fermee sans achat (quelques secondes). Le compte a rebours affiche suit toujours l'echeance du serveur.
function ReviveUI:Extend(info)
	if not self.frame.Visible or type(info) ~= "table" then
		return
	end
	self.deadline = os.clock() + math.max(tonumber(info.Seconds) or 0, 0)
	self.buying = info.Buying == true
	if not self.buying then
		self.guard:reset("Buy") -- achat annule : REPRENDRE est de nouveau cliquable tout de suite
	end
	self:Tick()
end

-- PROTECTION apres un revive (R30) : grand compte a rebours « 3 2 1 » au centre et halo blanc clignotant (~4 Hz) sur le
-- cavalier tant que dure l'invincibilite. Purement visuel : le serveur decide seul de la protection (Revive.PROTECT_SECONDS).
function ReviveUI:Protect(seconds, character)
	local total = tonumber(seconds) or 0
	if total <= 0 then
		return
	end
	local label = self.protectLabel
	if not label then
		label = text(self.gui, "ReviveProtect", UDim2.new(0.35, 0, 0.3, 0), UDim2.new(0.3, 0, 0.16, 0))
		label.TextScaled = true
		label.ZIndex = 18
		self.protectLabel = label
	end
	local halo = nil
	if character then
		halo = Instance.new("Highlight")
		halo.Name = "WRProtect"
		halo.FillColor = Color3.fromRGB(255, 255, 255)
		halo.OutlineColor = Color3.fromRGB(255, 240, 160)
		halo.DepthMode = Enum.HighlightDepthMode.Occluded
		halo.Parent = character
	end
	self.protectToken = (self.protectToken or 0) + 1
	local token = self.protectToken
	local start = os.clock()
	task.spawn(function()
		while self.protectToken == token do
			local left = total - (os.clock() - start)
			local digit = Revive.countdown(left)
			if not digit then
				break
			end
			label.Text = tostring(digit)
			label.Visible = true
			if halo then
				local on = math.floor((os.clock() - start) * 8) % 2 == 0
				halo.FillTransparency = on and 0.55 or 0.9
				halo.OutlineTransparency = on and 0 or 0.7
			end
			task.wait(0.06)
		end
		if self.protectToken == token then
			label.Visible = false
		end
		if halo then
			halo:Destroy()
		end
	end)
end

return ReviveUI
