-- Screens/MissionsScreen : missions quotidiennes, hebdomadaires, carrière et sponsors.
-- Le client ne transmet que l'identifiant à réclamer (ClaimMission) ; progression, récompense et versement sont serveur.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MissionsModel = require(ReplicatedStorage.Shared.UI.MissionsModel)
local Remotes = require(ReplicatedStorage.Remotes.Client)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local MissionsScreen = {}
local c = Theme.c
local Names = Remotes.Names

local REWARD_LABEL = {
	coins = "ui.profile.coins.label",
	tokens = "ui.profile.tokens.label",
	xp = "ui.profile.xp.label",
	reputation = "ui.missions.reward_reputation.label",
	unlock = "ui.missions.reward_unlock.label",
}

-- env : { toast(text) }
function MissionsScreen.render(container: Instance, ctx, env)
	local scroll = W.scroll(container, { name = "MissionsScroll" })
	W.padding(scroll, ctx.size(10))
	W.list(scroll, true, ctx.size(6))
	local alive = true
	local model = MissionsModel.normalize(nil)
	local failed = false
	local loaded = false
	local claiming = false
	local connections = {}

	local function clear()
		for _, child in scroll:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local draw

	local function claim(id: string)
		if claiming then
			return
		end
		claiming = true
		task.spawn(function()
			local okRemote, remote = pcall(Remotes.get, Names.ClaimMission)
			local ok = false
			if okRemote then
				local okInvoke, result = pcall(function()
					return (remote :: RemoteFunction):InvokeServer(id)
				end)
				ok = okInvoke and result == true
			end
			claiming = false
			if env and env.toast then
				env.toast(ctx.t(if ok then "ui.missions.claimed.body" else "ui.missions.claim_failed.body"))
			end
		end)
	end

	draw = function()
		if not alive then
			return
		end
		clear()
		local order = 0
		local function nextOrder(): number
			order += 1
			return order
		end
		if failed then
			W.label(ctx, scroll, { text = ctx.t("ui.missions.error.body"), size = 18, color = c.Danger, height = 60, order = nextOrder() })
			return
		end
		if loaded and model.count == 0 then
			W.label(ctx, scroll, { text = ctx.t("ui.missions.empty.body"), size = 18, color = c.TextDim, height = 60, order = nextOrder() })
			return
		end
		local now = os.time()
		for _, kind in MissionsModel.Kinds do
			local list = model.groups[kind]
			if #list > 0 then
				W.label(ctx, scroll, { text = ctx.t("ui.missions." .. kind .. ".title"), size = 24, bold = true, color = c.Accent, height = 34, order = nextOrder() })
				local countdown = MissionsModel.countdown(model.resets[kind], now)
				if countdown and (kind == "daily" or kind == "weekly") then
					W.label(ctx, scroll, {
						text = ctx.t("ui.missions.reset_" .. kind .. ".label", { time = countdown }),
						size = 16,
						color = c.TextDim,
						height = 22,
						order = nextOrder(),
					})
				end
				for _, m in list do
					local row = W.frame(scroll, { Size = UDim2.new(1, 0, 0, ctx.size(78)), BackgroundColor3 = c.Panel, LayoutOrder = nextOrder(), Name = "Mission_" .. m.id })
					W.corner(row, 8)
					W.padding(row, 6)
					local btnW = ctx.size(130)
					W.label(ctx, row, { text = ctx.t(m.titleKey), size = 20, bold = true, sizeUDim = UDim2.new(1, -(btnW + 8), 0, ctx.px(26)), name = "Title" })
					local parts = {}
					for _, part in MissionsModel.rewardParts(m.reward) do
						table.insert(parts, if part.amount then string.format("%s %d", ctx.t(REWARD_LABEL[part.key]), part.amount) else ctx.t(REWARD_LABEL[part.key]))
					end
					if m.steps > 1 then
						table.insert(parts, 1, ctx.t("ui.missions.step.label", { n = m.step, total = m.steps }))
					end
					W.label(ctx, row, {
						text = table.concat(parts, "  ·  "),
						size = 15,
						color = c.TextDim,
						sizeUDim = UDim2.new(1, -(btnW + 8), 0, ctx.px(20)),
						position = UDim2.new(0, 0, 0, ctx.px(28)),
						name = "Rewards",
					})
					local bar = W.frame(row, {
						Size = UDim2.new(1, -(btnW + 8), 0, 10),
						Position = UDim2.new(0, 0, 1, -12),
						BackgroundColor3 = c.PanelAlt,
						Name = "Bar",
					})
					W.corner(bar, 5)
					local fill = W.frame(bar, { Size = UDim2.fromScale(math.clamp(m.fraction, 0, 1), 1), BackgroundColor3 = c.Accent, Name = "Fill" })
					W.corner(fill, 5)
					-- Bouton actif uniquement si le serveur déclare la mission prête.
					local btn = W.button(ctx, row, {
						text = if m.ready then ctx.t("ui.missions.claim.btn") else ctx.t("ui.missions.active.tag"),
						kind = if m.ready then "primary" else "flat",
						disabled = not m.ready,
						sizeUDim = UDim2.new(0, btnW, 1, 0),
						position = UDim2.new(1, -btnW, 0, 0),
						name = "Claim",
						onClick = function()
							claim(m.id)
						end,
					})
					btn.AnchorPoint = Vector2.zero
				end
			end
		end
	end

	local function apply(view: any)
		model = MissionsModel.normalize(view)
		loaded = true
		failed = false
		draw()
	end

	task.spawn(function()
		local ok, remote = pcall(Remotes.get, Names.RequestMissions)
		if ok then
			local okInvoke, view = pcall(function()
				return (remote :: RemoteFunction):InvokeServer()
			end)
			if okInvoke and type(view) == "table" then
				apply(view)
				return
			end
		end
		failed = true
		draw()
	end)
	task.spawn(function()
		local ok, remote = pcall(Remotes.get, Names.MissionsUpdated)
		if ok and alive then
			table.insert(connections, (remote :: RemoteEvent).OnClientEvent:Connect(apply))
		end
	end)
	-- Compte à rebours : rafraîchi chaque minute tant que l'écran est ouvert.
	task.spawn(function()
		while alive do
			task.wait(60)
			if alive and loaded and not failed then
				draw()
			end
		end
	end)
	draw()

	return function()
		alive = false
		for _, conn in connections do
			conn:Disconnect()
		end
		scroll:Destroy()
	end
end

return MissionsScreen
