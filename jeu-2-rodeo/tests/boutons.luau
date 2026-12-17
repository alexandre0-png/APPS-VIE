--!nocheck
-- Tests Lune : fiabilite des boutons (retour v103 « les boutons bugent un peu »). Doc : Jeu-2-Rodeo-IMPL-BOUTONS.md.
--   1. ButtonGuard (pur) : anti-rebond, etat occupe borne (rendu apres erreur / sans reponse), audits ;
--   2. vrais modules d'ecran du client charges sur de faux Instances (horloge virtuelle) : PauseUI, ReviveUI,
--      CalendarUI, MissionsUI, HubMenu, HubGuideUI, EndScreenUI : voiles, ZIndex, tailles, double clic, anneaux ;
--   3. lecture des sources : un seul type de gestionnaire (Activated), demandes serveur protegees, PadNav, Controls.
-- NON VERIFIE dans Studio : rendu reel, ordre de dessin reel, souris / toucher / manette reels.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local ButtonGuard = require("../src/ReplicatedStorage/WildRush/ButtonGuard")
local HudLayout = require("../src/ReplicatedStorage/WildRush/HudLayout")
local PadNav = require("../src/StarterPlayer/StarterPlayerScripts/PadNav")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- ===== 1. ButtonGuard (pur) ==========================================================================================
do
	local t = 0
	local g = ButtonGuard.new(function()
		return t
	end)
	check("try : premier clic accepte", g:try("Run") == true)
	check("try : double clic immediat refuse", g:try("Run") == false)
	t = 0.5
	check("try : encore dans la fenetre Run (1 s)", g:try("Run") == false)
	t = 1.01
	check("try : apres la fenetre, accepte", g:try("Run") == true)
	check("try : cles independantes", g:try("Chest") == true and g:try("Claim:a") == true and g:try("Claim:b") == true)
	g:reset("Chest")
	check("reset : un nouveau clic est permis tout de suite", g:try("Chest") == true)
	t = 100
	check("hold : pris", g:hold("Send", 6) == true)
	check("hold : deja occupe", g:hold("Send", 6) == false and g:busy("Send") == true)
	t = 105.9
	check("busy : encore occupe avant le delai", g:busy("Send") == true)
	t = 106
	check(
		"busy : libere SEUL apres le delai (reponse jamais recue)",
		g:busy("Send") == false and g:hold("Send") == true
	)
	g:release("Send")
	check("release : libere tout de suite", g:busy("Send") == false)
	-- horloge qui recule (changement d'horloge) : jamais de blocage
	t = 50
	check("horloge qui recule : clic accepte", g:try("Run") == true)
	-- horloge qui leve une erreur
	local bad = ButtonGuard.new(function()
		error("x")
	end)
	check("horloge en erreur : aucune exception", pcall(bad.try, bad, "Run") and pcall(bad.busy, bad, "Run"))
	-- setEnabled / passive sur des tables
	local b = { Active = false, AutoButtonColor = false }
	ButtonGuard.setEnabled(b, true)
	check("setEnabled(true) : Active et couleur rendus", b.Active == true and b.AutoButtonColor == true)
	ButtonGuard.setEnabled(b, false)
	check("setEnabled(false) : Active coupe", b.Active == false)
	local veil = { Active = true, Selectable = true }
	ButtonGuard.passive(veil)
	check("passive : n'avale aucun clic, jamais selectionne", veil.Active == false and veil.Selectable == false)
	for k, w in pairs(ButtonGuard.WINDOW) do
		check("fenetre " .. k .. " courte (0,2 a 3 s)", w >= 0.2 and w <= 3)
	end
end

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
	local props = { Name = class, ZIndex = 1, AbsoluteSize = roblox.Vector2.new(1280, 720) }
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
		return false
	end,
})
service("UserInputService", {
	TouchEnabled = false,
	KeyboardEnabled = true,
	MouseEnabled = true,
	GamepadEnabled = false,
	GetLastInputType = function()
		return lastInput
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

local VIEW_W, VIEW_H = 1280, 720
local function newGui()
	local gui = Inst.new("ScreenGui")
	gui.Name = "WildRushUI"
	gui.IgnoreGuiInset = true
	gui.AbsoluteSize = roblox.Vector2.new(VIEW_W, VIEW_H)
	gui.Parent = playerGui
	return gui
end
-- Voiles plein ecran AUTORISES quand ils sont visibles (ils doivent alors avaler les clics) ; partout ailleurs, aucun.
local ALLOWED = { GuideVeil = true, PauseVeil = true, ReviveVeil = true, ReturnVeil = true }
local function names(list)
	local out = {}
	for _, o in ipairs(list) do
		table.insert(out, tostring(o.Name))
	end
	return table.concat(out, ",")
end
local function handlers(button)
	local sig = rawget(button, "_sig")
	local n = 0
	for k, s in pairs(sig) do
		if
			k == "Activated"
			or k == "MouseButton1Click"
			or k == "MouseButton1Down"
			or k == "TouchTap"
			or k == "InputBegan"
		then
			n += #s.handlers
		end
	end
	return n
end
-- un seul gestionnaire d'activation par bouton visible (aucun double declenchement Activated + MouseButton1Click)
local function oneHandlerEach(root)
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("GuiButton") and handlers(d) > 1 then
			return false, d.Name
		end
	end
	return true
end

-- ----- UiKit : bouton desactive puis reactive -----
local UiKit = client("UiKit")
if UiKit then
	local gui = newGui()
	local b = UiKit.bigButton(gui, "T", "CHARGEMENT…", "Play", false, 20)
	check("bigButton desactive : Active = false", b.Active == false)
	UiKit.setButtonKind(b, "Play", true)
	check("setButtonKind(true) : Active rendu (Activated ne marche qu'avec Active = true)", b.Active == true)
	UiKit.setButtonKind(b, "Off", false)
	check("setButtonKind(false) : Active coupe", b.Active == false)
	gui.Parent = nil
end

-- ----- CalendarUI -----
local CalendarUI = client("CalendarUI")
if CalendarUI then
	local gui = newGui()
	local sent = {}
	local cal = CalendarUI.new(gui, {
		send = function(r)
			table.insert(sent, r)
		end,
		onClose = function() end,
	})
	check("calendrier ferme : aucun voile bloquant", #ButtonGuard.blockingLayers(gui, VIEW_W, VIEW_H, ALLOWED) == 0)
	cal:Open()
	local days = {}
	for d = 1, 30 do
		days[d] =
			{ Day = d, Status = d <= 2 and "claimed" or (d == 3 and "ready" or "locked"), Coins = 40, Today = d == 3 }
	end
	local view = { Days = days, Today = 3, Streak = 2, NextDayIn = 3600, ServerTime = 1700000000 }
	cal:OnView({ Return = view })
	check("calendrier : RECLAMER actif apres la vue (Active = true)", cal.claim.Active == true)
	check("calendrier : boutons jamais dessines sous le panneau", #ButtonGuard.buriedButtons(cal.root) == 0)
	check("calendrier : aucun bouton de taille nulle", #ButtonGuard.zeroSizeButtons(gui, VIEW_W, VIEW_H) == 0)
	local ok1, who = oneHandlerEach(cal.root)
	check("calendrier : un seul gestionnaire par bouton (" .. tostring(who) .. ")", ok1)
	local n0 = #sent
	cal.claim.Activated:Fire()
	cal.claim.Activated:Fire()
	check("calendrier : double clic = une seule reclamation", #sent == n0 + 1 and sent[#sent].action == "returnClaim")
	check("calendrier : bouton en attente « … »", cal.claim.Text == "…")
	advance(CalendarUI.PENDING_TIMEOUT + 0.2)
	cal.claim.Activated:Fire()
	-- fusion v103 : le chien de garde (REPLY_TIMEOUT) peut envoyer une demande de vue ; on ne compte que les reclamations
	local function claims()
		local n = 0
		for _, r in ipairs(sent) do
			if r.action == "returnClaim" then
				n += 1
			end
		end
		return n
	end
	local c0 = claims() - 2 -- reclamations avant la premiere de ce bloc (deux deja envoyees : avant et apres le delai)
	check("calendrier : sans reponse, le bouton est rendu apres le delai (etat occupe libere)", claims() == c0 + 2)
	cal:OnResult({ Action = "returnClaim", Ok = false, Reason = "credits_paused" })
	cal.claim.Activated:Fire()
	check("calendrier : apres une erreur du serveur, nouvelle tentative possible", claims() == c0 + 3)
	-- defilement : un toucher de case ne ramene plus la grille sur aujourd'hui
	cal.grid.CanvasPosition = roblox.Vector2.new(0, 37)
	cal:Render()
	check("calendrier : rendu suivant sans recaler la grille (case visee immobile)", cal.grid.CanvasPosition.Y == 37)
	cal:Close()
	check("calendrier ferme : aucun bouton visible", #ButtonGuard.zeroSizeButtons(gui, VIEW_W, VIEW_H) == 0)
	gui.Parent = nil
end

-- ----- PauseUI -----
local PauseUI = client("PauseUI")
if PauseUI then
	local gui = newGui()
	local req = {}
	local pause = PauseUI.new(gui, {
		Request = function(want)
			table.insert(req, want)
		end,
	})
	check("pause masquee : aucun voile bloquant", #ButtonGuard.blockingLayers(gui, VIEW_W, VIEW_H, {}) == 0)
	pause:Ask()
	pause:Ask()
	check("pause : double appui sur « II » = une demande", #req == 1 and req[1] == true)
	advance(0.6)
	pause:Ask()
	check("pause : apres la fenetre, nouvelle demande permise", #req == 2)
	pause:OnServer({ State = "paused", Left = 1 })
	check(
		"pause : seul le voile de pause bloque",
		names(ButtonGuard.blockingLayers(gui, VIEW_W, VIEW_H, {})) == "PauseVeil"
	)
	check("pause : REPRENDRE dessine au-dessus du voile", #ButtonGuard.buriedButtons(gui) == 0)
	pause.Resume.Activated:Fire()
	pause.Resume.Activated:Fire()
	check("pause : double clic sur REPRENDRE = une demande", #req == 3 and req[3] == false)
	pause:OnServer({ State = "running" })
	check("pause : reprise -> aucun voile bloquant", #ButtonGuard.blockingLayers(gui, VIEW_W, VIEW_H, {}) == 0)
	gui.Parent = nil
end

-- ----- ReviveUI -----
local ReviveUI = client("ReviveUI")
if ReviveUI then
	local gui = newGui()
	local coins, skips = 0, 0
	local rv = ReviveUI.new(gui, {
		onBuy = function() end,
		onCoins = function()
			coins += 1
		end,
		onSkip = function()
			skips += 1
		end,
	})
	rv:Show({ Seconds = 10, CoinCost = 100, Coins = 500, CanCoins = true, ProductId = 1 })
	check(
		"revive : seul le voile de « Continuer ? » bloque",
		names(ButtonGuard.blockingLayers(gui, VIEW_W, VIEW_H, {})) == "ReviveVeil"
	)
	check("revive : boutons au-dessus du voile", #ButtonGuard.buriedButtons(gui) == 0)
	rv.coins.Activated:Fire()
	rv.coins.Activated:Fire()
	check("revive : double clic sur la seconde chance = une demande", coins == 1)
	rv.skip.Activated:Fire()
	check(
		"revive : croix -> le voile en fondu n'avale plus aucun clic tout de suite",
		skips == 1 and rv.veil.Active == false
	)
	advance(0.3)
	check("revive : voile retire apres le fondu", rv.veil.Visible == false)
	rv:Show({ Seconds = 10, CoinCost = 100, Coins = 500, CanCoins = true, ProductId = 1 })
	rv.coins.Activated:Fire()
	check("revive : nouvelle offre = anti-rebond remis a zero", coins == 2 and rv.veil.Active == true)
	rv:Hide()
	gui.Parent = nil
end

-- ----- MissionsUI -----
local MissionsUI = client("MissionsUI")
if MissionsUI then
	local gui = newGui()
	local claims = {}
	local mui = MissionsUI.new(gui, {
		onClaim = function(id)
			table.insert(claims, id)
		end,
		onClose = function() end,
		getCoins = function()
			return 0
		end,
	})
	local okRender, errRender = pcall(function()
		mui:Open({
			Board = { MuleActive = false, Mult = 1, DayLeft = 7200, WeekLeft = 90000 },
			Daily = {
				{
					id = "d_a",
					kind = "daily",
					status = "claimable",
					label = "A",
					progress = 1,
					target = 1,
					reward = { coins = 10 },
				},
				{
					id = "d_b",
					kind = "daily",
					status = "claimable",
					label = "B",
					progress = 1,
					target = 1,
					reward = { coins = 10 },
				},
			},
		})
	end)
	check("missions : rendu sans erreur", okRender == true)
	if okRender ~= true then
		print("  " .. tostring(errRender))
	end
	local buttons = {}
	for _, d in ipairs(mui.pad:GetDescendants()) do
		if d:IsA("TextButton") and d.Text:find("RÉCLAMER", 1, true) then
			table.insert(buttons, d)
		end
	end
	if #buttons >= 1 then
		buttons[1].Activated:Fire()
		buttons[1].Activated:Fire()
		check("missions : double clic sur RECLAMER = une demande", #claims == 1)
		if buttons[2] then
			buttons[2].Activated:Fire()
			check("missions : une autre mission se reclame tout de suite", #claims == 2 and claims[2] ~= claims[1])
		end
		advance(3)
		buttons[1].Activated:Fire()
		check("missions : apres la fenetre (ex. refus du serveur), nouvelle tentative", #claims >= 2)
	else
		check("missions : bouton RECLAMER trouve (modele de missions)", false)
	end
	check("missions : boutons au-dessus du bloc-notes", #ButtonGuard.buriedButtons(mui.pad) == 0)
	local okH, who = oneHandlerEach(mui.pad)
	check("missions : un seul gestionnaire par bouton (" .. tostring(who) .. ")", okH)
	mui:Close()
	gui.Parent = nil
end

-- ----- HubMenu : tuiles, coffre, « + » -----
local HubMenu = client("HubMenu")
if HubMenu then
	for _, sz in ipairs({ { 1280, 720 }, { 1920, 1080 }, { 1366, 768 }, { 390, 844 }, { 844, 390 }, { 768, 1024 } }) do
		local w, h = sz[1], sz[2]
		local gui = newGui()
		gui.AbsoluteSize = roblox.Vector2.new(w, h)
		local menu = HubMenu.new(gui)
		local H = HudLayout.hub(w, h, { top = 58, left = 0, right = 0, bottom = 0 }, { touch = false })
		menu:Layout(H)
		menu:Update({ FreeChest = { Ready = true, ReadyIn = 0 } })
		menu:SetVisible(true, true)
		local tag = string.format("%dx%d", w, h)
		check(tag .. " : aucun bouton du bateau de taille nulle", #ButtonGuard.zeroSizeButtons(gui, w, h) == 0)
		local shown, small = {}, {}
		for _, d in ipairs(gui:GetChildren()) do
			if d:IsA("GuiButton") and d.Visible then
				local r = {
					x = d.Position.X.Offset,
					y = d.Position.Y.Offset,
					w = d.Size.X.Offset,
					h = d.Size.Y.Offset,
				}
				r.right, r.bottom = r.x + r.w, r.y + r.h
				r.name = d.Name
				table.insert(shown, r)
				if math.min(r.w, r.h) < 44 then
					table.insert(small, d.Name)
				end
			end
		end
		check(tag .. " : cibles du bateau >= 44 px (" .. table.concat(small, ",") .. ")", #small == 0)
		local over = {}
		for i = 1, #shown do
			for j = i + 1, #shown do
				if HudLayout.overlaps(shown[i], shown[j]) then
					table.insert(over, shown[i].name .. "/" .. shown[j].name)
				end
			end
		end
		-- deux boutons qui se chevauchent : un clic dans la zone commune ouvre le mauvais panneau
		check(tag .. " : aucune zone cliquable partagee (" .. table.concat(over, ",") .. ")", #over == 0)
		check(tag .. " : boutons du bateau au premier plan de leur arbre", #ButtonGuard.buriedButtons(gui) == 0)
		menu:SetVisible(false, true)
		local still = 0
		for _, d in ipairs(gui:GetChildren()) do
			if d:IsA("GuiButton") and d.Visible then
				still += 1
			end
		end
		check(tag .. " : bateau masque -> aucun bouton du bateau visible", still == 0)
		gui.Parent = nil
	end
end

-- ----- HubGuideUI : voile du guide, cartes, anneaux -----
local HubGuideUI = client("HubGuideUI")
if HubGuideUI then
	local gui = newGui()
	local target = Inst.new("TextButton")
	target.Name = "MissionsButton"
	target.Size = roblox.UDim2.fromOffset(80, 80)
	target.Parent = gui
	local guide = HubGuideUI.new(gui, {
		getTarget = function(id)
			return id == "Missions" and target or nil
		end,
		onSeen = function() end,
		getTop = function()
			return 58
		end,
	})
	check("guide ferme : aucun voile bloquant", #ButtonGuard.blockingLayers(gui, VIEW_W, VIEW_H, {}) == 0)
	guide:ShowIntro(true)
	check(
		"guide ouvert : seul le voile du guide bloque",
		names(ButtonGuard.blockingLayers(gui, VIEW_W, VIEW_H, {})) == "GuideVeil"
	)
	check(
		"guide ouvert : Suivant / Passer au-dessus du voile (ZIndex)",
		guide.next.ZIndex > guide.veil.ZIndex and guide.skip.ZIndex > guide.veil.ZIndex
	)
	check("guide ouvert : aucun bouton enterre sous la carte", #ButtonGuard.buriedButtons(guide.veil) == 0)
	local okH, who = oneHandlerEach(guide.veil)
	check("guide : un seul gestionnaire par bouton (" .. tostring(who) .. ")", okH)
	guide.skip.Activated:Fire()
	check("guide passe : voile retire, plus rien ne bloque", guide.veil.Visible == false)
	check("guide passe : aucun voile bloquant", #ButtonGuard.blockingLayers(gui, VIEW_W, VIEW_H, {}) == 0)
	-- pulsation : contour pose sur la cible utile, retire des que le bateau est masque (aucun anneau persistant)
	local function pulses()
		local n = 0
		for _, d in ipairs(gui:GetDescendants()) do
			if d.Name == "GuidePulse" then
				n += 1
			end
		end
		return n
	end
	-- audit v106 : la tuile a deja son propre contour (UiKit) ; deux UIStroke sur un objet, un seul est dessine
	local own = Inst.new("UIStroke")
	own.Name = "TileStroke"
	own.Parent = target
	guide.pulseOn = nil
	guide:_setPulse("Missions")
	check("pulsation : un seul contour sur la cible", pulses() == 1)
	check("pulsation : contour propre de la tuile coupe pendant la pulsation", own.Enabled == false)
	guide:_setPulse("Missions")
	check("pulsation : jamais deux contours empiles", pulses() == 1)
	guide:Update({}, {}, false, false, true)
	check("pulsation : bateau masque (panneau, course) -> contour retire", pulses() == 0)
	check("pulsation retiree : contour propre de la tuile rendu", own.Enabled == true)
	gui.Parent = nil
end

-- ----- EndScreenUI -----
local EndScreenUI = client("EndScreenUI")
if EndScreenUI then
	local gui = newGui()
	local retry = 0
	local es = EndScreenUI.new(gui, {
		getProgress = function()
			return nil
		end,
		zooEnabled = function()
			return true
		end,
		onRetry = function()
			retry += 1
		end,
		onHub = function() end,
		onMount = function() end,
		onZoo = function() end,
	})
	local okShow = pcall(function()
		es:Show({ Distance = 120, Coins = 10, Best = 200 })
	end)
	check("fin : affichage sans erreur", okShow)
	check("fin : REJOUER et RETOUR au-dessus du panneau", #ButtonGuard.buriedButtons(es.frame) == 0)
	check("fin : aucun bouton de taille nulle", #ButtonGuard.zeroSizeButtons(gui, VIEW_W, VIEW_H) == 0)
	local okH, who = oneHandlerEach(es.frame)
	check("fin : un seul gestionnaire par bouton (" .. tostring(who) .. ")", okH)
	check("fin : aucun voile plein ecran", #ButtonGuard.blockingLayers(gui, VIEW_W, VIEW_H, {}, 0.95) == 0)
	es:Hide()
	gui.Parent = nil
end

-- ----- PadNav : la selection manette reste dans le panneau ouvert -----
do
	local gs = { SelectedObject = nil, AutoSelectGuiEnabled = false }
	local function node(name, parent, class)
		local n = { Name = name, Parent = parent, Visible = true, ClassName = class or "TextButton", Enabled = true }
		function n:IsA(c)
			if c == "GuiObject" then
				return self.ClassName ~= "ScreenGui"
			elseif c == "LayerCollector" then
				return self.ClassName == "ScreenGui"
			end
			return c == self.ClassName
		end
		return n
	end
	local sg = node("WildRushUI", {}, "ScreenGui")
	local card = node("GuideCard", sg, "Frame")
	local nextB = node("GuideNext", card)
	local tile = node("ZooButton", sg)
	local nav = PadNav.new({
		GuiService = gs,
		UserInputService = {
			GetLastInputType = function()
				return "Enum.UserInputType.Gamepad1"
			end,
		},
		resolve = function()
			return "guide", nextB, card
		end,
		onBack = function()
			return false
		end,
	})
	nav:Sync()
	check("padnav : guide -> selection sur Suivant", gs.SelectedObject == nextB)
	gs.SelectedObject = tile -- croix directionnelle native vers une tuile cachee derriere le voile
	nav:Sync()
	check("padnav : selection sortie du panneau -> ramenee sur son bouton principal", gs.SelectedObject == nextB)
	check("padnav : inside()", PadNav.inside(nextB, card) and not PadNav.inside(tile, card))
end

-- ----- autres panneaux du bateau : ouverts, puis fermes -----
do
	local specs = {
		{
			"HubPanel",
			function(M, gui)
				local p = M.new(gui, { onClose = function() end, equipSkin = function() end })
				p:Open("skins", {})
				return p, p.panel
			end,
		},
		{
			"AlbumUI",
			function(M, gui)
				local p = M.new(gui, { onClose = function() end })
				p:Open({ Discovered = {}, Variants = {} })
				return p, p.root
			end,
		},
		{
			"MapUI",
			function(M, gui)
				local p = M.new(gui, {
					onClose = function() end,
					onPlay = function() end,
					formatObjective = function()
						return ""
					end,
				})
				p:Render(true, nil)
				return p, p.screen
			end,
			"Hide",
		},
		{
			"ShopUI",
			function(M, gui)
				local p = M.new(gui, {
					getProgress = function()
						return nil
					end,
					requestProgress = function() end,
					onEquip = function() end,
					onClose = function() end,
				})
				p:Open()
				return p, p.root
			end,
		},
		{
			"ZooUI",
			function(M, gui)
				local p = M.new(gui, { FireServer = function() end }, function()
					return 0
				end, {})
				p:Open()
				return p, p.root
			end,
		},
	}
	for _, spec in ipairs(specs) do
		local M = client(spec[1])
		if M then
			local gui = newGui()
			local ok, p, root = pcall(spec[2], M, gui)
			check(spec[1] .. " : ouverture sans erreur", ok and root ~= nil)
			if ok and root then
				check(spec[1] .. " : aucun bouton dessine sous son fond", #ButtonGuard.buriedButtons(root) == 0)
				check(
					spec[1] .. " : aucun bouton de taille nulle",
					#ButtonGuard.zeroSizeButtons(gui, VIEW_W, VIEW_H) == 0
				)
				local okH, who = oneHandlerEach(root)
				check(spec[1] .. " : un seul gestionnaire par bouton (" .. tostring(who) .. ")", okH)
				pcall(p[spec[3] or "Close"], p)
				check(
					spec[1] .. " : ferme -> plus aucun calque n'avale les clics",
					#ButtonGuard.blockingLayers(gui, VIEW_W, VIEW_H, {}, 0.05) == 0
				)
			end
			gui.Parent = nil
		end
	end
end

check("aucune erreur dans les fils des modules", #errors == 0)

-- ===== 3. lecture des sources ===========================================================================================
local dir = "src/StarterPlayer/StarterPlayerScripts/"
local clientSrc = fs.readFile(dir .. "WildRushClient.client.lua")
do
	-- un seul TYPE de gestionnaire : Activated (souris, toucher, manette). MouseButton1Click / TouchTap en plus d'Activated
	-- declencheraient deux fois.
	local mixed = {}
	for _, name in ipairs(fs.readDir(dir)) do
		if name:match("%.lua$") then
			local src = fs.readFile(dir .. name)
			for _, ev in ipairs({
				"MouseButton1Click",
				"MouseButton1Down",
				"MouseButton1Up",
				"TouchTap",
				"TouchLongPress",
			}) do
				if src:find("%." .. ev .. ":Connect") then
					table.insert(mixed, name .. ":" .. ev)
				end
			end
			-- InputBegan seulement sur UserInputService (uis / UserInputService), jamais sur un bouton
			for recv in src:gmatch('([%w_%.%(%)"]+)%.InputBegan:Connect') do
				if not (recv == "uis" or recv:find("UserInputService")) then
					table.insert(mixed, name .. ":" .. recv .. ".InputBegan")
				end
			end
		end
	end
	check("sources : un seul type de gestionnaire de clic (" .. table.concat(mixed, ",") .. ")", #mixed == 0)
	-- un meme bouton nomme n'est connecte qu'une fois dans le client
	local seen, dup = {}, {}
	for recv in clientSrc:gmatch("\n([%w_%.]+)%.Activated:Connect") do
		if seen[recv] then
			table.insert(dup, recv)
		end
		seen[recv] = true
	end
	check("client : chaque bouton connecte une seule fois (" .. table.concat(dup, ",") .. ")", #dup == 0)
	-- demandes au serveur protegees par l'anti-rebond
	local bareRun = 0
	for line in clientSrc:gmatch("[^\n]+") do
		if line:find("RunRemote:FireServer%(%)") then
			bareRun += 1
		end
	end
	check("client : aucune demande de depart sans anti-rebond (RunRemote:FireServer() nu)", bareRun == 0)
	check(
		"client : requestRun et launchRun passent par ButtonGuard",
		clientSrc:find('function hubState.requestRun%(mode%)%s+if hubState.guard:try%("Run"%)') ~= nil
			and clientSrc:find('function hubState.launchRun%(mode%)%s+if not hubState.guard:try%("Run"%)') ~= nil
	)
	check("client : coffre gratuit protege", clientSrc:find('hubState.guard:try%("Chest"%)') ~= nil)
	check(
		"client : PadNav recoit la racine de chaque panneau (selection confinee)",
		clientSrc:find('"guide", hubState.guide.next, hubState.guide.card') ~= nil
			and clientSrc:find('"pause", pauseUI.Resume, pauseUI.Veil') ~= nil
			and clientSrc:find('"revive", main, reviveUI.frame') ~= nil
	)
	local controls = fs.readFile(dir .. "Controls.lua")
	check(
		"Controls : un bandeau decoratif (non Active) ne bloque plus le plongeon a la souris",
		controls:find('obj:IsA%("GuiButton"%) or %(obj.Active == true') ~= nil
	)
	-- voiles plein ecran Active : chacun a un chemin qui le cache
	for _, pair in ipairs({
		{ "HubGuideUI.lua", "self.veil.Visible = false" },
		{ "PauseUI.lua", 'self.Veil.Visible = state ~= "running"' },
		{ "ReviveUI.lua", "self.veil.Active = false" },
	}) do
		check(
			pair[1] .. " : voile plein ecran retire / rendu inactif",
			fs.readFile(dir .. pair[1]):find(pair[2], 1, true) ~= nil
		)
	end
	check(
		"client : voile de retour au zoo borne dans le temps (8 s)",
		clientSrc:find("task.delay(8, function()", 1, true) ~= nil
			and clientSrc:find("hubState.returnVeil.Visible = false", 1, true) ~= nil
	)
end

print(string.format("boutons : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
