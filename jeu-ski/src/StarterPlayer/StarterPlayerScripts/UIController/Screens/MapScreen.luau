-- Screens/MapScreen : carte plein écran (PAS de minimap) : pistes par difficulté, remontées, points d'intérêt, zones découvertes.
-- Sélection au pointeur/tactile (canvas) ou via la liste (manette, clavier). Les zones non découvertes sont voilées.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local DiscoveriesModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("DiscoveriesModel"))
local Locale = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Locale"))
local MapLayout = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("MapLayout"))
local TracksConfig = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Tracks"))
local UI = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("UI"))
local MapModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("MapModel"))
local Net = require(script.Parent.Parent.Net)
local State = require(script.Parent.Parent.State)
local Theme = require(script.Parent.Parent.Theme)
local W = require(script.Parent.Parent.Widgets)

local MapScreen = {}
local EMPTY_MODEL = { runs = {}, lifts = {}, pois = {}, zones = {}, discoveredCount = 0, zoneCount = 0 }
-- Pistes exposées : les pistes de développement ne sont listées qu'en Studio.
local Tracks = { List = TracksConfig.list(workspace:GetAttribute("DevTracks") == true) }
local c = Theme.c
local GO_COOLDOWN = 8 -- secondes entre deux « Aller au départ » (même délai que l'anti-rebond de l'envoi, UIController.DEBOUNCE)
local HIT_RADIUS_TOUCH = 22 -- px : zone utile de 44 px autour d'un point ou d'un tracé, au doigt
local HIT_RADIUS_POINTER = 12
local goUntil = 0 -- module : le délai survit à la fermeture de la carte (rouvrir ne rend pas le bouton actif mais sans effet)

local function segment(parent: Instance, canvasSize: Vector2, a: { number }, b: { number }, thickness: number, color: Color3, z: number)
	local ax, ay = a[1] * canvasSize.X, a[2] * canvasSize.Y
	local bx, by = b[1] * canvasSize.X, b[2] * canvasSize.Y
	local dx, dy = bx - ax, by - ay
	local len = math.sqrt(dx * dx + dy * dy)
	W.create("Frame", {
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset((ax + bx) / 2, (ay + by) / 2),
		Size = UDim2.fromOffset(len + thickness, thickness),
		Rotation = math.deg(math.atan2(dy, dx)),
		ZIndex = z,
	}, parent)
end

-- env : { onShown(), goToStart(trackId) -> boolean (envoi au serveur) } (le contrôleur y branche le tutoriel « open_map »).
function MapScreen.render(container: Instance, ctx, env)
	local root = W.frame(container, { Size = UDim2.fromScale(1, 1), Name = "Map" })
	W.padding(root, ctx.px(10))
	-- Empilé seulement en portrait. Téléphone couché (short) : la carte prend toute la hauteur à gauche, les onglets passent à droite.
	local stacked = ctx.profile.compact and not ctx.profile.landscape
	local short = ctx.profile.short == true
	local mapFrac = if short then 0.52 else 0.62
	local alive = true

	-- Onglets Carte / Carnet : le dessin de la carte (zone « MapArea ») reste inchangé ; le carnet occupe la même zone.
	local tabsH = ctx.size(46)
	local areaTop = tabsH + ctx.px(8)
	local mapArea = W.frame(root, {
		Size = if short then UDim2.fromScale(1, 1) else UDim2.new(1, 0, 1, -areaTop),
		Position = UDim2.new(0, 0, 0, if short then 0 else areaTop),
		Name = "MapArea",
	})
	local bookArea = W.frame(root, {
		Size = if short then UDim2.new(mapFrac, -6, 1, 0) else UDim2.new(1, 0, 1, -areaTop),
		Position = UDim2.new(0, 0, 0, if short then 0 else areaTop),
		Name = "BookArea",
		Visible = false,
	})
	local showTab

	local canvasHolder = W.frame(mapArea, {
		Size = if stacked then UDim2.new(1, 0, 0.5, -4) else UDim2.new(mapFrac, -6, 1, 0),
		Name = "CanvasHolder",
	})
	-- Cadre de glace autour de la carte (habillage seul : le dessin de la carte est inchangé).
	local _, frameBody = W.panel(ctx, canvasHolder, { variant = "ice", name = "MapFrame" })
	local canvas = W.frame(frameBody, {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = c.Panel,
		Name = "Canvas",
		ClipsDescendants = true,
		Active = true,
	})
	W.corner(canvas, 10)
	W.create("UIAspectRatioConstraint", { AspectRatio = 1.6, AspectType = Enum.AspectType.FitWithinMaxSize }, canvas)
	canvas.AnchorPoint = Vector2.new(0.5, 0.5)
	canvas.Position = UDim2.fromScale(0.5, 0.5)

	local side = W.frame(mapArea, {
		Size = if stacked then UDim2.new(1, 0, 0.5, -4) else UDim2.new(1 - mapFrac, -6, 1, if short then -areaTop else 0),
		Position = if stacked then UDim2.new(0, 0, 0.5, 4) else UDim2.new(mapFrac, 6, 0, if short then areaTop else 0),
		Name = "Side",
	})
	local sideScroll = W.scroll(side, { name = "SideScroll" })
	W.list(sideScroll, true, ctx.px(6))

	-- Lecture protégée : une configuration de carte invalide donne un état d'erreur avec « Réessayer », jamais un écran blanc.
	local loadFailed = false
	local function buildModel()
		local ok, built = pcall(MapModel.build, Tracks, MapLayout, UI, State.discovered)
		loadFailed = not ok or type(built) ~= "table"
		return if loadFailed then EMPTY_MODEL else built
	end
	local model = buildModel()
	local filter = {} -- set de difficultés actives (vide = toutes)
	local selected = nil -- entité sélectionnée

	local title = W.label(ctx, sideScroll, { text = ctx.t("ui.map.title"), style = "heading", size = 26, height = 34, order = 1 })
	local progress = W.label(ctx, sideScroll, { text = "", size = 18, bold = true, height = 26, order = 2 })
	local progressBar, progressCtl = W.bar(ctx, sideScroll, {
		value = 0,
		variant = "gold",
		sizeUDim = UDim2.new(1, 0, 0, ctx.px(22)),
		order = 3,
		name = "DiscoveredBar",
	})
	-- Repère « vous êtes ici » : légende textuelle (le repère de la carte n'est pas porté par la couleur seule).
	local youLabel = W.label(ctx, sideScroll, {
		text = "◉  " .. ctx.t("ui.map.you.label"),
		size = 16,
		bold = true,
		height = 24,
		order = 4,
		visible = false,
		name = "YouAreHere",
	})
	-- Carte d'information (sélection) : panneau clair, texte bleu.
	local infoInsets = W.insets("panel_frost", 0.3 * ctx.profile.scale, 0.8)
	local _, infoBody = W.card(ctx, sideScroll, {
		sizeUDim = UDim2.new(1, 0, 0, math.ceil(infoInsets.top + infoInsets.bottom + ctx.px(72))),
		order = if short then 0 else 5, -- peu de hauteur : la sélection d'abord
		name = "InfoCard",
	})
	local info = W.label(ctx, infoBody, {
		text = "",
		style = "bodyDark",
		size = 18,
		sizeUDim = UDim2.fromScale(1, 1),
		name = "Info",
	})
	local redraw
	local rebuildLists
	local refreshGo
	-- Retour : visible seulement quand une entité est sélectionnée (désélection claire, manette comprise).
	local backBtn: any
	backBtn = W.button(ctx, sideScroll, {
		text = ctx.t("ui.common.back.btn"),
		sizeUDim = UDim2.new(1, 0, 0, ctx.size(48)),
		order = 6,
		name = "Back",
		visible = false,
		onClick = function()
			selected = nil
			info.Text = ctx.t("ui.map.select.hint")
			backBtn.Visible = false
			refreshGo()
			rebuildLists()
			redraw()
		end,
	})
	-- « Aller au départ » : visible quand une piste est sélectionnée ; le serveur décide (licence, secteur, état). Posé SOUS la liste défilante,
	-- jamais dedans : atteignable sans défiler. Délai local affiché en secondes sur le bouton.
	local goH = ctx.size(48)
	local goBtn
	local ticking = false
	refreshGo = function()
		if not goBtn then
			return
		end
		local left = math.ceil(goUntil - os.clock())
		local waiting = left > 0
		goBtn.Visible = selected ~= nil and selected.kind == "track" and env ~= nil and env.goToStart ~= nil
		sideScroll.Size = UDim2.new(1, 0, 1, if goBtn.Visible then -(goH + ctx.px(6)) else 0)
		W.setDisabled(goBtn, waiting)
		local label = W.buttonLabel(goBtn)
		if label then
			label.Text = if waiting then ctx.t("ui.map.gostart.wait.btn") .. " " .. left .. " s" else ctx.t("ui.map.gostart.btn")
		end
		if waiting and not ticking then
			ticking = true
			task.delay(math.max(goUntil - os.clock() - (left - 1), 0.05), function() -- au prochain changement de seconde
				ticking = false
				if alive then
					refreshGo()
				end
			end)
		end
	end
	goBtn = W.button(ctx, side, {
		text = ctx.t("ui.map.gostart.btn"),
		sizeUDim = UDim2.new(1, 0, 0, goH),
		position = UDim2.fromScale(0, 1),
		anchor = Vector2.new(0, 1),
		name = "GoToStart",
		visible = false,
		kind = "primary",
		onClick = function()
			if os.clock() < goUntil or not selected or selected.kind ~= "track" or not env or not env.goToStart then
				return
			end
			if env.goToStart(selected.id) then
				goUntil = os.clock() + GO_COOLDOWN
				refreshGo()
			else
				-- rien n'est parti (remote absente, envoi en échec) : jamais un clic muet
				ctx.sound("ui_erreur")
				if env.toast then
					env.toast(ctx.t("ui.common.error.body"), true)
				end
			end
		end,
	})
	local filterBox = W.frame(sideScroll, {
		Size = UDim2.new(1, 0, 0, ctx.size(48)),
		LayoutOrder = 7,
		Name = "Filters", -- hauteur posée par rebuildLists (nombre de rangées de 3)
	})
	W.create("UIGridLayout", {
		CellSize = if short then UDim2.new(0.5, -4, 0, ctx.size(48)) else UDim2.new(0.33, -4, 0, ctx.size(48)),
		CellPadding = UDim2.fromOffset(4, 4),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, filterBox)
	local runBox = W.frame(sideScroll, { Size = UDim2.new(1, 0, 0, 0), LayoutOrder = 8, Name = "Runs", AutomaticSize = Enum.AutomaticSize.Y })
	W.list(runBox, true, ctx.px(4))
	title.Name = "Title"

	local function describe(entity): string
		if not entity then
			return ctx.t("ui.map.select.hint")
		end
		local name = ctx.t(entity.nameKey)
		if entity.kind == "track" then
			return name .. "\n" .. entity.glyph .. " " .. ctx.t("ui.diff." .. entity.difficulty .. ".label")
		elseif entity.kind == "lift" then
			return name .. "\n" .. ctx.t("ui.lift." .. entity.liftType .. ".label")
		end
		return name .. "\n" .. ctx.t("ui.poi." .. entity.poiType .. ".label")
	end

	local function pick(entity)
		selected = entity
		info.Text = describe(entity)
		backBtn.Visible = entity ~= nil
		refreshGo()
		redraw()
	end

	rebuildLists = function()
		-- Garde le focus manette sur le même bouton après la reconstruction (filtre, sélection).
		local focusName: string? = nil
		local current = GuiService.SelectedObject
		if current and current:IsDescendantOf(side) then
			focusName = current.Name
		end
		for _, child in filterBox:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		for _, child in runBox:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
		local present = {}
		for _, r in model.runs do
			present[r.difficulty] = true
		end
		filterBox.Visible = #model.runs > 0
		local allBtn = W.button(ctx, filterBox, {
			text = ctx.t("ui.map.filter_all.btn"),
			order = 0,
			name = "FilterAll",
			kind = if next(filter) == nil then "toggleOn" else "flat",
			onClick = function()
				filter = {}
				rebuildLists()
				redraw()
			end,
		})
		allBtn.Name = "FilterAll"
		local order = 1
		for _, d in UI.DifficultyOrder do
			if present[d] then
				W.button(ctx, filterBox, {
					text = UI.Difficulty[d].glyph .. " " .. ctx.t("ui.diff." .. d .. ".label"),
					order = order,
					name = "Filter_" .. d,
					kind = if filter[d] then "toggleOn" else "flat",
					onClick = function()
						filter[d] = if filter[d] then nil else true
						rebuildLists()
						redraw()
					end,
				})
				order += 1
			end
		end
		local rows = math.ceil(order / (if short then 2 else 3))
		filterBox.Size = UDim2.new(1, 0, 0, rows * ctx.size(48) + (rows - 1) * 4)
		for i, r in MapModel.filterRuns(model, filter) do
			local row = W.button(ctx, runBox, {
				text = r.glyph .. "  " .. ctx.t(r.nameKey),
				order = i,
				name = "Run_" .. r.id,
				kind = if selected == r then "primary" else "flat",
				onClick = function()
					pick(r)
					rebuildLists()
				end,
			})
			local rowLabel = W.buttonLabel(row)
			if rowLabel then
				-- Texte blanc contouré (lisible sur la glace) ; la difficulté est indiquée par une pastille colorée à droite.
				local pad = ctx.px(10)
				local dotSide = ctx.px(18)
				rowLabel.TextXAlignment = Enum.TextXAlignment.Left
				rowLabel.Position = UDim2.new(0, pad, 0.09, 0)
				rowLabel.Size = UDim2.new(1, -(pad * 2 + dotSide + 4), 0.82, 0)
				local dot = W.frame(rowLabel.Parent, {
					BackgroundColor3 = Theme.difficultyColor(r.difficulty),
					AnchorPoint = Vector2.new(1, 0.5),
					Position = UDim2.new(1, -pad, 0.5, 0),
					Size = UDim2.fromOffset(dotSide, dotSide),
					ZIndex = 3,
					Name = "DifficultyDot",
				})
				W.corner(dot, dotSide)
				W.stroke(dot, Theme.p.navy, 2)
			end
		end
		if loadFailed then
			W.stateView(ctx, runBox, {
				kind = "error",
				text = ctx.t("ui.map.error.body"),
				retryText = ctx.t("ui.common.retry.btn"),
				sizeUDim = UDim2.new(1, 0, 0, ctx.px(190)),
				order = 1,
				name = "MapError",
				onRetry = function()
					model = buildModel()
					rebuildLists()
					redraw()
				end,
			})
			ctx.sound("ui_erreur")
		elseif #model.runs == 0 and #model.lifts == 0 and #model.pois == 0 then
			W.stateView(ctx, runBox, {
				kind = "empty",
				text = ctx.t("ui.map.empty.body"),
				sizeUDim = UDim2.new(1, 0, 0, ctx.px(150)),
				order = 1,
				name = "MapEmpty",
			})
		end
		local now = GuiService.SelectedObject
		local lost = now == nil or not now:IsDescendantOf(side) or (now:IsA("GuiObject") and not now.Visible)
		if focusName and lost then
			local target = side:FindFirstChild(focusName, true)
			if not (target and target:IsA("GuiButton") and target.Visible) then
				target = runBox:FindFirstChildWhichIsA("GuiButton", true) or filterBox:FindFirstChildWhichIsA("GuiButton", true)
			end
			if target then
				GuiService.SelectedObject = target
			end
		end
	end

	redraw = function()
		for _, child in canvas:GetChildren() do
			if child:IsA("GuiObject") and child.Name ~= "You" then
				child:Destroy()
			end
		end
		local size = canvas.AbsoluteSize
		if size.X < 10 then
			return
		end
		-- Pistes
		for _, r in MapModel.filterRuns(model, filter) do
			if r.drawable then
				local thick = if selected == r then 8 else 5
				local color = if selected == r then c.Text else Theme.difficultyColor(r.difficulty)
				for i = 1, #r.path - 1 do
					segment(canvas, size, r.path[i], r.path[i + 1], thick, color, 3)
				end
			end
		end
		-- Remontées
		for _, l in model.lifts do
			segment(canvas, size, l.from, l.to, if selected == l then 5 else 3, if selected == l then c.Text else c.TextDim, 2)
		end
		-- Lieux visibles
		for _, p in MapModel.visiblePois(model) do
			local dot = W.create("Frame", {
				BackgroundColor3 = if selected == p then c.Text else c.Focus,
				BorderSizePixel = 0,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(p.pos[1] * size.X, p.pos[2] * size.Y),
				Size = UDim2.fromOffset(14, 14),
				ZIndex = 4,
			}, canvas)
			W.corner(dot, 7)
		end
		-- Voile sur les zones inconnues
		for _, z in model.zones do
			if not z.discovered and State.profileLoaded then
				local fog = W.create("Frame", {
					BackgroundColor3 = c.Background,
					BackgroundTransparency = 0.15,
					BorderSizePixel = 0,
					Position = UDim2.fromOffset(z.rect.x * size.X, z.rect.y * size.Y),
					Size = UDim2.fromOffset(z.rect.w * size.X, z.rect.h * size.Y),
					ZIndex = 6,
				}, canvas)
				local mark = W.create("TextLabel", {
					BackgroundTransparency = 1,
					Size = UDim2.fromScale(1, 1),
					Text = "?",
					TextColor3 = c.TextDim,
					TextScaled = true,
					FontFace = Theme.fontBold,
					ZIndex = 7,
				}, fog)
				W.create("UITextSizeConstraint", { MinTextSize = 14, MaxTextSize = 40 }, mark)
			end
		end
		-- Chargement : la progression n'est affichée qu'une fois le profil reçu (pas de fausse zone voilée entre-temps).
		local known = model.zoneCount > 0 and State.profileLoaded
		progress.Text = if known
			then ctx.t("ui.map.discovered.label") .. " · " .. ctx.t("ui.map.progress.label", { n = model.discoveredCount, total = model.zoneCount })
			elseif model.zoneCount > 0 then ctx.t("ui.common.loading.body")
			else ""
		progress.Visible = model.zoneCount > 0
		progressBar.Visible = known
		progressCtl.set(if known then model.discoveredCount / model.zoneCount else 0, not ctx.reduceMotion())
	end

	----------------------------------------------------------------------------------------------------
	-- Carnet de découvertes (RequestDiscoveries) : progression « n/total », points découverts (nom) et inconnus (« ??? » + cadenas),
	-- groupés par secteur. Lecture seule : le serveur n'envoie ni nom ni position pour un point non découvert.
	local book: any = nil
	local bookStatus = "idle" -- "idle" | "loading" | "error" | "ready"
	local bookFetching = false
	local lastBookFetch = -1e9
	local bookState: Instance? = nil
	local bookScroll = W.scroll(bookArea, { name = "BookScroll" })
	W.padding(bookScroll, ctx.px(4))
	W.list(bookScroll, true, ctx.px(6))
	local bookFetch

	local function has(key: string): boolean
		return Locale.Strings[key] ~= nil
	end

	local function clearBook()
		if bookState then
			bookState:Destroy()
			bookState = nil
		end
		for _, child in bookScroll:GetChildren() do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end
	end

	local function bookMessage(kind: string, text: string)
		bookScroll.Visible = false
		bookState = W.stateView(ctx, bookArea, {
			kind = kind,
			text = text,
			retryText = ctx.t("ui.common.retry.btn"),
			name = "BookState",
			onRetry = function()
				bookFetch()
			end,
		})
		if kind == "error" then
			ctx.sound("ui_erreur")
		end
	end

	local function drawBook()
		if not alive then
			return
		end
		local savedY = bookScroll.CanvasPosition
		clearBook()
		if bookStatus == "loading" or bookStatus == "idle" then
			bookMessage("loading", ctx.t("ui.common.loading.body"))
			return
		elseif bookStatus == "error" or not book then
			bookMessage("error", ctx.t("ui.map.book_error.body"))
			return
		elseif #book.entries == 0 then
			bookMessage("empty", ctx.t("ui.map.book_empty.body"))
			return
		end
		bookScroll.Visible = true
		local order = 0
		local function nextOrder(): number
			order += 1
			return order
		end
		W.label(ctx, bookScroll, { text = ctx.t("ui.map.book.title"), style = "heading", size = 26, color = Theme.p.gold, height = 36, order = nextOrder(), name = "BookTitle" })
		W.label(ctx, bookScroll, {
			text = ctx.t("ui.map.progress.label", { n = ctx.number(book.found), total = ctx.number(book.total) }),
			size = 18,
			bold = true,
			height = 26,
			order = nextOrder(),
			name = "BookProgress",
		})
		local _, barCtl = W.bar(ctx, bookScroll, {
			value = 0,
			variant = "gold",
			sizeUDim = UDim2.new(1, 0, 0, ctx.px(22)),
			order = nextOrder(),
			name = "BookBar",
		})
		barCtl.set(DiscoveriesModel.fraction(book), true)
		local insets = W.insets("panel_frost", 0.3 * ctx.profile.scale, 0.8)
		local cardH = math.max(ctx.size(44), math.ceil(insets.top + insets.bottom + ctx.px(34)))
		local iconPx = ctx.px(28)
		local rewardW = ctx.px(96)
		for _, group in book.sectors do
			W.label(ctx, bookScroll, {
				text = ctx.t(DiscoveriesModel.sectorKey(group.sector, has)) .. "  " .. ctx.t("ui.map.progress.label", { n = group.found, total = group.total }),
				style = "heading",
				size = 20,
				height = 30,
				order = nextOrder(),
				name = "Sector_" .. group.sector,
			})
			for _, entry in group.entries do
				local _, body = W.card(ctx, bookScroll, { sizeUDim = UDim2.new(1, 0, 0, cardH), order = nextOrder(), name = "Entry_" .. entry.id })
				W.icon(body, if entry.discovered then "icon_check" else "icon_lock", {
					size = iconPx,
					color = if entry.discovered then Theme.p.gold else Theme.p.textDark,
					position = UDim2.new(0, 0, 0.5, 0),
					anchor = Vector2.new(0, 0.5),
					name = "StateIcon",
				})
				W.label(ctx, body, {
					text = if entry.discovered then ctx.t(DiscoveriesModel.nameKey(entry, has)) else ctx.t("ui.map.book_unknown.label"),
					size = 18,
					bold = true,
					dark = true,
					sizeUDim = UDim2.new(1, -(iconPx + rewardW + ctx.px(16)), 1, 0),
					position = UDim2.new(0, iconPx + ctx.px(8), 0, 0),
					name = "EntryName",
				})
				if entry.reward > 0 then
					W.label(ctx, body, {
						text = "+" .. ctx.number(entry.reward),
						style = "price",
						size = 18,
						alignX = Enum.TextXAlignment.Right,
						sizeUDim = UDim2.new(0, rewardW, 1, 0),
						position = UDim2.new(1, 0, 0, 0),
						anchor = Vector2.new(1, 0),
						name = "EntryReward",
					})
				end
			end
		end
		task.defer(function()
			if alive and bookScroll.Parent then
				bookScroll.CanvasPosition = savedY
			end
		end)
	end

	bookFetch = function()
		if bookFetching then
			return
		end
		bookFetching = true
		lastBookFetch = os.clock()
		if bookStatus ~= "ready" then
			bookStatus = "loading"
			drawBook()
		end
		task.spawn(function()
			local ok, payload = Net.invoke("RequestDiscoveries")
			bookFetching = false
			if not alive then
				return
			end
			local view = if ok then DiscoveriesModel.normalize(payload) else nil
			if view then
				book = view
				bookStatus = "ready"
			elseif bookStatus ~= "ready" then
				bookStatus = "error" -- une actualisation ratée garde le carnet déjà affiché
			end
			drawBook()
		end)
	end

	showTab = function(id: string)
		local isBook = id == "book"
		mapArea.Visible = not isBook
		bookArea.Visible = isBook
		-- actualisation à l'ouverture (au plus toutes les 20 s : la remote est limitée en fréquence)
		if isBook and not bookFetching and (bookStatus == "idle" or bookStatus == "error" or os.clock() - lastBookFetch > 20) then
			bookFetch()
		end
	end

	W.tabs(ctx, root, {
		items = {
			{ id = "map", text = ctx.t("ui.map.tab_map.btn") },
			{ id = "book", text = ctx.t("ui.map.tab_book.btn") },
		},
		current = "map",
		height = tabsH,
		sizeUDim = if short then UDim2.new(1 - mapFrac, -6, 0, tabsH) else nil,
		position = if short then UDim2.new(mapFrac, 6, 0, 0) else nil,
		name = "MapTabs",
		onSelect = showTab,
	})

	-- Sélection au pointeur / tactile
	local inputConn = canvas.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			local size = canvas.AbsoluteSize
			if size.X < 10 then
				return
			end
			local rel = input.Position - canvas.AbsolutePosition
			local radius = if input.UserInputType == Enum.UserInputType.Touch then HIT_RADIUS_TOUCH else HIT_RADIUS_POINTER
			local shown = table.clone(model)
			shown.runs = MapModel.filterRuns(model, filter) -- une piste masquée par le filtre ne se sélectionne pas
			local hit = MapModel.hitTest(shown, rel.X, rel.Y, size.X, size.Y, radius)
			if hit then
				ctx.sound("ui_click")
			end
			pick(hit)
			rebuildLists()
			sideScroll.CanvasPosition = Vector2.zero -- la fiche de l'élément touché est en haut de la colonne
		end
	end)
	local sizeConn = canvas:GetPropertyChangedSignal("AbsoluteSize"):Connect(redraw)
	local stateConn = State.changed:connect(function(kind)
		if kind == "discovered" or kind == "profile" then
			-- le carnet devient périmé : actualisé tout de suite s'il est affiché, sinon à sa prochaine ouverture
			lastBookFetch = -1e9
			if bookArea.Visible and not bookFetching then
				bookFetch()
			end
			model = buildModel()
			-- la sélection pointe sur l'ancien modèle : on la retrouve par identifiant dans le nouveau
			if selected then
				local found = nil
				for _, list in { model.runs, model.lifts, model.pois } do
					for _, entity in list do
						if entity.id == selected.id and entity.kind == selected.kind then
							found = entity
						end
					end
				end
				selected = found
				info.Text = describe(selected)
				backBtn.Visible = found ~= nil
				refreshGo()
			end
			rebuildLists()
			redraw()
		end
	end)

	-- Repère « vous êtes ici » (carte plein écran seulement) : position monde -> coordonnées normalisées via MapLayout.World.
	local me = W.create("Frame", {
		Name = "You",
		BackgroundColor3 = c.Text,
		BorderSizePixel = 0,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(ctx.px(18), ctx.px(18)),
		ZIndex = 9,
		Visible = false,
	}, canvas)
	W.corner(me, 9)
	W.stroke(me, c.Accent, 3)
	task.spawn(function()
		while alive do
			local world = MapLayout.World
			local character = Players.LocalPlayer.Character
			local body = character and character:FindFirstChild("HumanoidRootPart")
			if world and body and body:IsA("BasePart") then
				local nx = (body.Position.X - world.minX) / (world.maxX - world.minX)
				local ny = (body.Position.Z - world.minZ) / (world.maxZ - world.minZ)
				me.Visible = nx >= 0 and nx <= 1 and ny >= 0 and ny <= 1
				me.Position = UDim2.fromScale(nx, ny)
			else
				me.Visible = false
			end
			youLabel.Visible = me.Visible
			task.wait(0.5)
		end
	end)

	info.Text = describe(nil)
	rebuildLists()
	task.defer(redraw)
	if env and env.onShown then
		env.onShown()
	end

	return function()
		alive = false
		inputConn:Disconnect()
		sizeConn:Disconnect()
		stateConn.disconnect()
		root:Destroy()
	end
end

return MapScreen
