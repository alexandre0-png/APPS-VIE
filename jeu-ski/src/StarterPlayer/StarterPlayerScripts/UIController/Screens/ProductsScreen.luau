-- Screens/ProductsScreen : onglet « Premium » de la Boutique (5 produits Robux). Le prix affiché (« R$ n ») est celui que
-- CE joueur paiera (PriceModel : GetProductInfoAsync côté client, prix régionaux) ; repli : Config/Products ; le client n'envoie que PromptPurchase(kind, clé) quand la machine d'états
-- (ProductsFlow / ProductsModel.step) renvoie l'action « prompt » ; le serveur valide, encaisse et accorde.
-- Rien n'est vendu qui touche la vitesse ou la puissance. États : chargement, erreur + Réessayer, vide ; l'invite d'achat Roblox
-- est native (aucune fenêtre du jeu n'est ouverte par-dessus). L'état des achats vit au niveau du module (survit aux redessins).
local GuiService = game:GetService("GuiService")
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Items = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Items"))
local Products = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Products"))
local Shop = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Shop"))
local PreviewModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("PreviewModel"))
local PriceModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("PriceModel"))
local ProductsFlow = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("ProductsFlow"))
local HistoryModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("HistoryModel"))
local Locale = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Locale"))
local ProductsModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("ProductsModel"))
local ShopModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("ShopModel"))
local PoleGrip = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PoleGrip")) :: any
local Net = require(script.Parent.Parent.Net)
local State = require(script.Parent.Parent.State)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local ProductsScreen = {}

local S = ProductsModel.State
local LOAD_TIMEOUT = 8 -- secondes avant « Réessayer » si ProductsState ne répond pas
local TICK = 0.25 -- pas de l'horloge des délais (90 s) et de la fin de célébration
local ICON_OF = {
	station_vip = "icon_crown",
	double_progress = "icon_bolt",
	season_pass_premium = "icon_trophy",
	starter = "icon_bag",
	mountain = "icon_board",
}

----------------------------------------------------------------------------------------------------
-- État du module : un seul flux d'achats pour toute la session (les résultats serveur peuvent arriver écran fermé).
local flow = ProductsFlow.new(ProductsModel, ProductsModel.rows(Products, Items, {}), { now = os.clock })
local rowsByKey = {}
for _, row in flow.rows do
	rowsByKey[row.key] = row
end
-- Prix réels de ce joueur (cache de session) : lus à l'ouverture de l'écran, sans jamais bloquer l'affichage.
local prices = PriceModel.new({
	fetch = function(id: number, kind: string)
		return MarketplaceService:GetProductInfoAsync(id, if kind == "gamepass" then Enum.InfoType.GamePass else Enum.InfoType.Product)
	end,
	spawn = task.spawn,
	delay = task.delay,
	now = os.clock,
})
local view: { onChange: (string, string, string?) -> (), onPrice: (string) -> () }? = nil -- écran affiché, s'il y en a un
local lastCtx = nil
local lastToast: ((string, boolean?) -> any)? = nil
local fireRemote: ((string, ...any) -> boolean)? = nil
local listening = false

local function definitionOf(key: string)
	return Products.GamePasses[key] or Products.Bundles[key] or Products.DevProducts[key]
end

prices.onChange = function(key: string)
	if view then
		view.onPrice(key)
	end
end

flow:setHooks({
	now = os.clock,
	prompt = function(kind: string, key: string): boolean
		return fireRemote ~= nil and fireRemote("PromptPurchase", kind, key) == true
	end,
	changed = function(key: string, new: string, old: string?)
		if view then
			view.onChange(key, new, old)
		elseif new == S.SUCCESS and lastCtx and lastToast then
			lastToast(lastCtx.t("shop.robux.success")) -- achat confirmé écran fermé : le joueur est prévenu
		end
	end,
})

local function ensureListening()
	if listening then
		return
	end
	listening = true
	Net.listen("PurchaseResult", function(kind, key, status, itemIds)
		flow:result(kind, key, status, itemIds)
	end)
end

-- Mémorise le bouton sélectionné à la manette dans `root` et le rend après un redessin (par nom).
local function keepFocus(root: Instance): () -> ()
	local sel = GuiService.SelectedObject
	local name = if sel and sel:IsDescendantOf(root) then sel.Name else nil
	if not name then
		return function() end
	end
	return function()
		local target = root:FindFirstChild(name, true)
		if target and target:IsA("GuiButton") and target.Selectable then
			GuiService.SelectedObject = target
		end
	end
end

local function clear(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

----------------------------------------------------------------------------------------------------
-- Aperçu sur le personnage : clone du personnage local dans un ViewportFrame. Rien n'est acheté ni équipé.
-- Retourne (cleanup, aOffertUnPersonnage). Pas de personnage (mort, pas encore apparu) : nil.
local function buildViewport(host: Instance, ctx): (() -> ())?
	local character = Players.LocalPlayer.Character
	if not (character and character:FindFirstChild("HumanoidRootPart")) then
		return nil
	end
	local was = character.Archivable
	character.Archivable = true
	local okClone, clone = pcall(function()
		return character:Clone()
	end)
	character.Archivable = was
	if not okClone or not clone then
		return nil
	end
	local root = clone:FindFirstChild("HumanoidRootPart")
	if not (root and root:IsA("BasePart")) then
		clone:Destroy()
		return nil
	end
	for _, d in clone:GetDescendants() do
		if d:IsA("LuaSourceContainer") then
			d:Destroy() -- aucun script du personnage ne tourne dans l'aperçu
		elseif d:IsA("Weld") and typeof(d:GetAttribute(PoleGrip.RestAttribute)) == "CFrame" then
			d.C0 = d:GetAttribute(PoleGrip.RestAttribute) -- bâton : tenue fixe, faite pour la pose de l'aperçu
		end
	end
	local humanoid = clone:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	root.Anchored = true

	local cfg = Shop.Preview
	local frame = W.create("ViewportFrame", {
		Name = "PreviewViewport",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.p.textDark,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Ambient = Color3.fromRGB(190, 200, 215),
		LightColor = Color3.fromRGB(255, 255, 255),
		LightDirection = Vector3.new(-1, -1, -1),
	}, host)
	W.corner(frame, 14)
	local world = W.create("WorldModel", {}, frame)
	clone:PivotTo(CFrame.new(0, 0, 0))
	clone.Parent = world
	local camera = W.create("Camera", {
		FieldOfView = cfg.fov,
		CFrame = CFrame.lookAt(Vector3.new(0, cfg.cameraHeight, -cfg.cameraDistance), Vector3.new(0, 0, 0)),
	}, frame)
	frame.CurrentCamera = camera

	-- Pose de repos (clip ski_idle) sur le clone : AnimBinding écrit les Motor6D du clone, jamais ceux du vrai personnage.
	-- Sans clips, R6 ou rig incomplet : le clone reste en pose neutre. Rendu dans un ViewportFrame : NON vérifié hors Studio.
	local posePreview: ((number) -> ())? = nil
	do
		local anim = script.Parent.Parent.Parent:FindFirstChild("Anim")
		local okMod, binding = pcall(function()
			return if anim then require(anim:WaitForChild("AnimBinding", 5) :: ModuleScript) else nil
		end)
		local okKit, Kit = pcall(function()
			return require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimKit"))
		end)
		local okGraphs, Graphs = pcall(function()
			return require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("AnimGraphs"))
		end)
		local bind = if okMod and okKit and okGraphs and binding then (binding :: any).new(clone) else nil
		if bind then
			local ctl = (Kit :: any).newController((Graphs :: any).preview, (binding :: any).getClip)
			local pose = (Kit :: any).newPose()
			ctl:play("idle")
			posePreview = function(dt: number)
				ctl:update(dt, pose)
				bind:write(pose)
			end
			posePreview(0)
		end
	end

	local connection: RBXScriptConnection? = nil
	if not ctx.reduceMotion() then
		local angle = 0
		local speed = math.rad(cfg.turntableDegPerSecond)
		connection = RunService.RenderStepped:Connect(function(dt: number)
			angle = (angle + speed * dt) % (math.pi * 2)
			clone:PivotTo(CFrame.new(0, 0, 0) * CFrame.Angles(0, angle, 0))
			if posePreview then
				posePreview(dt)
			end
		end)
	end
	return function()
		if connection then
			connection:Disconnect()
			connection = nil
		end
		frame:Destroy() -- détruit aussi le clone et la caméra
	end
end

----------------------------------------------------------------------------------------------------
-- container : zone de contenu de l'onglet ; env : { toast(text, isError?), fire(name, ...) -> boolean }
function ProductsScreen.render(container: Instance, ctx, env)
	ensureListening()
	lastCtx = ctx
	lastToast = env and env.toast
	fireRemote = env and env.fire

	local root = W.frame(container, { Size = UDim2.fromScale(1, 1), Name = "Products" })
	local pad = ctx.px(10)
	local gap = ctx.px(6)
	W.padding(root, pad)
	W.list(root, true, gap)

	local hintH = ctx.px(34)
	W.label(ctx, root, { text = ctx.t("ui.products.fair.hint"), size = 15, sizeUDim = UDim2.new(1, 0, 0, hintH), order = 1, name = "Hint" })
	local used = hintH + gap + pad * 2
	local area = W.frame(root, { Size = UDim2.new(1, 0, 1, -used), LayoutOrder = 2, Name = "ListArea" })
	local list = W.scroll(area, { name = "ProductList" })
	W.list(list, true, gap)
	local stateHost = W.frame(area, { Size = UDim2.fromScale(1, 1), Name = "StateHost", ZIndex = 5 })
	local overlay = W.frame(env and env.windowHost or area, { Size = UDim2.fromScale(1, 1), Name = "PreviewHost", ZIndex = 10, Visible = false, Active = true })

	local alive = true
	local status = "loading" -- "loading" | "ready" | "error"
	local loadToken: {}? = nil
	local cards: { [string]: { root: Frame, actions: Frame, pop: UIScale? } } = {}
	local equipping: { [string]: boolean } = {}
	local liveTweens: { [Tween]: boolean } = {}
	local closePreview: (() -> ())? = nil
	local draw, paintCard

	local function playTween(inst: Instance, seconds: number, style: Enum.EasingStyle, dir: Enum.EasingDirection, goal): Tween
		local tween = TweenService:Create(inst, TweenInfo.new(seconds, style, dir), goal)
		liveTweens[tween] = true
		tween.Completed:Connect(function()
			liveTweens[tween] = nil
		end)
		tween:Play()
		return tween
	end

	local function toast(message: string, isError: boolean?)
		if env and env.toast then
			env.toast(message, isError)
		end
	end

	-- Cartes -------------------------------------------------------------------------------------
	local function equipPlanFor(key: string)
		return ProductsFlow.equipPlan(Items, flow:grantedItems(key), State.equipped, State.discipline)
	end

	local function equipNow(key: string)
		if equipping[key] then
			return
		end
		local plan = equipPlanFor(key)
		if #plan == 0 then
			return
		end
		equipping[key] = true
		paintCard(key)
		task.spawn(function()
			local allOk = true
			for _, step in plan do
				local ok, result = Net.invoke("EquipItem", step.id, step.key)
				if not (ok and type(result) == "table" and result.ok == true) then
					allOk = false
					break
				end
			end
			equipping[key] = nil
			if alive then
				paintCard(key)
			end
			if allOk then
				toast(ctx.t("ui.products.equipped.label"))
			else
				ctx.sound("ui_erreur")
				toast(ctx.t("ui.common.error.body"), true)
			end
		end)
	end

	local function spinIcon(btn: Instance)
		local content = btn:FindFirstChild("Content")
		local icon = content and content:FindFirstChild("Icon")
		if icon and icon:IsA("ImageLabel") and not ctx.reduceMotion() then
			local tween = TweenService:Create(icon, TweenInfo.new(1.2, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1), { Rotation = 360 })
			tween:Play()
			icon.Destroying:Connect(function()
				tween:Cancel()
			end)
		end
	end

	local openPreview

	paintCard = function(key: string)
		local card = cards[key]
		if not (card and alive) then
			return
		end
		local row = rowsByKey[key]
		local st = flow:get(key) or S.UNAVAILABLE
		local b = ProductsModel.button(st)
		local restore = keepFocus(card.root)
		clear(card.actions)

		if b.errorKey then
			W.label(ctx, card.actions, {
				text = ctx.t(b.errorKey),
				size = 15,
				bold = true,
				dark = true,
				sizeUDim = UDim2.new(1, 0, 0, ctx.px(40)),
				order = 1,
				name = "ErrorText",
			})
		end

		local btnRow = W.frame(card.actions, { Size = UDim2.new(1, 0, 0, ctx.size(48)), LayoutOrder = 2, Name = "ButtonRow" })
		local layout = W.list(btnRow, false, gap)
		layout.HorizontalFlex = Enum.UIFlexAlignment.Fill
		local hasTry = row.canPreview
		local mainShare = if hasTry then 0.62 else 1
		if hasTry then
			W.button(ctx, btnRow, {
				text = ctx.t("shop.robux.try"),
				kind = "flat",
				icon = "icon_star",
				sizeUDim = UDim2.new(1 - mainShare, -gap, 1, 0),
				order = 1,
				name = "Try_" .. key,
				onClick = function()
					openPreview(key)
				end,
			})
		end
		-- Une seule fenêtre d'achat à la fois : les autres boutons sont grisés tant qu'une fenêtre est ouverte.
		local busy = flow:busyKey()
		local blocked = busy ~= nil and busy ~= key
		local clickable = b.enabled and not blocked
		local icon = if b.spinner then "icon_snowflake" elseif st == S.OWNED then "icon_check" elseif st == S.SUCCESS then "icon_star" else nil
		local main = W.button(ctx, btnRow, {
			text = ctx.t(b.textKey),
			kind = if b.enabled then "gold" else "flat",
			icon = icon,
			disabled = not clickable,
			size = 18,
			sizeUDim = UDim2.new(mainShare, -gap, 1, 0),
			order = 2,
			name = "Buy_" .. key,
			onClick = function()
				local accepted, why = flow:click(key)
				if not accepted and why == "not_sent" then
					ctx.sound("ui_erreur")
				end
			end,
		})
		if b.spinner then
			spinIcon(main)
		end

		-- « Équiper maintenant » : cosmétiques accordés pas encore équipés (après granted).
		if (st == S.SUCCESS or st == S.OWNED) and #equipPlanFor(key) > 0 then
			local equipRow = W.frame(card.actions, { Size = UDim2.new(1, 0, 0, ctx.size(48)), LayoutOrder = 3, Name = "EquipRow" })
			W.button(ctx, equipRow, {
				text = ctx.t("shop.robux.equip"),
				kind = "gold",
				icon = "icon_check",
				size = 18,
				disabled = equipping[key] == true,
				sizeUDim = UDim2.fromScale(1, 1),
				name = "Equip_" .. key,
				onClick = function()
					equipNow(key)
				end,
			})
		end
		restore()
	end

	local function celebrate(key: string)
		local card = cards[key]
		if not card or ctx.reduceMotion() then
			return
		end
		local pop = card.pop
		if not pop then
			pop = W.create("UIScale", { Name = "Pop", Scale = 1 }, card.root)
			card.pop = pop
		end
		local up = playTween(pop, ProductsFlow.CelebrateSeconds * 0.5, Enum.EasingStyle.Back, Enum.EasingDirection.Out, { Scale = 1.04 })
		up.Completed:Connect(function()
			if alive and pop.Parent then
				playTween(pop, ProductsFlow.CelebrateSeconds * 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.In, { Scale = 1 })
			end
		end)
		-- Éclat : étoile qui grossit en s'effaçant au centre de la carte.
		local burst = W.icon(card.root, "icon_star", {
			size = ctx.px(48),
			position = UDim2.fromScale(0.5, 0.5),
			anchor = Vector2.new(0.5, 0.5),
			name = "Burst",
			z = 30,
		})
		local fade = playTween(burst, ProductsFlow.CelebrateSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, { Size = UDim2.fromOffset(ctx.px(140), ctx.px(140)), ImageTransparency = 1 })
		fade.Completed:Connect(function()
			burst:Destroy()
		end)
	end

	local function buildCard(row, index: number)
		local panel, body = W.card(ctx, list, { sizeUDim = UDim2.new(1, 0, 0, ctx.size(200)), order = index, name = "Product_" .. row.key })
		local column = W.frame(body, { Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, Name = "Column" })
		W.list(column, true, gap)

		-- En-tête : pastille d'icône (repli lisible si l'image n'est pas téléversée), nom, prix exact.
		local tile = ctx.size(64)
		local header = W.frame(column, { Size = UDim2.new(1, 0, 0, tile), LayoutOrder = 1, Name = "Header" })
		local badge = W.frame(header, {
			Size = UDim2.fromOffset(tile, tile),
			BackgroundColor3 = Theme.p.gold,
			BackgroundTransparency = 0,
			Name = "IconBadge",
		})
		W.corner(badge, math.floor(tile / 4))
		W.icon(badge, ICON_OF[row.key] or "icon_snowflake", {
			size = math.floor(tile * 0.7),
			position = UDim2.fromScale(0.5, 0.5),
			anchor = Vector2.new(0.5, 0.5),
			name = "FallbackIcon",
			z = 2,
		})
		local image = ProductsFlow.iconImage(row.iconAsset)
		if image then
			-- Posée par-dessus la pastille : si l'image ne charge pas, la pastille reste visible.
			local art = W.create("ImageLabel", {
				Name = "Art",
				BackgroundTransparency = 1,
				BorderSizePixel = 0,
				Image = image,
				ScaleType = Enum.ScaleType.Fit,
				Size = UDim2.fromScale(1, 1),
				ZIndex = 4,
			}, badge)
			W.corner(art, math.floor(tile / 4))
		end
		local textX = tile + gap * 2
		W.label(ctx, header, {
			text = ctx.t(row.nameKey),
			size = 20,
			title = true,
			dark = true,
			sizeUDim = UDim2.new(1, -textX, 0.55, 0),
			position = UDim2.fromOffset(textX, 0),
			name = "Name",
		})
		local priceLabel = W.label(ctx, header, {
			text = prices:label(row.key, row.robux), -- prix réel de ce joueur ; « R$ … » pendant la lecture
			size = 22,
			style = "price",
			sizeUDim = UDim2.new(1, -textX, 0.45, 0),
			position = UDim2.new(0, textX, 0.55, 0),
			name = "Price",
		})

		W.label(ctx, column, {
			text = ctx.t(row.descKey),
			size = 15,
			dark = true,
			sizeUDim = UDim2.new(1, 0, 0, ctx.px(74)),
			order = 2,
			name = "Description",
		})

		-- Saison du Season Pass : nom de la saison et date de fin annoncée (aucun compte à rebours sans fin annoncée), ou vente terminée.
		if row.seasonEnding or row.seasonEndsAt or row.seasonNameKey then
			local parts = {}
			if row.seasonNameKey and Locale.Strings[row.seasonNameKey] then
				table.insert(parts, ctx.t(row.seasonNameKey))
			end
			if row.seasonEnding then
				table.insert(parts, ctx.t("ui.products.season_closed.label"))
			elseif row.seasonEndsAt then
				table.insert(parts, ctx.t("ui.products.season_until.label", { date = HistoryModel.formatDate(row.seasonEndsAt) }))
			end
			if #parts > 0 then
				W.label(ctx, column, {
					text = table.concat(parts, " · "),
					style = "caption",
					dark = true,
					size = 15,
					sizeUDim = UDim2.new(1, 0, 0, ctx.px(22)),
					order = 2,
					name = "Season",
				})
			end
		end

		-- Contenu cosmétique du produit (deux colonnes), avant l'achat.
		if #row.contents > 0 then
			W.label(ctx, column, {
				text = ctx.t("shop.robux.contents"),
				size = 16,
				bold = true,
				dark = true,
				sizeUDim = UDim2.new(1, 0, 0, ctx.px(22)),
				order = 3,
				name = "ContentsTitle",
			})
			local rows = math.ceil(#row.contents / 2)
			local cellH = ctx.px(26)
			local grid = W.frame(column, { Size = UDim2.new(1, 0, 0, rows * cellH + (rows - 1) * ctx.px(2)), LayoutOrder = 4, Name = "Contents" })
			W.create("UIGridLayout", {
				CellSize = UDim2.new(0.5, -ctx.px(3), 0, cellH),
				CellPadding = UDim2.fromOffset(ctx.px(6), ctx.px(2)),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}, grid)
			for i, c in row.contents do
				local cell = W.frame(grid, { LayoutOrder = i, Name = "Item_" .. c.id })
				local ico = ctx.px(20)
				W.icon(cell, "icon_snowflake", { size = ico, position = UDim2.new(0, 0, 0.5, 0), anchor = Vector2.new(0, 0.5), color = Theme.p.textDark })
				W.label(ctx, cell, {
					text = ShopModel.displayName(Items.byId(c.id), ctx.t),
					size = 15,
					dark = true,
					sizeUDim = UDim2.new(1, -(ico + 6), 1, 0),
					position = UDim2.fromOffset(ico + 6, 0),
					name = "ItemName",
				})
			end
		end

		local actions = W.frame(column, {
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			LayoutOrder = 5,
			Name = "Actions",
		})
		W.list(actions, true, gap)
		cards[row.key] = { root = panel, actions = actions, price = priceLabel }

		-- La carte épouse la hauteur de son contenu (colonne automatique) + marges du panneau.
		local extra = ctx.px(34)
		local function fit()
			local h = column.AbsoluteSize.Y + extra
			if math.abs(panel.Size.Y.Offset - h) > 1 then
				panel.Size = UDim2.new(1, 0, 0, h)
			end
		end
		column:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
		fit()
		paintCard(row.key)
	end

	-- Aperçu --------------------------------------------------------------------------------------
	openPreview = function(key: string)
		if closePreview then
			return
		end
		local row = rowsByKey[key]
		local def = definitionOf(key)
		if not (row and def) then
			return
		end
		local composed = PreviewModel.compose(Items, Shop, State.equipped, PreviewModel.itemsOfProduct(def), State.discipline)
		local triedNames, otherDiscipline = {}, 0
		for _, id in composed.applied do
			table.insert(triedNames, ShopModel.displayName(Items.byId(id), ctx.t))
		end
		for _, skipped in composed.skipped do
			if skipped.reason == "other_discipline" then
				otherDiscipline += 1
			end
		end
		local tried = {}
		for _, id in composed.applied do
			tried[id] = true
		end
		local worn = 0
		for _, id in composed.loadout do
			if not tried[id] then
				worn += 1
			end
		end

		list.Visible = false
		overlay.Visible = true
		local panel, body = W.panel(ctx, overlay, { variant = "dark", sizeUDim = UDim2.fromScale(1, 1), name = "PreviewPanel" })
		local titleH = ctx.px(34)
		local textH = ctx.px(40)
		local closeH = ctx.size(48)
		-- Téléphone couché : personnage à gauche sur toute la hauteur ; à droite, les textes défilent au-dessus de « Fermer », toujours visible.
		local short = ctx.profile.short == true
		local column, info = body, body
		if short then
			column = W.frame(body, { Size = UDim2.new(0.58, -gap, 1, 0), Position = UDim2.new(0.42, gap, 0, 0), Name = "Texts" })
			info = W.scroll(column, { sizeUDim = UDim2.new(1, 0, 1, -(closeH + gap)), name = "PreviewTexts" })
			W.list(info, true, gap)
		else
			W.list(body, true, gap)
		end
		local fixed = titleH + textH * 2 + ctx.px(30) + closeH + gap * 5
		local titleLabel = W.label(ctx, info, {
			text = ctx.t("ui.products.preview.title") .. " : " .. ctx.t(row.nameKey),
			style = "heading",
			sizeUDim = UDim2.new(1, 0, 0, titleH),
			order = 1,
			name = "PreviewTitle",
		})
		if short then
			titleLabel.Size = UDim2.new(1, 0, 0, titleH * 2) -- colonne étroite : deux lignes
		end
		local vpHost = W.frame(body, { Size = if short then UDim2.fromScale(0.42, 1) else UDim2.new(1, 0, 1, -fixed), LayoutOrder = 2, Name = "ViewportHost" })
		local destroyViewport = buildViewport(vpHost, ctx)
		if not destroyViewport then
			W.stateView(ctx, vpHost, { kind = "empty", text = ctx.t("ui.products.preview.nochar.body") }) -- repli : pas de personnage
		end
		local lines = {}
		if #triedNames > 0 then
			table.insert(lines, ctx.t("ui.products.preview.tried.label", { names = table.concat(triedNames, ", ") }))
		end
		if worn > 0 then
			table.insert(lines, ctx.t("ui.products.preview.worn.label", { n = worn }))
		end
		W.label(ctx, info, {
			text = table.concat(lines, "  |  "),
			size = 16,
			bold = true,
			sizeUDim = UDim2.new(1, 0, 0, if short then ctx.px(130) else textH),
			order = 3,
			name = "PreviewWorn",
		})
		local notes = { ctx.t("ui.products.preview.model.hint") }
		if otherDiscipline > 0 then
			table.insert(notes, ctx.t("ui.products.preview.skip.hint", { n = otherDiscipline }))
		end
		table.insert(notes, ctx.t("ui.products.preview.hint"))
		W.label(ctx, info, {
			text = table.concat(notes, " "),
			size = 14,
			sizeUDim = UDim2.new(1, 0, 0, if short then ctx.px(190) else textH + ctx.px(30)),
			order = 4,
			name = "PreviewHint",
		})
		local function close()
			if not closePreview then
				return
			end
			closePreview = nil
			if destroyViewport then
				destroyViewport()
			end
			panel:Destroy()
			overlay.Visible = false
			list.Visible = true
			local back = list:FindFirstChild("Try_" .. key, true)
			if back and back:IsA("GuiButton") and back.Selectable then
				GuiService.SelectedObject = back
			end
		end
		closePreview = close
		local closeBtn = W.button(ctx, column, {
			text = ctx.t("ui.common.close.btn"),
			kind = "flat",
			icon = "icon_close",
			sizeUDim = UDim2.new(1, 0, 0, closeH),
			position = if short then UDim2.new(0, 0, 1, -closeH) else nil,
			order = 5,
			name = "ClosePreview",
			onClick = close,
		})
		GuiService.SelectedObject = closeBtn
	end

	-- Chargement : ProductsState (possession serveur) ----------------------------------------------
	local function showState(kind: string, text: string, onRetry: (() -> ())?)
		clear(stateHost)
		list.Visible = false
		W.stateView(ctx, stateHost, { kind = kind, text = text, retryText = ctx.t("ui.common.retry.btn"), onRetry = onRetry })
	end

	local load
	draw = function()
		if not alive then
			return
		end
		clear(stateHost)
		if status == "loading" then
			showState("loading", ctx.t("ui.common.loading.body"))
			return
		elseif status == "error" then
			showState("error", ctx.t("ui.products.error.body"), load)
			return
		end
		if closePreview then
			return
		end
		clear(list)
		cards = {}
		list.Visible = true
		if #flow.rows == 0 then
			showState("empty", ctx.t("ui.products.empty.body"))
			return
		end
		for i, row in flow.rows do
			buildCard(row, i)
		end
	end

	load = function()
		status = "loading"
		local token = {}
		loadToken = token
		draw()
		task.spawn(function()
			local ok, result = Net.invoke("ProductsState")
			if not alive or loadToken ~= token then
				return
			end
			if ok and type(result) == "table" then
				status = "ready"
				flow:syncOwned(if type(result.owned) == "table" then result.owned else {})
				-- produits bloqués et saison (Season Pass hors vente) : mêmes lignes, champs d'affichage mis à jour sur place
				local fresh = ProductsModel.rows(
					Products,
					Items,
					if type(result.owned) == "table" then result.owned else {},
					if type(result.blocked) == "table" then result.blocked else nil,
					if type(result.season) == "table" then result.season else nil
				)
				for _, row in fresh do
					local current = rowsByKey[row.key]
					if current then
						current.onSale = row.onSale
						current.seasonNameKey = row.seasonNameKey
						current.seasonEndsAt = row.seasonEndsAt
						current.seasonEnding = row.seasonEnding
					end
				end
				flow:syncSale() -- « Acheter » <-> « Indisponible » : les boutons suivent la mise en vente annoncée par le serveur
			else
				status = "error"
			end
			draw()
		end)
		task.delay(LOAD_TIMEOUT, function()
			if alive and loadToken == token and status == "loading" then
				loadToken = nil -- une réponse tardive est ignorée : « Réessayer » relance proprement
				status = "error"
				draw()
			end
		end)
	end

	-- Raccord avec le flux d'achats ---------------------------------------------------------------
	local myView = {
		onPrice = function(key: string)
			local card = cards[key]
			local row = rowsByKey[key]
			if alive and card and card.price and row then
				card.price.Text = prices:label(key, row.robux)
			end
		end,
		onChange = function(key: string, new: string, old: string?)
			if not alive or status ~= "ready" then
				return
			end
			if new == S.FAILED then
				ctx.sound("ui_erreur")
			elseif new == S.SUCCESS then
				toast(ctx.t("shop.robux.success"))
				celebrate(key)
			end
			-- Un changement d'état modifie aussi les boutons des autres produits (une seule fenêtre à la fois).
			if new == S.LOADING or old == S.LOADING then
				for k in cards do
					paintCard(k)
				end
			else
				paintCard(key)
			end
		end,
	}
	view = myView
	prices:request(flow.rows)
	local conn = State.changed:connect(function(kind)
		if status ~= "ready" then
			return
		end
		if kind == "inventory" or kind == "profile" or kind == "discipline" then
			for k in cards do
				paintCard(k) -- « Équiper maintenant » disparaît une fois les objets équipés
			end
		end
	end)

	flow:tick(os.clock()) -- délais écoulés pendant que l'écran était fermé
	task.spawn(function()
		while alive do
			task.wait(TICK)
			if alive then
				flow:tick(os.clock())
			end
		end
	end)
	load()

	return function()
		alive = false
		loadToken = nil
		conn.disconnect()
		if closePreview then
			closePreview()
		end
		for tween in liveTweens do
			tween:Cancel()
		end
		table.clear(liveTweens)
		if view == myView then
			view = nil
		end
		overlay:Destroy() -- posé hors de `root` quand la fenêtre couvre toute la boutique
		root:Destroy()
	end
end

return ProductsScreen
