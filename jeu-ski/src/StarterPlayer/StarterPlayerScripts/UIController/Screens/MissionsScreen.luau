-- Screens/MissionsScreen : missions quotidiennes, hebdomadaires, carrière et sponsors.
-- Le client ne transmet que l'identifiant à réclamer (ClaimMission) ; progression, récompense et versement sont serveur.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MissionsModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("MissionsModel"))
local StreakModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("StreakModel"))
local UI = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UI"))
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

local GRANTED_SECONDS = 3.5 -- durée pendant laquelle une carte réclamée reste affichée avec les montants versés

-- Ordre d'affichage d'un groupe : missions prêtes d'abord, puis les plus proches de la fin, puis par identifiant (stable).
local function displayOrder(list)
	local sorted = table.clone(list)
	table.sort(sorted, function(a, b)
		if a.ready ~= b.ready then
			return a.ready
		end
		if a.fraction ~= b.fraction then
			return a.fraction > b.fraction
		end
		return a.id < b.id
	end)
	return sorted
end

-- env : { toast(text, isError?) }
function MissionsScreen.render(container: Instance, ctx, env)
	local scroll = W.scroll(container, { name = "MissionsScroll" })
	W.padding(scroll, ctx.px(10))
	W.list(scroll, true, ctx.px(6))
	W.banner(ctx, scroll, "banner_missions", { order = 0 })
	-- Section « Série de connexion » (en tête, toujours visible même si les missions sont en erreur).
	local streakRoot = W.frame(scroll, { Name = "Streak", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1 })
	W.list(streakRoot, true, ctx.px(6))
	local alive = true
	local model = MissionsModel.normalize(nil)
	local lastView: any = nil -- dernière vue serveur brute (re-normalisée quand une carte « réclamée » expire)
	local loaded = false
	local claiming = false
	local streak: any = nil -- StreakModel.normalize du dernier RequestStreak
	local streakStatus = "loading" -- "loading" | "error" | "ready"
	local streakFetching = false
	local streakClaiming = false
	local lastStreakFetch = 0
	local streakResetLabel: TextLabel? = nil
	local streakFetch
	local ghosts = {} -- [id] = mission réclamée, gardée à l'écran GRANTED_SECONDS même si le serveur la retire de la liste
	local grantedBy = {} -- [id] = { granted, animated } : montants réellement versés (événement MissionClaimed)
	local cancels = {} -- annulations des compteurs animés
	local claimedLocal = {} -- [id] = true : réclamée avec succès, en attendant la mise à jour serveur
	local connections = {}
	local resetLabels = {} -- [kind] = label du compte à rebours (mis à jour sur place)
	local signature = ""
	local stateRoot: Instance? = nil

	local function clear()
		for _, child in scroll:GetChildren() do
			if child:IsA("GuiObject") and child.Name ~= "Banner" and child.Name ~= "Streak" then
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
		-- l'état occupe une zone de la liste, sous la série de connexion (qui reste visible)
		stateRoot = W.stateView(ctx, scroll, {
			kind = kind,
			text = text,
			retryText = ctx.t("ui.common.retry.btn"),
			sizeUDim = UDim2.new(1, 0, 0, ctx.px(200)),
			order = 5,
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
		if streak and streakStatus == "ready" then
			if streakResetLabel and streakResetLabel.Parent then
				local countdown = MissionsModel.countdown(streak.resetAt, now)
				if countdown then
					streakResetLabel.Text = ctx.t("ui.missions.streak_reset.label", { time = countdown })
				end
			end
			-- minuit UTC passé : une nouvelle récompense est peut-être disponible (au plus un renvoi toutes les 30 s)
			if StreakModel.expired(streak, now) and not streakFetching and os.clock() - lastStreakFetch > 30 then
				streakFetch()
			end
		end
		for kind, label in resetLabels do
			if label.Parent then
				local countdown = MissionsModel.countdown(model.resets[kind], now)
				if countdown then
					label.Text = ctx.t("ui.missions.reset_" .. kind .. ".label", { time = countdown })
				end
			end
		end
	end

	local apply

	-- Montants réellement versés (MissionClaimed) sur la carte : « +N Pièces · +N XP » en style prix, compteur animé une seule
	-- fois (sans animation si « réduire les effets »). Seuls les montants renvoyés par le serveur sont affichés.
	local function paintGranted(card: Instance, id: string)
		local info = grantedBy[id]
		local body = card:FindFirstChild("Body")
		local rewards = body and body:FindFirstChild("Rewards")
		if not info or not rewards or not rewards:IsA("TextLabel") or body:FindFirstChild("Granted") then
			return
		end
		local function format(percent: number): string
			local out = {}
			for _, part in StreakModel.grantedParts(info.granted, percent / 100) do
				table.insert(out, "+" .. ctx.number(part.amount) .. " " .. ctx.t(REWARD_LABEL[part.key]))
			end
			return table.concat(out, "  ·  ")
		end
		if #StreakModel.grantedParts(info.granted) == 0 then
			return -- rien de versé : on garde la ligne de récompense annoncée
		end
		rewards.Visible = false
		local label = W.label(ctx, body, {
			text = "",
			style = "price",
			size = 20,
			sizeUDim = rewards.Size,
			position = rewards.Position,
			name = "Granted",
		})
		if info.animated then
			label.Text = format(100)
		else
			info.animated = true
			table.insert(cancels, W.countTo(ctx, label, 0, 100, format))
		end
	end

	local function expireGhost(id: string)
		ghosts[id] = nil
		grantedBy[id] = nil
		if alive and lastView ~= nil then
			apply(lastView)
		end
	end

	local function claim(id: string, btn: Instance, mission: any)
		if claiming then
			return
		end
		claiming = true
		ghosts[id] = mission -- gardée à l'écran si le serveur retire la mission pendant la réclamation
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
			if ok then
				claimedLocal[id] = true
			end
			-- le bouton d'origine a pu être détruit par une reconstruction (mise à jour serveur pendant l'appel) : on retrouve
			-- le bouton actuel de la carte par son nom
			local card = scroll:FindFirstChild("Mission_" .. id)
			local current = if btn.Parent then btn else (if card then card:FindFirstChild("Claim", true) else nil)
			if current and current:IsA("GuiButton") then
				if ok then
					-- état « récupérée » immédiat, jusqu'à la mise à jour serveur
					W.setText(current, ctx.t("ui.missions.done.btn"))
					W.setVariant(current, "ice")
					W.setDisabled(current, true)
				else
					W.setText(current, previous)
					W.setDim(current, false)
				end
			end
			if ok then
				-- la carte reste visible un instant (même si le serveur retire la mission) pour montrer les montants versés
				task.delay(GRANTED_SECONDS, function()
					if alive then
						expireGhost(id)
					end
				end)
			else
				expireGhost(id)
			end
			ctx.sound(if ok then "ui_click" else "ui_erreur")
			if env and env.toast then
				env.toast(ctx.t(if ok then "ui.missions.claimed.body" else "ui.missions.claim_failed.body"), not ok)
			end
		end)
	end

	----------------------------------------------------------------------------------------------------
	-- Série de connexion : 7 pastilles de récompense (valeurs serveur), bouton « Récupérer », compte à rebours.
	-- Le client ne transmet rien (ClaimStreak sans argument) ; une récompense de série ne se paie jamais.
	local function clearStreakRoot()
		streakResetLabel = nil
		for _, child in streakRoot:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local function toastText(text: string, isError: boolean?)
		if env and env.toast then
			env.toast(text, isError)
		end
	end

	local function drawStreak()
		if not alive then
			return
		end
		clearStreakRoot()
		if streakStatus ~= "ready" or not streak then
			local kind = if streakStatus == "error" then "error" else "loading"
			W.stateView(ctx, streakRoot, {
				kind = kind,
				text = if kind == "error" then ctx.t("ui.missions.streak_error.body") else ctx.t("ui.common.loading.body"),
				retryText = ctx.t("ui.common.retry.btn"),
				sizeUDim = UDim2.new(1, 0, 0, ctx.px(170)),
				order = 1,
				name = "StreakState",
				onRetry = function()
					streakFetch()
				end,
			})
			if kind == "error" then
				ctx.sound("ui_erreur")
			end
			return
		end
		local view = streak
		W.label(ctx, streakRoot, { text = ctx.t("ui.missions.streak.title"), style = "heading", size = 26, color = p.gold, height = 36, order = 1, name = "StreakTitle" })
		W.label(ctx, streakRoot, { text = ctx.t("ui.missions.streak_count.label", { n = ctx.number(view.count) }), size = 16, height = 24, order = 2, name = "StreakCount" })
		local insets = W.insets("panel_frost", 0.3 * ctx.profile.scale, 0.8)
		local rowH = ctx.px(88)
		local infoH = ctx.px(26)
		local btnH = ctx.size(48)
		local gap = ctx.px(6)
		local cardH = math.ceil(insets.top + insets.bottom + rowH + infoH + btnH + gap * 2)
		local _, body = W.card(ctx, streakRoot, { sizeUDim = UDim2.new(1, 0, 0, cardH), order = 3, name = "StreakCard" })
		W.list(body, true, gap)
		local row = W.frame(body, { Size = UDim2.new(1, 0, 0, rowH), LayoutOrder = 1, Name = "StreakDays" })
		local rowGap = ctx.px(4)
		local layout = W.list(row, false, rowGap)
		layout.HorizontalFlex = Enum.UIFlexAlignment.Fill
		local slots = StreakModel.slots(view)
		for _, slot in slots do
			local isToday = slot.state == "today"
			-- jour passé du cycle, ou jour courant déjà réclamé : coche ; sinon pièce
			local done = slot.state == "done" or (isToday and view.claimedToday)
			local fill = if done then p.success elseif isToday then p.gold else p.iceTop
			local cell = W.frame(row, {
				Size = UDim2.new(1 / #slots, -rowGap, 1, 0),
				LayoutOrder = slot.index,
				Name = "Day_" .. slot.index,
				BackgroundColor3 = fill,
				BackgroundTransparency = if isToday or done then 0.1 else 0.55,
				ZIndex = 3,
			})
			W.corner(cell, ctx.px(10))
			-- jour courant : bordure marine épaisse (la mise en valeur ne repose pas sur la couleur seule)
			W.stroke(cell, p.navy, if isToday then 3 else 1, if isToday then 0 else 0.6)
			local ink = if isToday or done then p.navy else p.textDark
			local dayLabel = W.label(ctx, cell, {
				text = ctx.number(slot.index),
				number = true,
				size = 16,
				dark = true,
				color = ink,
				alignX = Enum.TextXAlignment.Center,
				sizeUDim = UDim2.new(0.9, 0, 0.26, 0),
				position = UDim2.new(0.05, 0, 0.04, 0),
				name = "Day",
			})
			dayLabel.ZIndex = 4
			W.icon(cell, if done then "icon_check" else "icon_coin", {
				size = ctx.px(26),
				position = UDim2.new(0.5, 0, 0.5, 0),
				anchor = Vector2.new(0.5, 0.5),
				color = if done then p.navy else nil,
				z = 4,
				name = "StateIcon",
			})
			local rewardLabel = W.label(ctx, cell, {
				text = ctx.number(slot.reward),
				number = true,
				size = 16,
				dark = true,
				color = ink,
				alignX = Enum.TextXAlignment.Center,
				sizeUDim = UDim2.new(0.94, 0, 0.26, 0),
				position = UDim2.new(0.03, 0, 0.7, 0),
				name = "Reward",
			})
			rewardLabel.ZIndex = 4
		end
		local claimable = StreakModel.canClaim(view)
		local info = W.label(ctx, body, {
			text = if claimable
				then ctx.t("ui.missions.streak_today.label", { n = ctx.number(view.nextReward) })
				else ctx.t("ui.missions.streak_reset.label", { time = MissionsModel.countdown(view.resetAt, os.time()) or "--" }),
			style = "bodyDark",
			size = 16,
			alignX = Enum.TextXAlignment.Center,
			sizeUDim = UDim2.new(1, 0, 0, infoH),
			order = 2,
			name = "StreakInfo",
		})
		if not claimable then
			streakResetLabel = info
		end
		local claimBtn
		claimBtn = W.button(ctx, body, {
			text = if claimable then ctx.t("ui.missions.claim.btn") else ctx.t("ui.missions.done.btn"),
			kind = if claimable then "gold" else "flat",
			disabled = not claimable,
			sizeUDim = UDim2.new(1, 0, 0, btnH),
			order = 3,
			name = "StreakClaim",
			onClick = function()
				if streakClaiming or not StreakModel.canClaim(streak) then
					return -- double envoi impossible
				end
				streakClaiming = true
				W.setText(claimBtn, ctx.t("ui.common.loading.body"))
				W.setDisabled(claimBtn, true)
				task.spawn(function()
					local okCall, res = Net.invoke("ClaimStreak")
					streakClaiming = false
					if not alive then
						return
					end
					local result = StreakModel.normalizeClaim(if okCall then res else nil)
					if env and env.onStreakClaimed and (result.ok or result.reason == "already_claimed") then
						env.onStreakClaimed()
					end
					if result.ok then
						if streak then
							streak.claimedToday = true -- la réponse serveur confirme la réclamation ; la vue est redemandée juste après
						end
						toastText(ctx.t("ui.missions.streak_claimed.body", { n = ctx.number(result.coins) }))
					else
						ctx.sound("ui_erreur")
						toastText(ctx.t(if result.reason == "already_claimed" then "ui.missions.streak_already.body" else "ui.missions.claim_failed.body"), result.reason ~= "already_claimed")
					end
					drawStreak()
					streakFetch()
				end)
			end,
		})
	end

	streakFetch = function()
		if streakFetching then
			return
		end
		streakFetching = true
		lastStreakFetch = os.clock()
		if streakStatus ~= "ready" then
			streakStatus = "loading"
			drawStreak()
		end
		task.spawn(function()
			local ok, payload = Net.invoke("RequestStreak")
			streakFetching = false
			if not alive then
				return
			end
			local view = if ok then StreakModel.normalize(payload) else nil
			if view then
				streak = view
				streakStatus = "ready"
			elseif streakStatus ~= "ready" then
				streakStatus = "error"
			end
			drawStreak()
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
		local savedY = scroll.CanvasPosition
		clear()
		signature = signatureOf(model)
		local order = 10
		local function nextOrder(): number
			order += 1
			return order
		end
		local now = os.time()
		for _, kind in MissionsModel.Kinds do
			local list = displayOrder(model.groups[kind])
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
					local cardRoot, body = W.card(ctx, scroll, { sizeUDim = UDim2.new(1, 0, 0, ctx.px(120)), order = nextOrder(), name = "Mission_" .. m.id })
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
						text = ctx.t(m.titleKey, MissionsModel.titleParams(m.target, UI.Hud.StudToMeter, ctx.lang())),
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
							claim(m.id, claimBtn, m)
						end,
					})
					if grantedBy[m.id] then
						paintGranted(cardRoot, m.id)
					end
				end
			end
		end
		task.defer(function()
			if alive and scroll.Parent then
				scroll.CanvasPosition = savedY
			end
		end)
	end

	apply = function(view: any)
		lastView = view
		local fresh = MissionsModel.normalize(view)
		-- une mission réclamée que le serveur vient de retirer reste affichée « récupérée » le temps de l'animation
		for id, snapshot in ghosts do
			local present = false
			for _, m in fresh.groups[snapshot.kind] do
				present = present or m.id == id
			end
			if not present then
				local copy = table.clone(snapshot)
				copy.ready = true
				table.insert(fresh.groups[snapshot.kind], copy)
				fresh.count += 1
			end
		end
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
	-- Montants réellement versés (MissionClaimed, serveur) : animation sur la carte de la mission réclamée.
	table.insert(
		connections,
		Net.listen("MissionClaimed", function(payload)
			local event = StreakModel.normalizeClaimed(payload)
			if not alive or not event or not event.ok then
				return
			end
			local card = scroll:FindFirstChild("Mission_" .. event.id)
			if not card and not ghosts[event.id] then
				return -- aucune carte à animer : rien n'est mémorisé (pas de table qui grossit)
			end
			grantedBy[event.id] = { granted = event.granted, animated = false }
			if card then
				paintGranted(card, event.id)
			end
		end)
	)
	-- Compte à rebours : mis à jour sur place tant que l'écran est ouvert.
	task.spawn(function()
		while alive do
			task.wait(15)
			if alive then
				updateCountdowns()
			end
		end
	end)
	streakFetch()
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
		for _, cancel in cancels do
			cancel()
		end
		clearState()
		scroll:Destroy()
	end
end

return MissionsScreen
