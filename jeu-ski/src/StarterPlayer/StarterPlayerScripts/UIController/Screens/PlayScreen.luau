-- Screens/PlayScreen : choix d'une piste et d'un mode de course (RaceJoin(trackId, mode) uniquement ; le serveur valide
-- piste, mode, délai et file). Les refus du serveur reviennent par Notify (race.error.*, toasts).
-- États : liste vide (piste absente), erreur de lecture de la configuration (Réessayer), envoi en cours (boutons gelés,
-- anti double clic), échec d'envoi local (son d'erreur + toast si env.toast, sinon message en tête d'écran).
-- Pistes triées par niveau requis (Shared/UI/AccessModel) : accessibles d'abord, verrouillées grisées avec « Niveau N requis ».
-- Le menu reste ouvert jusqu'à l'acceptation du serveur (UIController ferme à la réception de l'état de course, de file ou de concours).
-- env : { join(trackId, mode), joinBattle?(mode), joinFreestyle?(), toast?(texte), level?() -> niveau du joueur }
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AccessModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("AccessModel"))
local BoardModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("BoardModel"))
local RaceModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("RaceModel"))
local UI = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UI"))
local Competitions = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Competitions"))
local Progression = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Progression"))
local TracksConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Tracks"))
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local PlayScreen = {}

-- Délai (s) avant de rendre la main aux boutons si l'écran est encore là après un envoi (le serveur a refusé, le menu reste ouvert).
local UNLOCK_AFTER = 2.5

function PlayScreen.render(container: Instance, ctx, env)
	local scroll = W.scroll(container, { name = "PlayScroll" })
	W.padding(scroll, ctx.px(10))
	W.list(scroll, true, ctx.px(6))

	local alive = true
	local sending = false
	local joinButtons: { TextButton } = {}
	local status: TextLabel? = nil

	-- Modes à plusieurs : sans assez de joueurs sur le serveur, l'attente ne peut pas aboutir (90 s perdues, toute course refusée pendant ce
	-- temps). Le bouton se grise et dit combien il en manque ; il se rouvre dès que quelqu'un arrive.
	local crowds: { { btn: TextButton, label: TextLabel, min: number } } = {}
	local function short(btn: TextButton): boolean
		for _, c in crowds do
			if c.btn == btn then
				return #Players:GetPlayers() < c.min
			end
		end
		return false
	end

	local function lock(on: boolean)
		for _, btn in joinButtons do
			if btn.Parent then
				local off = on or short(btn)
				btn.Active = not off
				W.setDim(btn, off)
			end
		end
	end
	local function refreshCrowds()
		local count = #Players:GetPlayers()
		for _, c in crowds do
			if c.label.Parent then
				c.label.Text = if count < c.min then ctx.t("ui.play.present.label", { n = c.min, count = count }) else ctx.t("ui.play.min_players.label", { n = c.min })
			end
		end
		lock(sending)
	end

	local function report(text: string)
		if env.toast then
			env.toast(text)
		elseif status then
			status.Text = text
			status.Visible = true
		end
	end

	-- Envoi unique : les boutons sont gelés pendant l'envoi (le serveur reste l'autorité sur piste, mode, file et délai).
	local function send(action: () -> ())
		if sending or not alive then
			return
		end
		sending = true
		lock(true)
		local ok = pcall(action)
		if not ok then
			ctx.sound("ui_erreur")
			report(ctx.t("ui.play.join_failed.body"))
		end
		task.delay(if ok then UNLOCK_AFTER else 0.4, function()
			if alive then
				sending = false
				lock(false)
			end
		end)
	end

	local function track(btn: TextButton): TextButton
		table.insert(joinButtons, btn)
		return btn
	end

	-- « Niveau N requis » : cadenas + texte (jamais la couleur seule).
	local function lockedRow(parent: Instance, minLevel: number, size: UDim2, position: UDim2?, order: number?)
		local row = W.frame(parent, { Name = "Locked", Size = size, Position = position or UDim2.new(), LayoutOrder = order or 0 })
		local side = ctx.px(24)
		W.icon(row, "icon_lock", { size = side, position = UDim2.new(0, 0, 0.5, 0), anchor = Vector2.new(0, 0.5), name = "Lock" })
		W.label(ctx, row, {
			text = ctx.t("ui.level_required.label", { n = minLevel }),
			size = 18,
			bold = true,
			dark = order == nil, -- fond clair de la carte ; sur le panneau sombre, texte clair
			sizeUDim = UDim2.new(1, -(side + ctx.px(8)), 1, 0),
			position = UDim2.fromOffset(side + ctx.px(8), 0),
			name = "LevelRequired",
		})
	end
	local level = if env.level then env.level() else math.huge

	local fill
	local function fillTracks()
		local ok, tracks = pcall(TracksConfig.list, workspace:GetAttribute("DevTracks") == true)
		if not ok or type(tracks) ~= "table" then
			W.stateView(ctx, scroll, {
				kind = "error",
				text = ctx.t("ui.play.error.body"),
				retryText = ctx.t("ui.common.retry.btn"),
				sizeUDim = UDim2.new(1, 0, 0, ctx.px(190)),
				order = 10,
				name = "TracksError",
				onRetry = function()
					fill()
					refreshCrowds()
				end,
			})
			ctx.sound("ui_erreur")
			return
		end
		if #tracks == 0 then
			W.stateView(ctx, scroll, {
				kind = "empty",
				text = ctx.t("ui.race.empty.body"),
				sizeUDim = UDim2.new(1, 0, 0, ctx.px(150)),
				order = 10,
				name = "TracksEmpty",
			})
			return
		end
		for i, entry in AccessModel.sortTracks(Progression, tracks, level) do
			local trackDef = entry.track
			local cardRoot, row = W.card(ctx, scroll, { sizeUDim = UDim2.new(1, 0, 0, ctx.size(138)), order = 10 + i, name = "Track_" .. trackDef.id })
			W.label(ctx, row, {
				text = ctx.t(trackDef.nameKey),
				size = 20,
				title = true,
				dark = true,
				sizeUDim = UDim2.new(1, 0, 0, ctx.px(28)),
				name = "Name",
			})
			-- Difficulté : pastille colorée + glyphe + nom (jamais la couleur seule).
			local info = UI.Difficulty[trackDef.difficulty]
			local dotSide = ctx.px(16)
			local dot = W.frame(row, {
				Size = UDim2.fromOffset(dotSide, dotSide),
				BackgroundColor3 = Theme.difficultyColor(trackDef.difficulty),
				Position = UDim2.fromOffset(0, ctx.px(31) + math.floor((ctx.px(22) - dotSide) / 2)),
				Name = "Difficulty",
			})
			W.corner(dot, dotSide)
			W.stroke(dot, Theme.p.navy, 2)
			W.label(ctx, row, {
				text = (if info then info.glyph .. "  " else "") .. ctx.t("ui.diff." .. trackDef.difficulty .. ".label"),
				size = 16,
				dark = true,
				bold = true,
				sizeUDim = UDim2.new(1, -(dotSide + ctx.px(8)), 0, ctx.px(22)),
				position = UDim2.fromOffset(dotSide + ctx.px(8), ctx.px(31)),
				name = "DifficultyLabel",
			})
			if entry.locked then
				cardRoot:SetAttribute("LockedLevel", entry.minLevel)
				for _, d in cardRoot:GetDescendants() do
					if d:IsA("ImageLabel") then
						d.ImageColor3 = Color3.fromRGB(150, 158, 170) -- carte grisée
					end
				end
				lockedRow(row, entry.minLevel, UDim2.new(1, 0, 0, ctx.size(48)), UDim2.new(0, 0, 1, -ctx.size(48)))
				continue
			end
			local modes = W.frame(row, {
				Size = UDim2.new(1, 0, 0, ctx.size(48)),
				Position = UDim2.new(0, 0, 1, -ctx.size(48)),
				Name = "Modes",
			})
			W.list(modes, false, ctx.px(6))
			local available = RaceModel.modesFor(trackDef)
			if #available == 0 then
				W.label(ctx, modes, { text = ctx.t("ui.race.empty.body"), size = 16, dark = true, sizeUDim = UDim2.fromScale(1, 1), name = "NoMode" })
			end
			for j, mode in available do
				track(W.button(ctx, modes, {
					text = ctx.t("ui.race.mode_" .. mode .. ".btn"),
					kind = "primary",
					sizeUDim = UDim2.new(1 / #available, -5, 1, 0),
					order = j,
					name = "Join_" .. mode,
					onClick = function()
						send(function()
							env.join(trackDef.id, mode)
						end)
					end,
				}))
			end
		end
	end

	fill = function()
		for _, child in scroll:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		joinButtons = {}
		crowds = {}
		sending = false
		local avail = (if container:IsA("GuiObject") and container.AbsoluteSize.X > 0 then container.AbsoluteSize.X else ctx.px(640)) - ctx.px(24)
		W.banner(ctx, scroll, "home_bg", { height = ctx.px(120), order = -1 })
		local logo = W.logo(ctx, scroll, { available = avail, maxWidth = ctx.px(420), order = 0 })
		logo.AnchorPoint = Vector2.new(0.5, 0)
		logo.Position = UDim2.new(0.5, 0, 0, 0)
		-- Message d'échec local (affiché seulement si aucun toast n'est branché).
		status = W.label(ctx, scroll, { text = "", size = 16, bold = true, height = 24, order = 1, name = "Status", visible = false, color = Theme.p.gold })
		W.label(ctx, scroll, { text = ctx.t("ui.play.races.title"), style = "heading", size = 26, height = 36, order = 2 })
		W.label(ctx, scroll, { text = ctx.t("ui.race.hint"), size = 16, height = 24, order = 3 })
		fillTracks()
		-- Bataille de neige : file d'attente par mode (BattleJoin(mode) seul ; le serveur valide, forme les groupes et choisit l'arène).
		if env.joinBattle then
			W.label(ctx, scroll, { text = ctx.t("ui.play.battle.title"), size = 24, title = true, height = 34, order = 500 })
			local captionH = math.max(20, ctx.px(24))
			local row = W.frame(scroll, { Size = UDim2.new(1, 0, 0, ctx.size(56) + captionH), LayoutOrder = 501, Name = "BattleModes" })
			W.create("UIGridLayout", {
				CellSize = UDim2.new(0.5, -4, 0, ctx.size(52) + captionH),
				CellPadding = UDim2.fromOffset(6, 6),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}, row)
			row.AutomaticSize = Enum.AutomaticSize.Y
			for i, mode in BoardModel.BattleModes do
				local cell = W.frame(row, { Name = "Mode_" .. mode, LayoutOrder = i })
				local rules = Competitions.Battle.ModeRules[mode]
				local caption = W.label(ctx, cell, {
					text = "",
					size = 16,
					alignX = Enum.TextXAlignment.Center,
					sizeUDim = UDim2.new(1, 0, 0, captionH),
					position = UDim2.new(0, 0, 1, -captionH),
					name = "MinPlayers",
				})
				local btn
				btn = track(W.button(ctx, cell, {
					text = ctx.t("ui.battle.mode_" .. mode .. ".btn"),
					kind = "primary",
					sizeUDim = UDim2.new(1, 0, 1, -captionH),
					name = "Battle_" .. mode,
					onClick = function()
						if short(btn) then
							return
						end
						send(function()
							env.joinBattle(mode)
						end)
					end,
				}))
				table.insert(crowds, { btn = btn, label = caption, min = if rules then rules.minPlayers else 2 })
			end
		end
		-- Concours de freestyle : inscription sans argument (FreestyleJoin) ; zone, manches et score sont décidés par le serveur.
		if env.joinFreestyle then
			W.label(ctx, scroll, { text = ctx.t("ui.play.freestyle.title"), size = 24, title = true, height = 34, order = 600 })
			local park = Progression.Licenses.park
			if park and level < park.minLevel then
				lockedRow(scroll, park.minLevel, UDim2.new(1, 0, 0, ctx.size(48)), nil, 601)
				return
			end
			local caption = W.label(ctx, scroll, {
				text = "",
				size = 16,
				height = 24,
				order = 602,
				alignX = Enum.TextXAlignment.Center,
				name = "FreestyleMinPlayers",
			})
			local btn
			btn = track(W.button(ctx, scroll, {
				text = ctx.t("ui.freestyle.join.btn"),
				kind = "gold",
				sizeUDim = UDim2.new(1, 0, 0, ctx.size(52)),
				order = 601,
				name = "JoinFreestyle",
				onClick = function()
					if not short(btn) then
						send(env.joinFreestyle)
					end
				end,
			}))
			table.insert(crowds, { btn = btn, label = caption, min = Competitions.Freestyle.MinPlayers })
		end
	end

	fill()
	refreshCrowds()
	local arrivals = Players.PlayerAdded:Connect(refreshCrowds)
	local departures = Players.PlayerRemoving:Connect(function()
		task.defer(refreshCrowds) -- le partant compte encore pendant l'événement
	end)
	return function()
		alive = false
		arrivals:Disconnect()
		departures:Disconnect()
		scroll:Destroy()
	end
end

return PlayScreen
