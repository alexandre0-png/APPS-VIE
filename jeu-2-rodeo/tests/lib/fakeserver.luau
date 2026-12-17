--!nocheck
-- Faux runtime Roblox REUTILISABLE (copie du banc de tests/runtime.luau, sous forme de fabrique) : chaque appel a
-- FakeServer.new(opts) cree un monde neuf (horloge, DataStore, MemoryStore, joueurs) et execute le VRAI script serveur.
-- opts.zooPaused (defaut true), opts.tutorial (defaut false), opts.beforeBoot(world) : patch de modules avant le demarrage.
-- Ajouts par rapport a runtime.luau : Player:Kick (enregistre), MarketplaceService (ProcessReceipt lisible), world.module.
-- Ce fichier n'est pas un test (tools/run_tests.sh ne lance que tests/*.luau).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local FakeServer = {}

function FakeServer.new(opts)
	opts = opts or {}
	local ROOT = "src/"
	-- HORLOGE ET ORDONNANCEUR VIRTUELS ---------------------------------------------------------------------------

	local now = 0
	local sleepers = {} -- { wake, thread }
	local warnings = {}
	local prints = {}

	local function resume(thread, ...)
		local ok, err = coroutine.resume(thread, ...)
		if not ok then
			table.insert(warnings, "ERREUR THREAD: " .. tostring(err))
			print("ERREUR THREAD: " .. tostring(err))
		end
	end

	local task = {}
	function task.spawn(f, ...)
		local thread = type(f) == "thread" and f or coroutine.create(f)
		resume(thread, ...)
		return thread
	end
	function task.defer(f, ...)
		return task.spawn(f, ...)
	end
	function task.wait(t)
		t = t or 0.016
		table.insert(sleepers, { wake = now + t, thread = coroutine.running() })
		coroutine.yield()
		return t
	end
	function task.delay(t, f, ...)
		local args = { ... }
		return task.spawn(function()
			task.wait(t)
			f(table.unpack(args))
		end)
	end

	-- SIGNAUX --------------------------------------------------------------------------------------------------

	local function newSignal()
		local s = { handlers = {} }
		function s:Connect(fn)
			table.insert(self.handlers, fn)
			return { Disconnect = function() end }
		end
		function s:Fire(...)
			for _, h in ipairs(self.handlers) do
				task.spawn(h, ...)
			end
		end
		return s
	end

	-- FAUX INSTANCES ------------------------------------------------------------------------------------------

	local Inst = {}
	local methods = {}
	-- compteurs de cout (tests/fluidite.luau) : creations / destructions d'instances, PivotTo (animaux sauvages a part),
	-- ecritures d'attributs et de CFrame ; le faux runtime ne replique rien, ce sont des mesures d'ecritures cote serveur
	local counters = { NewBy = {}, New = 0, Destroy = 0, Pivot = 0, PivotWild = 0, Attr = 0, AttrBy = {}, CFrame = 0 }

	local function isInst(v)
		return type(v) == "table" and rawget(v, "__inst") == true
	end

	local function detach(self)
		local parent = rawget(self, "_parent")
		if parent then
			local kids = rawget(parent, "_children")
			local i = table.find(kids, self)
			if i then
				table.remove(kids, i)
			end
		end
		rawset(self, "_parent", nil)
	end

	local function destroyTree(self)
		rawset(self, "_destroyed", true)
		for _, c in ipairs(table.clone(rawget(self, "_children"))) do
			destroyTree(c)
		end
	end

	methods.Destroy = function(self)
		counters.Destroy += 1
		detach(self)
		destroyTree(self)
	end
	methods.FindFirstChild = function(self, name, recursive)
		for _, c in ipairs(rawget(self, "_children")) do
			if rawget(c, "_props").Name == name then
				return c
			end
		end
		if recursive then
			for _, c in ipairs(rawget(self, "_children")) do
				local found = methods.FindFirstChild(c, name, true)
				if found then
					return found
				end
			end
		end
		return nil
	end
	methods.ClearAllChildren = function(self)
		for _, c in ipairs(table.clone(rawget(self, "_children"))) do
			methods.Destroy(c)
		end
	end
	methods.GetPropertyChangedSignal = function()
		return newSignal() -- les proprietes ne declenchent rien dans ce faux (suffisant pour les tests)
	end
	methods.IsFocused = function()
		return false
	end
	methods.WaitForChild = function(self, name, timeout)
		local c = methods.FindFirstChild(self, name)
		if c then
			return c
		end
		local deadline = now + (timeout or 5)
		while now < deadline do
			task.wait(0.05)
			c = methods.FindFirstChild(self, name)
			if c then
				return c
			end
		end
		return nil
	end
	methods.FindFirstChildOfClass = function(self, class)
		for _, c in ipairs(rawget(self, "_children")) do
			if rawget(c, "ClassName") == class then
				return c
			end
		end
		return nil
	end
	methods.GetChildren = function(self)
		return table.clone(rawget(self, "_children"))
	end
	methods.GetDescendants = function(self)
		local out = {}
		local function walk(n)
			for _, c in ipairs(rawget(n, "_children")) do
				table.insert(out, c)
				walk(c)
			end
		end
		walk(self)
		return out
	end
	methods.SetAttribute = function(self, k, v)
		counters.Attr += 1
		counters.AttrBy[k] = (counters.AttrBy[k] or 0) + 1
		rawget(self, "_attrs")[k] = v
	end
	methods.GetAttribute = function(self, k)
		return rawget(self, "_attrs")[k]
	end
	methods.PivotTo = function(self, cf)
		counters.Pivot += 1
		local attrs = rawget(self, "_attrs")
		if attrs.AnimalName ~= nil and attrs.WRMount ~= true and rawget(self, "_parent") ~= nil then
			counters.PivotWild += 1
		end
		rawget(self, "_props").__pivot = cf
	end
	methods.GetPivot = function(self)
		return rawget(self, "_props").__pivot or roblox.CFrame.new(0, 0, 0)
	end
	methods.Clone = function(self)
		local copy = Inst.new(rawget(self, "ClassName"))
		for k, v in pairs(rawget(self, "_props")) do
			rawget(copy, "_props")[k] = v
		end
		for k, v in pairs(rawget(self, "_attrs")) do
			rawget(copy, "_attrs")[k] = v
		end
		for _, c in ipairs(rawget(self, "_children")) do
			local child = methods.Clone(c)
			child.Parent = copy
		end
		return copy
	end
	methods.IsA = function(self, class)
		local c = rawget(self, "ClassName")
		local gui = { Frame = true, TextLabel = true, TextButton = true, ScrollingFrame = true, ImageLabel = true }
		return c == class
			or (class == "BasePart" and (c == "Part" or c == "WedgePart"))
			or (class == "GuiObject" and gui[c] == true)
			or class == "Instance"
	end

	local LAZY_SIGNALS = {
		PromptProductPurchaseFinished = true, -- MarketplaceService (tests/revivecomplet.luau : fenetre d'achat fermee)
		MouseButton1Click = true,
		InputBegan = true,
		InputEnded = true,
		InputChanged = true,
		TouchStarted = true,
		TouchMoved = true,
		TouchEnded = true,
		Activated = true,
		Ended = true,
		Changed = true,
		DescendantAdded = true,
		DescendantRemoving = true,
	}
	local instMeta = {}
	instMeta.__index = function(self, k)
		local m = methods[k]
		if m then
			return m
		end
		if k == "Parent" then
			return rawget(self, "_parent")
		end
		if k == "ClassName" then
			return rawget(self, "ClassName")
		end
		local props = rawget(self, "_props")
		if props[k] ~= nil then
			return props[k]
		end
		if k == "Position" and props.CFrame ~= nil then
			return props.CFrame.Position
		end
		local ext = rawget(self, "_ext")
		if ext and ext[k] ~= nil then
			return ext[k]
		end
		if LAZY_SIGNALS[k] then
			local signals = rawget(self, "_signals")
			if not signals then
				signals = {}
				rawset(self, "_signals", signals)
			end
			signals[k] = signals[k] or newSignal()
			return signals[k]
		end
		return methods.FindFirstChild(self, k)
	end
	instMeta.__newindex = function(self, k, v)
		if k == "Parent" then
			detach(self)
			if v ~= nil then
				rawset(self, "_parent", v)
				table.insert(rawget(v, "_children"), self)
			end
			return
		end
		if k == "CFrame" then
			counters.CFrame += 1
		end
		rawget(self, "_props")[k] = v
	end

	function Inst.new(class)
		counters.New += 1
		counters.NewBy[class] = (counters.NewBy[class] or 0) + 1
		local self = setmetatable({
			__inst = true,
			ClassName = class,
			_props = { Name = class, ZIndex = 1, AbsoluteSize = roblox.Vector2.new(800, 600), FieldOfView = 70 },
			_children = {},
			_attrs = {},
			_parent = nil,
		}, instMeta)
		if class == "RemoteEvent" then
			local serverSignal = newSignal()
			rawset(self, "_ext", {
				OnServerEvent = serverSignal,
				OnClientEvent = newSignal(),
				FireClient = function(_, player, ...)
					local log = rawget(self, "_fired")
					table.insert(log, { player, ... })
				end,
				FireServer = function(_, ...)
					table.insert(rawget(self, "_firedServer"), { ... })
				end,
			})
			rawset(self, "_fired", {})
			rawset(self, "_firedServer", {})
		end
		return self
	end

	-- GRAPHE DE SERVICES ---------------------------------------------------------------------------------------

	local services = {}
	local memState = { broken = false } -- panne simulee du MemoryStore (verrou de session)
	local game = Inst.new("DataModel")
	rawset(rawget(game, "_props") or {}, "JobId", "test-job") -- identifiant de serveur (verrou de session)
	local workspace = Inst.new("Workspace")
	workspace.Name = "Workspace"
	workspace.Raycast = function()
		return nil
	end -- sans collision dans le banc d'essai : pas de sol trouve
	workspace.CurrentCamera = Inst.new("Camera")

	local Players = Inst.new("Players")
	Players.Name = "Players"
	local playerAdded, playerRemoving = newSignal(), newSignal()
	local playerList = {}
	rawset(Players, "_ext", {
		PlayerAdded = playerAdded,
		PlayerRemoving = playerRemoving,
		GetPlayers = function()
			return table.clone(playerList)
		end,
	})

	local renderSteps = {}
	local Heartbeat = newSignal()
	local RunService = Inst.new("RunService")
	local studioFlag = nil -- RunService:IsStudio() : nil = methode absente (comportement historique du faux), true / false sinon
	rawset(RunService, "_ext", {
		Heartbeat = Heartbeat,
		IsStudio = function()
			if studioFlag == nil then
				error("IsStudio absent du faux runtime")
			end
			return studioFlag
		end,
		BindToRenderStep = function(_, name, _, fn)
			renderSteps[name] = fn
		end,
	})

	local ReplicatedStorage = Inst.new("ReplicatedStorage")
	ReplicatedStorage.Name = "ReplicatedStorage"
	local ServerScriptService = Inst.new("ServerScriptService")
	ServerScriptService.Name = "ServerScriptService"

	-- DataStore en memoire (peut etre mis en panne pour tester l'echec de sauvegarde)
	local dsData = {}
	local dsFail = false
	local dsFailName = nil -- panne limitee a un seul store (profil seul en echec, zoo lisible)
	local dsWrites = 0
	local dsDenied = false -- Studio sans acces API : toute lecture / ecriture leve StudioAccessToApisNotAllowed
	local dsWriteAttempts = 0 -- appels UpdateAsync / SetAsync, REUSSIS OU NON (le mode temporaire doit rester a zero)
	local dsAttemptKeys = {} -- cles visees par ces appels (d'anciens joueurs du banc peuvent encore sauvegarder)
	local DataStoreService = Inst.new("DataStoreService")
	rawset(DataStoreService, "_ext", {
		GetDataStore = function(_, name)
			dsData[name] = dsData[name] or {}
			local t = dsData[name]
			return {
				SetAsync = function(_, key)
					dsWriteAttempts += 1
					dsAttemptKeys[tostring(key)] = true
					error("SetAsync inattendu dans le faux runtime")
				end,
				GetAsync = function(_, key)
					if dsDenied then
						error(
							"StudioAccessToApisNotAllowed: Studio access to APIs is not allowed. API: GetAsync, Data Store: "
								.. name
						)
					end
					if dsFail or dsFailName == name then
						error("DataStore panne simulee")
					end
					return t[key] and table.clone(t[key]) or nil
				end,
				UpdateAsync = function(_, key, fn)
					dsWriteAttempts += 1
					dsAttemptKeys[tostring(key)] = true
					if dsDenied then
						error("StudioAccessToApisNotAllowed: Studio access to APIs is not allowed. API: UpdateAsync")
					end
					if dsFail then
						error("DataStore panne simulee")
					end
					local new = fn(t[key])
					if new ~= nil then
						t[key] = new
						dsWrites += 1
					end
				end,
			}
		end,
	})

	local closeFns = {}
	services = {
		Players = Players,
		RunService = RunService,
		ReplicatedStorage = ReplicatedStorage,
		ServerScriptService = ServerScriptService,
		DataStoreService = DataStoreService,
		Workspace = workspace,
		UserInputService = Inst.new("UserInputService"),
		SoundService = Inst.new("SoundService"),
		Lighting = Inst.new("Lighting"),
		InsertService = (function()
			local t = Inst.new("InsertService")
			-- hors Studio, les assets ne se chargent pas : le jeu doit garder ses formes provisoires
			rawset(t, "_ext", {
				LoadAsset = function()
					error("assets indisponibles dans le faux runtime")
				end,
			})
			return t
		end)(),
		TextService = (function()
			local t = Inst.new("TextService")
			-- filtre factice : laisse passer le texte tel quel
			rawset(t, "_ext", {
				FilterStringAsync = function(_, text)
					return {
						GetNonChatStringForBroadcastAsync = function()
							return text
						end,
					}
				end,
			})
			return t
		end)(),
		MemoryStoreService = (function()
			local m = Inst.new("MemoryStoreService")
			rawset(m, "_ext", {
				GetHashMap = function()
					local data = {}
					return {
						UpdateAsync = function(_, key, transform)
							if memState.broken then
								error("MemoryStore 500 (panne simulee)")
							end
							local new = transform(data[key])
							if new ~= nil then
								data[key] = new
							end
							return new
						end,
						GetAsync = function(_, key)
							if memState.broken then
								error("MemoryStore 500 (panne simulee)")
							end
							return data[key]
						end,
						RemoveAsync = function(_, key)
							if memState.broken then
								error("MemoryStore 500 (panne simulee)")
							end
							data[key] = nil
						end,
					}
				end,
			})
			return m
		end)(),
		Debris = (function()
			local d = Inst.new("Debris")
			rawset(d, "_ext", { AddItem = function() end }) -- le faux ne nettoie rien : les tests n'en dependent pas
			return d
		end)(),
		CollectionService = (function()
			local c = Inst.new("CollectionService")
			rawset(c, "_ext", {
				AddTag = function() end,
				HasTag = function()
					return false
				end,
				GetTagged = function()
					return {}
				end,
			})
			return c
		end)(),
		TweenService = (function()
			local t = Inst.new("TweenService")
			rawset(t, "_ext", {
				Create = function()
					return { Play = function() end }
				end,
			})
			return t
		end)(),
	}
	rawset(game, "_ext", {
		GetService = function(_, name)
			local s = services[name]
			if not s then
				error("service inconnu dans le faux runtime : " .. tostring(name))
			end
			return s
		end,
		BindToClose = function(_, fn)
			table.insert(closeFns, fn)
		end,
	})
	rawset(workspace, "_ext", nil)

	-- CHARGEMENT DES SOURCES DEPUIS LE SYSTEME DE FICHIERS (miroir de default.project.json) -----------------------------

	local function stripExt(name)
		return (name:gsub("%.server%.lua$", ""):gsub("%.client%.lua$", ""):gsub("%.lua$", ""))
	end

	local sources = {} -- [instance] = chemin du fichier
	local contents = {} -- [chemin] = source (lue d'avance : les fonctions asynchrones de Lune ne se mixent pas aux coroutines du faux ordonnanceur)
	local function mount(parent, dir)
		for _, entry in ipairs(fs.readDir(dir)) do
			local path = dir .. "/" .. entry
			if fs.isDir(path) then
				local folder = Inst.new("Folder")
				folder.Name = entry
				folder.Parent = parent
				mount(folder, path)
			elseif entry:match("%.lua$") then
				local class = entry:match("%.server%.lua$") and "Script"
					or (entry:match("%.client%.lua$") and "LocalScript" or "ModuleScript")
				local inst = Inst.new(class)
				inst.Name = stripExt(entry)
				inst.Parent = parent
				sources[inst] = path
				contents[path] = fs.readFile(path)
			end
		end
	end
	local WildRushFolder = Inst.new("Folder")
	WildRushFolder.Name = "WildRush"
	WildRushFolder.Parent = ReplicatedStorage
	mount(WildRushFolder, ROOT .. "ReplicatedStorage/WildRush")
	mount(ServerScriptService, ROOT .. "ServerScriptService")

	-- environnement commun
	local env
	local function withScript(inst)
		local e = table.clone(env)
		e.script = inst
		return e
	end
	local moduleCache = {}
	local function fakeRequire(inst)
		local path = sources[inst]
		assert(path, "require d'un module inconnu")
		if moduleCache[inst] == nil then
			local fn = luau.load(contents[path], {
				debugName = path,
				environment = withScript(inst),
			})
			moduleCache[inst] = { value = fn() }
		end
		return moduleCache[inst].value
	end

	local virtualOs = setmetatable({
		clock = function()
			return now
		end,
		time = function()
			return 1700000000 + math.floor(now)
		end,
	}, { __index = os })

	env = {
		math = math,
		string = string,
		table = table,
		os = virtualOs,
		coroutine = coroutine,
		utf8 = utf8,
		bit32 = bit32,
		buffer = buffer,
		pairs = pairs,
		ipairs = ipairs,
		type = type,
		typeof = typeof,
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
		-- sorties print du script serveur gardees (diagnostics « [Revive] », tests/revivecomplet.luau) ; rien n'est affiche
		print = function(...)
			local parts = {}
			for i = 1, select("#", ...) do
				parts[i] = tostring((select(i, ...)))
			end
			if #prints < 5000 then
				table.insert(prints, table.concat(parts, " "))
			end
		end,
		warn = function(...)
			local parts = {}
			for i = 1, select("#", ...) do
				parts[i] = tostring((select(i, ...)))
			end
			table.insert(warnings, table.concat(parts, " "))
		end,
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
		TweenInfo = {
			new = function()
				return {}
			end,
		},
		RaycastParams = {
			new = function()
				return {}
			end,
		},
	}

	-- FAUX JOUEURS --------------------------------------------------------------------------------------------

	local function makePlayer(userId, name)
		local p = Inst.new("Player")
		p.Name = name
		p.UserId = userId
		local function spawnCharacter()
			local c = Inst.new("Model")
			c.Name = name
			if not p:FindFirstChild("PlayerGui") then
				local g = Inst.new("PlayerGui")
				g.Name = "PlayerGui"
				g.Parent = p
			end
			local root = Inst.new("Part")
			root.Name = "HumanoidRootPart"
			root.Anchored = false
			root.CFrame = roblox.CFrame.new(0, 5, 0)
			root.Parent = c
			local h = Inst.new("Humanoid")
			h.Name = "Humanoid"
			h.Parent = c
			local arm = Inst.new("Part")
			arm.Name = "RightUpperArm"
			arm.Parent = c
			local shoulder = Inst.new("Motor6D")
			shoulder.Name = "RightShoulder"
			shoulder.C0 = roblox.CFrame.new(1, 0.5, 0)
			shoulder.Parent = arm
			c.Parent = workspace
			p.Character = c
			rawset(p, "_charAdded", rawget(p, "_charAdded") or newSignal())
			return c
		end
		local charAdded = newSignal()
		rawset(p, "_ext", { CharacterAdded = charAdded, Spawn = spawnCharacter })
		rawset(p, "_charAdded", charAdded)
		return p
	end

	local function join(userId, name)
		local p = makePlayer(userId, name)
		p.Parent = Players
		table.insert(playerList, p)
		playerAdded:Fire(p)
		local c = p.Spawn()
		rawget(p, "_charAdded"):Fire(c)
		return p
	end

	local function leave(p)
		playerRemoving:Fire(p)
		local i = table.find(playerList, p)
		if i then
			table.remove(playerList, i)
		end
		p.Parent = nil
	end

	-- AVANCE DU TEMPS -----------------------------------------------------------------------------------------

	local function advance(seconds, onStep)
		local target = now + seconds
		while now < target do
			now += 1 / 60
			-- reveille les threads en attente
			local pending = sleepers
			sleepers = {}
			for _, s in ipairs(pending) do
				if s.wake <= now then
					resume(s.thread)
				else
					table.insert(sleepers, s)
				end
			end
			Heartbeat:Fire(1 / 60)
			if onStep then
				onStep()
			end
		end
	end

	-- Ajouts : Kick enregistre (le joueur part ensuite, comme sur Roblox) ; MarketplaceService factice.
	local kicks = {}
	local baseMakePlayer = makePlayer
	makePlayer = function(userId, name)
		local p = baseMakePlayer(userId, name)
		rawget(p, "_ext").Kick = function(self, message)
			table.insert(kicks, { Player = self, Message = message })
		end
		return p
	end
	rawget(Players, "_ext").GetPlayerByUserId = function(_, userId)
		for _, p in ipairs(playerList) do
			if p.UserId == userId then
				return p
			end
		end
		return nil
	end
	local Marketplace = Inst.new("MarketplaceService")
	services.MarketplaceService = Marketplace

	local world = {}
	world.kicks = kicks
	world.counters = counters
	world.warnings = warnings
	world.prints = prints
	world.workspace = workspace
	world.ReplicatedStorage = ReplicatedStorage
	world.Marketplace = Marketplace
	world.memState = memState
	world.Instance = Inst
	world.dsData = dsData
	world.advance = advance
	world.task = task
	function world.now()
		return now
	end
	function world.setDsFail(v)
		dsFail = v
	end
	function world.setDsFailName(v)
		dsFailName = v
	end
	-- mode test Studio : RunService:IsStudio() (nil = methode absente) et acces API refuse (StudioAccessToApisNotAllowed)
	function world.setStudio(flag, denied)
		studioFlag = flag
		dsDenied = denied == true
	end
	function world.dsWriteAttempts()
		return dsWriteAttempts
	end
	function world.dsWrites()
		return dsWrites
	end
	-- module par chemin : "WildRush/Progress", "Services/Track"
	function world.module(path)
		local top, rest = path:match("^(%w+)/(.+)$")
		local folder = top == "WildRush" and WildRushFolder or ServerScriptService:FindFirstChild("Services")
		local inst = folder:FindFirstChild(rest)
		assert(inst, "module introuvable : " .. path)
		return fakeRequire(inst)
	end
	-- module CLIENT (StarterPlayerScripts) charge sur les memes faux Instances (tests de bout en bout client -> serveur)
	local clientFolder = nil
	function world.clientModule(name)
		if not clientFolder then
			clientFolder = Inst.new("Folder")
			clientFolder.Name = "StarterPlayerScripts"
			mount(clientFolder, ROOT .. "StarterPlayer/StarterPlayerScripts")
		end
		local inst = clientFolder:FindFirstChild(name)
		assert(inst, "module client introuvable : " .. name)
		return fakeRequire(inst)
	end
	world.Inst = Inst
	-- joueur cree sans etre connecte (le test choisit quand il rejoint)
	function world.join(userId, name)
		local p = makePlayer(userId, name)
		p.Parent = Players
		table.insert(playerList, p)
		playerAdded:Fire(p)
		local c = p.Spawn()
		rawget(p, "_charAdded"):Fire(c)
		return p
	end
	world.leave = leave
	function world.respawn(p)
		local c = p.Spawn()
		rawget(p, "_charAdded"):Fire(c)
		return c
	end

	if opts.studio ~= nil then
		world.setStudio(opts.studio, opts.apiDenied)
	end
	local GameConfigModule = world.module("WildRush/GameConfig")
	GameConfigModule.TestUnlockAll = false
	GameConfigModule.Tutorial.Enabled = opts.tutorial == true
	GameConfigModule.Pause.Zoo = opts.zooPaused ~= false
	world.GameConfig = GameConfigModule
	if opts.beforeBoot then
		opts.beforeBoot(world)
	end

	local serverScript
	for _, c in ipairs(ServerScriptService:GetChildren()) do
		if c.ClassName == "Script" then
			serverScript = c
		end
	end
	assert(serverScript, "WildRushServer introuvable")
	local fn = luau.load(contents[sources[serverScript]], {
		debugName = "WildRushServer",
		environment = withScript(serverScript),
	})
	task.spawn(fn)
	advance(0.2)

	local Remotes = WildRushFolder:FindFirstChild("Remotes")
	world.Remotes = Remotes
	function world.fire(remote, player, ...)
		remote.OnServerEvent:Fire(player, ...)
	end
	function world.events(player, action)
		local out = {}
		for _, e in ipairs(rawget(Remotes.Update, "_fired")) do
			if e[1] == player and (action == nil or e[2] == action) then
				table.insert(out, e)
			end
		end
		return out
	end
	function world.trackFolder(player)
		local tracks = workspace.WildRushWorld.Tracks
		return tracks:FindFirstChild(tostring(player.UserId))
	end
	function world.threadErrors()
		local n = 0
		for _, w in ipairs(warnings) do
			if w:find("ERREUR THREAD", 1, true) then
				n += 1
			end
		end
		return n
	end
	return world
end

return FakeServer
