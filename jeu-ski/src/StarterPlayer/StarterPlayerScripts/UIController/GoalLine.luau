-- UIController/GoalLine : ligne d'objectif du HUD, une seule phrase (règles : Shared/UI/GoalModel). Discrète, jamais cliquable, jamais de
-- Robux. Masquée menu ouvert, en course, bataille ou concours, pendant le tutoriel, et tant que le repère du débutant, un indice ou une carte
-- occupe l'écran ; réglage « Ligne d'objectif » des Paramètres. Fournit aussi la piste à essayer du récapitulatif « piste répétée ».
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local AccessModel = require(Shared.UI.AccessModel)
local GoalModel = require(Shared.UI.GoalModel)
local ShopModel = require(Shared.UI.ShopModel)
local ItemPricing = require(Shared.ItemPricing)
local GlisseConfig = require(ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Glisse"):WaitForChild("GlisseConfig")) :: any
local Items = require(Config.Items)
local Lifts = require(Config.Lifts)
local Prices = require(Config.Prices)
local Progression = require(Config.Progression)
local TracksConfig = require(Config.Tracks)
local UI = require(Config.UI)
local State = require(script.Parent:WaitForChild("State"))
local Theme = require(script.Parent:WaitForChild("Theme"))
local W = require(script.Parent:WaitForChild("Widgets"))

local GoalLine = {}

local PERIOD = 0.25 -- s entre deux contrôles d'affichage
local ICONS = { claim = "icon_check", track = "icon_arrow", item = "icon_bag", license = "icon_star" }

local tracks = TracksConfig.list(false)
local lifts = Lifts.list(false)

local function priceOf(item)
	return ItemPricing.priceOf(Prices, item)
end

-- Suivi conservé d'une reconstruction de l'interface à l'autre. claimable() -> récompense à récupérer dans Missions.
function GoalLine.new(claimable: () -> boolean)
	local self = { done = {} :: { [string]: boolean } }
	local current, dirty, lastClaim = nil, true, false

	State.changed:connect(function()
		dirty = true
	end)

	-- Profil du serveur (jamais de retour en arrière : une piste faite pendant la session le reste).
	function self.applyProfile(snapshot: any)
		if type(snapshot) == "table" then
			for id in GoalModel.doneTracks(snapshot.progression, snapshot.racedTracks) do
				if TracksConfig.get(id) then
					self.done[id] = true
				end
			end
		end
		dirty = true
	end

	function self.trackDone(id: any)
		if type(id) == "string" then
			self.done[id] = true
			dirty = true
		end
	end

	-- Piste ouverte jamais faite (autre que `exclude`), ou nil.
	function self.nextTrack(exclude: string?)
		local level = (Progression.levelFromXp(State.wallet.xp))
		return GoalModel.nextTrack(AccessModel.sortTracks(Progression, tracks, level), self.done, UI.Goal.FirstTracks, exclude)
	end

	-- Objectif courant, recalculé seulement quand une donnée a changé.
	function self.current()
		local claim = claimable()
		if dirty or claim ~= lastClaim then
			dirty, lastClaim = false, claim
			current = GoalModel.pick({
				claim = claim,
				done = self.done,
				track = self.nextTrack(nil),
				buy = GoalModel.affordable(ShopModel.equipment(Items, State.inventory, State.equipped, State.discipline), ShopModel.entries(Items, priceOf, State.inventory), State.wallet.coins),
				unlock = AccessModel.nextUnlock(Progression, lifts, tracks, TracksConfig.get, State.wallet.xp),
			})
		end
		return current
	end

	return self
end

-- hidden() -> vrai : la ligne s'efface.
function GoalLine.build(ctx, goals, hidden: () -> boolean)
	local gui = W.create("ScreenGui", {
		Name = "SkiGoal",
		ResetOnSpawn = false,
		DisplayOrder = 4, -- sous le HUD (5)
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))

	-- Haut centre, entre la carte de gauche et le bouton Menu ; téléphone debout : juste sous eux, dans la bande des indices (jamais les deux).
	local margin, gap = ctx.px(10), 6
	local cardW, cardH = ctx.px(210), ctx.px(28 * 3 + 40) -- carte haut gauche (HudView)
	local menuW, menuH = ctx.size(150), ctx.size(52)
	local line = W.frame(gui, { Name = "Goal", AnchorPoint = Vector2.new(0.5, 0), Visible = false, Active = false })
	local _, body = W.panel(ctx, line, { variant = "dark", name = "Panel", scale = 0.2 * ctx.profile.scale, inset = 0.5 })
	for _, d in line:GetDescendants() do
		if d:IsA("ImageLabel") then
			d.ImageTransparency = 0.25
		end
	end
	local icon = W.icon(body, "icon_arrow", { size = 16, position = UDim2.fromScale(0, 0.5), anchor = Vector2.new(0, 0.5), color = Theme.p.gold })
	local label = W.label(ctx, body, { text = "", size = 16, bold = true, name = "Text" })
	local function place()
		local w = gui.AbsoluteSize.X
		if w < 100 then
			return
		end
		local font = ctx.font(16)
		local left, right = margin + cardW + gap, w - margin - menuW - gap
		local half = math.min(w / 2 - left, right - w / 2)
		local most = font * 30 -- la plus longue phrase des 6 langues sur une ligne
		local width, height = math.min(half * 2, most), math.ceil(font * 1.3) + 12
		local y = margin
		if width < 240 then
			width = math.min(w - margin * 2, most)
			y = margin + math.max(cardH, menuH) + gap
			height = math.min(math.ceil(font * 2.5) + 12, GlisseConfig.hudLayout.hintBand[2] - y) -- deux lignes, sans descendre sous la bande
		end
		line.Position = UDim2.new(0.5, 0, 0, y)
		line.Size = UDim2.fromOffset(width, height)
		icon.Size = UDim2.fromOffset(font, font)
		label.Position = UDim2.fromOffset(font + gap, 0)
		label.Size = UDim2.new(1, -(font + gap), 1, 0)
	end
	place()

	local function textOf(goal): string
		local name = if goal.item then ShopModel.displayName(goal.item, ctx.t) elseif goal.nameKey then ctx.t(goal.nameKey) else ""
		return ctx.t(goal.key, { name = name, n = if goal.n then ctx.number(goal.n) else "" })
	end

	local elapsed = PERIOD
	local connections = {
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(place),
		RunService.Heartbeat:Connect(function(dt: number)
			elapsed += dt
			if elapsed < PERIOD then
				return
			end
			elapsed = 0
			local goal = if State.profileLoaded and State.settings.goal_line ~= false and not hidden() then goals.current() else nil
			line.Visible = goal ~= nil
			if goal then
				local text = textOf(goal)
				if label.Text ~= text then
					label.Text = text
					icon.Image = Theme.image(ICONS[goal.kind])
				end
			end
		end),
	}

	local view = { gui = gui }
	function view.destroy()
		for _, connection in connections do
			connection:Disconnect()
		end
		gui:Destroy()
	end
	return view
end

return GoalLine
