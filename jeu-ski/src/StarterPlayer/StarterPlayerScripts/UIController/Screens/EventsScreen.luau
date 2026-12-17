-- Screens/EventsScreen : calendrier des événements automatiques (heure UTC serveur, décomptes). Lecture seule :
-- RequestEvents() renvoie les occurrences calculées par EventSchedule ; aucune action, aucun montant.
-- États : chargement, erreur (Réessayer), vide ; en cours / à venir / terminé distingués par icône + étiquette texte.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EventsModel = require(ReplicatedStorage.Shared.UI.EventsModel)
local Net = require(script.Parent.Parent.Net)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local EventsScreen = {}
local p = Theme.p
local MAX_ENDED = 5

function EventsScreen.render(container: Instance, ctx)
	local scroll = W.scroll(container, { name = "EventsScroll" })
	W.padding(scroll, ctx.px(10))
	W.list(scroll, true, ctx.px(6))
	W.banner(ctx, scroll, "banner_events", { order = 0 })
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
			if child:IsA("GuiObject") and child.Name ~= "Banner" then
				child:Destroy()
			end
		end
		details = {}
	end

	local function showState(kind: string, text: string)
		clearState()
		clearList()
		scroll.Visible = false
		stateRoot = W.stateView(ctx, container, {
			kind = kind,
			text = text,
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
		local order = 0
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

	-- Décomptes rafraîchis chaque seconde ; reconstruction seulement si une occurrence a commencé ou fini.
	task.spawn(function()
		while alive do
			task.wait(1)
			if raw and rows then
				local now = workspace:GetServerTimeNow()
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
	fetch()
	return function()
		alive = false
		clearState()
		scroll:Destroy()
	end
end

return EventsScreen
