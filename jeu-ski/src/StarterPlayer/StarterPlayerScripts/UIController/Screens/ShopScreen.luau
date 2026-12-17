-- Screens/ShopScreen : boutique en pièces (objets source « shop »). Le client n'envoie que l'identifiant de l'objet
-- (ShopBuyItem) ; le prix affiché vient de Config/Prices, le serveur valide et débite. Aucun achat Robux ici.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ItemPricing = require(ReplicatedStorage.Shared.ItemPricing)
local ShopModel = require(ReplicatedStorage.Shared.UI.ShopModel)
local Items = require(ReplicatedStorage.Config.Items)
local Locale = require(ReplicatedStorage.Config.Locale)
local Prices = require(ReplicatedStorage.Config.Prices)
local Net = require(script.Parent.Parent.Net)
local State = require(script.Parent.Parent.State)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local ShopScreen = {}

-- Teintes foncées, lisibles sur les cartes de givre claires.
local RARITY_COLOR = {
	common = Color3.fromRGB(96, 110, 130),
	uncommon = Color3.fromRGB(30, 140, 70),
	rare = Color3.fromRGB(30, 100, 210),
	epic = Color3.fromRGB(130, 60, 200),
	legendary = Color3.fromRGB(190, 120, 0),
}

-- env : { toast(text) }
function ShopScreen.render(container: Instance, ctx, env)
	local root = W.frame(container, { Size = UDim2.fromScale(1, 1), Name = "Shop" })
	W.padding(root, ctx.px(10))
	W.list(root, true, ctx.px(6))
	local slotBar = W.scroll(root, { sizeUDim = UDim2.new(1, 0, 0, ctx.size(52)), name = "SlotBar" })
	slotBar.ScrollingDirection = Enum.ScrollingDirection.X
	slotBar.AutomaticCanvasSize = Enum.AutomaticSize.X
	slotBar.CanvasSize = UDim2.new()
	slotBar.LayoutOrder = 1
	W.list(slotBar, false, ctx.px(6))
	W.label(ctx, root, { text = ctx.t("ui.shop.coins_only.hint"), size = 15, height = 22, order = 2 })
	local listArea = W.frame(root, { Size = UDim2.new(1, 0, 1, -(ctx.size(52) + ctx.px(22) + ctx.size(12))), LayoutOrder = 3, Name = "ListArea" })
	local list = W.scroll(listArea, { name = "Items" })
	W.list(list, true, ctx.px(6))

	local selectedSlot = nil
	local busy = false
	local alive = true
	local flash = {} -- [itemId] = texte d'erreur serveur affiché sur le bouton quelques secondes

	local function priceOf(item)
		return ItemPricing.priceOf(Prices, item)
	end

	local function name(item): string
		return ShopModel.displayName(item, ctx.t)
	end

	local draw

	local function buy(id: string)
		if busy then
			return
		end
		busy = true
		draw() -- boutons d'achat grisés pendant l'appel (pas de double achat)
		task.spawn(function()
			local ok, result = Net.invoke("ShopBuyItem", id)
			busy = false
			if alive then
				draw()
			end
			local success = ok and type(result) == "table" and result.ok == true
			local message
			if success then
				message = ctx.t("shop.bought")
			else
				local err = if ok and type(result) == "table" then result.err else nil
				message = ctx.t(ShopModel.errorKey(err, function(key)
					return Locale.Strings[key] ~= nil
				end))
				-- l'erreur apparaît aussi sur le bouton concerné (en plus du toast)
				flash[id] = message
				if alive then
					draw()
				end
				task.delay(2.5, function()
					flash[id] = nil
					if alive then
						draw()
					end
				end)
			end
			if env and env.toast then
				env.toast(message)
			end
		end)
	end

	local function rebuildBar(entries)
		for _, child in slotBar:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		W.button(ctx, slotBar, {
			text = ctx.t("ui.shop.all.btn"),
			kind = if selectedSlot == nil then "toggleOn" else "flat",
			sizeUDim = UDim2.new(0, ctx.size(90), 1, 0),
			order = 0,
			name = "SlotAll",
			onClick = function()
				selectedSlot = nil
				draw()
			end,
		})
		for i, slot in ShopModel.slotsWithEntries(Items, entries) do
			W.button(ctx, slotBar, {
				text = ctx.t("slot." .. slot),
				kind = if selectedSlot == slot then "toggleOn" else "flat",
				sizeUDim = UDim2.new(0, ctx.size(150), 1, 0),
				order = i,
				name = "Slot_" .. slot,
				onClick = function()
					selectedSlot = slot
					draw()
				end,
			})
		end
	end

	draw = function()
		local entries = ShopModel.entries(Items, priceOf, State.inventory)
		rebuildBar(entries)
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local shown = ShopModel.filterBySlot(entries, selectedSlot)
		if #shown == 0 then
			W.label(ctx, list, { text = ctx.t("ui.shop.empty.body"), size = 18, height = 50, alignX = Enum.TextXAlignment.Center })
			return
		end
		for i, e in shown do
			local _, row = W.card(ctx, list, { sizeUDim = UDim2.new(1, 0, 0, ctx.size(76)), order = i, name = "Item_" .. e.id })
			local btnW = ctx.size(140)
			local title = W.label(ctx, row, {
				text = name(e.item),
				size = 20,
				title = true,
				dark = true,
				sizeUDim = UDim2.new(1, -(btnW + 8), 0.5, 0),
				name = "Name",
			})
			title.TextColor3 = RARITY_COLOR[e.rarity] or Theme.p.textDark
			local detail = W.frame(row, {
				Size = UDim2.new(1, -(btnW + 8), 0.5, 0),
				Position = UDim2.fromScale(0, 0.5),
				Name = "Detail",
			})
			W.list(detail, false, ctx.px(6))
			W.label(ctx, detail, {
				text = ctx.t("rarity." .. e.rarity),
				size = 15,
				dark = true,
				sizeUDim = UDim2.new(0.5, 0, 1, 0),
				order = 1,
				name = "Rarity",
			})
			W.icon(detail, "icon_coin", { size = ctx.px(22), order = 2 })
			W.label(ctx, detail, {
				text = tostring(e.price),
				size = 17,
				number = true,
				dark = true,
				sizeUDim = UDim2.new(0.4, 0, 1, 0),
				order = 3,
				name = "Price",
			})
			W.button(ctx, row, {
				text = if e.owned
					then ctx.t("ui.shop.owned.tag")
					elseif flash[e.id] then flash[e.id]
					elseif busy then (if Locale.Strings["shop.in_progress"] then ctx.t("shop.in_progress") else "…")
					else ctx.t("ui.shop.buy.btn"),
				kind = if e.owned then "flat" else "gold",
				icon = if e.owned then "icon_check" else "icon_coin",
				disabled = e.owned or busy,
				sizeUDim = UDim2.new(0, btnW, 1, 0),
				position = UDim2.new(1, -btnW, 0, 0),
				name = "Buy",
				onClick = function()
					buy(e.id)
				end,
			})
		end
	end

	draw()
	local conn = State.changed:connect(function(kind)
		if kind == "inventory" or kind == "profile" then
			draw()
		end
	end)
	return function()
		alive = false
		conn.disconnect()
		root:Destroy()
	end
end

return ShopScreen
