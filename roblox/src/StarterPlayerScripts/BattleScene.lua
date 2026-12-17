-- ModuleScript : StarterPlayerScripts/BattleScene   (refonte de la présentation du combat, vue face à face)
-- Construit l'écran de combat : une scène 3D dans un ViewportFrame (fond de ciel, sol de sable ou d'herbe, décor en arc, deux socles circulaires lumineux, une créature
-- par camp : copie du modèle Blender du pet publiée par le serveur dans ReplicatedStorage.PetModels si elle tient dans le budget, sinon créature procédurale ;
-- caméra fixe en léger angle), la carte de l'adversaire (haut à droite : nom, niveau, barre de PV verte, points d'état de l'équipe), la carte du
-- joueur (bas à gauche : nom, niveau, PV chiffrés, points d'état, pastilles de charge), le bandeau de journal (bas) et les boutons d'action (bas à droite : Attaque,
-- Spécial n/5, Changer, Fuir). TOUTE la disposition vient du module pur ReplicatedStorage/BattleLayout (testé) ; ici : uniquement des instances.
-- Le client N'ENVOIE QU'UNE INTENTION (« attack », « skill », « swapN », abandon) : le serveur revalide tout, rien ne change dans le protocole.
-- Plafond : BattleLayout.MAX_INSTANCES (220) instances vivantes pour la scène ; tout est détruit par destroy() (aucune fuite : boucles arrêtées, racine détruite).
-- Sur mobile (`reduced`) : moitié du décor, ni colonne de lumière ni balancement. Aucune erreur ne sort d'ici (create retourne nil si la construction échoue).
-- Pas de += ni de continue (lanceur lupa).
local BattleScene = {}

local FONT = Enum.Font.GothamBold

local function rgb(t)
	return Color3.fromRGB(t[1], t[2], t[3])
end

-- o = { gui, Config, Battle, Layout, player, payload (message « start »), view, foeName, floor, reduced, iconUrl = fn(clé) -> url|nil, specialState = fn(unité) -> état,
--       fire = fn(action, arg), onChosen = fn() (un choix vient d'être envoyé), onFlee = fn(), safe = { l, t, r, b } (optionnel) }
function BattleScene.create(o)
	if type(o) ~= "table" or type(o.view) ~= "table" or type(o.view.sides) ~= "table" or type(o.view.sides[1]) ~= "table" or type(o.view.sides[2]) ~= "table" or type(o.view.sides[1].units) ~= "table" or type(o.view.sides[2].units) ~= "table" then
		return nil, "vue invalide"
	end
	local L, Config, Battle = o.Layout, o.Config, o.Battle
	local S = { alive = true, used = 0, peak = 0, conns = {}, puppets = {}, cur = {}, swapToken = { 0, 0 }, popups = 0, lastView = nil, fleeToken = 0, dimmed = false, speed = 1, skipGen = 0, seen = 0 }
	if type(o.speed) == "number" then
		S.speed = math.max(1, math.min(3, math.floor(o.speed)))
	end
	-- audit des animations : retours de jeu (flash du pet touché, gonflement des nombres, secousse légère du monde 3D sur gros coup), coupables (o.punch = false,
	-- o.shake = false) et réduits par « effets réduits » (o.reduceMotion : ni secousse ni gonflement ; o.reduced, mobile : secousse à 60 %)
	S.punch = type(o.Layout.punchSettings) == "function" and o.Layout.punchSettings({ punch = o.punch, shake = o.shake, reduced = o.reduced, reduceMotion = o.reduceMotion })
		or { on = false, flash = false, pop = false, shake = 0 }
	local cap = L.MAX_INSTANCES
	local TweenService
	pcall(function()
		TweenService = game:GetService("TweenService")
	end)

	local function make(class, props, parent)
		if S.used >= cap then
			error("plafond d'instances")
		end
		S.used = S.used + 1
		if S.used > S.peak then
			S.peak = S.used
		end
		local inst = Instance.new(class)
		for k, v in pairs(props) do
			inst[k] = v
		end
		inst.Parent = parent
		return inst
	end
	local function release(n)
		S.used = math.max(0, S.used - n)
	end
	local function tween(inst, seconds, goal, style, dir)
		if TweenService == nil then
			for k, v in pairs(goal) do
				pcall(function()
					inst[k] = v
				end)
			end
			return nil
		end
		local ok, tw = pcall(function()
			local t = TweenService:Create(inst, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), goal)
			t:Play()
			return t
		end)
		return ok and tw or nil
	end
	-- appelle step(a) de 0 à 1 puis s'arrête ; durée bornée à 1,2 s et divisée par la vitesse (1x / 2x / 3x) ; « Passer » termine tout de suite ; s'arrête à la destruction
	local function animate(duration, step)
		local dur = math.max(0.02, o.Layout.animSeconds(duration, S.speed))
		local gen = S.skipGen
		task.spawn(function()
			local t0 = os.clock()
			while S.alive do
				if S.skipGen ~= gen then
					pcall(step, 1)
					return
				end
				local a = (os.clock() - t0) / dur
				if a >= 1 then
					pcall(step, 1)
					return
				end
				pcall(step, a)
				task.wait(0.03)
			end
		end)
	end

	local function viewportSize()
		local ok, w, h = pcall(function()
			local a = o.gui.AbsoluteSize
			return a.X, a.Y
		end)
		if ok and type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then
			return w, h
		end
		ok, w, h = pcall(function()
			local v = workspace.CurrentCamera.ViewportSize
			return v.X, v.Y
		end)
		if ok and type(w) == "number" and type(h) == "number" and w > 0 and h > 0 then
			return w, h
		end
		return nil, nil
	end

	local st0 = o.payload or {}
	local mode = L.mode(st0)
	local ground = L.ground(mode)
	local view0 = o.view
	local foe0 = view0 and view0.sides and view0.sides[2] and view0.sides[2].units and view0.sides[2].units[view0.sides[2].active or 1]
	local pal = type(L.ambience) == "function" and L.ambience(ground, foe0 and foe0.type) or L.palette(ground) -- retours Studio 4 : ambiance du type adverse
	local nMe = #(view0.sides[1].units or {})
	local nFoe = #(view0.sides[2].units or {})
	local plan = L.plan({ reduced = o.reduced == true, units1 = nMe, units2 = nFoe })
	S.plan, S.mode, S.ground = plan, mode, ground
	local U = L.UI

	local okBuild, err = pcall(function()
		---------------------------------------------------------------- racine, fond, viewport
		local root = make("Frame", { Name = "BattleScene", Size = UDim2.fromScale(1, 1), BackgroundColor3 = rgb(pal.skyTop), BorderSizePixel = 0, Active = true, ZIndex = 1 }, o.gui)
		S.root = root
		make("UIGradient", { Rotation = 90, Color = ColorSequence.new(rgb(pal.skyTop), rgb(pal.skyBottom)) }, root)
		local vp = make("ViewportFrame", {
			Name = "World", BackgroundTransparency = 1, Position = UDim2.fromOffset(-5, -5), Size = UDim2.new(1, 10, 1, 10), ZIndex = 2,
			Ambient = rgb(pal.ambient), LightColor = rgb(pal.light), LightDirection = Vector3.new(-0.4, -1, -0.6),
		}, root)
		S.vp = vp
		local cam = make("Camera", { FieldOfView = 40 }, vp)
		vp.CurrentCamera = cam
		S.cam = cam
		S.dim = make("Frame", { Name = "Dim", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(8, 12, 16), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, ZIndex = 3 }, root)

		---------------------------------------------------------------- monde : sol, décor, socles
		local function part(props)
			props.Anchored = true
			props.CanCollide = false
			props.TopSurface = Enum.SurfaceType.Smooth
			props.BottomSurface = Enum.SurfaceType.Smooth
			return make("Part", props, vp)
		end
		local function flatCylinder(name, x, y, z, diameter, height, color, material, transparency)
			return part({ Name = name, Shape = Enum.PartType.Cylinder, Size = Vector3.new(height, diameter, diameter), CFrame = CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.rad(90)), Color = rgb(color), Material = material or Enum.Material.SmoothPlastic, Transparency = transparency or 0 })
		end
		flatCylinder("Ground", 0, -0.5, -2, 92, 1, pal.ground)
		flatCylinder("Rim", 0, -0.9, -2, 100, 0.8, pal.rim)
		-- retours Studio 4 : gradins en arc et bannières à la couleur du type adverse (plan.stands / plan.banners, comptés dans le plafond de 220)
		if type(L.standSpots) == "function" then
			for i, sp in ipairs(L.standSpots(plan.stands or 0)) do
				local cf = CFrame.new(sp.x, 2, sp.z) * CFrame.Angles(0, math.rad(sp.rot), 0)
				part({ Name = "Stand" .. i, Size = Vector3.new(sp.w, 4, 7), CFrame = cf, Color = rgb(pal.stand or pal.rim), Material = Enum.Material.Concrete })
				if i <= (plan.banners or 0) then
					part({ Name = "Banner" .. i, Size = Vector3.new(math.min(3, sp.w * 0.3), 5, 0.3), CFrame = cf * CFrame.new(0, 4.5, 3.2), Color = rgb(pal.banner or pal.rim), Material = Enum.Material.Fabric })
				end
			end
		end
		local spots = L.decorSpots(plan.decor)
		for i, sp in ipairs(spots) do
			if ground == "sand" then -- colonnade du colisée
				part({ Name = "Pillar" .. i, Size = Vector3.new(2.4, sp.h * 2, 2.4), CFrame = CFrame.new(sp.x, sp.h, sp.z), Color = rgb(pal.deco), Material = Enum.Material.Sandstone })
			else -- haies et buissons de l'arène
				part({ Name = "Hedge" .. i, Shape = Enum.PartType.Cylinder, Size = Vector3.new(sp.h * 0.5, 4.5, 4.5), CFrame = CFrame.new(sp.x, sp.h * 0.25, sp.z) * CFrame.Angles(0, 0, math.rad(90)), Color = rgb(pal.deco), Material = Enum.Material.Grass })
			end
		end
		S.pedestals = {}
		for side = 1, 2 do
			local u = view0.sides[side].units[view0.sides[side].active]
			local tcol = L.typeColor(u and u.type)
			S.pedestals[side] = { pos = { x = 0, z = 0 }, base = nil, glow = nil, column = nil, color = tcol }
		end

		---------------------------------------------------------------- éléments d'interface (cartes, bandeau, boutons)
		local function label(parent, props)
			props.BackgroundTransparency = 1
			props.Font = props.Font or FONT
			props.TextColor3 = props.TextColor3 or rgb(U.text)
			props.TextSize = props.TextSize or 14
			props.ZIndex = props.ZIndex or 8
			-- retours Studio 4 : lisibilité (contour sombre léger autour de chaque texte de la scène, aucune instance de plus)
			if props.TextStrokeTransparency == nil then
				props.TextStrokeTransparency = 0.55
				props.TextStrokeColor3 = Color3.fromRGB(6, 10, 14)
			end
			return make("TextLabel", props, parent)
		end
		local function button(name, text, color, textColor)
			local b = make("TextButton", { Name = name, Font = FONT, TextSize = 15, TextWrapped = true, Text = text, AutoButtonColor = true, BackgroundColor3 = rgb(color), TextColor3 = textColor or rgb(U.darkText), ZIndex = 10 }, root)
			make("UICorner", { CornerRadius = UDim.new(0, 10) }, b)
			make("UIStroke", { Color = Color3.fromRGB(10, 18, 22), Thickness = 2 }, b)
			return b
		end
		local function place(inst, r)
			inst.Position = UDim2.fromOffset(r.x, r.y)
			inst.Size = UDim2.fromOffset(r.w, r.h)
		end

		local function buildCard(isMe, name)
			local c = { isMe = isMe, dots = {}, pips = {} }
			c.frame = make("Frame", { Name = name, BackgroundColor3 = rgb(U.card), BackgroundTransparency = 0.06, BorderSizePixel = 0, ZIndex = 6 }, root)
			make("UICorner", { CornerRadius = UDim.new(0, 12) }, c.frame)
			make("UIStroke", { Color = rgb(U.cardStroke), Thickness = 2 }, c.frame)
			make("UIGradient", { Name = "CardShade", Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(178, 188, 200)) }, c.frame) -- retours Studio 4 : relief de la carte
			c.accent = make("Frame", { Name = "Accent", BackgroundColor3 = rgb(L.NEUTRAL_COLOR), BorderSizePixel = 0, ZIndex = 7 }, c.frame)
			c.iconText = label(c.frame, { Name = "IconText", TextSize = 18, Text = "" })
			c.iconImage = nil
			c.name = label(c.frame, { Name = "Name", TextSize = 16, Text = "", TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd })
			c.level = label(c.frame, { Name = "Level", TextSize = 13, Text = "", TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = rgb(U.muted) })
			c.barBg = make("Frame", { Name = "HpBack", BackgroundColor3 = rgb(U.hpBack), BorderSizePixel = 0, ZIndex = 7 }, c.frame)
			make("UICorner", { CornerRadius = UDim.new(0, 6) }, c.barBg)
			c.fill = make("Frame", { Name = "HpFill", Size = UDim2.fromScale(1, 1), BackgroundColor3 = rgb(U.hp), BorderSizePixel = 0, ZIndex = 8 }, c.barBg)
			make("UICorner", { CornerRadius = UDim.new(0, 6) }, c.fill)
			make("UIGradient", { Name = "HpShine", Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(196, 196, 196)) }, c.fill) -- barre de PV bombée (la couleur reste celle des PV)
			if isMe then
				c.hp = label(c.frame, { Name = "HpText", TextSize = 14, Text = "", TextXAlignment = Enum.TextXAlignment.Left })
			end
			return c
		end
		S.foeCard = buildCard(false, "FoeCard")
		S.meCard = buildCard(true, "MeCard")
		local function ensureDots(c, n)
			while #c.dots < math.min(n, L.MAX_DOTS) do
				local d = make("Frame", { Name = "TeamDot", Size = UDim2.fromOffset(8, 8), BackgroundColor3 = rgb(U.dotOff), BorderSizePixel = 0, ZIndex = 8 }, c.frame)
				make("UICorner", { CornerRadius = UDim.new(1, 0) }, d)
				c.dots[#c.dots + 1] = d
			end
		end
		ensureDots(S.foeCard, nFoe)
		ensureDots(S.meCard, nMe)
		for i = 1, L.CHARGE_MAX do
			local p = make("Frame", { Name = "ChargePip", Size = UDim2.fromOffset(9, 9), BackgroundColor3 = rgb(U.pipOff), BorderSizePixel = 0, ZIndex = 8 }, S.meCard.frame)
			make("UICorner", { CornerRadius = UDim.new(1, 0) }, p)
			S.meCard.pips[i] = p
		end

		S.logFrame = make("Frame", { Name = "LogBar", BackgroundColor3 = rgb(U.log), BackgroundTransparency = 0.12, BorderSizePixel = 0, ZIndex = 6 }, root)
		make("UICorner", { CornerRadius = UDim.new(0, 10) }, S.logFrame)
		make("UIStroke", { Color = rgb(U.cardStroke), Thickness = 1 }, S.logFrame)
		-- v3 : ligne du haut = contexte (dresseur, étage, mob) à gauche + état (avantage, tour, minuteur) à droite ; dessous UNE ligne de narration (machine à écrire)
		S.ctx = label(S.logFrame, { Name = "Context", TextSize = 12, Text = "", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = rgb(U.muted), TextTruncate = Enum.TextTruncate.AtEnd })
		S.status = label(S.logFrame, { Name = "Status", TextSize = 12, Text = "", TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = rgb(U.status), TextTruncate = Enum.TextTruncate.AtEnd })
		S.log = label(S.logFrame, { Name = "LogText", TextSize = 16, Text = "", TextWrapped = false, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Center, TextTruncate = Enum.TextTruncate.AtEnd })

		S.btn = {
			attack = button("Attack", "⚔ Attaque", U.attack),
			special = button("Special", "Spécial", U.special),
			swap = button("Swap", "🔁 Changer", U.swap, rgb(U.swapText)),
			flee = button("Flee", "🏃 Fuir", U.flee, rgb(U.fleeText)),
		}
		-- bouton Spécial : barre de charge DERRIÈRE le bouton (un dégradé sur le bouton teinterait aussi son texte), échelle et voile du flash quand la charge devient pleine
		S.chargeBar = make("Frame", { Name = "ChargeBar", BackgroundColor3 = rgb(U.specialFill), BorderSizePixel = 0, Visible = false, ZIndex = 9 }, root)
		make("UICorner", { CornerRadius = UDim.new(0, 10) }, S.chargeBar)
		S.sGrad = make("UIGradient", { Name = "ChargeGradient", Rotation = 0 }, S.chargeBar)
		S.sScale = make("UIScale", { Name = "SpecialScale", Scale = 1 }, S.btn.special)
		S.sVeil = make("Frame", { Name = "SpecialFlash", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 255, 255), BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, ZIndex = 12 }, S.btn.special)
		-- pastilles d'état sous les cartes (3 par camp au plus : étourdi, garde, concentration) : chacune est aussi sa zone tactile (>= 44 px de haut) et ouvre une info-bulle
		S.pills = { {}, {} }
		S.pillCount = { 0, 0 }
		S.pillList = { {}, {} }
		for side = 1, 2 do
			for i = 1, L.MAX_PILLS do
				local b = make("TextButton", { Name = "StatePill", Font = FONT, TextSize = 15, Text = "", AutoButtonColor = true, Visible = false, BackgroundColor3 = rgb(U.card), TextColor3 = rgb(U.text), ZIndex = 9 }, root)
				make("UICorner", { CornerRadius = UDim.new(0, 12) }, b)
				S.pills[side][i] = { btn = b, data = nil }
			end
		end
		S.tip = make("TextLabel", { Name = "StateTip", Font = FONT, TextSize = 13, TextWrapped = true, Text = "", BackgroundColor3 = rgb(U.log), BackgroundTransparency = 0.05, TextColor3 = rgb(U.text), Visible = false, ZIndex = 13 }, root)
		function S.layoutPills() -- place les pastilles d'après la disposition courante (sans superposition, voir BattleLayout.pillLayout) ; appelée à chaque mise en page et à chaque mise à jour
			if not S.rects then
				return
			end
			local lay = L.pillLayout(S.rects, S.pillCount[2], S.pillCount[1])
			S.pillLay = lay
			for side = 1, 2 do
				local chips = L.pillChips(S.pillList[side], lay[side].shown, Battle)
				for i, p in ipairs(S.pills[side]) do
					local c = chips[i]
					p.data = c
					p.btn.Visible = c ~= nil and not S.dimmed
					if c then
						-- lot 19 : icône PNG de l'état (ui_statut_*) + chiffre seul ; sans PNG (ou pastille « +N ») : texte d'origine avec emoji
						local url = nil
						if not c.merged and c.iconKey and type(o.iconUrl) == "function" then
							local okU, u2 = pcall(o.iconUrl, c.iconKey)
							url = okU and u2 or nil
						end
						if url and p.img == nil then
							pcall(function()
								p.img = make("ImageLabel", { Name = "PillIcon", BackgroundTransparency = 1, Size = UDim2.fromOffset(16, 16), Position = UDim2.new(0, 4, 0.5, -8), ZIndex = p.btn.ZIndex + 1 }, p.btn)
							end)
						end
						if url and p.img then
							p.img.Image = url
							p.img.Visible = true
							p.btn.Text = "     " .. tostring(c.num or "")
						else
							if p.img then
								p.img.Visible = false
							end
							p.btn.Text = c.text
						end
						p.btn.BackgroundColor3 = rgb(c.bg)
						p.btn.TextColor3 = rgb(c.fg)
						place(p.btn, lay[side].rects[i])
					end
				end
			end
		end

		-- vitesse (1x / 2x / 3x), « Passer l'animation » (dès le 2e combat vu) et ordre du tour (3 pastilles sous la carte adverse)
		S.btn.speed = button("Speed", o.Layout.speedLabel(S.speed), { 255, 226, 140 })
		S.btn.skip = button("Skip", "⏭ Passer", { 255, 226, 140 })
		S.btn.skip.TextSize = 13
		S.btn.skip.Visible = o.canSkip == true
		S.queueLabel = label(root, { Name = "QueueLabel", TextSize = 12, Text = "Ordre ▸", TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = rgb(U.text), ZIndex = 8 })
		S.queue = {}
		for i = 1, 3 do
			local f = make("Frame", { Name = "QueueChip" .. i, BackgroundColor3 = rgb(U.card), BorderSizePixel = 0, ZIndex = 8 }, root)
			make("UICorner", { CornerRadius = UDim.new(1, 0) }, f)
			local e = label(f, { Name = "QueueEmoji", TextSize = 16, Text = "", Size = UDim2.fromScale(1, 1), ZIndex = 9 })
			S.queue[i] = { frame = f, emoji = e }
		end

		---------------------------------------------------------------- mise en page (appelée à la création et à chaque changement de taille)
		local function layoutCard(c, r)
			place(c.frame, r)
			local inner = L.cardInner(r.w, c.isMe)
			c.accent.Position = UDim2.fromOffset(3, 8)
			c.accent.Size = UDim2.fromOffset(4, r.h - 16)
			place(c.iconText, inner.icon)
			if c.iconImage then
				place(c.iconImage, inner.icon)
			end
			place(c.name, inner.name)
			place(c.level, inner.level)
			place(c.barBg, inner.bar)
			if c.hp then
				place(c.hp, inner.hp)
			end
			local n = #c.dots
			for i, d in ipairs(c.dots) do
				d.Position = UDim2.fromOffset(inner.dots.x + inner.dots.w - n * L.DOT_STEP + (i - 1) * L.DOT_STEP, inner.dots.y)
			end
			for i, p in ipairs(c.pips) do
				p.Position = UDim2.fromOffset(inner.pips.x + (i - 1) * L.PIP_STEP, inner.pips.y)
			end
		end
		local function relayout()
			local vw, vh = viewportSize()
			local R = L.rects(vw, vh, o.safe)
			S.rects = R
			layoutCard(S.foeCard, R.foeCard)
			layoutCard(S.meCard, R.meCard)
			place(S.logFrame, R.log)
			local half = math.floor((R.log.w - 20) / 2)
			place(S.ctx, { x = 10, y = 3, w = half - 4, h = 14 })
			place(S.status, { x = 10 + half, y = 3, w = R.log.w - 20 - half, h = 14 })
			place(S.log, { x = 10, y = 18, w = R.log.w - 20, h = R.log.h - 21 })
			S.log.TextSize = L.textSize("log", R.small)
			for _, k in ipairs({ "attack", "special", "swap", "flee" }) do
				place(S.btn[k], R.actions[k])
				S.btn[k].TextSize = L.textSize("button", R.small)
			end
			S.foeCard.name.TextSize, S.meCard.name.TextSize = L.textSize("name", R.small), L.textSize("name", R.small)
			place(S.chargeBar, R.actions.special)
			S.layoutPills()
			if S.closeSwap then -- changement de taille : l'écran « Changer » se referme (il se reconstruit à la bonne taille à la réouverture)
				S.closeSwap()
			end
			place(S.btn.speed, R.speed)
			place(S.btn.skip, R.skip)
			place(S.queueLabel, { x = R.queue.x - 62, y = R.queue.y, w = 58, h = R.queue.h })
			for i, q in ipairs(S.queue) do
				local d = R.queue.h
				q.frame.Position = UDim2.fromOffset(R.queue.x + R.queue.w - 3 * d - 2 * 4 + (i - 1) * (d + 4), R.queue.y)
				q.frame.Size = UDim2.fromOffset(d, d)
			end
			local sc = L.scene(vw, vh, o.safe, ground)
			S.sc = sc
			S.cam.FieldOfView = sc.fov
			S.cam.CFrame = CFrame.lookAt(Vector3.new(sc.eye.x, sc.eye.y, sc.eye.z), Vector3.new(sc.target.x, sc.target.y, sc.target.z))
			-- socles : créés une fois, replacés à chaque mise en page
			for side = 1, 2 do
				local pd = S.pedestals[side]
				local pos = side == 1 and sc.me or sc.foe
				pd.pos = pos
				if pd.base == nil then
					pd.base = flatCylinder("PedestalBase" .. side, pos.x, 0.4, pos.z, sc.pedestal * 2, 0.8, pal.deco)
					pd.glow = flatCylinder("PedestalGlow" .. side, pos.x, 0.86, pos.z, sc.pedestal * 1.75, 0.14, pd.color, Enum.Material.Neon)
					if plan.beams then
						pd.column = flatCylinder("PedestalLight" .. side, pos.x, 3.4, pos.z, sc.pedestal * 1.6, 5.2, pd.color, Enum.Material.Neon, 0.85)
					end
				else
					pd.base.CFrame = CFrame.new(pos.x, 0.4, pos.z) * CFrame.Angles(0, 0, math.rad(90))
					pd.glow.CFrame = CFrame.new(pos.x, 0.86, pos.z) * CFrame.Angles(0, 0, math.rad(90))
					if pd.column then
						pd.column.Position = Vector3.new(pos.x, 3.4, pos.z)
					end
				end
				local pz = S.puppets[side]
				if pz and pz.model then
					pz.base = S.faceCF(side, pz.lift)
					pcall(function()
						pz.model:PivotTo(pz.base)
					end)
				end
			end
			if S.placeMob then
				S.placeMob()
			end
		end

		---------------------------------------------------------------- créatures procédurales (blocs lisses : corps, pieds, tête, yeux, oreilles, queue ou bec : 10 instances au plus)
		function S.faceCF(side, y) -- position du pivot (centre du corps, hauteur y) et regard vers l'autre socle
			local sc = S.sc
			local me, foe = sc.me, sc.foe
			local from, to = me, foe
			if side == 2 then
				from, to = foe, me
			end
			return CFrame.lookAt(Vector3.new(from.x, y, from.z), Vector3.new(to.x, y, to.z))
		end
		-- Couleurs d'origine de toutes les pièces d'une créature (au plus 48), relevées UNE fois à la construction : le flash du coup reçu les rend toujours exactes,
		-- même si deux coups se chevauchent (jamais un blanc pris pour la couleur d'origine).
		function S.partColors(model)
			local list = {}
			pcall(function()
				for _, d in ipairs(model:GetDescendants()) do
					if #list < 48 and d:IsA("BasePart") then
						list[#list + 1] = { part = d, color = d.Color }
					end
				end
			end)
			return list
		end
		-- Modèle Blender du pet (mobs, étape 1) : copie légère publiée par le serveur dans ReplicatedStorage.PetModels (ou o.petModels, tests), clonée,
		-- comptée dans le plafond (Model + descendants), mise à la hauteur de combat (BattleLayout.modelHeight), pivot au centre posé sur le socle.
		-- Nil (repli procédural) si absent, trop lourd, hors budget ou illisible.
		local function modelPuppet(side, u, def, sizeScale)
			if type(L.modelFits) ~= "function" then
				return nil
			end
			local made = nil
			local ok, res = pcall(function()
				local folder = o.petModels
				if folder == nil then
					folder = game:GetService("ReplicatedStorage"):FindFirstChild("PetModels")
				end
				local tpl = folder and folder:FindFirstChild(tostring(u.p))
				if tpl == nil then
					return nil
				end
				local n = #tpl:GetDescendants() + 1
				if not L.modelFits(n, S.used, cap) then
					return nil
				end
				local model = tpl:Clone()
				made = model
				local target = L.modelHeight(def.tier, sizeScale, Config.petTargetHeight, Config.TIER_COUNT)
				local ext = model:GetExtentsSize()
				local f = L.modelScale(ext.Y, target)
				if f ~= nil and type(L.modelSpanCap) == "function" then -- garde-fou : emprise <= 3 x la hauteur de combat
					f = L.modelSpanCap(f, ext.X, ext.Z, target)
				end
				if f ~= nil and type(L.battleSpanCap) == "function" then -- v3 : emprise au sol <= diamètre du socle (aucun pet ne déborde de son socle)
					f = L.battleSpanCap(f, ext.X, ext.Z)
				end
				if f == nil then
					return nil
				end
				model:ScaleTo(model:GetScale() * f)
				local body, best = nil, -1
				for _, d in ipairs(model:GetDescendants()) do
					if d:IsA("BasePart") then
						d.Anchored, d.CanCollide = true, false
						local okV, v = pcall(function()
							return d.Size.X * d.Size.Y * d.Size.Z
						end)
						if okV and type(v) == "number" and v > best then
							body, best = d, v
						end
					end
				end
				if body == nil then
					return nil
				end
				model.Name = "Puppet" .. side
				model:SetAttribute("Source", "model")
				local lift = 0.9 + target / 2
				local base = S.faceCF(side, lift)
				model:PivotTo(base)
				local color = body.Color
				model.Parent = vp
				S.used = S.used + n
				if S.used > S.peak then
					S.peak = S.used
				end
				made = nil
				return { model = model, body = body, base = base, lift = lift, count = n, busy = 0, color = color, source = "model", parts = S.partColors(model) }
			end)
			if made ~= nil then -- refusé ou erreur après la copie : la copie (jamais comptée) est détruite
				pcall(function()
					made:Destroy()
				end)
			end
			if ok then
				return res
			end
			return nil
		end
		S.modelPuppet = modelPuppet
		local function buildPuppet(side, u)
			local def = Config.PETS[u.p] or { color = Color3.fromRGB(200, 200, 200), ears = "round", extra = "none" }
			local scale = 1
			local sz = Config.SIZES and Config.SIZES[u.s]
			if sz and type(sz.scale) == "number" then
				scale = type(L.puppetScale) == "function" and L.puppetScale(sz.scale) or math.max(0.8, math.min(1.4, sz.scale))
			end
			local fromModel = modelPuppet(side, u, def, sz and sz.scale)
			if fromModel then
				return fromModel
			end
			local R = 1.5 * scale
			local before = S.used
			local model = make("Model", { Name = "Puppet" .. side }, vp)
			local col = def.color
			-- mobs étape 4 : blocs lisses à couleur plate, une pièce par membre (corps, tête, 2 yeux, 2 oreilles, queue ou bec, 2 pieds), aucune sphère
			local function block(nm, ox, oy, oz, sx, sy, sz2, c, rotZ)
				return make("Part", { Name = nm, Size = Vector3.new(sx, sy, sz2), Anchored = true, CanCollide = false, Color = c, Material = Enum.Material.SmoothPlastic, TopSurface = Enum.SurfaceType.Smooth, BottomSurface = Enum.SurfaceType.Smooth, CFrame = CFrame.new(ox, oy, oz) * CFrame.Angles(0, 0, rotZ or 0) }, model)
			end
			local lift = 0.9 + R
			local body = block("Body", 0, 0, 0, 1.8 * R, 1.4 * R, 1.8 * R, col)
			model.PrimaryPart = body
			local dark = Color3.fromRGB(25, 25, 30)
			local foot = col
			pcall(function() -- pieds un peu plus sombres (couleur de l'espèce si Lerp indisponible)
				foot = col:Lerp(dark, 0.25)
			end)
			block("FootL", -0.5 * R, -0.85 * R, -0.2 * R, 0.5 * R, 0.3 * R, 0.6 * R, foot)
			block("FootR", 0.5 * R, -0.85 * R, -0.2 * R, 0.5 * R, 0.3 * R, 0.6 * R, foot)
			block("Head", 0, 1.15 * R, -0.35 * R, 1.4 * R, 1.1 * R, 1.2 * R, col)
			block("EyeL", -0.32 * R, 1.25 * R, -0.98 * R, 0.26 * R, 0.3 * R, 0.08 * R, dark)
			block("EyeR", 0.32 * R, 1.25 * R, -0.98 * R, 0.26 * R, 0.3 * R, 0.08 * R, dark)
			local ears = def.ears or "round"
			if ears == "point" then
				block("EarL", -0.45 * R, 1.95 * R, -0.35 * R, 0.35 * R, 0.7 * R, 0.2 * R, col, math.rad(15))
				block("EarR", 0.45 * R, 1.95 * R, -0.35 * R, 0.35 * R, 0.7 * R, 0.2 * R, col, math.rad(-15))
			elseif ears == "long" then
				block("EarL", -0.38 * R, 2.2 * R, -0.35 * R, 0.3 * R, 1.2 * R, 0.2 * R, col, math.rad(8))
				block("EarR", 0.38 * R, 2.2 * R, -0.35 * R, 0.3 * R, 1.2 * R, 0.2 * R, col, math.rad(-8))
			elseif ears == "floppy" then
				block("EarL", -0.82 * R, 1.2 * R, -0.35 * R, 0.3 * R, 0.8 * R, 0.4 * R, col, math.rad(25))
				block("EarR", 0.82 * R, 1.2 * R, -0.35 * R, 0.3 * R, 0.8 * R, 0.4 * R, col, math.rad(-25))
			elseif ears ~= "none" then
				block("EarL", -0.45 * R, 1.85 * R, -0.35 * R, 0.45 * R, 0.45 * R, 0.25 * R, col)
				block("EarR", 0.45 * R, 1.85 * R, -0.35 * R, 0.45 * R, 0.45 * R, 0.25 * R, col)
			end
			local extra = def.extra or "none"
			if extra == "beak" then
				block("Beak", 0, 1.05 * R, -1.15 * R, 0.4 * R, 0.25 * R, 0.4 * R, Color3.fromRGB(255, 160, 40), 0)
			elseif extra == "tail" then
				block("Tail", 0, 0.1 * R, 1.15 * R, 0.35 * R, 0.35 * R, 0.6 * R, col)
			end
			local base = S.faceCF(side, lift)
			model:PivotTo(base)
			return { model = model, body = body, base = base, lift = lift, count = S.used - before, busy = 0, color = col, source = "procedural", parts = S.partColors(model) }
		end
		local function destroyPuppet(pz)
			if pz and pz.anim then
				pcall(function()
					pz.anim:Destroy()
				end)
				pz.anim = nil
			end
			if pz and pz.model then
				pcall(function()
					pz.model:Destroy()
				end)
				release(pz.count or 0)
			end
		end
		S.destroyPuppet = destroyPuppet
		function S.setPuppet(side, u, animateIn)
			local old = S.puppets[side]
			S.puppets[side] = nil
			destroyPuppet(old) -- l'ancienne créature part AVANT la construction (jamais trois créatures en même temps : budget libéré pour un modèle)
			local newp = buildPuppet(side, u)
			S.puppets[side] = newp
			S.attachAnim(newp, u)
			if animateIn then
				newp.busy = newp.busy + 1
				animate(0.3, function(a)
					if newp.model then
						newp.model:PivotTo(newp.base * CFrame.new(0, 6 * (1 - a) * (1 - a), 0))
					end
					if a >= 1 then
						newp.busy = math.max(0, newp.busy - 1)
					end
				end)
			end
		end
		S.build = buildPuppet

		---------------------------------------------------------------- lot 19 : animations de combat (PetAnim, courbes Blender par famille) et figure du mob de la Tour
		-- Module PetAnim (o.PetAnim pour les tests, sinon ReplicatedStorage.Shared.PetAnim) ; false si absent : les créatures gardent l'élan/recul d'origine.
		function S.animMod()
			if S.PA == nil then
				local ok, m = pcall(function()
					if o.PetAnim ~= nil then
						return o.PetAnim
					end
					local sh = game:GetService("ReplicatedStorage"):FindFirstChild("Shared")
					local mod = sh and sh:FindFirstChild("PetAnim")
					return mod and require(mod) or nil
				end)
				S.PA = (ok and type(m) == "table" and type(m.new) == "function") and m or false
			end
			return S.PA or nil
		end
		-- Animateur d'une créature : mode cframe piloté à la main (une seule boucle pour les deux côtés), racine = corps (jamais déplacée par PetAnim : élan et
		-- recul restent des PivotTo du modèle entier), famille d'après Config.BESTIARY.MODEL_V2 (repli quad), échelle = hauteur de la créature.
		function S.attachAnim(pz, u)
			local PA = S.animMod()
			if not (PA and pz and pz.model and pz.body) then
				return
			end
			local ok, a = pcall(function()
				local species = nil
				local B = Config.BESTIARY
				if type(B) == "table" and type(B.MODEL_V2) == "table" and u then
					species = B.MODEL_V2[u.p]
				end
				local h = 3
				pcall(function()
					h = pz.model:GetExtentsSize().Y
				end)
				local anim = PA.new(pz.model, { mode = "cframe", manual = true, root = pz.body, species = species, scale = h })
				return anim
			end)
			if ok and a then
				pz.anim = a
				pz.family = a.family or "quad"
			end
		end
		function S.playAnim(pz, state, variant)
			if not (pz and pz.anim) then
				return false
			end
			local ok, res = pcall(function()
				pz.anim:SetSpeed(S.speed)
				return pz.anim:Play(state, variant)
			end)
			if ok and res ~= false then
				pz.animDirty = true
				return true
			end
			return false
		end
		-- Figure du mob de la Tour (BattleLayout.mobFor) : copie de ReplicatedStorage.MobModels (ou o.mobModels), comptée dans le plafond, à la hauteur
		-- Config.LOT19.mobHeight, posée derrière le socle adverse (BattleLayout.mobSpot). Absente ou trop lourde : aucune figure (repli d'origine).
		function S.spawnMob()
			if S.mob or type(L.mobFor) ~= "function" then
				return
			end
			local key = L.mobFor(Config, st0)
			if key == nil then
				return
			end
			local made = nil
			pcall(function()
				local folder = o.mobModels
				if folder == nil then
					folder = game:GetService("ReplicatedStorage"):FindFirstChild("MobModels")
				end
				local tpl = folder and folder:FindFirstChild(key)
				if tpl == nil then
					return
				end
				local n = #tpl:GetDescendants() + 1
				if not L.modelFits(n, S.used, cap) then
					return
				end
				local m = tpl:Clone()
				made = m
				local L19 = Config.LOT19 or {}
				local hs = type(L19.mobHeight) == "table" and L19.mobHeight or {}
				local h = hs[key] or hs.default or 4.2
				local ext = m:GetExtentsSize()
				local f = L.modelScale(ext.Y, h)
				if f ~= nil and type(L.modelSpanCap) == "function" then -- garde-fou : emprise <= 3 x la hauteur visée
					f = L.modelSpanCap(f, ext.X, ext.Z, h)
				end
				if f == nil then
					return
				end
				m:ScaleTo(m:GetScale() * f)
				for _, d in ipairs(m:GetDescendants()) do
					if d:IsA("BasePart") then
						d.Anchored, d.CanCollide = true, false
					end
				end
				m.Name = "TowerMob"
				m:SetAttribute("Mob", key)
				m.Parent = vp
				S.used = S.used + n
				if S.used > S.peak then
					S.peak = S.used
				end
				S.mob = { model = m, count = n, h = h, key = key }
				made = nil
				S.placeMob()
			end)
			if made ~= nil then
				pcall(function()
					made:Destroy()
				end)
			end
		end
		function S.placeMob()
			local mb = S.mob
			local sp = mb and type(L.mobSpot) == "function" and L.mobSpot(S.sc) or nil
			if not sp then
				return
			end
			pcall(function()
				local y = mb.h / 2 + 0.05
				mb.model:PivotTo(CFrame.lookAt(Vector3.new(sp.x, y, sp.z), Vector3.new(sp.lookX, y, sp.lookZ)))
			end)
		end

		relayout()
		S.relayout = relayout
		for side = 1, 2 do
			local sd = view0.sides[side]
			local u = sd.units[sd.active]
			if u then
				S.puppets[side] = nil
				S.setPuppet(side, u, false)
				S.cur[side] = tostring(u.p) .. ":" .. tostring(sd.active)
			end
		end
		S.spawnMob() -- après les créatures : elles passent avant la figure dans le plafond d'instances
	end)
	if not okBuild then
		S.alive = false
		if S.root then
			pcall(function()
				S.root:Destroy()
			end)
		end
		return nil, err
	end

	---------------------------------------------------------------- API
	local scene = { root = S.root, viewport = S.vp, shake = S.vp, plan = plan, mode = mode, ground = ground }

	function scene.count()
		return S.used
	end
	function scene.peak()
		return S.peak
	end
	function scene.alive()
		return S.alive
	end
	function scene.connCount() -- connexions de la scène encore branchées (0 après destroy : aucune fuite)
		local n = #S.conns
		if S.swapUi then
			n = n + #(S.swapUi.conns or {})
		end
		return n
	end

	-- PV : la barre se vide (ou se remplit) en ~0,5 s et le chiffre défile, sans saut ; une nouvelle valeur reprend là où le défilement en est
	local function showHp(c, v, max)
		local frac = max > 0 and math.max(0, math.min(1, v / max)) or 0
		c.fill.Size = UDim2.fromScale(frac, 1)
		c.fill.BackgroundColor3 = rgb(L.hpColor(frac))
		if c.hp then
			c.hp.Text = math.max(0, math.floor(v + 0.0001)) .. "/" .. math.floor(max) .. (c.hpExtra or "")
		end
	end
	local function rollHp(c, u, instant, delay)
		local max = u and type(u.maxHp) == "number" and u.maxHp or 0
		local to = u and type(u.hp) == "number" and math.max(0, math.min(max, u.hp)) or 0
		local from = c.shownHp
		c.rollToken = (c.rollToken or 0) + 1
		local token = c.rollToken
		if instant or from == nil or c.shownMax ~= max then
			c.shownHp, c.shownMax = to, max
			showHp(c, to, max)
			return
		end
		c.shownMax = max
		if from == to then
			showHp(c, to, max)
			return
		end
		local function run()
			if c.rollToken ~= token or not S.alive then
				return
			end
			animate(L.HP_ROLL_SECONDS, function(a)
			if c.rollToken ~= token then
				return
			end
				local v = L.hpRoll(from, to, a)
				c.shownHp = v
				showHp(c, a >= 1 and to or L.hpRollInt(from, to, a), max)
				if a >= 1 then
					c.shownHp = to
				end
			end)
		end
		if type(delay) == "number" and delay > 0 then -- la barre se vide à l'impact du coup, pas avant
			task.delay(delay, run)
		else
			run()
		end
	end
	local function setIcon(c, u)
		local typ = u and u.type
		c.accent.BackgroundColor3 = rgb(L.typeColor(typ))
		local key = Config.TYPE_ICON and Config.TYPE_ICON[typ]
		local url = key and type(o.iconUrl) == "function" and o.iconUrl(key) or nil
		if url and c.iconImage == nil and S.used < cap then
			c.iconImage = make("ImageLabel", { Name = "TypeIcon", BackgroundTransparency = 1, Image = url, ZIndex = 9 }, c.frame)
			local r = S.rects and (c.isMe and S.rects.meCard or S.rects.foeCard)
			if r then
				local inner = L.cardInner(r.w, c.isMe)
				place(c.iconImage, inner.icon)
			end
		elseif url and c.iconImage then
			c.iconImage.Image = url
		end
		c.iconText.Text = c.iconImage and "" or ((Battle.TYPE_EMOJI and Battle.TYPE_EMOJI[typ]) or "")
	end
	local function unitName(u)
		local def = u and Config.PETS[u.p]
		return def and def.name or "?"
	end
	local function updateCard(c, side, animateIt, hpDelay)
		local u = side.units[side.active]
		c.name.Text = unitName(u)
		c.level.Text = L.levelText(u)
		local key = u and (tostring(u.p) .. ":" .. tostring(side.active)) or nil
		c.hpExtra = (u and u.guard and " 🛡" or "") .. (u and type(u.stun) == "number" and u.stun > 0 and " 💫" or "") .. (u and type(u.focus) == "number" and u.focus > 0 and " ⚡" or "")
		rollHp(c, u, animateIt ~= true or key ~= c.unitKey, hpDelay)
		c.unitKey = key
		setIcon(c, u)
		local dots = L.teamDots(side)
		for i, d in ipairs(c.dots) do
			local info = dots[i]
			d.BackgroundColor3 = rgb(info and info.alive and U.dotOn or U.dotOff)
			d.Size = UDim2.fromOffset(info and info.active and 9 or 8, info and info.active and 9 or 8)
		end
	end

	function scene.setContext(text)
		local t = tostring(text or "")
		local names = Config.LOT19 and Config.LOT19.mobNames
		if S.mob and type(names) == "table" and names[S.mob.key] and t ~= "" then
			t = t .. " · " .. names[S.mob.key]
		end
		S.ctx.Text = t
	end
	function scene.setStatus(text)
		S.status.Text = tostring(text or "")
	end
	-- v3 : UNE ligne de narration à la fois, écrite en machine à écrire rapide (au plus ~0,55 s par ligne, divisé par la vitesse ; « Passer » affiche la dernière
	-- aussitôt). Plusieurs lignes (un tour) : jouées l'une après l'autre (tenue LOG_HOLD s), la dernière reste. Une ligne seule identique à celle affichée n'est pas
	-- réécrite. Arrêtée à la destruction ou à l'appel suivant.
	local LOG_HOLD = 0.45
	function scene.setLog(lines)
		local list = {}
		if type(lines) == "table" then
			for _, l in ipairs(lines) do
				if type(l) == "string" and l ~= "" then
					list[#list + 1] = l
				end
			end
		elseif type(lines) == "string" and lines ~= "" then
			list[1] = lines
		end
		if #list == 0 or (#list == 1 and list[1] == S.logFull) then
			return
		end
		S.logFull = list[#list]
		S.logToken = (S.logToken or 0) + 1
		local token, gen = S.logToken, S.skipGen
		if S.dimmed then
			S.log.Text = list[#list]
			return
		end
		task.spawn(function()
			for li, text in ipairs(list) do
				-- audit des animations : avancée à TEMPS RÉEL (BattleLayout.typeIndex) : même durée à 30 FPS qu'à 60 FPS, plusieurs caractères par image si besoin
				local cuts = L.typeCuts(text)
				local t0 = os.clock()
				local shown = 0
				while shown < #cuts do
					if not S.alive or S.logToken ~= token then
						return
					end
					if S.skipGen ~= gen then
						S.log.Text = list[#list]
						return
					end
					shown = type(L.typeIndex) == "function" and L.typeIndex(os.clock() - t0, #cuts, S.speed) or (shown + 1)
					S.log.Text = string.sub(text, 1, cuts[shown])
					if shown < #cuts then
						task.wait(L.TYPE_STEP / S.speed)
					end
				end
				if li < #list then
					task.wait(LOG_HOLD / S.speed)
				end
			end
		end)
	end

	-- Bouton Spécial : texte, prêt ou non, et animation de charge (la partie chargée du fond est claire, le reste sombre ; coupure nette à charge / max).
	local function setSpecialButton(sb)
		local b = S.btn.special
		b.Text = sb.text
		b.AutoButtonColor = sb.ready
		b.BackgroundColor3 = rgb(U.special)
		b.BackgroundTransparency = sb.ready and 0 or 1 -- pas prêt : le fond est la barre de charge placée derrière
		b.TextColor3 = sb.ready and rgb(U.darkText) or rgb(U.offText)
		local frac = sb.ready and 1 or L.chargeFill(sb.charge, sb.max)
		S.chargeFrac = frac
		S.specialReady = sb.ready == true
		S.chargeBar.Visible = not sb.ready and not S.dimmed
		pcall(function()
			local pts = {}
			for _, p in ipairs(L.chargeStops(frac, 0.55)) do
				pts[#pts + 1] = ColorSequenceKeypoint.new(p.t, Color3.new(p.m, p.m, p.m))
			end
			S.sGrad.Color = ColorSequence.new(pts)
		end)
	end
	-- Flash du spécial (charge pleine pour le MÊME pet) : voile blanc qui s'éteint, bouton qui gonfle de 12 % puis revient, son « special_ready ». Au plus 1,5 s (0,35 s en
	-- effets réduits), divisé par la vitesse ; « Passer » le termine ; un seul flash à la fois ; arrêté à la destruction.
	function S.flashSpecial()
		S.flashToken = (S.flashToken or 0) + 1
		local token = S.flashToken
		local dur = L.flashSeconds(o.reduced == true, S.speed)
		if type(o.sound) == "function" then
			pcall(o.sound, "special_ready")
		end
		S.sVeil.Visible = true
		local gen = S.skipGen
		task.spawn(function()
			local t0 = os.clock()
			while S.alive and S.flashToken == token do
				local a = (os.clock() - t0) / math.max(0.02, dur)
				if S.skipGen ~= gen then
					a = 1
				end
				local f = L.specialFlash(a)
				pcall(function()
					S.sVeil.BackgroundTransparency = f.veilTransparency
					S.sScale.Scale = o.reduced == true and 1 or f.scale
				end)
				if a >= 1 then
					break
				end
				task.wait(0.03)
			end
			if S.alive and S.flashToken == token then
				pcall(function()
					S.sVeil.Visible = false
					S.sVeil.BackgroundTransparency = 1
					S.sScale.Scale = 1
				end)
			end
		end)
	end
	local function setPips(c, mu)
		local info = L.chargePips(mu and mu.charge, mu and mu.chargeMax)
		if c.pulseTween then
			pcall(function()
				c.pulseTween:Cancel()
			end)
			c.pulseTween = nil
		end
		for i, p in ipairs(c.pips) do
			p.BackgroundColor3 = rgb(info.pips[i] and U.pipOn or U.pipOff)
			p.Size = UDim2.fromOffset(9, 9)
		end
		local last = c.pips[#c.pips]
		if info.ready and last and mu and type(mu.charge) == "number" and not o.reduced then
			c.pulseTween = tween(last, 0.45, { Size = UDim2.fromOffset(12, 12) }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		end
	end
	-- Le bouton « Changer » n'est actif que s'il reste au moins un pet vivant en réserve.
	local function updateSwapButton(sd)
		local any = false
		for _, e in ipairs(L.bench(sd)) do
			if e.alive then
				any = true
			end
		end
		S.swapAny = any
		S.btn.swap.AutoButtonColor = any
		S.btn.swap.BackgroundColor3 = rgb(any and U.swap or U.specialOff)
		S.btn.swap.TextColor3 = rgb(any and U.swapText or U.offText)
	end

	-- Pastilles d'état d'un camp (1 = joueur, 2 = adversaire) : icône + durée, couleur propre à chaque état, rien pour un pet K.O.
	local function setPills(sideIdx, u)
		local list = L.statusPills(u)
		S.pillCount[sideIdx] = #list
		S.pillList[sideIdx] = list
		S.layoutPills()
		if S.tipSide == sideIdx and #list == 0 then
			S.hideTip()
		end
	end
	function S.hideTip()
		S.tipToken = (S.tipToken or 0) + 1
		S.tipSide = nil
		S.tip.Visible = false
	end
	-- Info-bulle d'une pastille : icône, nom et durée (BattleLayout.pillDetail) ; disparaît seule après TIP_SECONDS ou au toucher suivant.
	function S.showTip(sideIdx, i)
		local p = S.pills[sideIdx][i]
		if not (p and p.data and S.alive and not S.dimmed) then
			return
		end
		S.tipToken = (S.tipToken or 0) + 1
		local token = S.tipToken
		local vw, vh = viewportSize()
		vw, vh = L.viewport(vw, vh)
		local r = S.pillLay and S.pillLay[sideIdx].rects[i] or nil
		local lines = 1
		for _ in string.gmatch(p.data.detail, "\n") do
			lines = lines + 1
		end
		local w, h = math.min(300, vw - 16), 20 + 24 * lines
		S.tip.Text = p.data.detail
		S.tip.Size = UDim2.fromOffset(w, h)
		local x = math.max(8, math.min(vw - 8 - w, (r and r.x or 8) - 8))
		local y = sideIdx == 2 and ((r and (r.y + r.h) or 0) + 4) or ((r and r.y or 0) - 4 - h)
		S.tip.Position = UDim2.fromOffset(x, math.max(0, math.min(vh - h, y)))
		S.tip.Visible = true
		S.tipSide = sideIdx
		task.delay(L.TIP_SECONDS, function()
			if S.alive and S.tipToken == token then
				S.hideTip()
			end
		end)
	end

	-- Écran dédié « Changer » : une ligne par pet de l'équipe (nom, niveau, PV chiffrés et barre, charge du spécial, état). Pet K.O. : grisé, non cliquable ; pet au combat :
	-- affiché, non cliquable ; les autres envoient « swapN » (intention seule, le serveur revalide). Construit à l'ouverture, détruit à la fermeture (aucune instance qui traîne).
	function S.closeSwap()
		local ui = S.swapUi
		if not ui then
			return
		end
		S.swapUi = nil
		for _, c in ipairs(ui.conns or {}) do
			pcall(function()
				c:Disconnect()
			end)
		end
		pcall(function()
			ui.frame:Destroy()
		end)
		release(ui.count)
	end
	function S.openSwap()
		if S.swapUi or S.dimmed or not S.alive or not S.lastView or not S.swapAny then
			return
		end
		local rows = L.swapRows(S.lastView.sides[1])
		if #rows == 0 then
			return
		end
		S.hideTip()
		local vw, vh = viewportSize()
		local Rs = L.swapRects(vw, vh, o.safe, #rows)
		local before = S.used
		local okOpen, ui = pcall(function()
			local px, py = Rs.panel.x, Rs.panel.y
			local function rel(r)
				return { x = r.x - px, y = r.y - py, w = r.w, h = r.h }
			end
			local function place(inst, r)
				inst.Position = UDim2.fromOffset(r.x, r.y)
				inst.Size = UDim2.fromOffset(r.w, r.h)
			end
			local function label(parent, props)
				props.BackgroundTransparency = 1
				props.Font = FONT
				props.TextColor3 = props.TextColor3 or rgb(U.text)
				return make("TextLabel", props, parent)
			end
			local frame = make("Frame", { Name = "SwapScreen", BackgroundColor3 = rgb(U.card), BackgroundTransparency = 0.04, BorderSizePixel = 0, ZIndex = 14, Active = true }, S.root)
			place(frame, Rs.panel)
			S.swapTmp = frame
			local u = { frame = frame, rows = {}, conns = {} }
			local function conn(sig, fn)
				u.conns[#u.conns + 1] = sig:Connect(fn)
			end
			local title = label(frame, { Name = "SwapTitle", TextSize = 18, Text = "🔁 Changer de pet", TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 15 })
			place(title, rel(Rs.title))
			local note = label(frame, { Name = "SwapNote", TextSize = 12, Text = "Changer remplace ton action et passe en premier.", TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = rgb(U.muted), ZIndex = 15 })
			place(note, rel(Rs.note))
			for i, row in ipairs(rows) do
				local def = Config.PETS[row.p]
				local bg = row.state == "ready" and U.swap or (row.state == "active" and U.rowActive or U.specialOff)
				local fg = row.state == "ready" and U.swapText or (row.state == "active" and U.text or U.offText)
				local b = make("TextButton", { Name = "SwapRow" .. row.index, Font = FONT, TextSize = 13, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, AutoButtonColor = row.clickable, Active = row.clickable, BackgroundColor3 = rgb(bg), TextColor3 = rgb(fg), ZIndex = 15,
					Text = " " .. (def and def.name or "?") .. " · " .. row.level .. " · " .. row.tag .. "\n " .. row.hpText .. " PV · " .. row.chargeText .. " " .. row.pipsText }, frame)
				make("UICorner", { CornerRadius = UDim.new(0, 10) }, b)
				local rr = rel(Rs.rows[i])
				place(b, rr)
				local barBg = make("Frame", { Name = "SwapHpBack", BackgroundColor3 = rgb(U.hpBack), BorderSizePixel = 0, Position = UDim2.fromOffset(8, rr.h - 9), Size = UDim2.fromOffset(rr.w - 16, 5), ZIndex = 16 }, b)
				make("Frame", { Name = "SwapHpFill", BackgroundColor3 = rgb(L.hpColor(row.frac)), BorderSizePixel = 0, Size = UDim2.fromScale(row.frac, 1), ZIndex = 17 }, barBg)
				u.rows[i] = b
				local index, clickable = row.index, row.clickable
				conn(b.Activated, function()
					if clickable and S.swapUi == u then -- jamais un pet K.O. ni le pet déjà au combat
						S.closeSwap()
						if type(o.sound) == "function" then
							pcall(o.sound, "click")
						end
						o.fire("battleAct", "swap" .. index)
						if type(o.onChosen) == "function" then
							o.onChosen()
						end
					elseif S.swapUi == u and type(o.sound) == "function" then
						pcall(o.sound, "refuse")
					end
				end)
			end
			local back = make("TextButton", { Name = "SwapBack", Font = FONT, TextSize = 15, Text = "↩ Retour", AutoButtonColor = true, BackgroundColor3 = rgb(U.flee), TextColor3 = rgb(U.fleeText), ZIndex = 15 }, frame)
			make("UICorner", { CornerRadius = UDim.new(0, 10) }, back)
			place(back, rel(Rs.back))
			conn(back.Activated, function()
				S.closeSwap()
			end)
			return u
		end)
		if okOpen and ui then
			ui.count = S.used - before
			S.swapUi = ui
		else
			pcall(function()
				S.swapTmp:Destroy()
			end)
			release(S.used - before)
		end
		S.swapTmp = nil
	end

	-- Applique la vue du serveur (PV, niveaux, points d'état, charge, créatures). `info.delay` : retard (s) du remplacement d'une créature (laisse jouer les coups).
	function scene.update(view, info)
		if not S.alive or type(view) ~= "table" or type(view.sides) ~= "table" then
			return
		end
		local delay = type(info) == "table" and type(info.delay) == "number" and info.delay or 0
		S.lastView = view
		local me, foe = view.sides[1], view.sides[2]
		if not (me and foe and me.units and foe.units) then
			return
		end
		pcall(function()
			local hit = S.hitAt or {}
			S.hitAt = {}
			updateCard(S.foeCard, foe, true, hit[2])
			updateCard(S.meCard, me, true, hit[1])
			scene.setQueue(L.turnQueue(info and info.events, view, 3), me.units[me.active], foe.units[foe.active])
			local mu = me.units[me.active]
			setPips(S.meCard, mu)
			local ss = o.specialState and mu and o.specialState(mu) or { text = "Spécial", ready = true }
			local sb = L.specialButton(ss)
			setSpecialButton(sb)
			-- flash : seulement quand la charge du MÊME pet devient pleine (jamais au changement de pet ni à la 1re vue)
			local curKey = mu and (tostring(mu.p) .. ":" .. tostring(me.active)) or nil
			local cur = { key = curKey, full = type(mu) == "table" and L.chargePips(mu.charge, mu.chargeMax).ready == true }
			local trans = L.specialTransition(S.specialPrev, cur)
			S.specialPrev = cur
			if trans == "flash" and not view.over then
				if delay > 0 then -- le flash attend la fin des coups du tour
					task.delay(delay, function()
						if S.alive and not S.dimmed then
							S.flashSpecial()
						end
					end)
				else
					S.flashSpecial()
				end
			end
			updateSwapButton(me)
			S.setTray(false)
			setPills(1, mu)
			setPills(2, foe.units[foe.active])
			for side = 1, 2 do
				local sd = view.sides[side]
				local u = sd.units[sd.active]
				local pd = S.pedestals[side]
				if u and pd then
					local tcol = L.typeColor(u.type)
					pd.glow.Color = rgb(tcol)
					if pd.column then
						pd.column.Color = rgb(tcol)
					end
				end
				local key = u and (tostring(u.p) .. ":" .. tostring(sd.active)) or nil
				if u and key ~= S.cur[side] then
					S.cur[side] = key
					S.swapToken[side] = S.swapToken[side] + 1
					local token = S.swapToken[side]
					local old = S.puppets[side]
					local function swapIn()
						if S.alive and S.swapToken[side] == token then
							S.setPuppet(side, u, true)
						end
					end
					if old and old.model and delay > 0 then
						task.delay(delay, function()
							if S.alive and S.swapToken[side] == token then
								old.busy = old.busy + 1
								local from = old.base -- pet K.O. déjà couché : il s'enfonce depuis sa pose (jamais de retour brusque debout)
								if old.fainted then
									pcall(function()
										from = old.model:GetPivot()
									end)
								end
								animate(0.22, function(a)
									if old.model and old.model.Parent then
										old.model:PivotTo(CFrame.new(0, -3 * a, 0) * from)
									end
									if a >= 1 then
										swapIn()
									end
								end)
							end
						end)
					else
						swapIn()
					end
				end
			end
			if view.over then
				for _, b in pairs(S.btn) do
					b.AutoButtonColor = false
				end
				-- lot 19 : fin du combat, la créature encore debout fait sa joie (Happy), après les coups du tour
				task.delay(delay, function()
					for side = 1, 2 do
						local pz = S.puppets[side]
						local sd = view.sides[side]
						local u = sd and sd.units and sd.units[sd.active]
						if S.alive and pz and not pz.fainted and u and (u.hp == nil or u.hp > 0) and S.playAnim(pz, "Happy") then
							pz.animLive = true
						elseif S.alive and pz and pz.fainted and pz.anim and pz.anim.state == "Faint" and S.playAnim(pz, "Idle") then
							-- lot 20 : la créature K.O. se relève doucement à la fin du combat (Faint -> Getup -> Idle ; sans PetAnimMotion : retour direct au repos)
							pz.animLive = true
						end
					end
				end)
			end
		end)
	end

	-- Position de l'écran (coordonnées de l'interface) au-dessus d'une créature : projection par la caméra de la scène, sinon estimation pure de BattleLayout.
	function scene.anchor(side)
		local sc = S.sc
		local ok, x, y = pcall(function()
			local pos = side == 1 and sc.me or sc.foe
			local v = S.cam:WorldToViewportPoint(Vector3.new(pos.x, 3.2, pos.z))
			return v.X - 5, v.Y - 5
		end)
		if ok and type(x) == "number" and type(y) == "number" and x == x and y == y then
			return x, y
		end
		local vw, vh = viewportSize()
		local a = L.anchor(side, vw, vh, o.safe)
		return a.x, a.y
	end

	-- Étiquette flottante au-dessus d'une créature (nombre de dégâts ou message de type) ; au plus MAX_POPUPS à la fois, détruite après 0,8 s au plus
	-- audit des animations : l'étiquette est placée (BattleLayout.popupBox) pour que tout son trajet évite les cartes de PV, la grille d'actions et la narration,
	-- et gonfle brièvement à l'apparition (`pop` = facteur de taille de départ, 1 = aucun ; taille plafonnée par BattleLayout.TEXT_MAX)
	local function popup(side, text, color, size, rise, lift, pop)
		if S.popups >= L.MAX_POPUPS or not S.alive then
			return
		end
		S.popups = S.popups + 1
		local x, y = scene.anchor(side)
		local sz = size or 24
		local small = S.rects and S.rects.small == true
		local peak = (S.punch.pop and type(pop) == "number") and pop or 1
		local w = type(L.popupWidth) == "function" and L.popupWidth(text, sz * peak) or 200
		y = y - (lift or 14)
		if type(L.popupBox) == "function" and S.rects then
			x, y = L.popupBox(S.rects, x, y, w, 32, rise or 40)
		end
		local ok, lbl = pcall(function()
			return make("TextLabel", { Name = "Popup", BackgroundTransparency = 1, Font = FONT, TextSize = peak > 1 and L.popSize(sz, peak, 0, small) or sz, Text = text, TextColor3 = rgb(color), TextStrokeTransparency = 0.2, TextStrokeColor3 = Color3.fromRGB(10, 14, 18), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(w, 32), ZIndex = 9 }, S.root)
		end)
		if not ok then
			S.popups = S.popups - 1
			return
		end
		local dur = L.animSeconds(0.8, S.speed)
		if peak > 1 then -- gonflement 0,14 s (taille de texte : aucune instance de plus)
			tween(lbl, L.animSeconds(L.PUNCH.popSeconds, S.speed), { TextSize = sz }, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		end
		tween(lbl, dur, { Position = UDim2.fromOffset(x, y - (rise or 40)), TextTransparency = 1, TextStrokeTransparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		task.delay(dur + 0.05, function()
			pcall(function()
				lbl:Destroy()
			end)
			release(1)
			S.popups = math.max(0, S.popups - 1)
		end)
	end

	-- Élan : avancée et saut propres à la famille (BattleLayout.familyMotion) ; le spécial joue Attack2, l'attaque normale Attack1 (membres : PetAnim).
	local function lunge(side, special)
		local pz = S.puppets[side]
		if not (pz and pz.model) then
			return
		end
		pz.busy = pz.busy + 1
		local mo = (type(L.familyMotion) == "function" and L.familyMotion(pz.family)) or { reach = 3.2, hop = 0.6 }
		S.playAnim(pz, special and "Attack2" or "Attack1")
		animate(0.32, function(a)
			if pz.model and pz.model.Parent then
				pz.model:PivotTo(pz.base * CFrame.new(0, mo.hop * math.sin(math.pi * a), -mo.reach * math.sin(math.pi * a)))
			end
			if a >= 1 then
				pz.busy = math.max(0, pz.busy - 1)
			end
		end)
	end
	local function recoil(side)
		local pz = S.puppets[side]
		if not (pz and pz.model) then
			return
		end
		if pz.fainted then -- déjà à terre (coup de trop dans le même tour) : pas de recul qui le remettrait debout
			return
		end
		pz.busy = pz.busy + 1
		-- flash blanc du pet touché : TOUTES ses pièces (couleurs relevées à la construction) si les retours de jeu sont actifs, sinon le corps seul (comportement d'avant)
		local flashAll = S.punch.flash and type(pz.parts) == "table" and #pz.parts > 0
		local function paint(white)
			if flashAll then
				for _, e in ipairs(pz.parts) do
					pcall(function()
						e.part.Color = white and Color3.fromRGB(255, 255, 255) or e.color
					end)
				end
			else
				pcall(function()
					pz.body.Color = white and Color3.fromRGB(255, 255, 255) or pz.color
				end)
			end
		end
		paint(true)
		local restored = false
		local mo = (type(L.familyMotion) == "function" and L.familyMotion(pz.family)) or { recoil = 0.4, shake = 28 }
		S.playAnim(pz, "Hurt")
		animate(0.3, function(a)
			if pz.model and pz.model.Parent and not pz.fainted then
				pz.model:PivotTo(pz.base * CFrame.new(math.sin(a * mo.shake) * mo.recoil * (1 - a), 0, 0))
			end
			if a >= 0.35 and not restored then
				restored = true
				paint(false)
			end
			if a >= 1 then
				pz.busy = math.max(0, pz.busy - 1)
			end
		end)
	end
	-- Secousse légère du MONDE 3D seulement (ViewportFrame, qui déborde de 5 px) sur un gros coup : amplitude plafonnée à 5 px, 0,22 s, une seule à la fois ;
	-- « Passer », la fin ou la destruction remettent la scène à sa place. Cartes, PV, boutons et narration ne bougent jamais.
	function S.shake(amp)
		if not (type(amp) == "number" and amp > 0 and S.alive and S.vp) then
			return
		end
		S.shakeToken = (S.shakeToken or 0) + 1
		local token, gen = S.shakeToken, S.skipGen
		local dur = math.max(0.05, L.animSeconds(L.PUNCH.shakeSeconds, S.speed))
		task.spawn(function()
			local t0 = os.clock()
			while S.alive and S.shakeToken == token and S.skipGen == gen do
				local t = os.clock() - t0
				if t >= dur then
					break
				end
				local dx, dy = L.shakeOffset(t, dur, amp)
				pcall(function()
					S.vp.Position = UDim2.fromOffset(-5 + dx, -5 + dy)
				end)
				task.wait(0.016)
			end
			if S.alive and S.shakeToken == token then
				pcall(function()
					S.vp.Position = UDim2.fromOffset(-5, -5)
				end)
			end
		end)
	end
	-- Chute du pet K.O. : animation Faint (PetAnim) si elle existe, sinon repli : il bascule sur le côté et s'enfonce un peu (0,35 s). Il reste couché (pas de
	-- balancement) jusqu'au remplacement ou à la fin du combat. Jamais deux fois.
	function S.faint(side)
		local pz = S.puppets[side]
		if not (pz and pz.model) or pz.fainted then
			return
		end
		pz.fainted = true
		if S.playAnim(pz, "Faint") then
			pz.animLive = true
			return
		end
		pz.busy = pz.busy + 1
		local dir = side == 1 and 1 or -1
		animate(L.KO_SECONDS, function(a)
			local e = 1 - (1 - a) * (1 - a)
			if pz.model and pz.model.Parent then
				pz.model:PivotTo(pz.base * CFrame.new(0, -0.6 * e, 0) * CFrame.Angles(0, 0, dir * math.rad(80) * e))
			end
			if a >= 1 then
				pz.busy = math.max(0, pz.busy - 1)
			end
		end)
	end
	local function hop(side)
		local pz = S.puppets[side]
		if not (pz and pz.model) then
			return
		end
		pz.busy = pz.busy + 1
		animate(0.35, function(a)
			if pz.model and pz.model.Parent then
				pz.model:PivotTo(pz.base * CFrame.new(0, 1.2 * math.sin(math.pi * a), 0))
			end
			if a >= 1 then
				pz.busy = math.max(0, pz.busy - 1)
			end
		end)
	end

	-- Animations des événements d'un tour, dans l'ordre : élan de l'attaquant, MESSAGE DE TYPE tout de suite (avant le résultat), puis à l'impact (0,16 s) recul de la
	-- cible, nombre de dégâts coloré par efficacité avec icône et début du défilement des PV. Coups décalés (cadence de BattleLayout, divisée par la vitesse). « Passer »
	-- annule ce qui n'a pas démarré. Retourne la durée totale (s) pour différer le remplacement d'une créature. Ne touche JAMAIS au serveur ni au minuteur du tour.
	function scene.cues(events)
		-- retours Studio 4 : un nouveau tour TERMINE aussitôt les animations du précédent (jamais deux tours superposés ni de retard qui s'accumule ;
		-- le joueur qui joue vite n'attend jamais l'affichage)
		if (S.busyUntil or 0) > os.clock() then
			S.skipGen = S.skipGen + 1
		end
		local gen = S.skipGen
		S.hitAt = {}
		local tl = L.timeline(events, S.speed) -- chronologie partagée avec les sons et les effets de type de BattleUi
		local lv = S.lastView
		local function maxHpOf(side)
			local sd = lv and lv.sides and lv.sides[side]
			local u = sd and sd.units and sd.units[sd.active]
			return u and u.maxHp or nil
		end
		-- sons du tour (Config.SOUNDS seulement) : attaque = son du type, spécial = special_hit, changement voulu = click ; BattleUi laisse les effets de type jouer les attaques (attackSounds = false)
		for _, sn in ipairs(L.soundPlan(Config, events, { typeOf = function(p) return Battle.SPECIES_TYPE and Battle.SPECIES_TYPE[p] or nil end, speed = S.speed, attackSounds = o.attackSounds ~= false })) do
			task.delay(sn.at, function()
				if S.alive and S.skipGen == gen and type(o.sound) == "function" then
					pcall(o.sound, sn.key)
				end
			end)
		end
		for _, it in ipairs(tl.items) do
			local ev, cue = events[it.index], it.cue
			do
				local at, impact = it.at, it.impact
				if cue.anim == "attack" and S.hitAt[cue.target] == nil then
					S.hitAt[cue.target] = impact
				end
				local weight = L.hitWeight(ev, maxHpOf(cue.target))
				local amp = L.shakeAmp(weight, S.punch, ev)
				local pop = weight == "heavy" and L.PUNCH.popHeavy or L.PUNCH.popLight
				task.delay(at, function()
					if not S.alive or S.skipGen ~= gen then
						return
					end
					pcall(function()
						if cue.anim == "attack" then
							lunge(cue.actor, cue.special)
							if cue.message then -- « ▲ Super efficace ! » / « ▼ Peu efficace » : affiché AVANT le nombre, au-dessus de la cible
								popup(cue.target, cue.message.icon .. " " .. cue.message.text, cue.message.rgb, L.textSize("message", S.rects and S.rects.small), 22, 50, L.PUNCH.popLight)
							end
							task.delay(impact - at, function()
								if S.alive and S.skipGen == gen then
									pcall(recoil, cue.target)
									if cue.popup then
										pcall(popup, cue.popup.side, cue.popup.text, cue.popup.rgb, cue.special and L.textSize("popup", false) or L.textSize("popup", true), 32, 14, pop)
									end
									if amp > 0 then
										pcall(S.shake, amp)
									end
								end
							end)
							if it.koAt then -- la cible tombe à 0 PV : elle s'effondre après le recul (avant : elle restait debout jusqu'au remplacement)
								task.delay(it.koAt - at, function()
									if S.alive and S.skipGen == gen then
										pcall(S.faint, it.ko)
									end
								end)
							end
						elseif cue.anim == "ko" then -- lot 19 : l'équipe est à terre ; la créature s'effondre (Faint, ou repli) si ce n'est pas déjà fait
							S.faint(cue.actor)
						elseif cue.anim == "guard" then
							-- lot 20 : posture de défense de l'espèce (PetAnimMotion : garde, esquive ou bouclier) ; sans module ni animateur : le petit saut d'origine
							if not S.playAnim(S.puppets[cue.actor], "Defend") then
								hop(cue.actor)
							end
							if cue.popup then
								popup(cue.popup.side, cue.popup.text, cue.popup.rgb, L.textSize("popup", true), 30, 14)
							end
						elseif cue.anim == "heal" then
							hop(cue.actor)
							if cue.popup then
								popup(cue.popup.side, cue.popup.text, cue.popup.rgb, L.textSize("popup", true), 30, 14)
							end
						end
					end)
				end)
			end
		end
		S.busyUntil = os.clock() + tl.visible
		return math.max(tl.total, L.animSeconds(L.TAIL, S.speed))
	end

	-- Ordre du tour : 3 pastilles (emoji du pet qui agit) sous la carte adverse ; la première est mise en avant.
	function scene.setQueue(sides, mu, fu)
		-- thème icônes : PNG de l'espèce qui agit ; sans PNG, la pastille reste vide (jamais d'emoji)
		-- pcall : hors Roblox (tests du runtime factice, service absent) la PNG est simplement absente
		local function iconUrl(u)
			local ok, url = pcall(function()
				local IconKeys = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("IconKeys"))
				return IconKeys.urlOf(game:GetService("ReplicatedStorage"):FindFirstChild("Icons"), Config.ICONS, IconKeys.species(Config.BESTIARY, u and u.p))
			end)
			return ok and url or nil
		end
		for i, q in ipairs(S.queue) do
			local side = sides[i]
			q.frame.Visible = side ~= nil
			if side then
				q.frame.BackgroundColor3 = rgb(side == 1 and U.meChip or U.foeChip)
				local u = side == 1 and mu or fu
				local url = iconUrl(u)
				q.emoji.Text = ""
				if url then
					q.img = q.img or make("ImageLabel", { Name = "QueueIcon", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), ZIndex = 9 }, q.emoji)
					q.img.Image = url
					q.img.Visible = true
				elseif q.img then
					q.img.Visible = false
				end
				q.frame.BackgroundTransparency = i == 1 and 0 or 0.35
			end
		end
	end

	function scene.setSpeed(v)
		S.speed = math.max(1, math.min(3, math.floor(v or 1)))
		S.btn.speed.Text = L.speedLabel(S.speed)
	end
	function scene.skip() -- termine immédiatement les animations en cours (le jeu et le serveur ne sont pas concernés)
		S.skipGen = S.skipGen + 1
		S.busyUntil = 0
	end
	-- Instant (os.clock) où les coups du dernier tour auront fini d'être visibles (0 si rien ne joue) : BattleUi attend jusque-là avant l'écran de fin.
	function scene.busyUntil()
		return S.busyUntil or 0
	end
	function scene.speed()
		return S.speed
	end
	function scene.punch() -- réglages effectifs des retours de jeu (lecture seule, tests)
		return S.punch
	end
	S.canSkip = o.canSkip == true

	function scene.setDim(on)
		S.dimmed = on == true
		S.dim.Visible = true
		if on then
			S.dim.BackgroundTransparency = 1
			tween(S.dim, 0.8, { BackgroundTransparency = 0.45 })
		else
			S.dim.BackgroundTransparency = 1
			S.dim.Visible = false
		end
		for _, b in pairs(S.btn) do
			b.Visible = not on
		end
		S.btn.skip.Visible = not on and S.canSkip
		S.logFrame.Visible = not on
		S.closeSwap()
		S.hideTip()
		S.chargeBar.Visible = not on and S.specialReady ~= true
		for side = 1, 2 do
			for _, p in ipairs(S.pills[side]) do
				p.btn.Visible = not on and p.data ~= nil
			end
		end
	end

	function S.setTray(v) -- ouvre (true) ou ferme (false) l'écran « Changer »
		if v == true then
			S.openSwap()
		else
			S.closeSwap()
		end
	end
	local function act(action)
		if not S.alive or S.dimmed then
			return
		end
		if type(o.sound) == "function" then -- un son par action (Config.SOUNDS, coupé si SOUNDS_ENABLED = false : géré par l'appelant)
			pcall(o.sound, "click")
		end
		o.fire("battleAct", action)
		if type(o.onChosen) == "function" then
			o.onChosen()
		end
	end
	local function conn(sig, fn)
		local c = sig:Connect(fn)
		S.conns[#S.conns + 1] = c
	end
	conn(S.btn.attack.Activated, function()
		S.setTray(false)
		act("attack")
	end)
	conn(S.btn.special.Activated, function()
		S.setTray(false)
		local mu = S.lastView and S.lastView.sides[1].units[S.lastView.sides[1].active]
		local ss = mu and o.specialState and o.specialState(mu)
		if ss and ss.ready then -- le serveur revalide (« spécial pas prêt (x/5) ») : ce test n'est que du confort
			act("skill")
		elseif ss then
			if type(o.sound) == "function" then
				pcall(o.sound, "refuse")
			end
			scene.setStatus("Spécial pas prêt (" .. tostring(ss.charge or 0) .. "/" .. tostring(ss.max or L.CHARGE_MAX) .. ") : attaque pour charger !")
		end
	end)
	conn(S.btn.swap.Activated, function()
		if S.dimmed then
			return
		end
		if S.swapUi then
			S.closeSwap()
		elseif S.swapAny then
			if type(o.sound) == "function" then
				pcall(o.sound, "click")
			end
			S.openSwap()
		elseif type(o.sound) == "function" then -- plus aucun pet vivant en réserve : rien à ouvrir
			pcall(o.sound, "refuse")
		end
	end)
	for side = 1, 2 do -- toucher une pastille d'état : info-bulle (icône, nom, durée) ; la même pastille la referme
		for i, p in ipairs(S.pills[side]) do
			conn(p.btn.Activated, function()
				if S.tip.Visible and S.tipSide == side and S.tipIndex == i then
					S.hideTip()
				else
					S.showTip(side, i)
					S.tipIndex = i
				end
			end)
		end
	end
	conn(S.btn.speed.Activated, function() -- 1x -> 2x -> 3x -> 1x ; mémorisé par l'appelant (réglage local)
		local v = L.speedNext(S.speed)
		scene.setSpeed(v)
		if type(o.sound) == "function" then
			pcall(o.sound, "click")
		end
		if type(o.onSpeed) == "function" then
			pcall(o.onSpeed, v)
		end
	end)
	conn(S.btn.skip.Activated, function() -- « Passer l'animation » : les animations en cours se terminent aussitôt
		scene.skip()
		if type(o.onSkip) == "function" then
			pcall(o.onSkip)
		end
	end)
	local fleeConfirm = true -- deux appuis seulement si l'abandon coûte (duel, classé) ; un seul en tour / PNJ (L.fleeNeedsConfirm)
	if type(L.fleeNeedsConfirm) == "function" then
		fleeConfirm = L.fleeNeedsConfirm(mode) ~= false
	end
	conn(S.btn.flee.Activated, function()
		if S.dimmed then
			return
		end
		S.setTray(false)
		if S.fleeToken > 0 or not fleeConfirm then
			S.fleeToken = 0
			S.btn.flee.Text = "🏃 Fuir"
			if type(o.onFlee) == "function" then
				o.onFlee()
			else
				o.fire("battleQuit")
			end
			return
		end
		S.fleeToken = S.fleeToken + 1
		local token = S.fleeToken
		S.btn.flee.Text = "Sûr ?"
		task.delay(3, function()
			if S.alive and S.fleeToken == token then
				S.fleeToken = 0
				S.btn.flee.Text = "🏃 Fuir"
			end
		end)
	end)
	pcall(function()
		conn(o.gui:GetPropertyChangedSignal("AbsoluteSize"), function()
			if S.alive then
				pcall(S.relayout)
			end
		end)
	end)

	-- Une seule boucle (20 Hz) : balancement au repos (si plan.bob) et pas des animateurs PetAnim. Un animateur n'est avancé que pendant un état de combat
	-- (puis un dernier pas pour revenir au repos), en joie de fin (Happy) ou au repos si plan.bob : aucune charge quand rien ne bouge. Arrêtée à la destruction.
	if plan.bob or S.animMod() then
		task.spawn(function()
			local last = os.clock()
			while S.alive do
				task.wait(0.05)
				local t = os.clock()
				local dt = math.min(0.2, t - last)
				last = t
				for side = 1, 2 do
					local pz = S.puppets[side]
					if plan.bob and pz and pz.busy == 0 and not pz.fainted and pz.model and pz.base then
						pcall(function()
							pz.model:PivotTo(pz.base * CFrame.new(0, math.sin(t * 2.2 + side) * 0.12, 0))
						end)
					end
					if pz and pz.anim then
						local busy = false
						pcall(function()
							busy = pz.anim:IsBusy()
						end)
						if busy or pz.animDirty or pz.animLive or plan.bob then
							pcall(function()
								pz.anim:Step(dt)
							end)
							pz.animDirty = busy
						end
					end
				end
			end
		end)
	end

	-- Destruction complète : boucles arrêtées, connexions coupées, racine (donc tout le monde 3D et l'interface) détruite.
	function scene.destroy()
		if not S.alive then
			return
		end
		pcall(S.closeSwap) -- coupe les connexions de l'écran « Changer » s'il est ouvert
		S.alive = false
		for _, c in ipairs(S.conns) do
			pcall(function()
				c:Disconnect()
			end)
		end
		S.conns = {}
		for side = 1, 2 do
			local pz = S.puppets[side]
			if pz and pz.anim then
				pcall(function()
					pz.anim:Destroy()
				end)
				pz.anim = nil
			end
		end
		pcall(function()
			S.root:Destroy()
		end)
		S.mob = nil
		S.used = 0
		S.puppets = {}
	end

	scene.update(view0, nil)
	return scene
end

return BattleScene
