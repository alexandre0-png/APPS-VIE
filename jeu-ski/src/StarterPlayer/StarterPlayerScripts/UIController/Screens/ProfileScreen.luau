-- Screens/ProfileScreen : profil du joueur en deux onglets. « Profil » : nom, discipline, soldes en lecture seule (aucune action
-- économique). « Succès » : liste fournie par le serveur (RequestAchievements), cartes avec progression, état texte + icône et objet
-- de récompense ; le client n'envoie rien et ne calcule rien. États chargement / vide / erreur + Réessayer ; cache 20 s.
-- Profil : état de chargement tant que le profil n'est pas reçu ; erreur avec Réessayer si l'attente dépasse PROFILE_TIMEOUT.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AchievementsModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("AchievementsModel"))
local ShopModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("ShopModel"))
local Items = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Items"))
local Locale = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Locale"))
local Net = require(script.Parent.Parent.Net)
local Theme = require(script.Parent.Parent.Theme)
local State = require(script.Parent.Parent.State)
local W = require(script.Parent.Parent.Widgets)

local ProfileScreen = {}
local p = Theme.p
local PROFILE_TIMEOUT = 12

local function renderInfo(container: Instance, ctx)
	local box = W.scroll(container, { name = "Profile" })
	W.padding(box, ctx.px(12))
	W.list(box, true, ctx.px(8))
	local alive = true
	local timedOut = false
	local waitToken = 0
	local stateRoot: Instance? = nil
	local stateKind = ""

	local nameLabel = W.label(ctx, box, {
		text = Players.LocalPlayer.DisplayName,
		size = 34,
		title = true,
		color = p.gold,
		height = 46,
		alignX = Enum.TextXAlignment.Center,
		order = 1,
		name = "PlayerName",
	})
	nameLabel.TextWrapped = false
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	local rows = {}
	local rowFrames = {}
	local function row(order: number, labelKey: string, iconName: string): TextLabel
		local card, body = W.card(ctx, box, { sizeUDim = UDim2.new(1, 0, 0, ctx.size(56)), order = order, name = "Row_" .. order })
		table.insert(rowFrames, card)
		local iconPx = ctx.px(32)
		W.icon(body, iconName, { size = iconPx, color = p.textDark, position = UDim2.new(0, 0, 0.5, 0), anchor = Vector2.new(0, 0.5) })
		local textX = iconPx + ctx.px(10)
		W.label(ctx, body, { text = ctx.t(labelKey), size = 20, bold = true, dark = true, sizeUDim = UDim2.new(0.5, -textX, 1, 0), position = UDim2.new(0, textX, 0, 0) })
		return W.label(ctx, body, {
			text = "",
			size = 24,
			number = true,
			dark = true,
			alignX = Enum.TextXAlignment.Right,
			sizeUDim = UDim2.new(0.5, 0, 1, 0),
			position = UDim2.new(0.5, 0, 0, 0),
			name = "Value",
		})
	end
	rows.discipline = row(2, "ui.profile.discipline.label", "icon_board")
	rows.coins = row(3, "ui.profile.coins.label", "icon_coin")
	rows.tokens = row(4, "ui.profile.tokens.label", "icon_snowflake")
	rows.xp = row(5, "ui.profile.xp.label", "icon_star")

	local update
	local startTimeout

	local function setState(kind: string?)
		kind = kind or ""
		if kind == stateKind then
			return
		end
		stateKind = kind :: string
		if stateRoot then
			stateRoot:Destroy()
			stateRoot = nil
		end
		if kind ~= "" then
			stateRoot = W.stateView(ctx, box, {
				kind = kind,
				text = ctx.t(if kind == "error" then "ui.common.error.body" else "ui.profile.loading.body"),
				retryText = ctx.t("ui.common.retry.btn"),
				sizeUDim = UDim2.new(1, 0, 0, ctx.px(220)),
				order = 6,
				name = "ProfileState",
				onRetry = function()
					timedOut = false
					update()
					if not State.profileLoaded then
						startTimeout()
					end
				end,
			})
			if kind == "error" then
				ctx.sound("ui_erreur")
			end
		end
	end

	startTimeout = function()
		waitToken += 1
		local token = waitToken
		task.delay(PROFILE_TIMEOUT, function()
			if alive and token == waitToken and not State.profileLoaded then
				timedOut = true
				update()
			end
		end)
	end

	update = function()
		if not alive then
			return
		end
		local loaded = State.profileLoaded == true
		for _, f in rowFrames do
			f.Visible = loaded
		end
		if loaded then
			setState(nil)
			local wallet = State.wallet or {}
			rows.discipline.Text = if State.discipline then ctx.t("ui.hud.discipline_" .. State.discipline .. ".label") else ""
			rows.coins.Text = ctx.number(wallet.coins or 0)
			rows.tokens.Text = ctx.number(wallet.tokens or 0)
			rows.xp.Text = ctx.number(wallet.xp or 0)
		elseif timedOut then
			setState("error")
		else
			setState("loading")
		end
	end
	update()
	if not State.profileLoaded then
		startTimeout()
	end
	local conn = State.changed:connect(update)
	return function()
		alive = false
		conn.disconnect()
		box:Destroy()
	end
end

----------------------------------------------------------------------------------------------------
-- Onglet « Succès »
local achCache: { at: number, data: any }? = nil -- cache client 20 s (limite serveur 5 appels / 10 s)
local achRefresh: (() -> ())? = nil -- rafraîchissement de l'onglet s'il est ouvert

local function renderAchievements(container: Instance, ctx)
	local root = W.frame(container, { Size = UDim2.fromScale(1, 1), Name = "Achievements" })
	local scroll = W.scroll(root, { name = "AchievementsScroll" })
	W.padding(scroll, ctx.px(12))
	W.list(scroll, true, ctx.px(8))
	local stateHost = W.frame(root, { Size = UDim2.fromScale(1, 1), Name = "StateHost", ZIndex = 5 })
	local alive = true
	local status = "loading" -- "loading" | "error" | "empty" | "ready"
	local data = nil
	local requestId = 0
	local draw

	local function fresh(): boolean
		return achCache ~= nil and os.clock() - achCache.at < AchievementsModel.CacheSeconds
	end

	-- force : ignore le cache (Réessayer, nouveau succès). Le serveur limite à 5 appels / 10 s : jamais plus d'un appel en vol.
	local function fetch(force: boolean)
		if not force and fresh() and achCache then
			data = achCache.data
			status = if data.total > 0 then "ready" else "empty"
			draw()
			return
		end
		requestId += 1
		local mine = requestId
		if not data then
			status = "loading"
			draw()
		end
		task.spawn(function()
			local ok, payload = Net.invoke("RequestAchievements")
			if not alive or mine ~= requestId then
				return
			end
			local normalized = if ok then AchievementsModel.normalize(payload) else nil
			if normalized then
				achCache = { at = os.clock(), data = normalized }
				data = normalized
				status = if normalized.total > 0 then "ready" else "empty"
			elseif not data then
				status = "error"
			end -- sinon : on garde la dernière liste valide affichée
			draw()
		end)
	end

	local function rewardName(id: string): string
		local item = Items.byId(id)
		return if item then ShopModel.displayName(item, ctx.t) else id
	end

	local function card(entry, order: number)
		local _, body = W.card(ctx, scroll, { sizeUDim = UDim2.new(1, 0, 0, ctx.px(132)), order = order, name = "Ach_" .. entry.id, variant = if entry.done then "dark" else "frost" })
		local onDark = entry.done
		local iconPx = ctx.px(36)
		W.icon(body, if entry.done then "icon_check" else "icon_trophy", {
			size = iconPx,
			color = if entry.done then p.gold else p.textDark,
			position = UDim2.new(0, 0, 0, ctx.px(2)),
			name = "StateIcon",
		})
		local textX = iconPx + ctx.px(10)
		local tagW = ctx.px(110)
		local title = W.label(ctx, body, {
			text = if Locale.Strings[entry.titleKey] then ctx.t(entry.titleKey) else ctx.t("ui.ach.unknown.label"),
			size = 20,
			bold = true,
			dark = not onDark,
			sizeUDim = UDim2.new(1, -(textX + tagW + ctx.px(6)), 0, ctx.px(28)),
			position = UDim2.new(0, textX, 0, 0),
			name = "Title",
		})
		title.TextXAlignment = Enum.TextXAlignment.Left
		W.label(ctx, body, {
			text = ctx.t(if entry.done then "ui.ach.done.tag" else "ui.ach.progress.tag"),
			size = 16,
			bold = true,
			dark = not onDark,
			color = if onDark then p.gold else nil,
			alignX = Enum.TextXAlignment.Right,
			sizeUDim = UDim2.new(0, tagW, 0, ctx.px(28)),
			position = UDim2.new(1, 0, 0, 0),
			anchor = Vector2.new(1, 0),
			name = "Tag",
		})
		W.label(ctx, body, {
			text = if Locale.Strings[entry.descKey] then ctx.t(entry.descKey) else "",
			style = if onDark then "body" else "bodyDark",
			size = 16,
			sizeUDim = UDim2.new(1, -textX, 0, ctx.px(40)),
			position = UDim2.new(0, textX, 0, ctx.px(30)),
			name = "Desc",
		})
		local numW = ctx.px(96)
		local _, bar = W.bar(ctx, body, {
			variant = if entry.done then "gold" else nil,
			value = AchievementsModel.fraction(entry),
			sizeUDim = UDim2.new(1, -(numW + ctx.px(8)), 0, ctx.px(22)),
			position = UDim2.new(0, 0, 0, ctx.px(74)),
			name = "Bar",
		})
		bar.set(AchievementsModel.fraction(entry), false)
		W.label(ctx, body, {
			text = ctx.number(entry.progress) .. "/" .. ctx.number(entry.target),
			size = 16,
			number = true,
			dark = not onDark,
			alignX = Enum.TextXAlignment.Right,
			sizeUDim = UDim2.new(0, numW, 0, ctx.px(24)),
			position = UDim2.new(1, 0, 0, ctx.px(73)),
			anchor = Vector2.new(1, 0),
			name = "Count",
		})
		if entry.item then
			W.label(ctx, body, {
				text = ctx.t("ui.ach.reward.label", { name = rewardName(entry.item) }),
				style = if onDark then "body" else "bodyDark",
				size = 16,
				sizeUDim = UDim2.new(1, 0, 0, ctx.px(24)),
				position = UDim2.new(0, 0, 0, ctx.px(100)),
				name = "Reward",
			})
		end
	end

	draw = function()
		if not alive then
			return
		end
		local canvas = scroll.CanvasPosition
		for _, child in scroll:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		for _, child in stateHost:GetChildren() do
			child:Destroy()
		end
		if status ~= "ready" or not data then
			scroll.Visible = false
			W.stateView(ctx, stateHost, {
				kind = if status == "loading" then "loading" elseif status == "empty" then "empty" else "error",
				text = ctx.t(if status == "loading" then "ui.common.loading.body" elseif status == "empty" then "ui.ach.empty.body" else "ui.ach.error.body"),
				retryText = ctx.t("ui.common.retry.btn"),
				onRetry = function()
					fetch(true)
				end,
			})
			if status == "error" then
				ctx.sound("ui_erreur")
			end
			return
		end
		scroll.Visible = true
		W.label(ctx, scroll, {
			text = ctx.t("ui.ach.count.label", { n = data.doneCount, total = data.total }),
			style = "section",
			height = 30,
			order = 1,
			alignX = Enum.TextXAlignment.Center,
			name = "AchCount",
		})
		for i, entry in data.list do
			card(entry, 10 + i)
		end
		task.defer(function()
			if alive then
				scroll.CanvasPosition = canvas -- le défilement survit au redessin
			end
		end)
	end

	-- Nouveau succès (toast) : relit la liste, au plus une fois par seconde.
	local pending = false
	achRefresh = function()
		if pending or not alive then
			return
		end
		pending = true
		task.delay(1, function()
			pending = false
			if alive then
				fetch(true)
			end
		end)
	end
	draw()
	fetch(false)
	return function()
		alive = false
		achRefresh = nil
		root:Destroy()
	end
end

-- Appelé par init quand AchievementUnlocked arrive : le cache est périmé, l'onglet ouvert se met à jour.
function ProfileScreen.invalidateAchievements()
	achCache = nil
	if achRefresh then
		achRefresh()
	end
end

----------------------------------------------------------------------------------------------------
-- Onglets
local lastTab = "info"
local TAB_RENDER = { info = renderInfo, ach = renderAchievements }

function ProfileScreen.render(container: Instance, ctx)
	local root = W.frame(container, { Size = UDim2.fromScale(1, 1), Name = "ProfileTabs" })
	local pad = ctx.px(10)
	local tabH = ctx.size(48)
	local host = W.frame(root, { Size = UDim2.new(1, 0, 1, -(tabH + pad * 2)), Position = UDim2.fromOffset(0, tabH + pad * 2), Name = "TabHost" })
	local closeTab: (() -> ())? = nil
	local alive = true
	local function show(id: string)
		if not alive then
			return
		end
		if closeTab then
			closeTab()
			closeTab = nil
		end
		lastTab = if TAB_RENDER[id] then id else "info"
		closeTab = TAB_RENDER[lastTab](host, ctx)
	end
	W.tabs(ctx, root, {
		items = {
			{ id = "info", text = ctx.t("ui.profile.tab_info.btn") },
			{ id = "ach", text = ctx.t("ui.profile.tab_ach.btn") },
		},
		current = lastTab,
		height = tabH,
		sizeUDim = UDim2.new(1, -pad * 2, 0, tabH),
		position = UDim2.fromOffset(pad, pad),
		name = "ProfileTabBar",
		onSelect = show,
	})
	show(lastTab)
	return function()
		alive = false
		if closeTab then
			closeTab()
			closeTab = nil
		end
		root:Destroy()
	end
end

return ProfileScreen
