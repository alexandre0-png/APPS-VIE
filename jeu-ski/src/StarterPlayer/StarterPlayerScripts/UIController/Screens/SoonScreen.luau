-- Screens/SoonScreen : état « bientôt » d'un écran dont le service n'existe pas encore. Aucun bouton d'action.
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local SoonScreen = {}
local p = Theme.p
local FROST_TINT = Color3.fromRGB(190, 225, 255)

-- screenId : identifiant du menu (pour le titre). Retourne une fonction de nettoyage.
function SoonScreen.render(container: Instance, ctx, screenId: string)
	local box = W.frame(container, { Size = UDim2.fromScale(1, 1), Name = "Soon" })
	W.padding(box, ctx.size(16))
	local list = W.list(box, true, ctx.size(10), Enum.HorizontalAlignment.Center)
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	W.icon(box, "icon_snowflake", { size = ctx.px(96), color = FROST_TINT, order = 1, name = "Flake" })
	W.label(ctx, box, {
		text = ctx.t("ui.nav." .. screenId .. ".btn"),
		size = 34,
		title = true,
		height = 46,
		alignX = Enum.TextXAlignment.Center,
		order = 2,
	})
	local tag, tagBody = W.card(ctx, box, {
		variant = "dark",
		sizeUDim = UDim2.new(0, ctx.size(150), 0, ctx.size(40)),
		order = 3,
		name = "SoonTag",
	})
	tag.Name = "SoonTag"
	W.label(ctx, tagBody, {
		text = ctx.t("ui.soon.tag"),
		size = 20,
		title = true,
		color = p.gold,
		alignX = Enum.TextXAlignment.Center,
		sizeUDim = UDim2.fromScale(1, 1),
	})
	W.label(ctx, box, {
		text = ctx.t("ui.soon.title"),
		size = 24,
		bold = true,
		height = 34,
		alignX = Enum.TextXAlignment.Center,
		order = 4,
	})
	W.label(ctx, box, {
		text = ctx.t("ui.soon.body"),
		size = 18,
		height = 90,
		alignX = Enum.TextXAlignment.Center,
		alignY = Enum.TextYAlignment.Top,
		order = 5,
	})
	return function()
		box:Destroy()
	end
end

return SoonScreen
