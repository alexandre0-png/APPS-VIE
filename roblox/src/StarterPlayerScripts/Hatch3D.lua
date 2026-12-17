-- ModuleScript : StarterPlayerScripts/Hatch3D   (éclosion 3D)
-- Scène d'éclosion 3D INDÉPENDANTE du monde : un ViewportFrame plein écran (sa propre caméra, son propre éclairage Ambient / LightColor / LightDirection),
-- un socle 3D, un fond en dégradé aux couleurs de la rareté. Rien n'est posé dans workspace : ni brouillard, ni streaming, ni décor ne peuvent la gêner.
-- Déroulé et nombres : ReplicatedStorage/Shared/Hatch3DPlan (pur, testé) ; animation du pet : ReplicatedStorage/Shared/PetAnim (Hatch puis Happy).
--   l'œuf de la rareté (ReplicatedStorage.HatchModels.rN, publié par le serveur depuis oeuf_rN_eclosion : Coquille_haut, Coquille_bas, 6 Eclat) tombe,
--   tremble, se fend ; la coque se sépare (haut qui s'envole, bas qui s'enfonce, 6 éclats en arc) ; le pet (ReplicatedStorage.PetModels[indice]) sort à sa
--   place et joue Hatch puis Happy ; puis la carte : rareté, nom, gain, bouton « Continuer » (ou « Suivant (N) ») et « Tout passer ».
-- Éclosions multiples : file (Hatch3DPlan.push), version courte dès 2 en attente, version éclair dès 6 ; « Tout passer » résume le reste sur la carte.
-- Passer : tap / clic n'importe où, Espace, Entrée, bouton A (Hatch3DPlan.skipTo). Modèle absent : œuf et pet de repli construits ici (jamais d'écran vide).
-- Sûreté : tout le pas d'animation est sous pcall ; une erreur ferme la scène, rend chaque éclosion restante à deps.fallback (ancien écran 2D) et
-- désactive la 3D pour la session. onReveal et onDone de chaque élément sont appelés exactement une fois, quoi qu'il arrive.
--
-- API : local H = Hatch3D.new(deps) ; H.enqueue(item) ; H.skip() ; H.skipAll() ; H.busy() ; H.pending() ; H.destroy()
--   deps = { Plan, PetAnim, playerGui, RS = ReplicatedStorage, RunService, UserInputService, TweenService, reduced = bool, orient = function(petIdx) -> pitch, yaw, roll,
--            sound = function(event, item) (event : "shake" | "crack" | "reveal"), fallback = function(item) }
--   item = { r, petIdx, name, rarityText, color, color2, sub, emoji, sizeScale, onReveal, onDone, onSeen }
--   onSeen : appelé une fois si la scène a été jouée jusqu'à la carte SANS « Passer » (ni tap, ni bouton, ni « Tout passer ») ; jamais pour un élément résumé.
-- Bouton « Passer » toujours visible pendant l'animation (en plus du tap n'importe où).
-- Retour Studio du 2026-12-13 : le PET est le héros. Caméra stable cadrée grand sur le pet, qui tourne doucement au centre ; nom et rareté en PETIT
-- (<= 28 px) sous lui ; aucun liseré néon au sol, aucune étincelle, aucun effet livré à la séparation ; halo discret de la couleur de rareté dès Épique ;
-- fermeture automatique à plan.t.close (Rare ≈ 4 s, Épique 5 s, au-delà 5,5 à 6 s).
-- Pas de += ni de continue.
local Hatch3D = {}

local FONT = Enum.Font.GothamBold
local FONT_LIGHT = Enum.Font.GothamMedium

local function darken(c, k)
	return c:Lerp(Color3.new(0, 0, 0), k)
end

function Hatch3D.new(deps)
	local Plan, PetAnim = deps.Plan, deps.PetAnim
	local RS, RunService, UIS, TweenService = deps.RS, deps.RunService, deps.UserInputService, deps.TweenService
	local H = {}
	local queue = {}
	local cur = nil -- éclosion en cours : { item, plan, t, egg = {...}, pet = {...}, revealed, sounds = {}, cardShown, extra = {} }
	local disabled = false
	local conns = {}
	local btnSkip
	local gui, bg, glow, vp, cam, scene, flash, sparksF, hint, card, lblRarity, lblName, lblSub, lblExtra, btnNext, btnAll
	local FIT = { y = -16 } -- UI adaptative 2 : décalage bas de la carte (marge + barre d'accueil de l'iPhone), réglé par fitLayout

	local function safe(fn, ...)
		if type(fn) == "function" then
			local ok, err = pcall(fn, ...)
			if not ok then
				warn("[Hatch3D] rappel : " .. tostring(err))
			end
		end
	end

	-- Appelle onReveal puis onDone d'un élément (une seule fois chacun).
	local function settle(item, revealOnly)
		if not item.revealDone then
			item.revealDone = true
			safe(item.onReveal)
		end
		if not revealOnly and not item.doneDone then
			item.doneDone = true
			safe(item.onDone)
		end
	end

	local function tween(obj, sec, goal, style, dir)
		pcall(function()
			TweenService:Create(obj, TweenInfo.new(sec, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), goal):Play()
		end)
	end

	local function make(class, props, parent)
		local o = Instance.new(class)
		if props.Shape ~= nil then -- la forme d'abord : sinon la taille serait contrainte par l'ancienne forme
			o.Shape = props.Shape
		end
		for k, v in pairs(props) do
			if k ~= "Shape" then
				o[k] = v
			end
		end
		o.Parent = parent
		return o
	end

	---------------------------------------------------------------- Interface (construite une fois, réutilisée)
	local function build()
		if gui then
			return
		end
		gui = make("ScreenGui", { Name = "Hatch3D", ResetOnSpawn = false, IgnoreGuiInset = true, DisplayOrder = 60, Enabled = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling }, deps.playerGui)
		bg = make("TextButton", { Name = "Fond", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, AutoButtonColor = false, Text = "", ZIndex = 1 }, gui)
		make("UIGradient", { Name = "Degrade", Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(40, 50, 80), Color3.fromRGB(8, 10, 20)) }, bg)
		glow = make("Frame", {
			Name = "Halo",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.46),
			Size = UDim2.fromScale(0.55, 0.55),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BackgroundTransparency = 0.82,
			BorderSizePixel = 0,
			ZIndex = 2,
		}, gui)
		make("UIAspectRatioConstraint", { AspectRatio = 1 }, glow)
		make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, glow)
		make("UIGradient", { Name = "Fondu", Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.2), NumberSequenceKeypoint.new(1, 1) }) }, glow)
		vp = make("ViewportFrame", {
			Name = "Scene3D",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			ZIndex = 3,
			Ambient = Color3.fromRGB(150, 150, 165),
			LightColor = Color3.fromRGB(255, 250, 240),
			LightDirection = Vector3.new(0.45, -1, 0.7),
		}, gui)
		cam = make("Camera", { Name = "CameraEclosion", FieldOfView = 40 }, vp)
		vp.CurrentCamera = cam
		scene = make("Model", { Name = "Scene" }, vp)
		-- socle : disque sombre et liseré à la couleur de la rareté
		make("Part", {
			Name = "Socle",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.4, 9, 9),
			CFrame = CFrame.new(0, -0.2, 0) * CFrame.Angles(0, 0, math.pi / 2),
			Anchored = true,
			Color = Color3.fromRGB(45, 50, 70),
			Material = Enum.Material.SmoothPlastic,
		}, scene)
		make("Part", {
			Name = "Lisere",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.3, 9.8, 9.8),
			CFrame = CFrame.new(0, -0.3, 0) * CFrame.Angles(0, 0, math.pi / 2),
			Anchored = true,
			Color = Color3.fromRGB(255, 220, 120),
			Material = Enum.Material.SmoothPlastic,
			Transparency = 1, -- retour Studio : plus d'anneau lumineux au sol (gardé invisible : même structure de scène)
		}, scene)
		flash = make("Frame", { Name = "Eclair", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(1, 1, 1), BackgroundTransparency = 1, BorderSizePixel = 0, ZIndex = 6 }, gui)
		sparksF = make("Frame", { Name = "Etincelles", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 5 }, gui)
		hint = make("TextLabel", {
			Name = "Astuce",
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -18),
			Size = UDim2.fromOffset(320, 24),
			BackgroundTransparency = 1,
			Text = "Touchez pour passer",
			Font = FONT_LIGHT,
			TextSize = 16,
			TextColor3 = Color3.fromRGB(220, 225, 240),
			TextTransparency = 0.35,
			ZIndex = 7,
		}, gui)
		btnSkip = make(
			"TextButton",
			{
				Name = "Passer",
				AnchorPoint = Vector2.new(1, 0),
				Position = UDim2.new(1, -16, 0, 56),
				Size = UDim2.fromOffset(120, 44), -- lot 26 (P4-6) : 44 px (était 40)
				BackgroundColor3 = Color3.fromRGB(30, 34, 52),
				BackgroundTransparency = 0.2,
				Text = "Passer ⏭",
				Font = FONT,
				TextSize = 18,
				TextColor3 = Color3.new(1, 1, 1),
				ZIndex = 10,
			},
			gui
		)
		make("UICorner", { CornerRadius = UDim.new(0, 12) }, btnSkip)
		card = make("Frame", {
			Name = "Carte",
			Active = true,
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1.5, 0),
			Size = UDim2.new(0.9, 0, 0, 150),
			BackgroundColor3 = Color3.fromRGB(18, 22, 36),
			BackgroundTransparency = 1, -- légende discrète sous le pet (plus de grande carte)
			ZIndex = 8,
		}, gui)
		make("UISizeConstraint", { MaxSize = Vector2.new(420, 150) }, card)
		make("UIStroke", { Name = "Bord", Color = Color3.fromRGB(255, 220, 120), Thickness = 0, Transparency = 1 }, card)
		lblRarity = make("TextLabel", {
			Name = "Rarete",
			Position = UDim2.fromOffset(12, 0),
			Size = UDim2.new(1, -24, 0, 20),
			BackgroundTransparency = 1,
			Font = FONT,
			TextSize = 16,
			TextColor3 = Color3.new(1, 1, 1),
			TextStrokeTransparency = 0.4,
			Text = "",
			ZIndex = 9,
		}, card)
		lblName = make("TextLabel", {
			Name = "Nom",
			Position = UDim2.fromOffset(12, 20),
			Size = UDim2.new(1, -24, 0, 28),
			BackgroundTransparency = 1,
			Font = FONT,
			TextSize = 24, -- <= 28 px (retour Studio : texte petit, le pet est le héros)
			TextStrokeTransparency = 0.5,
			TextColor3 = Color3.new(1, 1, 1),
			Text = "",
			ZIndex = 9,
		}, card)
		lblSub = make("TextLabel", {
			Name = "Infos",
			Position = UDim2.fromOffset(12, 48),
			Size = UDim2.new(1, -24, 0, 18),
			BackgroundTransparency = 1,
			Font = FONT_LIGHT,
			TextSize = 14,
			TextColor3 = Color3.fromRGB(200, 210, 230),
			Text = "",
			ZIndex = 9,
		}, card)
		lblExtra = make("TextLabel", {
			Name = "Aussi",
			Position = UDim2.fromOffset(12, 66),
			Size = UDim2.new(1, -24, 0, 30),
			BackgroundTransparency = 1,
			Font = FONT_LIGHT,
			TextSize = 13,
			TextWrapped = true,
			TextColor3 = Color3.fromRGB(170, 180, 205),
			Text = "",
			ZIndex = 9,
		}, card)
		btnNext = make("TextButton", {
			Name = "Continuer",
			AnchorPoint = Vector2.new(1, 1),
			Position = UDim2.new(1, -12, 1, -12),
			Size = UDim2.fromOffset(150, 40),
			BackgroundColor3 = Color3.fromRGB(70, 200, 110),
			Text = "Continuer",
			Font = FONT,
			TextSize = 17,
			TextColor3 = Color3.fromRGB(10, 30, 15),
			ZIndex = 10,
		}, card)
		make("UICorner", { CornerRadius = UDim.new(0, 12) }, btnNext)
		btnAll = make("TextButton", {
			Name = "ToutPasser",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 12, 1, -12),
			Size = UDim2.fromOffset(140, 40),
			BackgroundColor3 = Color3.fromRGB(60, 66, 90),
			Text = "Tout passer",
			Font = FONT,
			TextSize = 16,
			TextColor3 = Color3.new(1, 1, 1),
			ZIndex = 10,
			Visible = false,
		}, card)
		make("UICorner", { CornerRadius = UDim.new(0, 12) }, btnAll)

		conns[#conns + 1] = bg.Activated:Connect(function()
			H.skip()
		end)
		conns[#conns + 1] = btnSkip.Activated:Connect(function()
			H.skip()
		end)
		conns[#conns + 1] = btnNext.Activated:Connect(function()
			H.next()
		end)
		conns[#conns + 1] = btnAll.Activated:Connect(function()
			H.skipAll()
		end)
		conns[#conns + 1] = UIS.InputBegan:Connect(function(input)
			if not (gui and gui.Enabled) then
				return
			end
			local k = input.KeyCode
			if k == Enum.KeyCode.Space or k == Enum.KeyCode.Return or k == Enum.KeyCode.ButtonA then
				H.skip()
			end
		end)
	end

	---------------------------------------------------------------- UI adaptative 2 : légende, « Passer » et astuce à la taille de l'appareil (UiStyle.hatchFit)
	-- Téléphone : carte compacte (<= 70 % de la largeur, 112 px : texte à gauche, boutons empilés à droite), nom <= 22 px, « Passer » sous la barre Roblox,
	-- marges d'encoche ; partout : boutons de 44 px (avant 40). Sans deps.UiStyle / deps.deviceClass (tests) : disposition d'origine.
	local function fitLayout()
		local US = deps.UiStyle
		if not (US and type(US.hatchFit) == "function" and type(deps.deviceClass) == "function" and gui and card) then
			return
		end
		pcall(function()
			local a = gui.AbsoluteSize
			if a.X < 50 or a.Y < 50 then
				return
			end
			local F = US.hatchFit(a.X, a.Y, deps.deviceClass(a.X, a.Y))
			local function put(o, r)
				o.AnchorPoint = Vector2.new(0, 0)
				o.Position, o.Size = UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
			end
			FIT.y = -(F.safe.b + US.HATCH.margin)
			card.Size = UDim2.fromOffset(F.card.w, F.card.h)
			if card.Position.Y.Scale < 1.2 then -- carte déjà affichée (rotation) : recalée tout de suite
				card.Position = UDim2.new(0.5, 0, 1, FIT.y)
			end
			put(lblRarity, F.rows.rarity)
			put(lblName, F.rows.name)
			put(lblSub, F.rows.sub)
			put(lblExtra, F.rows.extra)
			put(btnNext, F.rows.next)
			put(btnAll, F.rows.all)
			put(btnSkip, F.skip)
			put(hint, F.hint)
			lblRarity.TextSize, lblName.TextSize, lblSub.TextSize, lblExtra.TextSize = F.text.rarity, F.text.name, F.text.sub, F.text.extra
			btnNext.TextSize, btnAll.TextSize, btnSkip.TextSize, hint.TextSize = F.text.next, F.text.all, F.text.skip, F.text.hint
			lblName.TextTruncate, lblSub.TextTruncate = Enum.TextTruncate.AtEnd, Enum.TextTruncate.AtEnd
		end)
	end

	---------------------------------------------------------------- Œuf : modèle publié (oeuf_rN_eclosion) ou repli
	-- Ramène un modèle à la hauteur h, pivot au centre bas de sa boîte, posé en (0, 0, 0). Retourne la hauteur réelle.
	local function fitOnFloor(model, h)
		model.PrimaryPart = nil
		model.WorldPivot = CFrame.new(model:GetPivot().Position) -- repère aligné sur les axes (modèles livrés debout, devant -Z)
		local _, size = model:GetBoundingBox()
		if size.Y > 0.01 then
			-- garde-fou (audit modèles) : hauteur h, mais emprise <= 3 h (un modèle plat ou couché ne remplit jamais l'écran)
			local k = h / size.Y
			local span = math.max(size.X, size.Z)
			if span * k > 3 * h and span > 0 then
				k = 3 * h / span
			end
			model:ScaleTo(model:GetScale() * k)
		end
		local cf, size2 = model:GetBoundingBox()
		model.WorldPivot = CFrame.new(cf.Position - Vector3.new(0, size2.Y / 2, 0))
		model:PivotTo(CFrame.new())
		return size2.Y
	end

	-- Ellipsoïde (Part + SpecialMesh sphère) : une Part « Ball » est toujours une sphère parfaite.
	local function ellipsoid(name, size, cf, color, parent)
		local p = make("Part", { Name = name, Size = size, CFrame = cf, Color = color, Material = Enum.Material.SmoothPlastic, Anchored = true }, parent)
		make("SpecialMesh", { MeshType = Enum.MeshType.Sphere }, p)
		return p
	end

	local function fallbackEgg(item)
		local m = Instance.new("Model")
		m.Name = "OeufRepli"
		local c = item.color or Color3.new(1, 1, 1)
		ellipsoid("Coquille_bas", Vector3.new(2.4, 1.9, 2.4), CFrame.new(0, 0.95, 0), c, m)
		ellipsoid("Coquille_haut", Vector3.new(2.2, 2.0, 2.2), CFrame.new(0, 2.0, 0), c:Lerp(Color3.new(1, 1, 1), 0.15), m)
		for i = 1, Plan.SHARDS do
			local a = (i - 1) / Plan.SHARDS * 2 * math.pi
			make("WedgePart", {
				Name = "Eclat",
				Size = Vector3.new(0.1, 0.45, 0.4),
				CFrame = CFrame.new(math.cos(a) * 0.9, 1.6, math.sin(a) * 0.9) * CFrame.Angles(a, a * 2, 0),
				Color = c,
				Material = Enum.Material.SmoothPlastic,
			}, m)
		end
		return m
	end

	local function setupEgg(item)
		local folder = RS:FindFirstChild("HatchModels")
		local tpl = folder and folder:FindFirstChild("r" .. tostring(item.r))
		local model = (tpl and tpl:IsA("Model")) and tpl:Clone() or fallbackEgg(item)
		local parts = {}
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored, d.CanCollide, d.CastShadow = true, false, false
				parts[#parts + 1] = d
			end
		end
		fitOnFloor(model, Plan.EGG_HEIGHT)
		local egg = { model = model, pieces = {}, hasTop = false }
		for _, p in ipairs(parts) do
			local kind = Plan.partKind(p.Name)
			if kind == "top" then
				egg.hasTop = true
			end
			egg.pieces[#egg.pieces + 1] = { p = p, kind = kind, rest = p.CFrame, tr = p.Transparency }
		end
		local shardN = 0
		for _, pc in ipairs(egg.pieces) do
			if pc.kind == "shard" then
				shardN = shardN + 1
				pc.idx = ((shardN - 1) % Plan.SHARDS) + 1
				pc.p.Transparency = 1 -- les éclats n'existent qu'à la séparation
			elseif pc.kind == "other" and not egg.hasTop then
				pc.kind = "bottom" -- modèle sans coupe : l'œuf entier se comporte comme le bas
			end
		end
		model.Parent = scene
		return egg
	end

	---------------------------------------------------------------- Pet : copie publiée (PetModels) ou repli
	local function setupPet(item)
		local folder = RS:FindFirstChild("PetModels")
		local tpl = folder and item.petIdx and folder:FindFirstChild(tostring(item.petIdx))
		local model
		if tpl and tpl:IsA("Model") then
			model = tpl:Clone()
		else
			model = Instance.new("Model")
			model.Name = "PetRepli"
			local c = item.color or Color3.new(1, 1, 1)
			ellipsoid("Corps", Vector3.new(2, 1.8, 2), CFrame.new(0, 0.9, 0), c, model)
			ellipsoid("Tete", Vector3.new(1.3, 1.3, 1.3), CFrame.new(0, 2.0, -0.4), c:Lerp(Color3.new(1, 1, 1), 0.2), model)
		end
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored, d.CanCollide, d.CastShadow = true, false, false
			end
		end
		if type(deps.orient) == "function" and item.petIdx then -- corrections d'orientation par espèce (Config.petOrient), comme au monde
			local okO, pitch, yaw, roll = pcall(deps.orient, item.petIdx)
			if okO and type(pitch) == "number" and (pitch ~= 0 or yaw ~= 0 or roll ~= 0) then
				local c0 = CFrame.new(model:GetBoundingBox().Position)
				model.PrimaryPart = nil
				model.WorldPivot = c0
				model:PivotTo(c0 * CFrame.Angles(pitch, yaw, roll):Inverse())
			end
		end
		local s = item.sizeScale
		s = (type(s) == "number" and s == s) and math.clamp(s, 0.7, 1.4) or 1
		local h = fitOnFloor(model, Plan.PET_HEIGHT * s)
		local root, best = nil, -1
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				local v = d.Size.X * d.Size.Y * d.Size.Z
				if v > best then
					root, best = d, v
				end
			end
		end
		local anim = PetAnim.new(model, { mode = "cframe", manual = true, root = root })
		return { model = model, anim = anim, h = h }
	end

	---------------------------------------------------------------- Effets d'interface
	local function doFlash(strength)
		flash.BackgroundTransparency = 1 - 0.75 * math.clamp(strength, 0, 1)
		tween(flash, 0.45, { BackgroundTransparency = 1 })
	end

	local function sparks(n, color)
		for i = 1, n do
			local a = (i / n) * 2 * math.pi + math.random() * 0.4
			local sz = math.random(10, 18)
			local s = make("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromScale(0.5, 0.45),
				Size = UDim2.fromOffset(sz, sz),
				Rotation = 45,
				BackgroundColor3 = (i % 3 == 0) and Color3.new(1, 1, 1) or color,
				BorderSizePixel = 0,
				ZIndex = 5,
			}, sparksF)
			local r = 0.22 + math.random() * 0.14
			tween(s, 0.7 + math.random() * 0.3, { Position = UDim2.fromScale(0.5 + math.cos(a) * r, 0.45 + math.sin(a) * r * 0.9), BackgroundTransparency = 1, Rotation = 45 + math.random(-180, 180) })
			task.delay(1.2, function()
				s:Destroy()
			end)
		end
	end

	---------------------------------------------------------------- Lot 19 : effets livrés (FxModels) : éclat + poussière à la séparation, aura Doré / Néon
	-- Copie du modèle d'effet `key` (ReplicatedStorage.FxModels, publié par le serveur), ancrée, sans collision ni ombre, ramenée à la hauteur h ; nil si absent.
	local function fxClone(key, h)
		local folder = RS:FindFirstChild("FxModels")
		local tpl = key and folder and folder:FindFirstChild(key)
		if not (tpl and tpl:IsA("Model")) then
			return nil
		end
		local m = tpl:Clone()
		local parts = {}
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored, d.CanCollide, d.CastShadow = true, false, false
				parts[#parts + 1] = { p = d, tr = d.Transparency }
			end
		end
		m.PrimaryPart = nil
		local cf, size = m:GetBoundingBox()
		m.WorldPivot = CFrame.new(cf.Position)
		if size.Y > 0.01 then
			m:ScaleTo(m:GetScale() * h / size.Y)
		end
		return { model = m, parts = parts, base = m:GetScale() }
	end
	local function spawnBurst()
		if not cur or cur.plan.fx == false then -- retour Studio : aucun éclat / poussière au sol à la séparation
			return
		end
		local keys = Plan.fxKeys(cur.item.r, cur.item.secret == true, cur.item.mut)
		cur.fx = cur.fx or {}
		for _, k in ipairs({ keys.burst, keys.dust }) do
			local ok, fx = pcall(fxClone, k, Plan.EGG_HEIGHT * (k == keys.dust and 0.9 or 1.4))
			if ok and fx then
				fx.t0 = cur.t
				fx.y = k == keys.dust and 0.3 or Plan.EGG_HEIGHT * 0.55
				fx.model:PivotTo(CFrame.new(0, fx.y, 0))
				fx.model.Parent = scene
				cur.fx[#cur.fx + 1] = fx
			end
		end
	end
	local function spawnAura(pet)
		if not (cur and pet) or cur.aura then
			return
		end
		local keys = Plan.fxKeys(cur.item.r, cur.item.secret == true, cur.item.mut)
		if keys.aura then
			local ok, fx = pcall(fxClone, keys.aura, (pet.h or 2) * 1.35)
			if ok and fx then
				fx.model.Parent = scene
				cur.aura = fx
			end
		end
	end
	local function stepFx(t, pet)
		if cur.fx then
			for i = #cur.fx, 1, -1 do
				local fx = cur.fx[i]
				local sc, tr, done = Plan.fxAt(t - fx.t0)
				if done then
					pcall(function()
						fx.model:Destroy()
					end)
					table.remove(cur.fx, i)
				else
					pcall(function()
						fx.model:ScaleTo(fx.base * sc)
						fx.model:PivotTo(CFrame.new(0, fx.y, 0) * CFrame.Angles(0, t * 1.5, 0))
						for _, pp in ipairs(fx.parts) do
							pp.p.Transparency = pp.tr + (1 - pp.tr) * tr
						end
					end)
				end
			end
		end
		if cur.aura and pet then
			pcall(function()
				cur.aura.model:PivotTo(CFrame.new(0, (pet.h or 2) * 0.5, 0) * CFrame.Angles(0, t * 0.8, 0))
			end)
		end
	end
	local function clearFx()
		if not cur then
			return
		end
		for _, fx in ipairs(cur.fx or {}) do
			pcall(function()
				fx.model:Destroy()
			end)
		end
		cur.fx = nil
		if cur.aura then
			pcall(function()
				cur.aura.model:Destroy()
			end)
			cur.aura = nil
		end
	end

	local function clearScene()
		pcall(clearFx)
		if cur then
			if cur.pet then
				pcall(function()
					cur.pet.anim:Destroy()
				end)
				pcall(function()
					cur.pet.model:Destroy()
				end)
			end
			if cur.egg then
				pcall(function()
					cur.egg.model:Destroy()
				end)
			end
		end
		for _, c in ipairs(sparksF:GetChildren()) do
			c:Destroy()
		end
	end

	local function showCard()
		local item, plan = cur.item, cur.plan
		cur.cardShown = true
		lblRarity.Text = item.rarityText or ""
		lblRarity.TextColor3 = item.color or Color3.new(1, 1, 1)
		lblName.Text = item.name or ""
		lblSub.Text = item.sub or ""
		if #cur.extra > 0 then
			local names = {}
			for i = 1, math.min(6, #cur.extra) do
				names[i] = cur.extra[i].name or "?"
			end
			local more = #cur.extra > 6 and (" (+" .. (#cur.extra - 6) .. ")") or ""
			lblExtra.Text = "Et aussi : " .. table.concat(names, ", ") .. more
		else
			lblExtra.Text = ""
		end
		btnNext.Text = Plan.continueLabel(#queue)
		btnAll.Visible = #queue > 0
		btnAll.Text = "Tout passer (" .. #queue .. ")"
		local stroke = card:FindFirstChild("Bord")
		if stroke then
			stroke.Color = item.color or stroke.Color
		end
		hint.Visible = false
		btnSkip.Visible = false
		if not cur.skipped and not cur.seenSent then -- scène vue en entier (aucun « Passer ») : plancher d'animation (HatchFloor, validé par le serveur)
			cur.seenSent = true
			safe(item.onSeen)
		end
		card.Position = UDim2.new(0.5, 0, 1.5, 0)
		tween(card, plan.mode == "burst" and 0.15 or 0.35, { Position = UDim2.new(0.5, 0, 1, FIT.y) }, Enum.EasingStyle.Back)
	end

	local function sound(event)
		if cur and not cur.sounds[event] then
			cur.sounds[event] = true
			safe(deps.sound, event, cur.item)
		end
	end

	---------------------------------------------------------------- Pas d'animation (une image)
	local function step(dt)
		local plan = cur.plan
		cur.t = cur.t + dt
		local t = cur.t
		local egg, pet = cur.egg, cur.pet
		local H0 = Plan.EGG_HEIGHT
		-- caméra : cadrage sur l'œuf puis sur le pet, léger balancement, « punch » à la révélation
		local focusH = H0
		if pet and t >= plan.t.reveal then -- cadrage glissé de l'œuf vers le pet en 0,5 s
			local k = math.min(1, (t - plan.t.reveal) / 0.5)
			focusH = H0 + (math.max(pet.h, H0 * 0.8) - H0) * k
		end
		local margin = 1.9
		if pet and t >= plan.t.reveal then -- le pet remplit l'écran (marge plus serrée) une fois sorti
			margin = 1.9 + ((plan.camera.petMargin or 1.9) - 1.9) * math.min(1, (t - plan.t.reveal) / 0.5)
		end
		local dist = Plan.frameDistance(focusH, plan.camera.fov, margin)
		local punch = 0
		if t >= plan.t.reveal and t < plan.t.reveal + 0.6 then
			punch = math.sin((t - plan.t.reveal) / 0.6 * math.pi) * plan.camera.punch
		end
		dist = dist * (1 - punch)
		local ang = math.sin(t * 0.7) * plan.camera.orbit
		local target = Vector3.new(0, focusH * 0.5, 0)
		local eye = Vector3.new(math.sin(ang) * dist, focusH * 0.5 + dist * plan.camera.height, -math.cos(ang) * dist)
		cam.FieldOfView = plan.camera.fov
		cam.CFrame = CFrame.lookAt(eye, target)
		-- œuf
		if egg then
			local rx, rz, hop = Plan.shakeAt(plan, t)
			local eggCf = CFrame.new(0, (Plan.appearY(plan, t) + hop) * H0, 0) * CFrame.Angles(rx, 0, rz)
			for _, pc in ipairs(egg.pieces) do
				local p = pc.p
				if pc.kind == "shard" then
					local x, y, z, a = Plan.shardAt(plan, pc.idx, t)
					if a <= 0 then
						p.Transparency = 1
					else
						local sp = plan.shards[pc.idx].spin
						p.CFrame = CFrame.new(x, y, z) * CFrame.new(pc.rest.Position) * CFrame.Angles(sp[1] * a, sp[2] * a, sp[3] * a) * pc.rest.Rotation
						p.Transparency = a > 0.7 and math.min(1, pc.tr + (a - 0.7) / 0.3) or pc.tr
					end
				elseif pc.kind == "top" then
					local dx, dy, rot, tr = Plan.topAt(plan, t)
					if t < plan.t.split then
						p.CFrame = eggCf * pc.rest
					else
						p.CFrame = CFrame.new(dx, dy, 0) * CFrame.new(pc.rest.Position) * CFrame.Angles(rot * 0.35, 0, rot) * pc.rest.Rotation
					end
					p.Transparency = pc.tr + (1 - pc.tr) * tr
				else
					local dy, tr = Plan.bottomAt(plan, t)
					p.CFrame = (t < plan.t.split and eggCf or CFrame.new(0, dy, 0)) * pc.rest
					p.Transparency = pc.tr + (1 - pc.tr) * tr
				end
			end
		end
		-- sons et lumière des phases
		if t >= plan.t.shake then
			sound("shake")
		end
		if t >= plan.t.crack and not cur.cracked then
			cur.cracked = true
			sound("crack")
			tween(vp, 0.2, { LightColor = Color3.new(1, 1, 1):Lerp(cur.item.color or Color3.new(1, 1, 1), 0.25), Ambient = Color3.fromRGB(190, 190, 200) })
		end
		if t >= plan.t.split and not cur.split then
			cur.split = true
			doFlash(plan.light.flash)
			pcall(spawnBurst)
		end
		if t >= plan.t.reveal and not cur.revealed then
			cur.revealed = true
			sound("reveal")
			settle(cur.item, true)
			if plan.sparks > 0 then
				sparks(plan.sparks, cur.item.color or Color3.new(1, 1, 1))
			end
			if plan.showcase and type(Plan.showcaseAt) == "function" then -- retours Studio 4 : grande rareté, le pet sort en silhouette (lumière montée pas à pas plus bas)
				vp.LightColor, vp.Ambient = Color3.fromRGB(26, 26, 34), Color3.fromRGB(8, 8, 12)
			else
				if plan.halo then -- halo discret de la couleur de rareté (raretés élevées seulement)
					tween(glow, 0.4, { BackgroundTransparency = 0.72, Size = UDim2.fromScale(0.6, 0.6) })
				end
				tween(vp, 0.6, { LightColor = Color3.fromRGB(255, 250, 240), Ambient = Color3.fromRGB(160, 160, 172) })
			end
		end
		if cur.revealed and plan.showcase and not cur.lit and type(Plan.showcaseAt) == "function" then -- révélation progressive : silhouette -> pet éclairé, halo qui s'ouvre
			local k = Plan.showcaseAt(plan, t) or 1
			local tint = cur.item.color or Color3.new(1, 1, 1)
			vp.LightColor = Color3.fromRGB(26, 26, 34):Lerp(Color3.fromRGB(255, 250, 240):Lerp(tint, 0.15), k)
			vp.Ambient = Color3.fromRGB(8, 8, 12):Lerp(Color3.fromRGB(160, 160, 172), k)
			glow.BackgroundTransparency = 1 - 0.28 * k
			glow.Size = UDim2.fromScale(0.3 + 0.3 * k, 0.3 + 0.3 * k)
			if k >= 1 then
				cur.lit = true
			end
		end
		-- pet
		if pet then
			local dy, rot, visible = Plan.petAt(plan, t)
			if visible then
				if pet.model.Parent ~= scene then
					pet.model.Parent = scene
				end
				local state = Plan.petState(plan, t)
				if t > plan.t.card + 2.5 then
					state = "Idle"
				end
				if state then
					pet.anim:Play(state)
				end
				local hopY = PetAnim.rootHop(pet.anim.state, pet.anim.t) * pet.h
				local face = CFrame.lookAt(Vector3.zero, Vector3.new(eye.X, 0, eye.Z)) -- museau (-Z) vers la caméra
				pet.model:PivotTo(CFrame.new(0, dy * pet.h + hopY, 0) * face * CFrame.Angles(0, rot + Plan.petSpinAt(plan, t), 0)) -- rotation douce au centre
				pet.anim:Step(dt)
				if cur.aura == nil and cur.revealed then
					pcall(spawnAura, pet)
				end
			end
		end
		pcall(stepFx, t, pet)
		-- halo qui respire
		glow.Rotation = t * 20
		-- carte et enchaînement
		if t >= plan.t.card and not cur.cardShown then
			showCard()
		end
		if cur.cardShown and t >= (plan.t.close or math.huge) and (plan.mode == "normal" or #queue > 0) then -- fermeture seule (durée totale par rareté)
			H.next()
		end
	end

	local stepConn = nil
	local startNext -- défini plus bas

	local function stopLoop()
		if stepConn then
			stepConn:Disconnect()
			stepConn = nil
		end
	end

	-- Erreur : tout est rendu, la 3D est coupée pour la session, l'ancien écran prend le relais pour le reste de la file.
	local function fail(err)
		warn("[Hatch3D] désactivée pour la session : " .. tostring(err))
		disabled = true
		stopLoop()
		local item = cur and cur.item
		pcall(clearScene)
		cur = nil
		if gui then
			gui.Enabled = false
		end
		if item then
			settle(item)
		end
		local rest = queue
		queue = {}
		for _, it in ipairs(rest) do
			if type(deps.fallback) == "function" then
				safe(deps.fallback, it)
			else
				settle(it)
			end
		end
	end

	local function loop(dt)
		if not cur then
			stopLoop()
			return
		end
		local ok, err = pcall(step, math.min(dt, 0.1))
		if not ok then
			fail(err)
		end
	end

	startNext = function()
		if #queue == 0 then
			cur = nil
			stopLoop()
			if gui then
				gui.Enabled = false
			end
			return
		end
		local item = table.remove(queue, 1)
		local ok, err = pcall(function()
			build()
			local plan = Plan.plan(item.r, { mode = Plan.queueMode(#queue), reduced = deps.reduced == true, seed = (item.petIdx or 1) * 131 + item.r * 7 + os.clock() * 10 })
			cur = { item = item, plan = plan, t = 0, sounds = {}, extra = {} }
			local c = item.color or Color3.fromRGB(255, 220, 120)
			local grad = bg:FindFirstChild("Degrade")
			if grad then
				grad.Color = ColorSequence.new(darken(c, 0.55), darken(c, 0.92))
			end
			glow.BackgroundColor3 = c:Lerp(Color3.new(1, 1, 1), 0.3)
			glow.BackgroundTransparency = plan.halo and 0.86 or 1 -- aucun halo sous Épique
			glow.Size = UDim2.fromScale(0.5, 0.5)
			local rim = scene:FindFirstChild("Lisere")
			if rim then
				rim.Color = c
			end
			vp.LightColor = Color3.fromRGB(255, 250, 240)
			vp.Ambient = Color3.fromRGB(150, 150, 165)
			flash.BackgroundTransparency = 1
			card.Position = UDim2.new(0.5, 0, 1.5, 0)
			hint.Visible = true
			btnSkip.Visible = true
			cur.egg = setupEgg(item)
			cur.pet = setupPet(item)
			fitLayout()
			if not FIT.conn and deps.UiStyle then -- rotation pendant l'éclosion : la légende suit
				FIT.conn = gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitLayout)
				conns[#conns + 1] = FIT.conn
			end
			gui.Enabled = true
			if not stepConn then
				stepConn = RunService.RenderStepped:Connect(loop)
			end
			step(0)
		end)
		if not ok then
			if cur and cur.item == item then -- scène à moitié construite : retirée, l'élément repasse en tête de file pour le repli 2D
				pcall(clearScene)
				cur = nil
			end
			table.insert(queue, 1, item)
			fail(err)
		end
	end

	---------------------------------------------------------------- API
	function H.enqueue(item)
		if type(item) ~= "table" then
			return false
		end
		item.r = math.clamp(math.floor(tonumber(item.r) or 1), 1, 10)
		if disabled then
			return false
		end
		local dropped = Plan.push(queue, item, Plan.MAX_QUEUE)
		for _, d in ipairs(dropped) do -- trop d'éclosions d'un coup : les plus anciennes sont résumées sur la carte en cours, sans animation
			settle(d)
			if cur then
				cur.extra[#cur.extra + 1] = d
			end
		end
		if cur == nil then
			startNext()
		elseif cur.cardShown then
			btnNext.Text = Plan.continueLabel(#queue)
			btnAll.Visible = #queue > 0
			btnAll.Text = "Tout passer (" .. #queue .. ")"
		end
		return true
	end

	-- Ferme l'éclosion en cours (carte affichée ou non) et passe à la suivante.
	function H.next()
		if not cur then
			return
		end
		local item = cur.item
		pcall(clearScene)
		cur = nil
		settle(item)
		startNext()
	end

	function H.skip()
		if not cur then
			return
		end
		local to = Plan.skipTo(cur.plan, cur.t)
		if to == "close" then
			H.next()
		elseif type(to) == "number" and to > cur.t then
			cur.skipped = true -- « Passer » : la scène ne compte pas comme vue (plancher d'animation)
			local ok, err = pcall(step, to - cur.t)
			if not ok then
				fail(err)
			end
		end
	end

	-- Tout passer : l'éclosion en cours va à sa carte, chaque éclosion en attente est révélée sans animation et résumée sur la carte.
	function H.skipAll()
		if not cur then
			return
		end
		local rest = queue
		queue = {}
		for _, it in ipairs(rest) do
			settle(it)
			cur.extra[#cur.extra + 1] = it
		end
		if cur.t < cur.plan.t.card then
			cur.skipped = true
			local ok, err = pcall(step, cur.plan.t.card - cur.t)
			if not ok then
				fail(err)
				return
			end
		end
		showCard()
	end

	function H.busy()
		return cur ~= nil
	end

	function H.pending()
		return #queue
	end

	function H.enabled()
		return not disabled
	end

	function H.destroy()
		stopLoop()
		if cur then
			local item = cur.item
			pcall(clearScene)
			cur = nil
			settle(item)
		end
		for _, it in ipairs(queue) do
			settle(it)
		end
		queue = {}
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		conns = {}
		FIT.conn = nil
		if gui then
			gui:Destroy()
			gui = nil
		end
	end

	return H
end

return Hatch3D
