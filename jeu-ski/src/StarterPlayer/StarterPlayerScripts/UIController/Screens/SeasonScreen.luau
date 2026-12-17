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
	W.padding(scroll, ctx.px(10))
	W.list(scroll, true, ctx.px(6))
	local alive = true
	local season = nil
	local failed = false
	local busy = false
	local shownFraction = 0 -- dernière fraction affichée : la barre se remplit depuis cette valeur

	local draw

	local function rewardText(r): string
		if not r then
			return "–"
		end
		if r.coins then
			return ctx.t("ui.profile.coins.label") .. " " .. ctx.number(r.coins)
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
			W.label(ctx, scroll, { text = ctx.t("ui.season.error.body"), style = "body", color = c.Danger, height = 60, alignX = Enum.TextXAlignment.Center })
			return
		end
		if not season then
			return -- chargement en cours
		end
		W.label(ctx, scroll, { text = ctx.t(season.nameKey), style = "heading", size = 28, height = 40, order = 1, alignX = Enum.TextXAlignment.Center })
		W.label(ctx, scroll, {
			text = W.upper(ctx.t("ui.season.tier.label", { n = season.tier, total = season.tiers })),
			style = "section",
			height = 28,
			order = 2,
			alignX = Enum.TextXAlignment.Center,
		})
		local _, ctl = W.bar(ctx, scroll, { variant = "gold", value = shownFraction, order = 3, name = "SeasonBar" })
		ctl.set(season.fraction, true)
		shownFraction = season.fraction
		if season.pointsToNext > 0 then
			W.label(ctx, scroll, {
				text = ctx.t("ui.season.next.label", { n = ctx.number(math.ceil(season.pointsToNext)) }),
				style = "caption",
				height = 24,
				order = 4,
				alignX = Enum.TextXAlignment.Center,
			})
		end
		for i, row in season.rows do
			local _, line = W.card(ctx, scroll, { sizeUDim = UDim2.new(1, 0, 0, ctx.size(124)), order = 10 + i, name = "Tier_" .. row.tier })
			local tierBox = W.frame(line, { Size = UDim2.new(0, ctx.px(48), 1, 0), Name = "Tier" })
			W.icon(tierBox, "icon_star", {
				size = ctx.px(34),
				color = if row.reached then Color3.new(1, 1, 1) else Color3.fromRGB(150, 165, 185),
				position = UDim2.new(0.5, 0, 0, ctx.px(4)),
				anchor = Vector2.new(0.5, 0),
			})
			W.label(ctx, tierBox, {
				text = tostring(row.tier),
				size = 22,
				number = true,
				dark = true,
				alignX = Enum.TextXAlignment.Center,
				sizeUDim = UDim2.new(1, 0, 0, ctx.px(30)),
				position = UDim2.new(0, 0, 0, ctx.px(42)),
				name = "TierNumber",
			})
			for t, track in { "free", "premium" } do
				local reward = if track == "free" then row.free else row.premium
				local claimed = if track == "free" then row.freeClaimed else row.premiumClaimed
				local cell = W.frame(line, {
					Size = UDim2.new(0.5, -ctx.px(28), 1, 0),
					Position = UDim2.new(if t == 1 then 0 else 0.5, ctx.px(48) + (if t == 1 then 0 else -ctx.px(20)), 0, 0),
					Name = "Track_" .. track,
				})
				W.label(ctx, cell, {
					text = W.upper(ctx.t("ui.season." .. track .. ".label")),
					style = "section",
					size = 14,
					dark = true,
					sizeUDim = UDim2.new(1, 0, 0, ctx.px(18)),
					name = "TrackName",
				})
				W.label(ctx, cell, {
					text = rewardText(reward),
					style = "bodyDark",
					size = 16,
					sizeUDim = UDim2.new(1, 0, 0, ctx.px(26)),
					position = UDim2.new(0, 0, 0, ctx.px(18)),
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
						kind = if can then "gold" else "flat",
						icon = if claimed then "icon_check" elseif can then nil else "icon_lock",
						disabled = not can,
						sizeUDim = UDim2.new(1, 0, 0, ctx.size(48)),
						position = UDim2.new(0, 0, 1, -ctx.size(48)),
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
