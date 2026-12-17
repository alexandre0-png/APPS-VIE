-- Screens/EquipmentScreen : objets possédés par emplacement, équiper / retirer. Le client n'envoie que identifiants et clés
-- (EquipItem, UnequipSlot) ; compatibilité par discipline et possession sont vérifiées par le serveur.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopModel = require(ReplicatedStorage.Shared.UI.ShopModel)
local Items = require(ReplicatedStorage.Config.Items)
local Locale = require(ReplicatedStorage.Config.Locale)
local Net = require(script.Parent.Parent.Net)
local State = require(script.Parent.Parent.State)
local W = require(script.Parent.Parent.Widgets)

local EquipmentScreen = {}

function EquipmentScreen.render(container: Instance, ctx, env)
	local root = W.frame(container, { Size = UDim2.fromScale(1, 1), Name = "Equipment" })
	W.padding(root, ctx.size(10))
	W.list(root, true, ctx.size(6))
	local discBar = W.frame(root, { Size = UDim2.new(1, 0, 0, ctx.size(48)), LayoutOrder = 1, Name = "Disciplines" })
	W.list(discBar, false, ctx.size(6))
	local listArea = W.frame(root, { Size = UDim2.new(1, 0, 1, -(ctx.size(48) + ctx.size(6))), LayoutOrder = 2 })
	local list = W.scroll(listArea, { name = "Slots" })
	W.list(list, true, ctx.size(6))
	local busy = false

	local draw

	local function call(remoteName: string, ...: any)
		if busy then
			return
		end
		busy = true
		local args = table.pack(...)
		task.spawn(function()
			local ok, result = Net.invoke(remoteName, table.unpack(args, 1, args.n))
			busy = false
			if not (ok and type(result) == "table" and result.ok == true) and env and env.toast then
				local err = if ok and type(result) == "table" then result.err else nil
				env.toast(ctx.t(ShopModel.errorKey(err, function(key)
					return Locale.Strings[key] ~= nil
				end)))
			end
		end)
	end

	draw = function()
		for _, child in discBar:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		for i, d in { "ski", "snowboard" } do
			W.button(ctx, discBar, {
				text = ctx.t("ui.discipline." .. d .. ".btn"),
				kind = if State.discipline == d then "toggleOn" else "flat",
				sizeUDim = UDim2.new(0.5, -3, 1, 0),
				order = i,
				name = "Discipline_" .. d,
				onClick = function()
					State.discipline = d
					State.changed:fire("discipline")
				end,
			})
		end
		for _, child in list:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local rows = ShopModel.equipment(Items, State.inventory, State.equipped, State.discipline)
		if #rows == 0 then
			W.label(ctx, list, { text = ctx.t("ui.equip.empty.body"), size = 18, height = 50, alignX = Enum.TextXAlignment.Center })
			return
		end
		local order = 0
		for _, row in rows do
			order += 1
			W.label(ctx, list, { text = ctx.t("slot." .. row.slot), size = 22, title = true, height = 30, order = order })
			for _, item in row.owned do
				order += 1
				local _, line = W.card(ctx, list, { sizeUDim = UDim2.new(1, 0, 0, ctx.size(68)), order = order, name = "Item_" .. item.id })
				local btnW = ctx.size(140)
				local equippedKey = ShopModel.isEquipped(row, item.id)
				local textLeft = 0
				if equippedKey then
					textLeft = ctx.px(28)
					W.icon(line, "icon_check", { size = ctx.px(22), position = UDim2.new(0, 0, 0.5, 0), anchor = Vector2.new(0, 0.5), color = Color3.fromRGB(70, 200, 130) })
				end
				W.label(ctx, line, {
					text = ShopModel.displayName(item, ctx.t) .. (if equippedKey then "  ·  " .. ctx.t("ui.equip.equipped.tag") else ""),
					size = 19,
					bold = true,
					dark = true,
					sizeUDim = UDim2.new(1, -(btnW + 8 + textLeft), 1, 0),
					position = UDim2.fromOffset(textLeft, 0),
					name = "Name",
				})
				W.button(ctx, line, {
					text = if equippedKey then ctx.t("ui.equip.unequip.btn") else ctx.t("ui.equip.equip.btn"),
					kind = if equippedKey then "flat" else "gold",
					sizeUDim = UDim2.new(0, btnW, 1, 0),
					position = UDim2.new(1, -btnW, 0, 0),
					name = "Toggle",
					onClick = function()
						if equippedKey then
							call("UnequipSlot", equippedKey)
						else
							call("EquipItem", item.id, ShopModel.equipKey(row, item.id))
						end
					end,
				})
			end
		end
	end

	draw()
	local conn = State.changed:connect(function(kind)
		if kind == "inventory" or kind == "profile" or kind == "discipline" then
			draw()
		end
	end)
	return function()
		conn.disconnect()
		root:Destroy()
	end
end

return EquipmentScreen
