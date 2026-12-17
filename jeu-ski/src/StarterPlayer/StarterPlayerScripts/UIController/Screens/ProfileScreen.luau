-- Screens/ProfileScreen : profil du joueur (nom, discipline, soldes en lecture seule). Aucune action économique ici.
-- État de chargement tant que le profil n'est pas reçu ; erreur avec Réessayer si l'attente dépasse PROFILE_TIMEOUT.
local Players = game:GetService("Players")
local Theme = require(script.Parent.Parent.Theme)
local State = require(script.Parent.Parent.State)
local W = require(script.Parent.Parent.Widgets)

local ProfileScreen = {}
local p = Theme.p
local PROFILE_TIMEOUT = 12

function ProfileScreen.render(container: Instance, ctx)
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

return ProfileScreen
