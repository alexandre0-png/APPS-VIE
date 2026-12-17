-- ModuleScript : StarterPlayerScripts/UiKit (retours Studio n° 4 : refonte des menus intérieurs, un seul langage visuel)
-- Rendu CLIENT des icônes dessinées de ReplicatedStorage/UiIcons (pur, testé) et petites briques communes du style des menus v4 (UiStyle) partagées
-- par le menu principal (Client), la boutique des protections, l'échange et l'évolution :
--   UiKit.icon(parent, clé, taille, { tint = rgb })  : icône dessinée (Frames, UICorner, UIGradient) : plus jamais de « cube de couleur » vide ;
--   UiKit.medal(parent, taille)                     : mini-médaille de l'écusson de monnaie (même hexagone que CurrencyBadge) à la place de « 🪙 » ;
--   UiKit.egg(parent, tier, taille, Config)        : œuf de la boutique au rendu des œufs du monde (modèle 3D du carrousel dans un ViewportFrame,
--                                                     sur un motif 2D fidèle à Config.EggFx.looks qui sert de repli tant que le modèle n'est pas chargé) ;
--   UiKit.grad / UiKit.soft / UiKit.window / UiKit.button : dégradés, liserés et cadre de fenêtre v4.
-- Aucune erreur ne sort d'ici (pcall) : une icône qui échoue rend nil et l'appelant garde un texte. Aucune connexion permanente, aucun service réseau.
-- Style : pas de `+=`, pas de `continue` (lanceur lupa des tests).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local UiIcons = require(Shared:WaitForChild("UiIcons"))
local UiStyle = require(Shared:WaitForChild("UiStyle"))

local UiKit = {}
UiKit.UiIcons = UiIcons

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end
local function rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end
UiKit.rgb = rgb

-- Dessine une liste de primitives (UiIcons) dans `box` (Frame carré de `size` px). Chaque primitive peut porter sa couleur (p.rgb) ou un nom de couleur.
local function drawPrims(box, list, size, tint, z)
	for _, p in ipairs(list) do
		local c = p.rgb or UiIcons.color(p.c, tint)
		local w, h = math.max(1, p.w * size), math.max(1, p.h * size)
		if p.k == "h" then
			local side = p.w * size
			local hh = side * math.sqrt(3)
			local holder = make("Frame", {
				Name = "Hex",
				BackgroundTransparency = 1,
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(p.x * size, p.y * size),
				Size = UDim2.fromOffset(0, 0),
				ZIndex = z,
				Active = false,
			}, box)
			for _, rot in ipairs({ 0, 60, 120 }) do
				make("Frame", {
					AnchorPoint = Vector2.new(0.5, 0.5),
					Size = UDim2.fromOffset(side, hh),
					Rotation = rot,
					BackgroundColor3 = rgb(c),
					BackgroundTransparency = p.a or 0,
					BorderSizePixel = 0,
					ZIndex = z,
					Active = false,
				}, holder)
			end
		elseif p.k == "t" then
			make("TextLabel", {
				Name = "Txt",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(p.x * size, p.y * size),
				Size = UDim2.fromOffset(w, h),
				BackgroundTransparency = 1,
				Text = tostring(p.text or ""),
				TextColor3 = rgb(c),
				Font = Enum.Font.GothamBlack,
				TextSize = math.max(8, math.floor(h * 0.9)),
				ZIndex = z,
				Active = false,
			}, box)
		else
			local f = make("Frame", {
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.fromOffset(p.x * size, p.y * size),
				Size = UDim2.fromOffset(w, h),
				Rotation = p.rot or 0,
				BackgroundColor3 = rgb(c),
				BackgroundTransparency = p.k == "o" and 1 or (p.a or 0),
				BorderSizePixel = 0,
				ZIndex = z,
				Active = false,
			}, box)
			if (p.r or 0) > 0 then
				make("UICorner", { CornerRadius = UDim.new(p.r, 0) }, f)
			end
			if p.k == "o" then
				make("UIStroke", { Color = rgb(c), Thickness = math.max(1, (p.st or 0.08) * size), ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, f)
			elseif w * h >= 0.12 * size * size and (p.a or 0) < 0.5 then
				-- relief léger (dégradé multiplicatif blanc -> gris clair) seulement sur les grandes formes : peu d'instances
				make("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(205, 205, 205)), Rotation = 90 }, f)
			end
		end
	end
end

-- Icône dessinée `key` (UiIcons.SHAPES) de `size` px dans `parent`. opts = { tint = rgb, position = UDim2, anchor = Vector2, rotation, z, name }.
-- Retourne le cadre (transparent, Active = false) ou nil.
function UiKit.icon(parent, key, size, opts)
	opts = type(opts) == "table" and opts or {}
	local list = UiIcons.SHAPES[key] or UiIcons.SHAPES.dot
	local ok, box = pcall(function()
		local s = math.max(8, math.floor(tonumber(size) or 32))
		local z = opts.z or ((parent and parent:IsA("GuiObject")) and parent.ZIndex + 1 or 1)
		local f = make(
			"Frame",
			{ Name = opts.name or ("Icon_" .. tostring(key)), BackgroundTransparency = 1, Size = UDim2.fromOffset(s, s), ZIndex = z, Active = false, Rotation = opts.rotation or 0 },
			parent
		)
		if opts.position then
			f.Position = opts.position
		end
		if opts.anchor then
			f.AnchorPoint = opts.anchor
		end
		drawPrims(f, list, s, opts.tint, z)
		return f
	end)
	return ok and box or nil
end

-- Mini-médaille (monnaie du jeu) : même hexagone en relief que l'écusson du HUD (CurrencyBadge).
function UiKit.medal(parent, size, opts)
	return UiKit.icon(parent, "coin", size, opts)
end

-- Cherche l'œuf 3D du carrousel de la rareté `tier` dans le monde (tag EggCarouselEgg, attribut Tier) : modèle Blender soudé ou ovale de repli.
local function worldEgg(tier)
	for _, e in ipairs(CollectionService:GetTagged("EggCarouselEgg")) do
		if e:GetAttribute("Tier") == tier and e:IsA("BasePart") and e:IsDescendantOf(workspace) then
			return e
		end
	end
	return nil
end
UiKit.KEEP_IN_VIEWPORT =
	{ BasePart = true, Model = true, SpecialMesh = true, Decal = true, Texture = true, SurfaceAppearance = true, Attachment = true, WeldConstraint = true, Weld = true, Motor6D = true }
local function keepable(o)
	for cls in pairs(UiKit.KEEP_IN_VIEWPORT) do
		if o:IsA(cls) then
			return true
		end
	end
	return false
end

-- Œuf de la boutique : motif 2D fidèle (UiIcons.eggArt de Config.EggFx.looks) + modèle 3D du carrousel du monde dans un ViewportFrame quand il existe.
-- Retourne le cadre. Le modèle est COPIÉ (le carrousel du monde n'est jamais touché), ses invites, panneaux, lumières et particules sont retirés.
function UiKit.egg(parent, tier, size, Config, opts)
	opts = type(opts) == "table" and opts or {}
	local ok, box = pcall(function()
		local s = math.max(16, math.floor(tonumber(size) or 64))
		local z = opts.z or ((parent and parent:IsA("GuiObject")) and parent.ZIndex + 1 or 1)
		local f = make("Frame", { Name = "EggArt", BackgroundTransparency = 1, Size = UDim2.fromOffset(s, s), ZIndex = z, Active = false }, parent)
		if opts.position then
			f.Position = opts.position
		end
		if opts.anchor then
			f.AnchorPoint = opts.anchor
		end
		local look = Config and Config.eggLook and Config.eggLook(tier) or nil
		local tierColor = Config and Config.TIERS and Config.TIERS[tier] and Config.TIERS[tier].color or nil
		drawPrims(f, UiIcons.eggArt(look, tierColor), s, nil, z)
		if opts.model ~= false then
			local src = worldEgg(tier)
			if src then
				local vp = make("ViewportFrame", {
					Name = "EggModel",
					BackgroundTransparency = 1,
					Size = UDim2.fromScale(1, 1),
					ZIndex = z + 1,
					Ambient = Color3.fromRGB(200, 200, 210),
					LightColor = Color3.new(1, 1, 1),
					LightDirection = Vector3.new(-1, -1, -1),
					Active = false,
				}, f)
				local clone = src:Clone()
				for _, d in ipairs(clone:GetDescendants()) do
					if not keepable(d) then
						d:Destroy()
					end
				end
				-- positions gardées (dans un ViewportFrame les soudures ne recalent rien) : la caméra vise le centre de la boîte englobante
				clone.Anchored = true
				for _, d in ipairs(clone:GetDescendants()) do
					if d:IsA("BasePart") then
						d.Anchored = true
					end
				end
				local holder = Instance.new("Model")
				clone.Parent = holder
				holder.Parent = vp
				local bcf, ext = holder:GetBoundingBox()
				local r = math.max(ext.X, ext.Y, ext.Z, 0.5)
				local c0 = bcf.Position
				local cam = Instance.new("Camera")
				cam.FieldOfView = 30
				cam.CFrame = CFrame.lookAt(c0 + Vector3.new(r * 0.45, r * 0.35, r * 2.2), c0)
				cam.Parent = vp
				vp.CurrentCamera = cam
				-- le motif 2D reste derrière comme halo : seule la forme pleine est masquée quand le modèle est là
				for _, c in ipairs(f:GetChildren()) do
					if c ~= vp and c:IsA("Frame") then
						c.BackgroundTransparency = math.max(c.BackgroundTransparency, 0.82)
					end
				end
			end
		end
		return f
	end)
	return ok and box or nil
end

-- Dégradé vertical v4 d'une surface (kind : panel, header, card, tile, primary, ghost, rail) : la couleur de fond passe au blanc, le dégradé teinte.
function UiKit.grad(obj, kind, accent)
	local g = UiStyle.gradient(kind, accent)
	local ug = obj:FindFirstChild("SkinGradient") or make("UIGradient", { Name = "SkinGradient" }, obj)
	ug.Color = ColorSequence.new(rgb(g.top), rgb(g.bottom))
	ug.Rotation = g.rotation
	obj.BackgroundColor3 = Color3.new(1, 1, 1)
	obj.BackgroundTransparency = 0
	return ug
end
-- Liseré doux (un seul par objet).
function UiKit.soft(obj, color, transparency, thickness)
	local st = obj:FindFirstChild("SkinStroke") or make("UIStroke", { Name = "SkinStroke", ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, obj)
	st.Color = color
	st.Transparency = transparency or 0.5
	st.Thickness = thickness or 1.5
	return st
end
-- Cadre de fenêtre v4 (fond profond en dégradé, liseré teinté par l'accent, coins du panneau). Ne change ni la taille ni la position.
function UiKit.window(frame, accent)
	pcall(function()
		local a = type(accent) == "table" and accent or UiStyle.ACCENT.more
		UiKit.grad(frame, "panel")
		local old = frame:FindFirstChildOfClass("UIStroke")
		if old and old.Name ~= "SkinStroke" then
			old:Destroy()
		end
		UiKit.soft(frame, rgb(UiStyle.mix(UiStyle.COLORS.line, a, 0.45)), 0.2, 2)
		local cr = frame:FindFirstChildOfClass("UICorner") or make("UICorner", {}, frame)
		cr.CornerRadius = UDim.new(0, UiStyle.RADIUS.panel)
	end)
	return frame
end
-- Bouton v4 : couleur d'état (UiStyle.buttonState), coins, liseré doux. kind : "primary" | "ghost" | "danger" ; disabled : grisé.
function UiKit.button(btn, kind, accent, disabled)
	pcall(function()
		local st = UiStyle.buttonState(kind or "ghost", disabled and "disabled" or "idle", accent)
		btn.BackgroundColor3 = rgb(st.bg)
		btn.TextColor3 = rgb(st.text)
		local cr = btn:FindFirstChildOfClass("UICorner") or make("UICorner", {}, btn)
		cr.CornerRadius = UDim.new(0, UiStyle.RADIUS.button)
		UiKit.soft(btn, rgb(st.stroke), st.strokeT, 1.5)
	end)
	return btn
end

---------------------------------------------------------------- Identités de menu (refonte v5) : un style PAR menu (UiStyle.IDENTITY), dessiné en simples Frames
-- Plans purs de UiStyle (ornement de cadre, filet de titre, texture du bandeau) -> Frames sans entrée (Active = false) dans un calque « IdentityLayer » ;
-- rayons des coins du cadre, des cartes et des boutons ; liseré de carte. Aucun asset externe, aucun remote. Le calque se redessine si la taille change
-- (une seule connexion par cadre, détruite avec lui).
local function drawShapes(layer, list, accent)
	for _, sh in ipairs(list) do
		local f = make("Frame", {
			Name = "IdShape",
			BackgroundColor3 = rgb(UiStyle.toneColor(sh.tone, accent)),
			BackgroundTransparency = sh.a or 0,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(math.floor(sh.x + 0.5), math.floor(sh.y + 0.5)),
			Size = UDim2.fromOffset(math.max(1, math.floor(sh.w + 0.5)), math.max(1, math.floor(sh.h + 0.5))),
			Rotation = sh.rot or 0,
			ZIndex = 0,
			Active = false,
		}, layer)
		if sh.r and sh.r > 0 then
			make("UICorner", { CornerRadius = UDim.new(0, sh.r) }, f)
		end
	end
end
-- (Re)dessine le calque d'identité de `frame` (taille réelle w x h). opts = { headH = hauteur du bandeau (46), ruleY = ordonnée du filet }.
function UiKit.identityDraw(frame, key, opts)
	opts = type(opts) == "table" and opts or {}
	local id = UiStyle.IDENTITY[key] or UiStyle.IDENTITY.more
	local accent = UiStyle.accentOf(id.accent)
	local a = frame.AbsoluteSize
	local w, h = a.X, a.Y
	if w < 120 or h < 120 then
		return nil
	end
	local layer = frame:FindFirstChild("IdentityLayer")
	if layer then
		layer:ClearAllChildren()
	else
		layer = make("Frame", { Name = "IdentityLayer", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1), ZIndex = 0, Active = false }, frame)
	end
	local headH = opts.headH or 46
	if not opts.noHeader then
		drawShapes(layer, UiStyle.texturePlan(id.texture, w, headH), accent)
		drawShapes(layer, UiStyle.rulePlan(id.rule, w, opts.ruleY or (headH - 2), 16), accent)
	end
	drawShapes(layer, UiStyle.ornamentPlan(id.ornament, w, h), accent)
	layer:SetAttribute("IdKey", key)
	return layer
end
-- Applique l'identité `key` au cadre d'une fenêtre : coins, épaisseur du liseré, calque. Remplace l'appel à UiKit.window pour les fenêtres à part.
function UiKit.identity(frame, key, opts)
	local okI, errI = pcall(function()
		local id = UiStyle.IDENTITY[key] or UiStyle.IDENTITY.more
		local accent = UiStyle.accentOf(id.accent)
		UiKit.window(frame, accent)
		local cr = frame:FindFirstChildOfClass("UICorner")
		if cr then
			cr.CornerRadius = UDim.new(0, id.radius.panel)
		end
		local st = frame:FindFirstChild("SkinStroke")
		if st then
			st.Thickness = id.stroke
		end
		UiKit.identityDraw(frame, key, opts)
		if not frame:GetAttribute("IdBound") then
			frame:SetAttribute("IdBound", true)
			local lastW, lastH = 0, 0
			frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
				local s = frame.AbsoluteSize
				if math.abs(s.X - lastW) >= 4 or math.abs(s.Y - lastH) >= 4 then
					lastW, lastH = s.X, s.Y
					local okD, errD = pcall(UiKit.identityDraw, frame, frame:FindFirstChild("IdentityLayer") and frame.IdentityLayer:GetAttribute("IdKey") or key, opts)
					if not okD then
						warn("[UiKit.identity] redessin : " .. tostring(errD))
					end
				end
			end)
		end
	end)
	if not okI then
		warn("[UiKit.identity] " .. tostring(errI))
	end
	return frame
end
local function fixedOffsetH(o)
	local sz = o.Size
	if sz.Y.Scale == 0 and sz.Y.Offset > 0 then
		return sz.Y.Offset
	end
	return o.AbsoluteSize.Y
end
-- Boutons (forme et liseré) et cartes (coins et liseré d'accent) d'un conteneur, d'après l'identité. Les couleurs ne changent jamais (elles disent
-- « payable / grisé »). Ignore la croix, les pastilles rondes et les objets marqués IdFixed. Au plus UiKit.RESTYLE_MAX (4000) objets examinés ; au-delà, les suivants gardent leur style d'origine (limite documentée et testée).
UiKit.RESTYLE_MAX = 4000
function UiKit.restyle(container, key)
	local id = UiStyle.IDENTITY[key] or UiStyle.IDENTITY.more
	local accent = UiStyle.accentOf(id.accent)
	local n = 0
	local ok, err = pcall(function()
		for _, d in ipairs(container:GetDescendants()) do
			n = n + 1
			if n > UiKit.RESTYLE_MAX then
				break
			end
			if d:GetAttribute("IdFixed") == nil then
				if d:IsA("TextButton") and d.Name ~= "Close" then
					local cr = d:FindFirstChildOfClass("UICorner")
					local h = fixedOffsetH(d)
					if cr and h >= 28 and cr.CornerRadius.Scale == 0 and cr.CornerRadius.Offset >= 4 and cr.CornerRadius.Offset <= h / 2 + 1 then
						local shape = id.button
						local r = (shape == "pill") and math.floor(h / 2) or UiStyle.identityRadius(id, "button", h)
						cr.CornerRadius = UDim.new(0, r)
						local st = d:FindFirstChild("SkinStroke")
						if st then
							st.Thickness = id.buttonStroke
						end
					end
				elseif d:IsA("Frame") and d.Name ~= "IdEdge" and d.Name ~= "IdShape" and d.Name ~= "IdentityLayer" and d.BackgroundTransparency < 1 then
					local p = d.Parent
					local cr = d:FindFirstChildOfClass("UICorner")
					local h = fixedOffsetH(d)
					if cr and p and p:IsA("ScrollingFrame") and h >= 40 and d.AbsoluteSize.X >= 100 and cr.CornerRadius.Scale == 0 and cr.CornerRadius.Offset >= 8 and cr.CornerRadius.Offset <= 20
						and not d:FindFirstChildOfClass("UIListLayout") and not d:FindFirstChildOfClass("UIGridLayout") then
						cr.CornerRadius = UDim.new(0, UiStyle.identityRadius(id, "card", h))
						if id.edge ~= "none" and not d:FindFirstChild("IdEdge") then
							local box = make("Frame", { Name = "IdEdge", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = d.ZIndex + 1, Active = false, BorderSizePixel = 0 }, d)
							drawShapes(box, UiStyle.edgePlan(id.edge, math.max(d.AbsoluteSize.X, 100), h, cr.CornerRadius.Offset), accent)
							for _, c in ipairs(box:GetChildren()) do
								c.ZIndex = d.ZIndex + 1
							end
						end
					end
				end
			end
		end
	end)
	if not ok then
		warn("[UiKit.restyle] " .. tostring(err))
	end
	return ok
end
-- Restyle à chaque ouverture (Visible -> vrai) d'une fenêtre à part : ses cartes et boutons sont reconstruits à l'ouverture.
function UiKit.watch(frame, key)
	if frame:GetAttribute("IdWatch") then
		return
	end
	frame:SetAttribute("IdWatch", true)
	frame:GetPropertyChangedSignal("Visible"):Connect(function()
		if frame.Visible then
			task.defer(function()
				UiKit.restyle(frame, key)
			end)
		end
	end)
end

return UiKit
