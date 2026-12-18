-- Screens/SeasonScreen : Season Pass (pistes gratuite et premium visibles avant tout achat). Aucun achat de palier ni bouton
-- d'achat Robux : seule la récupération (SeasonClaim(track, tier)) existe, validée par le serveur.
-- États : chargement, erreur + Réessayer (relance SeasonPreview), vide (aucune saison). Chaque palier : verrouillé / disponible / récupéré
-- par icône + texte ; section « saisons passées » (SeasonClaimPast, un seul envoi à la fois) seulement si le serveur en liste ; la barre dorée se remplit en animation (sauf « réduire les effets ») ; la sélection manette et le défilement survivent aux redessins.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PastRewardsModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("PastRewardsModel"))
local SeasonModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("SeasonModel"))
local ShopModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("ShopModel"))
local Items = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Items"))
local Locale = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Locale"))
local Net = require(script.Parent.Parent.Net)
local W = require(script.Parent.Parent.Widgets)

local SeasonScreen = {}

local REACHED_COLOR = Color3.fromRGB(200, 125, 0)
local PENDING_COLOR = Color3.fromRGB(95, 110, 130)

function SeasonScreen.render(container: Instance, ctx, env)
	local root = W.frame(container, { Size = UDim2.fromScale(1, 1), Name = "Season" })
	local scroll = W.scroll(root, { name = "SeasonScroll" })
	W.padding(scroll, ctx.px(10))
	W.list(scroll, true, ctx.px(6))
	W.banner(ctx, scroll, "banner_season", { order = 0 })
	local stateHost = W.frame(root, { Size = UDim2.fromScale(1, 1), Name = "StateHost", ZIndex = 5 })
	local alive = true
	local season = nil
	local status = "loading" -- "loading" | "error" | "empty" | "ready"
	local busy = false
	local firstDraw = true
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

	-- Aperçu serveur -> modèle d'écran ; `past` (récompenses d'anciennes saisons) normalisé à part. Un aperçu sans champ
	-- `past` (ancien événement SeasonChanged) conserve la liste connue au lieu de la vider.
	local function build(preview: any)
		local model = SeasonModel.normalize(preview)
		if model then
			if type(preview) == "table" and preview.past ~= nil then
				model.past = PastRewardsModel.normalize(preview.past)
			else
				model.past = if season then season.past else {}
			end
		end
		return model
	end

	local function errorText(err: any, known: (string) -> boolean): string
		return ctx.t(PastRewardsModel.errorKey(err, known))
	end

	local function fetch()
		task.spawn(function()
			local ok, preview = Net.invoke("SeasonPreview")
			if not alive then
				return
			end
			if not ok then
				status = "error"
			elseif preview == nil or preview == false then
				season, status = nil, "empty" -- aucune saison en cours
			else
				season = build(preview)
				status = if season then "ready" else "error"
			end
			draw()
		end)
	end

	local function reload()
		status = "loading"
		draw()
		fetch()
	end

	local function claimPast(key: string)
		if busy then
			return
		end
		busy = true
		draw()
		task.spawn(function()
			local ok, result = Net.invoke("SeasonClaimPast", key)
			busy = false
			local success = ok and type(result) == "table" and result.ok == true
			local message
			if success then
				message = ctx.t("season.claimed")
				if season then
					season.past = PastRewardsModel.without(season.past, key) -- le serveur a validé : la ligne disparaît
				end
			else
				ctx.sound("ui_erreur")
				local err = if ok and type(result) == "table" then result.err else nil
				message = errorText(err, function(k: string)
					return Locale.Strings[k] ~= nil
				end)
			end
			if env and env.toast then
				env.toast(message, not success)
			end
			if alive then
				draw()
				fetch() -- relit l'état serveur (lecture seule) : succès ou clé périmée (bad_key)
			end
		end)
	end

	local function claim(track: string, tier: number)
		if busy then
			return
		end
		busy = true
		draw() -- boutons grisés pendant l'appel (pas de double récupération)
		task.spawn(function()
			local ok, result = Net.invoke("SeasonClaim", track, tier)
			busy = false
			local success = ok and type(result) == "table" and result.ok == true
			local message
			if success then
				message = ctx.t("season.claimed")
			else
				ctx.sound("ui_erreur")
				local err = if ok and type(result) == "table" then result.err else nil
				message = ctx.t(ShopModel.errorKey(err, function(key)
					return Locale.Strings[key] ~= nil
				end))
			end
			if env and env.toast then
				env.toast(message, not success)
			end
			if alive then
				draw()
				if success then
					fetch() -- relit l'état serveur (lecture seule) au cas où SeasonChanged n'arrive pas
				end
			end
		end)
	end

	-- Mémorise sélection manette et position de défilement pour un redessin sans à-coup.
	local function keepView(): () -> ()
		local sel = GuiService.SelectedObject
		local name = if sel and sel:IsDescendantOf(scroll) then sel.Name else nil
		local canvas = scroll.CanvasPosition
		return function()
			if name then
				local target = scroll:FindFirstChild(name, true)
				if not (target and target:IsA("GuiButton") and target.Selectable) then
					target = nil
					for _, d in scroll:GetDescendants() do
						if d:IsA("GuiButton") and d.Selectable then
							target = d
							break
						end
					end
				end
				if target then
					GuiService.SelectedObject = target
				end
			end
			task.defer(function()
				if alive then
					scroll.CanvasPosition = canvas
				end
			end)
		end
	end

	local function clear(parent: Instance)
		for _, child in parent:GetChildren() do
			if child:IsA("GuiObject") and child.Name ~= "Banner" then
				child:Destroy()
			end
		end
	end

	local function claimable(row): boolean
		return season ~= nil and (SeasonModel.canClaim(season, row, "free") or SeasonModel.canClaim(season, row, "premium"))
	end

	local function trackCell(line: Instance, row, track: string, t: number)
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
			sizeUDim = UDim2.new(1, 0, 0, ctx.px(34)),
			position = UDim2.new(0, 0, 0, ctx.px(18)),
			name = "Reward",
		})
		if not reward then
			return
		end
		local can = SeasonModel.canClaim(season, row, track)
		local text, icon
		if claimed then
			text, icon = ctx.t("ui.season.claimed.tag"), "icon_check"
		elseif can then
			text, icon = ctx.t("ui.season.claim.btn"), "icon_star"
		elseif row.reached and track == "premium" and not season.premium then
			text, icon = ctx.t("ui.season.premium_only.tag"), "icon_lock"
		else
			text, icon = ctx.t("ui.season.locked.tag"), "icon_lock"
		end
		W.button(ctx, cell, {
			text = text,
			kind = if can then "gold" else "flat",
			icon = icon,
			disabled = not can or busy,
			sizeUDim = UDim2.new(1, 0, 0, ctx.size(48)),
			position = UDim2.new(0, 0, 1, -ctx.size(48)),
			name = "Claim_" .. track .. "_" .. row.tier,
			onClick = function()
				claim(track, row.tier)
			end,
		})
	end

	local function tierCard(row)
		local _, line = W.card(ctx, scroll, { sizeUDim = UDim2.new(1, 0, 0, ctx.size(128)), order = 200 + row.tier, name = "Tier_" .. row.tier })
		local tierBox = W.frame(line, { Size = UDim2.new(0, ctx.px(48), 1, 0), Name = "Tier" })
		-- palier atteint : étoile or ; à venir : cadenas gris (jamais la couleur seule : icône différente + numéro)
		W.icon(tierBox, if row.reached then "icon_star" else "icon_lock", {
			size = ctx.px(32),
			color = if row.reached then REACHED_COLOR else PENDING_COLOR,
			position = UDim2.new(0.5, 0, 0, ctx.px(4)),
			anchor = Vector2.new(0.5, 0),
			name = "TierIcon",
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
		trackCell(line, row, "free", 1)
		trackCell(line, row, "premium", 2)
	end

	-- Une ligne par récompense atteinte et non réclamée d'une saison terminée.
	local function pastCard(entry, index: number)
		local _, line = W.card(ctx, scroll, { sizeUDim = UDim2.new(1, 0, 0, ctx.size(76)), order = 10 + index, name = "Past_" .. index })
		local btnW = ctx.px(150)
		local textW = UDim2.new(1, -(btnW + ctx.px(10)), 0.5, 0)
		W.label(ctx, line, {
			text = ctx.t("ui.season.past_row.label", { season = entry.season, tier = entry.tier }),
			size = 18,
			bold = true,
			dark = true,
			sizeUDim = textW,
			name = "PastTitle",
		})
		W.label(ctx, line, {
			text = ctx.t("ui.season." .. entry.track .. ".label") .. " : " .. rewardText(entry.reward),
			style = "bodyDark",
			size = 16,
			sizeUDim = textW,
			position = UDim2.new(0, 0, 0.5, 0),
			name = "PastReward",
		})
		W.button(ctx, line, {
			text = ctx.t("ui.season.claim.btn"),
			kind = "gold",
			icon = "icon_star",
			disabled = busy,
			sizeUDim = UDim2.new(0, btnW, 0, ctx.size(48)),
			position = UDim2.new(1, 0, 0.5, 0),
			anchor = Vector2.new(1, 0.5),
			name = "ClaimPast_" .. entry.key,
			onClick = function()
				claimPast(entry.key)
			end,
		})
	end

	draw = function()
		if not alive then
			return
		end
		local restore = keepView()
		clear(scroll)
		clear(stateHost)
		if status ~= "ready" or not season then
			scroll.Visible = false
			local kind = if status == "loading" then "loading" elseif status == "empty" then "empty" else "error"
			W.stateView(ctx, stateHost, {
				kind = kind,
				text = ctx.t(if kind == "loading" then "ui.common.loading.body" elseif kind == "empty" then "ui.season.empty.body" else "ui.season.error.body"),
				retryText = ctx.t("ui.common.retry.btn"),
				onRetry = reload,
			})
			return
		end
		scroll.Visible = true
		W.label(ctx, scroll, { text = ctx.t(season.nameKey), style = "heading", size = 28, height = 40, order = 1, alignX = Enum.TextXAlignment.Center, name = "SeasonName" })
		W.label(ctx, scroll, {
			text = W.upper(ctx.t("ui.season.tier.label", { n = season.tier, total = season.tiers })),
			style = "section",
			height = 28,
			order = 2,
			alignX = Enum.TextXAlignment.Center,
			name = "TierLabel",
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
				name = "NextLabel",
			})
		end
		local past = season.past or {}
		if #past > 0 then
			W.label(ctx, scroll, {
				text = W.upper(ctx.t("ui.season.past.label")),
				style = "section",
				height = 28,
				order = 5,
				alignX = Enum.TextXAlignment.Center,
				name = "PastHeader",
			})
			for i, entry in past do
				pastCard(entry, i)
			end
		end
		local firstClaimable = nil
		for _, row in season.rows do
			tierCard(row)
			if not firstClaimable and claimable(row) then
				firstClaimable = row.tier
			end
		end
		restore()
		-- À l'ouverture : amène le premier palier à récupérer à l'écran (sinon l'utilisateur doit chercher dans une longue liste).
		if firstDraw then
			firstDraw = false
			if firstClaimable then
				task.delay(0.05, function()
					local card = if alive then scroll:FindFirstChild("Tier_" .. firstClaimable) else nil
					if card and card:IsA("GuiObject") then
						local y = card.AbsolutePosition.Y - scroll.AbsolutePosition.Y + scroll.CanvasPosition.Y
						scroll.CanvasPosition = Vector2.new(0, math.max(0, y - ctx.px(60)))
					end
				end)
			end
		end
	end

	local unlisten = Net.listen("SeasonChanged", function(preview: any)
		local normalized = build(preview)
		if normalized then
			season, status = normalized, "ready"
			draw()
		end
	end)
	draw()
	fetch()

	return function()
		alive = false
		unlisten()
		root:Destroy()
	end
end

return SeasonScreen
