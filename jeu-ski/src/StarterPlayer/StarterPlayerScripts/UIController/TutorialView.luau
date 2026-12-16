-- UIController/TutorialView : carte de tutoriel progressive (12 étapes), courte, interactive, passable à tout moment.
-- Proposition à l'arrivée (Commencer / Passer), puis une carte par étape avec progression, indice de commande selon la
-- plateforme, « Suivant » (étapes sans action, informatives, ou délai de secours) et « Passer le tutoriel » toujours visible.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local UI = require(ReplicatedStorage.Config.UI)
local State = require(script.Parent.State)
local Theme = require(script.Parent.Theme)
local W = require(script.Parent.Widgets)

local TutorialView = {}
local c = Theme.c

-- tutorial : modèle (Shared/UI/Tutorial) ; env : { chooseDiscipline(d) }
function TutorialView.build(ctx, tutorial, env)
	local gui = W.create("ScreenGui", {
		Name = "SkiTutorial",
		ResetOnSpawn = false,
		DisplayOrder = 10,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
	}, Players.LocalPlayer:WaitForChild("PlayerGui"))

	local touch = ctx.profile.platform == "touch"
	local cardW = ctx.px(520)
	local card = W.frame(gui, {
		Name = "Card",
		AnchorPoint = if touch then Vector2.new(0.5, 0) else Vector2.new(0.5, 1),
		Position = if touch then UDim2.new(0.5, 0, 0, ctx.px(70)) else UDim2.new(0.5, 0, 1, -ctx.px(90)),
		Size = UDim2.new(0, cardW, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = c.Panel,
		BackgroundTransparency = 0.05,
		Visible = false,
	})
	W.corner(card, 12)
	W.stroke(card, c.Accent, 2)
	W.padding(card, ctx.size(10))
	W.list(card, true, ctx.size(4))

	local progress = W.label(ctx, card, { text = "", size = 16, color = c.TextDim, height = 22, order = 1, name = "Progress" })
	local title = W.label(ctx, card, { text = "", size = 26, bold = true, height = 34, order = 2, name = "Title" })
	local body = W.label(ctx, card, { text = "", size = 18, height = 60, order = 3, alignY = Enum.TextYAlignment.Top, name = "Body" })
	local hint = W.label(ctx, card, { text = "", size = 16, color = c.Focus, height = 24, order = 4, name = "Hint" })
	local buttons = W.frame(card, { Size = UDim2.new(1, 0, 0, ctx.size(48)), LayoutOrder = 5, Name = "Buttons" })
	W.list(buttons, false, ctx.size(8))

	local function clearButtons()
		for _, child in buttons:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local function hintText(step): string
		local controls = UI.Controls[step.hint]
		local raw = controls and controls[State.platform] or ""
		return ctx.t("ui.tuto.input.hint", { input = ctx.text:resolve(raw, ctx.lang()) })
	end

	local built = nil -- signature de ce qui est affiché (évite de reconstruire les boutons chaque tick)

	local function refresh()
		if not tutorial:isVisible() then
			card.Visible = false
			built = nil
			return
		end
		card.Visible = true
		if tutorial.status == "offer" then
			local sig = "offer"
			progress.Text = ""
			title.Text = ctx.t("ui.tuto.offer.title")
			body.Text = ctx.t("ui.tuto.offer.body")
			hint.Text = ""
			if built ~= sig then
				built = sig
				clearButtons()
				W.button(ctx, buttons, {
					text = ctx.t("ui.tuto.start.btn"),
					kind = "primary",
					sizeUDim = UDim2.new(0.5, -4, 1, 0),
					order = 1,
					name = "Start",
					onClick = function()
						tutorial:start()
					end,
				})
				W.button(ctx, buttons, {
					text = ctx.t("ui.tuto.skip_all.btn"),
					sizeUDim = UDim2.new(0.5, -4, 1, 0),
					order = 2,
					name = "SkipAll",
					onClick = function()
						tutorial:skip()
					end,
				})
			end
			return
		end

		local v = tutorial:view()
		local step = tutorial:step()
		progress.Text = ctx.t("ui.tuto.progress.label", { n = v.index, total = v.total }) .. (if v.info then "  ·  " .. ctx.t("ui.soon.tag") else "")
		title.Text = ctx.t(v.titleKey)
		body.Text = ctx.t(v.bodyKey)
		hint.Visible = v.hint ~= nil and not v.info
		hint.Text = if v.hint then hintText(step) else ""
		local sig = string.format("%s|%s|%s", v.id, tostring(v.canContinue), ctx.lang())
		if built ~= sig then
			built = sig
			clearButtons()
			local count = 1 -- « Passer » toujours présent
			if v.id == "discipline" then
				count += 2
			end
			if v.canContinue then
				count += 1
			end
			local width = UDim2.new(1 / count, -4, 1, 0)
			local order = 0
			if v.id == "discipline" then
				for _, d in { "ski", "snowboard" } do
					order += 1
					W.button(ctx, buttons, {
						text = ctx.t("ui.discipline." .. d .. ".btn"),
						kind = "primary",
						sizeUDim = width,
						order = order,
						name = "Discipline_" .. d,
						onClick = function()
							env.chooseDiscipline(d)
						end,
					})
				end
			end
			if v.canContinue then
				order += 1
				W.button(ctx, buttons, {
					text = ctx.t("ui.common.next.btn"),
					kind = "primary",
					sizeUDim = width,
					order = order,
					name = "Next",
					onClick = function()
						tutorial:advance()
					end,
				})
			end
			order += 1
			W.button(ctx, buttons, {
				text = ctx.t("ui.tuto.skip_all.btn"),
				sizeUDim = width,
				order = order,
				name = "SkipAll",
				onClick = function()
					tutorial:skip()
				end,
			})
		end
	end

	local view = { gui = gui }
	view.refresh = refresh
	function view.destroy()
		gui:Destroy()
	end
	refresh()
	return view
end

return TutorialView
