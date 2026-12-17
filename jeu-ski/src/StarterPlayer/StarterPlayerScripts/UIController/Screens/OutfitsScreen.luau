-- Screens/OutfitsScreen : onglet « Tenues » de la Boutique. Liste des emplacements de tenue (3, ou 6 avec la Station VIP : le nombre
-- vient du serveur, l'écran n'invente ni verrou ni prix). Le client n'envoie que l'index (SaveOutfit / ApplyOutfit) ; le serveur
-- vérifie la possession et renvoie la liste à jour. Écraser un emplacement non vide demande une confirmation inline (pas de fenêtre).
-- États : chargement, erreur + Réessayer ; un seul envoi à la fois (busy) ; l'équipement courant arrive par State (InventoryChanged).
-- Retourne la fonction de nettoyage ; env : { toast(text, isError?) }.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Config.Items)
local Locale = require(ReplicatedStorage.Config.Locale)
local OutfitsModel = require(ReplicatedStorage.Shared.UI.OutfitsModel)
local ShopModel = require(ReplicatedStorage.Shared.UI.ShopModel)
local SlotIconModel = require(ReplicatedStorage.Shared.UI.SlotIconModel)
local Net = require(script.Parent.Parent.Net)
local State = require(script.Parent.Parent.State)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local OutfitsScreen = {}

local LOAD_TIMEOUT = 8 -- secondes avant « Réessayer » si OutfitsState ne répond pas
local CACHE_TTL = 10 -- OutfitsState est limité côté serveur : pas de nouvel appel si la liste a moins de 10 s

-- Liste des tenues du joueur (module : survit à la fermeture de l'écran ; seul SaveOutfit la modifie, et il renvoie la liste à jour).
local cache: { state: any, at: number }? = nil

local function clear(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

function OutfitsScreen.render(container: Instance, ctx, env)
	local root = W.frame(container, { Size = UDim2.fromScale(1, 1), Name = "Outfits" })
	local pad = ctx.px(10)
	local gap = ctx.px(6)
	W.padding(root, pad)
	W.list(root, true, gap)

	local hintH = ctx.px(34)
	W.label(ctx, root, { text = ctx.t("ui.outfits.hint.hint"), size = 15, sizeUDim = UDim2.new(1, 0, 0, hintH), order = 1, name = "Hint" })
	local listArea = W.frame(root, { Size = UDim2.new(1, 0, 1, -(hintH + gap + pad * 2)), LayoutOrder = 2, Name = "ListArea" })
	local list = W.scroll(listArea, { name = "Slots" })
	W.list(list, true, gap)
	local stateHost = W.frame(listArea, { Size = UDim2.fromScale(1, 1), Name = "StateHost", ZIndex = 5 })

	local alive = true
	local state = if cache then cache.state else nil
	local status = if state then "ready" else "loading"
	local busyIndex: number? = nil -- emplacement dont un envoi est en cours
	local busyAction: string? = nil -- "save" | "apply"
	local confirmIndex: number? = nil -- emplacement en attente de confirmation d'écrasement
	local requestId = 0
	local draw

	local function toast(text: string, isError: boolean?)
		if env and env.toast then
			env.toast(text, isError)
		end
	end

	local function fail(err: any)
		toast(
			ctx.t(ShopModel.errorKey(err, function(key)
				return Locale.Strings[key] ~= nil
			end)),
			true
		)
	end

	local function nameOf(item): string
		return ShopModel.displayName(item, ctx.t)
	end

	-- Chargement de la liste ----------------------------------------------------------------------
	local function loadState()
		requestId += 1
		local mine = requestId
		status = "loading"
		draw()
		task.delay(LOAD_TIMEOUT, function()
			if alive and mine == requestId and status == "loading" then
				status = "error"
				draw()
			end
		end)
		task.spawn(function()
			local ok, result = Net.invoke("OutfitsState")
			if not alive or mine ~= requestId then
				return
			end
			local normalized = if ok then OutfitsModel.normalizeState(result, Items) else nil
			if normalized then
				state = normalized
				cache = { state = normalized, at = os.clock() }
				status = "ready"
			elseif not state then
				status = "error"
			else
				status = "ready" -- liste déjà connue : on la garde plutôt qu'un écran d'erreur
			end
			draw()
		end)
	end

	-- Actions (un seul envoi à la fois) ------------------------------------------------------------
	local function save(index: number)
		if busyIndex then
			return
		end
		busyIndex, busyAction, confirmIndex = index, "save", nil
		draw("Save_" .. index)
		task.spawn(function()
			local ok, raw = Net.invoke("SaveOutfit", index)
			busyIndex, busyAction = nil, nil
			local result = OutfitsModel.normalizeSave(if ok then raw else nil, Items)
			if not alive then
				if result.ok and result.state then
					cache = { state = result.state, at = os.clock() }
				end
				return
			end
			if result.ok then
				if result.state then
					state = result.state
					cache = { state = state, at = os.clock() }
				else
					cache = nil -- réponse sans liste exploitable : on la redemande
					loadState()
				end
				toast(ctx.t("ui.outfits.saved.body", { n = index }))
			else
				fail(result.err)
			end
			draw("Save_" .. index)
		end)
	end

	local function apply(index: number)
		if busyIndex then
			return
		end
		busyIndex, busyAction, confirmIndex = index, "apply", nil
		draw("Apply_" .. index)
		task.spawn(function()
			local ok, raw = Net.invoke("ApplyOutfit", index)
			busyIndex, busyAction = nil, nil
			if not alive then
				return
			end
			local result = OutfitsModel.normalizeApply(if ok then raw else nil)
			if result.ok then
				if result.skipped > 0 then
					toast(ctx.t("ui.outfits.skipped.body", { n = result.skipped }))
				else
					toast(ctx.t("ui.outfits.applied.body", { n = index }))
				end
			else
				fail(result.err)
			end
			draw("Apply_" .. index)
		end)
	end

	-- Dessin ---------------------------------------------------------------------------------------
	local function card(outfit, slots: number)
		local i = outfit.index
		local btnH = ctx.size(48)
		local topH = ctx.px(58)
		-- Rangée d'icônes 3D des objets (4 au plus, puis « +N ») : seulement celles dont l'image est disponible ; sinon les noms seuls.
		local preview = SlotIconModel.rowIcons(outfit.entries, Items, outfit.count)
		local shownIcons = {}
		for _, ic in preview.icons do
			if Theme.slotIcon(ic.slotId) then
				table.insert(shownIcons, ic)
			end
		end
		local iconSide = ctx.px(32)
		local iconRowH = if #shownIcons > 0 then iconSide + ctx.px(6) else 0
		local cardH = topH + iconRowH + btnH + ctx.px(34)
		local _, body = W.card(ctx, list, { sizeUDim = UDim2.new(1, 0, 0, cardH), order = i, name = "Slot_" .. i })
		local bonus = OutfitsModel.isBonus(i, slots)
		local confirming = confirmIndex == i
		W.label(ctx, body, {
			text = ctx.t("ui.outfits.slot.title", { n = i }),
			size = 20,
			title = true,
			dark = true,
			sizeUDim = UDim2.new(if bonus then 0.6 else 1, 0, 0, ctx.px(28)),
			name = "Title",
		})
		if bonus then
			W.label(ctx, body, {
				text = ctx.t("ui.outfits.vip.tag"),
				size = 15,
				bold = true,
				dark = true,
				alignX = Enum.TextXAlignment.Right,
				sizeUDim = UDim2.new(0.4, 0, 0, ctx.px(28)),
				position = UDim2.fromScale(0.6, 0),
				name = "VipTag",
			})
		end
		local summary = OutfitsModel.summary(outfit, Items, nameOf)
		local text
		if confirming then
			text = ctx.t("ui.outfits.confirm.label")
		elseif summary.empty then
			text = ctx.t("ui.outfits.empty.label")
		elseif #summary.names == 0 then
			text = ctx.t("ui.outfits.items.label", { n = summary.count })
		else
			text = table.concat(summary.names, ", ")
			if summary.more > 0 then
				text ..= " " .. ctx.t("ui.outfits.more.tag", { n = summary.more })
			end
		end
		W.label(ctx, body, {
			text = text,
			size = 16,
			bold = confirming,
			dark = true,
			sizeUDim = UDim2.new(1, 0, 0, topH - ctx.px(28)),
			position = UDim2.fromOffset(0, ctx.px(28)),
			name = "Summary",
		})
		if #shownIcons > 0 then
			local strip = W.frame(body, { Size = UDim2.new(1, 0, 0, iconSide), Position = UDim2.fromOffset(0, topH), Name = "Icons" })
			local step = iconSide + ctx.px(6)
			for k, ic in shownIcons do
				local rgb = SlotIconModel.rarityRgb(ic.rarity)
				W.slotIcon(ctx, strip, ic.slotId, {
					size = iconSide,
					rarityColor = Color3.fromRGB(rgb[1], rgb[2], rgb[3]),
					position = UDim2.fromOffset((k - 1) * step, 0),
					name = "SlotIcon" .. k,
				})
			end
			local more = preview.more + (#preview.icons - #shownIcons)
			if more > 0 then
				W.label(ctx, strip, {
					text = ctx.t("ui.outfits.more.tag", { n = more }),
					size = 16,
					bold = true,
					dark = true,
					sizeUDim = UDim2.new(1, -#shownIcons * step, 1, 0),
					position = UDim2.fromOffset(#shownIcons * step, 0),
					name = "MoreIcons",
				})
			end
		end
		local row = W.frame(body, { Size = UDim2.new(1, 0, 0, btnH), Position = UDim2.new(0, 0, 1, -btnH), Name = "Actions" })
		local half = UDim2.new(0.5, -gap // 2, 1, 0)
		local right = UDim2.new(0.5, gap - gap // 2, 0, 0)
		local busy = busyIndex ~= nil
		if confirming then
			W.button(ctx, row, {
				text = ctx.t("ui.outfits.overwrite.btn"),
				kind = "danger",
				disabled = busy,
				sizeUDim = half,
				name = "Confirm_" .. i,
				onClick = function()
					save(i)
				end,
			})
			W.button(ctx, row, {
				text = ctx.t("ui.common.cancel.btn"),
				kind = "flat",
				disabled = busy,
				sizeUDim = half,
				position = right,
				name = "Cancel_" .. i,
				onClick = function()
					confirmIndex = nil
					draw("Save_" .. i)
				end,
			})
			return
		end
		local savingThis = busyIndex == i and busyAction == "save"
		local applyingThis = busyIndex == i and busyAction == "apply"
		W.button(ctx, row, {
			text = ctx.t(if savingThis then "ui.outfits.saving.btn" else "ui.outfits.save.btn"),
			kind = "flat",
			disabled = busy,
			sizeUDim = half,
			name = "Save_" .. i,
			onClick = function()
				if summary.empty then
					save(i)
				else
					confirmIndex = i
					draw("Cancel_" .. i) -- le plus sûr reçoit le focus manette
				end
			end,
		})
		W.button(ctx, row, {
			text = ctx.t(if applyingThis then "ui.outfits.applying.btn" else "ui.outfits.apply.btn"),
			kind = "gold",
			disabled = busy or summary.empty,
			sizeUDim = half,
			position = right,
			name = "Apply_" .. i,
			onClick = function()
				apply(i)
			end,
		})
	end

	-- preferred : nom du bouton à resélectionner à la manette (sinon l'actuel, sinon le premier actif si la manette est utilisée).
	draw = function(preferred: string?)
		if not alive then
			return
		end
		local selected = GuiService.SelectedObject
		local keepName = if selected and selected:IsDescendantOf(root) then selected.Name else nil
		local hadFocus = keepName ~= nil
		clear(stateHost)
		clear(list)
		if status ~= "ready" or not state then
			list.Visible = false
			W.stateView(ctx, stateHost, {
				kind = if status == "error" then "error" else "loading",
				text = if status == "error" then ctx.t("ui.outfits.error.body") else ctx.t("ui.common.loading.body"),
				retryText = ctx.t("ui.common.retry.btn"),
				onRetry = loadState,
			})
			local retry = stateHost:FindFirstChild("Retry", true)
			if retry and retry:IsA("GuiButton") and ctx.profile.platform == "pad" then
				GuiService.SelectedObject = retry -- premier focus manette : « Réessayer »
			end
			return
		end
		list.Visible = true
		for _, outfit in state.list do
			card(outfit, state.slots)
		end
		if hadFocus or ctx.profile.platform == "pad" then
			local target = (preferred and root:FindFirstChild(preferred, true)) or (keepName and root:FindFirstChild(keepName, true))
			if not (target and target:IsA("GuiButton") and target.Selectable) then
				target = nil
				for _, d in list:GetDescendants() do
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
	end

	-- Ouverture : liste en cache récente = affichage immédiat, sinon appel serveur.
	if cache and os.clock() - cache.at < CACHE_TTL then
		draw()
	else
		loadState()
	end
	-- L'équipement courant change (équipement, achat, ApplyOutfit) : le résumé des emplacements ne dépend pas de lui, mais la
	-- liste est redessinée pour garder l'écran cohérent (focus conservé) ; rien n'est redessiné pendant le chargement.
	local conn = State.changed:connect(function(kind)
		if kind == "inventory" and status == "ready" then
			draw()
		end
	end)
	return function()
		alive = false
		conn.disconnect()
		root:Destroy()
	end
end

return OutfitsScreen
