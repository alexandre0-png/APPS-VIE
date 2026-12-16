-- Screens/EventsScreen : calendrier des événements automatiques (heure UTC serveur, décomptes). Lecture seule :
-- RequestEvents() renvoie les occurrences calculées par EventSchedule ; aucune action, aucun montant.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EventsModel = require(ReplicatedStorage.Shared.UI.EventsModel)
local Net = require(script.Parent.Parent.Net)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local EventsScreen = {}
local c = Theme.c

function EventsScreen.render(container: Instance, ctx)
	local scroll = W.scroll(container, { name = "EventsScroll" })
	W.padding(scroll, ctx.size(10))
	W.list(scroll, true, ctx.size(6))
	local alive = true
	local rows = nil
	local details = {} -- [id] = label de décompte (mise à jour sans reconstruire les lignes)
	local signature = ""
	local failed = false

	local function detailText(e, now: number): string
		return if e.running
			then ctx.t("ui.events.running.label", { time = EventsModel.countdown(e.endAt, now) })
			else ctx.t("ui.events.upcoming.label", { time = EventsModel.countdown(e.startAt, now) })
	end

	local function signatureOf(list): string
		local parts = {}
		for _, e in list do
			table.insert(parts, e.id .. e.startAt .. tostring(e.running))
		end
		return table.concat(parts, "|")
	end

	local function draw()
		if not alive then
			return
		end
		for _, child in scroll:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		if failed then
			W.label(ctx, scroll, { text = ctx.t("ui.events.error.body"), size = 18, color = c.Danger, height = 50 })
			return
		end
		if not rows then
			return
		end
		if #rows == 0 then
			W.label(ctx, scroll, { text = ctx.t("ui.events.empty.body"), size = 18, color = c.TextDim, height = 50 })
			return
		end
		local now = workspace:GetServerTimeNow()
		details = {}
		signature = signatureOf(rows)
		for i, e in rows do
			local line = W.frame(scroll, { Size = UDim2.new(1, 0, 0, ctx.size(64)), BackgroundColor3 = c.Panel, LayoutOrder = i, Name = "Event_" .. e.id })
			W.corner(line, 8)
			W.padding(line, 6)
			W.label(ctx, line, { text = ctx.t("event." .. e.id .. ".name"), size = 20, bold = true, sizeUDim = UDim2.new(1, 0, 0, ctx.px(28)), name = "Name" })
			local detail = detailText(e, now)
			local label = W.label(ctx, line, {
				text = detail,
				size = 16,
				color = if e.running then c.Focus else c.TextDim,
				sizeUDim = UDim2.new(1, 0, 0, ctx.px(22)),
				position = UDim2.new(0, 0, 0, ctx.px(30)),
				name = "Detail",
			})
			label.Name = "Detail"
			details[e.id .. e.startAt] = label
		end
	end

	local raw = nil
	task.spawn(function()
		local ok, list = Net.invoke("RequestEvents")
		if not alive then
			return
		end
		if ok and type(list) == "table" then
			raw = list
			rows = EventsModel.normalize(raw, workspace:GetServerTimeNow())
		else
			failed = true
		end
		draw()
	end)
	-- Décomptes rafraîchis chaque seconde (les occurrences terminées disparaissent).
	task.spawn(function()
		while alive do
			task.wait(1)
			if raw then
				local now = workspace:GetServerTimeNow()
				rows = EventsModel.normalize(raw, now)
				if signatureOf(rows) ~= signature then
					draw() -- une occurrence a commencé ou disparu : reconstruction
				else
					for _, e in rows do
						local label = details[e.id .. e.startAt]
						if label then
							label.Text = detailText(e, now)
						end
					end
				end
			end
		end
	end)
	draw()
	return function()
		alive = false
		scroll:Destroy()
	end
end

return EventsScreen
