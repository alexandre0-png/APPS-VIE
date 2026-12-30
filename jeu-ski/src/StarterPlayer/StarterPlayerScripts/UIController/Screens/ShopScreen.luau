-- Screens/ShopScreen : boutique en pièces (objets source « shop »). Le client n'envoie que l'identifiant de l'objet
-- (ShopBuyItem) ; le prix affiché vient de Config/Prices, le serveur valide et débite. Les achats Robux sont dans l'onglet
-- « Premium » (Screens/ProductsScreen) ; tenues et historique ont leurs écrans ; cet écran porte les quatre onglets.
-- États : chargement (profil pas encore reçu), erreur + Réessayer, vide (catalogue ou emplacement). Le bouton Acheter n'existe que
-- si le solde suffit (sinon message « il te manque N pièces », jamais de faux bouton) ; la sélection manette survit aux redessins.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemPricing = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ItemPricing"))
local ShopModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("ShopModel"))
local SlotIconModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("SlotIconModel"))
local Items = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Items"))
local Locale = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Locale"))
local Prices = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Prices"))
local Net = require(script.Parent.Parent.Net)
local OutfitsScreen = require(script.Parent:WaitForChild("OutfitsScreen"))
local ProductsScreen = require(script.Parent:WaitForChild("ProductsScreen"))
local PurchaseHistoryScreen = require(script.Parent:WaitForChild("PurchaseHistoryScreen"))
local State = require(script.Parent.Parent.State)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local ShopScreen = {}

-- Teintes foncées (contraste >= 4,5:1 sur les cartes de givre claires) ; la rareté s'affiche aussi par icône + texte.
local RARITY_COLOR = {
	common = Color3.fromRGB(70, 82, 100),
	uncommon = Color3.fromRGB(20, 105, 50),
	rare = Color3.fromRGB(25, 80, 185),
	epic = Color3.fromRGB(110, 40, 180),
	legendary = Color3.fromRGB(130, 78, 0),
}
local RARITY_ICON = {
	common = "icon_snowflake",
	uncommon = "icon_snowball",
	rare = "icon_star",
	epic = "icon_bolt",
	legendary = "icon_crown",
}
local LOAD_TIMEOUT = 8 -- secondes avant de proposer « Réessayer » si le profil n'arrive pas

-- Mémorise le bouton sélectionné à la manette dans `root` et le rend après un redessin (par nom, sinon premier bouton actif de `fallback`).
local function keepFocus(root: Instance, fallback: Instance): () -> ()
	local sel = GuiService.SelectedObject
	local name = if sel and sel:IsDescendantOf(root) then sel.Name else nil
	if not name then
		return function() end
	end
	return function()
		-- l'objet acheté garde la sélection : son bouton « Acheter » est devenu « Équiper »
		local target = root:FindFirstChild(name, true) or root:FindFirstChild((string.gsub(name, "^Buy_", "Equip_")), true)
		if not (target and target:IsA("GuiButton") and target.Selectable) then
			target = nil
			for _, d in fallback:GetDescendants() do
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

-- Onglet « Objets » (boutique en pièces) : contenu inchangé. env : { toast(text) }
local function renderItems(container: Instance, ctx, env)
	local root = W.frame(container, { Size = UDim2.fromScale(1, 1), Name = "Shop" })
	local pad = ctx.px(10)
	local gap = ctx.px(6)
	W.padding(root, pad)
	W.list(root, true, gap)

	-- Solde (pièces formatées) -------------------------------------------------------------------
	local short = ctx.profile.short == true
	local headerH = ctx.size(40)
	local header = W.frame(root, { Size = UDim2.new(1, 0, 0, headerH), LayoutOrder = 1, Name = "Balance" })
	W.label(ctx, header, {
		text = ctx.t("ui.shop.balance.label"),
		size = 20,
		sizeUDim = UDim2.new(0.5, 0, 1, 0),
		name = "BalanceLabel",
	})
	local coinSide = math.min(headerH - 4, ctx.px(30))
	W.icon(header, "icon_coin", { size = coinSide, position = UDim2.new(0.5, 0, 0.5, 0), anchor = Vector2.new(0, 0.5), name = "BalanceCoin" })
	local balanceLabel = W.label(ctx, header, {
		text = ctx.number(State.wallet.coins),
		size = 26,
		style = "price",
		alignX = Enum.TextXAlignment.Left,
		sizeUDim = UDim2.new(0.5, -(coinSide + 8), 1, 0),
		position = UDim2.new(0.5, coinSide + 8, 0, 0),
		name = "BalanceValue",
	})

	-- Filtre par emplacement (boutons persistants : la sélection manette ne se perd pas au changement de filtre) ----------
	local barH = ctx.size(52)
	local slotBar = W.scroll(root, { sizeUDim = UDim2.new(1, 0, 0, barH), name = "SlotBar" })
	slotBar.ScrollingDirection = Enum.ScrollingDirection.X
	slotBar.AutomaticCanvasSize = Enum.AutomaticSize.X
	slotBar.CanvasSize = UDim2.new()
	slotBar.ScrollBarThickness = 0
	slotBar.LayoutOrder = 2
	W.list(slotBar, false, gap)

	local hintH = ctx.px(36)
	local hint = W.label(ctx, root, { text = ctx.t("ui.shop.coins_only.hint"), size = 15, sizeUDim = UDim2.new(1, 0, 0, hintH), order = 3, name = "Hint" })
	if short then
		-- téléphone couché : la hauteur va aux objets (la liste n'en avait plus aucune) ; le solde reste affiché en haut du menu
		hint.Visible, header.Visible = false, false
		hintH, headerH = -gap, -gap
	end
	local used = headerH + barH + hintH + gap * 3
	local listArea = W.frame(root, { Size = UDim2.new(1, 0, 1, -used), LayoutOrder = 4, Name = "ListArea" })
	local list = W.scroll(listArea, { name = "Items" })
	W.list(list, true, gap)
	local stateHost = W.frame(listArea, { Size = UDim2.fromScale(1, 1), Name = "StateHost", ZIndex = 5 })

	local selectedSlot: string? = nil
	local busyId: string? = nil
	local alive = true
	local status = if State.profileLoaded then "ready" else "loading"
	local cancelCount: (() -> ())? = nil
	local shownCoins = State.wallet.coins
	local slotButtons = {}
	local allOrder: { string }? = nil -- ordre de la vue « Tous », fixé à l'ouverture : la carte achetée ne saute pas ailleurs
	local draw

	local function priceOf(item)
		return ItemPricing.priceOf(Prices, item)
	end

	local function clear(parent: Instance)
		for _, child in parent:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local function fail(message: string)
		ctx.sound("ui_erreur")
		if env and env.toast then
			env.toast(message)
		end
	end

	local function buy(id: string)
		if busyId then
			return
		end
		busyId = id
		draw() -- boutons d'achat grisés pendant l'appel (pas de double achat)
		task.spawn(function()
			local ok, result = Net.invoke("ShopBuyItem", id)
			busyId = nil
			if alive then
				draw()
			end
			if ok and type(result) == "table" and result.ok == true then
				if env and env.toast then
					env.toast(ctx.t("shop.bought"))
				end
				return
			end
			local err = if ok and type(result) == "table" then result.err else nil
			fail(ctx.t(ShopModel.errorKey(err, function(key)
				return Locale.Strings[key] ~= nil
			end)))
		end)
	end

	-- Équiper l'objet possédé : même demande que l'écran Équipement (le serveur vérifie possession et emplacement).
	local function equip(item)
		if busyId then
			return
		end
		busyId = item.id
		draw()
		task.spawn(function()
			local key = ShopModel.wear(Items, item, State.equipped)
			local ok, result = Net.invoke("EquipItem", item.id, key)
			busyId = nil
			if alive then
				draw()
			end
			if ok and type(result) == "table" and result.ok == true then
				return -- InventoryChanged redessine la carte : « Équipé »
			end
			local err = if ok and type(result) == "table" then result.err else nil
			fail(ctx.t(ShopModel.errorKey(err, function(key2)
				return Locale.Strings[key2] ~= nil
			end)))
		end)
	end

	-- Profil non reçu : on le redemande (lecture seule), le serveur reste l'autorité.
	local function loadProfile()
		status = "loading"
		draw()
		task.spawn(function()
			local ok, snapshot = Net.invoke("RequestProfile")
			if not alive then
				return
			end
			if ok and type(snapshot) == "table" then
				State.setInventory(snapshot.inventory, snapshot.equipped)
				State.setWallet(snapshot.wallet)
				status = "ready"
			elseif not State.profileLoaded then
				status = "error"
			end
			draw()
		end)
	end
	if status == "loading" then
		task.delay(LOAD_TIMEOUT, function()
			if alive and status == "loading" and not State.profileLoaded then
				status = "error"
				draw()
			end
		end)
	end

	local function setSlot(slot: string?)
		selectedSlot = slot
		allOrder = nil
		for id, btn in slotButtons do
			W.setVariant(btn, if id == (slot or "") then "gold" else "ice")
		end
		draw()
	end

	local function buildBar(entries)
		clear(slotBar)
		slotButtons = {}
		local function add(id: string, text: string, width: number, order: number)
			slotButtons[id] = W.button(ctx, slotBar, {
				text = text,
				kind = if (selectedSlot or "") == id then "toggleOn" else "flat",
				sizeUDim = UDim2.new(0, width, 1, 0),
				order = order,
				name = "Slot_" .. (if id == "" then "all" else id),
				onClick = function()
					setSlot(if id == "" then nil else id)
				end,
			})
		end
		add("", ctx.t("ui.shop.all.btn"), ctx.size(96), 0)
		for i, slot in ShopModel.slotsWithEntries(Items, entries) do
			add(slot, ctx.t("slot." .. slot), math.max(ctx.size(150), W.SlotButtonMin), i)
		end
	end

	local function showState(kind: string, text: string, onRetry: (() -> ())?)
		clear(stateHost)
		list.Visible = false
		W.stateView(ctx, stateHost, {
			kind = kind,
			text = text,
			retryText = ctx.t("ui.common.retry.btn"),
			onRetry = onRetry,
		})
	end

	local function updateBalance(animate: boolean)
		local coins = State.wallet.coins
		if cancelCount then
			cancelCount()
			cancelCount = nil
		end
		local from = shownCoins
		shownCoins = coins
		if animate then
			cancelCount = W.countTo(ctx, balanceLabel, from, coins, function(n: number): string
				return ctx.number(math.floor(n + 0.5))
			end)
		else
			balanceLabel.Text = ctx.number(coins)
		end
	end

	local function card(e, index: number)
		local _, row = W.card(ctx, list, { sizeUDim = UDim2.new(1, 0, 0, ctx.size(76)), order = index, name = "Item_" .. e.id })
		local btnW = ctx.size(140)
		-- Icône 3D de l'emplacement avec liseré de rareté (absente ou en échec : le nom seul, comme avant).
		local iconSide = ctx.px(52)
		local iconFrame = W.slotIcon(ctx, row, SlotIconModel.slotIconId(e.item.slot, e.item.id, State.discipline), {
			size = iconSide,
			rarityColor = RARITY_COLOR[e.rarity] or Theme.p.textDark,
			position = UDim2.new(0, 0, 0.5, 0),
			anchor = Vector2.new(0, 0.5),
			name = "SlotIcon",
		})
		local textX = if iconFrame then iconSide + 8 else 0
		W.label(ctx, row, {
			text = ShopModel.displayName(e.item, ctx.t),
			size = 20,
			title = true,
			dark = true,
			sizeUDim = UDim2.new(1, -(btnW + 8 + textX), 0.5, 0),
			position = UDim2.fromOffset(textX, 0),
			name = "Name",
		})
		local detail = W.frame(row, { Size = UDim2.new(1, -(btnW + 8 + textX), 0.5, 0), Position = UDim2.new(0, textX, 0.5, 0), Name = "Detail" })
		local rIcon = ctx.px(20)
		W.icon(detail, RARITY_ICON[e.rarity] or "icon_snowflake", {
			size = rIcon,
			position = UDim2.new(0, 0, 0.5, 0),
			anchor = Vector2.new(0, 0.5),
			color = RARITY_COLOR[e.rarity] or Theme.p.textDark,
			name = "RarityIcon",
		})
		local rarityLabel = W.label(ctx, detail, {
			text = ctx.t("rarity." .. e.rarity),
			size = 15,
			bold = true,
			dark = true,
			sizeUDim = UDim2.new(0.5, -(rIcon + 6), 1, 0),
			position = UDim2.new(0, rIcon + 6, 0, 0),
			name = "Rarity",
		})
		rarityLabel.TextColor3 = RARITY_COLOR[e.rarity] or Theme.p.textDark
		local coin = ctx.px(22)
		W.icon(detail, "icon_coin", { size = coin, position = UDim2.new(0.5, 0, 0.5, 0), anchor = Vector2.new(0, 0.5), name = "Coin" })
		W.label(ctx, detail, {
			text = ctx.number(e.price),
			size = 20,
			style = "price",
			sizeUDim = UDim2.new(0.5, -(coin + 6), 1, 0),
			position = UDim2.new(0.5, coin + 6, 0, 0),
			name = "Price",
		})
		local right = UDim2.new(1, -btnW, 0, 0)
		if e.owned then
			local _, worn = ShopModel.wear(Items, e.item, State.equipped)
			W.button(ctx, row, {
				text = ctx.t(if worn then "ui.equip.equipped.tag" else "ui.equip.equip.btn"),
				kind = if worn then "flat" else "gold",
				icon = "icon_check",
				disabled = worn or busyId ~= nil,
				sizeUDim = UDim2.new(0, btnW, 1, 0),
				position = right,
				name = (if worn then "Owned_" else "Equip_") .. e.id,
				onClick = function()
					equip(e.item)
				end,
			})
		elseif State.wallet.coins < e.price then
			-- Solde insuffisant : message clair, aucun bouton d'achat factice.
			local box = W.frame(row, { Size = UDim2.new(0, btnW, 1, 0), Position = right, Name = "Missing_" .. e.id })
			W.icon(box, "icon_lock", { size = ctx.px(20), position = UDim2.new(0, 0, 0.5, 0), anchor = Vector2.new(0, 0.5), color = Theme.p.textDark })
			W.label(ctx, box, {
				text = ctx.t("ui.shop.missing.label", { n = ctx.number(e.price - State.wallet.coins) }),
				size = 15,
				bold = true,
				dark = true,
				sizeUDim = UDim2.new(1, -ctx.px(26), 1, 0),
				position = UDim2.fromOffset(ctx.px(26), 0),
				name = "MissingText",
			})
		else
			local buying = busyId == e.id
			W.button(ctx, row, {
				text = if buying then ctx.t("ui.shop.buying.btn") else ctx.t("ui.shop.buy.btn"),
				kind = "gold",
				icon = "icon_coin",
				disabled = busyId ~= nil,
				sizeUDim = UDim2.new(0, btnW, 1, 0),
				position = right,
				name = "Buy_" .. e.id,
				onClick = function()
					buy(e.id)
				end,
			})
		end
	end

	draw = function()
		if not alive then
			return
		end
		local restore = keepFocus(root, list)
		clear(stateHost)
		clear(list)
		if status == "loading" then
			showState("loading", ctx.t("ui.common.loading.body"))
			return
		elseif status == "error" then
			showState("error", ctx.t("ui.shop.error.body"), loadProfile)
			return
		end
		list.Visible = true
		local entries = ShopModel.entries(Items, priceOf, State.inventory)
		if next(slotButtons) == nil then
			buildBar(entries)
		end
		local shown
		if selectedSlot then
			shown = ShopModel.filterBySlot(entries, selectedSlot)
		elseif allOrder then
			shown = ShopModel.keepOrder(entries, allOrder)
		else
			shown = ShopModel.affordableFirst(entries, State.wallet.coins)
			local order = {}
			for i, e in shown do
				order[i] = e.id
			end
			allOrder = order
		end
		if #shown == 0 then
			showState("empty", ctx.t(if selectedSlot then "ui.shop.slot_empty.body" else "ui.shop.empty.body"))
			restore()
			return
		end
		for i, e in shown do
			card(e, i)
		end
		restore()
	end

	draw()
	local conn = State.changed:connect(function(kind)
		if kind == "profile" then
			status = "ready"
			allOrder = nil
			updateBalance(false)
			draw()
		elseif kind == "inventory" then
			draw()
		elseif kind == "wallet" then
			updateBalance(not ctx.reduceMotion())
			if status ~= "ready" then
				return
			end
			draw() -- abordable / manque N dépendent du solde
		end
	end)
	return function()
		alive = false
		if cancelCount then
			cancelCount()
		end
		conn.disconnect()
		root:Destroy()
	end
end

-- Onglet retenu entre deux ouvertures de la boutique.
local lastTab = "items"

-- Onglets : id -> fonction de rendu (container, ctx, env) -> nettoyage.
local TAB_RENDER = {
	items = renderItems,
	premium = ProductsScreen.render,
	outfits = OutfitsScreen.render,
	history = PurchaseHistoryScreen.render,
}

-- Boutique : quatre onglets, « Objets » (pièces), « Premium » (produits Robux, Screens/ProductsScreen), « Tenues »
-- (Screens/OutfitsScreen) et « Historique » (achats Robux, Screens/PurchaseHistoryScreen).
-- env : { toast(text, isError?), fire(nom, ...) -> boolean }
function ShopScreen.render(container: Instance, ctx, env)
	local root = W.frame(container, { Size = UDim2.fromScale(1, 1), Name = "ShopTabs" })
	local pad = ctx.px(10)
	local tabH = ctx.size(48)
	-- Téléphone en portrait : quatre onglets de front ne laissaient pas 44 px chacun ; deux rangées de deux.
	local twoRows = ctx.profile.compact and not ctx.profile.landscape
	local tabGap = ctx.px(6)
	local barH = if twoRows then tabH * 2 + tabGap else tabH
	-- Bannière d'en-tête (rendu Blender) seulement si l'écran est assez haut ; absente si l'image manque (repli : rien).
	local viewportY = if workspace.CurrentCamera then workspace.CurrentCamera.ViewportSize.Y else 720
	local bannerH = ctx.px(72)
	local banner = if viewportY >= 500 then W.banner(ctx, root, "banner_shop", { height = bannerH }) else nil
	if banner then
		banner.Position = UDim2.fromOffset(pad, pad)
		banner.Size = UDim2.new(1, -pad * 2, 0, bannerH)
	end
	local top = if banner then bannerH + pad else 0
	local offset = top + barH + pad * 2
	local host = W.frame(root, { Size = UDim2.new(1, 0, 1, -offset), Position = UDim2.fromOffset(0, offset), Name = "TabHost" })
	local closeTab: (() -> ())? = nil
	local alive = true
	-- Téléphone couché : une fenêtre d'onglet (aperçu sur le personnage) prend TOUT l'écran de la boutique, onglets compris.
	local tabEnv = table.clone(env or {})
	tabEnv.windowHost = if ctx.profile.short then container else nil

	local function show(id: string)
		if not alive then
			return
		end
		if closeTab then
			closeTab()
			closeTab = nil
		end
		local renderer = TAB_RENDER[id] or TAB_RENDER.items
		lastTab = if TAB_RENDER[id] then id else "items"
		closeTab = renderer(host, ctx, tabEnv)
	end

	W.tabs(ctx, root, {
		items = {
			{ id = "items", text = ctx.t("ui.shop.tab_items.btn") },
			{ id = "premium", text = ctx.t("ui.shop.tab_premium.btn") },
			{ id = "outfits", text = ctx.t("ui.shop.tab_outfits.btn") },
			{ id = "history", text = ctx.t("ui.shop.tab_history.btn") },
		},
		current = lastTab,
		height = tabH,
		columns = if twoRows then 2 else nil,
		gap = tabGap,
		sizeUDim = UDim2.new(1, -pad * 2, 0, barH),
		position = UDim2.fromOffset(pad, pad + top),
		name = "ShopTabBar",
		onSelect = show,
	})
	-- Image de bannière en échec (détectée après le préchargement) : elle se masque, les onglets et le contenu remontent.
	if banner then
		banner:GetPropertyChangedSignal("Visible"):Connect(function()
			if banner.Visible then
				return
			end
			local bar = root:FindFirstChild("ShopTabBar")
			if bar and bar:IsA("GuiObject") then
				bar.Position = UDim2.fromOffset(pad, pad)
			end
			local shifted = barH + pad * 2
			host.Position = UDim2.fromOffset(0, shifted)
			host.Size = UDim2.new(1, 0, 1, -shifted)
		end)
	end
	show(lastTab)
	return function()
		alive = false
		if closeTab then
			closeTab()
			closeTab = nil
		end
		root:Destroy()
	end
end

return ShopScreen
