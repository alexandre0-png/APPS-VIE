-- CompetitionFeedback : retours de compétition lisibles et animés. NON testé en Studio.
--   Courses  : temps intermédiaires comparés à SON meilleur temps (vert en avance / rouge en retard), porte manquée signalée sans
--              bloquer, arrivée (place, écart, photo-finish) avec confettis de neige, record personnel et podium.
--   Freestyle: résultat de manche et écran final animés (compteurs qui montent, notes du jury, médaille, record, podium).
-- Tout vient du serveur (RaceState / RaceResult / FreestyleState) ; le client n'affiche que des valeurs validées par
-- Shared/UI/CompetitionFeedModel (pur, testé sous Lune) et n'envoie rien. Aucun montant n'est affiché.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Locale = require(Config.Locale)
local LocaleUI = require(Config.LocaleUI)
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Client"))
local Names = Remotes.Names
local Feed = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("CompetitionFeedModel"))
local RaceModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("RaceModel"))
local Text = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("Text"))

Locale.merge(LocaleUI)

local player = Players.LocalPlayer
local text = Text.new(Locale)
local language = text:pickLanguage(nil, player.LocaleId)
local function t(key: string, params: { [string]: any }?): string
	return text:t(key, language, params)
end
local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local GREEN, RED, GOLD = Color3.fromRGB(110, 230, 140), Color3.fromRGB(255, 120, 110), Color3.fromRGB(255, 214, 102)
local WHITE, PANEL = Color3.fromRGB(255, 255, 255), Color3.fromRGB(16, 24, 38)
local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)
local MEDAL_ICON = { gold = "🥇", silver = "🥈", bronze = "🥉" }
local MEDAL_COLOR = { gold = GOLD, silver = Color3.fromRGB(205, 214, 224), bronze = Color3.fromRGB(214, 150, 96) }

local gui = Instance.new("ScreenGui")
gui.Name = "CompetitionFeedback"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 22
gui.Parent = player:WaitForChild("PlayerGui")

local function label(parent: Instance, size: UDim2, pos: UDim2, anchor: Vector2, textSize: number, color: Color3?): TextLabel
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size, l.Position, l.AnchorPoint = size, pos, anchor
	l.FontFace = FONT
	l.TextSize = textSize
	l.TextColor3 = color or WHITE
	l.TextStrokeTransparency = 0.5
	l.TextWrapped = true
	l.Text = ""
	l.Parent = parent
	return l
end

local function nameOf(key: string): string
	local p = Players:GetPlayerByUserId(tonumber(key) or -1)
	return if p then p.DisplayName else "?"
end

----------------------------------------------------------------------------------------------------
-- Toasts de course (haut centre, sous le chrono de l'interface) : un seul à la fois par rang, effacés en fondu
----------------------------------------------------------------------------------------------------
local toastSlots = {}
local function applyToastRect(l: TextLabel, slot: number)
	local cam = Workspace.CurrentCamera
	local size = if cam then cam.ViewportSize else Vector2.new(800, 360)
	local r = Feed.toastRect(size.X, size.Y, slot, player:GetAttribute("Ski_TopRightInset"))
	l.Size = UDim2.fromOffset(r.w, r.h)
	l.Position = UDim2.fromOffset(r.x, r.y)
end
local function toast(slot: number, str: string, color: Color3, seconds: number, size: number?)
	slot = math.clamp(slot, 1, Feed.ToastSlots)
	local l = toastSlots[slot]
	if not l then
		l = label(gui, UDim2.fromOffset(520, Feed.ToastHeight), UDim2.new(), Vector2.zero, size or 24)
		l.TextScaled = true -- texte long : réduit pour tenir dans la largeur bornée (mobile)
		local limit = Instance.new("UITextSizeConstraint")
		limit.MinTextSize = 12
		limit.MaxTextSize = 28
		limit.Parent = l
		toastSlots[slot] = l
	end
	applyToastRect(l, slot)
	local token = (l:GetAttribute("token") or 0) + 1
	l:SetAttribute("token", token)
	l.Text = str
	l.TextColor3 = color
	l.TextTransparency = 0
	l.TextStrokeTransparency = 0.5
	task.delay(seconds, function()
		if l:GetAttribute("token") == token then
			TweenService:Create(l, TweenInfo.new(0.6), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
		end
	end)
end

-- Confettis de neige : petits carrés blancs qui tombent en dérivant (UI seulement, nombre borné, nettoyés automatiquement)
local function snowConfetti()
	for i = 1, 40 do
		local f = Instance.new("Frame")
		local s = math.random(5, 10)
		f.Size = UDim2.fromOffset(s, s)
		f.BackgroundColor3 = if i % 5 == 0 then GOLD else WHITE
		f.BorderSizePixel = 0
		f.Rotation = math.random(0, 360)
		f.Position = UDim2.fromScale(math.random(5, 95) / 100, -0.05)
		f.Parent = gui
		local fall = math.random(8, 14) / 10
		TweenService:Create(f, TweenInfo.new(fall + 1.2, Enum.EasingStyle.Sine), {
			Position = UDim2.fromScale(f.Position.X.Scale + math.random(-8, 8) / 100, 1.05),
			Rotation = f.Rotation + math.random(-240, 240),
			BackgroundTransparency = 0.6,
		}):Play()
		task.delay(fall + 1.4, function()
			f:Destroy()
		end)
	end
end

local raceState = Remotes.get(Names.RaceState) :: RemoteEvent
local current = nil -- course suivie (RaceModel.track) : les messages d'une course quittée n'affichent rien
raceState.OnClientEvent:Connect(function(state: any)
	local accepted
	current, accepted = RaceModel.track(current, state)
	if not accepted or state.phase ~= "event" or type(state.event) ~= "table" then
		return
	end
	local ev = state.event
	if ev.type == "checkpoint" then
		local v = Feed.splitView(ev)
		if v then
			local color = if v.tone == "ahead" then GREEN elseif v.tone == "behind" then RED else WHITE
			local head = if v.index then t("ui.comp.split.label", { n = v.index }) .. "  " else ""
			toast(1, head .. v.time .. (if v.deltaText ~= "" then "  " .. v.deltaText else ""), color, 3.5)
		end
	elseif ev.type == "gate_missed" then
		local v = Feed.gateMissedView(ev)
		if v then
			toast(2, t("ui.comp.gate_missed.label", { s = v.penalty }) .. (if v.missed > 1 then "  ×" .. v.missed else ""), Color3.fromRGB(255, 176, 90), 3)
		end
	elseif ev.type == "finish" then
		local v = Feed.finishView(ev)
		if v then
			toast(1, t("ui.comp.finish.label", { place = v.place or "?", time = v.time }) .. (if v.gapText ~= "" then "  " .. v.gapText else ""), GOLD, 6, 28)
			if v.photo then
				toast(2, t("ui.comp.photo.label"), WHITE, 4)
			end
			snowConfetti()
		end
	end
end)

local raceResult = Remotes.get(Names.RaceResult) :: RemoteEvent
raceResult.OnClientEvent:Connect(function(r: any)
	if not RaceModel.concludes(current, r) then
		return
	end
	current = nil
	if r.status ~= "finished" then
		return -- disqualifié ou non arrivé : motif affiché par la fiche de résultat (RaceOverlay)
	end
	-- record personnel + écart à l'ancien record, puis podium (noms des joueurs présents)
	if r.personalBest == true then
		local prev = if type(r.previousBest) == "number" and type(r.time) == "number" then "  (" .. Feed.formatDelta(r.time - r.previousBest) .. ")" else ""
		toast(3, t("ui.comp.record_pb.label") .. prev, GOLD, 6)
	end
	local podium = Feed.podiumView(r.podium)
	if #podium > 1 then
		local parts = {}
		for _, e in podium do
			table.insert(parts, (MEDAL_ICON[({ "gold", "silver", "bronze" })[e.rank]] or "") .. " " .. nameOf(e.key) .. (if e.time then " " .. e.time else ""))
		end
		local wait = if r.personalBest == true then 6.5 else 0 -- le podium prend la place du record une fois celui-ci effacé
		task.delay(wait, function()
			toast(3, table.concat(parts, "   "), WHITE, 8, 18)
		end)
	end
end)

----------------------------------------------------------------------------------------------------
-- Freestyle : carte centrale animée (résultat de manche, écran final)
----------------------------------------------------------------------------------------------------
local card = Instance.new("Frame")
card.Size = UDim2.fromOffset(420, 10)
card.AutomaticSize = Enum.AutomaticSize.Y
card.Position = UDim2.fromScale(0.5, 0.5)
card.AnchorPoint = Vector2.new(0.5, 0.5)
card.BackgroundColor3 = PANEL
card.BackgroundTransparency = 0.12
card.Visible = false
card.Parent = gui
Instance.new("UICorner", card).CornerRadius = UDim.new(0, 16)
local pad = Instance.new("UIPadding")
pad.Parent = card
pad.PaddingTop, pad.PaddingBottom, pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 16), UDim.new(0, 16), UDim.new(0, 20), UDim.new(0, 20)
local list = Instance.new("UIListLayout")
list.Parent = card
list.Padding = UDim.new(0, 8)
list.SortOrder = Enum.SortOrder.LayoutOrder
-- mobile : la carte ne dépasse jamais 90 % de la largeur
local limit = Instance.new("UISizeConstraint")
limit.Parent = card
card.ClipsDescendants = true
local function fitCard()
	local cam = Workspace.CurrentCamera
	if cam then
		local r = Feed.cardRect(cam.ViewportSize.X, cam.ViewportSize.Y)
		limit.MaxSize = Vector2.new(r.w, r.h)
	end
end
fitCard()

local cardToken = 0
local counters = {} -- { label, from, to, fmt } animés à chaque image
local order = 0
local function line(str: string, size: number, color: Color3?): TextLabel
	order += 1
	local l = label(card, UDim2.new(1, 0, 0, size + 6), UDim2.new(), Vector2.zero, size, color)
	l.LayoutOrder = order
	l.Text = str
	return l
end

local function clearCard()
	for _, c in card:GetChildren() do
		if c:IsA("GuiObject") then
			c:Destroy()
		end
	end
	table.clear(counters)
	order = 0
end

local function counter(prefix: string, to: number, size: number, color: Color3?, delay: number?)
	local l = line(prefix .. "0", size, color)
	table.insert(counters, { label = l, prefix = prefix, to = to, t0 = os.clock() + (delay or 0), duration = 0.9 })
end

-- Barre de note 0..10 qui se remplit
local function noteBar(key: string, value: number, delay: number)
	order += 1
	local row = Instance.new("Frame")
	row.Size = UDim2.new(1, 0, 0, 24)
	row.BackgroundTransparency = 1
	row.LayoutOrder = order
	row.Parent = card
	local name = label(row, UDim2.new(0.42, 0, 1, 0), UDim2.new(), Vector2.zero, 15)
	name.TextXAlignment = Enum.TextXAlignment.Left
	name.Text = t("ui.comp.fs." .. key .. ".label")
	local back = Instance.new("Frame")
	back.Size, back.Position = UDim2.new(0.42, 0, 0, 10), UDim2.new(0.44, 0, 0.5, -5)
	back.BackgroundColor3 = Color3.fromRGB(40, 54, 74)
	back.BorderSizePixel = 0
	back.Parent = row
	Instance.new("UICorner", back).CornerRadius = UDim.new(0, 5)
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = if value >= 7 then GREEN elseif value >= 4 then GOLD else RED
	fill.BorderSizePixel = 0
	fill.Parent = back
	Instance.new("UICorner", fill).CornerRadius = UDim.new(0, 5)
	local num = label(row, UDim2.new(0.12, 0, 1, 0), UDim2.new(0.88, 0, 0, 0), Vector2.zero, 15)
	num.TextXAlignment = Enum.TextXAlignment.Right
	num.Text = string.format("%.1f", value)
	task.delay(delay, function()
		if fill.Parent then
			TweenService:Create(fill, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromScale(value / 10, 1) }):Play()
		end
	end)
end

local function notesBlock(notes: any, jury: number?, startDelay: number)
	if not notes then
		return
	end
	for i, k in Feed.NoteKeys do
		noteBar(k, notes[k], startDelay + (i - 1) * 0.18)
	end
	if jury then
		line(t("ui.comp.fs.jury.label", { n = string.format("%.1f", jury) }), 17, GOLD)
	end
end

local function show(seconds: number)
	fitCard()
	cardToken += 1
	local mine = cardToken
	card.Visible = true
	card.Size = UDim2.fromOffset(420, 10)
	card.BackgroundTransparency = 1
	TweenService:Create(card, TweenInfo.new(0.25), { BackgroundTransparency = 0.12 }):Play()
	task.delay(seconds, function()
		if mine == cardToken then
			card.Visible = false
			clearCard()
		end
	end)
	return mine
end

-- Bouton de fermeture (tactile et souris) : l'écran final reste ouvert plus longtemps que les autres
local function closeButton(token: number)
	order += 1
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(1, 0, 0, 40)
	b.LayoutOrder = order
	b.BackgroundColor3 = Color3.fromRGB(74, 168, 255)
	b.FontFace = FONT
	b.TextSize = 17
	b.TextColor3 = Color3.fromRGB(8, 18, 30)
	b.Text = t("ui.comp.fs.close.label")
	b.Parent = card
	Instance.new("UICorner", b).CornerRadius = UDim.new(0, 10)
	b.Activated:Connect(function()
		if token == cardToken then
			card.Visible = false
			clearCard()
		end
	end)
end

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	for _, c in counters do
		if c.label.Parent then
			c.label.Text = c.prefix .. Feed.countUp(0, c.to, now - c.t0, c.duration)
		end
	end
end)

local function showRound(v: any)
	clearCard()
	line(t("ui.comp.fs.round.label", { n = v.round, total = v.rounds }), 16, Color3.fromRGB(180, 200, 225))
	if v.missing then
		line("—", 28)
	else
		counter(t("ui.comp.fs.score.label") .. "  ", v.score, 34, WHITE)
	end
	if v.rank and v.players then
		line(t("ui.comp.fs.rank.label", { n = v.rank, total = v.players }) .. "   " .. t("ui.comp.fs.total.label") .. " " .. v.total, 17, GOLD)
	end
	if v.tricks > 0 then
		line(t("ui.comp.fs.tricks.label", { n = v.tricks }), 15)
		if v.best then
			line(t("ui.comp.fs.best.label", { spin = v.best.spin, grab = v.best.grab or "" }), 14, Color3.fromRGB(180, 200, 225))
		end
	end
	notesBlock(v.notes, v.jury, 0.4)
	local mine = show(math.max(4, (v.nextAt or serverNow() + 8) - serverNow() - 0.5))
	local nextLine = line("", 14, Color3.fromRGB(180, 200, 225))
	task.spawn(function()
		while mine == cardToken and nextLine.Parent do
			local s = math.max(0, math.ceil((v.nextAt or 0) - serverNow()))
			nextLine.Text = if v.nextAt then t("ui.comp.fs.next.label", { s = s }) else ""
			task.wait(0.5)
		end
	end)
end

local function showEnded(v: any)
	clearCard()
	if v.medal then
		local icon = line(MEDAL_ICON[v.medal], 56, MEDAL_COLOR[v.medal])
		icon.TextTransparency = 1
		TweenService:Create(icon, TweenInfo.new(0.5, Enum.EasingStyle.Back), { TextTransparency = 0, TextSize = 64 }):Play()
		line(t("ui.comp.fs.medal." .. v.medal .. ".label"), 20, MEDAL_COLOR[v.medal])
		snowConfetti()
	end
	if v.status == "dq" or v.status == "incomplete" then
		line(t(if v.status == "dq" then "ui.race.dq.label" else "ui.race.dnf.label"), 24, RED)
	end
	if v.rank and v.players then
		line(t("ui.comp.fs.rank.label", { n = v.rank, total = v.players }), 18)
	end
	counter(t("ui.comp.fs.total.label") .. "  ", v.total, 38, WHITE, 0.2)
	-- récompense versée, sinon son motif : disqualifié et manche non jouée sont expliqués ici, jamais un écran absent
	local rewardKey, rewardParams = RaceModel.rewardLine(v)
	if rewardKey then
		local l = line(t(rewardKey, rewardParams), if v.reward then 17 else 15, if v.reward then GREEN else Color3.fromRGB(255, 200, 140))
		if not v.reward then
			l.Size = UDim2.new(1, 0, 0, 38) -- deux lignes de texte
		end
	end
	if v.record then
		line(t("ui.comp.fs.record.label"), 18, GOLD)
	end
	if #v.rounds > 1 then
		local parts = {}
		for i, s in v.rounds do
			table.insert(parts, t("ui.comp.fs.round.label", { n = i, total = #v.rounds }) .. " " .. s)
		end
		line(table.concat(parts, "   "), 14, Color3.fromRGB(180, 200, 225))
	end
	notesBlock(v.notes, v.jury, 0.6)
	if #v.podium > 1 then
		line(t("ui.comp.podium.label"), 15, Color3.fromRGB(180, 200, 225))
		for _, e in v.podium do
			line((MEDAL_ICON[({ "gold", "silver", "bronze" })[e.rank]] or "") .. " " .. nameOf(e.key) .. "  " .. tostring(e.total or ""), 15)
		end
	end
	local token = show(20)
	closeButton(token)
end

local freestyleState = Remotes.get(Names.FreestyleState) :: RemoteEvent
freestyleState.OnClientEvent:Connect(function(state: any)
	if type(state) ~= "table" then
		return
	end
	if state.phase == "round_result" then
		local v = Feed.roundResultView(state)
		if v then
			showRound(v)
		end
	elseif state.phase == "ended" then
		local v = Feed.endedView(state)
		if v and v.detailed then
			showEnded(v)
		end
	elseif state.phase == "running" or state.phase == "cancelled" or state.phase == "left" then
		cardToken += 1 -- nouvelle manche ou concours annulé : la carte précédente disparaît
		card.Visible = false
		clearCard()
	end
end)
