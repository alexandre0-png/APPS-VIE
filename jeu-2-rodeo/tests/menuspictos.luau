--!nocheck
-- Tests Lune : MENUS A PICTOGRAMMES (retours T9, T10, T11 de la troisieme serie, 2026-12-17).
-- Doc : obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-MENUS-PICTOS.md. Meme banc que menusinterieur.luau (copie de son
-- infrastructure : faux Instances a geometrie CALCULEE, audit d'un ecran : debordements, polices, boutons >= 44 px, aucun
-- bouton sous un fond, un seul gestionnaire par bouton) ; ecrans 360x640, 390x844, 844x390, 768x1024, 1920x1080,
-- console. En plus, ici :
--   * chaque pictogramme pose (attribut « Picto ») existe dans UIImages, ou son repli dessine est present ;
--   * aucune pastille de couleur muette (rond plein sans image ni texte) sur la carte des iles ;
--   * legende de la carte complete (4 entrees), repliable, accessible a la manette ;
--   * pictos >= 28 px (sauf signes d'appoint marques PictoBadge, poses dans le coin d'un picto) ;
--   * bandeau « Prochaine etape » : objectifs a pictos, 5 marches, message d'etat explicite.
-- NON VERIFIE dans Studio : rendu reel des images, netteté a 32 px, ordre de dessin reel.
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
		print("ECHEC : " .. name)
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
		print("ERREUR THREAD : " .. tostring(err))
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
	return services[name] or error("service absent du faux : " .. tostring(name))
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

-- ===== 1. OUTILS DES PICTOS =====
local UIImages = require("../src/ReplicatedStorage/WildRush/UIImages")
local MapAtlas = require("../src/ReplicatedStorage/WildRush/MapAtlas")
local Islands = require("../src/ReplicatedStorage/WildRush/Islands")

-- Chaque element marque « Picto » : la cle existe dans UIImages et l'image est posee, sinon son repli dessine (lettre)
-- est la ; taille >= 28 px (sauf signe d'appoint PictoBadge). Renvoie le nombre de pictos et l'ensemble des cles.
local function pictoAudit(tag, root)
	local missing, small, keys, n = {}, {}, {}, 0
	for _, d in ipairs(root:GetDescendants()) do
		local key = d:GetAttribute("Picto")
		if type(key) == "string" and key ~= "" and shown(d, root) then
			n += 1
			keys[key] = true
			local id = UIImages.Icons[key]
			local hasImg = (d.ClassName == "ImageLabel" and d.Image == id)
			for _, c in ipairs(d:GetDescendants()) do
				if c.ClassName == "ImageLabel" and c.Image == id then
					hasImg = true
				end
			end
			local fallback = d:GetAttribute("PictoFallback") == true and d:FindFirstChild("Glyph") ~= nil
			if not ((id ~= nil and hasImg) or fallback) then
				table.insert(missing, key)
			end
			if not d:GetAttribute("PictoBadge") and not rotated(d, root) then
				local r = absRect(d)
				if math.min(r.w, r.h) < 27.5 then
					table.insert(small, string.format("%s=%dx%d", key, r.w, r.h))
				end
			end
		end
	end
	check(
		tag
			.. " : pictos existants (UIImages) ou repli dessine ("
			.. table.concat(missing, ",", 1, math.min(#missing, 6))
			.. ")",
		#missing == 0
	)
	check(tag .. " : pictos >= 28 px (" .. table.concat(small, ",", 1, math.min(#small, 6)) .. ")", #small == 0)
	return n, keys
end

-- Pastille de couleur MUETTE : rond plein (UICorner >= la moitie du cote), a peu pres carre, <= 48 px, sans image ni
-- texte dedans. C'est ce que le retour T10 reprochait (« les points de couleur »).
local function mutePastilles(root)
	local out = {}
	for _, d in ipairs(root:GetDescendants()) do
		if d.ClassName == "Frame" and shown(d, root) and (d.BackgroundTransparency or 0) < 0.5 then
			local corner = d:FindFirstChildOfClass("UICorner")
			local r = absRect(d)
			local side = math.min(r.w, r.h)
			if
				corner
				and side >= 6
				and math.max(r.w, r.h) <= 48
				and math.abs(r.w - r.h) <= 0.25 * math.max(r.w, r.h)
				and corner.CornerRadius.Offset >= side / 2 - 1
			then
				local speaks = false
				for _, c in ipairs(d:GetDescendants()) do
					if
						c.ClassName == "ImageLabel"
						or ((c.ClassName == "TextLabel" or c.ClassName == "TextButton") and c.Text ~= "")
					then
						speaks = true
					end
				end
				if not speaks then
					table.insert(out, d.Name)
				end
			end
		end
	end
	return out
end

-- ===== 2. CARTE DES ILES (T10) =====
local NAMES = Islands.Names
local MAP = {
	{ Id = 1, Name = "Découverte", State = "done", Objectives = {}, Reward = { Level = 1, Coins = 150 } },
	{ Id = 2, Name = "Exploration", State = "done", Objectives = {}, Reward = { Level = 2, Coins = 250 } },
	{
		Id = 3,
		Name = "Aventurier",
		State = "current",
		Objectives = {
			{ Kind = "Explorations", Have = 2, Target = 5, Done = false },
			{ Kind = "SpeciesCaptured", Have = 4, Target = 4, Done = true },
			{ Kind = "HabitatUpgrades", Have = 1, Target = 3, Done = false },
			{ Kind = "CoinsEarned", Have = 1500, Target = 3000, Done = false },
			{ Kind = "BossDefeated", Have = 0, Target = 1, Done = false },
		},
		Reward = { Level = 3, Coins = 400, Crate = "Rare" },
	},
	{ Id = 4, Name = "Expert", State = "locked", Objectives = {}, Reward = { Level = 4, Coins = 600 } },
	{ Id = 5, Name = "Boss", State = "locked", Objectives = {}, Reward = { Level = 5, Coins = 1500 } },
}
local history = {}
for l = 1, 5 do
	table.insert(history, { Island = "Savanna", Level = l })
end
local PROGRESS = {
	UnlockedIslands = { "Savanna", "Jungle" },
	Island = "Jungle",
	Map = MAP,
	LevelHistory = history,
	Discovered = { "Lion", "Gorilla" },
	Seen = { "Lion", "Zebra", "Gorilla" },
	Variants = {},
	Crates = { { Key = "Rare@Jungle", Island = "Jungle", Count = 2 } },
	IslandStats = { Explorations = 7, Seen = 4, Captured = 3, SpeciesTotal = 11 },
}

-- 2a. regles pures du bandeau « Prochaine etape »
do
	local MapModel = require("../src/StarterPlayer/StarterPlayerScripts/MapModel")
	local rows = MapModel.islandRows(PROGRESS, { order = Islands.Order, names = NAMES, levels = 5 })
	local isl = MapAtlas.islands(rows, PROGRESS, {})
	local g = MapAtlas.goal(isl, MAP, {
		format = function(o)
			return tostring(o.Kind) .. " " .. tostring(o.Have) .. "/" .. tostring(o.Target)
		end,
	})
	check(
		"bandeau : « Prochaine étape : Montagnes » depuis la Jungle",
		g.Title == "Prochaine étape : Montagnes" and g.NextId == "Glacier"
	)
	check(
		"bandeau : 5 marches, 2 faites, la 3e en cours",
		#g.Steps == 5 and g.Steps[2].State == "done" and g.Steps[3].State == "current" and g.Steps[4].State == "locked"
	)
	check(
		"bandeau : ile suivante verrouillee (cadenas) avec son picto de biome",
		g.NextLocked and g.NextIcon == "biome_montagne"
	)
	check(
		"bandeau : 4 objectifs au plus, ceux a faire d'abord, le reste compte",
		#g.Objectives == 4 and g.More == 1 and not g.Objectives[1].Done and g.Objectives[4].Kind ~= "SpeciesCaptured"
	)
	check(
		"bandeau : nombres compacts (1,5 k/3 k)",
		(function()
			for _, o in ipairs(g.Objectives) do
				if o.Kind == "CoinsEarned" then
					return o.Count == "1,5\u{00A0}k/3\u{00A0}k"
				end
			end
			return false
		end)()
	)
	check(
		"bandeau : message explicite (niveau 3/5, ouvrir les Montagnes)",
		g.Message == "Niveau 3/5 : valide les 5 niveaux pour ouvrir les Montagnes."
			and g.MessageIcon == "objectif_en_cours"
	)
	local kinds = {}
	for _, o in ipairs(g.Objectives) do
		kinds[o.Kind] = o.Image
	end
	check(
		"bandeau : pictos par type (explorations, niveau_habitat, piece, boss_crane)",
		kinds.Explorations == "explorations"
			and kinds.HabitatUpgrades == "niveau_habitat"
			and kinds.CoinsEarned == "piece"
			and kinds.BossDefeated == "boss_crane"
	)
	check("objectif boss vaincu : couronne", MapAtlas.objectiveIcon("BossDefeated", true).Image == "couronne")
	-- dernier niveau : « Termine ces objectifs pour ouvrir ... » ; ile terminee ; derniere ile
	local last = table.clone(isl)
	last[2] = table.clone(isl[2])
	last[2].Done = 4
	local g5 = MapAtlas.goal(last, MAP, {})
	check(
		"bandeau : niveau 5 : « Termine ces objectifs pour ouvrir les Montagnes. »",
		g5.Message == "Termine ces objectifs pour ouvrir les Montagnes."
	)
	last[2].Done, last[2].State = 5, "done"
	local gd = MapAtlas.goal(last, MAP, {})
	check(
		"bandeau : ile terminee : « Île terminée ! » + etat_termine, aucun objectif",
		gd.State == "done"
			and gd.Message:find("Île terminée !", 1, true) == 1
			and gd.MessageIcon == "etat_termine"
			and #gd.Objectives == 0
	)
	check(
		"fiche d'une ile verrouillee : « Verrouillée : finis d’abord la Jungle »",
		isl[3].LockedMessage == "Verrouillée : finis d’abord la Jungle"
	)
	check(
		"statuts : terminee / en cours / verrouillee",
		isl[1].Status == "done" and isl[2].Status == "current" and isl[3].Status == "locked"
	)
	-- tous les pictos references par la carte existent
	local ok = true
	for _, k in pairs(MapAtlas.BIOME_ICON) do
		ok = ok and UIImages.Icons[k] ~= nil
	end
	for _, st in pairs(MapAtlas.STATUS) do
		ok = ok and UIImages.Icons[st.Image] ~= nil
	end
	for _, e in pairs(MapAtlas.OBJECTIVE_ICONS) do
		ok = ok and UIImages.Icons[e[1]] ~= nil
	end
	for _, k in pairs(MapAtlas.COUNTER_ICONS) do
		ok = ok and UIImages.Icons[k] ~= nil
	end
	for i = 1, 5 do
		ok = ok and UIImages.Icons["niveau_" .. i] ~= nil
	end
	check("carte : tous les pictos references existent dans UIImages", ok)
	local leg = MapAtlas.legend()
	check(
		"legende complete : 4 entrees (Tu es ici, Terminée, Verrouillée, Caisses à ouvrir) avec leur picto",
		#leg == 4
			and leg[1].Image == "ile_actuelle"
			and leg[2].Image == "ile_terminee"
			and leg[3].Image == "cadenas"
			and leg[4].Image == "recompense_prete"
			and leg[1].Text == "Tu es ici"
	)
	-- mise en page pure du bandeau : rien ne deborde, pictos >= 28 px, sur toutes les largeurs utiles
	local okL = true
	for w = 236, 1400, 12 do
		for _, col in ipairs({ true, false }) do
			for _, legend in ipairs({ false, true }) do
				local G = MapAtlas.goalLayout(
					w,
					16,
					4,
					{ column = col, legend = legend, title = g.Title, message = g.Message }
				)
				local box = { x = 0, y = 0, w = w, h = G.H }
				local function inb(r)
					return r.x >= 0 and r.y >= 0 and r.x + r.w <= box.w + 0.5 and r.y + r.h <= box.h + 0.5
				end
				okL = okL
					and inb(G.HeadIcon)
					and inb(G.Title)
					and inb(G.Arrow)
					and inb(G.Next)
					and inb(G.Message)
					and G.StepSize >= 28
					and G.Arrow.w >= 28
				for i, r in ipairs(G.Steps) do
					okL = okL
						and inb(r)
						and not MapAtlas.overlaps(r, G.Arrow)
						and (i == 1 or not MapAtlas.overlaps(r, G.Steps[i - 1]))
				end
				okL = okL and not MapAtlas.overlaps(G.Arrow, G.Next) and not MapAtlas.overlaps(G.HeadIcon, G.Title)
				if G.NextName then
					okL = okL and inb(G.NextName) and not MapAtlas.overlaps(G.NextName, G.Next)
				end
				if G.Legend then
					okL = okL and inb(G.Legend) and #G.LegendEntries == 4 and not MapAtlas.overlaps(G.Legend, G.Message)
				end
				if col then
					for _, r in ipairs(G.Objectives) do
						okL = okL and r.x >= 0 and r.x + r.w <= G.ObjectiveRow.w and r.h >= 44
					end
				end
			end
		end
	end
	check("bandeau : mise en page sans debordement ni chevauchement (236 a 1400 px, colonne ou non, legende)", okL)
end

-- 2b. rendu de MapUI (faux Instances) sur les 6 ecrans : carte, legende ouverte, fiche
local MapUI = client("MapUI")
if MapUI then
	local QuestModel = require("../src/StarterPlayer/StarterPlayerScripts/QuestModel")
	for _, sc in ipairs(SCREENS) do
		setDevice(sc)
		local gui = newGui()
		local played = 0
		local ui = MapUI.new(gui, {
			onClose = function() end,
			onPlay = function()
				played += 1
			end,
			formatObjective = QuestModel.formatObjective,
		})
		ui:Render(true, PROGRESS)
		advance(0.3)
		local tag = "carte " .. sc.tag
		local screen = ui.screen
		audit(tag, sc, screen)
		local n, keys = pictoAudit(tag, screen)
		local mute = mutePastilles(screen)
		check(
			tag
				.. " : aucune pastille de couleur sans pictogramme ("
				.. table.concat(mute, ",", 1, math.min(#mute, 6))
				.. ")",
			#mute == 0
		)
		check(
			tag .. " : compteurs = pictos explorations / especes_rencontrees / especes_capturees",
			keys.explorations ~= nil
				and screen:FindFirstChild("Counter_Seen"):FindFirstChild("Icon"):FindFirstChild("Image").Image == UIImages.Icons.especes_rencontrees
				and screen:FindFirstChild("Counter_Captured"):FindFirstChild("Icon"):FindFirstChild("Image").Image
					== UIImages.Icons.especes_capturees
		)
		check(
			tag .. " : iles = biome_* + statut en picto (ile_actuelle, ile_terminee, cadenas) + niveau_n",
			keys.biome_savane
				and keys.biome_jungle
				and keys.biome_montagne
				and keys.biome_banquise
				and keys.biome_ruines
				and keys.ile_actuelle
				and keys.ile_terminee
				and keys.niveau_5
				and keys.niveau_2
				and screen:FindFirstChild("Island_Glacier", true):FindFirstChild("LockImage", true) ~= nil
		)
		check(tag .. " : caisses pretes en picto recompense_prete", keys.recompense_prete == true)
		check(
			tag .. " : boss non vaincu = boss_crane, vaincu = couronne",
			keys.boss_crane == true and keys.couronne == true
		)
		local arrows = 0
		for _, d in ipairs(screen:FindFirstChild("PathMarks", true):GetChildren()) do
			arrows += (d:GetAttribute("Picto") == "fleche_droite") and 1 or 0
		end
		local orders = {}
		for i, id in ipairs(Islands.Order) do
			local o = screen:FindFirstChild("Island_" .. id, true):FindFirstChild("Order")
			orders[i] = o and o.Text
		end
		check(
			tag .. " : chemin a fleches (sens 1 -> 5) et iles numerotees 1 a 5",
			arrows >= 3 and orders[1] == "1" and orders[3] == "3" and orders[5] == "5"
		)
		-- bandeau « Prochaine etape »
		local goal = screen:FindFirstChild("NextGoal")
		local stairs, current = 0, nil
		for i = 1, 5 do
			local st = goal:FindFirstChild("Stair_" .. i)
			stairs += st and 1 or 0
			if st and st:GetAttribute("StepState") == "current" then
				current = i
			end
		end
		check(
			tag
				.. " : bandeau : titre, 5 marches (la 3e en surbrillance), ile suivante, message, 4 objectifs a pictos",
			goal:FindFirstChild("GoalTitle").Text == "Prochaine étape : Montagnes"
				and stairs == 5
				and current == 3
				and goal:FindFirstChild("NextIsland"):GetAttribute("Picto") == "biome_montagne"
				and goal:FindFirstChild("GoalMessage").Text:find("ouvrir les Montagnes", 1, true) ~= nil
				and #ui.goalButtons == 4
				and ui.goalButtons[1]:FindFirstChild("Icon"):GetAttribute("Picto") ~= nil
		)
		-- infobulle au toucher (compteur, objectif)
		screen:FindFirstChild("Counter_Seen").Activated:Fire()
		advance(0.05)
		local tip = screen:FindFirstChild("Tooltip")
		check(
			tag .. " : infobulle du compteur au toucher",
			tip.Visible and tip.Text:find("rencontrées", 1, true) ~= nil
		)
		audit(tag .. " infobulle", sc, screen, { root = tip })
		advance(3.2)
		check(tag .. " : infobulle cachee apres 3 s", tip.Visible == false)
		ui.goalButtons[1].Activated:Fire()
		advance(0.05)
		check(
			tag .. " : infobulle d'un objectif (texte complet)",
			tip.Visible and tip.Text:find("Courses terminées", 1, true) ~= nil
		)
		ui:HideTip()
		-- manette : chaque bouton du bandeau a ses voisins ; la premiere ile remonte au bandeau
		check(
			tag .. " : manette : bandeau relie (compteurs <-> legende, objectifs, retour vers l'ile)",
			ui.legendButton.NextSelectionLeft ~= nil
				and ui.legendButton.NextSelectionDown == ui.goalButtons[1]
				and ui.goalButtons[1].NextSelectionDown == ui.buttons[ui.activeIndex]
				and ui.buttons[1].NextSelectionUp == ui.goalButtons[1]
		)
		-- legende ouverte
		screen:FindFirstChild("LegendButton").Activated:Fire()
		advance(0.05)
		local legend = goal:FindFirstChild("Legend")
		local entries = 0
		for _, key in ipairs(MapAtlas.LEGEND) do
			local e = legend and legend:FindFirstChild("Legend_" .. key)
			entries += (e and e:FindFirstChild("Icon") and e:FindFirstChild("Text") and e:FindFirstChild("Text").Text ~= "") and 1 or 0
		end
		check(
			tag .. " : legende ouverte : 4 entrees picto + mot, visibles sans defiler",
			ui:LegendOpen()
				and entries == 4
				and (function()
					-- la colonne qui defile amene la legende a l'ecran (CanvasPosition) : partie visible = fenetre du bandeau
					local lr, gr = absRect(legend), absRect(goal)
					local y = lr.y - goal.CanvasPosition.Y
					return y >= gr.y - 1 and y + lr.h <= gr.y + gr.h + 1
				end)()
		)
		audit(tag .. " legende", sc, screen)
		pictoAudit(tag .. " legende", screen)
		screen:FindFirstChild("LegendButton").Activated:Fire()
		advance(0.05)
		check(tag .. " : legende repliee", not ui:LegendOpen() and goal:FindFirstChild("Legend") == nil)
		-- fiches : ile en cours, ile verrouillee
		screen:FindFirstChild("Island_Jungle", true).Activated:Fire()
		advance(0.3)
		audit(tag .. " fiche", sc, ui.sheet)
		pictoAudit(tag .. " fiche", ui.sheet)
		check(
			tag .. " : fiche : objectifs a picto (type + etat), message d'etat a picto",
			ui.sheet:FindFirstChild("Objective1", true):FindFirstChild("KindIcon") ~= nil
				and ui.sheet:FindFirstChild("Objective1", true):FindFirstChild("Mark"):GetAttribute("Picto") ~= nil
				and ui.sheet:FindFirstChild("StateIcon", true) ~= nil
		)
		ui:CloseSheet()
		screen:FindFirstChild("Island_Glacier", true).Activated:Fire()
		advance(0.3)
		local sm = ui.sheet:FindFirstChild("StateMessage", true)
		check(
			tag .. " : fiche verrouillee : « Verrouillée : finis d’abord la Jungle » + etat_bloque",
			sm ~= nil
				and sm.Text == "Verrouillée : finis d’abord la Jungle"
				and ui.sheet:FindFirstChild("StateIcon", true):GetAttribute("Picto") == "etat_bloque"
		)
		audit(tag .. " fiche verrouillee", sc, ui.sheet)
		ui:Hide()
		gui.Parent = nil
	end
	-- repli : sans aucune image (UIImages vide), aucun bouton ni texte ne casse et chaque picto a sa lettre
	do
		local saved = UIImages.Icons
		local savedSp = UIImages.Species
		local clientImages = fakeRequire(wr:FindFirstChild("UIImages"))
		local before, beforeSp = clientImages.Icons, clientImages.Species
		clientImages.Icons, clientImages.Species = {}, {}
		setDevice(SCREENS[1])
		local gui = newGui()
		local ui = MapUI.new(gui, {
			onClose = function() end,
			onPlay = function() end,
			formatObjective = function()
				return ""
			end,
		})
		ui:Render(true, PROGRESS)
		advance(0.3)
		local fallback, glyphs = 0, 0
		for _, d in ipairs(ui.screen:GetDescendants()) do
			if d:GetAttribute("PictoFallback") then
				fallback += 1
				glyphs += d:FindFirstChild("Glyph") and 1 or 0
			end
		end
		check("carte sans images : chaque picto a son repli dessine (lettre)", fallback > 10 and glyphs == fallback)
		audit("carte sans images 360x640", SCREENS[1], ui.screen)
		ui:Hide()
		gui.Parent = nil
		clientImages.Icons, clientImages.Species = before, beforeSp
		UIImages.Icons, UIImages.Species = saved, savedSp
	end
end

-- ===== 3. ZOO / HABITATS (T9) =====
do
	local MenuStyleP = require("../src/ReplicatedStorage/WildRush/MenuStyle")
	local HabitatPerks = require("../src/ReplicatedStorage/WildRush/HabitatPerks")
	local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
	-- chaque avantage de chaque espece a un picto existant ; les 6 pictos d'avantages sont tous utilises
	local okAll, used, fallbackStar = true, {}, 0
	for _, sp in ipairs(ZooData.Species) do
		for _, e in ipairs(HabitatPerks.levels(sp.Id) or {}) do
			local key = MenuStyleP.perkIcon(e)
			okAll = okAll and UIImages.Icons[key] ~= nil
			used[key] = true
			fallbackStar += key == "etoile" and 1 or 0
		end
	end
	check("avantages : chaque niveau de chaque espece a un picto existant (UIImages)", okAll)
	check(
		"avantages : perk_eclair, perk_aimant, perk_lasso_grand, perk_saut, perk_bouclier, perk_sac_pieces utilises",
		used.perk_eclair
			and used.perk_aimant
			and used.perk_lasso_grand
			and used.perk_saut
			and used.perk_bouclier
			and used.perk_sac_pieces
	)
	check("avantages : aucun repli generique (etoile)", fallbackStar == 0)
	for _, r in ipairs({ "Common", "Uncommon", "Rare", "Epic", "Legendary" }) do
		local info = MenuStyleP.rarity(r)
		check(
			"rarete " .. r .. " : gemme et cadre existants",
			UIImages.Icons[info.Gem] ~= nil and UIImages.Icons[info.Frame] ~= nil
		)
	end
	for kind, st in pairs(MenuStyleP.STATUS) do
		if st.Image then
			check("pastille " .. kind .. " : picto " .. st.Image .. " existant", UIImages.Icons[st.Image] ~= nil)
		end
	end
	check(
		"pastilles PRET / VERROUILLE / FAIT : trois pictos differents (silhouettes)",
		MenuStyleP.STATUS.ready.Image == "etat_pret"
			and MenuStyleP.STATUS.locked.Image == "etat_bloque"
			and MenuStyleP.STATUS.done.Image == "etat_termine"
	)
	for _, id in ipairs({
		"d_capture",
		"d_run_distance",
		"d_run_swaps",
		"w_explore",
		"d_upgrade",
		"w_variant",
		"d_crate",
		"d_boss",
		"d_coins",
	}) do
		check("mission " .. id .. " : picto existant", UIImages.Icons[MenuStyleP.missionIcon(id).Image] ~= nil)
	end
end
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
ZState.grantToken(zs, "Savanna", 2)
local zview = ZAct.view(zs, { now = t0 + 8 * 86400, active = 3 })
local LEVEL = { Objectives = { { Kind = "HabitatLevel", Species = "Buffalo", Target = 3, Have = 1 } } }
local ZooUI = client("ZooUI")
if ZooUI then
	for _, sc in ipairs(SCREENS) do
		setDevice(sc)
		local gui = newGui()
		local remote = { FireServer = function() end }
		local ui = ZooUI.new(gui, remote, function()
			return 100000
		end, {
			getZones = function()
				return {}
			end,
			getVariants = function()
				return { "Buffalo_Base", "Buffalo_Dore", "Buffalo_Cendre" }
			end,
			getLevel = function()
				return LEVEL, "Savanna"
			end,
			onPlay = function() end,
		})
		ui:OnView(zview)
		ui:Open()
		ui:SetTab("habitats")
		advance(0.3)
		local tag = "habitats " .. sc.tag
		audit(tag, sc, ui.root)
		local _, keys = pictoAudit(tag, ui.root)
		local hb = ui.root:FindFirstChild("Habitat_Buffalo", true)
		local portrait, frame = hb:FindFirstChild("Portrait"), hb:FindFirstChild("RarityFrame")
		local pr, fr = portrait and absRect(portrait), frame and absRect(frame)
		check(
			tag
				.. " : carte : portrait encadre (cadre_* ~1,4 x le portrait, centre), niveau_habitat, pieces_minute, POSSIBLE en picto",
			pr ~= nil
				and fr ~= nil
				and math.abs(fr.w / pr.w - 1.4) < 0.08
				and math.abs((fr.x + fr.w / 2) - (pr.x + pr.w / 2)) <= 1
				and keys.niveau_habitat
				and keys.pieces_minute
				and keys.amelioration_possible
				and frame:GetAttribute("Picto"):sub(1, 6) == "cadre_"
		)
		ui.detail, ui.detailMode = "Buffalo", "habitat"
		ui:Render()
		advance(0.3)
		audit(tag .. " Habitat des X", sc, ui.root)
		local _, k2 = pictoAudit(tag .. " Habitat des X", ui.root)
		local lvBox = ui.root:FindFirstChild("HabitatLevel", true)
		local nextIcon = ui.root:FindFirstChild("NextIcon", true)
		local gems = 0
		for _, d in ipairs(ui.root:GetDescendants()) do
			if d.Name == "Gem" and tostring(d:GetAttribute("Picto")):sub(1, 7) == "rarete_" then
				gems += 1
			end
		end
		check(
			tag
				.. " : habitat : niveau actuel -> suivant en pictos (niveau_1, fleche, niveau_2), avantage suivant en picto",
			lvBox:FindFirstChild("LevelNow"):GetAttribute("Picto") == "niveau_1"
				and lvBox:FindFirstChild("LevelNext"):GetAttribute("Picto") == "niveau_2"
				and lvBox:FindFirstChild("LevelArrow") ~= nil
				and nextIcon ~= nil
				and UIImages.Icons[nextIcon:GetAttribute("Picto")] ~= nil
				and nextIcon:GetAttribute("Picto") ~= "etoile"
		)
		check(
			tag .. " : habitat : variantes en vignettes colorees avec gemme de rarete",
			gems == 3 and ui.root:FindFirstChild("Swatch", true) ~= nil
		)
		check(
			tag .. " : habitat : objectif d'habitat, domptes et revenu en pictos, jeton d'amelioration",
			k2.niveau_habitat
				and k2.especes_capturees
				and k2.pieces_minute
				and k2.jeton_amelioration
				and ui.root:FindFirstChild("HabitatGoal", true):FindFirstChild("GoalIcon"):GetAttribute("Picto")
					== "niveau_habitat"
		)
		ui.detailMode = "perks"
		ui:Render()
		advance(0.3)
		audit(tag .. " Avantages", sc, ui.root)
		pictoAudit(tag .. " Avantages", ui.root)
		local okRows = true
		for lv = 1, 9 do
			local row = ui.root:FindFirstChild("Perk_Lv" .. lv, true)
			local pi = row and row:FindFirstChild("PerkIcon")
			local li = row and row:FindFirstChild("LevelImage", true)
			okRows = okRows
				and pi ~= nil
				and UIImages.Icons[pi:GetAttribute("Picto")] ~= nil
				and li ~= nil
				and li:GetAttribute("Picto") == "niveau_" .. lv
		end
		check(tag .. " : avantages : 9 lignes, picto d'avantage + niveau_n", okRows)
		check(
			tag .. " : avantages : atteint = etat_termine, futur = etat_bloque",
			ui.root:FindFirstChild("Perk_Lv1", true):FindFirstChild("DoneIcon"):GetAttribute("Picto") == "etat_termine"
				and ui.root:FindFirstChild("Perk_Lv9", true):FindFirstChild("LockIcon"):GetAttribute("Picto")
					== "etat_bloque"
		)
		ui:Close()
		gui.Parent = nil
	end
end

-- ===== 4. AUTRES MENUS (T11) : missions, album, calendrier, caisses, boutique, fin de course =====
local function statusPicto(root, name)
	local p = root:FindFirstChild(name, true)
	local icon = p and p:FindFirstChild("StatusIcon")
	return icon and icon:GetAttribute("Picto") or nil
end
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
	local PROG = {
		Board = { MuleActive = false, Mult = 1, DayLeft = 7200, WeekLeft = 90000 },
		Daily = {
			mission("d_capture", "claimable", "Capturer 6 animaux", 6, 6, 150, 2),
			mission("d_run_distance", "active", "Parcourir 1 500 m en une seule course", 700, 1500, 250, 2),
			mission("d_run_swaps", "active", "Enchaîner 18 sauts en une seule course", 3, 18, 1400, 3),
			mission("d_crate", "claimed", "Ramasser 15 caisses de pièces", 15, 15, 100, 1),
		},
	}
	for _, sc in ipairs(SCREENS) do
		setDevice(sc)
		local gui = newGui()
		local mui = MissionsUI.new(gui, {
			onClaim = function() end,
			onClose = function() end,
			getCoins = function()
				return 10
			end,
		})
		mui:Open(PROG)
		advance(0.05)
		local tag = "missions " .. sc.tag
		audit(tag, sc, mui.pad)
		pictoAudit(tag, mui.pad)
		local function typeKey(id)
			local row = mui.pad:FindFirstChild("Mission_" .. id, true)
			local ic = row and row:FindFirstChild("TypeIcon", true)
			return ic and ic:GetAttribute("Picto")
		end
		check(
			tag .. " : type en picto obj_* (capture, course, sauts, caisses)",
			typeKey("d_capture") == "especes_capturees"
				and typeKey("d_run_distance") == "obj_courir"
				and typeKey("d_run_swaps") == "obj_sauter"
				and typeKey("d_crate") == "caisse"
		)
		check(
			tag .. " : recompense prete en picto, EN COURS = objectif_en_cours, FAIT = etat_termine",
			mui.pad:FindFirstChild("Mission_d_capture", true):FindFirstChild("ReadyIcon"):GetAttribute("Picto")
					== "recompense_prete"
				and statusPicto(mui.pad:FindFirstChild("Mission_d_run_swaps", true), "State") == "objectif_en_cours"
				and statusPicto(mui.pad:FindFirstChild("Mission_d_crate", true), "State") == "etat_termine"
		)
		check(
			tag .. " : en-tete (compte a rebours) en picto mission_journaliere",
			mui.pad:FindFirstChild("TimerIcon", true):GetAttribute("Picto") == "mission_journaliere"
		)
		check(
			tag .. " : onglets a picto (mission_journaliere, mission_hebdo, succes)",
			mui.tabButtons.daily:FindFirstChild("TabIcon"):GetAttribute("Picto") == "mission_journaliere"
				and mui.tabButtons.weekly:FindFirstChild("TabIcon"):GetAttribute("Picto") == "mission_hebdo"
				and mui.tabButtons.missions:FindFirstChild("TabIcon"):GetAttribute("Picto") == "succes"
		)
		mui:Close()
		gui.Parent = nil
	end
end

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
		audit(tag, sc, album.panel)
		pictoAudit(tag, album.panel)
		local bcell = album.panel:FindFirstChild("Cell_Buffalo", true)
		local gem = bcell and bcell:FindFirstChild("Badge") and bcell:FindFirstChild("Badge"):FindFirstChild("Gem")
		check(
			tag .. " : vignette : gemme de rarete (rarete_*) au lieu d'une pastille, capture en picto",
			gem ~= nil
				and tostring(gem:GetAttribute("Picto")):sub(1, 7) == "rarete_"
				and bcell:FindFirstChild("CapturedMark", true):GetAttribute("Picto") == "especes_capturees"
		)
		album.panel:FindFirstChild("Open_Buffalo", true).Activated:Fire()
		advance(0.1)
		audit(tag .. " fiche", sc, album.panel)
		pictoAudit(tag .. " fiche", album.panel)
		local frame = album.detail:FindFirstChild("RarityFrame", true)
		local big = album.detail:FindFirstChild("BigPhoto", true)
		local fr, br = frame and absRect(frame), big and absRect(big)
		check(
			tag .. " : fiche : photo dans son cadre de rarete (1,4 x, centre), gemme + mot, lignes a picto",
			fr ~= nil
				and br ~= nil
				and math.abs(fr.w / br.w - 1.4) < 0.08
				and math.abs((fr.x + fr.w / 2) - (br.x + br.w / 2)) <= 1
				and album.detail:FindFirstChild("RarityPill", true):FindFirstChild("Gem") ~= nil
				and album.detail:FindFirstChild("LineIcon1", true):GetAttribute("Picto") ~= nil
		)
		local strip = album.detail:FindFirstChild("VariantStrip", true)
		local dots = 0
		for _, d in ipairs(strip and strip:GetDescendants() or {}) do
			if d.Name == "Rarity" then
				dots += (tostring(d:GetAttribute("Picto")):sub(1, 7) == "rarete_") and 1 or 0
			end
		end
		check(tag .. " : variantes : gemme de rarete (plus de point de couleur)", dots >= 1)
		album:Close()
		gui.Parent = nil
	end
end

local CalendarUI = client("CalendarUI")
if CalendarUI then
	for _, sc in ipairs(SCREENS) do
		setDevice(sc)
		local gui = newGui()
		local cal = CalendarUI.new(gui, { send = function() end, onClose = function() end })
		cal:Open()
		local days = {}
		for d = 1, 30 do
			days[d] = {
				Day = d,
				Status = d <= 2 and "claimed" or (d == 3 and "ready" or "locked"),
				Coins = 40 + d,
				Today = d == 3,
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
		local tag = "calendrier " .. sc.tag
		audit(tag, sc, cal.root)
		pictoAudit(tag, cal.root)
		local function vis(day, name)
			local c = cal.cells[day]
			local img = c and c[name]
			return img ~= nil and img.Visible == true
		end
		check(
			tag
				.. " : etats en pictos : pret (etat_pret), fait (etat_termine), futur (etat_bloque) ; serie = calendrier",
			vis(3, "ready")
				and vis(1, "done")
				and vis(9, "lock")
				and not vis(3, "lock")
				and not vis(1, "ready")
				and cal.cells[3].ready:GetAttribute("Picto") == "etat_pret"
				and cal.root:FindFirstChild("StreakIcon", true):GetAttribute("Picto") == "calendrier"
		)
		cal:Close()
		gui.Parent = nil
	end
end

local CrateUI = client("CrateUI")
local HudLayoutM = require("../src/ReplicatedStorage/WildRush/HudLayout")
if CrateUI then
	for _, sc in ipairs(SCREENS) do
		setDevice(sc)
		local gui = newGui()
		local screen = Inst.new("Frame")
		screen.Name = "MapScreen"
		local P = HudLayoutM.panel(sc.w, sc.h, { top = 58 }, { frac = 0.96, maxW = 1100, maxH = 900 })
		screen.Position = roblox.UDim2.fromOffset(P.x, P.y)
		screen.Size = roblox.UDim2.fromOffset(P.w, P.h)
		screen.Parent = gui
		local cu = CrateUI.new(screen, { open = function() end })
		cu:Update({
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
			},
			LevelHistory = { { Island = "Jungle", IslandName = "Jungle", Level = 3, Coins = 800, Crate = "Rare" } },
		})
		cu:Show()
		advance(0.3)
		local tag = "caisses " .. sc.tag
		audit(tag, sc, cu.panel, { root = cu.panel })
		pictoAudit(tag, cu.panel)
		check(
			tag .. " : carte de caisse en picto « caisse »",
			cu.panel:FindFirstChild("Crate_Rare@Jungle", true):FindFirstChild("CrateIcon"):GetAttribute("Picto")
				== "caisse"
		)
		cu:Close()
		gui.Parent = nil
	end
end

local ShopUI = client("ShopUI")
if ShopUI then
	local LaunchM = fakeRequire(wr:FindFirstChild("Launch"))
	local soonBefore = LaunchM.Flags.SOON_ITEMS
	LaunchM.Flags.SOON_ITEMS = true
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
		local _, keys = pictoAudit(tag, shop.panel)
		local pills, withPicto = 0, 0
		for _, d in ipairs(shop.panel:GetDescendants()) do
			if d:GetAttribute("Status") ~= nil then
				pills += 1
				withPicto += d:FindFirstChild("StatusIcon") and 1 or 0
			end
		end
		check(
			tag .. " : pastilles d'etat de la boutique avec leur picto (" .. withPicto .. "/" .. pills .. ")",
			pills == 0 or withPicto == pills
		)
		shop:Close()
		gui.Parent = nil
	end
	LaunchM.Flags.SOON_ITEMS = soonBefore
end

local EndScreenUI = client("EndScreenUI")
if EndScreenUI then
	for _, sc in ipairs(SCREENS) do
		setDevice(sc)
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
		local _, keys = pictoAudit(tag, es.frame)
		check(
			tag .. " : distance et captures en pictos (distance, especes_capturees)",
			keys.distance == true and keys.especes_capturees == true
		)
		es:Hide()
		gui.Parent = nil
	end
end

print(string.format("menuspictos : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
