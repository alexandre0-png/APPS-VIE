-- Screens/MissionsScreen : missions quotidiennes, hebdomadaires, carrière et sponsors.
-- Le client ne transmet que l'identifiant à réclamer (ClaimMission) ; progression, récompense et versement sont serveur.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MissionsModel = require(ReplicatedStorage.Shared.UI.MissionsModel)
local Net = require(script.Parent.Parent.Net)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local MissionsScreen = {}
local p = Theme.p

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
	W.banner(ctx, scroll, "banner_missions", { order = 0 })
	local alive = true
	local model = MissionsModel.normalize(nil)
	local loaded = false
	local claiming = false
	local claimedLocal = {} -- [id] = true : réclamée avec succès, en attendant la mise à jour serveur
	local connections = {}
	local resetLabels = {} -- [kind] = label du compte à rebours (mis à jour sur place)
	local signature = ""
	local stateRoot: Instance? = nil

	local function clear()
		for _, child in scroll:GetChildren() do
			if child:IsA("GuiObject") and child.Name ~= "Banner" then
				child:Destroy()
			end
		end
		resetLabels = {}
	end

	local function clearState()
		if stateRoot then
			stateRoot:Destroy()
			stateRoot = nil
		end
	end

	local fetch

	-- Écran d'état plein cadre (chargement / vide / erreur avec Réessayer) ; la liste est masquée.
	local function showState(kind: string, text: string)
		clearState()
		scroll.Visible = false
		stateRoot = W.stateView(ctx, container, {
			kind = kind,
			text = text,
			retryText = ctx.t("ui.common.retry.btn"),
			onRetry = function()
				fetch()
			end,
			name = "MissionsState",
		})
		if kind == "error" then
			ctx.sound("ui_erreur")
		end
	end

	local function signatureOf(m): string
		local parts = {}
		for _, kind in MissionsModel.Kinds do
			for _, mission in m.groups[kind] do
				table.insert(parts, string.format("%s:%s:%d:%d:%.3f", mission.id, tostring(mission.ready), mission.step, mission.steps, mission.fraction))
			end
		end
		return table.concat(parts, "|")
	end

	local function updateCountdowns()
		local now = os.time()
		for kind, label in resetLabels do
			if label.Parent then
				local countdown = MissionsModel.countdown(model.resets[kind], now)
				if countdown then
					label.Text = ctx.t("ui.missions.reset_" .. kind .. ".label", { time = countdown })
				end
			end
		end
	end

	local function claim(id: string, btn: Instance)
		if claiming then
			return
		end
		claiming = true
		local label = W.buttonLabel(btn)
		local previous = if label then label.Text else ""
		W.setText(btn, ctx.t("ui.common.loading.body"))
		W.setDim(btn, true)
		task.spawn(function()
			local okCall, result = Net.invoke("ClaimMission", id)
			local ok = okCall and result == true
			claiming = false
			if not alive then
				return
			end
			if btn.Parent then
				if ok then
					-- état « récupérée » immédiat, jusqu'à la mise à jour serveur
					claimedLocal[id] = true
					W.setText(btn, ctx.t("ui.missions.done.btn"))
					W.setVariant(btn, "ice")
					btn.Active = false
					btn.Selectable = false
				else
					W.setText(btn, previous)
					W.setDim(btn, false)
				end
			end
			ctx.sound(if ok then "ui_click" else "ui_erreur")
			if env and env.toast then
				env.toast(ctx.t(if ok then "ui.missions.claimed.body" else "ui.missions.claim_failed.body"))
			end
		end)
	end

	local function draw()
		if not alive then
			return
		end
		clearState()
		if loaded and model.count == 0 then
			clear()
			showState("empty", ctx.t("ui.missions.empty.body"))
			return
		end
		scroll.Visible = true
		local savedY = scroll.CanvasPosition
		clear()
		signature = signatureOf(model)
		local order = 0
		local function nextOrder(): number
			order += 1
			return order
		end
		local now = os.time()
		for _, kind in MissionsModel.Kinds do
			local list = model.groups[kind]
			if #list > 0 then
				W.label(ctx, scroll, { text = ctx.t("ui.missions." .. kind .. ".title"), style = "heading", size = 26, color = p.gold, height = 36, order = nextOrder() })
				local countdown = MissionsModel.countdown(model.resets[kind], now)
				if countdown and (kind == "daily" or kind == "weekly") then
					resetLabels[kind] = W.label(ctx, scroll, {
						text = ctx.t("ui.missions.reset_" .. kind .. ".label", { time = countdown }),
						size = 16,
						height = 24,
						order = nextOrder(),
						name = "Reset_" .. kind,
					})
				end
				for _, m in list do
					local done = claimedLocal[m.id] == true and m.ready
					local _, body = W.card(ctx, scroll, { sizeUDim = UDim2.new(1, 0, 0, ctx.px(120)), order = nextOrder(), name = "Mission_" .. m.id })
					local btnW = ctx.size(140)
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
						sizeUDim = UDim2.new(1, -(btnW + 8 + textX), 0.34, 0),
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
						sizeUDim = UDim2.new(1, -(btnW + 8), 0.34, 0),
						position = UDim2.new(0, 0, 0.36, 0),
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
					-- Bouton actif uniquement si le serveur déclare la mission prête (et pas déjà réclamée ici).
					local claimBtn
					claimBtn = W.button(ctx, body, {
						text = if done then ctx.t("ui.missions.done.btn") elseif m.ready then ctx.t("ui.missions.claim.btn") else ctx.t("ui.missions.active.tag"),
						kind = if m.ready and not done then "gold" else "flat",
						disabled = not m.ready or done,
						sizeUDim = UDim2.new(0, btnW, 0, ctx.size(52)),
						position = UDim2.new(1, 0, 0.5, 0),
						anchor = Vector2.new(1, 0.5),
						name = "Claim",
						onClick = function()
							claim(m.id, claimBtn)
						end,
					})
				end
			end
		end
		task.defer(function()
			if alive and scroll.Parent then
				scroll.CanvasPosition = savedY
			end
		end)
	end

	local function apply(view: any)
		local fresh = MissionsModel.normalize(view)
		-- une réclamation locale n'est valable que tant que le serveur déclare encore la mission prête
		for id in claimedLocal do
			local still = false
			for _, kind in MissionsModel.Kinds do
				for _, m in fresh.groups[kind] do
					still = still or (m.id == id and m.ready)
				end
			end
			if not still then
				claimedLocal[id] = nil
			end
		end
		local changed = not loaded or signatureOf(fresh) ~= signature
		model = fresh
		loaded = true
		if changed then
			draw() -- reconstruction seulement si quelque chose a changé (pas de clignotement sur un renvoi identique)
		else
			updateCountdowns()
		end
	end

	fetch = function()
		loaded = false
		showState("loading", ctx.t("ui.common.loading.body"))
		task.spawn(function()
			local ok, view = Net.invoke("RequestMissions")
			if not alive then
				return
			end
			if ok and type(view) == "table" then
				apply(view)
			else
				showState("error", ctx.t("ui.missions.error.body"))
			end
		end)
	end

	table.insert(
		connections,
		Net.listen("MissionsUpdated", function(view)
			if alive and loaded then
				apply(view)
			end
		end)
	)
	-- Compte à rebours : mis à jour sur place tant que l'écran est ouvert.
	task.spawn(function()
		while alive do
			task.wait(15)
			if alive and loaded then
				updateCountdowns()
			end
		end
	end)
	fetch()

	return function()
		alive = false
		for _, conn in connections do
			if type(conn) == "function" then
				conn()
			else
				conn:Disconnect()
			end
		end
		clearState()
		scroll:Destroy()
	end
end

return MissionsScreen
