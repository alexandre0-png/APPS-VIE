-- ModuleScript : StarterPlayerScripts/CalendarOpenFx (2026-12-16) : courte animation d'OUVERTURE D'ŒUF quand un jour du calendrier est récupéré.
-- CLIENT SEULEMENT, purement visuelle : déclenchée quand l'état du calendrier envoyé par le SERVEUR passe un jour à « c » (réclamé) ; la récompense elle-même
-- reste décidée et versée par le serveur (action calClaim, inchangée). Aucun asset externe : œuf dessiné (deux moitiés de coquille aux couleurs de la rareté),
-- éclats et halo en Frames, texte. Durée ~1,9 s ; un appui la ferme. Une seule à la fois (une nouvelle annule la précédente) ; annulée proprement (tweens
-- arrêtés, interface détruite) par play() suivant, cancel(), un appui ou la destruction de son parent. Pas d'affectation composée ni de saut de boucle.
--   CalendarOpenFx.dayClaimed(prevCal, newCal) -> jour (1..30) passé à « c », ou nil            (pur, testé)
--   CalendarOpenFx.caption(Config, day) -> { tier = rareté de l'œuf ou nil, title = texte }    (pur, testé)
--   CalendarOpenFx.plan() -> étapes { name, at, dur } ; CalendarOpenFx.total() -> durée (s)    (pur, testé)
--   CalendarOpenFx.play(ctx, cap) -> handle { cancel = fn } ; ctx = { parent, make, corner, text, tween = TweenService, COL, tierColor = fn(tier) }
local CalendarOpenFx = {}

CalendarOpenFx.STEPS = { { "pop", 0.18 }, { "shake", 0.45 }, { "crack", 0.16 }, { "burst", 0.35 }, { "hold", 0.5 }, { "fade", 0.25 } }
CalendarOpenFx.EGG = { w = 96, h = 120 }
CalendarOpenFx.Z = 60

function CalendarOpenFx.plan()
	local out, at = {}, 0
	for _, st in ipairs(CalendarOpenFx.STEPS) do
		out[#out + 1] = { name = st[1], at = at, dur = st[2] }
		at = at + st[2]
	end
	return out
end

function CalendarOpenFx.total()
	local t = 0
	for _, st in ipairs(CalendarOpenFx.STEPS) do
		t = t + st[2]
	end
	return t
end

-- Jour passé de « t » / « m » / autre à « c » entre deux vues serveur du MÊME cycle (un nouveau cycle ne déclenche rien).
function CalendarOpenFx.dayClaimed(prev, cur)
	if type(prev) ~= "table" or type(cur) ~= "table" or type(prev.states) ~= "string" or type(cur.states) ~= "string" then
		return nil
	end
	if prev.cycle ~= cur.cycle or #prev.states ~= #cur.states then
		return nil
	end
	for d = 1, #cur.states do
		if string.sub(cur.states, d, d) == "c" and string.sub(prev.states, d, d) ~= "c" then
			return d
		end
	end
	return nil
end

function CalendarOpenFx.caption(Config, day)
	local CC = type(Config) == "table" and Config.CALENDAR or nil
	local r = CC and CC.rewards and CC.rewards[day] or nil
	if type(day) ~= "number" or type(r) ~= "table" then
		return { tier = nil, title = "Jour récupéré !" }
	end
	if type(r.egg) == "number" and Config.TIERS[r.egg] then
		return { tier = r.egg, title = "Jour " .. day .. " : œuf " .. Config.TIERS[r.egg].name .. " !" }
	end
	if r.draw then
		local top = type(CC.draw) == "table" and CC.draw[#CC.draw] and CC.draw[#CC.draw].tier or nil
		return { tier = top, title = "Jour " .. day .. " : œuf surprise !" }
	end
	return { tier = nil, title = "Jour " .. day .. " récupéré !" }
end

local active = nil

function CalendarOpenFx.play(ctx, cap)
	if active then
		active.cancel()
	end
	local h = { done = false }
	local tweens, conns = {}, {}
	local root = nil
	function h.cancel()
		if h.done then
			return
		end
		h.done = true
		for _, tw in ipairs(tweens) do
			pcall(function()
				tw:Cancel()
			end)
		end
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		if root then
			root:Destroy()
		end
		if active == h then
			active = nil
		end
	end
	active = h
	if type(ctx) ~= "table" or ctx.parent == nil or type(cap) ~= "table" then
		h.cancel()
		return h
	end
	local COL, Z = ctx.COL, CalendarOpenFx.Z
	local col = cap.tier and ctx.tierColor(cap.tier) or COL.yellow
	local function tw(obj, dur, props, style, dir)
		local t = ctx.tween:Create(obj, TweenInfo.new(dur, style or Enum.EasingStyle.Quad, dir or Enum.EasingDirection.Out), props)
		tweens[#tweens + 1] = t
		t:Play()
		return t
	end
	-- fond (bouton plein écran : un appui ferme), halo, œuf en deux moitiés, titre
	root = ctx.make("TextButton", {
		Name = "CalOpenFx",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 1,
		Text = "",
		AutoButtonColor = false,
		ZIndex = Z,
	}, ctx.parent)
	conns[#conns + 1] = root.Activated:Connect(h.cancel)
	conns[#conns + 1] = root.Destroying:Connect(function()
		root = nil
		h.cancel()
	end)
	local E = CalendarOpenFx.EGG
	local box = ctx.make(
		"Frame",
		{ Name = "DecoEggBox", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.45), Size = UDim2.fromOffset(E.w, E.h), BackgroundTransparency = 1, ZIndex = Z + 1 },
		root
	)
	local halo = ctx.make("Frame", {
		Name = "DecoHalo",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(10, 10),
		BackgroundColor3 = col,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ZIndex = Z + 1,
	}, box)
	ctx.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, halo)
	local function half(name, top)
		local clip = ctx.make(
			"Frame",
			{ Name = name, Position = UDim2.fromScale(0, top and 0 or 0.5), Size = UDim2.fromScale(1, 0.5), BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = Z + 2 },
			box
		)
		local shell = ctx.make(
			"Frame",
			{ Name = "DecoShell", Position = UDim2.fromScale(0.12, top and 0 or -1), Size = UDim2.fromScale(0.76, 2), BackgroundColor3 = col, BorderSizePixel = 0, ZIndex = Z + 2 },
			clip
		)
		ctx.make("UICorner", { CornerRadius = UDim.new(0.5, 0) }, shell)
		local stroke = ctx.make("UIStroke", { Color = Color3.fromRGB(20, 20, 30), Thickness = 2 }, shell)
		ctx.make("UIGradient", { Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(150, 150, 150)), Rotation = 90 }, shell)
		return clip, shell, stroke
	end
	local topH, topShell, topStroke = half("DecoTop", true)
	local botH, botShell, botStroke = half("DecoBottom", false)
	local title = ctx.text(root, {
		Name = "CalOpenTitle",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0.45, E.h / 2 + 14),
		Size = UDim2.new(0.9, 0, 0, 30),
		Text = tostring(cap.title or ""),
		TextSize = 22,
		TextColor3 = COL.text,
		TextTransparency = 1,
		TextStrokeTransparency = 1,
		ZIndex = Z + 3,
	})
	-- chronologie (task.delay vérifie h.done : rien ne s'exécute après une annulation)
	local P = {}
	for _, st in ipairs(CalendarOpenFx.plan()) do
		P[st.name] = st
	end
	local function at(name, fn)
		task.delay(P[name].at, function()
			if not h.done then
				fn(P[name].dur)
			end
		end)
	end
	box.Size = UDim2.fromOffset(E.w * 0.4, E.h * 0.4)
	at("pop", function(d)
		tw(root, d, { BackgroundTransparency = 0.45 })
		tw(box, d, { Size = UDim2.fromOffset(E.w, E.h) }, Enum.EasingStyle.Back)
	end)
	at("shake", function(d)
		local n = 6
		for k = 1, n do
			task.delay((k - 1) * d / n, function()
				if not h.done then
					tw(box, d / n, { Rotation = (k % 2 == 0) and -10 or 10 }, Enum.EasingStyle.Sine)
				end
			end)
		end
	end)
	at("crack", function(d)
		tw(box, d, { Rotation = 0 })
		tw(topH, d, { Position = UDim2.new(0, -6, 0, -26), Rotation = -18 })
		tw(botH, d, { Position = UDim2.new(0, 4, 0.5, 14), Rotation = 8 })
	end)
	at("burst", function(d)
		halo.BackgroundTransparency = 0.2
		tw(halo, d, { Size = UDim2.fromOffset(E.w * 2.4, E.w * 2.4), BackgroundTransparency = 1 })
		tw(topShell, d, { BackgroundTransparency = 0.6 })
		tw(botShell, d, { BackgroundTransparency = 0.6 })
		tw(topStroke, d, { Transparency = 0.6 })
		tw(botStroke, d, { Transparency = 0.6 })
		tw(title, d, { TextTransparency = 0, TextStrokeTransparency = 0.4 }, Enum.EasingStyle.Back)
	end)
	at("fade", function(d)
		tw(root, d, { BackgroundTransparency = 1 })
		tw(title, d, { TextTransparency = 1, TextStrokeTransparency = 1 })
		tw(topShell, d, { BackgroundTransparency = 1 })
		tw(botShell, d, { BackgroundTransparency = 1 })
		tw(topStroke, d, { Transparency = 1 })
		tw(botStroke, d, { Transparency = 1 })
		task.delay(d, h.cancel)
	end)
	return h
end

return CalendarOpenFx
