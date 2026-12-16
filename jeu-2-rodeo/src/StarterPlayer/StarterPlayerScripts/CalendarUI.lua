-- CalendarUI : panneau « Calendrier » du bateau (calendrier de retour, Jeu-2-Rodeo-IMPL-CALENDRIER.md).
-- Dessine uniquement la vue du serveur (ZooView.Return, ReturnCalendar.view) : 30 cases (une semaine par ligne si la place
-- le permet), aujourd'hui en evidence, jours passes a rattraper en vert, serie de connexion et horloge serveur (UTC).
-- Le client n'envoie QUE { action = "returnClaim", day = n } (remote ZooAction) : montants, jour courant, serie et
-- horloge sont decides par le serveur. Aucune offre Robux, aucun achat, aucun tirage.
-- Panneau pose par HudLayout.panel (zone sure commune, croix >= 48 px), style C2 (UiKit), ZStack (contenu devant).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local Theme = require(WildRush:WaitForChild("Theme"))
local HudLayout = require(WildRush:WaitForChild("HudLayout"))
local HudText = require(WildRush:WaitForChild("HudText"))
local ZStack = require(WildRush:WaitForChild("ZStack"))
local UIImageKit = require(WildRush:WaitForChild("UIImageKit"))
local RC = require(WildRush:WaitForChild("ReturnCalendar"))
local UiKit = require(script.Parent:WaitForChild("UiKit"))

local CalendarUI = {}
CalendarUI.__index = CalendarUI

local Z = 30 -- comme les autres panneaux du bateau (sous le guide, 70)
CalendarUI.PENDING_TIMEOUT = 6 -- s : reclamation sans reponse du serveur -> bouton rendu (IMPL-BOUTONS)

local COLORS = {
	ready = UiKit.rgb(Theme.Buttons.Play.Face),
	claimed = UiKit.rgb(Theme.UI.CardDull),
	locked = UiKit.rgb(Theme.UI.PanelDeep),
	today = UiKit.rgb(Theme.Buttons.Gold.Face),
}

-- deps = { send = fn(request), onClose = fn(), getCoins = fn() -> number }
function CalendarUI.new(gui, deps)
	local self = setmetatable({ gui = gui, deps = deps or {}, open = false, view = nil, receivedAt = 0 }, CalendarUI)
	local root = UiKit.panel(gui, "CalendarPanel")
	root.Visible = false
	root.ZIndex = Z
	root:SetAttribute("OpaqueBg", 0)
	self.root = root

	local bar, title = UiKit.titleBar(root, "TitleBar", "Calendrier", 28)
	title.TextXAlignment = Enum.TextXAlignment.Left
	self.titleBar, self.title = bar, title
	local close = UiKit.bigButton(root, "Close", "X", "Red", true, 24)
	close.Activated:Connect(function()
		if self.deps.onClose then
			self.deps.onClose()
		else
			self:Close()
		end
	end)
	UIImageKit.closeImage(close)
	self.close = close

	-- bandeau d'infos : serie (gauche), prochain jour et horloge serveur (droite)
	local info = UiKit.card(root, "Info", UiKit.UI.PanelDeep)
	self.info = info
	self.streakLabel = UiKit.text(info, "Streak", "", 18, UiKit.UI.Text)
	self.clockLabel = UiKit.text(info, "Clock", "", 18, UiKit.UI.TextMuted, Enum.TextXAlignment.Right)

	local grid = Instance.new("ScrollingFrame")
	grid.Name = "Grid"
	grid.BackgroundTransparency = 1
	grid.BorderSizePixel = 0
	grid.ScrollBarThickness = 6
	grid.ScrollBarImageColor3 = UiKit.UI.PanelEdge
	grid.CanvasSize = UDim2.new()
	grid.Parent = root
	self.grid = grid

	local claim = UiKit.bigButton(root, "ClaimButton", "CHARGEMENT…", "Play", false, 20)
	claim.TextScaled = true
	UiKit.limitText(claim, Theme.MinText, 24)
	claim.Activated:Connect(function()
		self:Claim(self.selected)
	end)
	self.claim = claim
	self.cells = {}
	ZStack.watch(root)

	-- decompte local (une fois par seconde, ecran ouvert) ; jour suivant atteint : nouvelle vue demandee au serveur
	task.spawn(function()
		while true do
			task.wait(1)
			if self.open then
				self:Tick()
			end
		end
	end)
	return self
end

function CalendarUI:IsOpen()
	return self.open
end

function CalendarUI:Open()
	self.open = true
	self.root.Visible = true
	self.pending = nil
	self.openedStamp = (self.openedStamp or 0) + 1
	UiKit.popIn(self.root)
	self:Render()
	if self.deps.send then
		self.deps.send({ action = "view" }) -- vue fraiche du serveur (jour, serie, horloge)
	end
end

function CalendarUI:Close()
	self.open = false
	self.root.Visible = false
end

-- Vue du zoo recue (ZooView) : seule la partie Return sert ici.
function CalendarUI:OnView(view)
	if type(view) ~= "table" or type(view.Return) ~= "table" then
		return
	end
	self.view = view.Return
	self.receivedAt = os.clock()
	self.pending = nil
	if not (self.selected and self.view.Days and self.view.Days[self.selected]) then
		self.selected = nil
	end
	if self.selected and self.view.Days[self.selected].Status ~= "ready" then
		self.selected = nil -- le jour vient d'etre reclame : on passe au suivant
	end
	if self.open then
		self:Render()
	end
end

-- Resultat d'une reclamation : message court (le rendu suit la nouvelle vue du serveur).
function CalendarUI:OnResult(res)
	if type(res) ~= "table" or res.Action ~= "returnClaim" then
		return nil
	end
	self.pending = nil
	local msg
	if res.Ok then
		msg = "+" .. HudText.coins(res.Gained or 0) .. " pièces"
		if (res.StreakBonus or 0) > 0 then
			msg ..= " (bonus de série !)"
		end
	elseif res.Reason == "clock_back" then
		msg = "Horloge du serveur en retard : réessaie plus tard."
	elseif res.Reason == "credits_paused" then
		msg = "Récompenses en pause (synchronisation), réessaie dans un instant."
	elseif res.Reason == "busy" then
		msg = nil -- double clic : rien a dire
	else
		msg = "Réclamation impossible pour le moment."
	end
	self.lastMessage = msg
	if self.open then
		self:Render()
	end
	return msg
end

function CalendarUI:Claim(day)
	local v = self.view
	local d = v and day and v.Days and v.Days[day]
	-- demande en cours : bloquee au plus PENDING_TIMEOUT s (retour v103 : sans reponse du serveur, le bouton restait
	-- sur « … » jusqu'a la reouverture du panneau)
	if self.pending and os.clock() - (self.pendingAt or 0) < CalendarUI.PENDING_TIMEOUT then
		return false
	end
	self.pending = nil
	if not d or d.Status ~= "ready" then
		return false
	end
	self.pending = day
	self.pendingAt = os.clock()
	self.claim.Text = "…"
	if self.deps.send then
		self.deps.send({ action = "returnClaim", day = day })
	end
	return true
end

function CalendarUI:Layout()
	local size = self.gui.AbsoluteSize
	local P = HudLayout.panel(size.X, size.Y, UiKit.insets(), { frac = 0.62, maxW = 760, maxH = 720 })
	UiKit.place(self.root, P)
	UiKit.place(self.titleBar, { x = P.Margin, y = P.Title.y, w = P.w - 3 * P.Margin - P.Close.w, h = P.Close.h })
	self.title.TextSize = P.TitleSize
	UiKit.place(self.close, P.Close)
	local L = RC.layout(P.Body.w, P.Body.h, P.ButtonH, P.BodySize)
	local function at(r)
		return { x = P.Body.x + r.x, y = P.Body.y + r.y, w = r.w, h = r.h }
	end
	UiKit.place(self.info, at(L.Info))
	local half = math.floor((L.Info.w - 24) / 2)
	UiKit.place(self.streakLabel, { x = 12, y = 0, w = half, h = L.Info.h })
	UiKit.place(self.clockLabel, { x = 12 + half, y = 0, w = L.Info.w - 24 - half, h = L.Info.h })
	self.streakLabel.TextSize, self.clockLabel.TextSize = L.TextSize, L.TextSize
	UiKit.place(self.grid, at(L.Grid))
	self.grid.CanvasSize = UDim2.fromOffset(0, L.CanvasH)
	UiKit.place(self.claim, at(L.Button))
	self.L, self.P = L, P
	return L, P
end

local function cellFor(self, day)
	local c = self.cells[day]
	if c then
		return c
	end
	c = Instance.new("TextButton")
	c.Name = "Day" .. day
	c.Text = ""
	c.AutoButtonColor = true
	c.BorderSizePixel = 0
	c.Parent = self.grid
	UiKit.round(c, 10)
	local stroke = UiKit.stroke(c, 2, UiKit.UI.PanelEdge)
	if stroke then
		stroke.Name = "Edge"
	end
	local num = UiKit.text(c, "Num", "J" .. day, 16, UiKit.WHITE, Enum.TextXAlignment.Left)
	num.Position = UDim2.fromOffset(6, 2)
	num.Size = UDim2.new(1, -12, 0, 18)
	local coins = UiKit.text(c, "Coins", "", 16, UiKit.UI.Coin, Enum.TextXAlignment.Center)
	coins.Position = UDim2.new(0, 2, 1, -22)
	coins.Size = UDim2.new(1, -4, 0, 20)
	-- decor offert : pot de peinture (image Blender) ou petit losange dessine ; jour fait : coche ; futur : cadenas
	local decor = UIImageKit.image(c, "DecorIcon", "pot_peinture", UDim2.new(1, -12, 0, 12), UDim2.fromOffset(20, 20))
		or UiKit.shape(
			c,
			"DecorIcon",
			UiKit.rgb(Theme.Palette.Pink),
			UDim2.new(1, -12, 0, 12),
			UDim2.fromOffset(12, 12),
			45,
			2
		)
	local done = UIImageKit.image(c, "DoneIcon", "coche", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.5, 0.5))
	local lock = UIImageKit.image(c, "LockIcon", "cadenas", UDim2.fromScale(0.5, 0.48), UDim2.fromScale(0.36, 0.36))
	c.Activated:Connect(function()
		local d = self.view and self.view.Days and self.view.Days[day]
		if d and d.Status == "ready" and self.selected == day then
			self:Claim(day) -- second toucher sur le jour choisi : reclamation directe
		else
			self.selected = day
			self:Render()
		end
	end)
	c = { button = c, num = num, coins = coins, decor = decor, done = done, lock = lock, stroke = stroke }
	self.cells[day] = c
	return c
end

function CalendarUI:Tick()
	local v = self.view
	if not v then
		return
	end
	local elapsed = os.clock() - self.receivedAt
	local left = (v.NextDayIn or 0) - elapsed
	self.clockLabel.Text = string.format(
		"Jour suivant dans %s\nServeur : %s",
		RC.durationText(left),
		RC.utcText((v.ServerTime or 0) + elapsed)
	)
	if left <= 0 and not self.asked then
		self.asked = true
		if self.deps.send then
			self.deps.send({ action = "view" })
		end
	elseif left > 0 then
		self.asked = false
	end
end

function CalendarUI:Render()
	local L = self:Layout()
	local v = self.view
	if not v or type(v.Days) ~= "table" then
		self.streakLabel.Text = "Chargement…"
		self.clockLabel.Text = ""
		self.claim.Text = "CHARGEMENT…"
		UiKit.setButtonKind(self.claim, "Off", false)
		return
	end
	self.selected = self.selected or RC.defaultDay(v)
	local streakText = v.Streak > 0 and string.format("Série : %d jour%s", v.Streak, v.Streak > 1 and "s" or "")
		or "Série : réclame aujourd'hui pour commencer"
	local nb = v.NextBonus
	if nb and nb.Coins > 0 then
		streakText ..= string.format("\nBonus à %d jours : +%d", nb.At, nb.Coins)
	end
	self.streakLabel.Text = self.lastMessage and (self.lastMessage .. "\n" .. streakText:match("^[^\n]*")) or streakText
	self:Tick()
	for _, d in ipairs(v.Days) do
		local c = cellFor(self, d.Day)
		local r = RC.cellRect(L, d.Day)
		UiKit.place(c.button, r)
		c.button.BackgroundColor3 = COLORS[d.Status] or COLORS.locked
		c.button.BackgroundTransparency = d.Status == "locked" and 0.25 or 0
		c.coins.Text = "+" .. HudText.coins(d.Coins)
		c.coins.TextSize = L.TextSize > 18 and 18 or 16
		c.decor.Visible = d.Decor ~= nil or d.Exclusive ~= nil
		if c.done then
			c.done.Visible = d.Status == "claimed"
		end
		if c.lock then
			c.lock.Visible = d.Status == "locked"
		end
		if c.stroke then
			c.stroke.Color = d.Today and COLORS.today or UiKit.UI.PanelEdge
			c.stroke.Thickness = (d.Today or d.Day == self.selected) and 4 or 2
		end
		c.num.Text = d.Today and "Auj." or ("J" .. d.Day)
	end
	-- jour d'aujourd'hui visible dans la grille defilante
	local today = RC.cellRect(L, v.Today)
	local gridH = L.Grid.h
	-- retour v103 (IMPL-BOUTONS) : defilement vers aujourd'hui seulement a l'ouverture ou quand le jour change ; avant,
	-- chaque rendu (toucher d'une case, nouvelle vue) ramenait la grille sur aujourd'hui et la case visee bougeait
	-- sous le doigt (le second toucher tombait sur une autre case)
	local scrollKey = tostring(v.Today) .. "|" .. tostring(self.openedStamp)
	if today.bottom > gridH and self.scrolledKey ~= scrollKey then
		self.scrolledKey = scrollKey
		self.grid.CanvasPosition = Vector2.new(0, math.max(0, today.bottom - gridH))
	end
	local textValue, enabled = RC.buttonText(v, self.selected)
	local d = v.Days[self.selected]
	if d and d.Exclusive and d.Status ~= "claimed" then
		textValue ..= " + " .. d.Exclusive
	end
	if v.ClockBack then
		textValue, enabled = "HORLOGE DU SERVEUR EN RETARD", false
	end
	local waiting = self.pending ~= nil and os.clock() - (self.pendingAt or 0) < CalendarUI.PENDING_TIMEOUT
	self.claim.Text = waiting and "…" or textValue
	UiKit.setButtonKind(self.claim, enabled and "Play" or "Off", enabled)
	ZStack.fix(self.root)
end

return CalendarUI
