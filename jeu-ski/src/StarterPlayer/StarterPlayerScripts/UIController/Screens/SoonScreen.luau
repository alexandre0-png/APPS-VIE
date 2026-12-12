-- Screens/SoonScreen : état « bientôt » d'un écran dont le service n'existe pas encore. Aucun bouton d'action.
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local SoonScreen = {}

-- screenId : identifiant du menu (pour le titre). Retourne une fonction de nettoyage.
function SoonScreen.render(container: Instance, ctx, screenId: string)
	local box = W.frame(container, { Size = UDim2.fromScale(1, 1), Name = "Soon" })
	W.padding(box, ctx.size(16))
	local list = W.list(box, true, ctx.size(10), Enum.HorizontalAlignment.Center)
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	W.label(ctx, box, {
		text = ctx.t("ui.nav." .. screenId .. ".btn"),
		size = 34,
		bold = true,
		height = 44,
		alignX = Enum.TextXAlignment.Center,
		order = 1,
	})
	local tag = W.frame(box, {
		Size = UDim2.new(0, ctx.size(140), 0, ctx.size(36)),
		BackgroundColor3 = Theme.c.PanelAlt,
		LayoutOrder = 2,
		Name = "SoonTag",
	})
	W.corner(tag, 18)
	W.label(ctx, tag, {
		text = ctx.t("ui.soon.tag"),
		size = 20,
		bold = true,
		color = Theme.c.Focus,
		alignX = Enum.TextXAlignment.Center,
		sizeUDim = UDim2.fromScale(1, 1),
	})
	W.label(ctx, box, {
		text = ctx.t("ui.soon.title"),
		size = 24,
		height = 34,
		alignX = Enum.TextXAlignment.Center,
		order = 3,
	})
	W.label(ctx, box, {
		text = ctx.t("ui.soon.body"),
		size = 18,
		color = Theme.c.TextDim,
		height = 90,
		alignX = Enum.TextXAlignment.Center,
		alignY = Enum.TextYAlignment.Top,
		order = 4,
	})
	return function()
		box:Destroy()
	end
end

return SoonScreen
