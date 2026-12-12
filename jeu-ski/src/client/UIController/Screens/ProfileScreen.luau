-- Screens/ProfileScreen : profil du joueur (nom, discipline, soldes en lecture seule). Aucune action économique ici.
local Players = game:GetService("Players")
local Theme = require(script.Parent.Parent.Theme)
local State = require(script.Parent.Parent.State)
local W = require(script.Parent.Parent.Widgets)

local ProfileScreen = {}

function ProfileScreen.render(container: Instance, ctx)
	local box = W.frame(container, { Size = UDim2.fromScale(1, 1), Name = "Profile" })
	W.padding(box, ctx.size(16))
	W.list(box, true, ctx.size(8))
	W.label(ctx, box, { text = Players.LocalPlayer.DisplayName, size = 34, bold = true, height = 44, order = 1 })
	local rows = {}
	local function row(order: number, labelKey: string): TextLabel
		local line = W.frame(
			box,
			{ Size = UDim2.new(1, 0, 0, ctx.size(44)), BackgroundColor3 = Theme.c.Panel, LayoutOrder = order }
		)
		W.corner(line, 8)
		W.padding(line, 6)
		W.label(
			ctx,
			line,
			{ text = ctx.t(labelKey), size = 20, color = Theme.c.TextDim, sizeUDim = UDim2.new(0.55, 0, 1, 0) }
		)
		return W.label(ctx, line, {
			text = "",
			size = 22,
			bold = true,
			alignX = Enum.TextXAlignment.Right,
			sizeUDim = UDim2.new(0.45, 0, 1, 0),
			position = UDim2.new(0.55, 0, 0, 0),
		})
	end
	rows.discipline = row(2, "ui.profile.discipline.label")
	rows.coins = row(3, "ui.profile.coins.label")
	rows.tokens = row(4, "ui.profile.tokens.label")
	rows.xp = row(5, "ui.profile.xp.label")
	local loading = W.label(
		ctx,
		box,
		{ text = ctx.t("ui.profile.loading.body"), size = 18, color = Theme.c.TextDim, height = 30, order = 6 }
	)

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
