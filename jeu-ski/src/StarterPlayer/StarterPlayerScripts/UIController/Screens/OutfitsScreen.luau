-- Screens/OutfitsScreen : onglet « Tenues » de la Boutique. Liste des emplacements de tenue (3, ou 6 avec la Station VIP : le nombre
-- vient du serveur, l'écran n'invente ni verrou ni prix). Le client n'envoie que l'index (SaveOutfit / ApplyOutfit) ; le serveur
-- vérifie la possession et renvoie la liste à jour. Écraser un emplacement non vide demande une confirmation inline (pas de fenêtre).
-- États : chargement, erreur + Réessayer ; un seul envoi à la fois (busy) ; l'équipement courant arrive par State (InventoryChanged).
-- Section « Couleurs » (Config/UI.Colors.Enabled, false par défaut : aucun affichage ni appel tant que le rendu n'existe pas).
-- Retourne la fonction de nettoyage ; env : { toast(text, isError?) }.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Colors = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Colors"))
local Items = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Items"))
local Locale = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Locale"))
local UI = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UI"))
local ColorQueue = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("ColorQueue"))
local ColorsModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("ColorsModel"))
local OutfitsModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("OutfitsModel"))
local ShopModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("ShopModel"))
local SlotIconModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("SlotIconModel"))
local Net = require(script.Parent.Parent.Net)
local State = require(script.Parent.Parent.State)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local OutfitsScreen = {}

local LOAD_TIMEOUT = 8 -- secondes avant « Réessayer » si OutfitsState ne répond pas
local CACHE_TTL = 10 -- OutfitsState est limité côté serveur : pas de nouvel appel si la liste a moins de 10 s

-- Liste des tenues du joueur (module : survit à la fermeture de l'écran ; seul SaveOutfit la modifie, et il renvoie la liste à jour).
local cache: { state: any, at: number }? = nil

local COLORS_ENABLED = ColorsModel.isEnabled(UI.Colors)
local SET_GAP = 1.4 -- secondes minimum entre deux SetColor (serveur : 8 par 10 s) ; ColorsState : 6 par 10 s, d'où CACHE_TTL
-- État des couleurs (module : survit à la fermeture ; mis à jour uniquement avec une réponse serveur).
local colorsCache: { state: any, at: number }? = nil
local colorQueue = ColorQueue.new(SET_GAP) -- choix en attente du prochain créneau (module : ils partent même écran fermé)
local STATE_GAP = 1.7 -- secondes minimum entre deux ColorsState (serveur : 6 par 10 s), échecs et « Réessayer » compris
local lastStateAt = -math.huge -- module : partagé par toutes les ouvertures de l'écran (réservation du prochain créneau)
local colorsBusy: { slot: string, id: string }? = nil -- module : SetColor en cours (empêche un double envoi après réouverture)
local pumpScheduled = false
local setToken = 0
local COMPACT_W = 480 -- en dessous (px), l'en-tête de carte met l'étiquette au-dessus du bouton « Aucune »
-- Accès de l'écran ouvert (le plus récent) : une réponse SetColor tardive y redessine l'affichage ; nil si aucun écran n'est ouvert.
local activeColors: { draw: (string?) -> (), notify: (string) -> (), reload: () -> (), stale: () -> (), base: () -> any }? = nil

-- Envoie le prochain choix de couleur dès que le créneau est libre. Un seul SetColor à la fois ; la file (ColorQueue) garde le dernier choix.
local function pumpColors()
	if colorsBusy then
		return -- relancé à la réponse
	end
	local slot, id, wait = colorQueue:take(os.clock())
	if not (slot and id) then
		if wait and not pumpScheduled then
			pumpScheduled = true
			task.delay(wait, function()
				pumpScheduled = false
				pumpColors()
			end)
		end
		return
	end
	colorsBusy = { slot = slot, id = id }
	setToken += 1
	local token = setToken
	local open = activeColors
	if open then
		open.stale() -- une réponse ColorsState lancée avant ce SetColor ne doit pas écraser son résultat
	end
	local function finish()
		colorsBusy = nil
		setToken += 1
	end
	task.delay(LOAD_TIMEOUT, function()
		if colorsBusy and token == setToken then
			finish() -- le serveur ne répond pas : on libère l'écran, le joueur peut réessayer
			colorQueue:clear()
			local hooks = activeColors
			if hooks then
				hooks.notify("ui.colors.error.body")
				hooks.reload() -- relit l'état réel (gardé par la cadence)
				hooks.draw()
			end
		end
	end)
	task.spawn(function()
		local base = if colorsCache then colorsCache.state elseif open then open.base() else nil
		local ok, raw = Net.invoke("SetColor", slot, id)
		if token ~= setToken then
			return -- expiré (délai dépassé) : réponse tardive ignorée, la lecture suivante de ColorsState fait foi
		end
		finish()
		local result = ColorsModel.normalizeSet(if ok then raw else nil, Colors)
		-- le cache module est mis à jour même si l'écran a été fermé (ou rouvert) entre-temps
		if result.ok and result.colors and base then
			colorsCache = { state = { owned = base.owned, colors = result.colors }, at = os.clock() }
		elseif result.ok then
			colorsCache = nil -- réponse sans liste exploitable : on la redemande
		else
			colorQueue:clear() -- refus : les choix suivants reposaient sur le même droit
		end
		local hooks = activeColors
		if hooks then
			if result.ok then
				if not result.colors then
					hooks.reload()
				end
			else
				hooks.notify(result.errKey or "ui.common.error.body")
				if result.errKey == "shop.err.no_pass" then
					hooks.reload() -- le serveur dit « sans passe » : on relit l'état réel
				end
			end
			hooks.draw()
		end
		pumpColors()
	end)
end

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
		colorQueue:clear() -- un choix de couleur pas encore parti ne doit pas repeindre la tenue demandée après lui
		draw("Apply_" .. index)
		task.spawn(function()
			local ok, raw = Net.invoke("ApplyOutfit", index)
			busyIndex, busyAction = nil, nil
			local result = OutfitsModel.normalizeApply(if ok then raw else nil)
			-- La tenue restaure aussi SES couleurs : l'affichage suit la réponse du serveur, même écran fermé.
			if result.ok and result.colors and colorsCache then
				local colors = ColorsModel.normalizeColors(result.colors, Colors)
				if colors then
					colorsCache = { state = { owned = colorsCache.state.owned, colors = colors }, at = os.clock() }
					local open = activeColors
					if open then
						open.stale() -- une lecture ColorsState partie avant ne réécrit pas les anciennes couleurs
					end
				end
			elseif result.ok and activeColors then
				activeColors.reload() -- couleurs pas encore connues ici : (re)lues après l'application, pas avant
			end
			if not alive then
				return
			end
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

	-- Couleurs personnalisées ---------------------------------------------------------------------------
	local cState = if COLORS_ENABLED and colorsCache then colorsCache.state else nil
	local cStatus = if cState then "ready" else "loading"
	local cRequest = 0
	local gridCols = 0 -- colonnes utilisées au dernier dessin (le redessin sur changement de largeur compare avec cette valeur)

	local function loadColors(silent: boolean?)
		cRequest += 1
		local mine = cRequest
		if not silent or not cState then
			cStatus = if cState then "ready" else "loading"
		end
		if not cState then
			draw()
		end
		-- garde de cadence module : l'appel est repoussé jusqu'au prochain créneau libre (jamais deux ColorsState à moins de STATE_GAP)
		local wait = math.max(lastStateAt + STATE_GAP - os.clock(), 0)
		lastStateAt = os.clock() + wait
		task.delay(wait + LOAD_TIMEOUT, function()
			if alive and mine == cRequest and cStatus == "loading" then
				cStatus = "error"
				draw()
			end
		end)
		task.spawn(function()
			if wait > 0 then
				task.wait(wait)
			end
			if not alive or mine ~= cRequest then
				return
			end
			local ok, raw = Net.invoke("ColorsState")
			if not alive or mine ~= cRequest then
				return
			end
			local normalized = if ok then ColorsModel.normalizeState(raw, Colors) else nil
			if normalized then
				cState = normalized
				colorsCache = { state = normalized, at = os.clock() }
				cStatus = "ready"
			elseif not cState then
				cStatus = "error"
			end
			draw()
		end)
	end

	local function pickColor(slot: string, id: string, focusName: string)
		if not ColorsModel.canPick(cState, id, Colors) then
			toast(ctx.t("shop.err.no_pass"), true)
			-- le passe a peut-être été acheté depuis : on relit l'état (au plus une fois par CACHE_TTL)
			if not colorsCache or os.clock() - colorsCache.at >= CACHE_TTL then
				loadColors(true)
			end
			return
		end
		colorQueue:want(slot, id)
		draw(focusName) -- le choix se voit tout de suite, même s'il part un peu plus tard
		pumpColors()
	end

	-- Pastille ronde (>= 44 px, manette : contour doré au focus). Un nom de couleur remplace l'étiquette de la ligne pendant le survol/focus.
	local function swatch(parent: Instance, row, entry, side: number, dim: boolean, label: TextLabel, baseText: string)
		local name = "Sw_" .. row.slot .. "_" .. entry.id
		local color = Color3.fromRGB(entry.rgb[1], entry.rgb[2], entry.rgb[3])
		local btn = W.create("TextButton", {
			Name = name,
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = color,
			BackgroundTransparency = if dim then 0.6 else 0,
			BorderSizePixel = 0,
			Size = UDim2.fromOffset(side, side),
		}, parent)
		btn.SelectionImageObject = W.create("Frame", { Name = "SelectionNone", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) }, btn)
		W.corner(btn, side)
		local ring = W.stroke(btn, if entry.selected then Theme.p.gold else Theme.p.textOutline, if entry.selected then 4 else 2, if dim and not entry.selected then 0.5 else 0)
		if entry.selected then
			W.create("TextLabel", {
				Name = "Check",
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				Text = "✓",
				TextScaled = true,
				FontFace = Theme.fontBold,
				TextColor3 = if Theme.luminance(color) > 0.55 then Color3.fromRGB(20, 30, 46) else Color3.new(1, 1, 1),
			}, btn)
		end
		local nameText = ctx.t(entry.nameKey)
		local function preview(on: boolean)
			label.Text = if on then ctx.t("ui.colors.slot_" .. row.slot .. ".label") .. " : " .. nameText else baseText
		end
		btn.SelectionGained:Connect(function()
			ring.Color = Color3.new(1, 1, 1)
			ring.Thickness = 5
			preview(true)
		end)
		btn.SelectionLost:Connect(function()
			ring.Color = if entry.selected then Theme.p.gold else Theme.p.textOutline
			ring.Thickness = if entry.selected then 4 else 2
			preview(false)
		end)
		if ctx.profile.platform ~= "touch" then
			btn.MouseEnter:Connect(function()
				preview(true)
			end)
			btn.MouseLeave:Connect(function()
				preview(false)
			end)
		end
		btn.Activated:Connect(function()
			ctx.sound("ui_click")
			pickColor(row.slot, entry.id, name)
		end)
		if dim then
			W.setDim(btn, true) -- estompée mais cliquable : le clic explique pourquoi
		end
		return btn
	end

	-- Colonnes de la grille selon la largeur de la liste (repli 360 px tant que le layout n'est pas calculé ; marge pour le cadre de carte).
	local function gridColumns(cell: number): number
		local listW = list.AbsoluteSize.X
		local usable = math.max((if listW > 0 then listW else 360) - ctx.px(72), cell)
		return math.max(math.floor((usable + gap) / cell), 1)
	end

	local function colorsSection()
		if not COLORS_ENABLED then
			return
		end
		W.label(ctx, list, { text = ctx.t("ui.colors.title.title"), size = 22, title = true, sizeUDim = UDim2.new(1, 0, 0, ctx.px(32)), order = 100, name = "ColorsTitle" })
		if cStatus ~= "ready" or not cState then
			if cStatus == "error" then
				W.label(ctx, list, { text = ctx.t("ui.colors.error.body"), size = 16, sizeUDim = UDim2.new(1, 0, 0, ctx.px(30)), order = 101, name = "ColorsError" })
				W.button(ctx, list, {
					text = ctx.t("ui.common.retry.btn"),
					kind = "flat",
					sizeUDim = UDim2.new(1, 0, 0, ctx.size(48)),
					order = 102,
					name = "ColorsRetry",
					onClick = function()
						loadColors()
					end,
				})
			else
				W.label(ctx, list, { text = ctx.t("ui.common.loading.body"), size = 16, sizeUDim = UDim2.new(1, 0, 0, ctx.px(30)), order = 101, name = "ColorsLoading" })
			end
			return
		end
		-- le cache module fait foi à l'affichage (une réponse SetColor reçue après fermeture/réouverture ne doit pas laisser une sélection périmée)
		if colorsCache and colorsCache.state ~= cState then
			cState = colorsCache.state
		end
		W.label(ctx, list, { text = ctx.t("ui.colors.hint.hint"), size = 15, sizeUDim = UDim2.new(1, 0, 0, ctx.px(34)), order = 101, name = "ColorsHint" })
		local side = ctx.size(46)
		local cell = side + gap
		local cols = gridColumns(cell)
		gridCols = cols
		local compact = (if list.AbsoluteSize.X > 0 then list.AbsoluteSize.X else 360) < COMPACT_W
		local dim = not cState.owned
		local noneW = ctx.size(112)
		local headH = ctx.size(46)
		local shown = { owned = cState.owned, colors = colorQueue:overlay(cState.colors, colorsBusy, Colors.None) }
		for n, row in ColorsModel.rows(shown, Colors) do
			local count = #row.swatches
			local gridRows = math.ceil(count / cols)
			local gridH = gridRows * cell - gap
			local headBlock = if compact then headH * 2 + gap else headH -- compact : étiquette puis bouton « Aucune » sur deux lignes
			local cardH = headBlock + gap + gridH + ctx.px(34)
			local _, body = W.card(ctx, list, { sizeUDim = UDim2.new(1, 0, 0, cardH), order = 102 + n, name = "ColorSlot_" .. row.slot })
			local current = if row.selectedNameKey then ctx.t(row.selectedNameKey) else ctx.t("ui.colors.default.label")
			local baseText = ctx.t("ui.colors.slot_" .. row.slot .. ".label") .. " : " .. current
			local label = W.label(ctx, body, {
				text = baseText,
				size = 18,
				bold = true,
				dark = true,
				sizeUDim = if compact then UDim2.new(1, 0, 0, headH) else UDim2.new(1, -(noneW + gap), 0, headH),
				name = "Header",
			})
			W.button(ctx, body, {
				text = ctx.t("ui.colors.none.btn"),
				kind = if row.none.selected then "gold" else "flat",
				sizeUDim = UDim2.fromOffset(noneW, headH),
				position = if compact then UDim2.fromOffset(0, headH + gap) else UDim2.new(1, -noneW, 0, 0),
				name = "Sw_" .. row.slot .. "_" .. row.none.id,
				onClick = function()
					pickColor(row.slot, row.none.id, "Sw_" .. row.slot .. "_" .. row.none.id)
				end,
			})
			local grid = W.frame(body, { Size = UDim2.new(1, 0, 0, gridH), Position = UDim2.fromOffset(0, headBlock + gap), Name = "Swatches" })
			W.create("UIGridLayout", {
				CellSize = UDim2.fromOffset(side, side),
				CellPadding = UDim2.fromOffset(gap, gap),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}, grid)
			for k, entry in row.swatches do
				swatch(grid, row, entry, side, dim, label, baseText).LayoutOrder = k
			end
		end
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
		colorsSection()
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
	if COLORS_ENABLED and not (colorsCache and os.clock() - colorsCache.at < CACHE_TTL) then
		loadColors()
	end
	-- L'équipement courant change (équipement, achat, ApplyOutfit) : le résumé des emplacements ne dépend pas de lui, mais la
	-- liste est redessinée pour garder l'écran cohérent (focus conservé) ; rien n'est redessiné pendant le chargement.
	local conn = State.changed:connect(function(kind)
		if kind == "inventory" and status == "ready" then
			draw()
		end
	end)
	local hooks = {
		draw = function(name: string?)
			draw(name)
		end,
		notify = function(key: string)
			toast(ctx.t(key), true)
		end,
		reload = function()
			loadColors(true)
		end,
		stale = function()
			cRequest += 1
		end,
		base = function()
			return cState
		end,
	}
	local sizeConn: RBXScriptConnection? = nil
	if COLORS_ENABLED then
		activeColors = hooks
		-- largeur de la liste modifiée (layout calculé après coup, rotation, redimensionnement) : redessin si le nombre de colonnes change
		local resizePending = false
		sizeConn = list:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			if resizePending or gridCols == 0 or status ~= "ready" then
				return
			end
			if gridColumns(ctx.size(46) + gap) ~= gridCols then
				resizePending = true
				task.defer(function()
					resizePending = false
					if alive and gridColumns(ctx.size(46) + gap) ~= gridCols then
						draw()
					end
				end)
			end
		end)
	end
	return function()
		alive = false
		if sizeConn then
			sizeConn:Disconnect()
		end
		if activeColors == hooks then
			activeColors = nil
		end
		conn.disconnect()
		root:Destroy()
	end
end

return OutfitsScreen
