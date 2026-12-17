-- Screens/ProfileScreen : profil du joueur (nom, discipline, soldes en lecture seule). Aucune action économique ici.
local Players = game:GetService("Players")
local Theme = require(script.Parent.Parent.Theme)
local State = require(script.Parent.Parent.State)
local W = require(script.Parent.Parent.Widgets)

local ProfileScreen = {}
local p = Theme.p

function ProfileScreen.render(container: Instance, ctx)
	local box = W.scroll(container, { name = "Profile" })
	W.padding(box, ctx.size(12))
	W.list(box, true, ctx.size(8))
	W.label(ctx, box, {
		text = Players.LocalPlayer.DisplayName,
		size = 34,
		title = true,
		color = p.gold,
		height = 46,
		alignX = Enum.TextXAlignment.Center,
		order = 1,
	})
	local rows = {}
	local function row(order: number, labelKey: string, iconName: string): TextLabel
		local _, body = W.card(ctx, box, { sizeUDim = UDim2.new(1, 0, 0, ctx.size(56)), order = order, name = "Row_" .. order })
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
	local loading = W.label(ctx, box, { text = ctx.t("ui.profile.loading.body"), size = 18, height = 30, order = 6 })

	local function update()
		loading.Visible = not State.profileLoaded
		rows.discipline.Text = ctx.t("ui.hud.discipline_" .. State.discipline .. ".label")
		rows.coins.Text = string.format("%d", State.wallet.coins)
		rows.tokens.Text = string.format("%d", State.wallet.tokens)
		rows.xp.Text = string.format("%d", State.wallet.xp)
	end
	update()
	local conn = State.changed:connect(update)
	return function()
		conn.disconnect()
		box:Destroy()
	end
end

return ProfileScreen
