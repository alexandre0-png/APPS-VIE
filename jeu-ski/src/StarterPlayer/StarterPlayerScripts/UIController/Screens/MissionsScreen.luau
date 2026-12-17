-- Screens/MissionsScreen : missions quotidiennes, hebdomadaires, carrière et sponsors.
-- Le client ne transmet que l'identifiant à réclamer (ClaimMission) ; progression, récompense et versement sont serveur.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MissionsModel = require(ReplicatedStorage.Shared.UI.MissionsModel)
local Remotes = require(ReplicatedStorage.Remotes.Client)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local MissionsScreen = {}
local p = Theme.p
local DANGER_LIGHT = Color3.fromRGB(255, 150, 150)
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
	W.padding(scroll, ctx.px(10))
	W.list(scroll, true, ctx.px(6))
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
			W.label(ctx, scroll, { text = ctx.t("ui.missions.error.body"), style = "body", color = DANGER_LIGHT, height = 60, order = nextOrder() })
			return
		end
		if loaded and model.count == 0 then
			W.label(ctx, scroll, { text = ctx.t("ui.missions.empty.body"), style = "body", height = 60, order = nextOrder() })
			return
		end
		local now = os.time()
		for _, kind in MissionsModel.Kinds do
			local list = model.groups[kind]
			if #list > 0 then
				W.label(ctx, scroll, { text = ctx.t("ui.missions." .. kind .. ".title"), style = "heading", size = 26, color = p.gold, height = 36, order = nextOrder() })
				local countdown = MissionsModel.countdown(model.resets[kind], now)
				if countdown and (kind == "daily" or kind == "weekly") then
					W.label(ctx, scroll, {
						text = ctx.t("ui.missions.reset_" .. kind .. ".label", { time = countdown }),
						size = 16,
						height = 24,
						order = nextOrder(),
					})
				end
				for _, m in list do
					local _, body = W.card(ctx, scroll, { sizeUDim = UDim2.new(1, 0, 0, ctx.px(116)), order = nextOrder(), name = "Mission_" .. m.id })
					local btnW = ctx.size(130)
					local iconPx = ctx.px(30)
					local textX = iconPx + ctx.px(8)
					W.icon(body, if m.ready then "icon_check" else "icon_bolt", {
						size = iconPx,
						color = if m.ready then p.gold else p.textDark,
						position = UDim2.new(0, 0, 0, ctx.px(2)),
						name = "StateIcon",
					})
					W.label(ctx, body, {
						text = ctx.t(m.titleKey),
						size = 20,
						bold = true,
						dark = true,
						sizeUDim = UDim2.new(1, -(btnW + 8 + textX), 0.3, 0),
						position = UDim2.new(0, textX, 0, 0),
						name = "Title",
					})
					local parts = {}
					for _, part in MissionsModel.rewardParts(m.reward) do
						table.insert(parts, if part.amount then ctx.t(REWARD_LABEL[part.key]) .. " " .. ctx.number(part.amount) else ctx.t(REWARD_LABEL[part.key]))
					end
					if m.steps > 1 then
						table.insert(parts, 1, ctx.t("ui.missions.step.label", { n = m.step, total = m.steps }))
					end
					W.label(ctx, body, {
						text = table.concat(parts, "  ·  "),
						style = "bodyDark",
						size = 16,
						sizeUDim = UDim2.new(1, -(btnW + 8), 0.3, 0),
						position = UDim2.new(0, 0, 0.32, 0),
						name = "Rewards",
					})
					local _, barCtl = W.bar(ctx, body, {
						value = 0,
						variant = if m.ready then "gold" else "blue",
						sizeUDim = UDim2.new(1, -(btnW + 8), 0, ctx.px(22)),
						position = UDim2.new(0, 0, 1, 0),
						anchor = Vector2.new(0, 1),
						name = "Bar",
					})
					barCtl.set(math.clamp(m.fraction, 0, 1), true)
					-- Bouton actif uniquement si le serveur déclare la mission prête.
					W.button(ctx, body, {
						text = if m.ready then ctx.t("ui.missions.claim.btn") else ctx.t("ui.missions.active.tag"),
						kind = if m.ready then "gold" else "flat",
						disabled = not m.ready,
						sizeUDim = UDim2.new(0, btnW, 0, ctx.size(52)),
						position = UDim2.new(1, 0, 0.5, 0),
						anchor = Vector2.new(1, 0.5),
						name = "Claim",
						onClick = function()
							claim(m.id)
						end,
					})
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
