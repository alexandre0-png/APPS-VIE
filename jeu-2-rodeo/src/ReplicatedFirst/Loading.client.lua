-- WILD RUSH - ecran de CHARGEMENT (ReplicatedFirst : execute avant tout le reste du client). Script MINCE : toutes les
-- regles (etapes ponderees, progression monotone, conseils, delais, mise en page) sont dans
-- ReplicatedStorage/WildRush/LoadingPlan.lua (pur, teste : tests/chargement.luau). Doc : Jeu-2-Rodeo-IMPL-CHARGEMENT.md.
-- Garanties :
--   * RemoveDefaultLoadingScreen le plus tot possible ; ScreenGui dedie (DisplayOrder eleve, ResetOnSpawn = false,
--     IgnoreGuiInset = true, ZIndex par freres) ; le reste du client demarre normalement en arriere-plan ;
--   * barre = ratio REEL (assets precharges par ContentProvider:PreloadAsync dans des task.spawn, game.Loaded, donnees
--     du joueur recues : attribut LoadingPlan.READY_ATTR pose par WildRushClient), lissee, jamais en recul ;
--   * aucun yield infini : WaitForChild toujours avec delai, pcall partout, sortie FORCEE a LoadingPlan.MAX_TIME, filet
--     de destruction au-dela ; affichage minimal MIN_SHOW (pas de clignotement) ;
--   * sortie : plus rien d'Active, fondu, puis destruction COMPLETE du ScreenGui (aucune couche ne capte les clics).
local ReplicatedFirst = game:GetService("ReplicatedFirst")
pcall(function()
	ReplicatedFirst:RemoveDefaultLoadingScreen()
end)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local GuiService = game:GetService("GuiService")

local FALLBACK_MAX = 15 -- s (= LoadingPlan.MAX_TIME) si les modules ne repondent pas
local FALLBACK_READY = "WildRushReady" -- (= LoadingPlan.READY_ATTR)
local t0 = os.clock()
local player = Players.LocalPlayer
local playerGui = player and player:WaitForChild("PlayerGui", 10)
if not playerGui then
	return -- rien n'est affiche : le jeu continue sans ecran de chargement
end

local gui = Instance.new("ScreenGui")
gui.Name = "WildRushLoading"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 1000
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
local root = Instance.new("Frame")
root.Name = "Root"
root.Size = UDim2.fromScale(1, 1)
root.BorderSizePixel = 0
root.BackgroundColor3 = Color3.fromRGB(236, 142, 44) -- ciel chaud (Theme.Palette.Orange) avant les modules
root.Active = true -- pendant l'affichage seulement : coupe des la sortie
root.Parent = gui
gui.Parent = playerGui

local conns = {}
local closed = false
-- Destruction complete et idempotente : connexions coupees, ScreenGui desactive puis detruit.
local function destroyAll()
	if closed then
		return
	end
	closed = true
	for _, c in ipairs(conns) do
		pcall(function()
			c:Disconnect()
		end)
	end
	table.clear(conns)
	pcall(function()
		gui.Enabled = false
	end)
	pcall(function()
		gui:Destroy()
	end)
end
task.delay(FALLBACK_MAX + 3, destroyAll) -- filet : quoi qu'il arrive, l'ecran disparait

local function readyAttr(name)
	local ok, v = pcall(function()
		return player:GetAttribute(name)
	end)
	return ok and v == true
end

-- Fondu : plus aucun objet Active des le debut, transparence en FADE s, puis destruction.
local function fadeOut(duration)
	local info = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local list = { root }
	pcall(function()
		for _, d in ipairs(root:GetDescendants()) do
			table.insert(list, d)
		end
	end)
	for _, d in ipairs(list) do
		pcall(function()
			local goal = {}
			if d:IsA("GuiObject") then
				d.Active = false
				goal.BackgroundTransparency = 1
				if d:IsA("TextLabel") then
					goal.TextTransparency = 1
					goal.TextStrokeTransparency = 1
				elseif d:IsA("ImageLabel") then
					goal.ImageTransparency = 1
				end
			elseif d:IsA("UIStroke") then
				goal.Transparency = 1
			end
			if next(goal) then
				TweenService:Create(d, info, goal):Play()
			end
		end)
	end
	task.delay(duration, destroyAll)
end

local mods = {}
local okMods = pcall(function()
	local folder = ReplicatedStorage:WaitForChild("WildRush", 10)
	assert(folder, "WildRush absent")
	for _, name in ipairs({ "LoadingPlan", "Theme", "DeviceProfile", "UIImages", "Launch" }) do
		local m = folder:WaitForChild(name, 5)
		assert(m, name)
		mods[name] = require(m)
	end
end)

-- Mode de repli (modules absents) : fond uni, sortie aux donnees du joueur ou au delai maximal.
local function fallback()
	while not closed and os.clock() - t0 < FALLBACK_MAX and not readyAttr(FALLBACK_READY) do
		task.wait(0.1)
	end
	fadeOut(0.5)
end

local function main()
	local Plan, Theme, DeviceProfile, UIImages = mods.LoadingPlan, mods.Theme, mods.DeviceProfile, mods.UIImages
	local diag = mods.Launch.on("DIAGNOSTICS")
	local function log(line)
		if diag and line then
			print(line)
		end
	end
	local C = Plan.COLORS
	local function rgb(c)
		return Color3.fromRGB(c[1], c[2], c[3])
	end
	local function font(role)
		local ok, f = pcall(function()
			return Enum.Font[Theme.fontName(role)]
		end)
		return (ok and f) or Enum.Font.GothamBold
	end
	local camera = workspace.CurrentCamera
	local profile = DeviceProfile.fromServices(UserInputService, GuiService, camera)
	local state = Plan.newState(Plan.build(profile.Quality), t0)

	local function box(parent, name, color, pos, size, corner)
		local f = Instance.new("Frame")
		f.Name = name
		f.BorderSizePixel = 0
		f.Active = false
		f.BackgroundColor3 = rgb(color)
		f.Position = pos or UDim2.new()
		f.Size = size or UDim2.fromScale(1, 1)
		if corner then
			local c = Instance.new("UICorner")
			c.CornerRadius = corner
			c.Parent = f
		end
		f.Parent = parent
		return f
	end
	local function stroke(parent, thickness)
		local s = Instance.new("UIStroke")
		s.Color = rgb(C.Outline)
		s.Thickness = thickness
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		s.Parent = parent
		return s
	end
	local function label(parent, name, role, size)
		local t = Instance.new("TextLabel")
		t.Name = name
		t.BackgroundTransparency = 1
		t.Active = false
		t.Font = font(role)
		t.TextSize = size
		t.TextColor3 = rgb(C.Text)
		t.TextStrokeColor3 = rgb(C.Outline)
		t.TextStrokeTransparency = 0
		t.Text = ""
		t.Parent = parent
		return t
	end

	-- DECOR (proportions de l'ecran) : ciel chaud en degrade, soleil, falaises de la Savane, bateau, sol, cloture du ranch
	root.BackgroundColor3 = Color3.new(1, 1, 1)
	local sky = Instance.new("UIGradient")
	sky.Color = ColorSequence.new(rgb(C.SkyTop), rgb(C.SkyBottom))
	sky.Rotation = 90
	sky.Parent = root
	local scene = box(root, "Scene", C.Ground, UDim2.new(), UDim2.fromScale(1, 1))
	scene.BackgroundTransparency = 1
	local sun = box(scene, "Sun", C.Sun, UDim2.fromScale(0.8, 0.2), UDim2.fromScale(0.16, 0.16), UDim.new(0.5, 0))
	sun.AnchorPoint = Vector2.new(0.5, 0.5)
	local ratio = Instance.new("UIAspectRatioConstraint")
	ratio.AspectRatio = 1
	ratio.Parent = sun
	for i, c in ipairs({ { 0.02, 0.5, 0.3, 0.14 }, { 0.55, 0.46, 0.36, 0.18 } }) do
		local far = box(
			scene,
			"CliffFar" .. i,
			C.CliffFar,
			UDim2.fromScale(c[1], c[2]),
			UDim2.fromScale(c[3], c[4]),
			UDim.new(0, 18)
		)
		far.BackgroundTransparency = 0.3
	end
	box(scene, "Cliff", C.Cliff, UDim2.fromScale(0.74, 0.4), UDim2.fromScale(0.3, 0.26), UDim.new(0, 22))
	box(scene, "Hull", C.Boat, UDim2.fromScale(0.08, 0.56), UDim2.fromScale(0.24, 0.06), UDim.new(0.4, 0))
	box(scene, "Mast", C.Boat, UDim2.fromScale(0.195, 0.4), UDim2.fromScale(0.008, 0.17))
	box(scene, "Sail", C.Sail, UDim2.fromScale(0.205, 0.42), UDim2.fromScale(0.07, 0.1), UDim.new(0, 6))
	box(scene, "Flag", C.Cliff, UDim2.fromScale(0.203, 0.385), UDim2.fromScale(0.03, 0.025))
	box(scene, "Ground", C.Ground, UDim2.fromScale(0, 0.62), UDim2.fromScale(1, 0.38))
	box(scene, "Grass", C.Grass, UDim2.fromScale(0, 0.62), UDim2.fromScale(1, 0.025))
	for _, y in ipairs({ 0.7, 0.75 }) do
		box(scene, "Rail", C.PlankEdge, UDim2.fromScale(0, y), UDim2.fromScale(1, 0.014))
	end
	for i = 0, 10 do
		box(scene, "Post", C.Plank, UDim2.fromScale(i * 0.1 + 0.02, 0.67), UDim2.fromScale(0.012, 0.11))
	end

	-- CONTENU (pixels, LoadingPlan.layout) : logo, vignettes, panneau de planches (etat, barre, conseil)
	local logoBox = Instance.new("Frame")
	logoBox.Name = "Logo"
	logoBox.BackgroundTransparency = 1
	logoBox.Active = false
	logoBox.Parent = root
	local logoText = label(logoBox, "LogoText", "Title", 48)
	logoText.Text = "WILD RUSH" -- repli si l'image du logo ne charge pas
	logoText.Size = UDim2.fromScale(1, 1)
	logoText.TextScaled = true
	logoText.TextColor3 = rgb(C.Logo)
	local fit = Instance.new("UITextSizeConstraint")
	fit.Parent = logoText
	stroke(logoText, 3).ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	local logoId = UIImages.get("logo_wild_rush")
	local logoImage = Instance.new("ImageLabel")
	logoImage.Name = "LogoImage"
	logoImage.BackgroundTransparency = 1
	logoImage.Active = false
	logoImage.Size = UDim2.fromScale(1, 1)
	logoImage.ScaleType = Enum.ScaleType.Fit
	logoImage.Image = logoId or ""
	logoImage.ImageTransparency = 1 -- visible seulement quand l'image est arrivee
	logoImage.Parent = logoBox

	local strip = Instance.new("Frame")
	strip.Name = "Animals"
	strip.BackgroundTransparency = 1
	strip.ClipsDescendants = true
	strip.Active = false
	strip.Parent = root
	local icons = {}
	for _, sp in ipairs(Plan.species(profile.Quality)) do
		local img = Instance.new("ImageLabel")
		img.Name = sp
		img.BackgroundTransparency = 1
		img.Active = false
		img.ScaleType = Enum.ScaleType.Fit
		img.AnchorPoint = Vector2.new(0.5, 1)
		img.Image = UIImages.Species[sp] or ""
		img.Parent = strip
		table.insert(icons, img)
	end

	local board = box(root, "Board", C.Plank, UDim2.new(), UDim2.new(), UDim.new(0, 14))
	stroke(board, 3)
	for _, y in ipairs({ 1 / 3, 2 / 3 }) do
		local seam = box(board, "Seam", C.PlankEdge, UDim2.fromScale(0, y), UDim2.new(1, 0, 0, 2))
		seam.BackgroundTransparency = 0.4
	end
	pcall(
		function() -- identite des menus : planches et cadre a equerres de laiton (facultatif ; repli : planche coloree)
			local skin = require(ReplicatedStorage.WildRush:WaitForChild("MenuSkin", 2))
			skin.panel(board)
		end
	)
	local status = label(root, "Status", "Small", 16)
	status.TextXAlignment = Enum.TextXAlignment.Left
	local percent = label(root, "Percent", "Number", 16)
	percent.TextXAlignment = Enum.TextXAlignment.Right
	local barBack = box(root, "Bar", C.BarBack, UDim2.new(), UDim2.new(), UDim.new(0.5, 0))
	stroke(barBack, 2)
	local barFill = box(barBack, "Fill", C.BarFill, UDim2.new(), UDim2.fromScale(0, 1), UDim.new(0.5, 0))
	local tip = label(root, "Tip", "Body", 18)
	tip.TextWrapped = true

	local iconSize = 40
	local function place(obj, r)
		obj.Position = UDim2.fromOffset(r.x, r.y)
		obj.Size = UDim2.fromOffset(r.w, r.h)
	end
	local function applyLayout()
		local vw, vh = 1280, 720
		pcall(function()
			vw, vh = camera.ViewportSize.X, camera.ViewportSize.Y
		end)
		local insets = {}
		pcall(function()
			local tl, br = GuiService:GetGuiInset()
			insets = { top = tl.Y, left = tl.X, right = br.X, bottom = br.Y }
		end)
		local L = Plan.layout(vw, vh, profile, insets)
		place(logoBox, L.Logo)
		fit.MaxTextSize = L.Sizes.Title
		place(strip, L.Strip)
		place(board, L.Board)
		place(barBack, L.Bar)
		place(tip, L.Tip)
		tip.TextSize = L.Sizes.Tip
		local pw = math.floor(L.Sizes.Status * 3)
		place(status, { x = L.Status.x, y = L.Status.y, w = L.Status.w - pw, h = L.Status.h })
		place(percent, { x = L.Status.x + L.Status.w - pw, y = L.Status.y, w = pw, h = L.Status.h })
		status.TextSize = L.Sizes.Status
		percent.TextSize = L.Sizes.Status
		iconSize = L.IconSize
		for i, img in ipairs(icons) do
			img.Size = UDim2.fromOffset(iconSize, iconSize)
			img.Visible = i <= L.Icons
		end
	end
	applyLayout()
	pcall(function()
		table.insert(conns, camera:GetPropertyChangedSignal("ViewportSize"):Connect(applyLayout))
	end)

	-- vignettes : defilement lent et rebond (une seule connexion, coupee a la sortie)
	pcall(function()
		table.insert(
			conns,
			RunService.Heartbeat:Connect(function()
				local t = os.clock() - t0
				local shown = 0
				for _, img in ipairs(icons) do
					if img.Visible then
						shown += 1
					end
				end
				for i, img in ipairs(icons) do
					local x, y = Plan.iconMotion(i, shown, t, iconSize)
					img.Position = UDim2.new(x, 0, 1, math.floor(y))
				end
			end)
		)
	end)

	-- conseils : par appareil, rotation sans repetition, mis a jour si le support change (clavier -> manette...)
	local rng = Random.new()
	local tips = Plan.newTips(Plan.tipsFor(profile.Input), function(n)
		return rng:NextInteger(1, n)
	end)
	pcall(function()
		table.insert(
			conns,
			UserInputService.LastInputTypeChanged:Connect(function(last)
				local kind = DeviceProfile.inputFromLast(last)
				if kind then
					tips.List = Plan.tipsFor(kind)
				end
			end)
		)
	end)
	tip.Text = Plan.nextTip(tips) or ""
	local nextTipAt = t0 + Plan.TIP_PERIOD

	-- PRECHARGEMENT (chaque etape dans son task.spawn ; le delai de l'etape la termine sinon : Plan.expire)
	local fontLabels = {}
	for i, name in ipairs(Plan.FONTS) do
		local f = label(root, "FontProbe" .. i, "Body", 16)
		pcall(function()
			f.Font = Enum.Font[name]
		end)
		f.Text = "Aé’«»"
		f.TextTransparency = 1
		f.TextStrokeTransparency = 1
		f.Size = UDim2.fromOffset(1, 1)
		table.insert(fontLabels, f)
	end
	for _, step in ipairs(state.Steps) do
		if step.Kind == "preload" or step.Kind == "fonts" then
			task.spawn(function()
				local list = step.Kind == "fonts" and fontLabels or step.Assets
				local done = 0
				local ok = true
				if #list > 0 then
					ok = pcall(function()
						ContentProvider:PreloadAsync(list, function(contentId, fetch)
							done += 1
							Plan.partial(state, step.Id, done, #list)
							if contentId == logoId and fetch == Enum.AssetFetchStatus.Success then
								logoImage.ImageTransparency = 0
								logoText.Visible = false
							end
						end)
					end)
				end
				if not closed then
					log(Plan.mark(state, step.Id, ok and "ok" or "fail", os.clock()))
				end
			end)
		end
	end
	local function gameLoaded()
		local ok, v = pcall(function()
			return game:IsLoaded()
		end)
		return ok and v == true
	end

	-- BOUCLE : delais, signaux, barre lissee (jamais en recul), conseils, decision de sortie
	local lastShown = -1
	local reason
	while not closed do
		local now = os.clock()
		for _, line in ipairs(Plan.expire(state, now)) do
			log(line)
		end
		if not Plan.isDone(state, "Game") and gameLoaded() then
			log(Plan.mark(state, "Game", "ok", now))
		end
		if not Plan.isDone(state, "Data") and readyAttr(Plan.READY_ATTR) then
			log(Plan.mark(state, "Data", "ok", now))
		end
		local p = Plan.progress(state)
		if p > lastShown then
			lastShown = p
			pcall(function()
				TweenService
					:Create(barFill, TweenInfo.new(0.25, Enum.EasingStyle.Quad), { Size = UDim2.fromScale(p, 1) })
					:Play()
			end)
			percent.Text = Plan.percentText(p)
		end
		status.Text = Plan.label(state)
		if now >= nextTipAt then
			tip.Text = Plan.nextTip(tips) or tip.Text
			nextTipAt = now + Plan.TIP_PERIOD
		end
		reason = Plan.decide(state, now)
		if reason then
			break
		end
		task.wait(Plan.TICK)
	end
	log(string.format("[Loading] t=%.2f step=exit %s", os.clock() - t0, tostring(reason)))
	fadeOut(Plan.FADE_TIME)
end

local ok, err = pcall(okMods and main or fallback)
if not ok then
	warn("[Loading] erreur : " .. tostring(err))
	destroyAll()
end
