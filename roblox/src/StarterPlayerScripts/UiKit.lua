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

return UiKit
