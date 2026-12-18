-- Screens/BoardsScreen : classements globaux courses (par piste et mode) et batailles (par mode), jour / semaine / global.
-- Lecture seule : RequestRaceBoard / RequestBattleBoard (6 appels par 30 s côté serveur) ; cache client de 30 s par requête.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BoardModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("BoardModel"))
local Hud = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("Hud"))
local TracksConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Tracks"))
local UI = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UI"))
local SkinModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("SkinModel"))
local Net = require(script.Parent.Parent.Net)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local BoardsScreen = {}
local p = Theme.p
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
	local chips = {} -- [id] = { btn, selected } : puces de la barre de choix (mises à jour sur place, le focus manette reste)
	local stateRoot: Instance? = nil

	local load
	local rebuildPick

	local _, kindTabs = W.tabs(ctx, root, {
		items = {
			{ id = "race", text = ctx.t("ui.boards.race.btn") },
			{ id = "battle", text = ctx.t("ui.boards.battle.btn") },
		},
		current = kind,
		order = 1,
		name = "Kind",
		onSelect = function(id)
			if kind ~= id then
				kind = id
				rebuildPick()
				load(false)
			end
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
			if period ~= id then
				period = id
				load(false)
			end
		end,
	})
	local pickBar = W.scroll(root, { sizeUDim = UDim2.new(1, 0, 0, ctx.size(46)), name = "Pick" })
	pickBar.LayoutOrder = 3
	pickBar.ScrollingDirection = Enum.ScrollingDirection.X
	pickBar.AutomaticCanvasSize = Enum.AutomaticSize.X
	pickBar.CanvasSize = UDim2.new()
	W.list(pickBar, false, ctx.px(6))
	local footerH = ctx.size(52)
	local listArea = W.frame(root, { Size = UDim2.new(1, 0, 1, -(ctx.size(46) * 3 + ctx.size(6) * 3 + 2)), LayoutOrder = 4, Name = "ListArea" })
	local list = W.scroll(listArea, { name = "Rows" })
	W.list(list, true, ctx.px(4))
	-- Pied fixe : ligne du joueur local quand il est classé hors de la zone visible, sinon « pas encore classé ».
	local footer = W.frame(listArea, { Size = UDim2.new(1, 0, 0, footerH), Position = UDim2.new(0, 0, 1, 0), AnchorPoint = Vector2.new(0, 1), Name = "Footer", Visible = false })

	local function clear(parent: Instance)
		for _, child in parent:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local function clearState()
		if stateRoot then
			stateRoot:Destroy()
			stateRoot = nil
		end
	end

	local function setSelected(entry, selected: boolean)
		entry.selected = selected
		entry.btn:SetAttribute("Kind", if selected then "toggleOn" else "flat")
		W.setVariant(entry.btn, SkinModel.variantOf(if selected then "toggleOn" else "flat"))
	end

	local function chip(text: string, selected: boolean, width: number, order: number, id: string, onClick)
		local btn = W.button(ctx, pickBar, {
			text = text,
			kind = if selected then "toggleOn" else "flat",
			sizeUDim = UDim2.new(0, width, 1, 0),
			order = order,
			name = id,
			onClick = onClick,
		})
		chips[id] = { btn = btn, selected = selected }
	end

	-- Écran d'état (chargement / vide / erreur avec Réessayer) à la place de la liste.
	local function showState(stateKind: string, text: string)
		clearState()
		list.Visible = false
		footer.Visible = false
		stateRoot = W.stateView(ctx, listArea, {
			kind = stateKind,
			text = text,
			retryText = ctx.t("ui.common.retry.btn"),
			onRetry = function()
				load(true)
			end,
			name = "BoardState",
		})
		if stateKind == "error" then
			ctx.sound("ui_erreur")
		end
	end

	local function nameOf(row, label: TextLabel, suffix: string)
		-- noms longs : réduits puis tronqués avec « … »
		label.TextWrapped = false
		label.TextTruncate = Enum.TextTruncate.AtEnd
		if not row.userId then
			label.Text = row.key .. suffix
			return
		end
		if names[row.userId] then
			label.Text = names[row.userId] .. suffix
			return
		end
		label.Text = "…" .. suffix
		if resolving[row.userId] then
			table.insert(resolving[row.userId], { label = label, suffix = suffix })
			return
		end
		resolving[row.userId] = { { label = label, suffix = suffix } }
		task.spawn(function()
			local ok, name = pcall(function()
				return Players:GetNameFromUserIdAsync(row.userId)
			end)
			names[row.userId] = if ok and type(name) == "string" then name else tostring(row.userId)
			for _, entry in resolving[row.userId] do
				if entry.label.Parent then
					entry.label.Text = names[row.userId] .. entry.suffix
				end
			end
			resolving[row.userId] = nil
		end)
	end

	-- Une ligne de classement (liste ou pied fixe).
	local function buildRow(parent: Instance, row, mine: boolean, order: number, name: string)
		local _, body = W.card(ctx, parent, {
			variant = if mine then "dark" else "frost",
			sizeUDim = UDim2.new(1, 0, 0, ctx.size(52)),
			order = order,
			name = name,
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
			sizeUDim = UDim2.new(0.62, -rankW, 1, 0),
			position = UDim2.new(0, rankW, 0, 0),
			name = "Name",
		})
		-- « Toi » en texte (l'information ne passe pas que par la couleur dorée)
		nameOf(row, nameLabel, if mine then "  (" .. ctx.t("ui.boards.you.tag") .. ")" else "")
		local valueText = if kind == "race" then Hud.formatTime(UI.Hud, BoardModel.raceSeconds(row.value)) else ctx.t("ui.boards.wins.label", { n = ctx.number(math.floor(row.value)) })
		W.label(ctx, body, {
			text = valueText,
			size = 19,
			number = true,
			dark = not mine,
			color = textColor,
			alignX = Enum.TextXAlignment.Right,
			sizeUDim = UDim2.new(0.38, 0, 1, 0),
			position = UDim2.new(0.62, 0, 0, 0),
			name = "Value",
		})
	end

	local function show(rows)
		clearState()
		clear(list)
		clear(footer)
		list.Visible = true
		if #rows == 0 then
			list.Visible = false
			showState("empty", ctx.t("ui.boards.empty.body"))
			return
		end
		local me = Players.LocalPlayer.UserId
		local mineRow = nil
		for i, row in rows do
			local mine = row.userId == me
			if mine then
				mineRow = row
			end
			buildRow(list, row, mine, i, "Row_" .. row.rank)
		end
		-- ligne du joueur toujours visible : copie fixe en bas quand il est loin du sommet, sinon message « pas encore classé »
		if mineRow and mineRow.rank > 5 then
			buildRow(footer, mineRow, true, 1, "MyRow")
			footer.Visible = true
		elseif not mineRow then
			W.label(ctx, footer, { text = ctx.t("ui.boards.unranked.label"), style = "body", alignX = Enum.TextXAlignment.Center, sizeUDim = UDim2.fromScale(1, 1), name = "Unranked" })
			footer.Visible = true
		else
			footer.Visible = false
		end
		local reserve = if footer.Visible then footerH + ctx.px(4) else 0
		list.Size = UDim2.new(1, 0, 1, -reserve)
	end

	-- force : ignore le cache (bouton Réessayer).
	load = function(force: boolean)
		requestId += 1
		local mine = requestId
		local a, b
		if kind == "race" then
			local track = tracks[trackIndex]
			if not track then
				showState("empty", ctx.t("ui.boards.empty.body"))
				return
			end
			a, b = track.id, raceMode
		else
			a, b = battleMode, ""
		end
		local key = BoardModel.cacheKey(kind, a, b, period)
		local entry = cache[key]
		if not force and BoardModel.isFresh(entry, os.clock(), CACHE_SECONDS) then
			show(entry.rows)
			return
		end
		showState("loading", ctx.t("ui.boards.loading.body"))
		task.spawn(function()
			-- Anti-rebond : la limite serveur est de 6 appels / 30 s ; on n'interroge qu'une fois les clics calmés.
			task.wait(if force then 0.1 else 0.5)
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
				showState("error", ctx.t("ui.boards.error.body"))
				return
			end
			local rows = BoardModel.normalize(result)
			cache[key] = { at = os.clock(), rows = rows }
			show(rows)
		end)
	end

	-- Barre de choix (piste + mode, ou mode de bataille) : reconstruite seulement quand l'onglet Courses/Batailles change.
	rebuildPick = function()
		clear(pickBar)
		chips = {}
		local function pickOne(group: { string }, id: string)
			for _, name in group do
				if chips[name] then
					setSelected(chips[name], name == id)
				end
			end
		end
		if kind == "race" then
			local trackIds, modeIds = {}, {}
			for _, track in tracks do
				table.insert(trackIds, "Track_" .. track.id)
			end
			for _, m in BoardModel.RaceModes do
				table.insert(modeIds, "Mode_" .. m)
			end
			for i, track in tracks do
				chip(ctx.t(track.nameKey), trackIndex == i, ctx.size(190), i, "Track_" .. track.id, function()
					trackIndex = i
					pickOne(trackIds, "Track_" .. track.id)
					load(false)
				end)
			end
			for i, m in BoardModel.RaceModes do
				chip(ctx.t("ui.race.mode_" .. m .. ".btn"), raceMode == m, ctx.size(170), 100 + i, "Mode_" .. m, function()
					raceMode = m
					pickOne(modeIds, "Mode_" .. m)
					load(false)
				end)
			end
		else
			local modeIds = {}
			for _, m in BoardModel.BattleModes do
				table.insert(modeIds, "Mode_" .. m)
			end
			for i, m in BoardModel.BattleModes do
				chip(ctx.t("ui.battle.mode_" .. m .. ".btn"), battleMode == m, ctx.size(190), i, "Mode_" .. m, function()
					battleMode = m
					pickOne(modeIds, "Mode_" .. m)
					load(false)
				end)
			end
		end
	end

	kindTabs.set(kind)
	periodTabs.set(period)
	rebuildPick()
	load(false)
	return function()
		alive = false
		clearState()
		root:Destroy()
	end
end

return BoardsScreen
