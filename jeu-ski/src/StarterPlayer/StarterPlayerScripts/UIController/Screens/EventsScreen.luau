-- Screens/EventsScreen : calendrier des événements automatiques (heure UTC serveur, décomptes). Lecture seule :
-- RequestEvents() renvoie les occurrences calculées par EventSchedule ; aucune action, aucun montant.
-- États : chargement, erreur (Réessayer), vide ; en cours / à venir / terminé distingués par icône + étiquette texte.
-- Section « En direct » au-dessus de la liste (RequestLive / ClaimLive, Shared/UI/LiveModel) : week-end double XP, défi quotidien,
-- course communautaire, carte « Votre rang de la semaine dernière » (récompense de rang, serveur seul juge : rang lu dans le
-- classement partagé). Le client n'envoie qu'un type ("daily" | "weekly" | "rank"), n'affiche que ce que le serveur renvoie et n'invente
-- aucune date : événement absent = carte absente ; compte à rebours seulement avec une date de fin réelle.
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EventsModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("EventsModel"))
local LiveModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("LiveModel"))
local ShopModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("ShopModel"))
local Items = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Items"))
local LiveEvents = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("LiveEvents"))
local EventsConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Events")) :: any
local Locale = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Locale"))
local TracksConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Tracks"))
local Net = require(script.Parent.Parent.Net)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local EventsScreen = {}
local p = Theme.p
local MAX_ENDED = 5
local ERROR_TEXT = Color3.fromRGB(170, 30, 30) -- message d'échec sur carte claire
local ERROR_TEXT_DARK = Color3.fromRGB(255, 170, 170) -- sur carte sombre
local SELF_ROW = Color3.fromRGB(255, 214, 102)

local liveCache: { at: number, data: any }? = nil -- cache client 30 s (limite serveur 6 appels / 30 s)
local liveRefresh: (() -> ())? = nil -- relecture de l'écran ouvert

-- Appelé par init quand LiveReady arrive : le cache est périmé, l'écran ouvert se met à jour.
function EventsScreen.invalidateLive()
	liveCache = nil
	if liveRefresh then
		liveRefresh()
	end
end

function EventsScreen.render(container: Instance, ctx)
	local scroll = W.scroll(container, { name = "EventsScroll" })
	W.padding(scroll, ctx.px(10))
	W.list(scroll, true, ctx.px(6))
	W.banner(ctx, scroll, "banner_events", { order = 0 })
	local liveHost = W.frame(scroll, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, Name = "LiveSection" })
	W.list(liveHost, true, ctx.px(6))
	local alive = true
	local rows = nil
	local raw = nil
	local details = {} -- [clé] = label de décompte (mis à jour sans reconstruire les lignes)
	local signature = ""
	local seen = {} -- [clé] = occurrence vue en cours ou à venir
	local ended = {} -- occurrences terminées pendant que l'écran est ouvert (les plus récentes d'abord)
	local stateRoot: Instance? = nil

	local fetch

	local function keyOf(e): string
		return e.id .. ":" .. tostring(e.startAt)
	end

	local function detailText(e, now: number): string
		return if e.running
			then ctx.t("ui.events.running.label", { time = EventsModel.countdown(e.endAt, now) })
			else ctx.t("ui.events.upcoming.label", { time = EventsModel.countdown(e.startAt, now) })
	end

	local function signatureOf(list): string
		local parts = {}
		for _, e in list do
			table.insert(parts, keyOf(e) .. tostring(e.running))
		end
		return table.concat(parts, "|") .. "#" .. #ended
	end

	local function clearState()
		if stateRoot then
			stateRoot:Destroy()
			stateRoot = nil
		end
	end

	local function clearList()
		for _, child in scroll:GetChildren() do
			if child:IsA("GuiObject") and child.Name ~= "Banner" and child.Name ~= "LiveSection" then
				child:Destroy()
			end
		end
		details = {}
	end

	local function showState(kind: string, text: string)
		clearState()
		clearList()
		stateRoot = W.stateView(ctx, scroll, {
			kind = kind,
			text = text,
			sizeUDim = UDim2.new(1, 0, 0, ctx.px(220)),
			order = 100,
			retryText = ctx.t("ui.common.retry.btn"),
			onRetry = function()
				fetch()
			end,
			name = "EventsState",
		})
		if kind == "error" then
			ctx.sound("ui_erreur")
		end
	end

	-- state : "running" | "upcoming" | "ended"
	local function buildCard(e, state: string, order: number, now: number)
		local running = state == "running"
		local _, body = W.card(ctx, scroll, {
			variant = if running then "dark" else "frost",
			sizeUDim = UDim2.new(1, 0, 0, ctx.size(76)),
			order = order,
			name = "Event_" .. e.id,
		})
		local iconPx = ctx.px(34)
		W.icon(body, if running then "icon_bolt" elseif state == "ended" then "icon_check" else "icon_clock", {
			size = iconPx,
			color = if running then p.gold else p.textDark,
			position = UDim2.new(0, 0, 0.5, 0),
			anchor = Vector2.new(0, 0.5),
			name = "StateIcon",
		})
		local textX = iconPx + ctx.px(10)
		local tagW = ctx.px(104)
		local nameLabel = W.label(ctx, body, {
			text = ctx.t("event." .. e.id .. ".name"),
			size = 20,
			bold = true,
			dark = not running,
			sizeUDim = UDim2.new(1, -(textX + tagW + ctx.px(6)), 0.5, 0),
			position = UDim2.new(0, textX, 0, 0),
			name = "Name",
		})
		nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
		-- étiquette texte (l'état n'est jamais signalé par la couleur ou l'icône seules)
		local tagKey = if running then "ui.events.live.tag" elseif state == "ended" then "ui.events.ended.tag" else "ui.events.soon.tag"
		W.label(ctx, body, {
			text = ctx.t(tagKey),
			size = 16,
			bold = true,
			dark = not running,
			color = if running then p.gold else nil,
			alignX = Enum.TextXAlignment.Right,
			sizeUDim = UDim2.new(0, tagW, 0.5, 0),
			position = UDim2.new(1, 0, 0, 0),
			anchor = Vector2.new(1, 0),
			name = "Tag",
		})
		local detail = W.label(ctx, body, {
			text = if state == "ended" then ctx.t("ui.events.ended.label") else detailText(e, now),
			style = if running then "body" else "bodyDark",
			size = 18,
			color = if running then p.gold else nil,
			sizeUDim = UDim2.new(1, -textX, 0.5, 0),
			position = UDim2.new(0, textX, 0.5, 0),
			name = "Detail",
		})
		if state ~= "ended" then
			details[keyOf(e)] = detail
		end
	end

	local function draw()
		if not alive or not rows then
			return
		end
		clearState()
		clearList()
		if #rows == 0 and #ended == 0 then
			showState("empty", ctx.t("ui.events.empty.body"))
			return
		end
		scroll.Visible = true
		local now = workspace:GetServerTimeNow()
		signature = signatureOf(rows)
		local order = 100
		for _, e in rows do
			order += 1
			buildCard(e, if e.running then "running" else "upcoming", order, now)
		end
		for _, e in ended do
			order += 1
			buildCard(e, "ended", order, now)
		end
	end

	local function refresh(now: number)
		local previous = seen
		rows = EventsModel.normalize(raw, now)
		seen = {}
		for _, e in rows do
			seen[keyOf(e)] = e
		end
		-- une occurrence vue puis disparue est terminée : conservée en bas, étiquette « Terminé »
		for key, e in previous do
			if not seen[key] then
				table.insert(ended, 1, e)
			end
		end
		while #ended > MAX_ENDED do
			table.remove(ended)
		end
	end

	fetch = function()
		raw = nil
		rows = nil
		showState("loading", ctx.t("ui.common.loading.body"))
		task.spawn(function()
			local ok, list = Net.invoke("RequestEvents")
			if not alive then
				return
			end
			if ok and type(list) == "table" then
				raw = list
				seen = {}
				ended = {}
				refresh(workspace:GetServerTimeNow())
				draw()
			else
				showState("error", ctx.t("ui.events.error.body"))
			end
		end)
	end

	----------------------------------------------------------------------------------------------------
	-- Section « En direct »
	local live = nil -- LiveModel.normalize(...) ou nil
	local liveStatus = "loading" -- "loading" | "error" | "ready"
	local liveRequest = 0
	local liveSignature = ""
	local liveTimers = {} -- { { label, text(now) -> string } } : décomptes mis à jour sans reconstruire les cartes
	local claiming: string? = nil -- un seul envoi ClaimLive à la fois
	local messages = {} -- [kind] = { text, isError } : dernier résultat de réclamation affiché dans la carte
	local lastForced = -1e9
	local fetchLive
	local drawLive

	local function known(key: string): boolean
		return Locale.Strings[key] ~= nil
	end

	local function trackName(trackId: string?): string?
		local def = if trackId then TracksConfig.get(trackId) else nil
		local key = if def then def.nameKey else nil
		if type(key) == "string" and known(key) then
			return ctx.t(key)
		end
		return nil
	end

	-- Noms (traduits) d'objets cosmétiques connus du catalogue ; un id inconnu est ignoré.
	local function itemNames(ids: { string }): string
		local names = {}
		for _, id in ids do
			local item = Items.byId(id)
			if item then
				table.insert(names, ShopModel.displayName(item, ctx.t))
			end
		end
		return table.concat(names, ", ")
	end

	local function signatureNow(now: number): string
		if not live then
			return liveStatus
		end
		local parts = { liveStatus, tostring(claiming) }
		if live.xpWeekend then
			table.insert(parts, LiveModel.xpState(live.xpWeekend, now))
		end
		if live.daily then
			table.insert(parts, tostring(live.daily.endsAt ~= nil and live.daily.endsAt <= now))
		end
		if live.weekly then
			table.insert(parts, tostring(live.weekly.endsAt ~= nil and live.weekly.endsAt <= now))
		end
		if live.lastWeek and live.lastWeek.status == "settling" and live.lastWeek.availableAt then
			table.insert(parts, tostring(live.lastWeek.availableAt <= now)) -- rangs devenus définitifs : relecture
		end
		return table.concat(parts, "|")
	end

	local function claim(kind: string)
		if claiming or not alive then
			return
		end
		claiming = kind
		messages[kind] = nil
		drawLive()
		task.spawn(function()
			local ok, response = Net.invoke("ClaimLive", kind)
			claiming = nil
			local result = LiveModel.normalizeClaim(if ok then response else nil)
			if result.ok then
				local g = result.granted
				if kind == "rank" then
					local names = itemNames(g.items)
					messages[kind] = {
						text = if names ~= ""
							then ctx.t("ui.live.lastweek_granted_items.hint", { coins = ctx.number(g.coins), items = names })
							else ctx.t("ui.live.lastweek_granted.hint", { coins = ctx.number(g.coins) }),
						isError = false,
					}
				else
					messages[kind] = if g.coins + g.xp > 0 then { text = ctx.t("ui.live.granted.label", { coins = ctx.number(g.coins), xp = ctx.number(g.xp) }), isError = false } else nil
				end
			else
				ctx.sound("ui_erreur")
				messages[kind] = { text = ctx.t(LiveModel.reasonKey(result.reason, known)), isError = true }
			end
			liveCache = nil
			if alive then
				drawLive()
				fetchLive(true) -- relit l'état serveur (réclamé / pas terminé / indisponible)
			end
		end)
	end

	-- Une carte : rows = { { h = px, build = function(body, y) } } posées l'une sous l'autre ; hauteur de carte déduite.
	local function liveCard(variant: string, order: number, name: string, rowsDef)
		local gap = ctx.px(4)
		local total = ctx.px(26)
		for _, r in rowsDef do
			total += r.h + gap
		end
		local _, body = W.card(ctx, liveHost, { variant = variant, sizeUDim = UDim2.new(1, 0, 0, total), order = order, name = name })
		local y = 0
		for _, r in rowsDef do
			r.build(body, y)
			y += r.h + gap
		end
	end

	local function textRow(h: number, props: { [string]: any })
		return {
			h = h,
			build = function(body: Instance, y: number)
				local o = table.clone(props)
				o.sizeUDim = o.sizeUDim or UDim2.new(1, 0, 0, h)
				o.position = UDim2.new(0, 0, 0, y)
				W.label(ctx, body, o)
			end,
		}
	end

	-- Ligne titre : nom de l'événement à gauche, étiquette d'état (texte) à droite.
	local function headerRow(dark: boolean, nameKey: string, tagKey: string, tagColor: Color3?)
		local h = ctx.px(30)
		return {
			h = h,
			build = function(body: Instance, y: number)
				local tagW = ctx.px(120)
				local name = W.label(ctx, body, {
					text = ctx.t(nameKey),
					size = 20,
					bold = true,
					dark = not dark,
					sizeUDim = UDim2.new(1, -(tagW + ctx.px(6)), 0, h),
					position = UDim2.new(0, 0, 0, y),
					name = "Name",
				})
				name.TextXAlignment = Enum.TextXAlignment.Left
				W.label(ctx, body, {
					text = ctx.t(tagKey),
					size = 16,
					bold = true,
					dark = not dark,
					color = tagColor,
					alignX = Enum.TextXAlignment.Right,
					sizeUDim = UDim2.new(0, tagW, 0, h),
					position = UDim2.new(1, 0, 0, y),
					anchor = Vector2.new(1, 0),
					name = "Tag",
				})
			end,
		}
	end

	local function timerRow(dark: boolean, textOf: (number) -> string?, now: number)
		local first = textOf(now)
		if not first then
			return nil
		end
		local h = ctx.px(24)
		return {
			h = h,
			build = function(body: Instance, y: number)
				local label = W.label(ctx, body, {
					text = first,
					style = if dark then "body" else "bodyDark",
					size = 16,
					color = if dark then p.gold else nil,
					sizeUDim = UDim2.new(1, 0, 0, h),
					position = UDim2.new(0, 0, 0, y),
					name = "Timer",
				})
				table.insert(liveTimers, {
					label = label,
					text = function(n: number): string
						return textOf(n) or label.Text
					end,
				})
			end,
		}
	end

	local function rewardRow(dark: boolean, reward)
		return textRow(ctx.px(24), {
			text = ctx.t("ui.live.reward.label", { coins = ctx.number(reward.coins), xp = ctx.number(reward.xp) }),
			style = if dark then "body" else "bodyDark",
			size = 16,
			name = "Reward",
		})
	end

	local function messageRow(kind: string, dark: boolean)
		local m = messages[kind]
		if not m then
			return nil
		end
		return textRow(ctx.px(40), {
			text = m.text,
			style = if dark then "body" else "bodyDark",
			size = 16,
			color = if m.isError then (if dark then ERROR_TEXT_DARK else ERROR_TEXT) else nil,
			name = "Message",
		})
	end

	local function claimRow(kind: string, enabled: boolean)
		local h = ctx.size(48)
		return {
			h = h,
			build = function(body: Instance, y: number)
				W.button(ctx, body, {
					text = ctx.t("ui.live.claim.btn"),
					kind = if enabled then "gold" else "flat",
					icon = "icon_star",
					disabled = not enabled or claiming ~= nil,
					sizeUDim = UDim2.new(1, 0, 0, h),
					position = UDim2.new(0, 0, 0, y),
					name = "ClaimLive_" .. kind,
					onClick = function()
						claim(kind)
					end,
				})
			end,
		}
	end

	local function add(list, row)
		if row then
			table.insert(list, row)
		end
	end

	local function xpCard(xp, order: number, now: number)
		local state = LiveModel.xpState(xp, now)
		local dark = state == "active"
		local rowsDef = {}
		local tagKey = if state == "active" then "ui.live.active.tag" elseif state == "soon" then "ui.events.soon.tag" else "ui.events.ended.tag"
		add(rowsDef, headerRow(dark, xp.nameKey, tagKey, if dark then p.gold else nil))
		add(
			rowsDef,
			textRow(ctx.px(30), {
				text = ctx.t("ui.live.mult.label", { n = LiveModel.formatMultiplier(xp.multiplier, ctx.lang()) }),
				size = 24,
				number = true,
				dark = not dark,
				color = if dark then p.gold else nil,
				name = "Multiplier",
			})
		)
		if state == "active" and xp.endAt then
			local endAt = xp.endAt
			add(
				rowsDef,
				timerRow(dark, function(n: number): string?
					return ctx.t("ui.live.ends.label", { time = EventsModel.countdown(endAt, n) })
				end, now)
			)
		elseif state == "soon" and xp.startAt then
			local date = LiveModel.formatDate(xp.startAt)
			if date then
				add(rowsDef, textRow(ctx.px(24), { text = ctx.t("ui.live.starts.label", { date = date }), style = "bodyDark", size = 16, name = "Starts" }))
			end
		end
		liveCard(if dark then "dark" else "frost", order, "Live_xp", rowsDef)
	end

	local function dailyCard(d, order: number, now: number)
		local state = LiveModel.dailyState(d)
		local dark = state == "done"
		local rowsDef = {}
		local tagKey = if state == "claimed" then "ui.season.claimed.tag" elseif state == "done" then "ui.live.done.tag" else "ui.live.progress.tag"
		add(rowsDef, headerRow(dark, d.nameKey, tagKey, if dark then p.gold else nil))
		local track = trackName(d.trackId)
		if track then
			add(rowsDef, textRow(ctx.px(24), { text = ctx.t("ui.live.track.label", { name = track }), style = if dark then "body" else "bodyDark", size = 16, name = "Track" }))
		end
		add(rowsDef, rewardRow(dark, d.reward))
		if d.endsAt and d.endsAt > now then
			local endsAt = d.endsAt
			add(
				rowsDef,
				timerRow(dark, function(n: number): string?
					return ctx.t("ui.live.ends.label", { time = EventsModel.countdown(endsAt, n) })
				end, now)
			)
		end
		add(rowsDef, messageRow("daily", dark))
		add(rowsDef, claimRow("daily", LiveModel.canClaimDaily(d)))
		liveCard(if dark then "dark" else "frost", order, "Live_daily", rowsDef)
	end

	local function boardRow(r)
		local h = ctx.px(26)
		return {
			h = h,
			build = function(body: Instance, y: number)
				local row = W.frame(body, {
					Size = UDim2.new(1, 0, 0, h),
					Position = UDim2.new(0, 0, 0, y),
					Name = "Board_" .. r.rank,
				})
				if r.isSelf then
					row.BackgroundColor3 = SELF_ROW
					row.BackgroundTransparency = 0.45
					W.corner(row, 6)
				end
				local rankW, timeW = ctx.px(44), ctx.px(96)
				W.label(ctx, row, {
					text = "#" .. r.rank,
					size = 16,
					number = true,
					dark = true,
					sizeUDim = UDim2.new(0, rankW, 1, 0),
					position = UDim2.new(0, ctx.px(4), 0, 0),
					name = "Rank",
				})
				-- nom du joueur : texte simple (RichText jamais activé), « (Toi) » en texte pour la ligne du joueur
				local name = W.label(ctx, row, {
					text = if r.isSelf then r.name .. " " .. ctx.t("ui.live.you.tag") else r.name,
					size = 16,
					bold = r.isSelf,
					dark = true,
					sizeUDim = UDim2.new(1, -(rankW + timeW + ctx.px(12)), 1, 0),
					position = UDim2.new(0, rankW + ctx.px(4), 0, 0),
					name = "PlayerName",
				})
				name.TextXAlignment = Enum.TextXAlignment.Left
				W.label(ctx, row, {
					text = LiveModel.formatSeconds(r.seconds),
					size = 16,
					number = true,
					dark = true,
					alignX = Enum.TextXAlignment.Right,
					sizeUDim = UDim2.new(0, timeW, 1, 0),
					position = UDim2.new(1, -ctx.px(4), 0, 0),
					anchor = Vector2.new(1, 0),
					name = "Time",
				})
			end,
		}
	end

	local function weeklyCard(w, order: number, now: number)
		local rowsDef = {}
		local over = w.endsAt ~= nil and w.endsAt <= now
		local tagKey = if w.claimed then "ui.season.claimed.tag" elseif over then "ui.events.ended.tag" else "ui.live.active.tag"
		add(rowsDef, headerRow(false, w.nameKey, tagKey, nil))
		local track = trackName(w.trackId)
		if track then
			add(rowsDef, textRow(ctx.px(24), { text = ctx.t("ui.live.track.label", { name = track }), style = "bodyDark", size = 16, name = "Track" }))
		end
		add(
			rowsDef,
			textRow(ctx.px(26), {
				text = if w.best then ctx.t("ui.live.best.label", { time = LiveModel.formatSeconds(w.best) }) else ctx.t("ui.live.nobest.label"),
				size = 18,
				bold = true,
				dark = true,
				name = "Best",
			})
		)
		if w.rank then
			add(rowsDef, textRow(ctx.px(24), { text = ctx.t("ui.live.rank.label", { n = ctx.number(w.rank) }), style = "bodyDark", size = 16, name = "RankLine" }))
		end
		add(rowsDef, textRow(ctx.px(24), { text = W.upper(ctx.t("ui.live.board.label")), style = "section", size = 14, dark = true, name = "BoardTitle" }))
		local lines = LiveModel.boardRows(w, Players.LocalPlayer.UserId)
		if #lines == 0 then
			add(rowsDef, textRow(ctx.px(24), { text = ctx.t("ui.live.board_empty.label"), style = "bodyDark", size = 16, name = "BoardEmpty" }))
		end
		for _, r in lines do
			add(rowsDef, boardRow(r))
		end
		if w.endsAt and w.endsAt > now then
			local endsAt = w.endsAt
			add(
				rowsDef,
				timerRow(false, function(n: number): string?
					return ctx.t("ui.live.ends.label", { time = EventsModel.countdown(endsAt, n) })
				end, now)
			)
		end
		add(rowsDef, rewardRow(false, w.reward))
		add(rowsDef, messageRow("weekly", false))
		add(rowsDef, claimRow("weekly", LiveModel.canClaimWeekly(w)))
		liveCard("frost", order, "Live_weekly", rowsDef)
	end

	-- Carte « Votre rang de la semaine dernière » : lignes et hauteurs viennent de LiveModel (testées en rectangles, 6 langues).
	local function rankCard(lw, order: number)
		local tx = {
			t = function(key: string, params: { [string]: any }?): string
				return ctx.t(key, params)
			end,
			trackName = trackName,
			day = LiveModel.formatDay,
			number = ctx.number,
			items = itemNames,
			outsideN = LiveEvents.WeeklyRace.boardSize,
		}
		local cardRows = LiveModel.rankRows(lw, tx, messages.rank)
		local hostW = liveHost.AbsoluteSize.X
		local layout = LiveModel.layoutRows(cardRows, {
			width = math.max(200, (if hostW > 0 then hostW else 360) - ctx.px(28)),
			pad = ctx.px(26),
			gap = ctx.px(4),
			font = ctx.font,
			buttonH = ctx.size(48),
		})
		local rowsDef = {}
		for i, r in cardRows do
			local h = layout.rects[i].h
			if r.kind == "button" then
				local isClaim = r.id == "Claim"
				table.insert(rowsDef, {
					h = h,
					build = function(body: Instance, y: number)
						W.button(ctx, body, {
							text = r.text,
							kind = if isClaim then "gold" else "flat",
							icon = if isClaim then "icon_star" else nil,
							disabled = claiming ~= nil,
							sizeUDim = UDim2.new(1, 0, 0, h),
							position = UDim2.new(0, 0, 0, y),
							name = if isClaim then "ClaimLive_rank" else "LiveRankRetry",
							onClick = function()
								if isClaim then
									claim("rank")
								else
									fetchLive(true)
								end
							end,
						})
					end,
				})
			else
				local props: { [string]: any } = { text = r.text, size = r.size, name = r.id }
				if r.bold then
					props.bold = true
					props.dark = true
				else
					props.style = "bodyDark"
				end
				if r.isError then
					props.color = ERROR_TEXT
				end
				table.insert(rowsDef, textRow(h, props))
			end
		end
		liveCard("frost", order, "Live_rank", rowsDef)
	end

	local function liveState(kind: string, text: string, height: number)
		W.stateView(ctx, liveHost, {
			kind = kind,
			text = text,
			retryText = ctx.t("ui.common.retry.btn"),
			sizeUDim = UDim2.new(1, 0, 0, height),
			order = 2,
			name = "LiveState",
			onRetry = function()
				fetchLive(true)
			end,
		})
	end

	-- Redessine seulement la section : sélection manette (par nom de bouton) et défilement conservés.
	drawLive = function()
		if not alive then
			return
		end
		local selected = GuiService.SelectedObject
		local selectedName = if selected and selected:IsDescendantOf(liveHost) then selected.Name else nil
		local canvas = scroll.CanvasPosition
		for _, child in liveHost:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		liveTimers = {}
		local now = workspace:GetServerTimeNow()
		liveSignature = signatureNow(now)
		if liveStatus == "loading" and not live then
			liveState("loading", ctx.t("ui.common.loading.body"), ctx.px(120))
		elseif liveStatus == "error" and not live then
			liveState("error", ctx.t("ui.live.error.body"), ctx.px(190))
			ctx.sound("ui_erreur")
		elseif LiveModel.isEmpty(live) then
			liveState("empty", ctx.t("ui.live.empty.body"), ctx.px(120))
		elseif live then
			W.label(ctx, liveHost, {
				text = W.upper(ctx.t("ui.live.section.label")),
				style = "section",
				height = 28,
				order = 1,
				alignX = Enum.TextXAlignment.Center,
				name = "LiveHeader",
			})
			if live.xpWeekend and known(live.xpWeekend.nameKey) then
				xpCard(live.xpWeekend, 2, now)
			end
			if live.daily and known(live.daily.nameKey) then
				dailyCard(live.daily, 3, now)
			end
			if live.weekly and known(live.weekly.nameKey) then
				weeklyCard(live.weekly, 4, now)
			end
			if live.weekly or live.lastWeek then
				rankCard(live.lastWeek, 5) -- vide si aucune participation : le palmarès de rang reste découvrable
			end
		end
		if selectedName then
			local target = liveHost:FindFirstChild(selectedName, true)
			if not (target and target:IsA("GuiButton") and target.Selectable) then
				target = nil
				for _, d in liveHost:GetDescendants() do
					if d:IsA("GuiButton") and d.Selectable then
						target = d
						break
					end
				end
			end
			if target then
				GuiService.SelectedObject = target
			end
		end
		task.defer(function()
			if alive then
				scroll.CanvasPosition = canvas
			end
		end)
	end

	fetchLive = function(force: boolean)
		-- Limite serveur de RequestLive : 6 appels / 30 s. Même forcée, une relecture trop proche de la précédente réutilise le cache
		-- (les relectures après réclamation et les LiveReady en rafale ne doivent jamais saturer la limite).
		local sinceLast = if liveCache then os.clock() - liveCache.at else math.huge
		if liveCache and (sinceLast < 5 or (not force and sinceLast < LiveModel.CacheSeconds)) then
			live, liveStatus = liveCache.data, "ready"
			drawLive()
			return
		end
		liveRequest += 1
		local mine = liveRequest
		if not live then
			liveStatus = "loading"
			drawLive()
		end
		task.spawn(function()
			local ok, payload = Net.invoke("RequestLive")
			if not alive or mine ~= liveRequest then
				return
			end
			local normalized = if ok then LiveModel.normalize(payload) else nil
			if normalized then
				liveCache = { at = os.clock(), data = normalized }
				live, liveStatus = normalized, "ready"
			elseif not live then
				liveStatus = "error"
			end -- sinon : dernière vue valide conservée
			drawLive()
		end)
	end

	-- LiveReady (défi terminé, meilleur temps) : relecture groupée, au plus une par seconde.
	local refreshQueued = false
	liveRefresh = function()
		if refreshQueued or not alive then
			return
		end
		refreshQueued = true
		task.delay(1, function()
			refreshQueued = false
			if alive then
				fetchLive(true)
			end
		end)
	end

	-- Décomptes rafraîchis chaque seconde ; reconstruction seulement si une occurrence a commencé ou fini.
	task.spawn(function()
		while alive do
			task.wait(1)
			local tickNow = workspace:GetServerTimeNow()
			if live or liveStatus ~= "ready" then
				if signatureNow(tickNow) ~= liveSignature then
					-- un événement a commencé / fini ou un défi est arrivé à échéance : cartes rafraîchies, et relecture serveur au plus toutes les 30 s
					drawLive()
					if live and os.clock() - lastForced >= LiveModel.CacheSeconds then
						lastForced = os.clock()
						fetchLive(true)
					end
				else
					for _, timer in liveTimers do
						timer.label.Text = timer.text(tickNow)
					end
				end
			end
			if raw and rows then
				local now = tickNow
				refresh(now)
				if signatureOf(rows) ~= signature then
					draw()
				else
					for _, e in rows do
						local label = details[keyOf(e)]
						if label then
							label.Text = detailText(e, now)
						end
					end
				end
			end
		end
	end)
	-- Aucun événement programmé (Config/Events) : ni liste, ni état « vide » ou « erreur » ; seule la section « En direct ».
	if #(EventsConfig.Schedule or EventsConfig.Rotation or {}) > 0 then
		fetch()
	end
	fetchLive(false)
	return function()
		alive = false
		liveRefresh = nil
		clearState()
		scroll:Destroy()
	end
end

return EventsScreen
