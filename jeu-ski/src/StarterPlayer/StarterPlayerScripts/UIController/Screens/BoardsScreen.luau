-- Screens/BoardsScreen : classements globaux courses (par piste et mode) et batailles (par mode), jour / semaine / global.
-- Lecture seule : RequestRaceBoard / RequestBattleBoard (6 appels par 30 s côté serveur) ; cache client de 30 s par requête.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BoardModel = require(ReplicatedStorage.Shared.UI.BoardModel)
local Hud = require(ReplicatedStorage.Shared.UI.Hud)
local TracksConfig = require(ReplicatedStorage.Config.Tracks)
local UI = require(ReplicatedStorage.Config.UI)
local Net = require(script.Parent.Parent.Net)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local BoardsScreen = {}
local p = Theme.p
local DANGER_LIGHT = Color3.fromRGB(255, 150, 150)
local SILVER = Color3.fromRGB(205, 216, 232)
local BRONZE = Color3.fromRGB(214, 148, 96)
local CACHE_SECONDS = 30
local cache = {} -- partagé entre ouvertures : [clé] = { at, rows }
local names = {} -- [userId] = nom résolu
local resolving = {} -- [userId] = { labels } requêtes de nom en vol (dédoublonnage)

function BoardsScreen.render(container: Instance, ctx)
	local root = W.frame(container, { Size = UDim2.fromScale(1, 1), Name = "Boards" })
	W.padding(root, ctx.px(10))
	W.list(root, true, ctx.px(6))
	local alive = true
	local kind = "race"
	local period = "day"
	local tracks = TracksConfig.list(RunService:IsStudio())
	local trackIndex = 1
	local raceMode = "time_trial"
	local battleMode = "ffa"
	local requestId = 0

	local draw

	local _, kindTabs = W.tabs(ctx, root, {
		items = {
			{ id = "race", text = ctx.t("ui.boards.race.btn") },
			{ id = "battle", text = ctx.t("ui.boards.battle.btn") },
		},
		current = kind,
		order = 1,
		name = "Kind",
		onSelect = function(id)
			kind = id
			draw()
		end,
	})
	local periodItems = {}
	for _, pid in BoardModel.Periods do
		table.insert(periodItems, { id = pid, text = ctx.t("ui.boards." .. pid .. ".btn") })
	end
	local _, periodTabs = W.tabs(ctx, root, {
		items = periodItems,
		current = period,
		order = 2,
		name = "Period",
		onSelect = function(id)
			period = id
			draw()
		end,
	})
	local pickBar = W.scroll(root, { sizeUDim = UDim2.new(1, 0, 0, ctx.size(46)), name = "Pick" })
	pickBar.LayoutOrder = 3
	pickBar.ScrollingDirection = Enum.ScrollingDirection.X
	pickBar.AutomaticCanvasSize = Enum.AutomaticSize.X
	pickBar.CanvasSize = UDim2.new()
	W.list(pickBar, false, ctx.px(6))
	local listArea = W.frame(root, { Size = UDim2.new(1, 0, 1, -(ctx.size(46) * 3 + ctx.size(6) * 3 + 2)), LayoutOrder = 4, Name = "ListArea" })
	local list = W.scroll(listArea, { name = "Rows" })
	W.list(list, true, ctx.px(4))

	local function clear(parent: Instance)
		for _, child in parent:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local function chip(parent: Instance, text: string, selected: boolean, width: number, order: number, name: string, onClick)
		return W.button(ctx, parent, {
			text = text,
			kind = if selected then "toggleOn" else "flat",
			sizeUDim = UDim2.new(0, width, 1, 0),
			order = order,
			name = name,
			onClick = onClick,
		})
	end

	local function message(key: string, color: Color3?)
		clear(list)
		W.label(ctx, list, { text = ctx.t(key), style = "body", color = color, height = 50 })
	end

	local function nameOf(row, label: TextLabel)
		if not row.userId then
			label.Text = row.key
			return
		end
		if names[row.userId] then
			label.Text = names[row.userId]
			return
		end
		label.Text = "…"
		if resolving[row.userId] then
			table.insert(resolving[row.userId], label)
			return
		end
		resolving[row.userId] = { label }
		task.spawn(function()
			local ok, name = pcall(function()
				return Players:GetNameFromUserIdAsync(row.userId)
			end)
			names[row.userId] = if ok and type(name) == "string" then name else tostring(row.userId)
			for _, l in resolving[row.userId] do
				if l.Parent then
					l.Text = names[row.userId]
				end
			end
			resolving[row.userId] = nil
		end)
	end

	local function show(rows)
		clear(list)
		if #rows == 0 then
			W.label(ctx, list, { text = ctx.t("ui.boards.empty.body"), style = "body", height = 50 })
			return
		end
		local me = Players.LocalPlayer.UserId
		for i, row in rows do
			local mine = row.userId == me
			local _, body = W.card(ctx, list, {
				variant = if mine then "dark" else "frost",
				sizeUDim = UDim2.new(1, 0, 0, ctx.size(52)),
				order = i,
				name = "Row_" .. row.rank,
			})
			local textColor = if mine then p.gold else nil
			local rankW = ctx.px(48)
			local medal = if row.rank == 1 then "icon_crown" elseif row.rank <= 3 then "icon_trophy" else nil
			if medal then
				W.icon(body, medal, {
					size = ctx.px(32),
					color = if row.rank == 1 then p.gold elseif row.rank == 2 then SILVER else BRONZE,
					position = UDim2.new(0, 0, 0.5, 0),
					anchor = Vector2.new(0, 0.5),
					name = "Medal",
				})
			else
				W.label(ctx, body, { text = tostring(row.rank), size = 20, number = true, dark = not mine, color = textColor, sizeUDim = UDim2.new(0, rankW, 1, 0), name = "Rank" })
			end
			local nameLabel = W.label(ctx, body, {
				text = "",
				size = 19,
				bold = true,
				dark = not mine,
				color = textColor,
				sizeUDim = UDim2.new(1, -(rankW + ctx.px(150)), 1, 0),
				position = UDim2.new(0, rankW, 0, 0),
				name = "Name",
			})
			nameOf(row, nameLabel)
			local valueText = if kind == "race" then Hud.formatTime(UI.Hud, BoardModel.raceSeconds(row.value)) else ctx.t("ui.boards.wins.label", { n = ctx.number(math.floor(row.value)) })
			W.label(ctx, body, {
				text = valueText,
				size = 19,
				number = true,
				dark = not mine,
				color = textColor,
				alignX = Enum.TextXAlignment.Right,
				sizeUDim = UDim2.new(0, ctx.px(150), 1, 0),
				position = UDim2.new(1, -ctx.px(150), 0, 0),
				name = "Value",
			})
		end
	end

	local function load()
		local a, b
		if kind == "race" then
			local track = tracks[trackIndex]
			if not track then
				message("ui.boards.empty.body")
				return
			end
			a, b = track.id, raceMode
		else
			a, b = battleMode, ""
		end
		local key = BoardModel.cacheKey(kind, a, b, period)
		local entry = cache[key]
		if BoardModel.isFresh(entry, os.clock(), CACHE_SECONDS) then
			show(entry.rows)
			return
		end
		message("ui.boards.loading.body")
		requestId += 1
		local mine = requestId
		task.spawn(function()
			-- Anti-rebond : la limite serveur est de 6 appels / 30 s ; on n'interroge qu'une fois les clics calmés.
			task.wait(0.5)
			if not alive or mine ~= requestId then
				return
			end
			local ok, result
			if kind == "race" then
				ok, result = Net.invoke("RequestRaceBoard", a, b, period)
			else
				ok, result = Net.invoke("RequestBattleBoard", a, period)
			end
			if not alive or mine ~= requestId then
				return
			end
			if not ok or type(result) ~= "table" then
				message("ui.boards.error.body", DANGER_LIGHT)
				return
			end
			local rows = BoardModel.normalize(result)
			cache[key] = { at = os.clock(), rows = rows }
			show(rows)
		end)
	end

	draw = function()
		clear(pickBar)
		kindTabs.set(kind)
		periodTabs.set(period)
		if kind == "race" then
			for i, track in tracks do
				chip(pickBar, ctx.t(track.nameKey), trackIndex == i, ctx.size(190), i, "Track_" .. track.id, function()
					trackIndex = i
					draw()
				end)
			end
			for i, m in BoardModel.RaceModes do
				chip(pickBar, ctx.t("ui.race.mode_" .. m .. ".btn"), raceMode == m, ctx.size(170), 100 + i, "Mode_" .. m, function()
					raceMode = m
					draw()
				end)
			end
		else
			for i, m in BoardModel.BattleModes do
				chip(pickBar, ctx.t("ui.battle.mode_" .. m .. ".btn"), battleMode == m, ctx.size(190), i, "Mode_" .. m, function()
					battleMode = m
					draw()
				end)
			end
		end
		load()
	end

	draw()
	return function()
		alive = false
		root:Destroy()
	end
end

return BoardsScreen
