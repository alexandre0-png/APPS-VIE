--!nocheck
-- Tests Lune : INTERIEUR DES PANNEAUX (refonte « menus interieur », 2026-12-16). Doc : Jeu-2-Rodeo-IMPL-MENUS-INTERIEUR.md.
-- Les vrais modules d'ecran du client (ZooUI, MissionsUI, AlbumUI, ShopUI, CalendarUI, CrateUI, EndScreenUI, ReviveUI,
-- HubPanel) sont charges sur de faux Instances dont AbsoluteSize / AbsolutePosition sont CALCULES (UDim2, ancrage,
-- UIListLayout, UIGridLayout, UIPadding, SizeConstraint) ; chaque ecran est rendu sur 360x640, 390x844, 844x390,
-- 768x1024, 1920x1080 et en console (1920x1080, televiseur), puis audite :
--   * rien ne deborde de l'ecran ni du panneau (contenu d'une liste defilante : seulement en largeur) ;
--   * aucun texte ne deborde de son cadre (estimation Theme.textEm par classe de caractere, mesuree sur la Fredoka :
--     0,56 em minuscule, 0,67 em majuscule ; police minimale si le texte est mis a l'echelle) et aucune police sous 16 px (18 px en console) ;
--   * aucun bouton sous un fond (ZIndex du parent, ou forme pleine dessinee par-dessus), boutons cliquables >= 44 px,
--     deux boutons ne se chevauchent jamais ;
--   * un seul gestionnaire d'activation par bouton, et un bouton actif visible en a toujours un ;
--   * etats vides illustres (« Rien pour le moment »).
-- MenuStyle (pur) : tailles, segments, etoiles, icones, rectangles d'une ligne sur toutes les largeurs.
-- NON VERIFIE dans Studio : rendu reel des polices (largeur exacte), images, ordre de dessin reel.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local ButtonGuard = require("../src/ReplicatedStorage/WildRush/ButtonGuard")
local MenuStyle = require("../src/ReplicatedStorage/WildRush/MenuStyle")
local Theme = require("../src/ReplicatedStorage/WildRush/Theme")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local DEVICE =
	{ TenFoot = false, Touch = false, Keyboard = true, Gamepad = false, Last = roblox.Enum.UserInputType.MouseButton1 }
local SCREEN = { w = 1280, h = 720 }
local absRect

-- ===== 2. faux Instances + chargement des modules du client ===========================================================
local now = 0
local sleepers = {}
local errors = {}
local function resume(th, ...)
	local ok, err = coroutine.resume(th, ...)
	if not ok then
		table.insert(errors, tostring(err))
		print("ERREUR THREAD : " .. tostring(err))
	end
end
local task = {}
function task.spawn(f, ...)
	local th = type(f) == "thread" and f or coroutine.create(f)
	resume(th, ...)
	return th
end
task.defer = task.spawn
function task.wait(s)
	s = s or 0.016
	table.insert(sleepers, { wake = now + s, th = coroutine.running() })
	coroutine.yield()
	return s
end
function task.delay(s, f, ...)
	local args = { ... }
	return task.spawn(function()
		task.wait(s)
		f(table.unpack(args))
	end)
end

local function signal()
	local s = { handlers = {} }
	function s:Connect(fn)
		table.insert(self.handlers, fn)
		return { Disconnect = function() end }
	end
	function s:Fire(...)
		for _, h in ipairs(table.clone(self.handlers)) do
			task.spawn(h, ...)
		end
	end
	return s
end
local Heartbeat = signal()
local function advance(seconds)
	local target = now + seconds
	while now < target - 1e-9 do
		now += 1 / 60
		local pending = sleepers
		sleepers = {}
		for _, s in ipairs(pending) do
			if s.wake <= now then
				resume(s.th)
			else
				table.insert(sleepers, s)
			end
		end
		Heartbeat:Fire(1 / 60)
	end
end

local GUI = {
	Frame = true,
	TextLabel = true,
	TextButton = true,
	ImageButton = true,
	ImageLabel = true,
	ScrollingFrame = true,
	ViewportFrame = true,
	TextBox = true,
}
local SIGNALS = {
	Activated = true,
	MouseButton1Click = true,
	MouseButton1Down = true,
	TouchTap = true,
	InputBegan = true,
	InputEnded = true,
	DescendantAdded = true,
	Completed = true,
	Changed = true,
	FocusLost = true,
}
local Inst = {}
local methods = {}
local meta = {}
function meta.__index(self, k)
	if methods[k] then
		return methods[k]
	end
	if k == "Parent" then
		return rawget(self, "_parent")
	end
	if k == "ClassName" then
		return rawget(self, "_class")
	end
	local p = rawget(self, "_props")
	if k == "AbsoluteSize" and rawget(self, "_class") == "ScreenGui" then
		return roblox.Vector2.new(SCREEN.w, SCREEN.h)
	end
	if (k == "AbsoluteSize" or k == "AbsolutePosition") and GUI[rawget(self, "_class")] and p[k] == nil then
		local r = absRect(self)
		return k == "AbsoluteSize" and roblox.Vector2.new(r.w, r.h) or roblox.Vector2.new(r.x, r.y)
	end
	if p[k] ~= nil then
		return p[k]
	end
	if SIGNALS[k] then
		local sigs = rawget(self, "_sig")
		sigs[k] = sigs[k] or signal()
		return sigs[k]
	end
	return methods.FindFirstChild(self, k)
end
function meta.__newindex(self, k, v)
	if k == "Parent" then
		local old = rawget(self, "_parent")
		if old then
			local kids = rawget(old, "_kids")
			local i = table.find(kids, self)
			if i then
				table.remove(kids, i)
			end
		end
		rawset(self, "_parent", v)
		if v then
			table.insert(rawget(v, "_kids"), self)
			-- DescendantAdded (ZStack.watch) : comme Roblox, chaque ancetre est prevenu
			local a = v
			while a ~= nil do
				local sig = rawget(a, "_sig").DescendantAdded
				if sig then
					sig:Fire(self)
				end
				a = rawget(a, "_parent")
			end
		end
		return
	end
	rawget(self, "_props")[k] = v
end
function Inst.new(class)
	local props = { Name = class, ZIndex = 1 }
	if not GUI[class] then
		props.AbsoluteSize = roblox.Vector2.new(1280, 720)
	end
	if GUI[class] then
		props.Visible = true
		props.Size = roblox.UDim2.new(0, 0, 0, 0)
		props.Position = roblox.UDim2.new(0, 0, 0, 0)
		props.BackgroundTransparency = 0
		props.AbsolutePosition = roblox.Vector2.new(0, 0)
		props.Active = (class == "TextButton" or class == "ImageButton") -- valeurs par defaut de Roblox
		props.Selectable = (class == "TextButton" or class == "ImageButton")
		props.Text = (class == "TextButton" or class == "TextLabel") and "" or nil
		props.CanvasPosition = roblox.Vector2.new(0, 0)
	end
	return setmetatable({ _class = class, _props = props, _kids = {}, _attrs = {}, _sig = {} }, meta)
end
methods.GetChildren = function(self)
	return table.clone(rawget(self, "_kids"))
end
methods.GetDescendants = function(self)
	local out = {}
	local function rec(n)
		for _, c in ipairs(rawget(n, "_kids")) do
			table.insert(out, c)
			rec(c)
		end
	end
	rec(self)
	return out
end
methods.FindFirstChild = function(self, name, recursive)
	for _, c in ipairs(rawget(self, "_kids")) do
		if rawget(c, "_props").Name == name then
			return c
		end
	end
	if recursive then
		for _, c in ipairs(rawget(self, "_kids")) do
			local f = methods.FindFirstChild(c, name, true)
			if f then
				return f
			end
		end
	end
	return nil
end
methods.WaitForChild = function(self, name)
	return methods.FindFirstChild(self, name)
end
methods.FindFirstChildOfClass = function(self, class)
	for _, c in ipairs(rawget(self, "_kids")) do
		if rawget(c, "_class") == class then
			return c
		end
	end
	return nil
end
methods.FindFirstChildWhichIsA = methods.FindFirstChildOfClass
methods.IsA = function(self, class)
	local c = rawget(self, "_class")
	return c == class
		or class == "Instance"
		or (class == "GuiObject" and GUI[c] == true)
		or (class == "GuiButton" and (c == "TextButton" or c == "ImageButton"))
		or (class == "LayerCollector" and c == "ScreenGui")
end
methods.Destroy = function(self)
	self.Parent = nil
	rawset(self, "_destroyed", true)
end
methods.ClearAllChildren = function(self)
	for _, c in ipairs(table.clone(rawget(self, "_kids"))) do
		c:Destroy()
	end
end
methods.SetAttribute = function(self, k, v)
	rawget(self, "_attrs")[k] = v
end
methods.GetAttribute = function(self, k)
	return rawget(self, "_attrs")[k]
end
methods.GetPropertyChangedSignal = function()
	return signal()
end
methods.Clone = function(self)
	local c = Inst.new(rawget(self, "_class"))
	for k, v in pairs(rawget(self, "_props")) do
		rawget(c, "_props")[k] = v
	end
	return c
end

-- services
local services = {}
local game = Inst.new("DataModel")
local function service(name, ext)
	local s = Inst.new(name)
	s.Name = name
	for k, v in pairs(ext or {}) do
		rawget(s, "_props")[k] = v
	end
	services[name] = s
	return s
end
local lastInput = roblox.Enum.UserInputType.MouseButton1
local selected = nil
service("RunService", { Heartbeat = Heartbeat, RenderStepped = signal(), BindToRenderStep = function() end })
service("TweenService", {
	Create = function()
		return { Play = function() end, Cancel = function() end, Completed = signal() }
	end,
})
service("GuiService", {
	GetGuiInset = function()
		return roblox.Vector2.new(0, 58), roblox.Vector2.new(0, 0)
	end,
	IsTenFootInterface = function()
		return DEVICE.TenFoot == true
	end,
})
local uis = service("UserInputService", {
	MouseEnabled = true,
	GetLastInputType = function()
		return DEVICE.Last
	end,
	InputBegan = signal(),
	LastInputTypeChanged = signal(),
})
service("Lighting")
service("MarketplaceService", {
	PromptProductPurchase = function() end,
	PromptGamePassPurchase = function() end,
})
service("SoundService")
local Players = service("Players")
local player = Inst.new("Player")
player.Name = "Testeur"
player.UserId = 1
local playerGui = Inst.new("PlayerGui")
playerGui.Name = "PlayerGui"
playerGui.Parent = player
rawget(Players, "_props").LocalPlayer = player
local workspace = service("Workspace")
local camera = Inst.new("Camera")
camera.ViewportSize = roblox.Vector2.new(1280, 720)
rawget(workspace, "_props").CurrentCamera = camera
local ReplicatedStorage = service("ReplicatedStorage")
rawget(game, "_props").GetService = function(_, name)
	return services[name] or error("service absent du faux : " .. tostring(name))
end

-- sources (miroir de default.project.json)
local sources, contents = {}, {}
local function mount(parent, dir)
	for _, entry in ipairs(fs.readDir(dir)) do
		local path = dir .. "/" .. entry
		if fs.isDir(path) then
			local f = Inst.new("Folder")
			f.Name = entry
			f.Parent = parent
			mount(f, path)
		elseif entry:match("%.lua$") and not entry:match("%.client%.lua$") and not entry:match("%.server%.lua$") then
			local m = Inst.new("ModuleScript")
			m.Name = entry:gsub("%.lua$", "")
			m.Parent = parent
			sources[m] = path
			contents[path] = fs.readFile(path)
		end
	end
end
local wr = Inst.new("Folder")
wr.Name = "WildRush"
wr.Parent = ReplicatedStorage
mount(wr, "src/ReplicatedStorage/WildRush")
local sps = Inst.new("Folder")
sps.Name = "StarterPlayerScripts"
mount(sps, "src/StarterPlayer/StarterPlayerScripts")

local env
local cache = {}
local function fakeRequire(m)
	if type(m) == "table" and sources[m] == nil then
		return m
	end
	local path = sources[m]
	assert(path, "require d'un module inconnu")
	if cache[m] == nil then
		local e = table.clone(env)
		e.script = m
		cache[m] = { v = luau.load(contents[path], { debugName = path, environment = e })() }
	end
	return cache[m].v
end
env = {
	math = math,
	string = string,
	table = table,
	os = setmetatable({
		clock = function()
			return now
		end,
		time = function()
			return 1700000000 + math.floor(now)
		end,
	}, { __index = os }),
	coroutine = coroutine,
	utf8 = utf8,
	pairs = pairs,
	ipairs = ipairs,
	type = type,
	typeof = function(v)
		if type(v) == "table" and getmetatable(v) == meta then
			return "Instance"
		end
		return typeof(v)
	end,
	tostring = tostring,
	tonumber = tonumber,
	pcall = pcall,
	xpcall = xpcall,
	error = error,
	assert = assert,
	select = select,
	next = next,
	setmetatable = setmetatable,
	getmetatable = getmetatable,
	rawget = rawget,
	rawset = rawset,
	rawequal = rawequal,
	unpack = table.unpack,
	print = function() end,
	warn = function() end,
	task = task,
	game = game,
	workspace = workspace,
	require = fakeRequire,
	Instance = Inst,
	Vector3 = roblox.Vector3,
	Vector2 = roblox.Vector2,
	CFrame = roblox.CFrame,
	Color3 = roblox.Color3,
	UDim = roblox.UDim,
	UDim2 = roblox.UDim2,
	Enum = roblox.Enum,
	ColorSequence = roblox.ColorSequence,
	NumberSequence = roblox.NumberSequence,
	TweenInfo = {
		new = function()
			return {}
		end,
	},
}
local function client(name)
	local ok, mod = pcall(fakeRequire, sps:FindFirstChild(name))
	check("module " .. name .. " charge sur les faux Instances", ok)
	if not ok then
		print("  " .. tostring(mod))
		return nil
	end
	return mod
end

-- ===== geometrie calculee (repere ecran) =====
local function off(u, len)
	return u.Scale * len + u.Offset
end
local function layoutOf(parent)
	for _, c in ipairs(rawget(parent, "_kids")) do
		local cls = rawget(c, "_class")
		if cls == "UIListLayout" or cls == "UIGridLayout" then
			return c
		end
	end
	return nil
end
local function contentBox(parent)
	local P = absRect(parent)
	local x, y, w, h = P.x, P.y, P.w, P.h
	if rawget(parent, "_class") == "ScrollingFrame" then
		local cs = rawget(parent, "_props").CanvasSize
		if cs then
			h = math.max(h, off(cs.Y, P.h))
		end
	end
	for _, c in ipairs(rawget(parent, "_kids")) do
		if rawget(c, "_class") == "UIPadding" then
			local p = rawget(c, "_props")
			local l = p.PaddingLeft and p.PaddingLeft.Offset or 0
			local t = p.PaddingTop and p.PaddingTop.Offset or 0
			local r = p.PaddingRight and p.PaddingRight.Offset or 0
			local b = p.PaddingBottom and p.PaddingBottom.Offset or 0
			x, y, w, h = x + l, y + t, w - l - r, h - t - b
		end
	end
	return x, y, w, h
end
local function sizeIn(inst, cw, ch)
	local p = rawget(inst, "_props")
	local s = p.Size or roblox.UDim2.new()
	local w, h = off(s.X, cw), off(s.Y, ch)
	local sc = p.SizeConstraint
	if sc == roblox.Enum.SizeConstraint.RelativeYY then
		w = s.X.Scale * ch + s.X.Offset
	elseif sc == roblox.Enum.SizeConstraint.RelativeXX then
		h = s.Y.Scale * cw + s.Y.Offset
	end
	return w, h
end
local function laidSiblings(parent)
	local list = {}
	for i, c in ipairs(rawget(parent, "_kids")) do
		if GUI[rawget(c, "_class")] and rawget(c, "_props").Visible ~= false then
			table.insert(list, { c = c, i = i, o = rawget(c, "_props").LayoutOrder or 0 })
		end
	end
	table.sort(list, function(a, b)
		if a.o ~= b.o then
			return a.o < b.o
		end
		return a.i < b.i
	end)
	return list
end
absRect = function(inst)
	local cls = rawget(inst, "_class")
	if not GUI[cls] then
		return { x = 0, y = 0, w = SCREEN.w, h = SCREEN.h }
	end
	local parent = rawget(inst, "_parent")
	if parent == nil then
		return { x = 0, y = 0, w = 0, h = 0 }
	end
	local cx, cy, cw, ch = contentBox(parent)
	local w, h = sizeIn(inst, cw, ch)
	local lay = layoutOf(parent)
	if lay then
		local lp = rawget(lay, "_props")
		local list = laidSiblings(parent)
		if rawget(lay, "_class") == "UIGridLayout" then
			local cell = lp.CellSize or roblox.UDim2.fromOffset(100, 100)
			local pad = lp.CellPadding or roblox.UDim2.fromOffset(5, 5)
			local cwid, chei = off(cell.X, cw), off(cell.Y, ch)
			local px, py = off(pad.X, cw), off(pad.Y, ch)
			local cols = math.max(1, math.floor((cw + px) / (cwid + px)))
			for k, e in ipairs(list) do
				if e.c == inst then
					local col, row = (k - 1) % cols, math.floor((k - 1) / cols)
					return { x = cx + col * (cwid + px), y = cy + row * (chei + py), w = cwid, h = chei }
				end
			end
		else
			local horizontal = lp.FillDirection == roblox.Enum.FillDirection.Horizontal
			local padding = lp.Padding and off(lp.Padding, horizontal and cw or ch) or 0
			local cursor = 0
			for _, e in ipairs(list) do
				local ew, eh = sizeIn(e.c, cw, ch)
				if e.c == inst then
					if horizontal then
						return { x = cx + cursor, y = cy, w = ew, h = eh }
					end
					local x = cx
					if lp.HorizontalAlignment == roblox.Enum.HorizontalAlignment.Center then
						x = cx + (cw - ew) / 2
					end
					return { x = x, y = cy + cursor, w = ew, h = eh }
				end
				cursor += (horizontal and ew or eh) + padding
			end
		end
	end
	local p = rawget(inst, "_props")
	local pos = p.Position or roblox.UDim2.new()
	local a = p.AnchorPoint or roblox.Vector2.new(0, 0)
	return { x = cx + off(pos.X, cw) - a.X * w, y = cy + off(pos.Y, ch) - a.Y * h, w = w, h = h }
end

-- ===== appareils =====
local SCREENS = {
	{ tag = "360x640", w = 360, h = 640, touch = true },
	{ tag = "390x844", w = 390, h = 844, touch = true },
	{ tag = "844x390", w = 844, h = 390, touch = true },
	{ tag = "768x1024", w = 768, h = 1024, touch = true },
	{ tag = "1920x1080", w = 1920, h = 1080 },
	{ tag = "console", w = 1920, h = 1080, tv = true },
}
local function setDevice(sc)
	SCREEN.w, SCREEN.h = sc.w, sc.h
	DEVICE.TenFoot = sc.tv == true
	DEVICE.Touch = sc.touch == true
	DEVICE.Keyboard = not sc.touch and not sc.tv
	DEVICE.Gamepad = sc.tv == true
	DEVICE.Last = sc.tv and roblox.Enum.UserInputType.Gamepad1
		or (sc.touch and roblox.Enum.UserInputType.Touch or roblox.Enum.UserInputType.MouseButton1)
	local up = rawget(uis, "_props")
	up.TouchEnabled, up.KeyboardEnabled, up.GamepadEnabled = DEVICE.Touch, DEVICE.Keyboard, DEVICE.Gamepad
	camera.ViewportSize = roblox.Vector2.new(sc.w, sc.h)
end
local function minTextFor(sc)
	return sc.tv and 18 or 16
end
local function newGui()
	local gui = Inst.new("ScreenGui")
	gui.Name = "WildRushUI"
	gui.IgnoreGuiInset = true
	gui.Parent = playerGui
	return gui
end

-- ===== audit d'un ecran =====
local function shown(obj, stop)
	local node = obj
	while node ~= nil and node ~= stop do
		if GUI[rawget(node, "_class")] and rawget(node, "_props").Visible == false then
			return false
		end
		node = rawget(node, "_parent")
	end
	return true
end
local function isAncestor(a, b) -- a ancetre de b
	local node = rawget(b, "_parent")
	while node do
		if node == a then
			return true
		end
		node = rawget(node, "_parent")
	end
	return false
end
local function scrollers(obj, stop)
	local out, v, h = {}, false, false
	local node = rawget(obj, "_parent")
	while node ~= nil and node ~= stop do
		if rawget(node, "_class") == "ScrollingFrame" then
			table.insert(out, node)
			if rawget(node, "_props").ScrollingDirection == roblox.Enum.ScrollingDirection.X then
				h = true
			else
				v = true
			end
		end
		node = rawget(node, "_parent")
	end
	return out, v, h
end
local function scrollerOf(obj, stop)
	local node = rawget(obj, "_parent")
	while node ~= nil and node ~= stop do
		if rawget(node, "_class") == "ScrollingFrame" then
			return node, rawget(node, "_props").ScrollingDirection == roblox.Enum.ScrollingDirection.X
		end
		node = rawget(node, "_parent")
	end
	return nil
end
local function rotated(obj, stop)
	local node = obj
	while node ~= nil and node ~= stop do
		local r = rawget(node, "_props").Rotation
		if type(r) == "number" and r ~= 0 then
			return true
		end
		node = rawget(node, "_parent")
	end
	return false
end
local function activationHandlers(button)
	local n = 0
	for k, s in pairs(rawget(button, "_sig")) do
		if k == "Activated" or k == "MouseButton1Click" or k == "MouseButton1Down" or k == "TouchTap" then
			n += #s.handlers
		end
	end
	return n
end
-- mode : nil = les deux axes, true = largeur seulement (liste verticale), "y" = hauteur seulement (bande horizontale)
local function within(r, b, tol, mode)
	tol = tol or 1
	local okX = r.x >= b.x - tol and r.x + r.w <= b.x + b.w + tol
	local okY = r.y >= b.y - tol and r.y + r.h <= b.y + b.h + tol
	if mode == "y" then
		return okY
	elseif mode then
		return okX
	end
	return okX and okY
end
local function textMin(obj)
	local p = rawget(obj, "_props")
	if p.TextScaled then
		for _, c in ipairs(rawget(obj, "_kids")) do
			if rawget(c, "_class") == "UITextSizeConstraint" then
				return rawget(c, "_props").MinTextSize or 1, true
			end
		end
		return 1, true -- texte mis a l'echelle sans borne : peut descendre sous la taille minimale
	end
	return p.TextSize or 14, false
end
local function textFits(obj, r)
	local p = rawget(obj, "_props")
	local size, scaled = textMin(obj)
	local text = tostring(p.Text or "")
	if text == "" or (p.TextTransparency or 0) >= 1 then
		return true
	end
	if p.TextTruncate == roblox.Enum.TextTruncate.AtEnd then
		return true
	end
	local longest, lines = 0, 0
	for seg in (text .. "\n"):gmatch("([^\n]*)\n") do
		-- largeur par classe de caractere, mesuree sur la police reelle (Theme.textEm, volet « ecritures ») ; police
		-- Small (GothamBold) ~12 % plus large que la Fredoka
		local role = (p.Font == roblox.Enum.Font.GothamBold) and "Small" or "Body"
		local wpx = Theme.textEm(seg, role) * size
		longest = math.max(longest, wpx)
		if p.TextWrapped or scaled then
			lines += math.max(1, math.ceil(wpx / math.max(1, r.w - 2)))
		else
			lines += 1
		end
	end
	if not (p.TextWrapped or scaled) and longest > r.w + 4 then
		return false
	end
	return lines * size * 1.05 <= r.h + 6
end
local function drawOrder(root)
	local order, idx = {}, 0
	local function walk(n)
		for _, c in ipairs(rawget(n, "_kids")) do
			idx += 1
			order[c] = idx
			walk(c)
		end
	end
	walk(root)
	return order
end

-- audit(tag, sc, panel, opts) : opts = { root = racine des boutons (defaut panel), allowOutside = { nom = true } }
local function audit(tag, sc, panel, opts)
	opts = opts or {}
	local root = opts.root or panel
	local P = absRect(panel)
	local minT = minTextFor(sc)
	local outScreen, outPanel, outParent, small, unfit, smallBtn, overlap, dead, multi, covered =
		{}, {}, {}, {}, {}, {}, {}, {}, {}, {}
	check(tag .. " : panneau dans l’ecran", within(P, { x = 0, y = 0, w = SCREEN.w, h = SCREEN.h }, 1))
	local buttons, solids = {}, {}
	local order = drawOrder(rawget(root, "_parent") or root)
	for _, d in ipairs(root:GetDescendants()) do
		local cls = rawget(d, "_class")
		if GUI[cls] and shown(d, rawget(root, "_parent")) and not rotated(d, root) then
			local r = absRect(d)
			local p = rawget(d, "_props")
			if r.w > 0.5 and r.h > 0.5 then
				local scroller, horiz = scrollerOf(d, panel)
				local box = scroller and absRect(scroller) or P
				local mode = scroller and (horiz and "y" or true) or nil
				local allS, anyV, anyH = scrollers(d, panel)
				local smode = (anyV and anyH) and "skip" or (anyV and true or (anyH and "y" or nil))
				if smode ~= "skip" and not within(r, { x = 0, y = 0, w = SCREEN.w, h = SCREEN.h }, 1, smode) then
					table.insert(outScreen, p.Name)
				end
				if not within(r, box, 2, mode) and not (opts.allowOutside or {})[p.Name] then
					table.insert(outPanel, p.Name)
				end
				local isText = (cls == "TextLabel" or cls == "TextButton" or cls == "TextBox")
				if isText and tostring(p.Text or "") ~= "" and (p.TextTransparency or 0) < 1 then
					local par = rawget(d, "_parent")
					local pr = absRect(par)
					local parentScroll = rawget(par, "_class") == "ScrollingFrame"
							and (rawget(par, "_props").ScrollingDirection == roblox.Enum.ScrollingDirection.X and "y" or true)
						or nil
					if GUI[rawget(par, "_class")] and not within(r, pr, 2, parentScroll) then
						table.insert(outParent, p.Name .. "<" .. tostring(rawget(par, "_props").Name))
					end
					local s = textMin(d)
					if s < minT then
						table.insert(small, p.Name .. "=" .. tostring(s))
					end
					if not textFits(d, r) then
						table.insert(unfit, p.Name .. "[" .. tostring(p.Text):sub(1, 24) .. "]")
					end
				end
				-- contenu d'une liste defilante : seule la partie dans la fenetre est visible (et cliquable)
				local vis = r
				for _, sc2 in ipairs(allS) do
					local sr = absRect(sc2)
					local x1, y1 = math.max(vis.x, sr.x), math.max(vis.y, sr.y)
					local x2, y2 = math.min(vis.x + vis.w, sr.x + sr.w), math.min(vis.y + vis.h, sr.y + sr.h)
					vis = { x = x1, y = y1, w = math.max(0, x2 - x1), h = math.max(0, y2 - y1) }
				end
				if vis.w < 1 or vis.h < 1 then
					-- hors de la fenetre de defilement : ni bouton ni fond a comparer
				elseif cls == "TextButton" or cls == "ImageButton" then
					local h = activationHandlers(d)
					if h > 1 then
						table.insert(multi, p.Name)
					end
					if p.Active ~= false then
						if h == 0 then
							table.insert(dead, p.Name)
						end
						if math.min(r.w, r.h) < 44 then
							table.insert(smallBtn, p.Name .. string.format("(%dx%d)", r.w, r.h))
						end
						table.insert(buttons, { d = d, r = vis })
					end
				elseif (p.BackgroundTransparency or 0) < 0.5 or cls == "ImageLabel" then
					table.insert(solids, { d = d, r = vis })
				end
			end
		end
	end
	local function inter(a, b, m)
		return a.x + m < b.x + b.w and b.x + m < a.x + a.w and a.y + m < b.y + b.h and b.y + m < a.y + a.h
	end
	local function z(d)
		return rawget(d, "_props").ZIndex or 1
	end
	for i = 1, #buttons do
		local A = buttons[i]
		for j = i + 1, #buttons do
			local B = buttons[j]
			if not isAncestor(A.d, B.d) and not isAncestor(B.d, A.d) and inter(A.r, B.r, 1) then
				table.insert(overlap, A.d.Name .. "/" .. B.d.Name)
			end
		end
		for _, S in ipairs(solids) do
			if not isAncestor(A.d, S.d) and not isAncestor(S.d, A.d) and inter(A.r, S.r, 4) then
				local above = z(S.d) > z(A.d) or (z(S.d) == z(A.d) and (order[S.d] or 0) > (order[A.d] or 0))
				if above then
					table.insert(covered, A.d.Name .. "<" .. S.d.Name)
				end
			end
		end
	end
	local function list(t)
		local seen, out = {}, {}
		for _, v in ipairs(t) do
			if not seen[v] and #out < 6 then
				seen[v] = true
				table.insert(out, v)
			end
		end
		return table.concat(out, ",")
	end
	check(tag .. " : rien hors de l’ecran (" .. list(outScreen) .. ")", #outScreen == 0)
	check(tag .. " : rien hors du panneau (" .. list(outPanel) .. ")", #outPanel == 0)
	check(tag .. " : aucun texte hors de son cadre (" .. list(outParent) .. ")", #outParent == 0)
	check(tag .. " : polices >= " .. minT .. " px (" .. list(small) .. ")", #small == 0)
	check(tag .. " : textes qui tiennent (" .. list(unfit) .. ")", #unfit == 0)
	check(tag .. " : boutons cliquables >= 44 px (" .. list(smallBtn) .. ")", #smallBtn == 0)
	check(tag .. " : aucun chevauchement de boutons (" .. list(overlap) .. ")", #overlap == 0)
	check(
		tag .. " : aucun bouton sous un fond (" .. list(covered) .. ")",
		#covered == 0 and #ButtonGuard.buriedButtons(root) == 0
	)
	check(tag .. " : un seul gestionnaire par bouton (" .. list(multi) .. ")", #multi == 0)
	check(tag .. " : aucun bouton actif sans gestionnaire (" .. list(dead) .. ")", #dead == 0)
end
local function hasEmpty(root)
	for _, d in ipairs(root:GetDescendants()) do
		if d:GetAttribute("Empty") ~= nil then
			local t = d:FindFirstChild("EmptyTitle")
			return t ~= nil and t.Text == MenuStyle.EMPTY_TITLE and shown(d, root)
		end
	end
	return false
end

-- ===== 1. MenuStyle (pur) =====
do
	check(
		"police minimale : 16 px telephone / PC",
		MenuStyle.minText({ Form = "Phone", MinText = 14 }) == 16 and MenuStyle.minText(nil) == 16
	)
	check("police minimale : 18 px console", MenuStyle.minText({ Form = "TV", MinText = 18 }) == 18)
	for _, h in ipairs({ 0 / 0, 200, 640, 1080, 4000 }) do
		local s = MenuStyle.sizes(h, { Form = "TV", MinText = 18 })
		check(
			"tailles >= 18 en console (h=" .. tostring(h) .. ")",
			s.Title >= 18 and s.Value >= 18 and s.Body >= 18 and s.Small >= 18 and s.Button >= 18
		)
		local p = MenuStyle.sizes(h, nil)
		check(
			"hierarchie : valeur >= titre >= corps >= petit (h=" .. tostring(h) .. ")",
			p.Value >= p.Title and p.Title >= p.Body and p.Body >= p.Small and p.Small >= 16
		)
	end
	local pr = MenuStyle.progress(3, 5)
	check(
		"progression 3/5 : 5 segments, 3 pleins",
		#pr.Segments == 5 and pr.Segments[3].Fill == 1 and pr.Segments[4].Fill == 0 and pr.Text == "3/5"
	)
	local big = MenuStyle.progress(250, 1000)
	check(
		"progression 250/1000 : 10 segments au plus, 2,5 pleins",
		#big.Segments == 10 and big.Segments[3].Fill == 0.5 and big.Segments[2].Fill == 1
	)
	local bad = MenuStyle.progress(0 / 0, -4)
	check("progression invalide : 0/1", bad.Text == "0/1" and #bad.Segments == 1)
	check("progression plafonnee a la cible", MenuStyle.progress(9, 4).Text == "4/4" and MenuStyle.progress(9, 4).Done)
	check(
		"etoiles : 2 sur 3",
		#MenuStyle.stars(2) == 3 and MenuStyle.stars(2)[2] == true and MenuStyle.stars(2)[3] == false
	)
	check("etoiles : aucune si nil", #MenuStyle.stars(nil) == 0)
	-- menus pictos (2026-12-17, T9 / T11) : pictogrammes du lot pictos par type (IMPL-PICTOS) : capture =
	-- especes_capturees (avant : patte), variante = obj_variantes (avant : etoile) ; meme exigence (une image par type)
	check("icone : capture = especes_capturees", MenuStyle.missionIcon("d_capture").Image == "especes_capturees")
	check("icone : pieces = piece", MenuStyle.missionIcon("d_coins").Image == "piece")
	check("icone : variante avant capture (obj_variantes)", MenuStyle.missionIcon("d_variant").Image == "obj_variantes")
	check(
		"icone : inconnu = bloc-notes",
		MenuStyle.missionIcon("zzz").Image == "missions" and MenuStyle.missionIcon(nil).Image == "missions"
	)
	check(
		"etat vide : titre commun",
		MenuStyle.empty("missions").Title == "Rien pour le moment"
			and MenuStyle.empty("nope").Title == "Rien pour le moment"
	)
	check(
		"consignes : appareil",
		MenuStyle.hint("Back", "Pad") == "B : fermer"
			and MenuStyle.hint("Back", "Touch"):find("croix", 1, true) ~= nil
			and MenuStyle.hint("Back", "???") == MenuStyle.hint("Back", "Pc")
	)
	-- rectangles d'une ligne : 200 a 900 px de large, 64 a 110 px de haut, avec / sans etoiles
	local okAll, why = true, ""
	for w = 240, 900, 7 do
		for _, h in ipairs({ 64, 84, 110 }) do
			for _, st in ipairs({ 0, 3 }) do
				local R = MenuStyle.rowRects(w, h, { stars = st, textSize = 18 })
				local parts = {}
				for _, k in ipairs({ "Icon", "Title", "Stars", "Bar", "Reward", "Button" }) do
					if R[k] then
						table.insert(parts, { k, R[k] })
						if not MenuStyle.inside(R[k], R.W, R.H) then
							okAll, why = false, string.format("%s hors ligne w=%d h=%d", k, w, h)
						end
					end
				end
				for i = 1, #parts do
					for j = i + 1, #parts do
						if MenuStyle.overlaps(parts[i][2], parts[j][2]) then
							okAll, why = false, string.format("%s/%s w=%d h=%d", parts[i][1], parts[j][1], w, h)
						end
					end
				end
				if R.Button.h < 44 or R.Button.w < 96 then
					okAll, why = false, "bouton trop petit w=" .. w
				end
			end
		end
	end
	check("ligne de liste : aucun chevauchement ni debordement, bouton >= 44 px (" .. why .. ")", okAll)
	local g = MenuStyle.grid(330, 96, 8)
	check("grille : 3 colonnes sur 330 px", g.Columns == 3 and g.Cell * 3 + 16 <= 330)
end

-- ===== 2. ZOO =====
local ZState = require("../src/ReplicatedStorage/WildRush/ZooState")
local ZHab = require("../src/ReplicatedStorage/WildRush/Habitats")
local ZLay = require("../src/ReplicatedStorage/WildRush/ZooLayout")
local ZVis = require("../src/ReplicatedStorage/WildRush/Visitors")
local ZAct = require("../src/ReplicatedStorage/WildRush/ZooActions")
local t0 = 1700000000
local zs = ZState.new(t0)
for _, id in ipairs({ "Buffalo", "Zebra", "Lion" }) do
	ZHab.unlock(zs, id)
end
ZLay.autoPlaceAll(zs)
ZVis.advance(zs, t0 + 3600, ZState.rng(9))
-- P3 (IMPL-HABITATS-P3) : 2 jetons d'amelioration de la Savane => bandeau en tete du zoo et bouton « Utiliser un jeton »
-- sur l'ecran d'habitat, audites sur tous les ecrans avec le reste
ZState.grantToken(zs, "Savanna", 2)
ZState.grantToken(zs, "Savanna", 4)
local zview = ZAct.view(zs, { now = t0 + 8 * 86400, active = 3 })
local emptyState = ZState.new(t0)
local emptyView = ZAct.view(emptyState, { now = t0 + 60, active = 3 })
local ZONES = {
	{ Id = "Savanna", Name = "Savane", Cost = 0, Unlocked = true },
	{ Id = "Jungle", Name = "Jungle", Cost = 400, CanUnlock = true },
	{ Id = "Glacier", Name = "Montagnes glacées", Cost = 1200, Label = "pièces insuffisantes" },
}
local LEVEL = { Objectives = { { Kind = "HabitatLevel", Species = "Buffalo", Target = 3, Have = 1 } } }
local ZooUI = client("ZooUI")
if ZooUI then
	for _, sc in ipairs(SCREENS) do
		setDevice(sc)
		local gui = newGui()
		local log = {}
		local remote = {
			FireServer = function(_, r)
				table.insert(log, r)
			end,
		}
		local coins = 100000
		local ui = ZooUI.new(gui, remote, function()
			return coins
		end, {
			getZones = function()
				return ZONES
			end,
			getVariants = function()
				return { "Buffalo_Base", "Buffalo_Dore" }
			end,
			getLevel = function()
				return LEVEL, "Savanna"
			end,
			onPlay = function() end,
		})
		ui:OnView(zview)
		ui:Open()
		advance(0.3)
		local tag = "zoo " .. sc.tag
		audit(tag .. " MON ZOO", sc, ui.root)
		check(
			tag .. " : recette en grand avec icone et pastille PRET",
			ui.root:FindFirstChild("CashAmount", true) ~= nil and ui.root:FindFirstChild("CoinIcon", true) ~= nil
		)
		check(
			tag .. " : cartes d’habitat avec portrait",
			ui.root:FindFirstChild("Habitat_Buffalo", true) ~= nil
				and ui.root:FindFirstChild("Habitat_Buffalo", true):FindFirstChild("Portrait") ~= nil
		)
		local band = ui.root:FindFirstChild("TokenBand", true)
		check(
			tag .. " : bandeau des jetons en tete du zoo (2 jetons)",
			band ~= nil
				and band:FindFirstChild("TokenText").Text:find("2 jetons", 1, true) == 1
				and band:FindFirstChild("TokenIcon") ~= nil
		)
		check(
			tag .. " : zone fermee = cadenas + condition",
			ui.root:FindFirstChild("Zone_Glacier", true) ~= nil
				and ui.root:FindFirstChild("Zone_Glacier", true):FindFirstChild("ZoneLock") ~= nil
		)
		ui:SetTab("habitats")
		advance(0.3)
		audit(tag .. " HABITATS", sc, ui.root)
		check(tag .. " : bandeau des jetons en tete des habitats", ui.root:FindFirstChild("TokenBand", true) ~= nil)
		local hb = ui.root:FindFirstChild("Habitat_Buffalo", true)
		check(
			tag .. " : AMELIORER avec cout et pastille POSSIBLE",
			hb:FindFirstChild("Upgrade") ~= nil and hb:FindFirstChild("UpgradeHint") ~= nil
		)
		local segs = 0
		for _, d in ipairs(hb:GetDescendants()) do
			if tostring(d.Name):match("^Seg%d$") then
				segs += 1
			end
		end
		check(tag .. " : niveau en 9 segments sur la carte", segs == 9)
		local hint = ui.root:FindFirstChild("Hint", true)
		local want = sc.tv and "A : ouvrir" or (sc.touch and "Touche une carte" or "Clique sur une carte")
		check(
			tag .. " : consigne adaptee a l’appareil (" .. want .. ")",
			hint ~= nil and hint.Text:find(want, 1, true) == 1
		)
		local os1 = ui.root:FindFirstChild("OpenScale")
		check(tag .. " : animation d’ouverture courte, echelle finale forcee", os1 ~= nil and os1.Scale == 1)
		ui.detail, ui.detailMode = "Buffalo", "habitat"
		ui:Render()
		advance(0.3)
		audit(tag .. " Habitat des X", sc, ui.root)
		local goal = ui.root:FindFirstChild("HabitatGoal", true)
		local tokenButton = ui.root:FindFirstChild("TokenButton", true)
		check(
			tag .. " : bouton « Utiliser un jeton (niveau 2) » actif",
			tokenButton ~= nil and tokenButton.Active == true and tokenButton.Text == "Utiliser un jeton (niveau 2)"
		)
		local sent = #log
		ui.lastSend = nil
		tokenButton.Activated:Fire()
		check(
			tag .. " : jeton = intention useToken + espece seule",
			#log == sent + 1
				and log[#log].action == "useToken"
				and log[#log].species == "Buffalo"
				and log[#log].level == nil
		)
		check(
			tag .. " : bandeau d’objectif « Objectif : niveau 3 » 1/3",
			goal ~= nil
				and goal:FindFirstChild("GoalText").Text == "Objectif : niveau 3"
				and goal:FindFirstChild("GoalBar"):GetAttribute("Have") == 1
				and goal:FindFirstChild("GoalBar"):GetAttribute("Target") == 3
		)
		ui.detail = "Zebra"
		ui:Render()
		check(tag .. " : aucun objectif pour une autre espece", ui.root:FindFirstChild("HabitatGoal", true) == nil)
		ui.detail, ui.detailMode = "Buffalo", "perks"
		ui:Render()
		advance(0.3)
		audit(tag .. " Avantages", sc, ui.root)
		ui:OpenPen({ Kind = "locked", Title = "???", Lines = { "Débloque cette espèce : capture-la en course." } })
		advance(0.3)
		audit(tag .. " enclos verrouille", sc, ui.root)
		check(
			tag .. " : enclos verrouille = cadenas, aucune espece",
			ui.root:FindFirstChild("PenIcon", true) ~= nil and ui.root:FindFirstChild("Portrait", true) == nil
		)
		ui:Close()
		ui:OnView(emptyView)
		ui:SetTab("habitats")
		ui:Open()
		advance(0.3)
		audit(tag .. " habitats vides", sc, ui.root)
		check(tag .. " : habitats vides illustres", hasEmpty(ui.root))
		ui:Close()
		local cold = ZooUI.new(gui, remote, function()
			return 0
		end, {})
		cold:Open()
		advance(0.1)
		audit(tag .. " chargement", sc, cold.root)
		cold:Close()
		gui.Parent = nil
	end
end

-- ===== 3. MISSIONS =====
local MissionsUI = client("MissionsUI")
if MissionsUI then
	local function mission(id, status, label, p, t, coins, stars)
		return {
			id = id,
			kind = "daily",
			status = status,
			label = label,
			progress = p,
			target = t,
			reward = { coins = coins },
			stars = stars,
		}
	end
	local PROGRESS = {
		Board = { MuleActive = false, Mult = 1, DayLeft = 7200, WeekLeft = 90000 },
		Daily = {
			mission("d_capture", "claimable", "Capturer 6 animaux", 6, 6, 150, 2),
			mission("d_run_distance", "active", "Parcourir 1 500 m en une seule course", 700, 1500, 250, 2),
			mission("d_run_swaps", "active", "Enchaîner 18 sauts en une seule course", 3, 18, 1400, 3),
			mission("d_crate", "claimed", "Ramasser 15 caisses de pièces", 15, 15, 100, 1),
		},
	}
	for _, sc in ipairs(SCREENS) do
		setDevice(sc)
		local gui = newGui()
		local claims = {}
		local mui = MissionsUI.new(gui, {
			onClaim = function(id)
				table.insert(claims, id)
			end,
			onClose = function() end,
			getCoins = function()
				return 12345
			end,
		})
		mui:Open(PROGRESS)
		advance(0.05)
		local tag = "missions " .. sc.tag
		audit(tag, sc, mui.pad)
		local row = mui.pad:FindFirstChild("Mission_d_run_swaps", true)
		check(
			tag .. " : ligne = icone du type + titre + etoiles + barre n/N + recompense",
			row ~= nil
				and row:FindFirstChild("TypeIcon", true) ~= nil
				and row:FindFirstChild("Label") ~= nil
				and row:FindFirstChild("Stars") ~= nil
				and row:FindFirstChild("Stars"):GetAttribute("Stars") == 3
				and row:FindFirstChild("Progress"):GetAttribute("Have") == 3
				and row:FindFirstChild("Progress"):GetAttribute("Target") == 18
				and row:FindFirstChild("Reward") ~= nil
		)
		local claim = mui.pad:FindFirstChild("Mission_d_capture", true):FindFirstChild("Claim")
		check(
			tag .. " : RÉCLAMER = gros bouton vert actif",
			claim ~= nil and claim.Active == true and claim.Text == "RÉCLAMER"
		)
		check(
			tag .. " : mission en cours / faite = pastille, pas de bouton mort",
			row:FindFirstChild("Claim") == nil and row:FindFirstChild("State") ~= nil
		)
		claim.Activated:Fire()
		claim.Activated:Fire()
		check(tag .. " : double clic = une reclamation", #claims == 1 and claims[1] == "d_capture")
		mui:OnProgress({ Board = PROGRESS.Board, Daily = {} })
		advance(0.05)
		audit(tag .. " vide", sc, mui.pad)
		check(tag .. " : liste vide illustree", hasEmpty(mui.pad))
		mui:Close()
		gui.Parent = nil
	end
end

-- ===== 4. ALBUM =====
local AlbumUI = client("AlbumUI")
if AlbumUI then
	local ALBUM = {
		Discovered = { "Buffalo", "Zebra" },
		Seen = { "Elephant" },
		Variants = { "Buffalo_Base", "Buffalo_Dore", "Zebra_Base" },
		OpenIslands = { "Savanna" },
		Zoo = {},
	}
	for _, sc in ipairs(SCREENS) do
		setDevice(sc)
		local gui = newGui()
		local album = AlbumUI.new(gui, { onClose = function() end })
		album:Open(ALBUM)
		advance(0.3)
		local tag = "album " .. sc.tag
		audit(tag .. " grille", sc, album.panel)
		local counter = album.panel:FindFirstChild("Counter")
		check(tag .. " : compteur n/54 en haut", counter ~= nil and counter.Text:find("/54", 1, true) ~= nil)
		local chip = album.panel:FindFirstChild("Filter_Savanna", true)
		check(
			tag .. " : filtres par ile en puces",
			chip ~= nil and chip:FindFirstChildOfClass("UICorner").CornerRadius.Offset >= 20
		)
		local zebra = album.panel:FindFirstChild("Cell_Zebra", true)
		check(
			tag .. " : vignette capturee : cadre colore et coche",
			zebra ~= nil
				and zebra:FindFirstChildOfClass("UIStroke").Thickness == 3
				and zebra:FindFirstChild("CapturedMark", true) ~= nil
		)
		local goril = album.panel:FindFirstChild("Cell_Gorilla", true)
		if goril then
			check(
				tag .. " : espece d’ile fermee : silhouette « ? », aucun nom, cadre neutre",
				goril:FindFirstChild("Unknown", true) ~= nil
					and goril:FindFirstChild("PhotoImage", true) == nil
					and goril:FindFirstChild("Name").Text == "?"
			)
		end
		album.panel:FindFirstChild("Open_Buffalo", true).Activated:Fire()
		advance(0.1)
		audit(tag .. " fiche", sc, album.panel)
		check(
			tag .. " : fiche : titre, lignes avec icones, variantes",
			album.detail:FindFirstChild("DetailTitle", true) ~= nil
				and album.detail:FindFirstChild("LineIcon1", true) ~= nil
				and album.detail:FindFirstChild("VariantStrip", true) ~= nil
		)
		album:HideDetail()
		album.panel:FindFirstChild("Filter_Jungle", true).Activated:Fire()
		advance(0.1)
		album.panel:FindFirstChild("Open_Gorilla", true).Activated:Fire()
		advance(0.1)
		audit(tag .. " fiche verrouillee", sc, album.panel)
		check(
			tag .. " : fiche verrouillee : « ? », aucune variante",
			album.detail:FindFirstChild("DetailTitle", true).Text == "?"
				and album.detail:FindFirstChild("VariantStrip", true) == nil
		)
		album:HideDetail()
		album:Close()
		album:Open({ Discovered = {}, Seen = {}, Variants = {}, OpenIslands = { "Savanna" }, Zoo = {} })
		advance(0.3)
		audit(tag .. " vide", sc, album.panel)
		check(tag .. " : album vide illustre", album.empty.Visible == true and hasEmpty(album.panel))
		album:Close()
		gui.Parent = nil
	end
end

-- ===== 5. BOUTIQUE =====
local ShopUI = client("ShopUI")
if ShopUI then
	local LaunchM = fakeRequire(wr:FindFirstChild("Launch"))
	local soonBefore = LaunchM.Flags.SOON_ITEMS
	LaunchM.Flags.SOON_ITEMS = true -- articles « Bientôt » visibles : cartes dans tous les etats
	for _, sc in ipairs(SCREENS) do
		setDevice(sc)
		local gui = newGui()
		local shop = ShopUI.new(gui, {
			getProgress = function()
				return { OwnedPasses = {}, Skins = {}, Board = {} }
			end,
			onEquip = function() end,
		})
		shop:Open()
		advance(0.1)
		local tag = "boutique " .. sc.tag
		audit(tag, sc, shop.panel)
		local cards = 0
		for _, d in ipairs(shop.grid:GetChildren()) do
			if tostring(d.Name):sub(1, 5) == "Card_" then
				cards += 1
				check(
					tag .. " : carte " .. d.Name .. " : nom, prix, bouton",
					d:FindFirstChild("Name") ~= nil
						and d:FindFirstChild("PriceBadge") ~= nil
						and d:FindFirstChild("Action") ~= nil
				)
			end
		end
		check(tag .. " : au moins une carte", cards >= 1)
		for _, tabB in ipairs(shop.tabBar:GetChildren()) do
			if tabB:IsA("TextButton") and tabB.Visible then
				tabB.Activated:Fire()
				advance(0.05)
				audit(tag .. " onglet " .. tostring(tabB.Name), sc, shop.panel)
				break
			end
		end
		shop:Close()
		gui.Parent = nil
	end
	LaunchM.Flags.SOON_ITEMS = soonBefore
end

-- ===== 6. CALENDRIER =====
local CalendarUI = client("CalendarUI")
if CalendarUI then
	for _, sc in ipairs(SCREENS) do
		setDevice(sc)
		local gui = newGui()
		local cal = CalendarUI.new(gui, { send = function() end, onClose = function() end })
		cal:Open()
		local tag = "calendrier " .. sc.tag
		audit(tag .. " chargement", sc, cal.root)
		check(tag .. " : attente illustree", hasEmpty(cal.root))
		local days = {}
		for d = 1, 30 do
			days[d] = {
				Day = d,
				Status = d <= 2 and "claimed" or (d == 3 and "ready" or "locked"),
				Coins = 40 + d,
				Today = d == 3,
				Decor = d == 6 and "lamp" or nil,
			}
		end
		cal:OnView({
			Return = {
				Days = days,
				Today = 3,
				Streak = 2,
				NextDayIn = 3600,
				ServerTime = 1700000000,
				NextBonus = { At = 7, Coins = 100 },
			},
		})
		advance(0.05)
		audit(tag, sc, cal.root)
		check(tag .. " : plus d’attente une fois la vue recue", not hasEmpty(cal.root))
		check(
			tag .. " : serie avec icone",
			cal.root:FindFirstChild("StreakIcon", true) ~= nil
				and cal.streakLabel.Text:find("Série : 2 jours", 1, true) == 1
		)
		cal:Close()
		gui.Parent = nil
	end
end

-- ===== 7. CAISSES / RECOMPENSES =====
local CrateUI = client("CrateUI")
local HudLayoutM = require("../src/ReplicatedStorage/WildRush/HudLayout")
if CrateUI then
	local CRATES = {
		Crates = {
			{
				Key = "Rare@Jungle",
				Tier = "Rare",
				Name = "Rare",
				Island = "Jungle",
				IslandName = "Jungle",
				Count = 2,
				Coins = 300,
			},
			{
				Key = "Base@Savanna",
				Tier = "Base",
				Name = "Simple",
				Island = "Savanna",
				IslandName = "Savane",
				Count = 1,
				Coins = 120,
			},
		},
		LevelHistory = {
			{ Island = "Jungle", IslandName = "Jungle", Level = 3, Coins = 800, Crate = "Rare" },
			{ Island = "Savanna", IslandName = "Savane", Level = 5, Coins = 500 },
		},
	}
	for _, sc in ipairs(SCREENS) do
		setDevice(sc)
		local gui = newGui()
		local screen = Inst.new("Frame")
		screen.Name = "MapScreen"
		local P = HudLayoutM.panel(sc.w, sc.h, { top = 58 }, { frac = 0.96, maxW = 1100, maxH = 900 })
		screen.Position = roblox.UDim2.fromOffset(P.x, P.y)
		screen.Size = roblox.UDim2.fromOffset(P.w, P.h)
		screen.Parent = gui
		local opened = {}
		local cu = CrateUI.new(screen, {
			open = function(k)
				table.insert(opened, k)
			end,
		})
		cu:Update(CRATES)
		cu:Show()
		advance(0.3)
		local tag = "caisses " .. sc.tag
		audit(tag, sc, cu.panel, { root = cu.panel })
		local row = cu.panel:FindFirstChild("Crate_Rare@Jungle", true)
		check(
			tag .. " : caisse en carte avec icone et OUVRIR",
			row ~= nil and row:FindFirstChild("CrateIcon") ~= nil and row:FindFirstChild("Open_Rare@Jungle") ~= nil
		)
		row:FindFirstChild("Open_Rare@Jungle").Activated:Fire()
		check(tag .. " : OUVRIR envoie la cle", opened[1] == "Rare@Jungle")
		cu:OnResult({ Ok = true, Key = "Rare@Jungle", Tier = "Rare", Island = "Jungle", Coins = 300 })
		advance(2.5)
		check(tag .. " : gain affiche apres l’animation", cu.gain.Text == "+300 pièces")
		audit(tag .. " apres ouverture", sc, cu.panel)
		cu:Update({ Crates = {}, LevelHistory = {} })
		advance(0.05)
		audit(tag .. " vide", sc, cu.panel)
		check(tag .. " : aucune caisse = etat vide illustre", hasEmpty(cu.panel))
		cu:Close()
		gui.Parent = nil
	end
end

-- ===== 8. FIN DE COURSE, « CONTINUER ? », SKINS (HubPanel) =====
local EndScreenUI = client("EndScreenUI")
local ReviveUI = client("ReviveUI")
local HubPanel = client("HubPanel")
for _, sc in ipairs(SCREENS) do
	setDevice(sc)
	if EndScreenUI then
		local gui = newGui()
		local es = EndScreenUI.new(gui, {
			getProgress = function()
				return nil
			end,
			zooEnabled = function()
				return true
			end,
			onRetry = function() end,
			onHub = function() end,
			onMount = function() end,
			onZoo = function() end,
		})
		es:Layout()
		es:Reset({ Coins = 1330 }, 700)
		es:Show({
			Reason = "obstacle",
			Distance = 812,
			Breakdown = { Crates = 6, CrateCoins = 120, MissionCoins = 40, PerkCoins = 10, Total = 170 },
			Captures = 2,
			Coins = 1500,
		})
		advance(2)
		local tag = "fin " .. sc.tag
		audit(tag, sc, es.frame)
		check(
			tag .. " : carte vedette (distance + pieces avec icone)",
			es.frame:FindFirstChild("HeroCard") ~= nil and es.frame:FindFirstChild("CoinIcon") ~= nil
		)
		local iconRows = 0
		for _, r in ipairs(es.stats:GetChildren()) do
			if r:FindFirstChild("Icon") then
				iconRows += 1
			end
		end
		check(tag .. " : lignes du resume avec icones", iconRows >= 3)
		es:Hide()
		gui.Parent = nil
	end
	if ReviveUI then
		local gui = newGui()
		local rv = ReviveUI.new(gui, { onBuy = function() end, onCoins = function() end, onSkip = function() end })
		rv:Show({ Seconds = 10, CoinCost = 100, Coins = 500, CanCoins = true, ProductId = 1 })
		advance(0.4)
		local panel = rv.panel or rv.box or rv.frame
		if panel then
			audit("continuer " .. sc.tag, sc, panel)
		else
			check("continuer " .. sc.tag .. " : panneau trouve", false)
		end
		rv:Hide()
		gui.Parent = nil
	end
	if HubPanel then
		local gui = newGui()
		local hp = HubPanel.new(gui, { onClose = function() end, equipSkin = function() end })
		hp:Open("skins", { Skins = { "LionAncestral_Or" }, EquippedSkins = {} })
		advance(0.1)
		audit("skins " .. sc.tag, sc, hp.panel)
		check("skins " .. sc.tag .. " : etat vide illustre (aucun skin pour l’animal)", hasEmpty(hp.panel))
		hp:Close()
		gui.Parent = nil
	end
end

print(string.format("menusinterieur : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
