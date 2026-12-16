-- Screens/SeasonScreen : Season Pass (pistes gratuite et premium visibles avant tout achat). Aucun achat de palier ni bouton
-- d'achat Robux : seule la récupération (SeasonClaim(track, tier)) existe, validée par le serveur.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SeasonModel = require(ReplicatedStorage.Shared.UI.SeasonModel)
local ShopModel = require(ReplicatedStorage.Shared.UI.ShopModel)
local Items = require(ReplicatedStorage.Config.Items)
local Locale = require(ReplicatedStorage.Config.Locale)
local Net = require(script.Parent.Parent.Net)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local SeasonScreen = {}
local c = Theme.c

function SeasonScreen.render(container: Instance, ctx, env)
	local scroll = W.scroll(container, { name = "SeasonScroll" })
	W.padding(scroll, ctx.size(10))
	W.list(scroll, true, ctx.size(6))
	local alive = true
	local season = nil
	local failed = false
	local busy = false

	local draw

	local function rewardText(r): string
		if not r then
			return "–"
		end
		if r.coins then
			return string.format("%s %d", ctx.t("ui.profile.coins.label"), r.coins)
		end
		local item = Items.byId(r.item)
		return if item then ShopModel.displayName(item, ctx.t) else r.item
	end

	local function claim(track: string, tier: number)
		if busy then
			return
		end
		busy = true
		task.spawn(function()
			local ok, result = Net.invoke("SeasonClaim", track, tier)
			busy = false
			local success = ok and type(result) == "table" and result.ok == true
			local message
			if success then
				message = ctx.t("season.claimed")
			else
				local err = if ok and type(result) == "table" then result.err else nil
				message = ctx.t(ShopModel.errorKey(err, function(key)
					return Locale.Strings[key] ~= nil
				end))
			end
			if env and env.toast then
				env.toast(message)
			end
		end)
	end

	draw = function()
		if not alive then
			return
		end
		for _, child in scroll:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		if failed then
			W.label(ctx, scroll, { text = ctx.t("ui.season.error.body"), size = 18, color = c.Danger, height = 60 })
			return
		end
		if not season then
			return -- chargement en cours
		end
		W.label(ctx, scroll, { text = ctx.t(season.nameKey), size = 28, bold = true, height = 38, order = 1 })
		W.label(ctx, scroll, {
			text = ctx.t("ui.season.tier.label", { n = season.tier, total = season.tiers }),
			size = 20,
			color = c.TextDim,
			height = 28,
			order = 2,
		})
		local bar = W.frame(scroll, { Size = UDim2.new(1, 0, 0, 12), BackgroundColor3 = c.PanelAlt, LayoutOrder = 3, Name = "Bar" })
		W.corner(bar, 6)
		local fill = W.frame(bar, { Size = UDim2.fromScale(season.fraction, 1), BackgroundColor3 = c.Accent, Name = "Fill" })
		W.corner(fill, 6)
		if season.pointsToNext > 0 then
			W.label(ctx, scroll, { text = ctx.t("ui.season.next.label", { n = math.ceil(season.pointsToNext) }), size = 16, color = c.TextDim, height = 24, order = 4 })
		end
		for i, row in season.rows do
			local line = W.frame(scroll, { Size = UDim2.new(1, 0, 0, ctx.size(84)), BackgroundColor3 = c.Panel, LayoutOrder = 10 + i, Name = "Tier_" .. row.tier })
			W.corner(line, 8)
			W.padding(line, 6)
			W.label(ctx, line, { text = tostring(row.tier), size = 24, bold = true, color = if row.reached then c.Accent else c.TextDim, sizeUDim = UDim2.new(0, ctx.px(40), 1, 0), name = "Tier" })
			for t, track in { "free", "premium" } do
				local reward = if track == "free" then row.free else row.premium
				local claimed = if track == "free" then row.freeClaimed else row.premiumClaimed
				local cell = W.frame(line, {
					Size = UDim2.new(0.5, -ctx.px(24), 1, 0),
					Position = UDim2.new(if t == 1 then 0 else 0.5, ctx.px(40) + (if t == 1 then 0 else -ctx.px(16)), 0, 0),
					Name = "Track_" .. track,
				})
				W.label(ctx, cell, {
					text = ctx.t("ui.season." .. track .. ".label") .. " · " .. rewardText(reward),
					size = 15,
					color = c.TextDim,
					sizeUDim = UDim2.new(1, 0, 0, ctx.px(34)),
					alignY = Enum.TextYAlignment.Top,
					name = "Reward",
				})
				if reward then
					local can = SeasonModel.canClaim(season, row, track)
					local text
					if claimed then
						text = ctx.t("ui.season.claimed.tag")
					elseif can then
						text = ctx.t("ui.season.claim.btn")
					else
						text = ctx.t("ui.season.locked.tag")
					end
					W.button(ctx, cell, {
						text = text,
						kind = if can then "primary" else "flat",
						disabled = not can,
						sizeUDim = UDim2.new(1, 0, 0, ctx.size(40)),
						position = UDim2.new(0, 0, 1, -ctx.size(40)),
						name = "Claim_" .. track,
						onClick = function()
							claim(track, row.tier)
						end,
					})
				end
			end
		end
	end

	local function apply(preview: any)
		season = SeasonModel.normalize(preview)
		failed = season == nil
		draw()
	end

	local unlisten = Net.listen("SeasonChanged", apply)
	task.spawn(function()
		local ok, preview = Net.invoke("SeasonPreview")
		if ok then
			apply(preview)
		else
			failed = true
			draw()
		end
	end)
	draw()

	return function()
		alive = false
		unlisten()
		scroll:Destroy()
	end
end

return SeasonScreen
