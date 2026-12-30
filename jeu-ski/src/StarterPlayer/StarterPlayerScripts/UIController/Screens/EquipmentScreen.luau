-- Screens/EquipmentScreen : objets possédés par emplacement, équiper / retirer en un geste. Le client n'envoie que identifiants et clés
-- (EquipItem, UnequipSlot) ; compatibilité par discipline et possession sont vérifiées par le serveur.
-- États : chargement, erreur + Réessayer, vide (discipline ou emplacement). Équipé = icône + texte ; la sélection manette survit aux redessins.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("ShopModel"))
local SlotIconModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("SlotIconModel"))
local Items = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Items"))
local Locale = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Locale"))
local Net = require(script.Parent.Parent.Net)
local State = require(script.Parent.Parent.State)
local W = require(script.Parent.Parent.Widgets)

local EquipmentScreen = {}

local EQUIPPED_COLOR = Color3.fromRGB(20, 120, 70) -- vert foncé : lisible sur carte pâle, toujours doublé d'une icône et d'un texte
local LOAD_TIMEOUT = 8

-- Mémorise le bouton sélectionné à la manette dans `root` et le rend après un redessin (par nom, sinon premier bouton actif de `fallback`).
local function keepFocus(root: Instance, fallback: Instance): () -> ()
	local sel = GuiService.SelectedObject
	local name = if sel and sel:IsDescendantOf(root) then sel.Name else nil
	if not name then
		return function() end
	end
	return function()
		local target = root:FindFirstChild(name, true)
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

local function compatible(slot: string, discipline: string): boolean
	local def = Items.Slots[slot]
	return def ~= nil and (def.discipline == "both" or def.discipline == discipline)
end

function EquipmentScreen.render(container: Instance, ctx, env)
	local root = W.frame(container, { Size = UDim2.fromScale(1, 1), Name = "Equipment" })
	local pad = ctx.px(10)
	local gap = ctx.px(6)
	W.padding(root, pad)
	W.list(root, true, gap)

	-- Téléphone couché : disciplines et filtres sur UNE rangée, sinon la liste n'a plus que la hauteur d'une demi-carte.
	local short = ctx.profile.short == true
	local barH = ctx.size(52)
	local discH = if short then barH else ctx.size(48)
	local topRow = if short then W.frame(root, { Size = UDim2.new(1, 0, 0, barH), LayoutOrder = 1, Name = "TopRow" }) else root
	local discBar = W.frame(topRow, { Size = UDim2.new(if short then 0.42 else 1, 0, 0, discH), LayoutOrder = 1, Name = "Disciplines" })
	W.list(discBar, false, gap)
	local slotBar = W.scroll(topRow, {
		sizeUDim = if short then UDim2.new(0.58, -gap, 1, 0) else UDim2.new(1, 0, 0, barH),
		position = if short then UDim2.new(0.42, gap, 0, 0) else nil,
		name = "SlotBar",
	})
	slotBar.ScrollingDirection = Enum.ScrollingDirection.X
	slotBar.AutomaticCanvasSize = Enum.AutomaticSize.X
	slotBar.CanvasSize = UDim2.new()
	slotBar.ScrollBarThickness = 0
	slotBar.LayoutOrder = 2
	W.list(slotBar, false, gap)
	local headH = if short then barH + gap else discH + barH + gap * 2
	-- (la marge `pad` est déjà déduite par UIPadding : la compter ici laissait une bande vide sous la liste)
	local listArea = W.frame(root, { Size = UDim2.new(1, 0, 1, -headH), LayoutOrder = 3, Name = "ListArea" })
	local list = W.scroll(listArea, { name = "Slots" })
	W.list(list, true, gap)
	local stateHost = W.frame(listArea, { Size = UDim2.fromScale(1, 1), Name = "StateHost", ZIndex = 5 })

	local alive = true
	local busy = false
	local selectedSlot: string? = nil
	local status = if State.profileLoaded then "ready" else "loading"
	local discButtons = {}
	local slotButtons = {}
	local barDiscipline: string? = nil
	local draw

	local function clear(parent: Instance)
		for _, child in parent:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local function call(remoteName: string, ...: any)
		if busy then
			return
		end
		busy = true
		draw() -- boutons grisés pendant l'appel
		local args = table.pack(...)
		task.spawn(function()
			local ok, result = Net.invoke(remoteName, table.unpack(args, 1, args.n))
			busy = false
			if alive then
				draw()
			end
			if not (ok and type(result) == "table" and result.ok == true) then
				ctx.sound("ui_erreur")
				if env and env.toast then
					local err = if ok and type(result) == "table" then result.err else nil
					env.toast(ctx.t(ShopModel.errorKey(err, function(key)
						return Locale.Strings[key] ~= nil
					end)))
				end
			end
		end)
	end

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

	local function paintBars()
		for d, btn in discButtons do
			W.setVariant(btn, if State.discipline == d then "gold" else "ice")
		end
		for id, btn in slotButtons do
			W.setVariant(btn, if id == (selectedSlot or "") then "gold" else "ice")
		end
	end

	-- Discipline : boutons persistants (créés une fois).
	for i, d in { "ski", "snowboard" } do
		discButtons[d] = W.button(ctx, discBar, {
			text = ctx.t("ui.discipline." .. d .. ".btn"),
			kind = if State.discipline == d then "toggleOn" else "flat",
			sizeUDim = UDim2.new(0.5, -gap / 2, 1, 0),
			order = i,
			name = "Discipline_" .. d,
			onClick = function()
				env.chooseDiscipline(d) -- seul chemin : change la glisse, sauvegarde, puis State.changed("discipline") redessine
			end,
		})
	end

	-- Filtre par emplacement : emplacements compatibles avec la discipline (reconstruit seulement si la discipline change).
	local function buildSlotBar()
		clear(slotBar)
		slotButtons = {}
		barDiscipline = State.discipline
		local function add(id: string, text: string, width: number, order: number)
			slotButtons[id] = W.button(ctx, slotBar, {
				text = text,
				kind = if (selectedSlot or "") == id then "toggleOn" else "flat",
				sizeUDim = UDim2.new(0, width, 1, 0),
				order = order,
				name = "Slot_" .. (if id == "" then "all" else id),
				onClick = function()
					selectedSlot = if id == "" then nil else id
					paintBars()
					draw()
				end,
			})
		end
		add("", ctx.t("ui.shop.all.btn"), ctx.size(96), 0)
		local order = 0
		for _, slot in Items.SlotOrder do
			if compatible(slot, State.discipline) then
				order += 1
				add(slot, ctx.t("slot." .. slot), math.max(ctx.size(150), W.SlotButtonMin), order)
			end
		end
		if selectedSlot and slotButtons[selectedSlot] == nil then
			selectedSlot = nil
		end
	end

	local function itemCard(row, item, order: number)
		local _, line = W.card(ctx, list, { sizeUDim = UDim2.new(1, 0, 0, ctx.size(68)), order = order, name = "Item_" .. item.id })
		local btnW = ctx.size(140)
		local equippedKey = ShopModel.isEquipped(row, item.id)
		-- Icône 3D de l'emplacement avec liseré de rareté (absente ou en échec : le nom seul, comme avant).
		local rgb = SlotIconModel.rarityRgb(item.rarity)
		local iconSide = ctx.px(46)
		local iconFrame = W.slotIcon(ctx, line, SlotIconModel.slotIconId(row.slot, item.id, State.discipline), {
			size = iconSide,
			rarityColor = Color3.fromRGB(rgb[1], rgb[2], rgb[3]),
			position = UDim2.new(0, 0, 0.5, 0),
			anchor = Vector2.new(0, 0.5),
			name = "SlotIcon",
		})
		local textX = if iconFrame then iconSide + 8 else 0
		local textW = UDim2.new(1, -(btnW + 8 + textX), 0.5, 0)
		W.label(ctx, line, {
			text = ShopModel.displayName(item, ctx.t),
			size = 19,
			bold = true,
			dark = true,
			sizeUDim = textW,
			position = UDim2.fromOffset(textX, 0),
			name = "Name",
		})
		local status2 = W.frame(line, { Size = textW, Position = UDim2.new(0, textX, 0.5, 0), Name = "State" })
		if equippedKey then
			local side = ctx.px(20)
			W.icon(status2, "icon_check", { size = side, position = UDim2.new(0, 0, 0.5, 0), anchor = Vector2.new(0, 0.5), color = EQUIPPED_COLOR, name = "EquippedIcon" })
			local tag = W.label(ctx, status2, {
				text = ctx.t("ui.equip.equipped.tag"),
				size = 16,
				bold = true,
				dark = true,
				sizeUDim = UDim2.new(1, -(side + 6), 1, 0),
				position = UDim2.fromOffset(side + 6, 0),
				name = "EquippedTag",
			})
			tag.TextColor3 = EQUIPPED_COLOR
		else
			W.label(ctx, status2, {
				text = ctx.t("rarity." .. item.rarity),
				size = 15,
				dark = true,
				name = "Rarity",
				sizeUDim = UDim2.fromScale(1, 1),
			})
		end
		W.button(ctx, line, {
			text = if equippedKey then ctx.t("ui.equip.unequip.btn") else ctx.t("ui.equip.equip.btn"),
			kind = if equippedKey then "flat" else "gold",
			icon = if equippedKey then nil else "icon_check",
			disabled = busy,
			sizeUDim = UDim2.new(0, btnW, 1, 0),
			position = UDim2.new(1, -btnW, 0, 0),
			name = "Toggle_" .. item.id,
			onClick = function()
				if equippedKey then
					call("UnequipSlot", equippedKey)
				else
					call("EquipItem", item.id, ShopModel.equipKey(row, item.id))
				end
			end,
		})
	end

	draw = function()
		if not alive then
			return
		end
		local restore = keepFocus(root, list)
		clear(stateHost)
		clear(list)
		if barDiscipline ~= State.discipline then
			buildSlotBar()
		end
		paintBars()
		if status == "loading" then
			showState("loading", ctx.t("ui.common.loading.body"))
			return
		elseif status == "error" then
			showState("error", ctx.t("ui.equip.error.body"), loadProfile)
			return
		end
		list.Visible = true
		local rows = ShopModel.equipment(Items, State.inventory, State.equipped, State.discipline)
		local shownRows = {}
		for _, row in rows do
			if selectedSlot == nil or row.slot == selectedSlot then
				table.insert(shownRows, row)
			end
		end
		if #shownRows == 0 then
			showState("empty", ctx.t(if selectedSlot then "ui.equip.slot_empty.body" else "ui.equip.empty.body"))
			restore()
			return
		end
		local order = 0
		for _, row in shownRows do
			order += 1
			W.label(ctx, list, { text = W.upper(ctx.t("slot." .. row.slot)), style = "section", height = 30, order = order, name = "Section_" .. row.slot })
			for _, item in row.owned do
				order += 1
				itemCard(row, item, order)
			end
		end
		restore()
	end

	buildSlotBar()
	draw()
	local conn = State.changed:connect(function(kind)
		if kind == "profile" then
			status = "ready"
			draw()
		elseif kind == "inventory" or kind == "discipline" then
			draw()
		end
	end)
	return function()
		alive = false
		conn.disconnect()
		root:Destroy()
	end
end

return EquipmentScreen
