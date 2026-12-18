-- UIController/EmoteView : barre d'emotes (4 cases = emplacements emote1..4 de l'équipement), ouverte par un petit bouton
-- rond, par V (clavier) ou DPadUp (manette). Choix : toucher / clic, 1..4 (clavier, barre ouverte), DPadLeft/Right + A (manette).
-- États : prêt, compte à rebours (cooldown), verrouillé (épreuve, mouvement, air, remontée), vide (rien d'équipé).
-- Placement : Shared/UI/EmoteModel.layout, calculé contre les rectangles de la Glisse (GlisseHudLayout), la bande des indices,
-- la zone Menu / Quitter (Ski_TopRightInset) et les cartes du HUD ; recalculé quand la taille ou l'inset change.
-- Toute action passe par EmoteController.request (préfiltre local) puis le serveur (autorité). Aucune écriture de données.
local ContextActionService = game:GetService("ContextActionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local EmoteCfg = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Emotes"))
local Items = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Items"))
local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("EmoteRules"))
local Model = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("EmoteModel"))
local GlisseConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Glisse"):WaitForChild("GlisseConfig"))
local HudLayout = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Glisse"):WaitForChild("GlisseHudLayout"))
local W = require(script.Parent:WaitForChild("Widgets"))

local EmoteView = {}

local ACTION_TOGGLE = "SkiEmoteToggle"
local ACTION_BAR = "SkiEmoteBar"

local DIGITS = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four }

-- env : { controller, data() -> State, menuOpen(), tutorialActive(), toast(text), keyboard(), gamepad(), touch() }
function EmoteView.build(ctx, env)
	local player = Players.LocalPlayer
	local controller = env.controller
	local hud = EmoteCfg.Hud

	local gui = W.create("ScreenGui", {
		Name = "SkiEmotes",
		ResetOnSpawn = false,
		DisplayOrder = 7,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, player:WaitForChild("PlayerGui"))

	local side = math.floor(math.max(ctx.size(hud.button), ctx.profile.minSize))
	local opener = W.iconButton(ctx, gui, { icon = "icon_star", size = side, name = "EmoteOpen" })
	opener.Visible = false -- affiché seulement une fois un emplacement libre trouvé (jamais au coin de l'écran)
	local keyTag = W.label(ctx, opener, {
		text = EmoteCfg.Keys.keyboard,
		size = 12,
		bold = true,
		sizeUDim = UDim2.fromOffset(ctx.px(16), ctx.px(16)),
		position = UDim2.new(1, 0, 1, 0),
		anchor = Vector2.new(1, 1),
		name = "Key",
	})
	keyTag.ZIndex = 6
	keyTag.Visible = env.keyboard()

	local bar = W.frame(gui, { Name = "Bar", Size = UDim2.fromOffset(10, 10), Visible = false })
	local slotButtons = {}
	for i = 1, #EmoteCfg.Slots do
		slotButtons[i] = W.button(ctx, bar, {
			name = "Slot" .. i,
			text = "",
			size = 13,
			kind = "ice",
			sizeUDim = UDim2.fromOffset(ctx.size(hud.slotW), ctx.size(hud.slotH)),
		})
	end

	-- Bouton grisé (barre verrouillée) : le bouton rond n'a pas d'état « Dim », on atténue ses images.
	local openerDim: boolean? = nil
	local function setOpenerDim(dim: boolean)
		if openerDim == dim then
			return
		end
		openerDim = dim
		for _, d in opener:GetDescendants() do
			if d:IsA("ImageLabel") then
				d.ImageTransparency = if dim then 0.5 else 0
			end
		end
	end

	local layout: any = nil
	local open = false
	local openedAt = 0
	local selected = 1
	local lastSend = -1e9
	local slots: { any } = {}

	local function sizesConfig(): any
		return {
			Slots = EmoteCfg.Slots,
			Hud = {
				button = side,
				slotW = ctx.size(hud.slotW),
				slotH = ctx.size(hud.slotH),
				gap = ctx.px(hud.gap),
				margin = ctx.px(hud.margin),
			},
		}
	end

	local function relayout()
		local size = gui.AbsoluteSize
		local w, h = size.X, size.Y
		if w < 100 or h < 100 then
			return
		end
		local inset = player:GetAttribute("Ski_TopRightInset")
		local others: { any } = {}
		local transient: { any } = {}
		-- tactile : boutons Saut / Figure / Grab, pas d'aide ; clavier et manette : aide en bas, pas de boutons tactiles
		local L = HudLayout.compute(GlisseConfig, w, h, inset, if env.touch() then { touch = true } else { help = true })
		local infoTop = L.info.y
		for name, r in L do
			table.insert(if name == "toast" or name == "score" then transient else others, r)
		end
		for _, r in HudLayout.reserved(GlisseConfig, w, inset) do
			table.insert(others, r)
		end
		for _, r in Model.hudCards(w, h, ctx.profile.scale) do
			table.insert(others, r)
		end
		local cfgSized = sizesConfig()
		local opts = { buttonSize = side, infoTop = infoTop, bandBottom = GlisseConfig.hudLayout.hintBand[2], transient = transient }
		layout = Model.layout(cfgSized, w, h, others, opts) or Model.layout(cfgSized, w, h, {}, opts)
		if layout == nil then
			opener.Visible = false
			return
		end
		opener.Visible = true
		opener.Position = UDim2.fromOffset(layout.button.x, layout.button.y)
		for i, r in layout.slots do
			slotButtons[i].Position = UDim2.fromOffset(r.x - layout.bar.x, r.y - layout.bar.y)
		end
		bar.Position = UDim2.fromOffset(layout.bar.x, layout.bar.y)
		bar.Size = UDim2.fromOffset(layout.bar.w, layout.bar.h)
	end

	local function nameOf(id: string): string
		local item = Items.byId(id)
		return if item and item.nameKey then ctx.t(item.nameKey) else id
	end

	local function render()
		local st = controller.status()
		local d = env.data()
		controller.setData(d.inventory, d.equipped) -- le préfiltre du contrôleur lit les mêmes données que l'affichage
		slots = Model.slots(EmoteCfg, Rules, d.equipped, d.inventory, st.block, st.cooldownLeft)
		for i, s in slots do
			local btn = slotButtons[i]
			local prefix = if env.keyboard() then tostring(i) .. " " else ""
			if s.state == "ready" then
				W.setText(btn, prefix .. nameOf(s.id))
				W.setVariant(btn, "ice")
				W.setDim(btn, false)
			elseif s.state == "cooldown" then
				W.setText(btn, prefix .. tostring(math.ceil(st.cooldownLeft)))
				W.setVariant(btn, "ice")
				W.setDim(btn, true)
			elseif s.state == "locked" then
				W.setText(btn, ctx.t("ui.emote.locked.tag"))
				W.setVariant(btn, "ice")
				W.setDim(btn, true)
			else
				W.setText(btn, ctx.t("ui.emote.empty.tag"))
				W.setVariant(btn, "ice")
				W.setDim(btn, true)
			end
			local ring = btn:FindFirstChildOfClass("UIStroke")
			if ring then
				ring.Enabled = open and i == selected and env.gamepad()
			end
		end
		setOpenerDim(st.block ~= nil)
	end

	local unbindBar: () -> ()
	local function close()
		if not open then
			return
		end
		open = false
		bar.Visible = false
		unbindBar()
	end

	local function say(key: string)
		env.toast(ctx.t(key))
	end

	local function pick(i: number)
		local now = os.clock()
		if now - lastSend < hud.holdSeconds then
			return -- anti double-tap : l'interface n'envoie jamais deux demandes en rafale
		end
		local s = slots[i]
		if s == nil then
			return
		end
		if s.state == "empty" then
			say("ui.emote.empty.hint")
			return
		elseif s.state == "locked" then
			say(Model.lockKey(s.reason))
			return
		elseif s.state == "cooldown" then
			say("ui.emote.cooldown.hint")
			return
		end
		lastSend = now
		local d = env.data()
		controller.setData(d.inventory, d.equipped)
		local ok, reason = controller.request(i)
		if ok then
			close()
		elseif reason == "cooldown" then
			say("ui.emote.cooldown.hint")
		elseif reason and Rules.StateReasons[reason] then
			say(Model.lockKey(reason))
		end
	end

	local function barAction(_name: string, state: Enum.UserInputState, input: InputObject): Enum.ContextActionResult
		if state ~= Enum.UserInputState.Begin then
			return Enum.ContextActionResult.Sink
		end
		local code = input.KeyCode
		for i, k in DIGITS do
			if code == k then
				pick(i)
				return Enum.ContextActionResult.Sink
			end
		end
		if code == Enum.KeyCode.DPadLeft or code == Enum.KeyCode.DPadRight then
			selected = Model.step(slots, selected, if code == Enum.KeyCode.DPadLeft then -1 else 1) or selected
			render()
		elseif code == Enum.KeyCode.ButtonA then
			pick(selected)
		elseif code == Enum.KeyCode.ButtonB then
			close()
		end
		return Enum.ContextActionResult.Sink
	end

	local function bindBar()
		ContextActionService:BindActionAtPriority(
			ACTION_BAR,
			barAction,
			false,
			Enum.ContextActionPriority.High.Value,
			DIGITS[1],
			DIGITS[2],
			DIGITS[3],
			DIGITS[4],
			Enum.KeyCode.DPadLeft,
			Enum.KeyCode.DPadRight,
			Enum.KeyCode.ButtonA,
			Enum.KeyCode.ButtonB
		)
	end
	unbindBar = function()
		ContextActionService:UnbindAction(ACTION_BAR)
	end

	local function blocked(): boolean
		return env.menuOpen() or env.tutorialActive()
	end

	local function toggle()
		if blocked() then
			return
		end
		if open then
			close()
			return
		end
		if layout == nil then
			return
		end
		local st = controller.status()
		if st.block ~= nil then
			say(Model.lockKey(st.block))
			return
		end
		open = true
		openedAt = os.clock()
		selected = 1
		bar.Visible = true
		bindBar()
		render()
		local first = Model.step(slots, 0, 1)
		if first == nil then
			say("ui.emote.empty.hint")
		else
			selected = first
			render()
		end
	end

	opener.Activated:Connect(toggle)
	ContextActionService:BindAction(ACTION_TOGGLE, function(_name, state)
		if state == Enum.UserInputState.Begin then
			toggle()
			return Enum.ContextActionResult.Sink
		end
		return Enum.ContextActionResult.Pass
	end, false, Enum.KeyCode[EmoteCfg.Keys.keyboard], Enum.KeyCode[EmoteCfg.Keys.gamepadToggle])

	for i = 1, #slotButtons do
		slotButtons[i].Activated:Connect(function()
			pick(i)
		end)
	end

	relayout()
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(relayout)
	local insetConn = player:GetAttributeChangedSignal("Ski_TopRightInset"):Connect(relayout)

	local acc = 0
	local conn = RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.25 then
			return
		end
		acc = 0
		local hide = blocked()
		gui.Enabled = not hide
		if hide and open then
			close()
		end
		if open then
			if os.clock() - openedAt > hud.autoCloseSeconds then
				close()
			else
				render()
			end
		else
			setOpenerDim(controller.status().block ~= nil)
		end
	end)

	local view = { gui = gui }
	function view.destroy()
		conn:Disconnect()
		insetConn:Disconnect()
		ContextActionService:UnbindAction(ACTION_TOGGLE)
		ContextActionService:UnbindAction(ACTION_BAR)
		gui:Destroy()
	end
	-- Pour les tests d'intégration : rectangles courants (px, repère de l'écran).
	function view.layout()
		return layout
	end
	return view
end

return EmoteView
