-- LocalScript : StarterPlayerScripts/HubClient (lieu HUB uniquement)
-- Interface du hub : bouton « Amis » en haut à droite qui ouvre la liste des parties ouvertes de tes amis (bouton Rejoindre), messages en
-- haut à droite. Tout est ancré aux bords, la zone centrale reste libre (voir Layout.lua).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Config"))
if Config.Game.roleFor(game.PlaceId) == "game" then
	return
end
local Layout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Layout"))
local remote = ReplicatedStorage:WaitForChild("HubRemote")
local player = Players.LocalPlayer
pcall(function()
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AssetReportUi")).start(Config, player, ReplicatedStorage, game:GetService("UserInputService"))
end)

local UiStyle = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UiStyle"))
local COL = UiStyle.palette(Color3) -- polish : même palette (contrastes vérifiés) que le jeu, au lieu d'une copie locale
local FONT = Enum.Font.GothamBold

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function corner(o, r)
	make("UICorner", { CornerRadius = UDim.new(0, r) }, o)
end

-- Retour Studio : CoreUISafeInsets : le HUD du hub passe sous la barre Roblox (menu, chat, micro), jamais dessous.
local gui = make("ScreenGui", { Name = "HubUI", ResetOnSpawn = false, IgnoreGuiInset = false, ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets }, player:WaitForChild("PlayerGui"))
-- Retour Studio : glyphes sûrs seulement (emojis inconnus de la police : « ▯ ») dans l'interface et les panneaux du hub.
UiStyle.guardGlyphs(player:WaitForChild("PlayerGui"))
task.defer(function()
	UiStyle.guardGlyphs(workspace)
end)
local root = make("Frame", { Name = "Hud", BackgroundTransparency = 1, Size = UDim2.fromOffset(900, 520) }, gui)
local scale = make("UIScale", { Scale = 1 }, root)

-- Bouton « Amis » : en haut à droite
local friendsBtn = make("TextButton", { AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(120, 44), BackgroundColor3 = COL.pill, Text = "Amis", Font = FONT, TextSize = 18, TextColor3 = COL.text, AutoButtonColor = true }, root)
corner(friendsBtn, 14)
make("UIStroke", { Color = COL.yellow, Thickness = 2 }, friendsBtn)

-- Panneau des parties : sous le bouton, côté droit
local panel = make("Frame", { AnchorPoint = Vector2.new(1, 0), Size = UDim2.fromOffset(300, 260), BackgroundColor3 = COL.bg, Visible = false }, root)
corner(panel, 14)
make("UIStroke", { Color = COL.panel, Thickness = 2 }, panel)
UiStyle.fit(Instance, make("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 10), Size = UDim2.new(1, -72, 0, 26), Font = FONT, TextSize = 18, TextColor3 = COL.yellow, TextXAlignment = Enum.TextXAlignment.Left, Text = "Parties ouvertes de tes amis" }, panel), 18, 12)
-- polish : bouton fermer de 44 px (le panneau ne se fermait qu'en retouchant « Amis »)
local closeBtn = make("TextButton", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -6, 0, 4), Size = UDim2.fromOffset(44, 44), BackgroundColor3 = COL.panel, Text = "", Font = FONT, TextSize = 18, TextColor3 = COL.text, AutoButtonColor = true }, panel)
corner(closeBtn, 12)
for _, rot in ipairs({ 45, -45 }) do -- retour Studio : croix dessinée (le glyphe « ✕ » s'affichait « ▯ »)
	make("Frame", { Name = "Cross", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(20, 4), Rotation = rot, BorderSizePixel = 0, BackgroundColor3 = COL.text, Active = false }, closeBtn)
end
local list = make("ScrollingFrame", { Position = UDim2.fromOffset(8, 52), Size = UDim2.new(1, -16, 1, -60), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 4, CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y }, panel)
make("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }, list)
local empty = make("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(12, 56), Size = UDim2.new(1, -24, 0, 60), Font = FONT, TextSize = 14, TextWrapped = true, TextColor3 = COL.muted, Text = "Aucune partie ouverte pour l'instant. Lance la tienne dans un portail : tes amis pourront la rejoindre !" }, panel)

-- Messages : sous le bouton Amis
local msg = make("TextLabel", { AnchorPoint = Vector2.new(1, 0), Size = UDim2.new(0.6, 0, 0, 44), BackgroundColor3 = COL.pill, BackgroundTransparency = 0.1, Font = FONT, TextSize = 14, TextColor3 = COL.text, TextWrapped = true, Text = "", Visible = false }, root)
make("UITextSizeConstraint", { MinTextSize = 10, MaxTextSize = 15 }, msg)
corner(msg, 12)
make("UIStroke", { Color = COL.yellow, Thickness = 2 }, msg)
local msgToken = 0
local function toast(text, kind)
	msgToken += 1
	local token = msgToken
	msg.Text = text
	msg.TextColor3 = kind == "error" and COL.red or COL.text
	msg.Visible = true
	task.delay(5, function()
		if token == msgToken then
			msg.Visible = false
		end
	end)
end

local function applyLayout()
	local cam = workspace.CurrentCamera
	local vs = cam and cam.ViewportSize or Vector2.new(900, 520)
	if vs.X < 50 or vs.Y < 50 then
		return
	end
	-- retour Studio : zone de l'interface (sous la barre Roblox) ; si elle n'est pas réduite, décalage Layout.topPad (58 px) en haut
	local okA, aw, ah = pcall(function()
		local a = gui.AbsoluteSize
		return a.X, a.Y
	end)
	local w, h, cut = vs.X, vs.Y, 0
	if okA and type(aw) == "number" and type(ah) == "number" and aw >= 50 and ah >= 50 then
		w, h, cut = aw, ah, vs.Y - ah
	end
	-- UI adaptative : même facteur d'échelle central que le jeu (UiStyle.uiScale : téléphone <= 0,9, tablette <= 1,0, bureau <= 1,25, console <= 1,5)
	local UIS = game:GetService("UserInputService")
	local s = UiStyle.uiScale(w, h, UiStyle.deviceClass(UIS.TouchEnabled, UIS.KeyboardEnabled, UIS.GamepadEnabled, vs.X, vs.Y))
	scale.Scale = s
	local dw, dh = w / s, h / s
	root.Size = UDim2.fromOffset(dw, dh)
	local e = Layout.EDGE
	local top = e + Layout.topPad(cut) / s
	-- liste des parties : jamais plus haute que l'écran (téléphone en paysage : ~300 px), le message tient dessous
	local ph = math.max(120, math.min(260, dh - top - 52 - e - 52))
	friendsBtn.Position = UDim2.fromOffset(dw - e, top)
	panel.Position = UDim2.fromOffset(dw - e, top + 52)
	panel.Size = UDim2.fromOffset(math.min(300, dw - 2 * e), ph)
	msg.Position = UDim2.fromOffset(dw - e, top + 52 + (panel.Visible and ph + 8 or 0))
	msg.Size = UDim2.fromOffset(math.min(300, dw - 2 * e), 44)
end
applyLayout()
gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(applyLayout)
if workspace.CurrentCamera then
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(applyLayout)
end

local function render(parties)
	for _, c in ipairs(list:GetChildren()) do
		if c:IsA("Frame") then
			c:Destroy()
		end
	end
	empty.Visible = #parties == 0
	for i, p in ipairs(parties) do
		local row = make("Frame", { Size = UDim2.new(1, -4, 0, 56), BackgroundColor3 = COL.panel, LayoutOrder = i }, list)
		corner(row, 10)
		make("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 5), Size = UDim2.new(1, -118, 0, 24), Font = FONT, TextSize = 15, TextColor3 = COL.text, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = tostring(p.hostName) }, row)
		make("TextLabel", { BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 29), Size = UDim2.new(1, -118, 0, 20), Font = FONT, TextSize = 12, TextColor3 = COL.muted, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = tostring(math.max(0, p.size - p.count)) .. " place(s) libre(s) · " .. tostring(p.count) .. "/" .. tostring(p.size) }, row)
		-- polish : cible tactile de 44 px (était 34), texte court et contrasté (sombre sur vert)
		local join = make("TextButton", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(104, 44), BackgroundColor3 = COL.green, Font = FONT, TextSize = 14, TextColor3 = COL.dark, AutoButtonColor = true, Text = "Rejoindre" }, row)
		corner(join, 12)
		join.Activated:Connect(function()
			if join.Active == false then
				return
			end
			join.Active, join.AutoButtonColor, join.Text = false, false, "…"
			join.BackgroundColor3 = COL.dis
			remote:FireServer("join", p.id)
		end)
	end
end

local function refresh()
	remote:FireServer("parties")
end
closeBtn.Activated:Connect(function()
	panel.Visible = false
	applyLayout()
end)
friendsBtn.Activated:Connect(function()
	panel.Visible = not panel.Visible
	applyLayout()
	if panel.Visible then
		refresh()
	end
end)
task.spawn(function()
	while true do
		task.wait(8)
		if panel.Visible then
			refresh()
		end
	end
end)

-- Une seule étiquette de portail à la fois : celle du portail le plus proche (à moins de Config.PORTAL_LABEL.maxDist studs) ; les autres sont masquées.
task.spawn(function()
	local CollectionService = game:GetService("CollectionService")
	while true do
		pcall(function()
			local char = player.Character
			local root = char and char:FindFirstChild("HumanoidRootPart")
			local portals, labels = {}, CollectionService:GetTagged("PortalLabel")
			local seen = {}
			for _, bb in ipairs(labels) do
				local key = bb:GetAttribute("PortalKey")
				local adornee = bb.Adornee
				if key and adornee and not seen[key] then
					seen[key] = true
					portals[#portals + 1] = { key = key, x = adornee.Position.X, z = adornee.Position.Z }
				end
			end
			local near = root and Config.nearestPortal(root.Position.X, root.Position.Z, portals) or nil
			for _, bb in ipairs(labels) do
				bb.Enabled = near ~= nil and bb:GetAttribute("PortalKey") == near
			end
		end)
		task.wait(0.25)
	end
end)

remote.OnClientEvent:Connect(function(kind, a, b)
	if kind == "msg" then
		toast(tostring(a), b)
	elseif kind == "parties" then
		if type(a) == "table" then
			render(a)
		end
		if b == false then
			toast("Liste des amis indisponible pour l'instant.", "info")
		end
	end
end)
TweenService:Create(friendsBtn, TweenInfo.new(0.5, Enum.EasingStyle.Back), { Size = UDim2.fromOffset(120, 44) }):Play()

---------------------------------------------------------------- Survol d'accueil : la fontaine puis les portails (CinematicKit)
-- 5 secondes, première arrivée seulement (pas au retour d'une partie), passage d'un tap, d'un clic, d'Entrée ou du bouton, 8 s au plus par construction ;
-- le personnage garde le contrôle, la caméra est restituée quoi qu'il arrive (fin, passage, erreur, sécurité).
task.spawn(function()
	if not Config.cineEnabled("hub") then
		return
	end
	local ok, err = pcall(function()
		local UserInputService = game:GetService("UserInputService")
		local RunService = game:GetService("RunService")
		local Shared = ReplicatedStorage:WaitForChild("Shared")
		local Easing = require(Shared:WaitForChild("Easing"))
		local CK = require(Shared:WaitForChild("CinematicKit"))
		local Kit = CK.new(Easing, require(Shared:WaitForChild("Cinema")).new(Easing))
		local t0 = os.clock()
		while os.clock() - t0 < 15 and not (player.Character and player.Character:FindFirstChild("HumanoidRootPart")) do
			task.wait(0.25)
		end
		task.wait(1.5)
		if player:GetAttribute("ReturnVisit") then
			return
		end
		-- vague 1 (A4-01) : le serveur du hub dit si c'est la toute première visite (HubFirst, mémoire persistante) ; sans réponse en 8 s : rien
		local tw = os.clock()
		while player:GetAttribute("HubFirst") == nil and os.clock() - tw < 8 do
			task.wait(0.25)
		end
		if player:GetAttribute("HubFirst") ~= true then
			return
		end

		local cam = workspace.CurrentCamera
		local saved = nil
		local cine = make("ScreenGui", { Name = "HubCine", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 60, Enabled = false }, player:WaitForChild("PlayerGui"))
		local function bar(y)
			make("Frame", { AnchorPoint = Vector2.new(0, y), Position = UDim2.fromScale(0, y), Size = UDim2.fromScale(1, 0.1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 0.1, BorderSizePixel = 0, Active = false }, cine)
		end
		bar(0)
		bar(1)
		local title = make("TextLabel", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.42), Size = UDim2.new(0.92, 0, 0, 70), BackgroundTransparency = 1, Font = Enum.Font.GothamBlack, TextScaled = true, TextColor3 = COL.text, TextStrokeTransparency = 0.3, Text = "", Active = false }, cine)
		make("UITextSizeConstraint", { MinTextSize = 14, MaxTextSize = 40 }, title) -- écran 360 px : titre borné

		local caption = make("TextLabel", { AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 0.93, 0), Size = UDim2.new(0.92, 0, 0, 40), BackgroundTransparency = 1, Font = FONT, TextSize = 20, TextColor3 = COL.yellow, TextWrapped = true, Text = "", Active = false }, cine)
		make("UITextSizeConstraint", { MinTextSize = 11, MaxTextSize = 18 }, caption)
		local skipBtn = make("TextButton", { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -12, 1, -12), Size = UDim2.fromOffset(120, 44), BackgroundColor3 = COL.yellow, Text = "Passer ›", Font = FONT, TextSize = 15, TextColor3 = Color3.fromRGB(43, 34, 0) }, cine)
		corner(skipBtn, 10)
		local lastShot = 0
		local host = {
			takeCamera = function()
				saved = { cameraType = cam.CameraType, fov = cam.FieldOfView }
				cam.CameraType = Enum.CameraType.Scriptable
				cine.Enabled = true
			end,
			giveCameraBack = function()
				cine.Enabled = false
				if saved then
					cam.CameraType = saved.cameraType == Enum.CameraType.Scriptable and Enum.CameraType.Custom or saved.cameraType
					cam.FieldOfView = saved.fov
					local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
					if hum then
						cam.CameraSubject = hum
					end
					saved = nil
				end
			end,
			apply = function(index, progress, shot)
				local pos, look, fov = Kit.cameraAt(shot, progress)
				local off = Kit.shakeOffset(shot, progress, os.clock())
				cam.CFrame = CFrame.lookAt(Vector3.new(pos[1] + off[1], pos[2] + off[2], pos[3] + off[3]), Vector3.new(look[1], look[2], look[3]))
				cam.FieldOfView = fov
				if index ~= lastShot then
					lastShot = index
					title.Text = shot.title or ""
					caption.Text = shot.text or ""
				end
			end,
		}
		local runner = Kit.runner(host)
		local started = runner.start(CK.PLANS.hub_survol, os.clock())
		if started ~= "playing" then
			warn("[Hub] survol d'accueil non démarré : " .. tostring(started))
			return
		end
		local function stop()
			pcall(function()
				RunService:UnbindFromRenderStep("HubSurvol")
			end)
			runner.abort()
		end
		RunService:BindToRenderStep("HubSurvol", Enum.RenderPriority.Camera.Value + 1, function()
			local status = runner.update(os.clock())
			if status ~= "playing" then
				stop()
			end
		end)
		skipBtn.Activated:Connect(function()
			runner.skip(os.clock())
			stop()
		end)
		-- Refonte du début de jeu : passe d'un toucher, d'un clic, de N'IMPORTE QUELLE touche ou d'un bouton de manette (pas le stick) ; connexion rendue à la fin
		local inputConn
		inputConn = UserInputService.InputBegan:Connect(function(input, processed)
			if not runner.isActive() then
				inputConn:Disconnect()
				return
			end
			local pad = input.UserInputType == Enum.UserInputType.Gamepad1 and string.sub(input.KeyCode.Name, 1, 6) == "Button"
			if not processed and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.Keyboard or pad) then
				runner.skip(os.clock())
				stop()
				inputConn:Disconnect()
			end
		end)
		task.delay(CK.MAX_SECONDS + 2, stop) -- sécurité : la caméra revient de force
	end)
	if not ok then
		warn("[Hub] survol d'accueil abandonné : " .. tostring(err))
		pcall(function()
			workspace.CurrentCamera.CameraType = Enum.CameraType.Custom
		end)
	end
end)

---------------------------------------------------------------- Première visite : un rayon jaune vers le portail SOLO (refonte « début de jeu sans friction »)
-- Le nouveau joueur ne savait pas quoi faire après le survol : un seul message (« Marche dans le cercle SOLO ») et un seul rayon vers le portail solo du
-- mode arène (pièce PortalZone1, attribut Size = 1, sans Mode). Le rayon disparaît dès qu'il est dans un cercle de portail, après 120 s, ou au retour d'une
-- partie (jamais montré à un joueur qui connaît déjà le hub). Purement visuel : aucune action serveur. Aucune erreur si une pièce manque.
task.spawn(function()
	local ok, err = pcall(function()
		local CollectionService = game:GetService("CollectionService")
		local t0 = os.clock()
		while player:GetAttribute("HubFirst") == nil and os.clock() - t0 < 12 do
			task.wait(0.25)
		end
		if player:GetAttribute("HubFirst") ~= true or player:GetAttribute("ReturnVisit") then
			return
		end
		local pg = player:WaitForChild("PlayerGui")
		local tw = os.clock()
		repeat -- attend la fin du survol d'accueil (un seul message à la fois)
			task.wait(0.5)
			local cine = pg:FindFirstChild("HubCine")
		until not (cine and cine.Enabled) and os.clock() - tw > 3 or os.clock() - tw > 20
		local function soloPad()
			for _, z in ipairs(CollectionService:GetTagged("PortalZone")) do
				if z:IsA("BasePart") and z:GetAttribute("Size") == 1 and z:GetAttribute("Mode") == nil then
					return z
				end
			end
			return nil
		end
		local function inAnyPortal(rootPart)
			for _, z in ipairs(CollectionService:GetTagged("PortalZone")) do
				if z:IsA("BasePart") then
					local d = Vector3.new(rootPart.Position.X - z.Position.X, 0, rootPart.Position.Z - z.Position.Z).Magnitude
					if d <= 9 then
						return true
					end
				end
			end
			return false
		end
		toast("Marche dans le cercle SOLO (rayon jaune) pour jouer.", "info")
		local beam = Instance.new("Beam")
		beam.Name = "HubGuideBeam"
		beam.Width0, beam.Width1 = 0.6, 0.6
		beam.Color = ColorSequence.new(COL.yellow)
		beam.Transparency = NumberSequence.new(0.25)
		beam.LightEmission = 1
		beam.FaceCamera = true
		beam.Enabled = false
		beam.Parent = workspace
		local a0, a1 = nil, nil
		local start = os.clock()
		while os.clock() - start < 120 do
			local char = player.Character
			local rootPart = char and char:FindFirstChild("HumanoidRootPart")
			local pad = soloPad()
			if rootPart and inAnyPortal(rootPart) then
				break
			end
			if rootPart and pad then
				if not (a0 and a0.Parent == rootPart) then
					a0 = Instance.new("Attachment") -- recréée à chaque nouveau personnage (l'ancienne part avec lui)
					a0.Parent = rootPart
				end
				if not (a1 and a1.Parent == pad) then
					a1 = Instance.new("Attachment")
					a1.Position = Vector3.new(0, 1, 0)
					a1.Parent = pad
				end
				beam.Attachment0, beam.Attachment1 = a0, a1
				beam.Enabled = true
			else
				beam.Enabled = false
			end
			task.wait(0.3)
		end
		beam:Destroy()
		if a0 then
			a0:Destroy()
		end
		if a1 then
			a1:Destroy()
		end
	end)
	if not ok then
		warn("[Hub] guidage vers le portail abandonné : " .. tostring(err))
	end
end)
