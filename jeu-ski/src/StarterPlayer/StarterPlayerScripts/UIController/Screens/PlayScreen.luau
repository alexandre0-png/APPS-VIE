-- Screens/PlayScreen : choix d'une piste et d'un mode de course (RaceJoin(trackId, mode) uniquement ; le serveur valide
-- piste, mode, délai et file). Les erreurs reviennent par Notify (race.error.*).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BoardModel = require(ReplicatedStorage.Shared.UI.BoardModel)
local RaceModel = require(ReplicatedStorage.Shared.UI.RaceModel)
local UI = require(ReplicatedStorage.Config.UI)
local TracksConfig = require(ReplicatedStorage.Config.Tracks)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local PlayScreen = {}
local c = Theme.c

function PlayScreen.render(container: Instance, ctx, env)
	local scroll = W.scroll(container, { name = "PlayScroll" })
	W.padding(scroll, ctx.size(10))
	W.list(scroll, true, ctx.size(6))
	W.label(ctx, scroll, { text = ctx.t("ui.play.races.title"), size = 24, bold = true, color = c.Accent, height = 34, order = 1 })
	W.label(ctx, scroll, { text = ctx.t("ui.race.hint"), size = 16, color = c.TextDim, height = 24, order = 2 })
	local tracks = TracksConfig.list(RunService:IsStudio())
	if #tracks == 0 then
		W.label(ctx, scroll, { text = ctx.t("ui.race.empty.body"), size = 18, color = c.TextDim, height = 50, order = 2 })
	end
	for i, track in tracks do
		local row = W.frame(scroll, { Size = UDim2.new(1, 0, 0, ctx.size(96)), BackgroundColor3 = c.Panel, LayoutOrder = 10 + i, Name = "Track_" .. track.id })
		W.corner(row, 8)
		W.padding(row, 6)
		local glyph = (UI.Difficulty[track.difficulty] or { glyph = "" }).glyph
		local title = W.label(ctx, row, {
			text = glyph .. "  " .. ctx.t(track.nameKey),
			size = 20,
			bold = true,
			sizeUDim = UDim2.new(1, 0, 0, ctx.px(28)),
			name = "Name",
		})
		title.TextColor3 = Theme.difficultyColor(track.difficulty)
		local modes = W.frame(row, {
			Size = UDim2.new(1, 0, 0, ctx.size(48)),
			Position = UDim2.new(0, 0, 1, -ctx.size(48)),
			Name = "Modes",
		})
		W.list(modes, false, ctx.size(6))
		local available = RaceModel.modesFor(track)
		for j, mode in available do
			W.button(ctx, modes, {
				text = ctx.t("ui.race.mode_" .. mode .. ".btn"),
				kind = "primary",
				sizeUDim = UDim2.new(1 / #available, -5, 1, 0),
				order = j,
				name = "Join_" .. mode,
				onClick = function()
					env.join(track.id, mode)
				end,
			})
		end
	end
	-- Bataille de neige : file d'attente par mode (BattleJoin(mode) seul ; le serveur valide, forme les groupes et choisit l'arène).
	if env.joinBattle then
		W.label(ctx, scroll, { text = ctx.t("ui.play.battle.title"), size = 24, bold = true, color = c.Accent, height = 34, order = 500 })
		local row = W.frame(scroll, { Size = UDim2.new(1, 0, 0, ctx.size(56)), LayoutOrder = 501, Name = "BattleModes" })
		W.create("UIGridLayout", {
			CellSize = UDim2.new(0.5, -4, 0, ctx.size(52)),
			CellPadding = UDim2.fromOffset(6, 6),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}, row)
		row.AutomaticSize = Enum.AutomaticSize.Y
		for i, mode in BoardModel.BattleModes do
			W.button(ctx, row, {
				text = ctx.t("ui.battle.mode_" .. mode .. ".btn"),
				kind = "primary",
				order = i,
				name = "Battle_" .. mode,
				onClick = function()
					env.joinBattle(mode)
				end,
			})
		end
	end
	-- Concours de freestyle : inscription sans argument (FreestyleJoin) ; zone, manches et score sont décidés par le serveur.
	if env.joinFreestyle then
		W.label(ctx, scroll, { text = ctx.t("ui.play.freestyle.title"), size = 24, bold = true, color = c.Accent, height = 34, order = 600 })
		W.button(ctx, scroll, {
			text = ctx.t("ui.freestyle.join.btn"),
			kind = "primary",
			sizeUDim = UDim2.new(1, 0, 0, ctx.size(52)),
			order = 601,
			name = "JoinFreestyle",
			onClick = env.joinFreestyle,
		})
	end
	return function()
		scroll:Destroy()
	end
end

return PlayScreen
