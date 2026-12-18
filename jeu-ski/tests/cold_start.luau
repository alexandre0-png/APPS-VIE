-- Démarrage À FROID d'un serveur vide puis arrivée de 8 joueurs, avec le VRAI code serveur :
--   ServerScriptService/Main.server.luau est exécuté tel quel ; chaque `require` charge le vrai fichier de src/ (arbre
--   d'instances construit comme Rojo : dossier + init.luau = ModuleScript, .server.luau = Script). Seul le moteur est
--   factice : ordonnanceur coopératif (task.spawn/wait/delay/defer, horloge virtuelle, Heartbeat), instances, Players,
--   RemoteEvent/RemoteFunction, DataStoreService adossé au vrai PlayerData/MockDataStore (latence simulée),
--   OrderedDataStore en mémoire, MarketplaceService, CollectionService, HttpService, Stats.
-- Vérifie :
--   (a) les 14 services de Main démarrent (« [Main] X prêt »), sans avertissement ni erreur de thread ;
--   (b) toutes les remotes de Remotes/Definitions sont créées avec la bonne classe ;
--   (c) 8 joueurs arrivent dans la même image : profil chargé, solde de départ, DataReady, aucune expulsion ;
--   (d) actions par les vrais gestionnaires de remotes : réglage, tutoriel, inscription à une course, achat refusé faute de
--       fonds (y compris deux achats simultanés), calendrier des événements ;
--   (e) les 8 partent : profils libérés et sauvegardés (verrou levé, données persistées), plus aucune référence aux
--       joueurs partis dans les objets internes accessibles (instances créées par les `new` des modules, tables de module),
--       sonde AntiExploit (closeWindow sans effet pour un joueur parti) ; puis BindToClose et Analytics.snapshot.
-- Aucun fichier de src/ n'est modifié. COLD_START_VERBOSE=1 affiche tous les journaux du serveur factice.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local H = require("./lib/harness")

local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")
local EconomyConfig = require("../src/ReplicatedStorage/Config/Economy")

local Vector3, CFrame = roblox.Vector3, roblox.CFrame
local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local VERBOSE = process.env.COLD_START_VERBOSE == "1"
local N = Defs.Names

local SERVICES = {
	"RemoteRouter",
	"AntiExploit",
	"PlayerData",
	"Economy",
	"Boutique",
	"Progression",
	"Missions",
	"PlayerSettings",
	"Descent",
	"Analytics",
	"Competitions",
	"SnowBattle",
	"Events",
	"Ambience",
}
local PLAYER_COUNT = 8
local UID_BASE = 9100000 -- identifiants improbables : une valeur égale à un UserId dans une table interne est un indice fiable
local DS_LATENCY = 0.1 -- secondes simulées par appel DataStore (les appels réels cèdent la main)

-- Sources lues d'avance (Lune lit les fichiers de façon asynchrone : pas de lecture pendant un `require` factice).
local SOURCES = {}
local function readAll(dir: string)
	for _, entry in fs.readDir(dir) do
		local path = dir .. "/" .. entry
		if fs.isDir(path) then
			readAll(path)
		elseif string.sub(entry, -5) == ".luau" then
			SOURCES[path] = fs.readFile(path)
		end
	end
end
readAll(ROOT .. "/ReplicatedStorage")
readAll(ROOT .. "/ServerScriptService")

local function deepEq(a, b): boolean
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for k, v in a do
		if not deepEq(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

local function fmt(v): string
	if type(v) ~= "table" then
		return tostring(v)
	end
	local parts = {}
	for k, x in v do
		table.insert(parts, tostring(k) .. "=" .. fmt(x))
	end
	table.sort(parts)
	return "{" .. table.concat(parts, ", ") .. "}"
end

----------------------------------------------------------------------------------------------------------------------
-- Moteur factice
----------------------------------------------------------------------------------------------------------------------
local function boot()
	local W = { logs = {}, kicks = {}, sent = {}, broadcast = {}, spies = {}, modules = {}, closeFns = {}, prompts = {} }

	-- Ordonnanceur coopératif ------------------------------------------------------------------------------------------
	local S = { now = 0, queue = {}, seq = 0, errors = {}, cancelled = {} }
	W.S = S
	local function resume(co, ...)
		if coroutine.status(co) ~= "suspended" then
			return
		end
		local ok, err = coroutine.resume(co, ...)
		if not ok then
			table.insert(S.errors, tostring(err) .. "\n" .. debug.traceback(co))
		end
	end
	local function schedule(t: number, co, ...)
		S.seq += 1
		table.insert(S.queue, { t = t, seq = S.seq, co = co, args = table.pack(...) })
	end
	local task = {}
	function task.spawn(f, ...)
		local co = if type(f) == "thread" then f else coroutine.create(f)
		resume(co, ...)
		return co
	end
	function task.defer(f, ...)
		local co = if type(f) == "thread" then f else coroutine.create(f)
		schedule(S.now, co, ...)
		return co
	end
	function task.delay(s, f, ...)
		local co = if type(f) == "thread" then f else coroutine.create(f)
		schedule(S.now + (s or 0), co, ...)
		return co
	end
	function task.wait(s)
		if not coroutine.isyieldable() then
			error("task.wait hors d'un thread du moteur factice", 2)
		end
		local start = S.now
		schedule(S.now + math.max(tonumber(s) or 0, 1 / 60), coroutine.running())
		coroutine.yield()
		return S.now - start
	end
	function task.cancel(co)
		S.cancelled[co] = true
	end
	local function runDue()
		for _ = 1, 100000 do
			local best, bi = nil, nil
			for i, e in S.queue do
				if e.t <= S.now + 1e-9 and (best == nil or e.t < best.t or (e.t == best.t and e.seq < best.seq)) then
					best, bi = e, i
				end
			end
			if not best then
				return
			end
			table.remove(S.queue, bi)
			if not S.cancelled[best.co] then
				resume(best.co, table.unpack(best.args, 1, best.args.n))
			end
		end
		error("ordonnanceur : trop de reprises dans une seule image")
	end

	local EPOCH = 1765900800 -- 2025-12-16 16:00 UTC : horloge serveur virtuelle
	local fakeOs = setmetatable({
		clock = function()
			return 1000 + S.now
		end,
		time = function(t)
			if t ~= nil then
				return os.time(t)
			end
			return math.floor(EPOCH + S.now)
		end,
	}, { __index = os })

	-- Signaux moteur (RBXScriptSignal) : chaque gestionnaire s'exécute dans son propre thread, comme dans Roblox.
	local function newSignal()
		local sig = { _handlers = {} }
		function sig:Connect(fn)
			local h = { fn = fn, on = true }
			table.insert(self._handlers, h)
			local c = {}
			function c.Disconnect()
				h.on = false
			end
			c.disconnect = c.Disconnect
			return c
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
			for _, h in table.clone(self._handlers) do
				if h.on then
					task.spawn(h.fn, ...)
				end
			end
		end
		function sig:Wait()
			local co = coroutine.running()
			self:Once(function(...)
				resume(co, ...)
			end)
			return coroutine.yield()
		end
		return sig
	end

	-- Instances --------------------------------------------------------------------------------------------------------
	local CONTAINERS = { Folder = true, ModuleScript = true, Script = true, ReplicatedStorage = true, ServerScriptService = true }
	local HIERARCHY = {
		Part = { "BasePart", "PVInstance" },
		Model = { "PVInstance" },
		ModuleScript = { "LuaSourceContainer" },
		Script = { "BaseScript", "LuaSourceContainer" },
		LocalScript = { "BaseScript", "LuaSourceContainer" },
	}
	local EVENTS = {
		OnServerEvent = true,
		CharacterAdded = true,
		CharacterRemoving = true,
		PlayerAdded = true,
		PlayerRemoving = true,
		Heartbeat = true,
		Stepped = true,
		PostSimulation = true,
		ChildAdded = true,
		ChildRemoved = true,
		Destroying = true,
		AncestryChanged = true,
		Died = true,
		Touched = true,
		PromptGamePassPurchaseFinished = true,
		PromptProductPurchaseFinished = true,
		PromptPurchaseFinished = true,
	}
	local Fake = {}
	local methods = {}
	local function newInstance(className: string, name: string?)
		return setmetatable({ __fake = true, ClassName = className, Name = name or className, _children = {}, _attrs = {}, _events = {} }, Fake)
	end
	W.newInstance = newInstance
	function methods:IsA(c)
		local cls = rawget(self, "ClassName")
		return c == cls or c == "Instance" or (HIERARCHY[cls] ~= nil and table.find(HIERARCHY[cls], c) ~= nil)
	end
	function methods:FindFirstChild(n, recursive)
		for _, c in rawget(self, "_children") do
			if rawget(c, "Name") == n then
				return c
			end
		end
		if recursive then
			for _, c in rawget(self, "_children") do
				local f = methods.FindFirstChild(c, n, true)
				if f then
					return f
				end
			end
		end
		return nil
	end
	function methods:WaitForChild(n)
		local c = methods.FindFirstChild(self, n)
		if c == nil then
			-- dans Roblox : attente infinie (Pieges n°1). Ici : erreur explicite.
			error(string.format("WaitForChild(%q) sur %s : enfant absent (attente infinie dans Roblox)", tostring(n), rawget(self, "Name")), 2)
		end
		return c
	end
	function methods:FindFirstChildOfClass(cls)
		for _, c in rawget(self, "_children") do
			if rawget(c, "ClassName") == cls then
				return c
			end
		end
		return nil
	end
	function methods:FindFirstChildWhichIsA(cls)
		for _, c in rawget(self, "_children") do
			if methods.IsA(c, cls) then
				return c
			end
		end
		return nil
	end
	function methods:GetChildren()
		return table.clone(rawget(self, "_children"))
	end
	function methods:GetDescendants()
		local out = {}
		local function walk(i)
			for _, c in rawget(i, "_children") do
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
	function methods:GetFullName()
		local parts = { rawget(self, "Name") }
		local p = rawget(self, "_parent")
		while p do
			table.insert(parts, 1, rawget(p, "Name"))
			p = rawget(p, "_parent")
		end
		return table.concat(parts, ".")
	end
	function methods:GetAttribute(k)
		return rawget(self, "_attrs")[k]
	end
	function methods:SetAttribute(k, v)
		rawget(self, "_attrs")[k] = v
	end
	function methods:GetAttributes()
		return table.clone(rawget(self, "_attrs"))
	end
	function methods:GetAttributeChangedSignal(k)
		local key = "attr:" .. k
		local ev = rawget(self, "_events")
		ev[key] = ev[key] or newSignal()
		return ev[key]
	end
	function methods:Destroy()
		self.Parent = nil
		rawset(self, "_destroyed", true)
	end
	function methods:ClearAllChildren()
		for _, c in table.clone(rawget(self, "_children")) do
			c:Destroy()
		end
	end
	function methods:PivotTo(cf)
		local root = methods.FindFirstChild(self, "HumanoidRootPart")
		if root then
			root.CFrame = cf
		end
	end
	function methods:GetPivot()
		local root = methods.FindFirstChild(self, "HumanoidRootPart")
		return root and root.CFrame or CFrame.new()
	end
	function methods:FireClient(player, ...)
		local uid = player.UserId
		W.sent[uid] = W.sent[uid] or {}
		table.insert(W.sent[uid], { name = rawget(self, "Name"), args = table.pack(...) })
	end
	function methods:FireAllClients(...)
		table.insert(W.broadcast, { name = rawget(self, "Name"), args = table.pack(...) })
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
			local ev = rawget(self, "_events")
			ev[k] = ev[k] or newSignal()
			return ev[k]
		end
		if type(k) == "string" and string.sub(k, 1, 1) ~= "_" then
			local c = methods.FindFirstChild(self, k)
			if c then
				return c
			end
			if CONTAINERS[rawget(self, "ClassName")] then
				error(string.format("%s is not a valid member of %s %q", k, rawget(self, "ClassName"), methods.GetFullName(self)), 2)
			end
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
		if k == "CFrame" and rawget(self, "ClassName") == "Part" then
			rawset(self, "Position", v.Position)
		end
		rawset(self, k, v)
	end
	Fake.__tostring = function(self)
		return rawget(self, "Name")
	end

	-- Arbre de scripts (sémantique Rojo) -------------------------------------------------------------------------------
	local function buildTree(dir: string, name: string, className: string?)
		local initFile = dir .. "/init.luau"
		local node = newInstance(className or (if SOURCES[initFile] then "ModuleScript" else "Folder"), name)
		if SOURCES[initFile] then
			rawset(node, "_file", initFile)
		end
		local entries = fs.readDir(dir)
		table.sort(entries)
		for _, entry in entries do
			local path = dir .. "/" .. entry
			if fs.isDir(path) then
				buildTree(path, entry).Parent = node
			elseif entry ~= "init.luau" and string.sub(entry, -5) == ".luau" then
				local base = string.sub(entry, 1, -6)
				local cls = "ModuleScript"
				if string.sub(base, -7) == ".server" then
					cls, base = "Script", string.sub(base, 1, -8)
				elseif string.sub(base, -7) == ".client" then
					cls, base = "LocalScript", string.sub(base, 1, -8)
				end
				local m = newInstance(cls, base)
				rawset(m, "_file", path)
				m.Parent = node
			end
		end
		return node
	end

	local RS = newInstance("ReplicatedStorage", "ReplicatedStorage")
	for _, sub in { "Shared", "Config", "Remotes", "Modules" } do
		buildTree(ROOT .. "/ReplicatedStorage/" .. sub, sub).Parent = RS
	end
	local SSS = buildTree(ROOT .. "/ServerScriptService", "ServerScriptService", "ServerScriptService")
	W.RS, W.SSS = RS, SSS

	-- Services ---------------------------------------------------------------------------------------------------------
	local Players = newInstance("Players", "Players")
	function Players:GetPlayers()
		local out = {}
		for _, c in rawget(self, "_children") do
			if rawget(c, "ClassName") == "Player" then
				table.insert(out, c)
			end
		end
		return out
	end
	function Players:GetPlayerByUserId(uid)
		for _, p in Players:GetPlayers() do
			if p.UserId == uid then
				return p
			end
		end
		return nil
	end

	local RunService = newInstance("RunService", "RunService")
	function RunService:IsStudio()
		return false -- chemin de production (vrai DataStore factice, pas de repli MockDataStore « Studio »)
	end
	function RunService:IsServer()
		return true
	end
	function RunService:IsClient()
		return false
	end
	function RunService:IsRunning()
		return true
	end

	local Workspace = newInstance("Workspace", "Workspace")
	for _, f in { "Mountain", "Resort", "Lifts", "Tracks", "SnowPark", "BattleArenas", "EventZones" } do
		newInstance("Folder", f).Parent = Workspace
	end
	Workspace.Gravity = 196.2
	function Workspace:GetServerTimeNow()
		return EPOCH + S.now
	end
	function Workspace:Raycast()
		return nil
	end

	local CollectionService = newInstance("CollectionService", "CollectionService")
	local tags = {}
	function CollectionService:AddTag(inst, tag)
		tags[tag] = tags[tag] or {}
		if not table.find(tags[tag], inst) then
			table.insert(tags[tag], inst)
		end
	end
	function CollectionService:RemoveTag(inst, tag)
		local list = tags[tag]
		local i = list and table.find(list, inst)
		if i then
			table.remove(list, i)
		end
	end
	function CollectionService:HasTag(inst, tag)
		return tags[tag] ~= nil and table.find(tags[tag], inst) ~= nil
	end
	function CollectionService:GetTagged(tag)
		return table.clone(tags[tag] or {})
	end
	function CollectionService:GetInstanceAddedSignal()
		return newSignal()
	end
	function CollectionService:GetInstanceRemovedSignal()
		return newSignal()
	end
	W.tags = tags

	local HttpService = newInstance("HttpService", "HttpService")
	local guid = 0
	function HttpService:JSONEncode(v)
		return serde.encode("json", v)
	end
	function HttpService:JSONDecode(s)
		return serde.decode("json", s)
	end
	function HttpService:GenerateGUID(braces)
		guid += 1
		local s = string.format("00000000-0000-4000-8000-%012d", guid)
		return if braces == false then s else "{" .. s .. "}"
	end

	local Stats = newInstance("Stats", "Stats")
	function Stats:GetTotalMemoryUsageMb()
		return 512
	end

	local Marketplace = newInstance("MarketplaceService", "MarketplaceService")
	function Marketplace:UserOwnsGamePassAsync()
		task.wait(DS_LATENCY)
		return false
	end
	function Marketplace:PromptGamePassPurchase(player, id)
		table.insert(W.prompts, { player = player, kind = "gamepass", id = id })
	end
	function Marketplace:PromptProductPurchase(player, id)
		table.insert(W.prompts, { player = player, kind = "product", id = id })
	end

	-- DataStoreService : profils adossés au VRAI PlayerData/MockDataStore (chargé plus bas avec le même require).
	local DataStoreService = newInstance("DataStoreService", "DataStoreService")
	W.dsCalls = { update = 0, get = 0, ordered = 0 }
	W.userIds = {}
	local stores = {}
	function DataStoreService:GetRequestBudgetForRequestType()
		return 100
	end
	function DataStoreService:GetDataStore(name, scope)
		local id = tostring(name) .. "/" .. tostring(scope)
		if not stores[id] then
			local mock = W.requireNode(SSS.PlayerData.MockDataStore).new()
			W.mocks = W.mocks or {}
			W.mocks[id] = mock
			stores[id] = {
				UpdateAsync = function(_, key, transform)
					W.dsCalls.update += 1
					task.wait(DS_LATENCY)
					return mock:update(key, function(old)
						local new, ids = transform(old)
						if new ~= nil then
							W.userIds[key] = ids
						end
						return new
					end)
				end,
				GetAsync = function(_, key)
					W.dsCalls.get += 1
					task.wait(DS_LATENCY)
					return mock:peek(key)
				end,
			}
		end
		return stores[id]
	end
	local ordered = {}
	function DataStoreService:GetOrderedDataStore(name)
		ordered[name] = ordered[name] or {}
		local data = ordered[name]
		return {
			UpdateAsync = function(_, key, fn)
				W.dsCalls.ordered += 1
				task.wait(DS_LATENCY)
				local new = fn(data[key])
				if new ~= nil then
					data[key] = new
				end
				return new
			end,
			GetSortedAsync = function(_, ascending, count)
				W.dsCalls.ordered += 1
				task.wait(DS_LATENCY)
				local rows = {}
				for k, v in data do
					table.insert(rows, { key = k, value = v })
				end
				table.sort(rows, function(a, b)
					return if ascending then a.value < b.value else a.value > b.value
				end)
				while #rows > count do
					table.remove(rows)
				end
				return {
					GetCurrentPage = function()
						return rows
					end,
				}
			end,
		}
	end

	local ServerStorage = newInstance("ServerStorage", "ServerStorage")
	local services = {
		ServerStorage = ServerStorage,
		Players = Players,
		ReplicatedStorage = RS,
		ServerScriptService = SSS,
		RunService = RunService,
		Workspace = Workspace,
		CollectionService = CollectionService,
		HttpService = HttpService,
		Stats = Stats,
		MarketplaceService = Marketplace,
		DataStoreService = DataStoreService,
	}
	local game = newInstance("DataModel", "game")
	game.JobId = "lune-cold-start"
	game.PlaceId = 0
	function game:GetService(n)
		local s = services[n]
		if not s then
			error("service factice absent : " .. tostring(n) .. " (à ajouter au moteur du test)", 2)
		end
		return s
	end
	function game:BindToClose(fn)
		table.insert(W.closeFns, fn)
	end
	for _, s in services do
		rawset(s, "_parent", game)
	end
	W.Players, W.RunService, W.Workspace = Players, RunService, Workspace

	-- Environnement des scripts et require ----------------------------------------------------------------------------
	local function log(kind: string, ...)
		local parts = {}
		for i = 1, select("#", ...) do
			table.insert(parts, tostring((select(i, ...))))
		end
		local msg = table.concat(parts, " ")
		table.insert(W.logs, { kind = kind, msg = msg, t = S.now })
		if VERBOSE then
			print(string.format("    [%7.2f] %s %s", S.now, kind, msg))
		end
	end
	local RaycastParams = {
		new = function()
			return { FilterDescendantsInstances = {}, FilterType = nil, CollisionGroup = "Default" }
		end,
	}
	local Instance = {
		new = function(cls, parent)
			local inst = newInstance(cls)
			if parent then
				inst.Parent = parent
			end
			return inst
		end,
	}
	local base = {
		game = game,
		workspace = Workspace,
		Instance = Instance,
		RaycastParams = RaycastParams,
		task = task,
		os = fakeOs,
		tick = function()
			return EPOCH + S.now
		end,
		typeof = function(v)
			if type(v) == "table" and rawget(v, "__fake") then
				return "Instance"
			end
			return typeof(v)
		end,
		print = function(...)
			log("print", ...)
		end,
		warn = function(...)
			log("warn", ...)
		end,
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
		rawlen = rawlen,
		unpack = table.unpack,
	}
	for k, v in roblox do
		if base[k] == nil and k ~= "Instance" and k ~= "RaycastParams" then
			base[k] = v
		end
	end
	local cache = {}
	local inProgress = {}
	local function requireNode(m)
		if type(m) ~= "table" or not rawget(m, "__fake") or rawget(m, "ClassName") ~= "ModuleScript" then
			error("Attempted to call require with invalid argument(s).", 2)
		end
		local c = cache[m]
		if c then
			if c.err then
				error("Requested module experienced an error while loading : " .. tostring(c.err), 2)
			end
			return c.value
		end
		if inProgress[m] then
			error("Requested module was required recursively : " .. methods.GetFullName(m), 2)
		end
		inProgress[m] = true
		local file = rawget(m, "_file")
		local env = table.clone(base)
		env.script = m
		env.require = requireNode
		local ok, res = pcall(function()
			return luau.load(luau.compile((assert(SOURCES[file], file))), { debugName = file, environment = env })()
		end)
		inProgress[m] = nil
		if not ok then
			cache[m] = { err = res }
			error(res, 2)
		end
		-- Espion : chaque objet créé par Module.new est mémorisé (inspection des tables internes après les départs).
		if type(res) == "table" and type(rawget(res, "new")) == "function" and not table.isfrozen(res) then
			local orig = rawget(res, "new")
			W.spies[file] = W.spies[file] or {}
			local list = W.spies[file]
			rawset(res, "new", function(...)
				local o = table.pack(orig(...))
				if type(o[1]) == "table" then
					table.insert(list, o[1])
				end
				return table.unpack(o, 1, o.n)
			end)
		end
		W.modules[file] = res
		cache[m] = { value = res }
		return res
	end
	W.requireNode = requireNode

	-- Pilotage ---------------------------------------------------------------------------------------------------------
	function W.step(dt: number)
		S.now += dt
		RunService.Heartbeat:Fire(dt)
		RunService.Stepped:Fire(S.now, dt)
		runDue()
	end
	function W.run(seconds: number, dt: number?)
		local d = dt or 1 / 30
		local target = S.now + seconds
		while S.now < target - 1e-9 do
			W.step(math.min(d, target - S.now))
		end
	end
	function W.pumpUntil(cond, maxSeconds: number): boolean
		local deadline = S.now + maxSeconds
		while not cond() do
			if S.now >= deadline then
				return false
			end
			W.step(1 / 30)
		end
		return true
	end
	function W.spawn(fn, ...)
		return task.spawn(fn, ...)
	end

	function W.startMain()
		local main = SSS:FindFirstChild("Main")
		assert(main and main.ClassName == "Script", "Main.server.luau absent de l'arbre")
		local env = table.clone(base)
		env.script = main
		env.require = requireNode
		task.spawn(luau.load(luau.compile(SOURCES[rawget(main, "_file")]), { debugName = "Main.server", environment = env }))
	end

	-- Joueurs ----------------------------------------------------------------------------------------------------------
	local function makeCharacter(player, pos)
		local char = newInstance("Model", player.Name)
		local hum = newInstance("Humanoid", "Humanoid")
		hum.Health, hum.MaxHealth, hum.WalkSpeed, hum.Sit = 100, 100, 16, false
		hum.Parent = char
		local root = newInstance("Part", "HumanoidRootPart")
		root.Size = Vector3.new(2, 2, 1)
		root.CFrame = CFrame.new(pos)
		root.AssemblyLinearVelocity = Vector3.zero
		root.Parent = char
		char.Parent = Workspace
		return char
	end
	function W.addPlayer(uid: number)
		local p = newInstance("Player", "Skieur" .. uid)
		p.UserId = uid
		p.DisplayName = p.Name
		p.LocaleId = "fr-fr"
		p.AccountAge = 365
		function p:Kick(msg)
			table.insert(W.kicks, { uid = uid, msg = msg })
		end
		p.Parent = Players
		Players.PlayerAdded:Fire(p)
		return p
	end
	function W.spawnCharacter(p, pos)
		local char = makeCharacter(p, pos)
		p.Character = char
		p.CharacterAdded:Fire(char)
		return char
	end
	-- Ordre Roblox : PlayerRemoving pendant que Parent == Players, puis le joueur est retiré (Parent = nil).
	function W.removePlayer(p)
		Players.PlayerRemoving:Fire(p)
		local char = p.Character
		p.Parent = nil
		if char then
			char:Destroy()
		end
	end

	-- Remotes ----------------------------------------------------------------------------------------------------------
	function W.remote(name: string)
		return RS.Remotes:FindFirstChild(name)
	end
	function W.fire(player, name: string, ...)
		local r = assert(W.remote(name), "remote absente : " .. name)
		r.OnServerEvent:Fire(player, ...)
	end
	-- Invocation client -> serveur ; le résultat arrive quand le gestionnaire a fini (il peut céder la main).
	function W.invoke(player, name: string, ...)
		local r = assert(W.remote(name), "remote absente : " .. name)
		local fn = assert(rawget(r, "OnServerInvoke"), "OnServerInvoke non défini : " .. name)
		local box = { done = false }
		task.spawn(function(...)
			box.res = table.pack(fn(player, ...))
			box.done = true
		end, ...)
		return box
	end
	function W.await(box, maxSeconds: number?)
		assert(
			W.pumpUntil(function()
				return box.done
			end, maxSeconds or 15),
			"invocation non terminée"
		)
		return table.unpack(box.res, 1, box.res.n)
	end
	function W.received(uid: number, name: string)
		local out = {}
		for _, e in W.sent[uid] or {} do
			if e.name == name then
				table.insert(out, e.args)
			end
		end
		return out
	end
	function W.logsSince(mark: number, kind: string?)
		local out = {}
		for i = mark + 1, #W.logs do
			local l = W.logs[i]
			if kind == nil or l.kind == kind then
				table.insert(out, l.msg)
			end
		end
		return out
	end

	return W
end

----------------------------------------------------------------------------------------------------------------------
-- Recherche de références aux joueurs partis dans les objets internes accessibles
----------------------------------------------------------------------------------------------------------------------
local function scanLeaks(W, departed)
	local playerSet, uidSet, keySet = {}, {}, {}
	for _, p in departed do
		playerSet[p] = true
		uidSet[p.UserId] = true
		keySet[tostring(p.UserId)] = true
		keySet["u_" .. p.UserId] = true
	end
	local function isRef(v): boolean
		if type(v) == "table" then
			return playerSet[v] == true
		elseif type(v) == "number" then
			return uidSet[v] == true
		elseif type(v) == "string" then
			if keySet[v] then
				return true
			end
			local prefix = string.match(v, "^u?_?(%d+):")
			return prefix ~= nil and uidSet[tonumber(prefix)] == true
		end
		return false
	end
	local found = {}
	local seen = {}
	local function walk(t, path: string, depth: number)
		if seen[t] or depth > 7 or rawget(t, "__fake") then
			return
		end
		seen[t] = true
		for k, v in next, t do
			local kp = path .. "[" .. (if type(k) == "string" then k else tostring(k)) .. "]"
			if isRef(k) or isRef(v) then
				table.insert(found, kp .. " = " .. tostring(v))
			end
			if type(k) == "table" and not playerSet[k] then
				walk(k, kp .. "<clé>", depth + 1)
			end
			if type(v) == "table" and not playerSet[v] then
				walk(v, kp, depth + 1)
			end
		end
	end
	local files = {}
	for file in W.spies do
		table.insert(files, file)
	end
	table.sort(files)
	for _, file in files do
		-- persistance légitime : le DataStore en mémoire garde les profils (c'est le stockage, pas un cache serveur)
		if not string.find(file, "MockDataStore", 1, true) then
			for i, obj in W.spies[file] do
				walk(obj, string.gsub(file, "^.*/ServerScriptService/", "") .. "#" .. i, 0)
			end
		end
	end
	for file, mod in W.modules do
		if type(mod) == "table" and not string.find(file, "MockDataStore", 1, true) then
			walk(mod, string.gsub(file, "^.*/src/", ""), 0)
		end
	end
	return found
end

----------------------------------------------------------------------------------------------------------------------
-- Scénario
----------------------------------------------------------------------------------------------------------------------
local W = boot()
local players = {}
local svc = {} -- modules de service tels que Main les a chargés (même cache de require)

local function errorsText(list)
	local out = {}
	for i, e in list do
		if i > 3 then
			table.insert(out, string.format("... (%d au total)", #list))
			break
		end
		table.insert(out, e)
	end
	return table.concat(out, "\n---\n")
end

-- (a) démarrage ---------------------------------------------------------------------------------------------------------
W.startMain()
W.run(1)
for _, name in SERVICES do
	local node = W.SSS:FindFirstChild(name)
	if node then
		local ok, mod = pcall(W.requireNode, node)
		svc[name] = if ok then mod else nil
	end
end
local bootLogs = W.logsSince(0)

H.test("(a) Main : chaque service imprime « [Main] X prêt »", function()
	local ready = {}
	for _, msg in bootLogs do
		local name = string.match(msg, "^%[Main%] (%S+) prêt$")
		if name then
			ready[name] = true
		end
	end
	local missing = {}
	for _, name in SERVICES do
		if not ready[name] then
			table.insert(missing, name)
		end
	end
	local failures = {}
	for _, msg in bootLogs do
		if string.find(msg, "[Main]", 1, true) and not string.find(msg, "prêt", 1, true) then
			table.insert(failures, msg)
		end
	end
	H.eq(#missing, 0, "services non prêts : " .. table.concat(missing, ", ") .. " | " .. table.concat(failures, " | "))
end)

H.test("(a) démarrage à froid : aucun avertissement, aucune erreur de thread, aucun WaitForChild bloquant", function()
	local warns = W.logsSince(0, "warn")
	H.eq(#W.S.errors, 0, "erreurs de thread : " .. errorsText(W.S.errors))
	H.eq(#warns, 0, "avertissements : " .. table.concat(warns, " | "))
end)

-- (b) remotes -----------------------------------------------------------------------------------------------------------
H.test("(b) toutes les remotes de Remotes/Definitions sont créées avec la bonne classe", function()
	local missing, wrong, count = {}, {}, 0
	for name, d in Defs.Definitions do
		count += 1
		local inst = W.remote(name)
		if not inst then
			table.insert(missing, name)
		elseif inst.ClassName ~= (if d.kind == "Function" then "RemoteFunction" else "RemoteEvent") then
			table.insert(wrong, name .. ":" .. inst.ClassName)
		elseif d.kind == "Function" and rawget(inst, "OnServerInvoke") == nil then
			table.insert(wrong, name .. " sans OnServerInvoke")
		end
	end
	H.ok(count > 0, "aucune définition")
	H.eq(#missing, 0, "remotes absentes : " .. table.concat(missing, ", "))
	H.eq(#wrong, 0, "remotes incorrectes : " .. table.concat(wrong, ", "))
	-- aucune instance parasite (nom non déclaré) sous ReplicatedStorage.Remotes
	for _, c in W.RS.Remotes:GetChildren() do
		if c.ClassName == "RemoteEvent" or c.ClassName == "RemoteFunction" then
			H.ok(Defs.Definitions[c.Name] ~= nil, "remote non déclarée : " .. c.Name)
		end
	end
end)

H.test("(b) une remote s2c appelée par un client est neutralisée et signalée (pas d'erreur)", function()
	-- Sonde sans joueur réel : un objet Player hors Players (Parent nil) ne doit RIEN créer chez AntiExploit.
	local ghost = W.newInstance("Player", "Fantome")
	ghost.UserId = UID_BASE + 999
	local mark = #W.logs
	W.fire(ghost, N.DataReady, "x")
	W.run(0.1)
	H.eq(#W.S.errors, 0, errorsText(W.S.errors))
	H.eq(#W.logsSince(mark, "warn"), 0, "joueur hors Players : aucune entrée d'infraction attendue")
end)

-- (c) 8 joueurs ---------------------------------------------------------------------------------------------------------
local joinMark = #W.logs
for i = 1, PLAYER_COUNT do
	table.insert(players, W.addPlayer(UID_BASE + i)) -- même image : chargements simultanés
end
local allLoaded = W.pumpUntil(function()
	for _, p in players do
		if not svc.PlayerData.isLoaded(p) then
			return false
		end
	end
	return true
end, 30)
for i, p in players do
	W.spawnCharacter(p, Vector3.new(4000 + 10 * i, 300, 4000)) -- loin de tout point d'intérêt (pas de découverte)
end
W.run(2)

H.test("(c) 8 joueurs simultanés : profils chargés, DataReady unique, aucune expulsion", function()
	H.ok(allLoaded, "profils non chargés en 30 s")
	H.eq(#W.kicks, 0, "expulsions : " .. fmt(W.kicks))
	for _, p in players do
		local ready = W.received(p.UserId, N.DataReady)
		H.eq(#ready, 1, p.Name .. " : DataReady")
		H.ok(type(ready[1][1]) == "table", p.Name .. " : snapshot public")
		H.eq(ready[1][1].receipts, nil, "le snapshot public n'expose pas les reçus")
	end
	H.eq(svc.PlayerData.stats().profiles, PLAYER_COUNT, "profils en mémoire")
end)

H.test("(c) solde de départ = Config.Economy.StartingBalances (wallet, Economy.getBalance, RequestProfile)", function()
	local boxes = {}
	for _, p in players do
		boxes[p] = W.invoke(p, N.RequestProfile)
	end
	for _, p in players do
		local snap = W.received(p.UserId, N.DataReady)[1][1]
		H.ok(deepEq(snap.wallet, EconomyConfig.StartingBalances), p.Name .. " DataReady.wallet " .. fmt(snap.wallet))
		H.ok(deepEq(svc.Economy.getBalance(p), EconomyConfig.StartingBalances), p.Name .. " getBalance " .. fmt(svc.Economy.getBalance(p)))
		local prof = W.await(boxes[p])
		H.ok(type(prof) == "table" and deepEq(prof.wallet, EconomyConfig.StartingBalances), p.Name .. " RequestProfile")
	end
end)

H.test("(c) arrivée : missions poussées, inventaire envoyé, aucun avertissement ni erreur", function()
	for _, p in players do
		H.ok(#W.received(p.UserId, N.MissionsUpdated) >= 1, p.Name .. " : MissionsUpdated")
		H.ok(#W.received(p.UserId, N.InventoryChanged) >= 1, p.Name .. " : InventoryChanged")
	end
	H.eq(#W.S.errors, 0, "erreurs de thread : " .. errorsText(W.S.errors))
	local warns = W.logsSince(joinMark, "warn")
	H.eq(#warns, 0, "avertissements : " .. table.concat(warns, " | "))
end)

-- (d) actions par les remotes -------------------------------------------------------------------------------------------
local actionMark = #W.logs

H.test("(d) SetSetting : valeur valide enregistrée, clé inconnue et valeur hors bornes refusées", function()
	local rejected0 = svc.PlayerSettings.stats().rejected
	for _, p in players do
		W.fire(p, N.SetSetting, "volume_music", 0.5)
		W.fire(p, N.SetSetting, "graphics_quality", 2)
	end
	W.fire(players[1], N.SetSetting, "god_mode", 1)
	W.fire(players[1], N.SetSetting, "reduce_effects", 3)
	W.run(0.2)
	for _, p in players do
		local s = svc.PlayerData.get(p, "settings")
		H.eq(s.volume_music, 0.5, p.Name .. " volume_music")
		H.eq(s.graphics_quality, 2, p.Name .. " graphics_quality")
		H.eq(s.god_mode, nil, "clé inconnue non écrite")
	end
	H.eq(svc.PlayerSettings.stats().rejected - rejected0, 2, "deux refus comptés")
end)

H.test("(d) SetTutorialState : avancée enregistrée, retour en arrière refusé", function()
	for _, p in players do
		W.fire(p, N.SetTutorialState, "active", 2)
	end
	W.run(0.2)
	W.fire(players[1], N.SetTutorialState, "new", 1)
	W.run(0.2)
	for _, p in players do
		local prog = svc.PlayerData.get(p, "progression")
		H.ok(prog.tutorial and prog.tutorial.status == "active" and prog.tutorial.index == 2, p.Name .. " tutoriel " .. fmt(prog.tutorial))
	end
end)

local raceTrack
H.test("(d) RaceJoin : 8 inscrits au même lobby d'une piste accessible au niveau 1", function()
	local Tracks = W.requireNode(W.RS.Config.Tracks)
	for _, def in Tracks.list(false) do
		local res = svc.Progression.canEnterTrack(players[1], def.id)
		if res.ok and def.race then
			raceTrack = def.id
			break
		end
	end
	H.ok(raceTrack, "aucune piste accessible au niveau 1")
	for _, p in players do
		W.fire(p, N.RaceJoin, raceTrack, "classic")
	end
	W.run(0.3)
	local raceIds = {}
	for _, p in players do
		local notes = W.received(p.UserId, N.Notify)
		local states = W.received(p.UserId, N.RaceState)
		H.ok(#states >= 1, p.Name .. " : pas de RaceState ; Notify = " .. fmt(notes))
		H.eq(states[1][1].phase, "lobby", p.Name .. " phase")
		raceIds[states[1][1].raceId] = true
		H.eq(svc.Competitions.activity():current(tostring(p.UserId)), "race", p.Name .. " activité")
	end
	local n = 0
	for _ in raceIds do
		n += 1
	end
	H.eq(n, 1, "un seul lobby partagé")
end)

H.test("(d) ShopBuyItem sans fonds : refus insufficient_funds, solde et inventaire inchangés (achats simultanés compris)", function()
	local itemId = "ski_allmountain"
	local boxes = {}
	for _, p in players do
		boxes[p] = W.invoke(p, N.ShopBuyItem, itemId)
	end
	local extra = W.invoke(players[1], N.ShopBuyItem, itemId) -- deuxième achat simultané du même joueur
	for _, p in players do
		local r = W.await(boxes[p])
		H.ok(type(r) == "table" and r.ok == false, p.Name .. " : achat accepté sans fonds " .. fmt(r))
		H.eq(r.err, "shop.err.insufficient_funds", p.Name .. " err")
		H.ok(deepEq(svc.Economy.getBalance(p), EconomyConfig.StartingBalances), p.Name .. " solde modifié")
		H.ok(svc.Boutique.Inventory.owns(p, itemId) ~= true, p.Name .. " : objet ajouté sans paiement")
	end
	local r2 = W.await(extra)
	H.ok(r2.ok == false and (r2.err == "shop.err.insufficient_funds" or r2.err == "shop.err.busy"), "achat simultané " .. fmt(r2))
end)

H.test("(d) RequestEvents (calendrier public) et sonde AntiExploit active pour un joueur présent", function()
	local ev = W.await(W.invoke(players[2], N.RequestEvents))
	H.ok(type(ev) == "table", "calendrier")
	local fired = 0
	local c = svc.AntiExploit.Repositioned:connect(function()
		fired += 1
	end)
	local p = players[2]
	svc.AntiExploit.closeWindow(p, p.Character.HumanoidRootPart.CFrame)
	c.disconnect()
	H.eq(fired, 1, "closeWindow d'un joueur présent émet Repositioned (sonde valide)")
end)

H.test("(d) actions : aucun avertissement ni erreur de thread", function()
	H.eq(#W.S.errors, 0, "erreurs de thread : " .. errorsText(W.S.errors))
	local warns = W.logsSince(actionMark, "warn")
	H.eq(#warns, 0, "avertissements : " .. table.concat(warns, " | "))
end)

-- Sensibilité du détecteur : AVANT les départs, il doit voir les joueurs dans les tables internes connues.
H.test("(d) détecteur de références : joueurs présents vus dans PlayerDataCore, RaceController, Activity, RateLimiter", function()
	local found = table.concat(scanLeaks(W, players), "\n")
	for _, where in { "PlayerData/PlayerDataCore", "Competitions/RaceController", "Competitions/Activity", "RemoteRouter/RateLimiter" } do
		H.ok(string.find(found, where, 1, true), "détecteur aveugle pour " .. where)
	end
end)

-- (e) départs -----------------------------------------------------------------------------------------------------------
local leaveMark = #W.logs
local writesBefore = W.dsCalls.update
for _, p in players do
	W.removePlayer(p) -- même image
end
local released = W.pumpUntil(function()
	return svc.PlayerData.stats().profiles == 0
end, 30)
W.run(3)

H.test("(e) départs : profils libérés et sauvegardés (verrou levé, réglages et tutoriel persistés)", function()
	H.ok(released, "profils encore en mémoire après 30 s : " .. svc.PlayerData.stats().profiles)
	H.ok(W.dsCalls.update - writesBefore >= PLAYER_COUNT, "sauvegardes de départ : " .. (W.dsCalls.update - writesBefore))
	local mock = W.mocks and W.mocks["SkiPlayerData/v1"]
	H.ok(mock, "DataStore SkiPlayerData/v1 non ouvert")
	for _, p in players do
		H.ok(not svc.PlayerData.isLoaded(p), p.Name .. " encore chargé")
		local rec = mock:peek("u_" .. p.UserId)
		H.ok(rec and rec.data, p.Name .. " : aucun enregistrement")
		H.eq(rec.lock, nil, p.Name .. " : verrou de session non levé")
		H.eq(rec.data.settings.volume_music, 0.5, p.Name .. " : réglage non sauvegardé")
		H.ok(rec.data.progression.tutorial and rec.data.progression.tutorial.index == 2, p.Name .. " : tutoriel non sauvegardé")
		H.ok(deepEq(rec.data.wallet, EconomyConfig.StartingBalances), p.Name .. " : wallet sauvegardé " .. fmt(rec.data.wallet))
		local ids = W.userIds["u_" .. p.UserId]
		H.ok(type(ids) == "table" and ids[1] == p.UserId, p.Name .. " : UserIds RGPD absents de UpdateAsync")
	end
	H.eq(#W.kicks, 0, "expulsions : " .. fmt(W.kicks))
end)

H.test("(e) départs : AntiExploit oublie les joueurs (closeWindow sans effet), activité libérée", function()
	local fired = 0
	local c = svc.AntiExploit.Repositioned:connect(function()
		fired += 1
	end)
	for _, p in players do
		svc.AntiExploit.closeWindow(p, CFrame.new())
		H.eq(svc.Competitions.activity():current(tostring(p.UserId)), nil, p.Name .. " : activité non libérée")
	end
	c.disconnect()
	H.eq(fired, 0, "état AntiExploit conservé pour des joueurs partis")
end)

-- Pierre tombale GamePassCore.gone[userId] (Boutique/GamePassCore.luau:15,21) : voulue pour bloquer les écritures
-- asynchrones en vol, mais jamais purgée -> une entrée par UserId distinct pendant toute la vie du serveur. Suivie à part.
local GONE_PATTERN = "^Boutique/GamePassCore%.luau#%d+%[gone%]"
local leftovers = {}
H.test("(e) départs : plus aucune référence aux joueurs partis dans les objets internes accessibles", function()
	local found = {}
	for _, f in scanLeaks(W, players) do
		if string.match(f, GONE_PATTERN) then
			table.insert(leftovers, f)
		else
			table.insert(found, f)
		end
	end
	H.eq(#found, 0, #found .. " référence(s) : " .. table.concat(found, " ; ", 1, math.min(#found, 12)))
end)

H.test("GamePassCore.gone garde une entrée par joueur parti, jamais purgée (croissance sur la durée du serveur)", function()
	H.eq(#leftovers, 0, #leftovers .. " entrée(s) gone[userId] après le départ des " .. PLAYER_COUNT .. " joueurs")
end)

H.test("(e) départs : aucun avertissement ni erreur de thread", function()
	H.eq(#W.S.errors, 0, "erreurs de thread : " .. errorsText(W.S.errors))
	local warns = W.logsSince(leaveMark, "warn")
	H.eq(#warns, 0, "avertissements : " .. table.concat(warns, " | "))
end)

H.test("cas limite : un 9e joueur part pendant le chargement de son profil -> profil libéré, aucune référence", function()
	local late = W.addPlayer(UID_BASE + 9)
	W.step(1 / 30) -- chargement en vol (UpdateAsync cède la main)
	H.ok(not svc.PlayerData.isLoaded(late), "chargement déjà terminé : cas non couvert")
	W.removePlayer(late)
	W.run(5)
	H.eq(svc.PlayerData.stats().profiles, 0, "profil resté en mémoire")
	local rec = W.mocks["SkiPlayerData/v1"]:peek("u_" .. late.UserId)
	H.ok(rec and rec.lock == nil, "verrou de session non levé : " .. fmt(rec and rec.lock))
	H.eq(#W.received(late.UserId, N.DataReady), 0, "DataReady envoyé à un joueur parti")
	local found = {}
	for _, f in scanLeaks(W, { late }) do
		if not string.match(f, GONE_PATTERN) then
			table.insert(found, f)
		end
	end
	H.eq(#found, 0, table.concat(found, " ; "))
	H.eq(#W.S.errors, 0, "erreurs de thread : " .. errorsText(W.S.errors))
end)

H.test("fermeture : BindToClose se termine sur serveur vide ; Analytics.snapshot lit tous les fournisseurs", function()
	H.ok(#W.closeFns >= 1, "BindToClose non enregistré")
	local done = 0
	for _, fn in W.closeFns do
		W.spawn(function()
			fn()
			done += 1
		end)
	end
	H.ok(
		W.pumpUntil(function()
			return done == #W.closeFns
		end, 30),
		"BindToClose bloqué"
	)
	local snap = svc.Analytics.snapshot()
	H.eq(snap.players, 0, "joueurs")
	for _, name in { "remotes", "antiExploit", "playerData", "playerSettings" } do
		H.ok(type(snap[name]) == "table", "fournisseur " .. name .. " : " .. tostring(snap[name]))
	end
	H.eq(snap.playerData.profiles, 0, "profils")
	H.eq(#W.S.errors, 0, "erreurs de thread : " .. errorsText(W.S.errors))
end)

if VERBOSE then
	print(string.format("  DataStore : %d UpdateAsync, %d GetAsync, %d ordonnés ; horloge virtuelle %.1f s", W.dsCalls.update, W.dsCalls.get, W.dsCalls.ordered, W.S.now))
end
H.finish("cold_start")
