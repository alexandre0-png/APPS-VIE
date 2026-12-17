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
local MenuKit = require(WildRush:WaitForChild("MenuKit")) -- interieur des panneaux (icones, barre de serie, etat vide)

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
	-- serie : icone etoile + « Série : n jours » + barre vers le prochain bonus ; horloge du serveur a droite
	self.streakIcon = MenuKit.picto(info, "StreakIcon", "calendrier", Theme.UI.Coin, nil, "+")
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

	-- retours v103 (U2, cause) : le bouton etait cree « desactive » (bigButton enabled=false => Active=false) et rien ne le
	-- reactivait ; dans Roblox un GuiButton Active=false ne declenche JAMAIS Activated : RECLAMER ne faisait rien. Il est
	-- maintenant toujours actif ; un clic sur un jour non reclamable affiche une explication (RC.clickText).
	local claim = UiKit.bigButton(root, "ClaimButton", "CHARGEMENT…", "Play", true, 20)
	claim.Active = true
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
				self:Watchdog()
			end
		end
	end)
	return self
end

function CalendarUI:IsOpen()
	return self.open
end

CalendarUI.REPLY_TIMEOUT = 5 -- s sans reponse a une reclamation : message + nouvelle demande de vue
CalendarUI.VIEW_TIMEOUT = 4 -- s sans vue a l'ouverture : message + nouvelle demande

-- Filet : jamais d'attente muette. Reclamation sans reponse ou vue absente : message clair et nouvelle demande de vue.
function CalendarUI:Watchdog(now)
	now = now or os.clock()
	if self.pending and now - (self.pendingAt or now) >= CalendarUI.REPLY_TIMEOUT then
		self.pending = nil
		self:_say(RC.reasonText("timeout"))
		self:_askView(now)
		return "timeout"
	end
	if not self.view and now - (self.viewAskedAt or now) >= CalendarUI.VIEW_TIMEOUT then
		self:_say(RC.reasonText("loading"))
		self:_askView(now)
		return "noview"
	end
	return nil
end

function CalendarUI:_askView(now)
	self.viewAskedAt = now or os.clock()
	if self.deps.send then
		self.deps.send({ action = "view" })
	end
end

-- Message visible dans le panneau (et en notification par le client via deps.toast).
function CalendarUI:_say(msg)
	self.lastMessage = msg
	if msg and self.deps.toast then
		pcall(self.deps.toast, msg)
	end
	if self.open then
		self:Render()
	end
	return msg
end

function CalendarUI:Open()
	self.open = true
	self.root.Visible = true
	self.pending = nil
	self.openedStamp = (self.openedStamp or 0) + 1
	self.lastMessage = nil
	self.viewAskedAt = os.clock()
	UiKit.popIn(self.root)
	self:Render()
	self:_askView() -- vue fraiche du serveur (jour, serie, horloge)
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

-- Resultat d'une reclamation : message court, TOUJOURS (gain ou raison du refus, RC.resultText) ; le rendu suit la
-- nouvelle vue du serveur.
function CalendarUI:OnResult(res)
	local msg = RC.resultText(res)
	if msg == nil then
		return nil
	end
	self.pending = nil
	self.lastMessage = msg
	if self.open then
		self:Render()
	end
	return msg
end

function CalendarUI:Claim(day)
	-- demande en cours : bloquee au plus PENDING_TIMEOUT s (sans reponse du serveur, le bouton est rendu)
	if self.pending and os.clock() - (self.pendingAt or 0) < CalendarUI.PENDING_TIMEOUT then
		return false -- un double clic n'envoie rien de plus
	end
	self.pending = nil
	local v = self.view
	day = day or (v and RC.defaultDay(v))
	local why = RC.clickText(v, day)
	if why then
		-- jour non reclamable (deja pris, futur, vue absente) : explication locale, jamais de silence
		if not v then
			self:_askView()
		end
		self:_say(why)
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
	self.narrowInfo = L.Info.w < 420 -- telephone : l'horloge prend plus de place, textes plus courts
	local half = math.floor((L.Info.w - 24) * (self.narrowInfo and 0.42 or 0.55))
	local is = math.min(30, L.Info.h - 16)
	UiKit.place(self.streakIcon, { x = 10, y = 8, w = is, h = is })
	UiKit.place(self.streakLabel, { x = 16 + is, y = 2, w = half - is - 6, h = L.Info.h - 4 })
	self.streakBarRect = { x = 16 + is, y = L.Info.h - 24, w = half - is - 6, h = 18 }
	UiKit.place(self.clockLabel, { x = 12 + half, y = 0, w = L.Info.w - 24 - half, h = L.Info.h })
	local ts = math.max(L.TextSize, MenuKit.minText())
	self.streakLabel.TextSize, self.clockLabel.TextSize = ts, MenuKit.minText() -- horloge : information secondaire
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
	-- relief : levre sombre en bas de la case (comme les boutons) ; numero du jour en haut a gauche
	local lip = Instance.new("Frame")
	lip.Name = "Lip"
	lip.BackgroundColor3 = UiKit.UI.PanelEdge
	lip.BackgroundTransparency = 0.45
	lip.BorderSizePixel = 0
	lip.Active = false
	lip.AnchorPoint = Vector2.new(0, 1)
	lip.Position = UDim2.new(0, 0, 1, 0)
	lip.Size = UDim2.new(1, 0, 0, 4)
	lip.Parent = c
	UiKit.round(lip, 10)
	local num = UiKit.text(c, "Num", "J" .. day, 16, UiKit.WHITE, Enum.TextXAlignment.Left)
	num.TextWrapped = false
	num.Position = UDim2.fromOffset(6, 2)
	num.Size = UDim2.new(1, -12, 0, 20)
	local coins = UiKit.text(c, "Coins", "", 16, UiKit.UI.Coin, Enum.TextXAlignment.Center)
	coins.TextWrapped = false
	coins.Position = UDim2.new(0, 2, 1, -24)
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
	-- etats en pictos a silhouettes differentes (menus pictos, T11) : pret = etat_pret (sceau), fait = etat_termine
	-- (ecusson), futur = etat_bloque (octogone) ; taille posee au rendu (>= 28 px)
	local done = UIImageKit.image(c, "DoneIcon", "etat_termine", UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.5, 0.5))
	local lock = UIImageKit.image(c, "LockIcon", "etat_bloque", UDim2.fromScale(0.5, 0.48), UDim2.fromScale(0.36, 0.36))
	local ready = UIImageKit.image(c, "ReadyIcon", "etat_pret", UDim2.fromScale(0.5, 0.48), UDim2.fromScale(0.4, 0.4))
	for key, img in pairs({ etat_termine = done, etat_bloque = lock, etat_pret = ready }) do
		img:SetAttribute("Picto", key)
	end
	c.Activated:Connect(function()
		local d = self.view and self.view.Days and self.view.Days[day]
		if d and self.selected == day then
			self:Claim(day) -- second toucher sur le jour choisi : reclamation directe (ou explication du refus)
		else
			self.selected = day
			self:Render()
		end
	end)
	c = {
		button = c,
		num = num,
		coins = coins,
		decor = decor,
		done = done,
		lock = lock,
		ready = ready,
		stroke = stroke,
	}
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
		self.narrowInfo and "Suivant : %s\n%s" or "Jour suivant : %s\nServeur : %s",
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
	if self.streakBar then
		self.streakBar:Destroy()
		self.streakBar = nil
	end
	if not v or type(v.Days) ~= "table" then
		self.clockLabel.Text = ""
		self.streakLabel.Text = self.lastMessage or "Chargement…"
		self.claim.Text = "CHARGEMENT…"
		UiKit.setButtonKind(self.claim, "Off", false)
		self.claim.Active = true
		-- etat d'attente illustre dans la grille (jamais une zone vide)
		if not self.emptyState then
			local gw, gh = L.Grid.w, math.max(L.Grid.h, 120)
			self.emptyState =
				MenuKit.empty(self.grid, "EmptyState", "calendar", { x = 0, y = 0, w = gw, h = math.min(gh, 170) })
		end
		self.emptyState.Visible = true
		return
	end
	if self.emptyState then
		self.emptyState:Destroy()
		self.emptyState = nil
	end
	self.selected = self.selected or RC.defaultDay(v)
	local streakText = v.Streak > 0 and string.format("Série : %d jour%s", v.Streak, v.Streak > 1 and "s" or "")
		or "Série : réclame aujourd’hui"
	local nb = v.NextBonus
	if nb and nb.Coins > 0 then
		streakText ..= string.format(" · bonus %d j", nb.At)
	end
	self.streakLabel.Text = self.lastMessage and (self.lastMessage .. "\n" .. streakText) or streakText
	-- barre de serie vers le prochain bonus (icone de piece), seulement sans message et si la case est assez haute
	local sb = self.streakBarRect
	if not self.lastMessage and nb and nb.Coins > 0 and sb and sb.w >= 90 and L.Info.h >= 52 then
		-- le bonus est dit par la barre (n/N + piece) ; coupe au separateur (une classe [^·] couperait aussi l'espace
		-- insecable : octets UTF-8 communs)
		local cut = string.find(streakText, " · ", 1, true)
		self.streakLabel.Text = cut and string.sub(streakText, 1, cut - 1) or streakText
		self.streakLabel.TextWrapped = false
		self.streakLabel.TextTruncate = Enum.TextTruncate.AtEnd
		self.streakLabel.TextSize = MenuKit.minText()
		self.streakLabel.Size = UDim2.fromOffset(sb.w, L.Info.h - 28)
		self.streakBar =
			MenuKit.segBar(self.info, "StreakBar", v.Streak, nb.At, sb, { reward = "piece", textSize = 16 })
	end
	self:Tick()
	for _, d in ipairs(v.Days) do
		local c = cellFor(self, d.Day)
		local r = RC.cellRect(L, d.Day)
		UiKit.place(c.button, r)
		c.button.BackgroundColor3 = COLORS[d.Status] or COLORS.locked
		c.button.BackgroundTransparency = d.Status == "locked" and 0.25 or 0
		c.coins.Text = "+" .. HudText.coins(d.Coins)
		c.coins.TextSize = math.max(L.TextSize > 18 and 18 or 16, MenuKit.minText())
		c.decor.Visible = d.Decor ~= nil or d.Exclusive ~= nil
		local ps = math.clamp(math.floor(math.min(r.w, r.h - 44) * 0.9), 28, 44) -- entre le numero et le gain
		for key, img in pairs({ claimed = c.done, locked = c.lock, ready = c.ready }) do
			img.Visible = d.Status == key
			img.Size = UDim2.fromOffset(ps, ps)
			img.Position = UDim2.new(0.5, 0, 0.5, -2)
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
		textValue, enabled = "Horloge du serveur en retard", false
	end
	local waiting = self.pending ~= nil and os.clock() - (self.pendingAt or 0) < CalendarUI.PENDING_TIMEOUT
	self.claim.Text = waiting and "…" or textValue
	UiKit.setButtonKind(self.claim, enabled and "Play" or "Off", enabled)
	self.claim.Active = true -- toujours cliquable : un jour non reclamable donne une explication (U2)
	ZStack.fix(self.root)
end

return CalendarUI
