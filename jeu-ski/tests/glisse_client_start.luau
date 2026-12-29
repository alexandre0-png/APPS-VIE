-- Démarrage RÉEL du client de glisse (StarterPlayerScripts/Glisse/GlisseClient.client.luau) avec ses VRAIES dépendances
-- (tous les modules Glisse, Config, Remotes/Definitions, Shared, GlisseHud, Controls, GlisseAudio, GlisseEffects…)
-- chargés depuis src/ sur un moteur Roblox factice minimal : services, instances, signaux, remotes, raycast sur une
-- pente. On exécute de vraies images (PreSimulation, RenderStep) et on vérifie le contrat de contrôle :
--   glisse installée et CFrame écrite ; remontée (OnLift) : plus aucune écriture ; verrou de départ : immobile ;
--   zone NoGlide : à pied et discipline « none » envoyée ; refus de retour au départ : message ; PositionCorrected :
--   état repris ; menu ouvert : freinage ; réglages Ski_* appliqués ; nouveau personnage : chrono et demandes remis à zéro.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local H = require("./lib/harness")

local Vector3, CFrame, Enum = roblox.Vector3, roblox.CFrame, roblox.Enum

-- Signaux factices ----------------------------------------------------------------------------------------------------
local function newSignal()
	local sig = { handlers = {} }
	function sig:Connect(fn)
		local h = { fn = fn, on = true }
		table.insert(self.handlers, h)
		return {
			Disconnect = function()
				h.on = false
			end,
		}
	end
	sig.connect = sig.Connect
	function sig:Once(fn)
		local c
		c = self:Connect(function(...)
			c.Disconnect()
			fn(...)
		end)
		return c
	end
	function sig:Fire(...)
		for _, h in self.handlers do
			if h.on then
				h.fn(...)
			end
		end
	end
	function sig:Wait() end
	return sig
end

-- Instances factices --------------------------------------------------------------------------------------------------
local EVENTS = {
	Activated = true,
	Destroying = true,
	AncestryChanged = true,
	Changed = true,
	InputBegan = true,
	InputEnded = true,
	InputChanged = true,
	Died = true,
	DescendantAdded = true,
	DescendantRemoving = true,
	ChildAdded = true,
	CharacterAdded = true,
	CharacterRemoving = true,
	PlayerAdded = true,
	PlayerRemoving = true,
	OnClientEvent = true,
	PreSimulation = true,
	PostSimulation = true,
	AnimationPlayed = true,
	LastInputTypeChanged = true,
	Heartbeat = true,
	RenderStepped = true,
}
local Fake = {}
local allInstances = {}

local function newInstance(className: string, name: string?)
	local inst = {
		__fake = true,
		ClassName = className,
		Name = name or className,
		_children = {},
		_attrs = {},
		_attrSignals = {},
		_events = {},
	}
	if className == "ScreenGui" then
		inst.AbsoluteSize = roblox.Vector2.new(800, 360) -- mobile paysage : mise en page réelle appliquée
	end
	table.insert(allInstances, inst)
	return setmetatable(inst, Fake)
end

local methods = {}
function methods:IsA(c)
	return self.ClassName == c
		or (c == "BasePart" and (self.ClassName == "Part" or self.ClassName == "MeshPart"))
		or (c == "GuiObject" and self.ClassName ~= "ScreenGui")
		or (c == "LuaSourceContainer" and (self.ClassName == "ModuleScript" or self.ClassName == "LocalScript"))
end
function methods:FindFirstChild(n)
	for _, c in self._children do
		if c.Name == n then
			return c
		end
	end
	if self._resolve then
		return self._resolve(n)
	end
	return nil
end
function methods:WaitForChild(n)
	return self:FindFirstChild(n)
end
function methods:FindFirstChildOfClass(c)
	for _, ch in self._children do
		if ch.ClassName == c then
			return ch
		end
	end
	return nil
end
function methods:GetChildren()
	return table.clone(self._children)
end
function methods:GetDescendants()
	local out = {}
	local function walk(i)
		for _, c in i._children do
			table.insert(out, c)
			walk(c)
		end
	end
	walk(self)
	return out
end
function methods:IsDescendantOf(a)
	local p = rawget(self, "_parent")
	while p do
		if p == a then
			return true
		end
		p = rawget(p, "_parent")
	end
	return false
end
function methods:GetAttribute(k)
	return self._attrs[k]
end
function methods:SetAttribute(k, v)
	self._attrs[k] = v
	local s = self._attrSignals[k]
	if s then
		s:Fire()
	end
end
function methods:GetAttributeChangedSignal(k)
	self._attrSignals[k] = self._attrSignals[k] or newSignal()
	return self._attrSignals[k]
end
function methods:Destroy()
	local p = rawget(self, "_parent")
	if p then
		local list = rawget(p, "_children")
		local i = table.find(list, self)
		if i then
			table.remove(list, i)
		end
	end
	rawset(self, "_parent", nil)
	rawset(self, "_destroyed", true)
end
function methods:GetPlayingAnimationTracks()
	return {}
end
function methods:SetStateEnabled() end
function methods:Play()
	self.IsPlaying = true
end
function methods:Stop()
	self.IsPlaying = false
end
function methods:Emit(n)
	rawset(self, "_emitted", (rawget(self, "_emitted") or 0) + (n or 0))
end
function methods:GetGuiInset()
	return roblox.Vector2.new(0, 36), roblox.Vector2.zero
end
function methods:FireServer(...)
	table.insert(self._fired, { ... })
end
function methods:GetControls()
	return self._controls
end

Fake.__index = function(self, k)
	if k == "Parent" then
		return rawget(self, "_parent")
	end
	local m = methods[k]
	if m then
		return m
	end
	if EVENTS[k] then
		local e = rawget(self, "_events")[k] or newSignal()
		rawget(self, "_events")[k] = e
		return e
	end
	-- accès à un enfant par son nom (inst.Enfant), comme dans Roblox
	if type(k) == "string" and string.sub(k, 1, 1) ~= "_" and rawget(self, "_children") then
		return methods.FindFirstChild(self, k)
	end
	return nil
end
Fake.__newindex = function(self, k, v)
	if k == "Parent" then
		local old = rawget(self, "_parent")
		if old then
			local list = rawget(old, "_children")
			local i = table.find(list, self)
			if i then
				table.remove(list, i)
			end
		end
		if v then
			table.insert(rawget(v, "_children"), self)
		end
		rawset(self, "_parent", v)
		return
	end
	rawset(self, k, v)
end

-- Arbre de modules : un dossier de src/ devient un dossier d'instances ; un fichier .luau un ModuleScript ---------------
local sources = {} -- fichier -> source, lus d'avance (Lune lit les fichiers de façon asynchrone : interdit dans un métaméthode)
local function tree(dir: string, name: string)
	local folder = newInstance("Folder", name)
	rawset(folder, "_dir", dir)
	for _, entry in fs.readDir(dir) do
		local path = dir .. "/" .. entry
		if fs.isDir(path) then
			tree(path, entry).Parent = folder
		elseif string.sub(entry, -5) == ".luau" then
			local base = string.sub(entry, 1, -6)
			if not string.find(base, "%.") then -- .client / .server : scripts, pas des modules
				local m = newInstance("ModuleScript", base)
				rawset(m, "_file", path)
				sources[path] = sources[path] or fs.readFile(path)
				m.Parent = folder
			end
		end
	end
	return folder
end

-- Moteur ----------------------------------------------------------------------------------------------------------
local function boot(opts)
	opts = opts or {}
	table.clear(allInstances)
	local warnings = {}
	local loaded = {}
	local env

	local RS = tree("src/ReplicatedStorage", "ReplicatedStorage")
	-- remotes : instances factices (FireServer enregistré, OnClientEvent déclenchable)
	local remotes = RS:FindFirstChild("Remotes")
	local remoteCache = {}
	rawset(remotes, "_resolve", function(n)
		if remoteCache[n] == nil then
			local r = newInstance("RemoteEvent", n)
			rawset(r, "_fired", {})
			r.Parent = remotes
			remoteCache[n] = r
		end
		return remoteCache[n]
	end)
	local PS = tree("src/StarterPlayer/StarterPlayerScripts", "PlayerScripts")
	if not opts.withUI then
		local ui = PS:FindFirstChild("UIController")
		if ui then
			ui.Parent = nil -- interface absente : mode dégradé (HUD prototype)
		end
	end
	rawset(PS, "_resolve", function(n)
		if n == "PlayerModule" then
			local pm = newInstance("ModuleScript", "PlayerModule")
			local controls = {
				enabled = true,
				Enable = function(c)
					c.enabled = true
				end,
				Disable = function(c)
					c.enabled = false
				end,
			}
			rawset(pm, "_value", {
				GetControls = function()
					return controls
				end,
			})
			rawset(pm, "_controlsState", controls)
			pm.Parent = PS
			return pm
		end
		return nil
	end)

	local Workspace = newInstance("Workspace", "Workspace")
	Workspace.Gravity = 196.2
	Workspace.FallenPartsDestroyHeight = -500
	local camera = newInstance("Camera", "Camera")
	camera.CFrame = CFrame.new(0, 10, 10)
	camera.ViewportSize = roblox.Vector2.new(1280, 720)
	camera.FieldOfView = 70
	Workspace.CurrentCamera = camera
	local ground = newInstance("Part", "Sol")
	ground.Material = Enum.Material.Snow
	ground.Size = Vector3.new(2048, 4, 2048) -- une Part a toujours une taille (lue par la caméra pour ignorer les obstacles fins)
	ground.Parent = Workspace
	local SLOPE = 0.3 -- y = SLOPE * z : descente vers -Z
	local rayCount = 0
	function Workspace:Raycast(origin, dir)
		rayCount += 1
		-- sol en pente infinie
		local o, d = origin, dir
		local denom = d.Y - SLOPE * d.Z
		if math.abs(denom) < 1e-9 then
			return nil
		end
		local t = (SLOPE * o.Z - o.Y) / denom
		if t < 0 or t > 1 then
			return nil
		end
		local p = o + d * t
		local n = Vector3.new(0, 1, -SLOPE).Unit
		return { Position = p, Normal = n, Instance = ground, Material = Enum.Material.Snow, Distance = (p - o).Magnitude }
	end
	function Workspace:Spherecast()
		return nil
	end

	local lp = newInstance("Player", "Testeur")
	lp.UserId = 1
	local playerGui = newInstance("PlayerGui", "PlayerGui")
	playerGui.Parent = lp
	PS.Parent = lp
	local Players = newInstance("Players", "Players")
	Players.LocalPlayer = lp
	function Players:GetPlayers()
		return { lp }
	end

	local function character()
		local char = newInstance("Model", "Testeur")
		local hum = newInstance("Humanoid", "Humanoid")
		hum.Health = 100
		hum.RigType = Enum.HumanoidRigType.R15
		hum.HipHeight = 2
		hum.FloorMaterial = Enum.Material.Snow
		hum.Parent = char
		local animator = newInstance("Animator", "Animator")
		animator.Parent = hum
		local root = newInstance("Part", "HumanoidRootPart")
		root.Size = Vector3.new(2, 2, 1)
		root.CFrame = CFrame.new(0, 3, 0)
		root.Position = root.CFrame.Position
		root.AssemblyMass = 10
		root.AssemblyLinearVelocity = Vector3.zero
		root.Parent = char
		if opts.r15 then
			-- les 15 Motor6D d'un R15 (noms d'AnimRig) : la liaison d'animation écrit leurs Transform
			for _, name in
				{
					"Root",
					"Waist",
					"Neck",
					"LeftShoulder",
					"LeftElbow",
					"LeftWrist",
					"RightShoulder",
					"RightElbow",
					"RightWrist",
					"LeftHip",
					"LeftKnee",
					"LeftAnkle",
					"RightHip",
					"RightKnee",
					"RightAnkle",
				}
			do
				local m = newInstance("Motor6D", name)
				m.Transform = CFrame.identity
				m.Parent = char
			end
		end
		char.Parent = Workspace
		return char, hum, root
	end

	local RunService = newInstance("RunService", "RunService")
	local renderSteps = {}
	function RunService:BindToRenderStep(_, _, fn)
		table.insert(renderSteps, fn)
	end
	function RunService:IsStudio()
		return true
	end
	local UIS = newInstance("UserInputService", "UserInputService")
	UIS.TouchEnabled = opts.touch == true -- opts.touch : appareil tactile (budget de glisse plafonné)
	UIS.KeyboardEnabled = true
	UIS.GamepadEnabled = false
	function UIS:GetFocusedTextBox()
		return nil
	end
	local keys = {}
	function UIS:IsKeyDown(k)
		return keys[k.Name] == true
	end
	function UIS:IsMouseButtonPressed()
		return false
	end
	-- manette (opts.pad) : dernière entrée utilisée, vibration enregistrée
	UIS.GamepadEnabled = opts.pad == true
	local lastInput = if opts.pad then Enum.UserInputType.Gamepad1 else Enum.UserInputType.Keyboard
	function UIS:GetLastInputType()
		return lastInput
	end
	function UIS:GetGamepadState()
		return {}
	end
	function UIS:IsGamepadButtonDown()
		return false
	end
	function UIS:GetConnectedGamepads()
		return if opts.pad then { Enum.UserInputType.Gamepad1 } else {}
	end
	local HapticService = newInstance("HapticService", "HapticService")
	local motors = { Large = 0, Small = 0, orders = 0, peak = 0 }
	function HapticService:IsVibrationSupported()
		return opts.pad == true
	end
	function HapticService:SetMotor(_pad, motor, value)
		motors[motor.Name] = value
		motors.orders += 1
		motors.peak = math.max(motors.peak, value)
	end
	local GuiService = newInstance("GuiService", "GuiService")
	GuiService.MenuIsOpen = false
	local SoundService = newInstance("SoundService", "SoundService")
	local CollectionService = newInstance("CollectionService", "CollectionService")
	local tagged = {}
	function CollectionService:GetTagged(tag)
		return tagged[tag] or {}
	end
	local tagSignals = {}
	function CollectionService:GetInstanceAddedSignal(tag)
		tagSignals["+" .. tag] = tagSignals["+" .. tag] or newSignal()
		return tagSignals["+" .. tag]
	end
	function CollectionService:GetInstanceRemovedSignal(tag)
		tagSignals["-" .. tag] = tagSignals["-" .. tag] or newSignal()
		return tagSignals["-" .. tag]
	end

	local services = {
		ReplicatedStorage = RS,
		Players = Players,
		RunService = RunService,
		Workspace = Workspace,
		UserInputService = UIS,
		StarterPlayer = newInstance("StarterPlayer", "StarterPlayer"),
		HapticService = HapticService,
		GuiService = GuiService,
		SoundService = SoundService,
		CollectionService = CollectionService,
	}
	local game = newInstance("DataModel", "game")
	function game:GetService(n)
		return assert(services[n], "service factice absent : " .. tostring(n))
	end

	local function fakeTypeof(v)
		if type(v) == "table" and rawget(v, "__fake") then
			return "Instance"
		end
		return typeof(v)
	end

	local RaycastParams = {
		new = function()
			return { FilterDescendantsInstances = {}, CollisionGroup = "Default" }
		end,
	}

	local function requireModule(m)
		if type(m) ~= "table" then
			error("require factice : " .. tostring(m))
		end
		if rawget(m, "_value") then
			return rawget(m, "_value")
		end
		local file = rawget(m, "_file")
		if not file then
			error("module sans fichier : " .. tostring(m.Name))
		end
		if loaded[file] == nil then
			local src = assert(sources[file], "source non lue : " .. file)
			local fenv = table.clone(env)
			fenv.script = m
			loaded[file] = luau.load(luau.compile(src), { debugName = file, environment = fenv })()
		end
		return loaded[file]
	end

	local Instance = {
		new = function(c)
			return newInstance(c)
		end,
	}
	local suspended = {}
	env = {
		game = game,
		workspace = Workspace,
		require = requireModule,
		typeof = fakeTypeof,
		Instance = Instance,
		RaycastParams = RaycastParams,
		warn = function(...)
			local parts = {}
			for _, v in { ... } do
				table.insert(parts, tostring(v))
			end
			table.insert(warnings, table.concat(parts, " "))
		end,
		print = function() end,
		task = {
			spawn = function(fn, ...)
				local co = coroutine.create(fn)
				local ok, err = coroutine.resume(co, ...)
				if not ok then
					error(err)
				end
			end,
			wait = function()
				if not coroutine.isyieldable() then
					error("task.wait hors d'une tâche : " .. debug.traceback())
				end
				table.insert(suspended, coroutine.running())
				coroutine.yield()
			end,
			defer = function(fn, ...)
				fn(...)
			end,
		},
		settings = function()
			return {}
		end,
		os = os,
		math = math,
		string = string,
		table = table,
		coroutine = coroutine,
		debug = debug,
		utf8 = utf8,
		bit32 = bit32,
		buffer = buffer,
		type = type,
		tostring = tostring,
		tonumber = tonumber,
		pairs = pairs,
		ipairs = ipairs,
		next = next,
		select = select,
		pcall = pcall,
		xpcall = xpcall,
		error = error,
		assert = assert,
		setmetatable = setmetatable,
		getmetatable = getmetatable,
		rawget = rawget,
		rawset = rawset,
		rawequal = rawequal,
		unpack = table.unpack,
	}
	for k, v in roblox do
		if env[k] == nil and k ~= "Instance" then
			env[k] = v
		end
	end

	local char, hum, root = character()
	if opts.attrs then
		for k, v in opts.attrs do
			lp:SetAttribute(k, v)
		end
	end
	lp.Character = char
	local glisseFolder = PS:FindFirstChild("Glisse")
	local scriptInst = newInstance("LocalScript", "GlisseClient")
	scriptInst.Parent = glisseFolder
	local src = fs.readFile("src/StarterPlayer/StarterPlayerScripts/Glisse/GlisseClient.client.luau")
	local fenv = table.clone(env)
	fenv.script = scriptInst
	local okBoot, errBoot = xpcall(luau.load(luau.compile(src), { debugName = "GlisseClient", environment = fenv }), debug.traceback)
	if not okBoot then
		error(errBoot, 0)
	end

	local w = {
		warnings = warnings,
		player = lp,
		char = char,
		hum = hum,
		root = root,
		remotes = remotes,
		PS = PS,
		tagged = tagged,
		Workspace = Workspace,
		character = character,
		motors = motors,
		keys = keys,
		all = allInstances,
		require = requireModule,
		RS = RS,
		RunService = RunService,
		UIS = UIS,
	}
	-- nombre de lancers de rayon depuis le démarrage
	function w.rays()
		return rayCount
	end
	function w.setLastInput(kind)
		lastInput = kind
		UIS.LastInputTypeChanged:Fire(kind)
	end
	-- somme des débits des émetteurs de particules en vie
	function w.particleRate()
		local total = 0
		for _, inst in allInstances do
			if inst.ClassName == "ParticleEmitter" and not rawget(inst, "_destroyed") and type(inst.Rate) == "number" then
				total += inst.Rate
			end
		end
		return total
	end
	function w.motor(name)
		for _, c in char._children do
			if c.ClassName == "Motor6D" and c.Name == name then
				return c
			end
		end
		return nil
	end
	-- Lune ne réplique rien : la position lue est celle écrite (CFrame -> Position)
	function w.frame(dt)
		dt = dt or 1 / 60
		root.Position = root.CFrame.Position
		RunService.PreSimulation:Fire(dt)
		root.Position = root.CFrame.Position
		for _, fn in renderSteps do
			fn(dt)
		end
		if w.endOfFrame then
			w.endOfFrame()
		end
		RunService.PostSimulation:Fire(dt)
	end
	function w.frames(n, dt)
		for _ = 1, n do
			w.frame(dt)
		end
	end
	function w.remote(name)
		return remotes:FindFirstChild(name)
	end
	function w.fired(name)
		return w.remote(name)._fired
	end
	function w.controls()
		return rawget(PS:FindFirstChild("PlayerModule"), "_controlsState")
	end
	function w.hudText(name)
		local gui = playerGui:FindFirstChild("GlisseHud")
		local function find(i)
			for _, c in i._children do
				if c.Name == name then
					return c
				end
				local f = find(c)
				if f then
					return f
				end
			end
			return nil
		end
		local el = gui and find(gui)
		return el and el.Text
	end
	return w
end

local function lastFired(w, name)
	local f = w.fired(name)
	local last = f[#f]
	return last and last[1]
end

-- Tests -----------------------------------------------------------------------------------------------------------
H.test("démarrage : aucune erreur, glisse installée, discipline envoyée, CFrame écrite à chaque image", function()
	local w = boot()
	H.eq(w.hum.PlatformStand, true, "PlatformStand")
	H.eq(lastFired(w, "GlisseSetDiscipline"), "ski", "discipline envoyée")
	local z0 = w.root.CFrame.Position.Z
	w.frames(120)
	H.ok(w.root.CFrame.Position.Z < z0 - 1, "le skieur descend la pente : " .. tostring(w.root.CFrame.Position))
	H.ok(w.root.AssemblyLinearVelocity.Magnitude > 1, "vitesse écrite")
	H.ok(w.root:FindFirstChild("GlisseAntiGrav") ~= nil, "force anti-gravité")
	H.eq(w.controls().enabled, false, "contrôles Roblox coupés en glisse")
	for _, msg in w.warnings do
		H.ok(not string.find(msg, "rror", 1, true), "avertissement : " .. msg)
	end
end)

H.test("remontée (OnLift) : plus aucune écriture de CFrame ni de force ; sortie : glisse reprise à la CFrame courante", function()
	local w = boot()
	w.frames(30)
	w.char:SetAttribute("OnLift", true)
	w.frame()
	H.eq(w.root:FindFirstChild("GlisseAntiGrav"), nil, "force retirée")
	local lift = CFrame.new(500, 200, 500)
	w.root.CFrame = lift -- LiftClient déplace le personnage
	w.frames(30)
	H.eq(w.root.CFrame, lift, "la glisse n'écrit plus la CFrame sur la remontée")
	w.char:SetAttribute("OnLift", nil)
	w.root.CFrame = CFrame.new(0, 3, -40) -- débarquement (pente)
	w.frames(2)
	H.ok(w.root:FindFirstChild("GlisseAntiGrav") ~= nil, "glisse réinstallée")
	H.eq(w.hum.PlatformStand, true)
	H.ok((w.root.CFrame.Position - Vector3.new(0, 3, -40)).Magnitude < 10, "reprise sur place, sans retour en arrière")
end)

H.test("fin de remontée directement en zone piétonne : marche rendue (contrôles, animation)", function()
	local w = boot()
	w.frames(10)
	w.char:SetAttribute("OnLift", true)
	w.frame()
	w.hum.PlatformStand = true -- LiftClient
	local box = setmetatable({}, getmetatable(w.root))
	rawset(box, "__fake", true)
	rawset(box, "ClassName", "Part")
	rawset(box, "_children", {})
	rawset(box, "_attrs", {})
	rawset(box, "_attrSignals", {})
	rawset(box, "_events", {})
	rawset(box, "CFrame", CFrame.new(0, 0, 0))
	rawset(box, "Size", Vector3.new(2000, 2000, 2000))
	w.tagged.NoGlide = { box }
	w.char:SetAttribute("OnLift", nil)
	w.frames(30)
	H.eq(w.hum.PlatformStand, false, "PlatformStand rendu")
	H.eq(w.controls().enabled, true, "contrôles Roblox rendus")
	H.eq(lastFired(w, "GlisseSetDiscipline"), "none", "à pied")
end)

H.test("zone piétonne : « Chausser » ne retire jamais les skis en silence ; ils se remettent en sortant", function()
	local w = boot()
	w.frames(10)
	local box = setmetatable({}, getmetatable(w.root))
	for k, v in { __fake = true, ClassName = "Part", _children = {}, _attrs = {}, _attrSignals = {}, _events = {}, CFrame = CFrame.new(0, 0, 0), Size = Vector3.new(2000, 2000, 2000) } do
		rawset(box, k, v)
	end
	w.tagged.NoGlide = { box }
	w.frames(30)
	H.eq(w.hum.PlatformStand, false, "à pied dans la zone")
	for _, d in w.player:FindFirstChild("PlayerGui"):FindFirstChild("GlisseHud"):GetDescendants() do
		if d.Name == "Chausser" then
			d.Activated:Fire()
		end
	end
	w.frames(5)
	H.eq(w.hum.PlatformStand, false, "toujours à pied dans la zone")
	w.tagged.NoGlide = {}
	w.frames(60)
	H.eq(w.hum.PlatformStand, true, "skis remis à la sortie")
end)

H.test("tactile : un doigt posé ailleurs qui traverse « Saut » ne saute pas ; le bouton suit son doigt", function()
	local w = boot({ touch = true })
	local UIS = w.UIS
	UIS.KeyboardEnabled = false
	w.frames(10)
	local runtime = w.require(w.PS:FindFirstChild("Glisse"):FindFirstChild("GlisseRuntime"))
	local jump
	for _, d in w.player:FindFirstChild("PlayerGui"):FindFirstChild("GlisseHud"):GetDescendants() do
		if d.Name == "Saut" then
			jump = d
		end
	end
	local held = function()
		w.frames(3)
		return runtime.getState().jumpCharge > 0
	end
	local sliding = { UserInputType = Enum.UserInputType.Touch, UserInputState = Enum.UserInputState.Change }
	jump.InputBegan:Fire(sliding)
	H.eq(held(), false, "doigt qui glisse dessus : ignoré")
	local finger = { UserInputType = Enum.UserInputType.Touch, UserInputState = Enum.UserInputState.Begin }
	jump.InputBegan:Fire(finger)
	H.eq(held(), true, "doigt posé : charge")
	UIS.InputEnded:Fire(sliding)
	H.eq(held(), true, "un autre doigt se lève : rien")
	UIS.InputEnded:Fire(finger)
	H.eq(held(), false, "doigt levé : relâché")
end)

H.test("verrou de départ (RaceLocked) : immobile, vitesse nulle ; relâché : la descente reprend aussitôt", function()
	local w = boot()
	w.frames(60)
	w.char:SetAttribute("RaceLocked", true)
	w.frame()
	local p = w.root.CFrame.Position
	w.frames(60)
	H.ok((w.root.CFrame.Position - p).Magnitude < 1e-3, "immobile")
	H.eq(w.root.AssemblyLinearVelocity.Magnitude, 0, "vitesse nulle")
	w.char:SetAttribute("RaceLocked", nil)
	w.frames(60)
	H.ok((w.root.CFrame.Position - p).Magnitude > 1, "reprise sans délai")
end)

H.test("refus de retour au départ : message localisé ; accusé : replacement au départ imposé", function()
	local w = boot()
	w.frames(10)
	local restart = w.remote("GlisseRestart")
	local n0 = #restart._fired
	-- R : touche simulée par l'action du HUD (bouton Recommencer)
	local gui = w.player:FindFirstChild("PlayerGui"):FindFirstChild("GlisseHud")
	local btn
	for _, d in gui:GetDescendants() do
		if d.Name == "Recommencer" then
			btn = d
		end
	end
	H.ok(btn ~= nil, "bouton Recommencer")
	btn.Activated:Fire()
	H.eq(#restart._fired, n0 + 1, "demande envoyée")
	w.remote("GlisseRestartDenied").OnClientEvent:Fire("cooldown", 4)
	w.frames(20)
	local toast = w.hudText("Message")
	H.ok(toast ~= nil and string.find(toast, "4", 1, true) ~= nil, "message avec le délai : " .. tostring(toast))
	btn.Activated:Fire()
	H.eq(#restart._fired, n0 + 1, "pas de renvoi pendant le délai annoncé")
	local start = CFrame.lookAt(Vector3.new(10, 30, 100), Vector3.new(10, 30, 50))
	w.remote("GlisseRestartOk").OnClientEvent:Fire(start)
	w.frame()
	H.ok((w.root.CFrame.Position - Vector3.new(10, 30, 100)).Magnitude < 8, "placé au départ : " .. tostring(w.root.CFrame.Position))
end)

H.test("PositionCorrected (placement serveur) : état repris à la nouvelle position, jamais annulé", function()
	local w = boot()
	w.frames(30)
	local dest = CFrame.lookAt(Vector3.new(-200, 80, 300), Vector3.new(-200, 80, 250))
	w.root.CFrame = dest
	w.remote("PositionCorrected").OnClientEvent:Fire(dest, "server")
	w.frames(5)
	H.ok((w.root.CFrame.Position - dest.Position).Magnitude < 10, "reste au point imposé : " .. tostring(w.root.CFrame.Position))
end)

H.test("déplacement serveur sans message (CFrame posée) : adopté à l'image suivante", function()
	local w = boot()
	w.frames(30)
	w.root.CFrame = CFrame.new(300, 100, 300)
	w.frames(3)
	H.ok((w.root.CFrame.Position - Vector3.new(300, 100, 300)).Magnitude < 10, "adopté : " .. tostring(w.root.CFrame.Position))
end)

H.test("menu ouvert (Ski_MenuOpen) : freinage doux, aucune chute ; fermé : relâché", function()
	local w = boot()
	w.frames(240)
	local v0 = w.root.AssemblyLinearVelocity.Magnitude
	w.player:SetAttribute("Ski_MenuOpen", true)
	w.frames(600)
	local v1 = w.root.AssemblyLinearVelocity.Magnitude
	H.ok(v1 < v0, string.format("ralenti : %.1f -> %.1f", v0, v1))
	H.ok(w.char:GetAttribute("GlisseState") ~= 2, "pas de chute")
	w.player:SetAttribute("Ski_MenuOpen", nil)
end)

H.test("réglages Ski_* : discipline et assistance appliquées en direct", function()
	local w = boot({ attrs = { Ski_Assist = "strong" } })
	w.frames(5)
	w.player:SetAttribute("Ski_Discipline", "snowboard")
	w.frames(5)
	H.eq(lastFired(w, "GlisseSetDiscipline"), "snowboard", "discipline du menu appliquée")
	w.player:SetAttribute("Ski_Assist", "off")
	w.frames(600)
	H.ok(w.root.AssemblyLinearVelocity.Magnitude > 0, "glisse active")
end)

H.test("G / bouton : à pied puis rechaussé ; nouveau personnage : glisse réinstallée sans erreur", function()
	local w = boot()
	w.frames(10)
	local gui = w.player:FindFirstChild("PlayerGui"):FindFirstChild("GlisseHud")
	local ride
	for _, d in gui:GetDescendants() do
		if d.Name == "Chausser" then
			ride = d
		end
	end
	ride.Activated:Fire()
	w.frame()
	H.eq(w.hum.PlatformStand, false, "à pied")
	H.eq(lastFired(w, "GlisseSetDiscipline"), "none")
	ride.Activated:Fire()
	w.frame()
	H.eq(w.hum.PlatformStand, true, "rechaussé")
	-- réapparition
	local char2, hum2 = w.character()
	w.player.Character = char2
	w.player.CharacterAdded:Fire(char2)
	w.frames(10)
	H.eq(hum2.PlatformStand, true, "nouveau personnage en glisse")
end)

H.test("mise en page appliquée (800×360) : message sous la bande des indices, panneau sous les boutons d'Interface", function()
	local w = boot()
	w.frames(5)
	local gui = w.player:FindFirstChild("PlayerGui"):FindFirstChild("GlisseHud")
	local toast, panel
	for _, d in gui:GetDescendants() do
		if d.Name == "Message" then
			toast = d
		elseif d.Name == "Actions" then
			panel = d
		end
	end
	H.ok(toast and toast.Position.Y.Offset >= 150, "message sous y 150 : " .. tostring(toast and toast.Position))
	H.ok(panel and panel.Position.Y.Offset >= 124, "panneau sous Ski_TopRightInset : " .. tostring(panel and panel.Position))
end)

-- Câblage par exécution : le vrai client, les vrais modules (GlisseAnimator, AnimBinding, AnimHandoff, GlisseEffects,
-- GlisseFeedback), de faux Motor6D, de faux émetteurs et un faux HapticService. Remplace les contrôles « sur le texte ».
local function animBinding(w)
	return w.require(w.PS:FindFirstChild("Anim"):FindFirstChild("AnimBinding"))
end
local function identity(cf): boolean
	return cf == CFrame.identity
end

H.test("câblage réel : la liaison d'animation écrit les Motor6D du R15 à chaque image de glisse", function()
	local w = boot({ r15 = true })
	w.frames(90)
	H.ok(not identity(w.motor("LeftKnee").Transform), "genou gauche piloté par la liaison (jambes posées sur la pente)")
	H.ok(not identity(w.motor("RightHip").Transform), "hanche droite pilotée")
	local a = w.motor("LeftHip").Transform
	w.keys.D = true
	w.frames(40)
	H.ok(w.motor("LeftHip").Transform ~= a, "la pose suit le virage (carre, inclinaison)")
	H.eq(w.char:GetAttribute("SkiAnimTakeover"), true, "prise en charge des Motor6D déclarée pendant la glisse")
end)

H.test("câblage réel : un seul écrivain par image (AnimBinding + AnimHandoff), reprise par l'autre système dès que la glisse s'arrête", function()
	local w = boot({ r15 = true })
	local Binding = animBinding(w)
	local foot = Binding.new(w.char, "foot")
	H.ok(foot ~= nil, "liaison à pied créée sur le même personnage")
	local Kit = w.require(w.RS:FindFirstChild("Shared"):FindFirstChild("AnimKit"))
	local pose = Kit.newPose()
	for j = 1, 15 do
		pose.has[j] = true
		pose.q[(j - 1) * 4 + 4] = 1
	end
	-- pendant la glisse : écriture d'un système moins prioritaire dans la même image -> refusée, moteurs intacts
	local refused, same = 0, 0
	w.endOfFrame = function()
		local before = w.motor("LeftKnee").Transform
		if not foot:write(pose) then
			refused += 1
		end
		if w.motor("LeftKnee").Transform == before then
			same += 1
		end
	end
	w.frames(30)
	H.eq(refused, 30, "écritures concurrentes refusées dans l'image de la glisse")
	H.eq(same, 30, "moteurs laissés à la glisse")
	-- la glisse s'arrête (remontée) : le compteur d'images avance, l'autre système reprend la main sans attendre
	w.char:SetAttribute("OnLift", true)
	w.endOfFrame = nil
	w.frames(3)
	H.eq(foot:write(pose), true, "à pied reprend après deux images sans écriture de la glisse (compteur d'images vivant)")
	w.frames(40)
	foot:write(pose)
end)

H.test("câblage réel : vibration envoyée à la manette en virage, à cadence bornée, coupée à la sortie de la glisse", function()
	local w = boot({ pad = true, r15 = true })
	w.frames(120)
	w.keys.D = true
	w.frames(90)
	H.ok(w.motors.peak > 0.02, "petit moteur en virage carvé : " .. w.motors.peak)
	H.ok(w.motors.peak <= 1, "ordre borné")
	H.ok(w.motors.Small > 0, "moteur encore en marche pendant le virage")
	-- 210 images à 60 i/s = 3,5 s ; qualité par défaut 3 : 30 ordres/s au plus, deux moteurs par ordre
	H.ok(w.motors.orders <= 2 * (30 * 3.5 + 2), "cadence des ordres : " .. w.motors.orders)
	w.char:SetAttribute("OnLift", true) -- sortie de la glisse (remontée) : unmountRide
	w.frame()
	H.eq(w.motors.Large, 0, "grand moteur arrêté")
	H.eq(w.motors.Small, 0, "petit moteur arrêté")
end)

H.test("câblage réel : aucune vibration si la manette n'est pas la dernière entrée, ni secousses coupées", function()
	local w = boot({ pad = true })
	w.setLastInput(Enum.UserInputType.Keyboard)
	w.frames(120)
	w.keys.D = true
	w.frames(90)
	H.eq(w.motors.peak, 0, "clavier utilisé : manette posée muette")
	w.setLastInput(Enum.UserInputType.Gamepad1)
	w.frames(30)
	H.ok(w.motors.peak > 0, "manette reprise : vibration")
	local w2 = boot({ pad = true, attrs = { Ski_CameraShake = false } })
	w2.frames(120)
	w2.keys.D = true
	w2.frames(90)
	H.eq(w2.motors.peak, 0, "secousses coupées (accessibilité) : pas de vibration")
end)

H.test("câblage réel : débit des gerbes sous le plafond du budget, relu quand la qualité change", function()
	local Budget = require("../src/ReplicatedStorage/Config/PerfBudget")
	local function worst(w, n)
		local m = 0
		for _ = 1, n do
			w.frame()
			m = math.max(m, w.particleRate())
		end
		return m
	end
	local w = boot({ attrs = { Ski_Quality = 1 } })
	w.frames(240)
	w.keys.D = true
	local low = worst(w, 60)
	H.ok(low > 10, "la gerbe est bien émise : " .. low)
	H.ok(low <= Budget.Glisse[1].maxRate + 1e-6, string.format("qualité 1 : %.1f particules/s pour un plafond de %d", low, Budget.Glisse[1].maxRate))
	-- même manœuvre en qualité 4 : le débit dépasse le plafond de la qualité 1 (le test voit bien le plafond agir)
	local w4 = boot({ attrs = { Ski_Quality = 4 } })
	w4.frames(240)
	w4.keys.D = true
	local high = worst(w4, 60)
	H.ok(high > Budget.Glisse[1].maxRate, "qualité 4 : débit libre " .. high)
	H.ok(high <= Budget.Glisse[4].maxRate + 1e-6, "qualité 4 sous son plafond")
	-- changement en cours de descente : le budget en cache est relu
	local w5 = boot({ attrs = { Ski_Quality = 4 } })
	w5.frames(240)
	w5.player:SetAttribute("Ski_Quality", 1)
	w5.keys.D = true
	local after = worst(w5, 60)
	H.ok(after > 10, "gerbe émise après le changement : " .. after)
	H.ok(after <= Budget.Glisse[1].maxRate + 1e-6, "après passage en qualité 1 : " .. after)
end)

H.test("câblage réel : boucles sonores plafonnées par le budget (GlisseAudio.shape posé par le client)", function()
	local Budget = require("../src/ReplicatedStorage/Config/PerfBudget")
	local function loops(q: number): number
		local w = boot({ attrs = { Ski_Quality = q } })
		w.frames(200)
		w.keys.D = true
		w.frames(45) -- virage carvé à pleine vitesse, fondus terminés (0,75 s)
		local n = 0
		for _, inst in w.all do
			if inst.ClassName == "Sound" and not rawget(inst, "_destroyed") and inst.Looped and type(inst.Volume) == "number" and inst.Volume > 0.02 then
				n += 1
			end
		end
		return n
	end
	local low, high = loops(1), loops(4)
	H.ok(high > Budget.Glisse[1].maxLoops, "qualité 4 : la manœuvre fait entendre plus de boucles que le plafond de la qualité 1 (" .. high .. ")")
	H.ok(low <= Budget.Glisse[1].maxLoops, "qualité 1 : " .. low .. " boucles pour un plafond de " .. Budget.Glisse[1].maxLoops)
end)

-- Contre-revue du tour 2 (QA) : ce que les tests de câblage ci-dessus ne voyaient pas (mutations non détectées).
local function raysPerFrame(o): number
	local w = boot(o)
	w.frames(120)
	local a = w.rays()
	w.frames(120)
	return (w.rays() - a) / 120
end

H.test("câblage réel : appareil tactile -> budget 1 quelle que soit la qualité choisie, aucun rayon d'animation (pieds, lèvre)", function()
	local q1 = raysPerFrame({ r15 = true, attrs = { Ski_Quality = 1 } })
	local q4 = raysPerFrame({ r15 = true, attrs = { Ski_Quality = 4 } })
	local touch4 = raysPerFrame({ r15 = true, touch = true, attrs = { Ski_Quality = 4 } })
	local touchDefault = raysPerFrame({ r15 = true, touch = true })
	-- pieds : 6 rayons + 1 sous le skieur par image ; lèvre : 16 rayons toutes les 0,1 s (> 1 par image en moyenne). Si la
	-- qualité 1 cherchait aussi la lèvre, l'écart tomberait à 7.
	H.ok(q4 >= q1 + 7.5, string.format("qualité 4 : rayons de pieds ET de lèvre lancés, aucun en qualité 1 (%.1f par image contre %.1f)", q4, q1))
	H.eq(touch4, q1, "tactile, qualité 4 demandée : mêmes rayons qu'en qualité 1")
	H.eq(touchDefault, q1, "tactile, qualité par défaut : mêmes rayons qu'en qualité 1")
	-- 6 rayons de pieds + 1 sous le skieur par image, recherche de lèvre 10 fois par seconde : pas plus de 10 par image en plus
	H.ok(q4 - q1 <= 10, string.format("qualité 4 : %.1f rayons d'animation par image", q4 - q1))
end)

local function vibrating(o)
	o = o or {}
	o.pad = true
	local w = boot(o)
	w.frames(120)
	w.keys.D = true
	w.frames(90)
	return w
end
local function silent(w, what: string)
	H.eq(w.motors.Large, 0, what .. " : grand moteur arrêté")
	H.eq(w.motors.Small, 0, what .. " : petit moteur arrêté")
	w.motors.peak = 0
	w.frames(60)
	H.eq(w.motors.peak, 0, what .. " : aucun ordre non nul ensuite")
end

H.test("câblage réel : vibration coupée à la mort, au verrou de départ, à pied et quand la réduction d'effets est activée", function()
	local w = vibrating()
	H.ok(w.motors.Small > 0, "moteur en marche avant la mort : " .. w.motors.Small)
	w.hum.Health = 0
	w.frame()
	silent(w, "mort")

	w = vibrating()
	H.ok(w.motors.Small > 0, "moteur en marche avant le verrou")
	w.char:SetAttribute("RaceLocked", true)
	w.frames(2)
	silent(w, "verrou de départ")

	w = vibrating()
	H.ok(w.motors.Small > 0, "moteur en marche avant de déchausser")
	for _, d in w.player:FindFirstChild("PlayerGui"):FindFirstChild("GlisseHud"):GetDescendants() do
		if d.Name == "Chausser" then
			d.Activated:Fire()
		end
	end
	w.frame()
	H.eq(w.hum.PlatformStand, false, "à pied")
	silent(w, "à pied")

	w = vibrating()
	H.ok(w.motors.Small > 0, "moteur en marche avant la réduction d'effets")
	w.player:SetAttribute("Ski_ReduceEffects", true)
	w.frames(6) -- un ordre zéro à l'échéance suivante (30 ordres/s)
	silent(w, "réduction d'effets activée en cours de virage")

	local w2 = vibrating({ attrs = { Ski_ReduceEffects = true } })
	H.eq(w2.motors.peak, 0, "réduction d'effets au démarrage : aucune vibration")
	local w3 = vibrating({ attrs = { Ski_ReduceCameraMotion = true } })
	H.eq(w3.motors.peak, 0, "mouvements de caméra réduits (secousses coupées) : aucune vibration")
end)

H.test("câblage réel : une réception fait vibrer le grand moteur, puis il s'éteint seul", function()
	local w = boot({ pad = true, r15 = true })
	w.frames(200)
	w.keys.Space = true
	w.frames(20)
	w.keys.Space = false
	local peak = 0
	for _ = 1, 120 do
		w.frame()
		peak = math.max(peak, w.motors.Large)
	end
	H.ok(peak > 0.05, "choc de réception sur le grand moteur : " .. peak)
	w.frames(60)
	H.eq(w.motors.Large, 0, "grand moteur éteint une seconde après la réception")
end)

H.test("personnage sans Motor6D « Root » (R6, rig incomplet) : l'inclinaison du corps et la cadence de la recherche de lèvre doivent tenir", function()
	-- GlisseAnimator.luau:65-67 : sans moteur Root, le rig est reconstruit à chaque appel de _rig (deux fois par image) ; la
	-- mémoire de liaison (rig.link, GlisseAnimator.luau:82-88) repart donc de zéro à chaque image : l'inclinaison visuelle
	-- reste à bankSlew × dt (4,3°) et la recherche de lèvre (lipClock remis à 0) lance ses 16 rayons à chaque image.
	local slope = Vector3.new(0, 1, -0.3).Unit
	local function turn(o): (number, number)
		local w = boot(o)
		w.frames(150)
		w.keys.D = true
		local lean, r0 = 0, w.rays()
		for _ = 1, 90 do
			w.frame()
			lean = math.max(lean, math.deg(math.acos(math.clamp(w.root.CFrame.UpVector:Dot(slope), -1, 1))))
		end
		return lean, (w.rays() - r0) / 90
	end
	local leanR15, raysR15 = turn({ r15 = true, attrs = { Ski_Quality = 4 } })
	local lean, rays = turn({ attrs = { Ski_Quality = 4 } })
	H.ok(leanR15 > 30, "R15 : le corps s'incline en virage (" .. leanR15 .. "°)")
	H.ok(lean > 0.7 * leanR15 and rays <= raysR15 + 1, string.format("sans moteur Root : inclinaison %.1f° (R15 : %.1f°), %.1f rayons par image (R15 : %.1f)", lean, leanR15, rays, raysR15))
end)

H.test("téléphone : chute de haut = un HapticEffect joué ; clavier, manette ou secousses coupées = aucun", function()
	local function effectsAfterDrop(opts, input)
		local w = boot(opts)
		w.setLastInput(input)
		w.frames(30)
		local dest = w.root.CFrame + Vector3.new(0, 60, 0)
		w.root.CFrame = dest
		w.remote("PositionCorrected").OnClientEvent:Fire(dest, "server")
		w.frames(240)
		local n = 0
		for _, inst in w.all do
			if inst.ClassName == "HapticEffect" and inst.IsPlaying then
				n += 1
			end
		end
		return n
	end
	H.eq(effectsAfterDrop({}, Enum.UserInputType.Touch), 1)
	H.eq(effectsAfterDrop({}, Enum.UserInputType.Keyboard), 0)
	H.eq(effectsAfterDrop({ pad = true }, Enum.UserInputType.Gamepad1), 0)
	H.eq(effectsAfterDrop({ attrs = { Ski_CameraShake = false } }, Enum.UserInputType.Touch), 0)
end)

H.finish("glisse_client_start")
