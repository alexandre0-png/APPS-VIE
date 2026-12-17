-- ModuleScript : StarterPlayerScripts/TradeUi   (lot 21 : échanges entre joueurs)
-- Interface client des échanges : liste des joueurs proches (bouton du menu Plus), invitation reçue (Accepter / Refuser), fenêtre à deux côtés « Ton offre » /
-- « Son offre » avec ton inventaire (touche un pet ou un œuf pour l'ajouter ou le retirer), pièces facultatives, bouton Confirmer bloqué quelques secondes après
-- chaque modification (anti « bait and switch »), état « Prêt » des deux côtés. Icônes PNG (IconKeys) ; sans icône publiée : pastille de couleur de rareté
-- (jamais d'emoji de créature). Mobile (tailles en échelle, gros boutons), manette (objets sélectionnables, B = annuler).
-- Le client n'envoie que des intentions sur l'action « trade » ({ op = "near" | "request" | "accept" | "decline" | "offer" | "confirm" | "unconfirm" | "cancel" }) ;
-- le SERVEUR décide de tout et répond sur le RemoteEvent « Trade ». Textes et états : module pur Shared/Trade. Aucune erreur ne sort d'ici.
local TradeUi = {}

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")
local UiStyle = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("UiStyle")) -- polish : texte borné, une seule fenêtre à la fois

local COL = {
	panel = Color3.fromRGB(34, 38, 52), card = Color3.fromRGB(52, 58, 78), stroke = Color3.fromRGB(90, 100, 130), text = Color3.fromRGB(240, 240, 245),
	muted = Color3.fromRGB(170, 175, 190), ok = Color3.fromRGB(70, 200, 110), off = Color3.fromRGB(80, 84, 96), cancel = Color3.fromRGB(200, 70, 70),
	pick = Color3.fromRGB(255, 205, 60), dark = Color3.fromRGB(20, 22, 30),
}

-- ctx = { Config, Trade, IconKeys, iconUrl(key) -> url|nil, player, gui, FONT, RAction, RTrade, playSound, Players }
function TradeUi.start(ctx)
	if type(ctx) ~= "table" or type(ctx.Trade) ~= "table" or ctx.gui == nil or ctx.RAction == nil or ctx.RTrade == nil then
		return nil
	end
	local Config, T, FONT = ctx.Config, ctx.Trade, ctx.FONT or Enum.Font.GothamBold
	local S = { view = nil, viewAt = 0, invites = {}, sel = {}, coins = 0, sendAt = 0, pendingSend = false, open = false }

	local function make(class, props, parent)
		local o = Instance.new(class)
		for k, v in pairs(props) do
			o[k] = v
		end
		o.Parent = parent
		return o
	end
	local function corner(o, r)
		make("UICorner", { CornerRadius = UDim.new(0, r or 10) }, o)
	end
	local function snd(key)
		if type(ctx.playSound) == "function" then
			pcall(ctx.playSound, key)
		end
	end
	local function fire(arg)
		pcall(function()
			ctx.RAction:FireServer("trade", arg)
		end)
	end
	-- polish : texte sombre sur les fonds clairs (vert, jaune) : le blanc sur vert était à peine lisible (contraste < 3:1)
	local function textOn(color)
		return (color == COL.ok or color == COL.pick) and COL.dark or COL.text
	end
	local function button(parent, text, color, props)
		local b = make("TextButton", { Font = FONT, TextSize = 16, TextWrapped = true, Text = text, BackgroundColor3 = color, TextColor3 = textOn(color), AutoButtonColor = true, Selectable = true, ZIndex = 52 }, parent)
		for k, v in pairs(props or {}) do
			b[k] = v
		end
		corner(b, 10)
		return b
	end
	local function label(parent, text, size, props)
		local l = make("TextLabel", { BackgroundTransparency = 1, Font = FONT, TextSize = size or 14, Text = text, TextColor3 = COL.text, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 52 }, parent)
		for k, v in pairs(props or {}) do
			l[k] = v
		end
		return l
	end
	local function tierColor(t)
		local def = Config.TIERS and Config.TIERS[t]
		return def and def.color or COL.stroke
	end
	local function iconOf(it)
		if type(it) ~= "table" then
			return nil
		end
		local key
		if it.k == "p" then
			key = ctx.IconKeys and ctx.IconKeys.species(Config.BESTIARY, it.p)
		else
			key = ctx.IconKeys and ctx.IconKeys.egg(it.t)
		end
		local ok, url = pcall(ctx.iconUrl, key)
		return ok and url or nil
	end
	-- Carte d'objet : icône PNG (ou pastille de rareté), nom, sous-titre.
	local function card(parent, it, sub, order)
		local f = make("Frame", { BackgroundColor3 = COL.card, LayoutOrder = order or 0, ZIndex = 52 }, parent)
		corner(f, 10)
		make("UIStroke", { Color = tierColor(it and it.tier), Thickness = 2 }, f)
		local url = iconOf(it)
		if url then
			make("ImageLabel", { BackgroundTransparency = 1, Image = url, Size = UDim2.new(0.42, 0, 0.62, 0), Position = UDim2.new(0.29, 0, 0.04, 0), ScaleType = Enum.ScaleType.Fit, ZIndex = 53 }, f)
		else
			local dot = make("Frame", { BackgroundColor3 = tierColor(it and it.tier), Size = UDim2.new(0.3, 0, 0.42, 0), Position = UDim2.new(0.35, 0, 0.12, 0), ZIndex = 53 }, f)
			make("UIAspectRatioConstraint", { AspectRatio = 1 }, dot)
			corner(dot, 999)
		end
		-- UI adaptative 2 : texte ajusté BORNÉ (avant : TextScaled sans limite, illisible ou énorme selon la case)
		UiStyle.fit(Instance, label(f, T.itemTitle(Config, it), 13, { Size = UDim2.new(0.94, 0, 0.26, 0), Position = UDim2.new(0.03, 0, 0.64, 0), TextXAlignment = Enum.TextXAlignment.Center }), 13, 11)
		if sub then
			UiStyle.fit(Instance, label(f, sub, 12, { Size = UDim2.new(0.94, 0, 0.12, 0), Position = UDim2.new(0.03, 0, 0.88, 0), TextXAlignment = Enum.TextXAlignment.Center, TextColor3 = COL.muted }), 12, 10)
		end
		return f
	end

	---------------------------------------------------------------- construction
	local okBuild = pcall(function()
		S.root = make("ScreenGui", { Name = "TradeUi", ResetOnSpawn = false, DisplayOrder = 40, IgnoreGuiInset = false }, ctx.gui.Parent or ctx.gui)
		-- invitation reçue
		S.invite = make("Frame", { Name = "Invite", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 70), Size = UDim2.new(0.9, 0, 0, 100), BackgroundColor3 = COL.panel, Visible = false, ZIndex = 50 }, S.root)
		make("UISizeConstraint", { MaxSize = Vector2.new(420, 100) }, S.invite)
		corner(S.invite, 14)
		make("UIStroke", { Color = COL.pick, Thickness = 2 }, S.invite)
		S.inviteText = label(S.invite, "", 16, { Size = UDim2.new(1, -20, 0, 40), Position = UDim2.new(0, 10, 0, 6) })
		S.inviteYes = button(S.invite, "Accepter", COL.ok, { Size = UDim2.new(0.5, -15, 0, 44), Position = UDim2.new(0, 10, 1, -50) }) -- UI adaptative 2 : 44 px (était 40)
		S.inviteNo = button(S.invite, "Refuser", COL.cancel, { Size = UDim2.new(0.5, -15, 0, 44), Position = UDim2.new(0.5, 5, 1, -50) })
		-- liste des joueurs proches
		S.picker = make("Frame", { Name = "Picker", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.9, 0, 0.6, 0), BackgroundColor3 = COL.panel, Visible = false, ZIndex = 50, Active = true }, S.root)
		make("UISizeConstraint", { MaxSize = Vector2.new(440, 420) }, S.picker)
		corner(S.picker, 16)
		make("UIStroke", { Color = COL.stroke, Thickness = 3 }, S.picker)
		label(S.picker, "Échanger avec un joueur", 20, { Size = UDim2.new(1, -70, 0, 34), Position = UDim2.new(0, 14, 0, 8) })
		S.pickerSub = label(S.picker, "", 13, { Size = UDim2.new(1, -28, 0, 34), Position = UDim2.new(0, 14, 0, 40), TextColor3 = COL.muted, TextYAlignment = Enum.TextYAlignment.Top })
		S.pickerClose = button(S.picker, "✕", COL.cancel, { Size = UDim2.fromOffset(44, 44), Position = UDim2.new(1, -52, 0, 6) }) -- lot 26 (P4-6) : 44 px
		S.pickerList = make("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, -28, 1, -90), Position = UDim2.new(0, 14, 0, 80), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, ZIndex = 51 }, S.picker)
		make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, S.pickerList)
		-- fenêtre d'échange
		S.win = make("Frame", { Name = "TradeWindow", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.96, 0, 0.9, 0), BackgroundColor3 = COL.panel, Visible = false, ZIndex = 50, Active = true }, S.root)
		make("UISizeConstraint", { MaxSize = Vector2.new(760, 620) }, S.win)
		corner(S.win, 16)
		make("UIStroke", { Color = COL.stroke, Thickness = 3 }, S.win)
		S.title = label(S.win, "Échange", 20, { Size = UDim2.new(1, -24, 0, 30), Position = UDim2.new(0, 12, 0, 6) })
		-- UI adaptative 2 : titre fixe, CORPS À DÉFILEMENT (les deux offres, la consigne, l'inventaire), boutons fixes en bas ; positions de UiStyle.tradeRects
		-- (appliquées par fitWindow). Avant : sur téléphone l'inventaire mesurait 0,64 x H - 150 px, soit 4 à 24 px (invisible).
		S.body = make("ScrollingFrame", { Name = "Corps", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, 0, 1, -96), Position = UDim2.new(0, 0, 0, 38), CanvasSize = UDim2.new(0, 0, 1, 0), ScrollBarThickness = 5, ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 51, Selectable = false }, S.win)
		local cols = {}
		for k = 1, 2 do
			local col = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(0.5, -18, 0.36, 0), Position = UDim2.new(k == 1 and 0 or 0.5, 12, 0, 40), ZIndex = 51 }, S.body)
			local head = label(col, k == 1 and "Ton offre" or "Son offre", 15, { Size = UDim2.new(1, 0, 0, 22) })
			local status = label(col, "", 13, { Size = UDim2.new(1, 0, 0, 18), Position = UDim2.new(0, 0, 1, -18), TextColor3 = COL.muted })
			local grid = make("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -44), Position = UDim2.new(0, 0, 0, 24), ZIndex = 51 }, col)
			make("UIGridLayout", { CellSize = UDim2.new(0.25, -5, 1, 0), CellPadding = UDim2.fromOffset(5, 0), SortOrder = Enum.SortOrder.LayoutOrder }, grid)
			cols[k] = { frame = col, head = head, status = status, grid = grid }
		end
		S.cols = cols
		S.invHint = UiStyle.fit(Instance, label(S.body, "Ton inventaire : touche un pet ou un œuf pour l'ajouter ou le retirer (" .. T.CONFIG.maxItems .. " au plus).", 13, { Size = UDim2.new(1, -24, 0, 34), Position = UDim2.new(0, 12, 0.36, 46), TextColor3 = COL.muted }), 13, 12) -- UI adaptative 2 : 2 lignes, jamais sous 12 px (avant 9)
		S.inv = make("ScrollingFrame", { BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.new(1, -24, 0.64, -150), Position = UDim2.new(0, 12, 0.36, 68), CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6, ZIndex = 51, Selectable = false }, S.body)
		make("UIGridLayout", { CellSize = UDim2.fromOffset(92, 104), CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder }, S.inv)
		S.coinsBox = make("TextBox", { Font = FONT, TextSize = 16, Text = "", PlaceholderText = "Pièces (facultatif)", ClearTextOnFocus = false, BackgroundColor3 = COL.card, TextColor3 = COL.text, Size = UDim2.new(0.3, -10, 0, 44), Position = UDim2.new(0, 12, 1, -54), ZIndex = 52, Selectable = true }, S.win)
		corner(S.coinsBox, 10)
		S.confirm = button(S.win, "Confirmer", COL.off, { Size = UDim2.new(0.42, -10, 0, 44), Position = UDim2.new(0.3, 4, 1, -54) })
		S.cancelBtn = button(S.win, "Annuler", COL.cancel, { Size = UDim2.new(0.28, -14, 0, 44), Position = UDim2.new(0.72, 2, 1, -54) })
	end)
	-- retours Studio 4 : même cadre de fenêtre v4 que les menus (UiKit : dégradé profond, liseré d'accent), croix dessinée ; purement visuel, facultatif
	if okBuild then
		pcall(function()
			local Kit = require(script.Parent:WaitForChild("UiKit", 5))
			Kit.identity(S.win, "trade", { headH = 34, ruleY = 32 }) -- refonte v5 : identité « comptoir d'échange » (maillons, filet pointillé, boutons étiquettes)
			Kit.identity(S.picker, "trade", { headH = 34, ruleY = 32 })
			Kit.watch(S.win, "trade")
			Kit.watch(S.picker, "trade")
			if Kit.icon(S.pickerClose, "cross", 22, { position = UDim2.fromScale(0.5, 0.5), anchor = Vector2.new(0.5, 0.5), tint = { 30, 30, 40 }, name = "CloseIcon" }) then
				S.pickerClose.Text = ""
			end
		end)
	end
	if not okBuild then
		pcall(function()
			S.root:Destroy()
		end)
		return nil
	end

	---------------------------------------------------------------- UI adaptative 2 : tailles d'après l'appareil (UiStyle.screenFit / tradeRects)
	-- Téléphone en paysage : fenêtre d'échange et liste des joueurs <= 70 % x 80 % de la zone de l'interface, contenu qui défile ; ailleurs, tailles d'origine.
	local function placeR(o, r)
		o.Position, o.Size = UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
	end
	local function fitWindow()
		pcall(function()
			local a = S.root.AbsoluteSize
			if a.X < 50 or a.Y < 50 or type(UiStyle.tradeRects) ~= "function" then
				return
			end
			local cls = UiStyle.deviceClass(UserInputService.TouchEnabled, UserInputService.KeyboardEnabled, UserInputService.GamepadEnabled, a.X, a.Y)
			local w, h = UiStyle.screenFit("trade", a.X, a.Y, cls)
			S.win.Size = UDim2.fromOffset(w, h)
			local pw, ph = UiStyle.screenFit("picker", a.X, a.Y, cls)
			S.picker.Size = UDim2.fromOffset(pw, ph)
			S.invite.Size = UDim2.new(cls == "phone" and 0.7 or 0.9, 0, 0, 100)
			local R = UiStyle.tradeRects(w, h)
			placeR(S.title, R.title)
			placeR(S.body, R.body)
			S.body.CanvasSize = R.canvasH > R.body.h + 0.5 and UDim2.fromOffset(0, R.canvasH) or UDim2.new(0, 0, 1, 0)
			for k = 1, 2 do
				placeR(S.cols[k].frame, R.cols[k])
			end
			placeR(S.invHint, R.hint)
			placeR(S.inv, R.inv)
			placeR(S.coinsBox, R.coins)
			placeR(S.confirm, R.confirm)
			placeR(S.cancelBtn, R.cancel)
		end)
	end
	fitWindow()
	pcall(function()
		S.root:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitWindow)
	end)
	-- Polish (popups empilés) : une invitation reçue pendant qu'une AUTRE fenêtre est ouverte (menu, arène, éclosion) attend sa fermeture au lieu de se poser
	-- dessus (elle expire côté serveur après Trade.CONFIG.inviteTtl secondes ; le serveur prévient alors par « inviteGone »).
	local function otherWindowOpen()
		local ok, res = pcall(function()
			local pg = ctx.gui.Parent
			local panel = ctx.gui:FindFirstChild("Panel")
			if panel and panel:IsA("GuiObject") and panel.Visible then
				return true
			end
			local arena = pg and pg:FindFirstChild("ArenaPanel", true)
			if arena and arena:IsA("GuiObject") and arena.Visible then
				return true
			end
			local h3 = pg and pg:FindFirstChild("Hatch3D")
			return h3 ~= nil and h3:IsA("ScreenGui") and h3.Enabled == true
		end)
		return ok and res == true
	end

	---------------------------------------------------------------- envoi de l'offre (regroupé : au plus un envoi toutes les 0,3 s)
	local function currentList()
		local list = {}
		for i in pairs(S.sel) do
			list[#list + 1] = i
		end
		table.sort(list)
		return list
	end
	local function sendOffer()
		if S.pendingSend then
			return
		end
		S.pendingSend = true
		task.delay(math.max(0, 0.3 - (os.clock() - S.sendAt)), function()
			S.pendingSend = false
			S.sendAt = os.clock()
			if S.view then
				fire({ op = "offer", items = currentList(), coins = S.coins })
			end
		end)
	end

	---------------------------------------------------------------- rendu
	local function clear(frame)
		for _, c in ipairs(frame:GetChildren()) do
			if c:IsA("GuiObject") then
				c:Destroy()
			end
		end
	end
	local function renderConfirm()
		local v = S.view
		if not v then
			return
		end
		local text, on = T.confirmLabel(v, os.clock() - S.viewAt)
		if v.me.ok then
			text, on = "Retirer ma confirmation", true
			if v.them.ok then
				text, on = "Échange en cours...", false
			end
		end
		S.confirm.Text = text
		S.confirm.BackgroundColor3 = on and COL.ok or COL.off
		S.confirm.TextColor3 = textOn(S.confirm.BackgroundColor3)
		S.confirm.Active = on
		S.confirm.AutoButtonColor = on
	end
	local function render()
		local v = S.view
		if not v then
			return
		end
		S.title.Text = "Échange avec " .. tostring(v.them.name or "?")
		for k, side in ipairs({ v.me, v.them }) do
			local col = S.cols[k]
			clear(col.grid)
			for n, it in ipairs(side.items) do
				card(col.grid, it, nil, n)
			end
			col.status.Text = (side.coins > 0 and (tostring(side.coins) .. " pièces · ") or "") .. (side.ok and "Prêt" or "En attente")
			col.status.TextColor3 = side.ok and COL.ok or COL.muted
		end
		clear(S.inv)
		for n, row in ipairs(v.inv) do
			local sub = row.ok and (row.offered and "Proposé" or "") or (T.WHY[row.why] or T.WHY.invalid)
			local f = card(S.inv, row.item, sub, n)
			if not row.ok then
				f.BackgroundTransparency = 0.5
			end
			if row.offered then
				make("UIStroke", { Color = COL.pick, Thickness = 3 }, f)
			end
			if row.ok then
				local b = make("TextButton", { BackgroundTransparency = 1, Text = "", Size = UDim2.fromScale(1, 1), ZIndex = 55, Selectable = true }, f)
				b.Activated:Connect(function()
					if S.sel[row.i] then
						S.sel[row.i] = nil
					else
						local count = 0
						for _ in pairs(S.sel) do
							count = count + 1
						end
						if count >= (v.maxItems or 4) then
							snd("refuse")
							return
						end
						S.sel[row.i] = true
					end
					snd("click")
					sendOffer()
				end)
			end
		end
		renderConfirm()
	end
	local function showWindow(on)
		S.open = on
		S.win.Visible = on
		if on then
			UiStyle.claimModal(ctx.player, "trade") -- polish : le menu et les autres fenêtres se ferment pendant l'échange
			S.picker.Visible = false
			pcall(function()
				if UserInputService.GamepadEnabled then
					GuiService.SelectedObject = S.confirm
				end
			end)
		else
			S.view = nil
			S.sel = {}
			S.coins = 0
			S.coinsBox.Text = ""
		end
	end
	local function showInvite()
		local inv = S.invites[#S.invites]
		S.invite.Visible = inv ~= nil and not S.open and not otherWindowOpen()
		if S.invite.Visible and S.picker.Visible then
			S.picker.Visible = false -- une invitation arrive pendant le choix d'un joueur : elle remplace la liste (jamais l'une sur l'autre)
		end
		if inv then
			S.inviteText.Text = tostring(inv.name or "Un joueur") .. " te propose un échange."
			pcall(function()
				if UserInputService.GamepadEnabled then
					GuiService.SelectedObject = S.inviteYes
				end
			end)
		end
	end
	local function dropInvite(u)
		for n = #S.invites, 1, -1 do
			if S.invites[n].u == u then
				table.remove(S.invites, n)
			end
		end
		showInvite()
	end
	local function renderNear(msg)
		clear(S.pickerList)
		S.pickerSub.Text = "Échanges aujourd'hui : " .. tostring(msg.today or 0) .. " / " .. tostring(msg.dailyMax or T.CONFIG.dailyMax) .. ". Aucun hasard : tu vois exactement ce que tu reçois avant de confirmer."
		if #msg.list == 0 then
			label(S.pickerList, "Personne à proximité. Approche-toi d'un joueur (moins de " .. T.CONFIG.range .. " studs).", 14, { Size = UDim2.new(1, 0, 0, 40), TextColor3 = COL.muted })
			return
		end
		for n, row in ipairs(msg.list) do
			local f = make("Frame", { BackgroundColor3 = COL.card, Size = UDim2.new(1, -8, 0, 58), LayoutOrder = n, ZIndex = 52 }, S.pickerList)
			corner(f, 10)
			label(f, tostring(row.name) .. " · " .. tostring(row.d) .. " studs", 15, { Size = UDim2.new(0.62, 0, 0, 24), Position = UDim2.new(0, 10, 0, 4) })
			label(f, row.ok and "Prêt à échanger" or tostring(row.why or ""), 12, { Size = UDim2.new(0.62, 0, 0, 28), Position = UDim2.new(0, 10, 0, 28), TextColor3 = COL.muted })
			local b = button(f, row.ok and "Proposer" or "Indisponible", row.ok and COL.ok or COL.off, { Size = UDim2.new(0.34, -10, 0, 44), Position = UDim2.new(0.66, 0, 0, 7) })
			b.Active = row.ok
			b.Activated:Connect(function()
				if row.ok then
					snd("click")
					fire({ op = "request", u = row.u })
					S.picker.Visible = false
				end
			end)
		end
	end

	---------------------------------------------------------------- événements
	S.inviteYes.Activated:Connect(function()
		local inv = table.remove(S.invites)
		if inv then
			fire({ op = "accept", u = inv.u })
		end
		showInvite()
	end)
	S.inviteNo.Activated:Connect(function()
		local inv = table.remove(S.invites)
		if inv then
			fire({ op = "decline", u = inv.u })
		end
		showInvite()
	end)
	S.pickerClose.Activated:Connect(function()
		S.picker.Visible = false
	end)
	S.confirm.Activated:Connect(function()
		local v = S.view
		if not v then
			return
		end
		if v.me.ok then
			if not v.them.ok then
				fire({ op = "unconfirm" })
			end
			return
		end
		local _, on = T.confirmLabel(v, os.clock() - S.viewAt)
		if on then
			snd("click")
			fire({ op = "confirm", v = v.ver })
		else
			snd("refuse")
		end
	end)
	S.cancelBtn.Activated:Connect(function()
		fire({ op = "cancel" })
		showWindow(false)
		showInvite()
	end)
	S.coinsBox.FocusLost:Connect(function()
		local n = tonumber((S.coinsBox.Text:gsub("[^%d]", ""))) or 0
		local maxC = S.view and S.view.maxCoins or 0
		n = math.max(0, math.min(math.floor(n), maxC))
		S.coinsBox.Text = n > 0 and tostring(n) or ""
		if n ~= S.coins then
			S.coins = n
			sendOffer()
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not processed and S.open and input.KeyCode == Enum.KeyCode.ButtonB then
			fire({ op = "cancel" })
			showWindow(false)
			showInvite()
		end
	end)
	ctx.RTrade.OnClientEvent:Connect(function(msg)
		if type(msg) ~= "table" then
			return
		end
		pcall(function()
			if msg.k == "invite" then
				dropInvite(msg.u)
				S.invites[#S.invites + 1] = { u = msg.u, name = msg.name }
				snd("menu")
				showInvite()
			elseif msg.k == "inviteGone" then
				dropInvite(msg.u)
			elseif msg.k == "view" and type(msg.view) == "table" then
				local first = S.view == nil
				S.view, S.viewAt = msg.view, os.clock()
				S.sel = {}
				for _, row in ipairs(msg.view.inv or {}) do
					if row.offered then
						S.sel[row.i] = true
					end
				end
				S.coins = msg.view.me and msg.view.me.coins or 0
				if first then
					S.invites = {}
					S.invite.Visible = false
					showWindow(true)
				end
				render()
			elseif msg.k == "closed" then
				showWindow(false)
				showInvite()
			elseif msg.k == "done" then
				snd("claim")
				showWindow(false)
				showInvite()
			elseif msg.k == "near" and type(msg.list) == "table" then
				renderNear(msg)
			end
		end)
	end)
	-- compte à rebours du bouton Confirmer (4 fois par seconde, seulement fenêtre ouverte)
	task.spawn(function()
		while S.root and S.root.Parent do
			task.wait(0.25)
			if S.open then
				pcall(renderConfirm)
			elseif #S.invites > 0 and not S.invite.Visible and not otherWindowOpen() then
				pcall(showInvite) -- UI adaptative 2 : l'invitation en attente s'affiche dès que l'autre fenêtre se ferme
			end
		end
	end)

	-- une autre fenêtre s'ouvre : la liste des joueurs se ferme (un échange EN COURS reste ouvert : le fermer l'annulerait sans le dire au serveur)
	UiStyle.watchModal(ctx.player, "trade", function()
		S.picker.Visible = false
	end)
	local api = {}
	function api.openPicker()
		UiStyle.claimModal(ctx.player, "trade")
		S.picker.Visible = true
		S.pickerSub.Text = "Recherche des joueurs proches..."
		clear(S.pickerList)
		fire({ op = "near" })
		pcall(function()
			if UserInputService.GamepadEnabled then
				GuiService.SelectedObject = S.pickerClose
			end
		end)
	end
	return api
end

return TradeUi
