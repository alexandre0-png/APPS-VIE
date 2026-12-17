--!nocheck
-- Banc d'essai « faux runtime Roblox » : execute le VRAI script serveur (WildRushServer + Services + modules)
-- sur un faux DataModel (Instance, services, task, DataStore en memoire, horloge virtuelle).
-- Ne remplace pas Studio (pas de physique, de rendu ni de replication) mais attrape les erreurs d'execution,
-- les etats incoherents et les ruptures de logique du flux complet : jouer, sauter, lasso, colere, obstacles, sauvegarde.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")

local ROOT = "src/"
local Guide = require("../src/ReplicatedStorage/WildRush/Guide")
local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- HORLOGE ET ORDONNANCEUR VIRTUELS ---------------------------------------------------------------------------

local now = 0
local sleepers = {} -- { wake, thread }
local warnings = {}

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
	rawget(self, "_attrs")[k] = v
end
methods.GetAttribute = function(self, k)
	return rawget(self, "_attrs")[k]
end
methods.PivotTo = function(self, cf)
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
	rawget(self, "_props")[k] = v
end

function Inst.new(class)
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
	print = function() end,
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

local GameConfigModule = fakeRequire(WildRushFolder:FindFirstChild("GameConfig"))
-- refonte A : percuter un animal sauvage tue desormais (cause b). Les bots de ce banc ne savent pas esquiver les animaux
-- (ils testent le saut, le lasso, le boss, les iles...) : collisions ANIMALES neutralisees (corps d'animal de largeur
-- negative ; les obstacles tuent toujours) jusqu'au test dedie en fin de fichier, qui les retablit et verifie la regle
-- sur le vrai serveur.
local savedAnimalHalfWidth = GameConfigModule.Hitbox.AnimalHalfWidth
GameConfigModule.Hitbox.AnimalHalfWidth = -1e6
GameConfigModule.TestUnlockAll = false -- scenarios de progression : profil vierge (mode test desactive)
GameConfigModule.Tutorial.Enabled = false -- tutoriel desactive pour les scenarios herites ; les scenarios « tutoriel » (fin du fichier) l'activent
local SHIPPED_ZOO_PAUSE = GameConfigModule.Pause.Zoo
GameConfigModule.Pause.Zoo = true -- scenarios de course herites : sans bateau (le zoo-bateau est teste aux scenarios 6e et 6h)

-- DEMARRAGE DU SERVEUR -------------------------------------------------------------------------------------

local serverScript
for _, c in ipairs(ServerScriptService:GetChildren()) do
	if c.ClassName == "Script" then
		serverScript = c
	end
end
assert(serverScript, "WildRushServer introuvable")
do
	local fn = luau.load(contents[sources[serverScript]], {
		debugName = "WildRushServer",
		environment = withScript(serverScript),
	})
	task.spawn(fn)
end
advance(0.2)
check("serveur demarre sans erreur", #warnings == 0)
do
	-- apercus boutique : dossier cree au demarrage, noms = especes de ShopPreview.names(), repli procedural (assets indisponibles)
	local ShopPreviewMod = require("../src/ReplicatedStorage/WildRush/ShopPreview")
	local folder = ReplicatedStorage:FindFirstChild(ShopPreviewMod.FOLDER)
	check("apercus boutique : dossier cree", folder ~= nil)
	local names = ShopPreviewMod.names()
	local allThere, allAnchored = folder ~= nil, folder ~= nil
	for _, n in ipairs(names) do
		local m = folder and folder:FindFirstChild(n)
		if not m then
			allThere = false
		else
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") and not d.Anchored then
					allAnchored = false
				end
				if d:IsA("Script") or d:IsA("LocalScript") then
					allAnchored = false
				end
			end
		end
	end
	check("apercus boutique : un modele par espece (repli procedural sans asset)", allThere and #names >= 1)
	check("apercus boutique : modeles ancres et sans script", allAnchored)
	check(
		"apercus boutique : espece inconnue absente (client = repli)",
		folder ~= nil and folder:FindFirstChild("Inconnu") == nil
	)
end

local Remotes = WildRushFolder:FindFirstChild("Remotes")
check("Remotes crees", Remotes ~= nil and Remotes:FindFirstChild("Update") ~= nil)
local UpdateRemote, RunRemote = Remotes.Update, Remotes.Run
local function fire(remote, player, ...)
	remote.OnServerEvent:Fire(player, ...)
end
local function events(player, action)
	local out = {}
	for _, e in ipairs(rawget(UpdateRemote, "_fired")) do
		if e[1] == player and (action == nil or e[2] == action) then
			table.insert(out, e)
		end
	end
	return out
end

-- fluidite (C) : le serveur ne deplace plus les modeles des sauvages ; leur position publiee (ce que le client affiche,
-- WildSync : attribut WS, repere monde) remplace le pivot du modele pour le bot et les controles d'errance
local function wildPos(m)
	local ws = rawget(m, "_attrs").WS
	if ws ~= nil then
		local wv = rawget(m, "_attrs").WV
		return wv and ws + wv * 0.05 or ws -- instantane de 0 a 0,1 s : extrapole de 50 ms en moyenne (comme WildView)
	end
	return m:GetPivot().Position
end

local function trackFolder(player)
	local tracks = workspace.WildRushWorld.Tracks
	return tracks:FindFirstChild(tostring(player.UserId))
end

-- SCENARIO 1 : connexion, chargement, depart de course ---------------------------------------------------------

local alice = join(1001, "Alice")
advance(1)
check("profil charge : message Loaded envoye", #events(alice, "Loaded") >= 1)
check("piste privee creee", trackFolder(alice) ~= nil)

fire(RunRemote, alice)
advance(0.1)
check("course demarree (RunStarted)", #events(alice, "RunStarted") == 1)
local root = alice.Character.HumanoidRootPart
check("cavalier ancre au depart", root.Anchored == true)

-- SCENARIO 2 : course avec esquive (bot simple), saut et lasso ----------------------------------------------------

local Move, Jump, Tame = Remotes.Move, Remotes.Jump, Remotes.Tame
fire(Move, alice, 1)
advance(0.5)
fire(Move, alice, 0)
local startZ = root.CFrame.Position.Z
fire(Jump, alice)
advance(1.5)
check("la course avance (Z diminue)", root.CFrame.Position.Z < startZ - 5)
check("pas d'erreur pendant la course", #warnings == 0)

-- le joueur continue sans rien faire : il finira par heurter un obstacle ou par tomber (saut sans cible) ; jamais par la colere
local ended
for _ = 1, 120 do
	advance(1)
	if #events(alice, "RunEnded") > 0 then
		ended = events(alice, "RunEnded")[1][3]
		break
	end
	-- tente un saut a intervalles reguliers (sans cible : chute)
	fire(Tame, alice, true)
	fire(Tame, alice, false)
end
check("la course se termine (obstacle/chute) en moins de 120 s sans pilotage", ended ~= nil)
if ended then
	check("RunEnded : raison valide (jamais la colere)", ended.Reason == "Obstacle" or ended.Reason == "Missed")
	check("RunEnded : distance positive", ended.Distance > 0)
	-- v103 : une course sous le seuil d'exploration (Savane 1 : 150 m) n'est pas comptee et le dit ; au-dela, aucun message
	local tooShort = 0
	for _, e in ipairs(events(alice, "Message")) do
		if tostring(e[3]):find("Course trop courte", 1, true) then
			tooShort += 1
		end
	end
	check(
		"RunEnded : message « course trop courte » seulement sous 150 m",
		(tooShort == 0) or (tooShort == 1 and ended.Distance < 150)
	)
end
check("aucune erreur de course (pcall Heartbeat)", #warnings == 0)
if #warnings > 0 then
	for _, w in ipairs(warnings) do
		print("  warn: " .. w)
	end
end

-- SCENARIO 2b : un bot pilote une vraie partie (esquive les obstacles, lasse les animaux) ----------------------------

local flightStats = { maxStep = 0, maxRise = 0, samples = 0 }
local ghostStats = { seen = 0, bad = 0 } -- monture fantome du saut : jamais marquee WRMount, jamais de Highlight
local botTame = {} -- [joueur] = { Seen = nombre de Mounted vus, T = instant du dernier }
local function bot(player, seconds, noLeap)
	local r = player.Character.HumanoidRootPart
	local originX = r.CFrame.Position.X
	local folder = trackFolder(player)
	local lastDir, lastJump = 0, -1
	local holding, leapT, capturedAtLeap = false, -1, 0
	-- refonte B : le bot reste en selle jusqu'a la fin du cercle de capture (Captured / TameCancel), au plus TameTime + 1,5 s
	local function taming()
		local mounted = events(player, "Mounted")
		local last = mounted[#mounted]
		if not last then
			return false
		end
		local st = botTame[player] or { Seen = 0, T = now }
		botTame[player] = st
		if #mounted > st.Seen then
			st.Seen, st.T = #mounted, now
		end
		local resolved = #events(player, "Captured") + #events(player, "TameCancel") >= #mounted
		return not resolved and now - st.T < (last[3].TameTime or 3) + 1.5
	end
	local leapsAtLeap, endsAtLeap = 0, 0
	local function step()
		local pos = r.CFrame.Position
		local x, z = pos.X - originX, pos.Z
		-- refonte A : « en l'air » seulement si le serveur a vraiment fait sauter (Leap) et que la course n'est pas finie
		local inAir = holding and #events(player, "Leap") > leapsAtLeap and #events(player, "RunEnded") == endsAtLeap
		if holding then
			local prev = flightStats.prev
			if prev then
				flightStats.maxStep = math.max(flightStats.maxStep, (pos - prev).Magnitude)
			end
			flightStats.maxRise = math.max(flightStats.maxRise, pos.Y - (flightStats.baseY or pos.Y))
			flightStats.samples += 1
			for _, m in ipairs(folder:GetChildren()) do
				if m.Name == "Runaway" then
					ghostStats.seen += 1
					if rawget(m, "_attrs").WRMount ~= nil or m:FindFirstChildOfClass("Highlight") ~= nil then
						ghostStats.bad += 1
					end
				end
			end
		else
			flightStats.baseY = pos.Y
		end
		flightStats.prev = pos
		-- fin du saut : capture reussie, ou manque (la course s'arrete), ou delai depasse
		-- refonte B : l'atterrissage MONTE (Mounted) ; la capture vient apres TameTime s en selle (Captured)
		if holding and (#events(player, "Mounted") > capturedAtLeap or now - leapT > 2.6) then
			holding = false
			fire(Tame, player, false)
		end
		-- obstacles proches devant : choisit un couloir libre, sinon saute
		local blocked = {}
		local mustJump = false
		for _, seg in ipairs(folder:GetChildren()) do
			for _, part in ipairs(seg:GetChildren()) do
				if part.Name == "Obstacle" then
					local cp = part.CFrame.Position
					local ahead = z - cp.Z
					if ahead > -2 and ahead < 38 then
						table.insert(blocked, { x = cp.X - originX, half = part.Size.X / 2 + 2 })
						if ahead < 10 and math.abs(cp.X - originX - x) < part.Size.X / 2 + 2 then
							mustJump = true
						end
					end
				end
			end
		end
		local bossFolder = folder:FindFirstChild("Boss")
		if bossFolder then
			for _, part in ipairs(bossFolder:GetChildren()) do
				if part.Name:find("^Lane") then
					table.insert(blocked, { x = part.CFrame.Position.X - originX, half = part.Size.X / 2 + 2.5 })
				end
			end
		end
		local function free(tx)
			if math.abs(tx) > 20.5 then
				return false -- refonte B : obstacles decales jusqu'au bord de la plaine ; le bot ne longe pas le bord
			end
			for _, b in ipairs(blocked) do
				if math.abs(tx - b.x) < b.half then
					return false
				end
			end
			return true
		end
		local target = x
		if not free(x) and not inAir then
			for off = 2, 28, 2 do -- couloirs de 8 studs, obstacles decales (refonte B) : recherche fine jusqu a ~3,5 couloirs
				if free(x + off) then
					target = x + off
					break
				elseif free(x - off) then
					target = x - off
					break
				end
			end
		end
		-- animaux sauvages devant : saute quand un animal est a bonne distance, puis vise-le en l'air
		local bestAhead, bestDx
		for _, m in ipairs(folder:GetDescendants()) do
			if
				m.ClassName == "Model"
				and rawget(m, "_attrs").AnimalName
				and rawget(m, "_props").__pivot
				and m.Name ~= "Runaway"
				and m.Name ~= "LionAncestral"
				and m.Name ~= "BuffleAlpha"
				and m.Name ~= "ElephantAncestral"
			then
				local pv = wildPos(m)
				local ahead, dx = z - pv.Z, pv.X - originX - x
				if ahead > 6 and ahead < 45 and math.abs(dx) < 26 and (not bestAhead or ahead < bestAhead) then
					bestAhead, bestDx = ahead, dx
				end
			end
		end
		-- refonte A : au sol, toucher un animal sauvage tue (cause b) : le bot ne vise l'animal qu'en l'air
		if bestAhead and inAir then
			target = x + bestDx
		end
		local dir = target > x + 1.5 and 1 or (target < x - 1.5 and -1 or 0)
		if dir ~= lastDir then
			lastDir = dir
			fire(Move, player, dir)
		end
		if
			not holding
			and not noLeap
			and bestAhead
			-- refonte A : depart lent (60 %) et vitesse decroissante en l'air : le saut porte moins loin, le bot vise plus pres
			-- retours v95 (R1) : sauvages plus rapides (20-45 % au lieu de 10-30 %) : on les rattrape moins vite, le bot
			-- saute a moins de 26 studs (avant 30) ; calibrage du bot, les assertions sont inchangees
			and bestAhead > 12
			and bestAhead < 26
			and math.abs(bestDx) < 16
			and now - leapT > 1.2
			and not taming() -- refonte B : rester en selle jusqu'a la fin du cercle de capture
		then
			holding, leapT, capturedAtLeap = true, now, #events(player, "Mounted")
			leapsAtLeap, endsAtLeap = #events(player, "Leap"), #events(player, "RunEnded")
			fire(Tame, player, true)
		end
		-- fusion A+B : sauter = lacher la monture (le cercle de capture en cours est annule) et, sans animal a portee,
		-- retomber au sol = perdu (cause a) : hors mode noLeap, le bot ne saute devant un obstacle que pendant le cercle
		-- termine et avec un animal devant lui
		if mustJump and not holding and now - lastJump > 1 and (noLeap or (bestAhead and not taming())) then
			lastJump = now
			fire(Jump, player)
		end
	end
	advance(seconds, step)
	if holding then
		fire(Tame, player, false)
	end
end

advance(1.2)
fire(RunRemote, alice)
advance(0.1)
local runsBefore = #events(alice, "RunEnded")
bot(alice, 150)
local captured = #events(alice, "Captured")
check("le bot capture au moins un animal en 150 s", captured >= 1)
do
	local allZero = true
	for _, e in ipairs(events(alice, "Captured")) do
		allZero = allZero and e[3].Reward == 0 -- D11 : une capture ne rapporte aucune piece
	end
	check("captures : 0 piece de recompense (D11)", captured >= 1 and allZero)
end
check(
	"Leap puis Rope emis avant chaque capture",
	#events(alice, "Leap") >= captured and #events(alice, "Rope") >= captured
)
check(
	"fantome Runaway : ni attribut WRMount ni Highlight (le client ne le prend jamais pour la monture)",
	ghostStats.seen > 0 and ghostStats.bad == 0
)
check("pas d'erreur pendant la partie du bot", #warnings == 0)
check("course normale : aucun boss", #events(alice, "Boss") == 0)
do
	local cap = events(alice, "Captured")
	local fine = #cap > 0
	for _, e in ipairs(cap) do
		fine = fine and type(e[3].VariantName) == "string" and e[3].Rarity ~= nil and e[3].Reward >= 0
	end
	check("capture : variante, rarete et recompense dans le message", fine)
end
check(
	"saut-lasso : trajectoire continue (pas de teleportation, max "
		.. string.format("%.1f", flightStats.maxStep)
		.. " studs/image)",
	flightStats.samples > 30 and flightStats.maxStep < 4
)
check(
	"saut-lasso : le cavalier s'eleve pendant le saut (+" .. string.format("%.1f", flightStats.maxRise) .. ")",
	flightStats.maxRise > 2
)
local dist = 0
for _, e in ipairs(events(alice, "Hud")) do
	dist = math.max(dist, e[3].Distance)
end
check("le bot parcourt plus de 600 m", dist > 600 or #events(alice, "RunEnded") > runsBefore)
print(
	string.format(
		"  bot : distance max %d, captures %d, fins de course %d",
		dist,
		captured,
		#events(alice, "RunEnded") - runsBefore
	)
)
for _, w in ipairs(warnings) do
	print("  warn: " .. w)
end

-- SCENARIO 2c : zoo, missions, economie branches au serveur ---------------------------------------------------------

local function lastProgress(player)
	local all = events(player, "Progress")
	return all[#all] and all[#all][3]
end
advance(1)
fire(Remotes.ProgressRequest, alice)
advance(0.5)
local view = lastProgress(alice)
check("Progress : vue envoyee", view ~= nil and view.Zoo ~= nil and view.Missions ~= nil)
if view then
	check("zoo : le buffle de depart a son habitat", view.Zoo.Buffalo ~= nil and view.Zoo.Buffalo.Level == 1)
	check("zoo : chaque espece capturee a un habitat", captured == 0 or (function()
		-- refonte B : chaque espece CAPTUREE (cercle complete) a son habitat (le buffle de depart en a deja un)
		for _, e in ipairs(events(alice, "Captured")) do
			if view.Zoo[e[3].Animal] == nil then
				return false
			end
		end
		return view.Zoo.Buffalo ~= nil
	end)())
	check(
		-- v98 S4 : 18 succes (4 historiques + 14 par paliers) ; les quotidiennes ont une difficulte 1, 2, 3 etoiles
		"missions : 3 quotidiennes (1 a 3 etoiles), 5 hebdomadaires, 3 bonus et 18 succes visibles",
		#view.Daily == 3
			and view.Daily[1].stars == 1
			and view.Daily[3].stars == 3
			and #view.Weekly == 5
			and #view.Bonuses == 3
			and #view.Missions == 18
			and view.Challenges == nil
	)
end
check(
	"fin de course : bonus de distance verse",
	(function()
		local e = events(alice, "RunEnded")[1]
		return e ~= nil and e[3].Bonus ~= nil and e[3].Bonus >= 0
	end)()
)

-- une amelioration sans assez de pieces est refusee ; le solde ne change pas
local coinsBefore = lastProgress(alice).Coins
fire(Remotes.ZooAction, alice, { action = "upgrade", species = "Buffalo" })
advance(0.5)
local afterFail = lastProgress(alice)
local BUFFALO_L2 = 80 -- Habitats.upgradeCost("Buffalo", 2) : classe Common x ile 1 x niveau 2
if coinsBefore < BUFFALO_L2 then
	check("amelioration refusee faute de pieces", afterFail.Coins == coinsBefore and afterFail.Zoo.Buffalo.Level == 1)
else
	check(
		"amelioration payee : -80 pieces, niveau 2",
		afterFail.Coins == coinsBefore - BUFFALO_L2 and afterFail.Zoo.Buffalo.Level == 2
	)
	local habitatMission
	for _, m in ipairs(afterFail.Missions) do
		if m.id == "p_habitat" then
			habitatMission = m
		end
	end
	check("amelioration : mission p_habitat terminee", habitatMission ~= nil and habitatMission.status ~= "active")
	fire(Remotes.MissionClaim, alice, "p_habitat")
	advance(0.5)
	local claimed = lastProgress(alice)
	check(
		"mission reclamee : +250 pieces + 1 ancienne gemme convertie (100), plus de gemmes",
		claimed.Coins == afterFail.Coins + 350 and claimed.Gems == nil
	)
	fire(Remotes.MissionClaim, alice, "p_habitat")
	advance(0.5)
	check(
		"mission reclamee deux fois : une seule recompense",
		lastProgress(alice).Coins == claimed.Coins and lastProgress(alice).Gems == nil
	)
	afterFail = lastProgress(alice)
end
coinsBefore = afterFail.Coins

-- arguments hostiles sur les nouveaux remotes
for _, bad in ipairs({ "x", 0 / 0, math.huge, {}, true, "Dragon", "../Coins" }) do
	advance(0.3)
	fire(Remotes.ZooAction, alice, { action = "upgrade", species = bad })
	fire(Remotes.MissionClaim, alice, bad)
end
advance(1)
check(
	"remotes zoo/missions : arguments hostiles sans erreur",
	(function()
		for _, w in ipairs(warnings) do
			if w:find("ERREUR THREAD") or w:find("erreur de course") then
				return false
			end
		end
		return true
	end)()
)
check("remotes hostiles : pieces inchangees", lastProgress(alice).Coins == coinsBefore)

-- collecte du zoo : le gain est celui calcule par le serveur (revenu en attente), pas une valeur du client
local pending = 0
for _, h in pairs(lastProgress(alice).Zoo) do
	pending += h.Pending
end
advance(0.5)
fire(Remotes.ZooAction, alice, { action = "collect", gained = 999999 })
advance(0.5)
local gained = lastProgress(alice).Coins - coinsBefore
check(
	"collecte du zoo : gain serveur (" .. gained .. " pour " .. pending .. " en attente)",
	gained >= pending and gained <= pending + 8
)

-- SCENARIO 3 : sauvegarde ---------------------------------------------------------------------------------

advance(2)
local saved = dsData["WildRush_PlayerData_V2"] and dsData["WildRush_PlayerData_V2"]["Player_1001"]
check("sauvegarde V2 ecrite a la fin de course", saved ~= nil)
if saved then
	check("record enregistre", saved.BestDistance and saved.BestDistance > 0)
	check("Version presente", saved.Version ~= nil)
	check(
		"sauvegarde : Variants present, avec la variante de base",
		type(saved.Variants) == "table" and table.find(saved.Variants, "Buffalo_Base") ~= nil
	)
	do
		local capturedIds = {}
		for _, e in ipairs(events(alice, "Captured")) do
			capturedIds[e[3].VariantName] = true
		end
		local allSaved = true
		for _, name in ipairs({ "x" }) do
			allSaved = allSaved
		end
		-- retours v98 S7 : le zebre n'apparait plus avant 250 m ; le bot (une course) peut ne capturer que des buffles
		-- deja possedes. L'ancien seuil fixe (>= 2 variantes) devient : chaque NOUVEAUTE capturee est enregistree (en plus
		-- du buffle de depart). L'enregistrement d'une nouvelle espece est verifie sur le vrai serveur par
		-- tests/captureconnue.luau (Zebra_Base au profil).
		local newOnes = {}
		for _, e in ipairs(events(alice, "Captured")) do
			if e[3].New == true then
				newOnes[tostring(e[3].Animal) .. "/" .. tostring(e[3].VariantName)] = true
			end
		end
		local nNew = 0
		for _ in pairs(newOnes) do
			nNew += 1
		end
		check(
			"sauvegarde : variantes capturees enregistrees (" .. #saved.Variants .. ", nouveautes " .. nNew .. ")",
			#saved.Variants >= 1 + nNew
		)
	end
	check("sauvegarde : Zoo present", type(saved.Zoo) == "table" and saved.Zoo.habitats.Buffalo ~= nil)
	check(
		"sauvegarde : Missions presentes (succes + cycle jour / semaine)",
		type(saved.Missions) == "table"
			and saved.Missions.cycle ~= nil
			and saved.Missions.cycle.dDay ~= nil
			and saved.Missions.cycle.wWeek ~= nil
	)
end

-- SCENARIO 4 : rejouer 3 fois (reset de piste, recyclage, pas de fuite d'instances) ---------------------------------

local function countParts(player)
	return #trackFolder(player):GetDescendants()
end
local counts = {}
for run = 1, 3 do
	advance(1.2) -- cooldown de depart
	local before = #events(alice, "RunStarted")
	local endedBefore = #events(alice, "RunEnded")
	fire(RunRemote, alice)
	advance(0.1)
	check("rejouer " .. run .. " : RunStarted", #events(alice, "RunStarted") == before + 1)
	for _ = 1, 60 do
		advance(1)
		if #events(alice, "RunEnded") > endedBefore then
			break
		end
	end
	counts[run] = countParts(alice)
end
check("pas de fuite d'instances entre les parties", math.abs(counts[3] - counts[1]) <= counts[1] * 0.5 + 50)
check("aucune erreur apres 4 parties", #warnings == 0)

-- SCENARIO 5 : DataStore en panne -> pas d'ecriture, pas de plantage -------------------------------------------------

local bob = join(2002, "Bob")
dsFail = true
advance(1)
local writesBefore = dsWrites
fire(RunRemote, bob)
advance(30)
check("DataStore en panne : le jeu ne plante pas", #warnings == 0 or (function()
	for _, w in ipairs(warnings) do
		if w:find("ERREUR THREAD") or w:find("erreur de course") then
			return false
		end
	end
	return true
end)())
check("profil en echec : aucune ecriture", dsWrites == writesBefore)
dsFail = false

-- SCENARIO 6 : deconnexion en pleine course -----------------------------------------------------------------------

local carol = join(3003, "Carol")
advance(2)
fire(RunRemote, carol)
advance(2)
leave(carol)
advance(2)
check("deconnexion en course : piste nettoyee", trackFolder(carol) == nil)
check(
	"deconnexion en course : pas d'erreur",
	(function()
		for _, w in ipairs(warnings) do
			if w:find("ERREUR THREAD") or w:find("erreur de course") then
				return false
			end
		end
		return true
	end)()
)

-- SCENARIO 6b : combat contre le Lion ancestral (3 phases) -----------------------------------------------------------

local LionBossModule = fakeRequire(WildRushFolder:FindFirstChild("LionBoss"))
local SAVANNA_TEN =
	{ "Buffalo", "Zebra", "Elephant", "Giraffe", "Lion", "Ostrich", "Vulture", "Leopard", "Hyena", "Cheetah" }
-- tables v95 (R12) : niveau 5 de la Savane rempli HORS boss = 70 explorations, 12 000 pieces, 6 animaux montes dans une
-- course, 3 courses de 1 500 m, 3 variantes de Savane (les niveaux 1 a 4 sont acquis par la migration des anciennes regles)
-- v103 (« plus d'explorations ») : le niveau 5 demande 112 explorations cumulees (70 avant) ; le reste est inchange.
local function savannaL5Stats()
	return {
		Savanna = {
			Explorations = 112,
			CoinsEarned = 12000,
			RunMax = { DistinctAnimals = 6, Distance = 1500, Swaps = 0, Survival = 0, CleanRuns = 5 },
			DistRuns = { ["300"] = 112, ["500"] = 112, ["1000"] = 10, ["1500"] = 3 },
		},
	}
end
local SAVANNA_L5_VARIANTS = { "Buffalo_Base", "Buffalo_Cendre", "Buffalo_Roux", "Buffalo_Dore" }

-- IMPL-HABITATS-NIVEAUX : les niveaux demandent des ameliorations d'habitats (Savane 2 : Buffle niveau 2 ; Savane 4 :
-- Elephant niveau 3 et 8 ameliorations ; Savane 5 : 20 ameliorations ; Jungle 5 : 26 ameliorations, Hippopotame 4,
-- Gorille 3). Un profil « niveau rempli » a donc aussi un zoo sauvegarde a la hauteur (store du zoo, comme 6i).
local function zooHabitats(levels)
	local out = {}
	for id, level in pairs(levels) do
		out[id] = { level = level, decor = {}, style = "safari" }
	end
	return out
end
local SAVANNA_ZOO_20 = { -- 3+3+3+2+2+2+2+1+1+1 = 20 ameliorations
	Buffalo = 4,
	Zebra = 4,
	Elephant = 4,
	Giraffe = 3,
	Ostrich = 3,
	Hyena = 3,
	Lion = 3,
	Vulture = 2,
	Leopard = 2,
	Cheetah = 2,
}
local JUNGLE_ZOO_26 = { -- 6 x 3 + 4 x 2 = 26 ameliorations
	Gorilla = 4,
	Hippo = 4,
	Crocodile = 4,
	Boar = 4,
	Parrot = 4,
	Toucan = 4,
	Tiger = 3,
	Rhino = 3,
	Jaguar = 3,
	Anaconda = 3,
}
local function seedZoo(userId, levels)
	dsData["WildRush_Zoo_V1"] = dsData["WildRush_Zoo_V1"] or {}
	dsData["WildRush_Zoo_V1"]["Zoo_" .. userId] = {
		version = 1,
		habitats = zooHabitats(levels),
		inventory = {},
		cash = 0,
		lastTick = 1700000000 + math.floor(now),
		ticket = 0,
	}
end

-- profil dont le niveau 5 de la savane est rempli HORS boss (le boss est la derniere condition du niveau)
local function unlockBoss(userId, extra)
	dsData["WildRush_PlayerData_V2"] = dsData["WildRush_PlayerData_V2"] or {}
	local profile = {
		Version = 2,
		Coins = 0,
		Discovered = { table.unpack(SAVANNA_TEN) },
		CapturedSpecies = { table.unpack(SAVANNA_TEN) },
		Explorations = 20,
		RunMax = { DistinctAnimals = 4, Distance = 0, Swaps = 0 },
		IslandStats = savannaL5Stats(),
		BestDistance = 0,
		ZoneUnlocked = { "Savanna" },
		Variants = { table.unpack(SAVANNA_L5_VARIANTS) },
	}
	for k, v in pairs(extra or {}) do
		profile[k] = v
	end
	dsData["WildRush_PlayerData_V2"]["Player_" .. userId] = profile
	seedZoo(userId, SAVANNA_ZOO_20) -- IMPL-HABITATS-NIVEAUX : 20 ameliorations de Savane (niveau 5 hors boss)
end

-- niveau 5 non rempli : la mission boss est refusee (course normale, aucun boss)
do
	GameConfigModule.Boss.MissionDistance = 100
	local locked = join(4999, "Locked")
	advance(1.5)
	fire(RunRemote, locked, "Boss")
	advance(0.1)
	local started = events(locked, "RunStarted")[1]
	check("mission boss verrouillee : course normale", started ~= nil and started[3].BossMission == false)
	advance(20)
	check("mission boss verrouillee : aucun boss", #events(locked, "Boss") == 0)
end

-- combat de reference : le bot garde le buffle (categorie Steady) ; les epreuves du test demandent Steady pour que le bot
-- gagne sans changer de monture (les vraies categories Heavy / High / Swift sont testees dans tests/lionboss.luau).
GameConfigModule.Boss.MissionDistance = 100
local realPhases = {}
for i, phase in ipairs(LionBossModule.CONFIG.Phases) do
	realPhases[i] = { Hp = phase.Hp, Steps = {} }
	phase.Hp = 1
	for j, spec in ipairs(phase.Pattern) do
		if spec.Kind == "trial" then
			realPhases[i].Steps[j] = spec.Steps
			spec.Steps = { "Steady" }
			spec.StepTime = 1.5
		else
			spec.Telegraph = spec.Telegraph + 0.9 -- laisse le bot (deplacement lateral limite) esquiver les couloirs
		end
	end
end
local dan
local attempts = 0
repeat
	attempts += 1
	unlockBoss(5005 + attempts, { Trophies = { "BuffleAlpha", "ElephantAncestral" } })
	dan = join(5005 + attempts, "Dan" .. attempts)
	advance(1.5)
	fire(RunRemote, dan, "Boss")
	advance(0.1)
	bot(dan, 160, true)
	local won = false
	for _, e in ipairs(events(dan, "Boss")) do
		won = won or e[3].Phase == "Defeated"
	end
	if won then
		break
	end
until attempts >= 10
print("  boss : victoire apres " .. attempts .. " joueur(s)-bot")
local bossMsgs = events(dan, "Boss")
local phases, stages, defeated = {}, {}, nil
for _, e in ipairs(bossMsgs) do
	phases[e[3].Phase] = (phases[e[3].Phase] or 0) + 1
	if e[3].Phase == "Stage" then
		table.insert(stages, e[3].Stage)
	elseif e[3].Phase == "Defeated" then
		defeated = e[3]
	end
end
check("boss : annonce Start", (phases.Start or 0) >= 1)
check("boss : charges annoncees puis executees", (phases.Telegraph or 0) >= 1 and (phases.Charge or 0) >= 1)
check(
	"boss : epreuves de monture annoncees puis resolues",
	(phases.Trial or 0) >= 1 and (phases.TrialResult or 0) >= 1 and (phases.Damage or 0) >= 1
)
check("boss : trois phases dans l'ordre", table.concat(stages, ",") == "1,2,3")
check("boss : pauses entre les phases", (phases.PhaseBreak or 0) == 2)
check("boss : le bot a survecu et vaincu le Lion ancestral", (phases.Defeated or 0) >= 1)
local ended = events(dan, "RunEnded")
if (phases.Defeated or 0) == 0 and #ended > 0 then
	print(
		"  boss : course terminee par "
			.. tostring(ended[1][3].Reason)
			.. " apres "
			.. tostring(ended[1][3].Distance)
			.. " m"
	)
end
check("boss : phases dans l'ordre (Telegraph >= Charge)", (phases.Telegraph or 0) >= (phases.Charge or 0))
if (phases.Defeated or 0) >= 1 then
	local v = lastProgress(dan)
	local mission
	for _, m in ipairs(v and v.Missions or {}) do
		if m.id == "p_boss" then
			mission = m
		end
	end
	check("boss : mission p_boss terminee", mission ~= nil and mission.status ~= "active")
	check(
		"boss : premiere victoire annoncee avec ses recompenses",
		defeated.Rewards ~= nil
			and defeated.Rewards.First == true
			and defeated.Rewards.JungleUnlocked == true
			and defeated.Rewards.Animal == "LionAncestral"
			and defeated.Rewards.Trophy == "LionAncestral"
	)
	check(
		"boss : premiere victoire du boss final = aucun bonus de boss (la recompense du niveau 5 est versee a part)",
		defeated.Reward == LionBossModule.REWARD.FirstBonus
			and LionBossModule.REWARD.FirstBonus == 0
			and defeated.Coins >= defeated.Reward
	)
	check(
		"boss : vue de progression = jungle, trophee, animal exclusif",
		v ~= nil
			and v.JungleUnlocked == true
			and table.find(v.Trophies, "LionAncestral") ~= nil
			and table.find(v.ExclusiveAnimals, "LionAncestral") ~= nil
	)
	local stored = dsData["WildRush_PlayerData_V2"]["Player_" .. (5005 + attempts)]
	check(
		"boss : victoire ecrite dans la sauvegarde (jungle definitive)",
		stored ~= nil
			and stored.JungleUnlocked == true
			and stored.Trophies ~= nil
			and table.find(stored.Trophies, "LionAncestral") ~= nil
			and (stored.Bosses or 0) >= 1
	)
end
check(
	"boss : aucune erreur serveur",
	(function()
		for _, w in ipairs(warnings) do
			if w:find("ERREUR THREAD") or w:find("erreur de course") then
				return false
			end
		end
		return true
	end)()
)

-- vraies epreuves : le bot garde le buffle (Steady) alors que l'epreuve de la phase 1 demande Heavy -> il est blesse puis tombe
for i, phase in ipairs(LionBossModule.CONFIG.Phases) do
	phase.Hp = realPhases[i].Hp
	for j, steps in pairs(realPhases[i].Steps) do
		phase.Pattern[j].Steps = steps
		phase.Pattern[j].StepTime = 1.5
	end
end
do
	-- refonte A : 3 credits de revive pour que le bot (qui garde sa monture) atteigne l'epreuve malgre un choc de conduite ;
	-- la defaite contre le boss n'en consomme jamais
	unlockBoss(6101, { Trophies = { "BuffleAlpha", "ElephantAncestral" }, Revives = 3 })
	local gus = join(6101, "Gus")
	advance(1.5)
	fire(RunRemote, gus, "Boss")
	advance(0.1)
	bot(gus, 160, true)
	local sawTrial, sawFail, sawWound, sawDefeat = false, false, false, false
	for _, e in ipairs(events(gus, "Boss")) do
		sawTrial = sawTrial or (e[3].Phase == "Trial" and e[3].Need == "Heavy")
		sawFail = sawFail or (e[3].Phase == "TrialResult" and e[3].Ok == false)
		sawWound = sawWound or e[3].Phase == "Wound"
		sawDefeat = sawDefeat or e[3].Phase == "Defeated"
	end
	check("boss reel : la phase 1 demande une monture lourde", sawTrial)
	check("boss reel : mauvaise monture = echec et blessure", sawFail and sawWound)
	check("boss reel : un buffle ne vainc pas le boss", not sawDefeat)
	check("boss reel : la course se termine par la defaite", #events(gus, "RunEnded") >= 1)
	local stored = dsData["WildRush_PlayerData_V2"]["Player_6101"]
	check("boss reel : defaite = jungle toujours fermee", stored == nil or stored.JungleUnlocked ~= true)
end
-- premier boss propose a un joueur sans trophee : le Buffle alpha (le Lion n'arrive qu'apres les deux autres)
do
	-- niveau 3 valide (migration), niveau 5 non rempli : defi facultatif propose (tables v95 : compteurs par ile a 10)
	unlockBoss(6201, { Explorations = 10, IslandStats = { Savanna = { Explorations = 10 } } })
	-- decale le germe de piste (derive de l'heure simulee) : l'offre de revive plus longue decalait l'horloge, puis la fusion
	-- des caisses d'argent (D11) l'a decalee encore ; avec advance(1) la piste tuait Hal avant le boss (offre de revive =
	-- course gelee, jamais de phase 1) : advance(3) donne une piste qui laisse atteindre la phase 1.
	advance(3)
	local hal = join(6201, "Hal")
	advance(1.5)
	-- v87 (densite d'animaux x2-x4, nouveaux germes) : le test ne depend plus de la piste tiree. Le joueur ne pilote pas ;
	-- les obstacles de SA piste sont retires pendant l'approche du boss (on teste l'ordre des boss, pas l'esquive).
	local TrackB = fakeRequire(ServerScriptService:FindFirstChild("Services"):FindFirstChild("Track"))
	local origLiveB = TrackB.LiveSegments
	TrackB.LiveSegments = function(self)
		local out = origLiveB(self)
		if self.Player ~= hal then
			return out
		end
		local clean = {}
		for _, seg in ipairs(out) do
			table.insert(clean, { Animals = seg.Animals, Obstacles = {}, Crates = seg.Crates })
		end
		return clean
	end
	fire(RunRemote, hal, "Boss")
	advance(8)
	TrackB.LiveSegments = origLiveB
	local startMsg, stageMsg
	for _, e in ipairs(events(hal, "Boss")) do
		if e[3].Phase == "Start" and not startMsg then
			startMsg = e[3]
		elseif e[3].Phase == "Stage" and not stageMsg then
			stageMsg = e[3]
		end
	end
	check(
		"boss suivant : le Buffle alpha ouvre la serie",
		startMsg ~= nil and startMsg.Id == "BuffleAlpha" and startMsg.Hearts == 4 and startMsg.Stages == 2
	)
	check("boss suivant : phase 1 du Buffle alpha", stageMsg ~= nil and stageMsg.Name == "La poussée")
	local v = lastProgress(hal)
	check(
		"boss suivant : la vue de progression nomme le boss",
		v == nil or v.BossName == nil or v.BossName == "Buffle alpha"
	)
end
-- un joueur immobile se fait ecraser (la charge touche, un saut n'esquive pas)
unlockBoss(6006, { Trophies = { "BuffleAlpha", "ElephantAncestral" } })
local fay = join(6006, "Fay")
advance(1.5)
fire(RunRemote, fay, "Boss")
advance(60)
local fayEnd = events(fay, "RunEnded")
check("boss : un joueur immobile termine sa course", #fayEnd >= 1)
GameConfigModule.Boss.MissionDistance = 500

-- jungle fermee tant que le boss n'est pas vaincu : aucun message de zone « Jungle » pour le premier bot
do
	local sawJungle = false
	for _, e in ipairs(events(alice, "Zone")) do
		sawJungle = sawJungle or tostring(e[3]):find("Jungle") ~= nil
	end
	for _, e in ipairs(events(alice, "TrackZone")) do
		sawJungle = sawJungle or tostring(e[3] and e[3].Name or ""):find("Jungle") ~= nil
	end
	check("jungle fermee : aucune zone jungle annoncee avant la victoire", not sawJungle)
end

-- SCENARIO 8 : le client (interface) rejoue les messages serveur et ouvre les panneaux -------------------------------

do
	local scriptsFolder = Inst.new("Folder")
	scriptsFolder.Name = "StarterPlayerScripts"
	local clientInst = Inst.new("LocalScript")
	clientInst.Name = "WildRushClient"
	clientInst.Parent = scriptsFolder
	sources[clientInst] = ROOT .. "StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua"
	contents[sources[clientInst]] = fs.readFile(sources[clientInst])
	local fxInst = Inst.new("ModuleScript")
	fxInst.Name = "FlightFX"
	fxInst.Parent = scriptsFolder
	sources[fxInst] = ROOT .. "StarterPlayer/StarterPlayerScripts/FlightFX.lua"
	contents[sources[fxInst]] = fs.readFile(sources[fxInst])
	-- AnimalAnimator : module purement visuel (RenderStepped + Motor6D) ; remplace par un module vide dans le faux runtime.
	-- Sa syntaxe est verifiee par tests/syntax.luau, sa logique de pose par tests/animrig.luau.
	local animInst = Inst.new("ModuleScript")
	animInst.Name = "AnimalAnimator"
	animInst.Parent = scriptsFolder
	sources[animInst] = "stub/AnimalAnimator.lua"
	contents[sources[animInst]] = "return { start = function() end }"
	local questModelInst = Inst.new("ModuleScript")
	questModelInst.Name = "QuestModel"
	questModelInst.Parent = scriptsFolder
	sources[questModelInst] = ROOT .. "StarterPlayer/StarterPlayerScripts/QuestModel.lua"
	contents[sources[questModelInst]] = fs.readFile(sources[questModelInst])
	local zooUiInst = Inst.new("ModuleScript")
	zooUiInst.Name = "ZooUI"
	zooUiInst.Parent = scriptsFolder
	sources[zooUiInst] = ROOT .. "StarterPlayer/StarterPlayerScripts/ZooUI.lua"
	contents[sources[zooUiInst]] = fs.readFile(sources[zooUiInst])
	-- modules d'ecran du client (carte et bloc-notes des missions) et leurs modeles purs
	for _, name in ipairs({
		"MapModel",
		"CrateUI",
		"MapUI",
		"MissionsModel",
		"MissionsUI",
		"SceneryClient",
		"BiomeLighting",
		"TutorialUI",
		"ShopUI",
		"RideFX",
		"RenderDiag",
		"RiderGear",
		"HubZoo",
		"LaunchCannon",
		"UiKit",
		"ReviveUI",
		"EndScreenUI",
		"HubPanel",
		"BossHud",
		"Controls",
		"RaceFX",
		"HubMenu",
		"AlbumUI",
		"HubGuideUI",
		"TameRing",
		"PauseUI",
		"NewBadge",
		"CalendarUI", -- calendrier de retour (nouveau module client, charge par le client complet)
		"PenSelect", -- enclos cliquables (IMPL-ENCLOS-CLIC), charge par le client complet
	}) do
		local inst = Inst.new("ModuleScript")
		inst.Name = name
		inst.Parent = scriptsFolder
		sources[inst] = ROOT .. "StarterPlayer/StarterPlayerScripts/" .. name .. ".lua"
		contents[sources[inst]] = fs.readFile(sources[inst])
	end
	rawget(Players, "_ext").LocalPlayer = alice
	workspace.CurrentCamera.CFrame = roblox.CFrame.new(0, 10, 10)
	workspace.CurrentCamera.FieldOfView = 70
	local before = #warnings
	local fn =
		luau.load(contents[sources[clientInst]], { debugName = "WildRushClient", environment = withScript(clientInst) })
	task.spawn(fn)
	advance(0.3)
	local gui = alice.PlayerGui:FindFirstChild("WildRushUI")
	check("client : interface creee", gui ~= nil)
	check("client : demarre sans erreur", #warnings == before)
	if gui then
		-- rejoue tous les messages serveur recus par ce joueur
		local replayed = 0
		local firstReal = nil -- audit G7 : etat de l'ecran juste apres la premiere vraie course (hors tutoriel)
		for _, e in ipairs(rawget(UpdateRemote, "_fired")) do
			if e[1] == alice then
				UpdateRemote.OnClientEvent:Fire(e[2], e[3])
				replayed += 1
				if not firstReal and e[2] == "RunStarted" and not (type(e[3]) == "table" and e[3].Tutorial) then
					local h, m = gui:FindFirstChild("ControlsHelp"), gui:FindFirstChild("Message")
					firstReal = {
						HelpVisible = h and h.Visible,
						HelpText = h and h.Text or "",
						MsgVisible = m and m.Visible,
						MsgText = m and m.Text or "",
					}
				end
			end
		end
		check(
			"client : premiere vraie course : aide en deux lignes avec la regle (retombe sur un animal)",
			firstReal ~= nil
				and firstReal.HelpVisible == true
				and firstReal.HelpText:find("\n", 1, true) ~= nil
				and firstReal.HelpText:find("Retombe sur un animal", 1, true) ~= nil
		)
		check(
			"client : premiere vraie course : rappel « Retombe sur un animal ! »",
			firstReal ~= nil and firstReal.MsgVisible == true and firstReal.MsgText == "Retombe sur un animal !"
		)
		advance(0.3)
		check("client : " .. replayed .. " messages serveur rejoues sans erreur", #warnings == before)
		-- retour v95 R4 : tracker d'objectif, bouton « ? Aide » et cartes du guide crees ; texte court
		do
			local tracker = gui:FindFirstChild("ObjectiveTracker")
			check(
				"client : tracker d'objectif cree (texte court) et bouton « ? Aide »",
				tracker ~= nil
					and type(tracker.Text) == "string"
					and #tracker.Text <= 60
					and gui:FindFirstChild("HelpButton") ~= nil
					and gui:FindFirstChild("GuideVeil") ~= nil
			)
			-- drapeaux recus : accueil pas encore vu -> cartes proposees au bateau (sans panneau), Passer les ferme
			UpdateRemote.OnClientEvent:Fire("GuideFlags", { MenuIntro = false, VariantIntro = true })
			UpdateRemote.OnClientEvent:Fire("Hub", { Enabled = true, Center = roblox.Vector3.new(0, 0, 0), Span = 40 })
			advance(0.6)
			local veil = gui:FindFirstChild("GuideVeil")
			local shown = veil and veil.Visible == true
			local cardTitle = veil and veil:FindFirstChild("CardTitle", true)
			check(
				"client : accueil des menus montre au bateau (1re carte « Jouer »)",
				shown and cardTitle and cardTitle.Text == "Jouer"
			)
			-- retour v98 S1 : anneau sur la cible, dans le repere du voile (AbsolutePosition mesure SOUS la barre Roblox).
			-- Faux Instances : barre de 58 px ; le bouton JOUER est a y = 400 a l'ecran, donc AbsolutePosition.Y = 342 et le
			-- voile (plein ecran, IgnoreGuiInset) a AbsolutePosition.Y = -58. L'ancien calcul posait l'anneau 58 px trop haut.
			-- La cible bouge ensuite (fin d'animation / rotation) : l'anneau suit a l'image suivante.
			do
				local play = gui:FindFirstChild("Play")
				local ring = veil and veil:FindFirstChild("TargetRing")
				rawget(play, "_props").AbsolutePosition = roblox.Vector2.new(100, 400 - 58)
				rawget(play, "_props").AbsoluteSize = roblox.Vector2.new(200, 60)
				rawget(veil, "_props").AbsolutePosition = roblox.Vector2.new(0, -58)
				advance(0.05)
				check(
					"S1 : anneau du guide cale sur JOUER (y local 400 - 6, pas 342 - 6), inset 58 px",
					ring ~= nil
						and ring.Visible == true
						and ring.Position.Y.Offset == 394
						and ring.Position.X.Offset == 94
						and ring.Size.X.Offset == 212
						and ring.Size.Y.Offset == 72
				)
				rawget(play, "_props").AbsolutePosition = roblox.Vector2.new(140, 300 - 58)
				advance(0.05)
				check(
					"S1 : la cible bouge -> l'anneau suit (recalcul a chaque image)",
					ring.Position.Y.Offset == 294 and ring.Position.X.Offset == 134
				)
				local card = veil:FindFirstChild("GuideCard")
				local cr = {
					x = card.Position.X.Offset,
					y = card.Position.Y.Offset,
					w = card.Size.X.Offset,
					h = card.Size.Y.Offset,
				}
				check(
					"S1 : carte jamais sur la cible",
					not (cr.x < 340 and 140 < cr.x + cr.w and cr.y < 360 and 300 < cr.y + cr.h)
				)
			end
			if shown then
				veil:FindFirstChild("GuideSkip", true).Activated:Fire()
				advance(0.1)
			end
			check("client : Passer ferme l'accueil", veil and veil.Visible == false)
			local sentSeen = false
			for _, e in ipairs(rawget(Remotes.Guide, "_firedServer") or {}) do
				if e[1] == "Seen" and e[2] == "MenuIntro" then
					sentSeen = true
				end
			end
			check("client : accueil vu -> demande Seen MenuIntro au serveur (une seule fois par profil)", sentSeen)
			check("client : guide sans erreur", #warnings == before)
		end
		-- vue serveur : tableau des missions (defis du jour, compte a rebours, Mule, offres) et recompense par etape de carte
		do
			local lastView = nil
			for _, e in ipairs(rawget(UpdateRemote, "_fired")) do
				if e[1] == alice and e[2] == "Progress" then
					lastView = e[3]
				end
			end
			check(
				"serveur : la vue Progress porte 3 defis du jour, le tableau (Mule inactive, offres) et la recompense des etapes",
				lastView ~= nil
					and #(lastView.Daily or {}) == 3
					and #(lastView.Weekly or {}) == 5
					and lastView.Board ~= nil
					and lastView.Board.MuleActive == false
					and lastView.Board.Mult == 1
					and lastView.Board.Packs ~= nil
					and lastView.Board.Packs.FirstRodeoPack ~= nil
					and lastView.Board.Packs.FirstRodeoPack.Eligible == true
					and lastView.Map ~= nil
					and lastView.Map[1].Reward ~= nil
			)
		end
		advance(0.2)
		-- TUTORIEL MINIMAL cote client : une seule bulle courte, en haut pendant la course seulement ; PASSER discret ;
		-- « Bravo ! » puis retour au hub ; plus d'aide, de recapitulatif, de halo ni d'explications du zoo
		do
			local tgui = alice.PlayerGui:FindFirstChild("WildRushTutorial")
			local bubble = tgui and tgui:FindFirstChild("GuideBubble")
			check(
				"client : tutoriel : bulle et PASSER crees, plus d'aide, de recapitulatif ni de bouton SUITE",
				bubble ~= nil
					and tgui:FindFirstChild("Skip") ~= nil
					and tgui:FindFirstChild("HelpButton") == nil
					and tgui:FindFirstChild("HelpPanel") == nil
					and tgui:FindFirstChild("RecapPanel") == nil
					and bubble:FindFirstChild("Ack") == nil
			)
			if bubble then
				local warn0 = #warnings
				local function view(step, extra)
					local v = { Step = step, Count = 3, Finished = step >= 14, CanSkip = step < 14 }
					for k, val in pairs(extra or {}) do
						v[k] = val
					end
					return v
				end
				-- au hub (hors course) : aucune bulle, meme tutoriel en cours ; PASSER reste visible
				UpdateRemote.OnClientEvent:Fire("Tutorial", view(1))
				advance(0.1)
				check(
					"client : tutoriel : aucune bulle au hub (rien d'explique avant de courir)",
					bubble.Visible == false and tgui.Skip.Visible == true
				)
				-- audit G6 : avant le depart automatique de l'entrainement, le hub n'est pas cliquable (JOUER, ZOO...)
				check(
					"client : tutoriel annonce : hub masque jusqu'au depart (JOUER, ZOO, MISSIONS caches)",
					gui:FindFirstChild("Play").Visible == false
						and gui:FindFirstChild("MissionsButton").Visible == false
						and gui:FindFirstChild("MapButton").Visible == false
				)
				check(
					"client : tutoriel : aucun halo sur les boutons du hub",
					gui:FindFirstChild("Play") ~= nil
						and gui:FindFirstChild("GuideHalo", true) == nil
						and tgui:FindFirstChild("GuideHalo", true) == nil
				)
				UpdateRemote.OnClientEvent:Fire(
					"RunStarted",
					{ DisplayName = "Buffle", Coins = 0, Best = 0, Zone = "Savane", Tutorial = true }
				)
				advance(0.1)
				local t1 = bubble:FindFirstChild("Text").Text
				check(
					"client : tutoriel : bulle 1 en haut pendant la course, courte (esquiver)",
					bubble.Visible == true
						and bubble.AnchorPoint.Y == 0
						and bubble.Position.Y.Scale == 0
						and t1:find("esquiver", 1, true) ~= nil
						and Guide.wordCount(t1) <= 8
				)
				check(
					"client : tutoriel : bulle lisible et dans l'ecran (jamais coupee)",
					bubble:FindFirstChild("Text").TextSize >= 14
						and bubble.Size.X.Offset > 0
						and bubble.Size.X.Offset <= tgui.AbsoluteSize.X
						and bubble.Size.Y.Offset >= bubble:FindFirstChild("Text").TextSize
				)
				check(
					"client : tutoriel : la bulle remplace le message de course",
					gui:FindFirstChild("Message").Visible == false
				)
				check(
					"client : tutoriel : PASSER visible mais discret (petit, translucide)",
					tgui.Skip.Visible == true
						and tgui.Skip.BackgroundTransparency >= 0.4
						and tgui.Skip.Size.X.Offset <= 140
						and tgui.Skip.Text == "PASSER"
				)
				UpdateRemote.OnClientEvent:Fire("Tutorial", view(2, { Done = 1 }))
				advance(0.1)
				local t2 = bubble:FindFirstChild("Text").Text
				check(
					"client : tutoriel : bulle 2, une seule a la fois (animal sauvage, plonger)",
					bubble.Visible == true
						and t2:find("plonge", 1, true) ~= nil
						and t2 ~= t1
						and Guide.wordCount(t2) <= 8
				)
				-- audit G5 : un plongeon rate pendant l'entrainement s'affiche DANS la bulle (le message de course est cache)
				UpdateRemote.OnClientEvent:Fire("Remount", { Animal = "Buffalo" })
				advance(0.1)
				check(
					"client : tutoriel : « RATÉ : DE RETOUR EN SELLE » visible dans la bulle",
					bubble.Visible == true and bubble:FindFirstChild("Text").Text:find("RATÉ", 1, true) ~= nil
				)
				advance(1.7)
				check("client : tutoriel : la consigne revient apres le rate", bubble:FindFirstChild("Text").Text == t2)
				UpdateRemote.OnClientEvent:Fire("Tutorial", view(3, { Done = 2 }))
				advance(0.1)
				check("client : tutoriel : etape 3 silencieuse (rien a l'ecran)", bubble.Visible == false)
				local guideBefore = #rawget(Remotes.Guide, "_firedServer")
				tgui.Skip.Activated:Fire()
				advance(0.1)
				local guideLog = rawget(Remotes.Guide, "_firedServer")
				check(
					"client : tutoriel : PASSER n'envoie que « Skip » (aucune validation d'etape)",
					#guideLog == guideBefore + 1 and guideLog[#guideLog][1] == "Skip"
				)
				-- fin : etat termine + RunEnded -> « Bravo ! » puis retour au hub
				local hubBefore = #rawget(Remotes.HubEnter, "_firedServer")
				-- ordre reel du serveur : bonus de depart (Tutorial.ensureGrant), puis etat termine, puis RunEnded
				UpdateRemote.OnClientEvent:Fire(
					"Message",
					"BONUS DE DÉPART : TU PEUX PAYER TA PREMIÈRE AMÉLIORATION"
				)
				UpdateRemote.OnClientEvent:Fire("Tutorial", view(14, { Done = 3 }))
				UpdateRemote.OnClientEvent:Fire("RunEnded", {
					Distance = 200,
					Coins = 10,
					CoinsRun = 10,
					Reason = "TutorialDone",
					Tutorial = true,
					Captures = 1,
					Breakdown = { Total = 10 },
				})
				advance(0.1)
				check(
					"client : tutoriel : « Bravo ! » a la fin (ni recapitulatif ni bouton SUITE)",
					bubble.Visible == true
						and bubble:FindFirstChild("Text").Text == "Bravo !"
						and tgui.Skip.Visible == false
				)
				advance(3)
				check(
					"client : tutoriel : retour au hub normal apres le « Bravo ! »",
					bubble.Visible == false and #rawget(Remotes.HubEnter, "_firedServer") == hubBefore + 1
				)
				UpdateRemote.OnClientEvent:Fire("Hub", { Enabled = true, Center = roblox.Vector3.new(0, 0, 0) })
				advance(0.1)
				check(
					"client : tutoriel termine : plus de bulle ni de PASSER",
					bubble.Visible == false and tgui.Skip.Visible == false
				)
				check(
					"client : tutoriel termine : hub de nouveau cliquable (JOUER, MISSIONS)",
					gui:FindFirstChild("Play").Visible == true and gui:FindFirstChild("MissionsButton").Visible == true
				)
				local bonusMsg = gui:FindFirstChild("Message")
				check(
					"client : tutoriel : bonus de depart montre au retour au zoo (des pieces, pas « payee »)",
					bonusMsg.Visible == true
						and bonusMsg.Text:find("Bonus de départ", 1, true) ~= nil
						and bonusMsg.Text:find("pièces", 1, true) ~= nil
						and bonusMsg.Text:find("payée", 1, true) == nil
				)
				-- un second retour au zoo ne remontre pas le bonus (garde consomme)
				UpdateRemote.OnClientEvent:Fire("Hub", { Enabled = true, Center = roblox.Vector3.new(0, 0, 0) })
				check("client : tutoriel : bonus de depart montre une seule fois", bonusMsg.Visible == false)
				check("client : tutoriel : aucune erreur d'interface", #warnings == warn0)
			end
		end
		local panel = gui:FindFirstChild("Panel")
		-- SAUT-LASSO cote client : commandes de maintien et effets
		local uis = services.UserInputService
		UpdateRemote.OnClientEvent:Fire("RunStarted", { DisplayName = "Buffle", Coins = 0, Best = 0, Zone = "Savane" })
		advance(0.1)
		check(
			"client : rappel « Retombe sur un animal ! » unique (pas aux courses suivantes)",
			gui:FindFirstChild("Message").Text ~= "Retombe sur un animal !"
		)
		check(
			"client : plus de gros boutons de commande a l'ecran",
			gui:FindFirstChild("Left") == nil
				and gui:FindFirstChild("Right") == nil
				and gui:FindFirstChild("Jump") == nil
				and gui:FindFirstChild("Tame") == nil
		)
		-- VUE V3 (rendu JAMAIS vu : mocks) : HUD sous la barre Roblox, pause, camera de dessus, panneau « Continuer ? »
		do
			local warn0 = #warnings
			local dist = gui:FindFirstChild("Distance")
			check(
				"vue v3 : distance « 0m » visible en course, sous la barre Roblox (y >= 58 px)",
				dist.Visible == true and dist.Text == "0\u{00A0}m" and dist.Position.Y.Offset >= 58
			)
			UpdateRemote.OnClientEvent:Fire("Hud", { Distance = 447, Coins = 12, Anger = 0 })
			advance(0.05)
			local coinsLbl, seasonLbl = gui:FindFirstChild("Coins"), gui:FindFirstChild("Gems")
			check(
				"vue v3 : « 447m » en gros ; pieces et saison discretes dessous, sans cadre",
				dist.Text == "447\u{00A0}m"
					and dist.TextSize >= 26
					and coinsLbl.TextSize <= 22
					and coinsLbl.BackgroundTransparency == 1
					and coinsLbl.Text == "12"
					and coinsLbl.Position.Y.Offset >= 58
					and coinsLbl.Position.X.Offset > 100
					and seasonLbl.Position.Y.Offset >= dist.Position.Y.Offset + dist.Size.Y.Offset
			)
			-- total en haut a droite (reference) ; gain « (+3) » sous le total apres une caisse, qui s'efface ensuite
			UpdateRemote.OnClientEvent:Fire("Hud", { Distance = 450, Coins = 15, Anger = 0 })
			advance(0.05)
			local gainLbl = gui:FindFirstChild("CoinsGain")
			check(
				"details ref : gain « (+15) » (cumul 12 + 3, meme fenetre) visible sous le total",
				coinsLbl.Text == "15"
					and gainLbl ~= nil
					and gainLbl.Visible == true
					and gainLbl.Text == "(+15)"
					and gainLbl.Position.Y.Offset >= coinsLbl.Position.Y.Offset + coinsLbl.Size.Y.Offset
			)
			UpdateRemote.OnClientEvent:Fire("Hud", { Distance = 452, Coins = 122255, Anger = 0 })
			advance(0.05)
			check("details ref : total « 122 255 » (espace insecable)", coinsLbl.Text == "122\u{00A0}255")
			UpdateRemote.OnClientEvent:Fire("Hud", { Distance = 453, Coins = 12, Anger = 0 }) -- remet la base du test suivant
			advance(0.05)
			local pauseBtn = gui:FindFirstChild("PauseButton")
			-- pause solo (PauseRules) : le bouton est VISIBLE en course depuis que le serveur gele la course (avant : masque)
			check(
				"vue v3 : bouton pause « II » place en haut a droite, visible en course (pause solo serveur)",
				pauseBtn ~= nil
					and pauseBtn.Visible == true
					and pauseBtn.Text == "II"
					and pauseBtn.Position.X.Offset > 600
					and pauseBtn.Position.X.Offset + pauseBtn.Size.X.Offset <= 800
					and pauseBtn.Position.Y.Offset >= 58
			)
			-- PAUSE SOLO cote client (mocks) : « II » = seule demande Pause(true) ; l'ecran suit les etats du serveur
			do
				local warnPause = #warnings
				local pauseLog = rawget(Remotes.Pause, "_firedServer")
				local p0 = #pauseLog
				pauseBtn.Activated:Fire()
				advance(0.05)
				check(
					"pause : « II » envoie Pause(true) au serveur",
					#pauseLog == p0 + 1 and pauseLog[#pauseLog][1] == true
				)
				local veil = gui:FindFirstChild("PauseVeil")
				check("pause : aucun voile tant que le serveur n'a pas accepte", veil ~= nil and veil.Visible == false)
				UpdateRemote.OnClientEvent:Fire("Pause", { State = "refused", Reason = "danger" })
				advance(0.05)
				local msg = gui:FindFirstChild("Message")
				check(
					"pause : refus serveur = message court, course non gelee",
					veil.Visible == false and msg.Visible == true and msg.Text == "Obstacle trop proche !"
				)
				UpdateRemote.OnClientEvent:Fire("Pause", { State = "paused", Left = 2 })
				advance(0.05)
				local resumeBtn = veil:FindFirstChild("ResumeButton")
				check(
					"pause : voile, « PAUSE », pauses restantes, REPRENDRE ; bouton « II » cache",
					veil.Visible == true
						and veil:FindFirstChild("PauseTitle").Visible == true
						and veil:FindFirstChild("PauseInfo").Text == "Pauses restantes : 2"
						and resumeBtn.Visible == true
						and pauseBtn.Visible == false
				)
				resumeBtn.Activated:Fire()
				advance(0.05)
				check("pause : REPRENDRE envoie Pause(false)", pauseLog[#pauseLog][1] == false)
				UpdateRemote.OnClientEvent:Fire("Pause", { State = "countdown", Seconds = 3 })
				advance(0.05)
				local digit = veil:FindFirstChild("PauseCountdown")
				local d3 = digit.Text
				advance(1.1)
				local d2 = digit.Text
				advance(1.0)
				local d1 = digit.Text
				check(
					"pause : compte a rebours 3-2-1, course toujours voilee",
					d3 == "3" and d2 == "2" and d1 == "1" and veil.Visible == true and resumeBtn.Visible == false
				)
				UpdateRemote.OnClientEvent:Fire("Pause", { State = "running" })
				advance(0.05)
				check(
					"pause : reprise = voile retire, « II » de retour",
					veil.Visible == false and pauseBtn.Visible == true
				)
				check("pause : aucune erreur client", #warnings == warnPause)
			end
			-- camera : derriere (+Z), tres au-dessus, regard vers l'avant (-Z) et vers le bas
			renderSteps.WildRushCamera(1 / 60)
			local rootPos = alice.Character.HumanoidRootPart.Position
			local camCF = workspace.CurrentCamera.CFrame
			local look = camCF.LookVector
			check(
				-- v98 (S5) : axe a 40 degres (CameraRig.Profile, images de reference) au lieu de 52 : seuil recentre de
				-- « elevation > 48,6 » (look.Y < -0,75) a « 34-46 degres » (look.Y entre -0,72 et -0,56)
				"vue v3 : camera derriere et au-dessus du cavalier (elevation 34-46 degres), cap -Z",
				camCF.Position.Z > rootPos.Z
					and camCF.Position.Y > rootPos.Y + 40
					and look.Z < -0.3
					and look.Y < -0.55
					and look.Y > -0.72
					and math.abs(camCF.Position.X - rootPos.X) < 4
			)
			check(
				-- v98 (S5) : champ vertical 55 -> 38 (CameraRig.Profile.Fov ; images de reference ~25-35)
				"vue v3 : champ de vision de la vue de course = 38 degres",
				math.abs(workspace.CurrentCamera.FieldOfView - 38) < 0.01
			)
			-- colere pleine (client) : secousse annoncee, jauge a zero, petite secousse de camera douce et courte, course continue
			local angerBar = gui:FindFirstChild("Anger")
			local angerLbl = angerBar and angerBar:FindFirstChild("Text")
			for _ = 1, 180 do
				renderSteps.WildRushCamera(1 / 60) -- camera posee (cavalier immobile dans ce banc)
			end
			local calmCF = workspace.CurrentCamera.CFrame
			UpdateRemote.OnClientEvent:Fire("Tantrum", { Duration = 1.2, Pos = roblox.Vector3.new(0, 0, -50) })
			advance(0.02)
			local maxDev = 0
			for _ = 1, 40 do
				renderSteps.WildRushCamera(1 / 60)
				maxDev = math.max(maxDev, (workspace.CurrentCamera.CFrame.Position - calmCF.Position).Magnitude)
			end
			check(
				"secousse (client) : jauge COLERE a zero et libellee « ÇA SECOUE ! »",
				angerLbl ~= nil
					and angerLbl.Text == "ÇA SECOUE !"
					and angerBar:FindFirstChild("Fill").Size.X.Scale == 0
			)
			check("secousse (client) : camera secouee doucement (< 0,5 stud)", maxDev > 0.01 and maxDev < 0.5)
			renderSteps.WildRushCamera(1 / 60)
			local afterShake = (workspace.CurrentCamera.CFrame.Position - calmCF.Position).Magnitude
			check(
				"secousse (client) : la camera revient exactement en place (aucun tremblement permanent)",
				afterShake < 1e-6
			)
			advance(1.3)
			check(
				"secousse (client) : libelle COLÈRE restaure apres la secousse",
				angerLbl ~= nil and angerLbl.Text == "COLÈRE"
			)
			-- panneau « Continuer ? »
			UpdateRemote.OnClientEvent:Fire(
				"ReviveOffer",
				{ ProductId = 123, Price = 45, CoinCost = 900, CoinAvailable = true, Seconds = 7, Max = 3, Left = 3 }
			)
			advance(0.1)
			local offer = gui:FindFirstChild("ReviveOffer")
			local buyBtn, coinBtn = offer:FindFirstChild("ReviveBuy"), offer:FindFirstChild("ReviveCoins")
			check(
				"vue v3 : « Continuer ? », compte a rebours 7, revive 45 R$ a gauche, pieces 900 a droite, croix",
				offer.Visible == true
					and offer:FindFirstChild("ReviveTitle").Text == "Continuer ?"
					and offer:FindFirstChild("ReviveCount").Text == "7"
					and buyBtn.Text == "45\u{00A0}R$"
					and buyBtn.Position.X.Scale < coinBtn.Position.X.Scale
					and coinBtn.Text:find("900") ~= nil
					and offer:FindFirstChild("ReviveSkip").Text == "X"
			)
			local runLog = rawget(Remotes.Run, "_firedServer")
			local n0 = #runLog
			coinBtn.Activated:Fire()
			advance(0.05)
			check(
				"vue v3 : bouton pieces = seule demande « ReviveCoins » (le serveur debite)",
				#runLog == n0 + 1 and runLog[#runLog][1] == "ReviveCoins"
			)
			-- IMPL-REVIVE : REPRENDRE previent le serveur (« ReviveBuy » : offre prolongee pendant la fenetre d'achat)
			-- fenetre d'achat simulee : seulement le temps du clic (le service absent garde le zoo « boutique fermee » ailleurs)
			local prompts = {}
			local market = Inst.new("MarketplaceService")
			rawset(market, "_ext", {
				PromptProductPurchase = function(_, plr, id)
					table.insert(prompts, { plr, id })
				end,
			})
			services.MarketplaceService = market
			buyBtn.Activated:Fire()
			advance(0.05)
			services.MarketplaceService = nil
			check(
				"revive : REPRENDRE envoie « ReviveBuy » avant la fenetre d'achat",
				runLog[#runLog][1] == "ReviveBuy"
					and #prompts == 1
					and prompts[1][2] == 123
			)
			UpdateRemote.OnClientEvent:Fire("ReviveWait", { Seconds = 30, Buying = true })
			advance(0.3)
			check(
				"revive : offre prolongee affichee (30) et « Achat en cours… »",
				offer:FindFirstChild("ReviveCount").Text == "30"
					and offer:FindFirstChild("ReviveSub").Text:find("Achat en cours", 1, true) ~= nil
			)
			UpdateRemote.OnClientEvent:Fire(
				"ReviveOffer",
				{
					ProductId = 123,
					Price = 45,
					CoinCost = 900,
					CoinAvailable = false,
					CoinReason = "solde_insuffisant",
					Seconds = 7,
					Max = 3,
					Left = 3,
				}
			)
			advance(0.05)
			check("vue v3 : pieces insuffisantes = bouton grise", coinBtn.BackgroundColor3.R < 0.4)
			check(
				"revive : la raison est ecrite sur le bouton grise (PAS ASSEZ)",
				coinBtn:FindFirstChild("Caption").Text == "PAS ASSEZ"
			)
			offer:FindFirstChild("ReviveSkip").Activated:Fire()
			advance(0.05)
			check(
				"vue v3 : la croix refuse (« DeclineRevive ») et ferme le panneau",
				offer.Visible == false and runLog[#runLog][1] == "DeclineRevive"
			)
			check("vue v3 : aucune erreur client", #warnings == warn0)
		end
		local sent = #rawget(Remotes.Tame, "_firedServer")
		uis.InputBegan:Fire(
			{ UserInputType = roblox.Enum.UserInputType.Keyboard, KeyCode = roblox.Enum.KeyCode.E },
			false
		)
		uis.InputEnded:Fire(
			{ UserInputType = roblox.Enum.UserInputType.Keyboard, KeyCode = roblox.Enum.KeyCode.E },
			false
		)
		advance(0.1)
		local tameLog = rawget(Remotes.Tame, "_firedServer")
		check(
			"client : appui puis relachement envoient true puis false",
			#tameLog == sent + 2 and tameLog[sent + 1][1] == true and tameLog[sent + 2][1] == false
		)
		-- gestes tactiles : glisser a gauche = direction -1, glisser vers le haut = saut, lever le doigt = direction 0
		do
			local moveSent, jumpSent = #rawget(Remotes.Move, "_firedServer"), #rawget(Remotes.Jump, "_firedServer")
			local finger = { Position = { X = 300, Y = 600 } }
			uis.TouchStarted:Fire(finger, false)
			finger.Position = { X = 240, Y = 590 }
			uis.TouchMoved:Fire(finger, false)
			advance(0.05)
			local moveLog = rawget(Remotes.Move, "_firedServer")
			check(
				"client : glisser a gauche envoie la direction -1",
				#moveLog > moveSent and moveLog[#moveLog][1] == -1
			)
			finger.Position = { X = 240, Y = 480 }
			uis.TouchMoved:Fire(finger, false)
			advance(0.05)
			check("client : glisser vers le haut envoie un saut", #rawget(Remotes.Jump, "_firedServer") == jumpSent + 1)
			uis.TouchEnded:Fire(finger, false)
			advance(0.05)
			moveLog = rawget(Remotes.Move, "_firedServer")
			check("client : lever le doigt arrete le deplacement (direction 0)", moveLog[#moveLog][1] == 0)
		end
		-- ENVIRONNEMENT : decor et eclairage par biome (modules reels, faux services)
		do
			local sceneryMod = fakeRequire(scriptsFolder:FindFirstChild("SceneryClient"))
			local lightingMod = fakeRequire(scriptsFolder:FindFirstChild("BiomeLighting"))
			local SceneryPure = fakeRequire(WildRushFolder:FindFirstChild("Scenery"))
			local lighting = services.Lighting
			local function envWarnings()
				local n = 0
				for _, w in ipairs(warnings) do
					if
						string.find(w, "scenographie", 1, true)
						or string.find(w, "eclairage", 1, true)
						or string.find(w, "SceneryClient", 1, true)
						or string.find(w, "BiomeLighting", 1, true)
					then
						n += 1
					end
				end
				return n
			end
			local warnBefore = envWarnings()
			check(
				"environnement : attributs de piste poses par le serveur (graine, zones, origine)",
				type(alice:GetAttribute("RunSeed")) == "number"
					and type(alice:GetAttribute("RunZones")) == "string"
					and alice:GetAttribute("TrackOriginX") ~= nil
			)
			advance(2)
			local stats = sceneryMod.stats()
			check(
				"environnement : decor construit en course (mode run)",
				stats.Mode == "run" and stats.Built > 0 and stats.Parts > 0
			)
			check(
				"environnement : budget de pieces respecte ("
					.. tostring(stats.Parts)
					.. "/"
					.. tostring(stats.Budget)
					.. ")",
				stats.Parts <= stats.Budget and stats.Budget == SceneryPure.Budgets.High.Parts
			)
			check("environnement : horizon pose (8 montagnes)", stats.Horizon == SceneryPure.horizonCost("High"))
			local sceneryFolder = workspace:FindFirstChild("WildRushScenery")
			check(
				"environnement : dossier de decor cote client",
				sceneryFolder ~= nil and #sceneryFolder:GetChildren() > 0
			)
			local solid = 0
			for _, d in ipairs(sceneryFolder and sceneryFolder:GetDescendants() or {}) do
				if
					rawget(d, "ClassName") == "Part"
					and (d.CanCollide ~= false or d.Anchored ~= true or d.CanQuery ~= false or d.CanTouch ~= false)
				then
					solid += 1
				end
			end
			check("environnement : decor ancre et sans collision", solid == 0)
			check(
				"environnement : eclairage de la zone (Atmosphere, correction, bloom, ciel)",
				lighting:FindFirstChildOfClass("Atmosphere") ~= nil
					and lighting:FindFirstChildOfClass("ColorCorrectionEffect") ~= nil
					and lighting:FindFirstChildOfClass("BloomEffect") ~= nil
					and lighting:FindFirstChildOfClass("Sky") ~= nil
			)
			advance(7)
			check(
				-- v95 (R10) : savane plus lumineuse (Brightness 2,5 -> 2,9), meme heure
				"environnement : transition douce vers l’apres-midi chaud de la savane",
				math.abs(lighting.ClockTime - 14) < 0.05 and math.abs(lighting.Brightness - 2.9) < 0.05
			)
			-- hub : le decor est retire et l'eclairage d'origine revient
			UpdateRemote.OnClientEvent:Fire("Hub", { Enabled = true, Center = roblox.Vector3.new(0, 160, 0) })
			advance(8)
			stats = sceneryMod.stats()
			check(
				"environnement : au hub, plus de decor",
				stats.Mode == "hub" and stats.Parts == 0 and stats.Built == 0
			)
			-- HUB LISIBLE (rendu JAMAIS vu : mocks) : HUD de course cache, controles du bateau sans chevauchement, camera 35 degres
			do
				local warnHub = #warnings
				local hidden = true
				for _, name in ipairs({ "Distance", "Anger", "PauseButton", "PhotoButton", "Target" }) do
					local obj = gui:FindFirstChild(name)
					hidden = hidden and obj ~= nil and obj.Visible == false
				end
				check("hub lisible : distance, colere, pause, photo, capture, lasso caches au bateau", hidden)
				local shown = {}
				for _, name in ipairs({
					"Coins",
					"Gems",
					"ZooButton",
					"MissionsButton",
					"CollectionButton",
					"MapButton",
					"ShopButton",
					"Play",
					"BossButton",
					"MountPicker",
				}) do
					local obj = gui:FindFirstChild(name)
					if obj then
						table.insert(shown, {
							name = name,
							x = obj.Position.X.Offset,
							y = obj.Position.Y.Offset,
							w = obj.Size.X.Offset,
							h = obj.Size.Y.Offset,
							scale = obj.Position.X.Scale + obj.Position.Y.Scale + obj.Size.X.Scale + obj.Size.Y.Scale,
						})
					end
				end
				local clash = nil
				for i = 1, #shown do
					for j = i + 1, #shown do
						local a, b = shown[i], shown[j]
						if a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h then
							clash = a.name .. "/" .. b.name
						end
					end
				end
				local pixels = #shown == 10
				for _, r in ipairs(shown) do
					pixels = pixels and r.scale == 0 and r.w > 0 and r.h > 0
				end
				check("hub lisible : 10 controles du bateau poses en pixels (HudLayout.hub)", pixels)
				check("hub lisible : aucun chevauchement des controles (" .. tostring(clash) .. ")", clash == nil)
				check(
					"hub lisible : compteurs sous la barre Roblox (y >= 58)",
					gui.Coins.Position.Y.Offset >= 58 and gui.Gems.Position.Y.Offset >= 58
				)
				check("hub lisible : plus de bouton VUE HAUT", gui:FindFirstChild("HubView") == nil)
				renderSteps.WildRushCamera(1 / 60)
				local camCF = workspace.CurrentCamera.CFrame
				-- v87 : la camera du zoo cadre les enclos (Center du message Hub), plus le cavalier.
				-- Angle du bateau (IMPL-ANGLE-BATEAU) : avant, elevation ~45 degres mesuree depuis le centre et FOV 50 ;
				-- la camera est maintenant DECALEE dans son plan (bateau dans la zone libre de l'interface) : l'elevation se lit
				-- sur la direction du regard (LookVector) = HubCamera.Profile.Desktop.Pitch (ecran 800x600 = classe
				-- Desktop) a +-1,6 degre (tangage <= 0,6 du mouvement lent) ou +8 au plus si une piece obligeait a monter ;
				-- FOV = Profile.Desktop.Fov.
				local HubCameraT = require("../src/ReplicatedStorage/WildRush/HubCamera")
				local prof = HubCameraT.Profile.Desktop
				local rel = camCF.Position - roblox.Vector3.new(0, 160 + 1.5, 0)
				local lv = camCF.LookVector
				local elev = math.deg(math.asin(math.clamp(-lv.Y, -1, 1)))
				check(
					string.format(
						"hub lisible : camera du zoo de trois-quarts (%.1f, profil %d), recul >= 60 studs, FOV %d",
						elev,
						prof.Pitch,
						prof.Fov
					),
					elev >= prof.Pitch - 1.6
						and elev <= prof.Pitch + 8 + 1.6
						and rel.Magnitude >= 60
						and math.abs(workspace.CurrentCamera.FieldOfView - prof.Fov) < 0.01
				)
				check("hub lisible : aucune erreur client", #warnings == warnHub)
			end
			check(
				"environnement : au hub, eclairage d'origine (profil Hub)",
				math.abs(
					lighting.ClockTime - fakeRequire(WildRushFolder:FindFirstChild("LightingProfiles")).Hub.ClockTime
				) < 0.05
			)
			UpdateRemote.OnClientEvent:Fire(
				"RunStarted",
				{ DisplayName = "Buffle", Coins = 0, Best = 0, Zone = "Savane" }
			)
			advance(2)
			check(
				"environnement : nouveau depart = decor reconstruit",
				sceneryMod.stats().Mode == "run" and sceneryMod.stats().Built > 0
			)
			check("environnement : aucune erreur (decor, eclairage)", envWarnings() == warnBefore)
			check("environnement : modules charges", lightingMod ~= nil)
		end
		-- place le cavalier a cote d'un animal sauvage de la piste
		local mine = trackFolder(alice)
		local wild
		for _, m in ipairs(mine:GetDescendants()) do
			if
				m.ClassName == "Model"
				and rawget(m, "_attrs").AnimalName
				and m.Name ~= "Runaway"
				and m.Parent ~= nil
				and m:GetPivot().Position.Y < 1
				and rawget(m, "_parent").Name == "Segment"
			then
				wild = m
				break
			end
		end
		check("client : un animal sauvage existe sur la piste", wild ~= nil)
		-- LASSO EXPLICITE : appui long strict, zone morte, annulation au swipe, jamais en selle sans cible
		if wild then
			local tameLog = function()
				return rawget(Remotes.Tame, "_firedServer")
			end
			local function animalsAway()
				for _, segment in ipairs(mine:GetChildren()) do
					if segment.Name == "Segment" then
						for _, m in ipairs(segment:GetChildren()) do
							if m.ClassName == "Model" and rawget(m, "_attrs").AnimalName then
								m:PivotTo(roblox.CFrame.new(9000, 0, 9000))
							end
						end
					end
				end
			end
			local function wildAhead()
				local rp = alice.Character.HumanoidRootPart.Position
				wild:PivotTo(roblox.CFrame.new(rp + roblox.Vector3.new(0, -5, -30)))
			end
			local warnLasso = #warnings
			local uisL = services.UserInputService
			local mouseDown =
				{ UserInputType = roblox.Enum.UserInputType.MouseButton1, Position = { X = 100, Y = 100 } }
			local mouseMove =
				{ UserInputType = roblox.Enum.UserInputType.MouseMovement, Position = { X = 100, Y = 100 } }
			local finger = { Position = { X = 300, Y = 600 } }
			-- SORTIE BASIQUE : en selle, un pouce pose immobile ou un clic maintenu ne font JAMAIS rien (morts involontaires
			-- sur mobile) ; seule la touche E (alias) ou un geste explicite (glisser vers le haut, Espace) fait sauter
			animalsAway()
			advance(0.3)
			local n0 = #tameLog()
			local jumps0 = #rawget(Remotes.Jump, "_firedServer")
			uisL.TouchStarted:Fire(finger, false)
			advance(1.2)
			uisL.TouchEnded:Fire(finger, false)
			uisL.InputBegan:Fire(mouseDown, false)
			advance(1)
			uisL.InputEnded:Fire(mouseDown, false)
			advance(0.1)
			check(
				"pouce immobile : en selle, pouce pose 1.2 s et clic maintenu 1 s = RIEN (ni saut ni lasso)",
				#tameLog() == n0 and #rawget(Remotes.Jump, "_firedServer") == jumps0
			)
			uisL.InputBegan:Fire(
				{ UserInputType = roblox.Enum.UserInputType.Keyboard, KeyCode = roblox.Enum.KeyCode.E },
				false
			)
			uisL.InputEnded:Fire(
				{ UserInputType = roblox.Enum.UserInputType.Keyboard, KeyCode = roblox.Enum.KeyCode.E },
				false
			)
			advance(0.1)
			local log = tameLog()
			check(
				"saut explicite : touche E en selle = saut (1 appui, 1 relache)",
				#log == n0 + 2 and log[n0 + 1][1] == true and log[n0 + 2][1] == false
			)
			-- avec cible, en selle : toujours rien au pouce pose (aucun appui long)
			wildAhead()
			advance(0.2)
			n0 = #tameLog()
			uisL.TouchStarted:Fire(finger, false)
			advance(0.8)
			check("pouce immobile : avec cible en selle, 0.8 s = rien", #tameLog() == n0)
			-- le doigt est encore pose au decollage : il ne plonge pas tout seul
			UpdateRemote.OnClientEvent:Fire(
				"Leap",
				{ Speed = 38, Duration = 1.05, Radius = 9, DiveRange = 16, Peak = 8 }
			)
			advance(0.4)
			check("pouce pose AVANT le saut : jamais de plongeon tout seul", #tameLog() == n0)
			-- en l'air : un SECOND doigt bref = plongeon, sans lever le premier ; le lever relache
			local finger2 = { Position = { X = 200, Y = 500 } }
			uisL.TouchStarted:Fire(finger2, false)
			advance(0.1)
			check(
				"en l'air : second doigt bref = plongeon (sans lever le premier)",
				#tameLog() == n0 + 1 and tameLog()[n0 + 1][1] == true
			)
			uisL.TouchEnded:Fire(finger2, false)
			advance(0.3)
			check("en l'air : lever le doigt relache", #tameLog() == n0 + 2 and tameLog()[n0 + 2][1] == false)
			uisL.TouchEnded:Fire(finger, false)
			advance(0.05)
			-- en l'air : toucher qui tremble de 8 px = plongeon ; glisser de 45 px = annulation
			n0 = #tameLog()
			uisL.TouchStarted:Fire(finger, false)
			finger.Position = { X = 308, Y = 596 }
			uisL.TouchMoved:Fire(finger, false)
			advance(0.15)
			check(
				"en l'air : tremblement de 8 px dans la zone morte : le plongeon part",
				#tameLog() > n0 and tameLog()[n0 + 1][1] == true
			)
			uisL.TouchEnded:Fire(finger, false)
			advance(0.3)
			finger.Position = { X = 300, Y = 600 }
			n0 = #tameLog()
			uisL.TouchStarted:Fire(finger, false)
			finger.Position = { X = 345, Y = 600 }
			uisL.TouchMoved:Fire(finger, false)
			advance(0.5)
			check("en l'air : un glisser annule le toucher (jamais de plongeon)", #tameLog() == n0)
			uisL.TouchEnded:Fire(finger, false)
			advance(0.05)
			finger.Position = { X = 300, Y = 600 }
			-- souris en l'air : clic = plongeon, relacher = relache ; souris deplacee = annulation
			n0 = #tameLog()
			uisL.InputBegan:Fire(mouseDown, false)
			advance(0.1)
			check("en l'air : clic de souris = plongeon", #tameLog() == n0 + 1 and tameLog()[n0 + 1][1] == true)
			uisL.InputEnded:Fire(mouseDown, false)
			advance(0.3)
			check("en l'air : relacher le clic relache", #tameLog() == n0 + 2 and tameLog()[n0 + 2][1] == false)
			n0 = #tameLog()
			uisL.InputBegan:Fire(mouseDown, false)
			uisL.InputChanged:Fire(
				{ UserInputType = roblox.Enum.UserInputType.MouseMovement, Position = { X = 140, Y = 100 } },
				false
			)
			advance(0.4)
			uisL.InputEnded:Fire(mouseDown, false)
			advance(0.05)
			check("en l'air : souris deplacee pendant l'appui = annulation", #tameLog() == n0)
			UpdateRemote.OnClientEvent:Fire("Remount", { Animal = "Buffalo" })
			advance(0.1)
			-- touche E avec cible : immediat
			wildAhead()
			advance(0.3)
			n0 = #tameLog()
			uisL.InputBegan:Fire(
				{ UserInputType = roblox.Enum.UserInputType.Keyboard, KeyCode = roblox.Enum.KeyCode.E },
				false
			)
			uisL.InputEnded:Fire(
				{ UserInputType = roblox.Enum.UserInputType.Keyboard, KeyCode = roblox.Enum.KeyCode.E },
				false
			)
			advance(0.05)
			check("lasso : touche E avec cible = immediat", #tameLog() == n0 + 2 and tameLog()[n0 + 1][1] == true)
			check("lasso : aucune erreur", #warnings == warnLasso)
		end
		-- CAVALIER : lissage, selle, balancement et pose assise (faux joints R15) ; sans joints : degradation gracieuse
		do
			local warnRide = #warnings
			local character = alice.Character
			local rideMount
			for _, m in ipairs(mine:GetChildren()) do
				if m.ClassName == "Model" and rawget(m, "_attrs").WRMount == true then
					rideMount = m
				end
			end
			check(
				"monture : repere WRMount et hauteur de selle (SeatY) poses par le serveur",
				rideMount ~= nil and type(rawget(rideMount, "_attrs").SeatY) == "number"
			)
			check(
				"monture : etat d'animation ecrit par le serveur (AnimState / AnimSpeed)",
				rideMount ~= nil
					and type(rawget(rideMount, "_attrs").AnimState) == "string"
					and type(rawget(rideMount, "_attrs").AnimSpeed) == "number"
			)
			local saddle = 0
			for _, c in ipairs(rideMount and rawget(rideMount, "_children") or {}) do
				if string.sub(c.Name, 1, 6) == "Saddle" then
					saddle += 1
				end
			end
			check(
				"monture : selle visible (couverture a bords, assise, pommeau, troussequin, sangles, sacoches)",
				saddle == 12
			)
			local RideAnimMod = fakeRequire(WildRushFolder:FindFirstChild("RideAnim"))
			local motors = {}
			for key, info in pairs(RideAnimMod.R15Joints) do
				local part = character:FindFirstChild(info[2])
				if not part then
					part = Inst.new("Part")
					part.Name = info[2]
					part.Parent = character
				end
				local motor = Inst.new("Motor6D")
				motor.Name = info[1]
				motor.Parent = part
				motors[key] = motor
			end
			-- le serveur de ce banc a deja fini la course : on simule SA replication (nouvelle pose toutes les 3 images = 20 Hz)
			local root = character.HumanoidRootPart
			root.Anchored = true
			local AnimalCfg = fakeRequire(WildRushFolder:FindFirstChild("AnimalConfig"))
			local seatServer = AnimalCfg.Animals[rawget(rideMount, "_attrs").AnimalName].RideHeight
				+ GameConfigModule.SeatHeight
			local visualSeat = rawget(rideMount, "_attrs").SeatY
			local x0, z0 = 40, -500
			-- fluidite (B) : la course du bot peut finir monture en colere (secousse « buck » jouee par RideFX) selon la piste
			-- tiree ; ce banc mesure le LISSAGE seul : monture remise au galop calme (la secousse n'est pas un defaut de lissage)
			rawget(rideMount, "_attrs").Tantrum = false
			rawget(rideMount, "_attrs").AnimState = "run"
			root.CFrame = roblox.CFrame.new(x0, seatServer, z0)
			rideMount:PivotTo(roblox.CFrame.new(x0, 0, z0))
			renderSteps.WildRushRide(1 / 60)
			local t0, lastNow = now, now
			local lastZ, rawLast, maxStep, rawMax, maxY, minY = nil, nil, 0, 0, -1e9, 1e9
			local nextReplication = now
			local replicatedZ = z0
			for frame = 1, 120 do
				now += 1 / 60 -- horloge virtuelle seule : le serveur du banc ne reecrit pas la pose
				if now >= nextReplication then
					nextReplication += 1 / 20
					local z = z0 - 30 * (now - t0)
					root.CFrame = roblox.CFrame.new(x0, seatServer, z)
					rideMount:PivotTo(roblox.CFrame.new(x0, 0, z))
					replicatedZ = z
				end
				local rawZ = replicatedZ -- ce que le moteur montrerait sans lissage
				renderSteps.WildRushRide(now - lastNow)
				local p = root.Position
				if lastZ and frame > 20 then
					local expected = 30 * (now - lastNow)
					maxStep = math.max(maxStep, math.abs(math.abs(p.Z - lastZ) - expected))
					rawMax = math.max(rawMax, math.abs(math.abs(rawZ - rawLast) - expected))
					maxY, minY = math.max(maxY, p.Y), math.min(minY, p.Y)
				end
				lastZ, rawLast, lastNow = p.Z, rawZ, now
			end
			check("cavalier : la pose repliquee a 20 Hz saute (brut > 0.9 stud d'ecart par image)", rawMax > 0.9)
			check("cavalier : apres lissage, pas par image regulier (ecart < 0.3 stud)", maxStep < 0.3)
			local mp = rideMount:GetPivot().Position
			check(
				"cavalier : reste sur sa monture (ecart lateral < 1.5 stud, en avant ou en arriere < 4)",
				math.abs(root.Position.X - mp.X) < 1.5 and math.abs(root.Position.Z - mp.Z) < 4
			)
			check(
				"cavalier : assis dans la selle (hauteur = dos de la monture - enfoncement, +/- 1.5)",
				math.abs((minY + maxY) / 2 - (visualSeat - 1)) < 1.5
			)
			local hip = motors.RightHip.Transform
			check(
				"cavalier : pose assise appliquee aux Motor6D (cuisses en avant)",
				hip ~= nil and hip ~= roblox.CFrame.new()
			)
			-- ATTERRISSAGE EN SELLE (LandingPose, client seul) : « Cannon » du serveur -> la monture s'ecrase et revient, le
			-- cavalier s'enfonce puis rebondit, pattes du rig flechies (attribut LOCAL WRLand), poussiere legere, camera stable
			do
				local warnLand = #warnings
				local fxFolder = workspace:FindFirstChild("WildRushFX")
				local function dustCount()
					local n = 0
					for _, c in ipairs(fxFolder and fxFolder:GetChildren() or {}) do
						if c.Name == "LandDust" then
							n += 1
						end
					end
					return n
				end
				local dust0 = dustCount()
				local tL = now
				local baseMountY = rideMount:GetPivot().Position.Y
				local baseRootY = root.Position.Y
				UpdateRemote.OnClientEvent:Fire("Cannon", {
					Pos = roblox.Vector3.new(x0, seatServer, z0),
					Mounted = true,
					Animal = rawget(rideMount, "_attrs").AnimalName,
				})
				local minMount, minRoot, maxRootAfter = 1e9, 1e9, -1e9
				local sawLandAttr, maxCamDy, maxDust = false, 0, 0
				local lastCamY = nil
				local lastN = now
				for frame = 1, 75 do
					now += 1 / 60
					if now >= nextReplication then
						nextReplication += 1 / 20
						local z = z0 - 30 * (now - t0)
						root.CFrame = roblox.CFrame.new(x0, seatServer, z)
						rideMount:PivotTo(roblox.CFrame.new(x0, 0, z))
					end
					renderSteps.WildRushRide(now - lastN)
					renderSteps.WildRushCamera(now - lastN)
					lastN = now
					minMount = math.min(minMount, rideMount:GetPivot().Position.Y)
					minRoot = math.min(minRoot, root.Position.Y)
					if now - tL > 0.2 and now - tL < 0.5 then
						maxRootAfter = math.max(maxRootAfter, root.Position.Y)
					end
					sawLandAttr = sawLandAttr or (rawget(rideMount, "_attrs").WRLand or 0) > 0
					maxDust = math.max(maxDust, dustCount() - dust0)
					local cy = workspace.CurrentCamera.CFrame.Position.Y
					if lastCamY and frame > 1 then
						maxCamDy = math.max(maxCamDy, math.abs(cy - lastCamY))
					end
					lastCamY = cy
				end
				local endMount = rideMount:GetPivot().Position.Y
				check(
					"atterrissage : la monture s'ecrase (descend de 0.25 a 0.8 stud)",
					baseMountY - minMount > 0.25 and baseMountY - minMount < 0.8
				)
				check(
					"atterrissage : le cavalier s'enfonce plus que la monture (recul)",
					baseRootY - minRoot > baseMountY - minMount
				)
				check(
					"atterrissage : rebond du cavalier (remonte au-dessus de son point bas)",
					maxRootAfter > minRoot + 0.3
				)
				check(
					"atterrissage : la monture revient a sa hauteur (fin de l'animation)",
					math.abs(endMount - baseMountY) < 0.05
				)
				check(
					"atterrissage : pattes du rig flechies (WRLand local) puis attribut retire",
					sawLandAttr and rawget(rideMount, "_attrs").WRLand == nil
				)
				check("atterrissage : poussiere legere (1 a 8 cubes)", maxDust >= 1 and maxDust <= 8)
				check("atterrissage : camera stable (aucun saut vertical > 0.02 stud par image)", maxCamDy < 0.02)
				check("atterrissage : aucune erreur", #warnings == warnLand)
			end
			-- sans joints R15 (R6) : aucune erreur, la pose n'est tout simplement pas appliquee
			for _, motor in pairs(motors) do
				motor.Parent = nil
			end
			for _ = 1, 30 do
				advance(1 / 60)
				renderSteps.WildRushRide(1 / 60)
			end
			check("cavalier : sans joints R15, aucune erreur (degradation gracieuse)", #warnings == warnRide)
			check("cavalier : aucune erreur de rendu", #warnings == warnRide)
		end
		-- ECRAN DE FIN : donnees reelles de RunEnded.Breakdown, compte a rebours, saison et objectifs avances, boutons
		do
			local warnEnd = #warnings
			local lastView
			for _, e in ipairs(rawget(UpdateRemote, "_fired")) do
				if e[1] == alice and e[2] == "Progress" then
					lastView = e[3]
				end
			end
			local function copyLevel(level, mutate)
				local out = {}
				for k, v in pairs(level) do
					out[k] = v
				end
				out.Objectives = {}
				for i, o in ipairs(level.Objectives or {}) do
					local c = {}
					for k, v in pairs(o) do
						c[k] = v
					end
					out.Objectives[i] = c
				end
				if mutate then
					mutate(out)
				end
				return out
			end
			local baseLevel = copyLevel(lastView.Level)
			if #baseLevel.Objectives == 0 then
				table.insert(
					baseLevel.Objectives,
					{ Kind = "RunDistance", Have = 100, Target = 1500, Stars = 0, Done = false }
				)
			end
			local kind = baseLevel.Objectives[1].Kind
			local startHave = baseLevel.Objectives[1].Have or 0
			local function progressView(points, have)
				local view = {}
				for k, v in pairs(lastView) do
					view[k] = v
				end
				view.SeasonPoints = points
				view.Level = copyLevel(baseLevel, function(l)
					l.Objectives[1].Have = have
				end)
				return view
			end
			UpdateRemote.OnClientEvent:Fire("Progress", progressView(100, startHave))
			UpdateRemote.OnClientEvent:Fire(
				"RunStarted",
				{ DisplayName = "Buffle", Coins = 0, Best = 700, Zone = "Savane" }
			)
			advance(0.1)
			local runSent, hubSent = #rawget(Remotes.Run, "_firedServer"), #rawget(Remotes.HubEnter, "_firedServer")
			UpdateRemote.OnClientEvent:Fire("RunEnded", {
				Distance = 812,
				Best = 812,
				Coins = 1500,
				CoinsRun = 120,
				PerkCoins = 10,
				Bonus = 40,
				Captures = 2,
				Reason = "Obstacle",
				Breakdown = {
					Zone = "Savane",
					Mult = 1,
					Distance = 812,
					Crates = 6,
					CrateCoins = 120,
					MissionCoins = 40,
					PerkCoins = 10,
					Total = 170,
				},
			})
			advance(0.05)
			local es = gui:FindFirstChild("EndScreen")
			local function rowsText()
				local out = {}
				for _, row in ipairs(es.Stats:GetChildren()) do
					if row.ClassName == "Frame" then
						out[row.Label.Text] = row.Value.Text
					end
				end
				return out
			end
			check(
				"fin : ecran visible, titre selon la raison",
				es ~= nil and es.Visible == true and es.Title.Text == "CHOC CONTRE UN OBSTACLE !"
			)
			check(
				"fin : record annonce (812 > 700)",
				es.Distance.Text:find("NOUVEAU RECORD") ~= nil and es.Distance.Text:find("812") ~= nil
			)
			check(
				"fin : total de pieces du Breakdown",
				es.Coins.Text:find("%+170") ~= nil and es.Coins.Text:find("1\u{00A0}500") ~= nil
			)
			-- retour v98 S3 : panneau de fin opaque et net, contenu DEVANT le fond (ZIndex Global), etat final force meme si le
			-- tween d'ouverture est interrompu (le faux TweenService ne joue jamais rien : cas d'un tween annule)
			do
				local below = 0
				local function walk(node)
					for _, d in ipairs(node:GetChildren()) do
						if
							d.ClassName == "TextLabel"
							or d.ClassName == "TextButton"
							or d.ClassName == "Frame"
							or d.ClassName == "ScrollingFrame"
						then
							if d.ZIndex <= es.ZIndex then
								below += 1
							end
						end
						walk(d)
					end
				end
				walk(es)
				check("S3 : fin : fond plein (BackgroundTransparency 0)", es.BackgroundTransparency == 0)
				check("S3 : fin : titres, lignes et boutons devant le fond (ZIndex > panneau)", below == 0)
				advance(0.3)
				local sc = es:FindFirstChild("OpenScale")
				check(
					"S3 : fin : animation interrompue -> etat final force (echelle 1, opaque)",
					sc ~= nil and sc.Scale == 1 and es.BackgroundTransparency == 0
				)
				check(
					"S3 : fin : distance et pieces du HUD cachees (plus de chevauchement en haut a gauche)",
					gui:FindFirstChild("Distance").Visible == false and gui:FindFirstChild("Coins").Visible == false
				)
				check(
					"S3 : fin : REJOUER et RETOUR AU ZOO visibles et cliquables",
					es.EndRetry.Visible ~= false and es.EndHub.Visible ~= false and es.EndRetry.ZIndex > es.ZIndex
				)
				check("S3 : fin : panneau sous la barre Roblox (58 px)", es.Position.Y.Offset >= 58)
			end
			advance(0.1)
			local mid = es.Stats:GetChildren()
			local midDistance = nil
			for _, row in ipairs(mid) do
				if row.ClassName == "Frame" and row.Label.Text == "DISTANCE" then
					midDistance = tonumber(string.match(row.Value.Text, "%d+"))
				end
			end
			check(
				"fin : compte a rebours en cours (distance entre 0 et 812)",
				midDistance ~= nil and midDistance > 0 and midDistance < 812
			)
			advance(1.5)
			local rows = rowsText()
			check(
				"fin : valeurs finales (distance, caisses, total, captures)",
				rows["DISTANCE"] == "812\u{00A0}m"
					and rows["CAISSES DE PIÈCES"] == "6 · +120"
					and rows["TOTAL PIÈCES"] == "+170"
					and rows["CAPTURES"] == "2"
			)
			check("fin : missions et habitats", rows["MISSIONS"] == "+40" and rows["HABITATS"] == "+10")
			UpdateRemote.OnClientEvent:Fire("Progress", progressView(180, startHave + 412))
			advance(0.1)
			rows = rowsText()
			check(
				"fin : ligne POINTS DE SAISON masquee (drapeau Launch SEASON_COUNTER = false)",
				rows["POINTS DE SAISON"] == nil
			)
			local board = es.QuestBoard
			local marked = false
			for _, d in ipairs(board:GetDescendants()) do
				if d.ClassName == "TextLabel" and d.Text:find("%+412") then
					marked = true
				end
			end
			check("fin : objectif avance marque (+412) dans le tableau de niveau", board.Visible == true and marked)
			check(
				"fin : seulement REJOUER et RETOUR AU ZOO (MONTURE / MON ZOO : drapeau END_BUTTONS_EXTRA)",
				es.EndRetry.Text == "REJOUER"
					and es.EndRetry.Visible ~= false
					and es.EndHub.Text == "RETOUR AU ZOO"
					and es.EndHub.TextSize >= 14
					and es.EndHub.TextSize * 0.62 * 13 <= es.EndHub.AbsoluteSize.X + 1
					and es.EndMount.Visible == false
					and es.EndZoo.Visible == false
			)
			check(
				"fin : boutons >= 48 px de haut, sans chevauchement",
				es.EndRetry.Size.Y.Offset >= 48
					and es.EndRetry.Position.X.Scale + es.EndRetry.Size.X.Scale <= es.EndHub.Position.X.Scale
			)
			es.EndRetry.Activated:Fire()
			es.EndHub.Activated:Fire()
			advance(0.05)
			check(
				"fin : REJOUER demande une course, HUB retourne au bateau",
				#rawget(Remotes.Run, "_firedServer") == runSent + 1
					and #rawget(Remotes.HubEnter, "_firedServer") == hubSent + 1
					and es.Visible == false
			)
			check(
				"fin : HUB ne laisse jamais d'ecran vide (indicateur RETOUR AU ZOO tant que le bateau n'est pas pret)",
				gui:FindFirstChild("ReturnVeil") ~= nil and gui.ReturnVeil.Visible == true
			)
			advance(8.2)
			check(
				"fin : sans reponse du serveur, l'ecran de fin revient (jamais bloque sur un ecran vide)",
				gui.ReturnVeil.Visible == false and es.Visible == true
			)
			UpdateRemote.OnClientEvent:Fire(
				"RunEnded",
				{ Distance = 5, Best = 800, Coins = 10, CoinsRun = 0, Reason = "Obstacle" }
			)
			advance(0.1)
			check("fin : sans Breakdown ni Progress, aucune erreur", es.Visible == true and #warnings == warnEnd)
			UpdateRemote.OnClientEvent:Fire(
				"RunStarted",
				{ DisplayName = "Buffle", Coins = 0, Best = 800, Zone = "Savane" }
			)
			advance(0.1)
			check("fin : nouvelle course = ecran de fin masque", es.Visible == false)
		end
		local variantIds, labeled, total = {}, 0, 0
		for _, m in ipairs(mine:GetDescendants()) do
			if
				m.ClassName == "Model"
				and rawget(m, "_attrs").AnimalName
				and rawget(m, "_attrs").VariantId
				and rawget(m, "_parent").Name == "Segment"
			then
				total += 1
				variantIds[rawget(m, "_attrs").VariantId] = true
				for _, c in ipairs(rawget(m, "_children")) do
					-- v98 S9 : l'etiquette locale « NOUVEAU » (WRNewBadge) s'ajoute aux especes non capturees : on ne
					-- compte ici que l'etiquette de variante
					if c.ClassName == "BillboardGui" and c.Name ~= "WRNewBadge" then
						labeled += 1
					end
				end
			end
		end
		check(
			"animaux sauvages : tous ont une variante et une etiquette (" .. total .. ")",
			total > 0 and labeled == total
		)
		if wild then
			alice.Character.HumanoidRootPart.CFrame =
				roblox.CFrame.new(wild:GetPivot().Position + roblox.Vector3.new(6, 5, 8))
			UpdateRemote.OnClientEvent:Fire(
				"Leap",
				{ Speed = 38, Duration = 1.05, Radius = 9, DiveRange = 16, Peak = 8 }
			)
			for _ = 1, 12 do
				renderSteps.WildRushCamera(1 / 60)
				advance(1 / 60)
			end
			local function highlightCount()
				local n = 0
				for _, d in ipairs(workspace:GetDescendants()) do
					if d.ClassName == "Highlight" then
						n += 1
					end
				end
				return n
			end
			-- v87 : autorite serveur sur la cible : sans evenement Target, le client ne surligne rien de lui-meme
			check("client : aucun surlignage sans cible annoncee par le serveur", highlightCount() == 0)
			UpdateRemote.OnClientEvent:Fire(
				"Target",
				{ Valid = true, Name = "Zebre", Pos = wild:GetPivot().Position + roblox.Vector3.new(1, 0, 1) }
			)
			for _ = 1, 8 do
				renderSteps.WildRushCamera(1 / 60)
				advance(1 / 60)
			end
			local fxFolder = workspace:FindFirstChild("WildRushFX")
			local dashes = 0
			for _, c in ipairs(fxFolder:GetChildren()) do
				if c.Name:find("^Dash") then
					dashes += 1
				end
			end
			check("client : cercle de ciblage affiche (" .. dashes .. " pointilles)", dashes >= 20)
			check("client : animal vise par le serveur surligne", wild:FindFirstChild("Highlight") ~= nil or (function()
				for _, c in ipairs(rawget(wild, "_children")) do
					if c.ClassName == "Highlight" then
						return true
					end
				end
				return false
			end)())
			check(
				"client : bandeau de cible tenu a jour mais masque (drapeau TARGET_BANNER)",
				gui:FindFirstChild("Target").Text:find("PLONGER") ~= nil
					and gui:FindFirstChild("Target").Visible == false
			)
			check(
				-- v98 (S5) : base 38 (avant 55, seuil 50,5 alors toujours vrai) ; elan du saut borne a +1..3 degres
				"client : camera accelere (FOV au-dessus du champ de base 38, elan <= 3 degres)",
				workspace.CurrentCamera.FieldOfView > 38.05 and workspace.CurrentCamera.FieldOfView < 41.01
			)
			do
				local highlights = 0
				for _, d in ipairs(workspace:GetDescendants()) do
					if d.ClassName == "Highlight" then
						highlights += 1
					end
				end
				check("client : un seul Highlight (limite Roblox : 31), jaune", highlights == 1)
			end
			UpdateRemote.OnClientEvent:Fire(
				"Rope",
				{ Animal = "Zebra", TargetPos = wild:GetPivot().Position, RopeTime = 0.18 }
			)
			for _ = 1, 8 do
				renderSteps.WildRushCamera(1 / 60)
				advance(1 / 60)
			end
			local ropeParts = 0
			for _, c in ipairs(fxFolder:GetChildren()) do
				if c.Name:find("^Rope") then
					ropeParts += 1
				end
			end
			check("client : corde animee affichee (" .. ropeParts .. " segments)", ropeParts >= 10)
			-- refonte B : l'atterrissage (Mounted) retire les effets de vol ; la capture (Captured) vient apres le cercle
			-- retours v103 (remplace R7 v95 pour l'affichage) : le cercle de capture n'est DESSINE que pour une nouveaute
			-- (Mounted.New, calcule par le serveur) ; un animal deja possede se monte sans cercle (minuterie serveur inchangee)
			local function ringVisible()
				local ringFolder = workspace:FindFirstChild("TameRing")
				local seen = 0
				for _, c in ipairs(ringFolder and ringFolder:GetChildren() or {}) do
					if c.Transparency < 1 then
						seen += 1
					end
				end
				return seen
			end
			UpdateRemote.OnClientEvent:Fire("Mounted", {
				Animal = "Zebra",
				DisplayName = "Zebre",
				TameTime = 3,
				New = true,
				NewSpecies = true,
				Coins = 100,
				Pos = wild:GetPivot().Position,
			})
			for _ = 1, 3 do
				advance(1 / 60)
			end
			check("client v103 : espece NOUVELLE : cercle de capture dessine (28 segments)", ringVisible() == 28)
			UpdateRemote.OnClientEvent:Fire("TameCancel", { Animal = "Zebra", Reason = "released" })
			UpdateRemote.OnClientEvent:Fire("Mounted", {
				Animal = "Zebra",
				DisplayName = "Zebre",
				TameTime = 3,
				New = false,
				NewSpecies = false,
				Coins = 100,
				Pos = wild:GetPivot().Position,
			})
			for _ = 1, 3 do
				advance(1 / 60)
			end
			check("client v103 : espece DEJA possedee : aucun cercle dessine", ringVisible() == 0)
			UpdateRemote.OnClientEvent:Fire("Captured", {
				Animal = "Zebra",
				DisplayName = "Zebre",
				VariantName = "Zebre",
				Rarity = "Common",
				New = false,
				NewSpecies = false,
				Reward = 0,
				Coins = 100,
				Pos = wild:GetPivot().Position,
			})
			-- retours v98 S11 (remplace R7 v95) : un animal DEJA possede ne s'annonce plus (une espece ne se capture qu'une
			-- fois) ; le cercle se termine sans annonce. Une nouvelle espece est annoncee « CAPTURÉ ! ».
			check(
				"client S11 : capture d'un animal deja possede : aucune annonce « CAPTURÉ ! »",
				workspace:FindFirstChild("CaptureAnnounce") == nil
			)
			check("client v103 : capture d'un animal deja possede : aucun eclat du cercle", ringVisible() == 0)
			UpdateRemote.OnClientEvent:Fire("Captured", {
				Animal = "Zebra",
				DisplayName = "Zebre",
				VariantName = "Zebre",
				Rarity = "Common",
				New = true,
				NewSpecies = true,
				Reward = 0,
				Coins = 100,
				Pos = wild:GetPivot().Position,
			})
			local announce = workspace:FindFirstChild("CaptureAnnounce")
			local announceLabel = announce and announce:FindFirstChildOfClass("BillboardGui")
			announceLabel = announceLabel and announceLabel:FindFirstChildOfClass("TextLabel")
			check(
				"client S11 : capture d'une NOUVELLE espece annoncee « CAPTURÉ ! »",
				announceLabel ~= nil and announceLabel.Text == "CAPTURÉ !"
			)
			for _ = 1, 5 do
				renderSteps.WildRushCamera(1 / 60)
				advance(1 / 60)
			end
			local leftover = 0
			for _, c in ipairs(fxFolder:GetChildren()) do
				if c.Name:find("^Dash") or c.Name:find("^Rope") then
					leftover += 1
				end
			end
			check("client : effets retires apres la capture", leftover == 0)
			-- caisse d'argent touchee : pieces qui jaillissent + compteur flottant, puis tout est retire (course non interrompue)
			local pos = wild:GetPivot().Position
			UpdateRemote.OnClientEvent:Fire("CrateHit", { Pos = pos, Amount = 42, Total = 42, Coins = 142 })
			advance(0.1)
			local crateCoins, counter = 0, false
			for _, c in ipairs(fxFolder:GetChildren()) do
				if c.Name == "CrateCoin" then
					crateCoins += 1
				elseif c.Name == "CrateCounter" then
					counter = true
				end
			end
			check("client : caisse d'argent : pieces et compteur affiches", crateCoins >= 6 and counter)
			UpdateRemote.OnClientEvent:Fire("CrateHit", { Pos = pos, Amount = 0, Total = 0, Coins = 142 }) -- entrainement libre : sans compteur
			advance(1.2)
			local rest = 0
			for _, c in ipairs(fxFolder:GetChildren()) do
				if c.Name == "CrateCoin" or c.Name == "CrateCounter" then
					rest += 1
				end
			end
			check("client : caisse d'argent : effets retires apres l'animation", rest == 0)
			UpdateRemote.OnClientEvent:Fire(
				"Leap",
				{ Speed = 38, Duration = 1.05, Radius = 9, DiveRange = 16, Peak = 8 }
			)
			advance(0.1)
			UpdateRemote.OnClientEvent:Fire("Revived", { Remaining = 2 })
			advance(0.1)
			check("client : effets retires apres une reapparition", #fxFolder:GetChildren() <= 14)
			check(
				"client : toast de reapparition accorde (2 restantes), bref",
				gui.Message.Text:find("2 restantes", 1, true) ~= nil
			)
			UpdateRemote.OnClientEvent:Fire(
				"Leap",
				{ Speed = 38, Duration = 1.05, Radius = 9, DiveRange = 16, Peak = 8 }
			)
			UpdateRemote.OnClientEvent:Fire("Target", { Valid = true, Name = "Zebre", Pos = wild:GetPivot().Position })
			UpdateRemote.OnClientEvent:Fire("Brake", { On = true })
			advance(0.1)
			UpdateRemote.OnClientEvent:Fire("Remount", { Animal = "Buffalo" })
			advance(0.1)
			check(
				"client : retombee en selle (Remount) : effets et surlignage retires, message",
				#fxFolder:GetChildren() <= 14
					and highlightCount() == 0
					and gui:FindFirstChild("Message") ~= nil
					and tostring(gui:FindFirstChild("Message").Text):find("SELLE") ~= nil
			)
		end
		-- bandeau des couloirs du boss : cases rouges sur les couloirs vises, vertes ailleurs
		UpdateRemote.OnClientEvent:Fire(
			"Boss",
			{ Phase = "Telegraph", Lanes = { 1, 2, 5 }, Wave = 1, Waves = 8, Time = 1.4 }
		)
		for _ = 1, 5 do
			renderSteps.WildRushCamera(1 / 60)
			advance(1 / 60)
		end
		local strip = gui:FindFirstChild("LaneStrip")
		local function cellRed(i)
			local c = strip:FindFirstChild("Lane" .. i).BackgroundColor3
			return c.R > 0.4 and c.G < 0.3
		end
		check(
			"client : bandeau boss visible, couloirs 1-2-5 rouges, autres verts",
			strip.Visible
				and cellRed(1)
				and cellRed(2)
				and cellRed(5)
				and not cellRed(3)
				and not cellRed(4)
				and not cellRed(6)
		)
		UpdateRemote.OnClientEvent:Fire("Boss", { Phase = "Charge", Lanes = { 1, 2, 5 }, Wave = 1 })
		renderSteps.WildRushCamera(1 / 60)
		check("client : charge = cases blanches", strip:FindFirstChild("Lane1").BackgroundColor3.G > 0.9)
		UpdateRemote.OnClientEvent:Fire(
			"RunEnded",
			{ Reason = "Boss", Distance = 10, Coins = 0, CoinsRun = 0, Best = 0 }
		)
		advance(0.1)
		check("client : bandeau masque en fin de course", strip.Visible == false)
		-- decouverte d'espece cote client : message NOUVELLE ESPECE et bandes noires pendant le ralenti
		UpdateRemote.OnClientEvent:Fire("Captured", {
			Animal = "Zebra",
			DisplayName = "Zebre",
			VariantName = "Zebre",
			Rarity = "Common",
			RarityName = "Commun",
			New = true,
			NewSpecies = true,
			Reward = 5,
			Coins = 0,
			Pos = nil,
		})
		renderSteps.WildRushCamera(1 / 60)
		check(
			"client : decouverte d'espece annoncee",
			gui:FindFirstChild("Message").Text:find("NOUVELLE ESPÈCE : ZEBRE") ~= nil
				and gui:FindFirstChild("LetterTop").Visible == false
		)
		gui:FindFirstChild("Message").Text = ""
		UpdateRemote.OnClientEvent:Fire("Captured", {
			Animal = "Zebra",
			DisplayName = "Zebre",
			VariantName = "Zebre",
			Rarity = "Common",
			RarityName = "Commun",
			New = false,
			NewSpecies = false,
			Reward = 5,
			Coins = 0,
			Pos = nil,
		})
		renderSteps.WildRushCamera(1 / 60)
		-- retours v98 S11 : un animal deja possede ne produit plus AUCUN toast (avant : le nom de la monture)
		check(
			"client : sans nouveaute, aucun message (ni NOUVELLE ESPECE ni nom) (S11)",
			gui:FindFirstChild("Message").Text == ""
		)
		UpdateRemote.OnClientEvent:Fire("RunStarted", { DisplayName = "CANON", Coins = 0, Best = 0, Zone = "Savane" })
		advance(0.1)
		-- retour au bateau : un panneau ouvert masque JOUER, le selecteur de monture, la rangee et la ligne boss
		UpdateRemote.OnClientEvent:Fire("Loaded", { Coins = 1000, ZooPaused = false })
		UpdateRemote.OnClientEvent:Fire("Hub", { Enabled = true, Center = roblox.Vector3.new(0, 160, 0) })
		advance(0.1)
		check(
			"hub : controles du bateau visibles sans panneau",
			gui.Play.Visible == true and gui.MountPicker.Visible == true and gui.ZooButton.Visible == true
		)
		do
			-- images Blender (UIImages) branchees : icones des tuiles, piece du compteur, logo au-dessus de JOUER
			local icons = require("../src/ReplicatedStorage/WildRush/UIImages").Icons
			local function imageOf(root, name)
				local d = root and root:FindFirstChild(name, true)
				return d and d.ClassName == "ImageLabel" and d.Image or nil
			end
			check(
				"hub : icone ZOO = image zoo_maison, ALBUM = image album (sinon dessin)",
				imageOf(gui.ZooButton, "Image") == icons.zoo_maison
					and imageOf(gui.CollectionButton, "Image") == icons.album
			)
			check("hub : piece du compteur = image piece", imageOf(gui, "CoinIcon") == icons.piece)
			local logo = gui:FindFirstChild("Logo")
			check(
				"hub : logo WILD RUSH pose (image logo_wild_rush, non cliquable)",
				logo ~= nil and logo.Image == icons.logo_wild_rush and logo.Active == false and logo.Visible == true
			)
		end
		local requested0 = #rawget(Remotes.ProgressRequest, "_firedServer")
		gui:FindFirstChild("ZooButton").Activated:Fire()
		advance(0.1)
		local zrootQuick = gui:FindFirstChild("ZooRoot")
		check(
			"client : bouton ZOO ouvre directement le seul « MON ZOO » (ZooUI), pas l'ancien panneau",
			zrootQuick ~= nil and zrootQuick.Visible == true and panel.Visible == false
		)
		check(
			"hub : zoo ouvert = JOUER, monture, rangee et ligne boss masques",
			gui.Play.Visible == false
				and gui.MountPicker.Visible == false
				and gui.ZooButton.Visible == false
				and gui.BossButton.Visible == false
		)
		check(
			"client : l'ouverture demande les donnees au serveur",
			#rawget(Remotes.ProgressRequest, "_firedServer") > requested0
		)
		zrootQuick:FindFirstChild("Close").Activated:Fire()
		advance(0.1)
		check(
			"hub : fermeture du zoo = controles du bateau restaures",
			zrootQuick.Visible == false and gui.Play.Visible == true and gui.ZooButton.Visible == true
		)
		check("hub : retour d'action visible au-dessus des panneaux (ZIndex du message)", gui.Message.ZIndex >= 50)
		-- fournit une vue et verifie les lignes
		local view = {
			Coins = 1000,
			Gems = 3,
			Zoo = {
				Buffalo = { Level = 1, Pending = 12, Income = 6, NextCost = 200 },
				Tiger = { Level = 3, Pending = 0, Income = 60 },
			},
			Missions = {
				{
					id = "p_boss",
					label = "Vaincre",
					target = 1,
					progress = 0,
					reward = { coins = 300, gems = 2 },
					status = "active",
				},
				{
					id = "p_habitat",
					label = "Habitat",
					target = 1,
					progress = 1,
					reward = { coins = 250, gems = 1 },
					status = "claimed",
				},
			},
			Daily = {
				{
					id = "d_distance",
					label = "Parcourir 3000 m au total",
					target = 3000,
					progress = 3000,
					reward = { coins = 100 },
					status = "claimable",
				},
			},
			Weekly = {
				{
					id = "w_explore",
					label = "Terminer 25 explorations",
					target = 25,
					progress = 25,
					reward = { coins = 400 },
					status = "claimable",
				},
			},
			Bonuses = {},
		}
		UpdateRemote.OnClientEvent:Fire("Progress", view)
		advance(0.1)
		local list = panel:FindFirstChild("List")
		-- collection et mission boss
		UpdateRemote.OnClientEvent:Fire("Progress", {
			Coins = 1000,
			Gems = 0,
			Zoo = {},
			Missions = {},
			Variants = { "Buffalo_Base", "Buffalo_Dore", "Zebra_Base" },
			Discovered = { "Buffalo", "Zebra" },
			BossUnlocked = false,
			BossOwned = 2,
			BossNeeded = 6,
		})
		advance(0.1)
		local bossButton = gui:FindFirstChild("BossButton")
		check(
			"client : boss verrouille : ligne masquee au bateau (drapeau BOSS_LINE_PERMANENT), texte 2/6 tenu a jour",
			bossButton.Text:find("2/6") ~= nil and bossButton.Visible == false
		)
		local bossSent = #rawget(Remotes.Run, "_firedServer")
		bossButton.Activated:Fire()
		advance(0.1)
		check("client : boss verrouille n'envoie rien", #rawget(Remotes.Run, "_firedServer") == bossSent)
		-- ALBUM (refonte C2, R42 ; rendu JAMAIS vu : faux Instances) : grille de vignettes, compteur, filtres, fiche, budget
		gui:FindFirstChild("CollectionButton").Activated:Fire()
		advance(0.1)
		local album = gui:FindFirstChild("AlbumRoot")
		local function albumText(needle)
			for _, d in ipairs(album:GetDescendants()) do
				if
					(d.ClassName == "TextLabel" or d.ClassName == "TextButton")
					and tostring(d.Text):find(needle, 1, true)
				then
					return d
				end
			end
			return nil
		end
		local function countClass(root, class)
			local n = 0
			for _, d in ipairs(root:GetDescendants()) do
				if d.ClassName == class then
					n += 1
				end
			end
			return n
		end
		check(
			"album : ouvert (panneau liste masque, controles du bateau masques)",
			album ~= nil and album.Visible == true and panel.Visible == false and gui.Play.Visible == false
		)
		check("album : compteur des especes capturees (Buffle + Zebre)", albumText("2/54 découvertes") ~= nil)
		check(
			"album : vignettes des especes (grille non vide), capturees en image Blender ou en 3D, autres en silhouette « ? »",
			album:FindFirstChild("Cell_Buffalo", true) ~= nil
				and (album:FindFirstChild("Cell_Buffalo", true):FindFirstChild("PhotoImage", true) ~= nil or album
					:FindFirstChild("Cell_Buffalo", true)
					:FindFirstChild("Photo3D", true) ~= nil)
				and album:FindFirstChild("Cell_Elephant", true) ~= nil
				and album:FindFirstChild("Cell_Elephant", true):FindFirstChild("Unknown", true) ~= nil
		)
		do
			-- vignette d'espece approuvee (UIImages.Species) a la place de l'apercu 3D ; sans image : ViewportFrame
			local species = require("../src/ReplicatedStorage/WildRush/UIImages").Species
			local img = album:FindFirstChild("Cell_Buffalo", true):FindFirstChild("PhotoImage", true)
			-- retour v95 R9 : buffle DORE possede -> apercu 3D recolore (l'image plate ne montre que la variante de base)
			local zebraImg = album:FindFirstChild("Cell_Zebra", true):FindFirstChild("PhotoImage", true)
			check(
				"album : buffle dore = apercu 3D recolore ; zebre de base = UIImages.Species.Zebra (sinon apercu 3D)",
				img == nil
					and album:FindFirstChild("Cell_Buffalo", true):FindFirstChild("Photo3D", true) ~= nil
					and (
						(species.Zebra ~= nil and zebraImg ~= nil and zebraImg.Image == species.Zebra)
						or (species.Zebra == nil and zebraImg == nil)
					)
			)
		end
		check(
			"album : badge Doré sur le buffle (variante doree possedee)",
			album:FindFirstChild("Cell_Buffalo", true):FindFirstChild("Badge") ~= nil
		)
		check("album : budget <= 12 apercus 3D par page", countClass(album, "ViewportFrame") <= 12)
		check(
			"album : filtres par ile (Toutes + 5 iles)",
			albumText("Savane 2/11") ~= nil and albumText("Antique 0/13") ~= nil
		)
		album:FindFirstChild("Open_Buffalo", true).Activated:Fire()
		check(
			"album : fiche au clic (nom, rarete, variantes, habitat)",
			album:FindFirstChild("Detail", true).Visible == true
				and albumText("Buffle africain") ~= nil
				and albumText("Variantes capturées : 2/9") ~= nil
				and albumText("Buffle Doré") ~= nil
		)
		check("album : fiche + grille toujours <= 12 apercus 3D", countClass(album, "ViewportFrame") <= 12)
		album:FindFirstChild("Back", true).Activated:Fire()
		album:FindFirstChild("Filter_Jungle", true).Activated:Fire()
		check(
			"album : filtre Jungle = especes de la jungle seulement",
			album:FindFirstChild("Cell_Buffalo", true) == nil and album:FindFirstChild("Cell_Gorilla", true) ~= nil
		)
		album:FindFirstChild("Close", true).Activated:Fire()
		advance(0.1)
		check(
			"album : fermeture = apercus 3D detruits, controles du bateau revenus",
			album.Visible == false and countClass(album, "ViewportFrame") == 0 and gui.Play.Visible == true
		)
		UpdateRemote.OnClientEvent:Fire("Progress", {
			Coins = 1000,
			Gems = 0,
			Zoo = {},
			Missions = {},
			Variants = {},
			BossUnlocked = true,
			BossOwned = 6,
			BossNeeded = 6,
		})
		advance(0.1)
		bossButton.Activated:Fire()
		advance(0.1)
		local runLog = rawget(Remotes.Run, "_firedServer")
		check("client : boss debloque envoie Run('Boss')", #runLog == bossSent + 1 and runLog[#runLog][1] == "Boss")
		UpdateRemote.OnClientEvent:Fire("Progress", view)
		gui:FindFirstChild("MissionsButton").Activated:Fire()
		advance(0.1)
		-- (pas plus de ~0,15 s virtuelles ici : les scenarios serveur suivants sont sensibles a l'horloge)
		-- bloc-notes des missions (MissionsUI) : bandeau Mule, onglets, defis, reclamation, fermeture
		local pad = gui:FindFirstChild("MissionsPad")
		check(
			"client : bloc-notes des missions affiche, panneau liste masque",
			pad ~= nil and pad.Visible == true and panel.Visible == false
		)
		local function padButton(text)
			for _, d in ipairs(pad:GetDescendants()) do
				if d.ClassName == "TextButton" and d.Text:find(text, 1, true) then
					return d
				end
			end
			return nil
		end
		check(
			"missions : sortie basique : quotidiennes seules (onglets Hebdomadaires / Succes masques), bannieres d'achat Mule / Pack en vente",
			pad.Tab_weekly.Visible == false
				and pad.Tab_missions.Visible == false
				and padButton("RÉCLAMER") ~= nil
		)
		check("missions : croix de fermeture >= 44 px", pad.Close.Size.X.Offset >= 44 and pad.Close.Size.Y.Offset >= 44)
		-- fonctions rallumees par les seuls drapeaux Launch : le comportement complet reste teste
		local LaunchMs = fakeRequire(WildRushFolder:FindFirstChild("Launch"))
		LaunchMs.Flags.MISSIONS_WEEKLY, LaunchMs.Flags.ACHIEVEMENTS = true, true
		LaunchMs.Flags.PURCHASE_BANNERS_IN_MISSIONS = true
		pad.Tab_daily.Activated:Fire()
		check(
			"client : 3 onglets Quotidiennes, Hebdomadaires, Succes",
			padButton("Quotidiennes") ~= nil
				and padButton("Hebdomadaires") ~= nil
				and padButton("Succès") ~= nil
				and pad.Tab_weekly.Visible == true
		)
		check("client : bandeau Mule : produit cree = ACHETER", padButton("ACHETER") ~= nil)
		local claimBtn = padButton("RÉCLAMER")
		check("client : bouton RECLAMER pour la quotidienne terminee", claimBtn ~= nil)
		if claimBtn then
			claimBtn.Activated:Fire()
		end
		advance(0.01)
		local claims = rawget(Remotes.MissionClaim, "_firedServer")
		check("client : MissionClaim(d_distance) envoye", #claims >= 1 and claims[#claims][1] == "d_distance")
		view.Board = { MuleActive = false, Mult = 1, DayLeft = 7200, WeekLeft = 90000 }
		UpdateRemote.OnClientEvent:Fire("Progress", view)
		advance(0.01)
		local function labelShown(fragment)
			for _, d in ipairs(pad:GetDescendants()) do
				if d.ClassName == "TextLabel" and d.Text:find(fragment, 1, true) then
					return true
				end
			end
			return false
		end
		check("client : compte a rebours des quotidiennes affiche", labelShown("Nouvelles quotidiennes dans"))
		padButton("Hebdomadaires").Activated:Fire()
		advance(0.01)
		check("client : compte a rebours des hebdomadaires affiche", labelShown("Nouvelles hebdomadaires dans"))
		local weeklyBtn = padButton("RÉCLAMER")
		check("client : hebdomadaires listees avec bouton RECLAMER", weeklyBtn ~= nil)
		if weeklyBtn then
			weeklyBtn.Activated:Fire()
		end
		advance(0.01)
		claims = rawget(Remotes.MissionClaim, "_firedServer")
		check("client : MissionClaim(w_explore) envoye pour l'hebdomadaire", claims[#claims][1] == "w_explore")
		padButton("Succès").Activated:Fire()
		advance(0.01)
		check("client : onglet Succes sans compte a rebours", not labelShown("Nouvelles "))
		pad:FindFirstChild("Close").Activated:Fire()
		advance(0.01)
		check("client : fermeture du bloc-notes", pad.Visible == false and panel.Visible == false)
		LaunchMs.Flags.MISSIONS_WEEKLY, LaunchMs.Flags.ACHIEVEMENTS = false, false
		LaunchMs.Flags.PURCHASE_BANNERS_IN_MISSIONS = true -- valeur de sortie : Mule et Pack Premier Rodeo en vente
		-- carte : trajet, etapes cochees / cadenas, panneau « Prochain arret » et checklist
		UpdateRemote.OnClientEvent:Fire("Progress", {
			Coins = 1000,
			Gems = 0,
			Zoo = {},
			Missions = {},
			Island = "Savanna",
			Map = {
				{
					Id = 1,
					Name = "Découverte",
					State = "done",
					Objectives = { { Kind = "Explorations", Have = 3, Target = 3, Done = true, Stars = 3 } },
					Reward = { Coins = 50, XP = 20, PerMission = true },
				},
				{
					Id = 2,
					Name = "Exploration",
					State = "current",
					Objectives = {
						{ Kind = "Explorations", Have = 2, Target = 5, Done = false, Stars = 1 },
						{ Kind = "SpeciesDiscovered", Have = 4, Target = 4, Done = true, Stars = 3 },
					},
					Reward = { Coins = 50, XP = 20, PerMission = true },
				},
				{
					Id = 3,
					Name = "Aventurier",
					State = "locked",
					Objectives = {},
					Reward = { Coins = 200, Trophy = "Buffle alpha" },
				},
			},
		})
		gui:FindFirstChild("MapButton").Activated:Fire()
		advance(0.01)
		local mapScreen = gui:FindFirstChild("MapScreen")
		check(
			"client : ecran de carte affiche, panneau liste masque",
			mapScreen ~= nil and mapScreen.Visible == true and panel.Visible == false
		)
		local function mapText(needle)
			for _, d in ipairs(mapScreen:GetDescendants()) do
				if d.ClassName == "TextLabel" and d.Text:find(needle, 1, true) then
					return true
				end
			end
			return false
		end
		-- CARTE VISUELLE (2026-12-16) : les 5 iles sont dessinees ensemble ; le detail du niveau (prochain arret,
		-- recompense, checklist, etapes, Y aller) est dans la FICHE de l'ile, ouverte en touchant l'ile. Les verifications
		-- d'avant restent identiques, mais apres le toucher de l'ile actuelle (avant : detail sous la grande carte).
		check(
			"client : carte visuelle : 5 iles visibles, Savane ouverte (actuelle), Jungle verrouillee, fiche fermee",
			(function()
				local n = 0
				for _, id in ipairs({ "Savanna", "Jungle", "Glacier", "Polar", "Antique" }) do
					local b = mapScreen:FindFirstChild("Island_" .. id, true)
					n += (b ~= nil and b.Visible ~= false) and 1 or 0
				end
				local sheet = mapScreen:FindFirstChild("IslandSheet", true)
				return n == 5
					and mapScreen:FindFirstChild("Island_Savanna", true):GetAttribute("IslandState") == "open"
					and mapScreen:FindFirstChild("Island_Jungle", true):GetAttribute("IslandState") == "locked"
					and sheet ~= nil
					and sheet.Visible == false
					and not mapText("Prochain arrêt")
			end)()
		)
		check(
			"client : carte visuelle : compteurs du bandeau, bouton coffre compact, croix",
			mapScreen:FindFirstChild("Counter_Explorations", true) ~= nil
				and mapScreen:FindFirstChild("Counter_Captured", true) ~= nil
				and mapScreen:FindFirstChild("RewardsButton", true) ~= nil
				and mapScreen:FindFirstChild("RewardsButton", true).TextTransparency == 1
				and mapScreen:FindFirstChild("Back") ~= nil
		)
		mapScreen:FindFirstChild("Island_Savanna", true).Activated:Fire()
		advance(0.01)
		check("client : toucher l'ile ouvre sa fiche", mapScreen:FindFirstChild("IslandSheet", true).Visible == true)
		check(
			"client : carte : Prochain arret et recompense d'exploration",
			mapText("Prochain arrêt : Exploration 2") and mapText("Récompense de course : +50 pièces")
		)
		check(
			"client : carte : checklist (Terminé) pour l'objectif fait seulement",
			mapText("(Terminé)") and not mapText("Explorations ★☆☆ 2/5 (Terminé)")
		)
		check(
			"client : carte : 3 etapes et 2 segments du trajet jaune",
			(function()
				local steps, paths = 0, 0
				for _, d in ipairs(mapScreen:GetDescendants()) do
					if d.Name:match("^Step%d") then
						steps += 1
					end
					if d.Name:match("^Path%d") then
						paths += 1
					end
				end
				return steps == 3 and paths == 2
			end)()
		)
		check(
			"client : carte : boutons JOUER et RETOUR",
			mapScreen:FindFirstChild("Play", true) ~= nil and mapScreen:FindFirstChild("Back", true) ~= nil
		)
		mapScreen:FindFirstChild("Back", true).Activated:Fire()
		advance(0.01)
		check("client : RETOUR ferme la carte", mapScreen.Visible == false and panel.Visible == false)
		-- CARTE VISUELLE : rendu reel du client (faux Instances) sur 5 ecrans : panneau sous la barre et dans l'ecran,
		-- 5 iles dans la toile sans se chevaucher, toile defilee au plus d'un tiers de la carte.
		for _, sz in ipairs({ { 360, 640 }, { 390, 844 }, { 844, 390 }, { 768, 1024 }, { 1920, 1080 } }) do
			rawget(gui, "_props").AbsoluteSize = roblox.Vector2.new(sz[1], sz[2])
			gui:FindFirstChild("MapButton").Activated:Fire()
			advance(0.01)
			local function rectOf(o)
				local p, z, a = o.Position, o.Size, o.AnchorPoint
				local ax, ay = a and a.X or 0, a and a.Y or 0
				return {
					x = p.X.Offset - ax * z.X.Offset,
					y = p.Y.Offset - ay * z.Y.Offset,
					w = z.X.Offset,
					h = z.Y.Offset,
				}
			end
			local sc = rectOf(mapScreen)
			local list = mapScreen:FindFirstChild("IslandList")
			local lr = rectOf(list)
			local canvas = list.CanvasSize
			local ok = mapScreen.Visible == true
				and sc.y >= 36
				and sc.x >= 0
				and sc.x + sc.w <= sz[1]
				and sc.y + sc.h <= sz[2]
			ok = ok and lr.x >= 0 and lr.y >= 0 and lr.x + lr.w <= sc.w and lr.y + lr.h <= sc.h
			local rects = {}
			for _, id in ipairs({ "Savanna", "Jungle", "Glacier", "Polar", "Antique" }) do
				local b = list:FindFirstChild("Island_" .. id)
				local r = b and rectOf(b)
				ok = ok
					and r ~= nil
					and r.x >= 0
					and r.y >= 0
					and r.x + r.w <= canvas.X.Offset
					and r.y + r.h <= canvas.Y.Offset
				table.insert(rects, r or { x = 0, y = 0, w = 0, h = 0 })
			end
			for i = 1, #rects do
				for j = i + 1, #rects do
					local a1, b1 = rects[i], rects[j]
					if a1.x < b1.x + b1.w and b1.x < a1.x + a1.w and a1.y < b1.y + b1.h and b1.y < a1.y + a1.h then
						ok = false
					end
				end
			end
			local extra = math.max(canvas.X.Offset - lr.w, canvas.Y.Offset - lr.h, 0)
			ok = ok and extra <= math.max(lr.w, lr.h) / 3
			check(
				string.format(
					"client : carte visuelle %dx%d : panneau, toile et 5 iles sans chevauchement",
					sz[1],
					sz[2]
				),
				ok
			)
			mapScreen:FindFirstChild("Back").Activated:Fire()
			advance(0.01)
		end
		rawget(gui, "_props").AbsoluteSize = roblox.Vector2.new(800, 600)
		-- CAISSES DE NIVEAU (lot 6) : bouton Recompenses, bouton OUVRIR, animation, resultat et liste persistants
		do
			local OpenCrate, CrateResult = Remotes.OpenCrate, Remotes.CrateResult
			local crateView = {
				Coins = 1000,
				Zoo = {},
				Missions = {},
				Island = "Savanna",
				Map = {
					{
						Id = 1,
						Name = "Découverte",
						State = "current",
						Objectives = {},
						Reward = { Level = 1, Coins = 150 },
					},
					{
						Id = 2,
						Name = "Exploration",
						State = "locked",
						Objectives = {},
						Reward = { Level = 2, Coins = 250, Crate = "Améliorée" },
					},
				},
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
			}
			UpdateRemote.OnClientEvent:Fire("Progress", crateView)
			gui:FindFirstChild("MapButton").Activated:Fire()
			advance(0.01)
			local function labelWith(root, needle)
				for _, d in ipairs(root:GetDescendants()) do
					if (d.ClassName == "TextLabel" or d.ClassName == "TextButton") and d.Text:find(needle, 1, true) then
						return d
					end
				end
				return nil
			end
			local rewardsBtn = mapScreen:FindFirstChild("RewardsButton", true)
			local rewardsPanel = mapScreen:FindFirstChild("RewardsPanel", true)
			check(
				"client : bouton RECOMPENSES avec le nombre de caisses, panneau ferme",
				rewardsBtn ~= nil
					and rewardsBtn.Text == "RÉCOMPENSES (2)"
					and rewardsPanel ~= nil
					and rewardsPanel.Visible == false
			)
			mapScreen:FindFirstChild("Island_Savanna", true).Activated:Fire() -- fiche de l'ile (carte visuelle)
			advance(0.01)
			check(
				"client : la carte annonce la caisse du niveau",
				labelWith(mapScreen, "Récompense du niveau : +150 pièces") ~= nil
			)
			rewardsBtn.Activated:Fire()
			advance(0.01)
			check(
				"client : panneau Recompenses : caisse, contenu fixe et niveaux valides",
				rewardsPanel.Visible == true
					and labelWith(rewardsPanel, "Caisse Rare · Jungle · x2 : 300 pièces") ~= nil
					and labelWith(rewardsPanel, "Jungle · Niveau 3 : +800 pièces + caisse Rare") ~= nil
			)
			local openBtn = rewardsPanel:FindFirstChild("Open_Rare@Jungle", true)
			check("client : bouton OUVRIR present", openBtn ~= nil and openBtn.Text == "OUVRIR")
			local sent = #rawget(OpenCrate, "_firedServer")
			openBtn.Activated:Fire()
			openBtn.Activated:Fire()
			local fired = rawget(OpenCrate, "_firedServer")
			check(
				"client : OUVRIR envoie la cle une seule fois (double clic ignore), rien d'autre",
				#fired == sent + 1 and fired[#fired][1] == "Rare@Jungle" and #fired[#fired] == 1
			)
			CrateResult.OnClientEvent:Fire({
				Ok = true,
				Key = "Rare@Jungle",
				Tier = "Rare",
				Island = "Jungle",
				Coins = 300,
			})
			advance(0.3)
			local gain = rewardsPanel:FindFirstChild("Gain", true)
			check("client : animation en cours, gain pas encore montre", gain ~= nil and gain.Text == "")
			advance(2)
			check(
				"client : fin d'animation : gain affiche, couvercle ouvert",
				gain.Text == "+300 pièces" and rewardsPanel:FindFirstChild("Lid", true).Rotation < -40
			)
			local resultLine = rewardsPanel:FindFirstChild("ResultLine", true)
			check("client : resultat persistant", resultLine.Text == "Caisse Rare ouverte : +300 pièces")
			-- le serveur renvoie l'etat a jour (une caisse de moins) et d'autres messages arrivent : le resultat et la liste restent
			crateView.Crates[1].Count = 1
			UpdateRemote.OnClientEvent:Fire("Progress", crateView)
			UpdateRemote.OnClientEvent:Fire("Message", "Zoo : +10 pièces")
			advance(0.1)
			check(
				"client : resultat conserve apres un autre message et un nouvel etat",
				resultLine.Text == "Caisse Rare ouverte : +300 pièces"
					and labelWith(rewardsPanel, "x1 : 300 pièces") ~= nil
					and rewardsBtn.Text == "RÉCOMPENSES (1)"
			)
			CrateResult.OnClientEvent:Fire({ Ok = false, Reason = "aucune_caisse" })
			check("client : refus du serveur annonce", resultLine.Text == "Plus aucune caisse de ce type.")
			crateView.Crates = {}
			UpdateRemote.OnClientEvent:Fire("Progress", crateView)
			check(
				"client : plus de caisse : message vide, bouton sans compteur, liste des niveaux gardee",
				labelWith(rewardsPanel, "Aucune caisse en attente.") ~= nil
					and rewardsBtn.Text == "RÉCOMPENSES"
					and labelWith(rewardsPanel, "Niveau 3") ~= nil
			)
			rewardsPanel:FindFirstChild("RewardsClose", true).Activated:Fire()
			check("client : FERMER ferme le panneau", rewardsPanel.Visible == false)
			mapScreen:FindFirstChild("Back", true).Activated:Fire()
			advance(0.01)
		end
		-- INTERFACE DU ZOO EVOLUTIF : la vraie interface du client rejoue une vraie vue construite par les modules purs
		do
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
			zs.inventory.lamp, zs.inventory.tree_acacia = 2, 1
			ZVis.advance(zs, t0 + 3600, ZState.rng(9))
			local zview = ZAct.view(zs, { now = t0 + 8 * 86400, active = 3 })
			local zRemote = Remotes.ZooAction
			local zlog = rawget(zRemote, "_firedServer")
			local function lastZoo()
				return zlog[#zlog] and zlog[#zlog][1]
			end
			UpdateRemote.OnClientEvent:Fire("Progress", {
				Coins = 100000,
				Gems = 0,
				Zoo = {},
				Missions = {},
				Variants = {},
				BossUnlocked = false,
				BossOwned = 0,
				BossNeeded = 7,
				Zones = {
					{ Id = "Savanna", Name = "Savane", Cost = 0, Need = 0, Unlocked = true },
					{ Id = "Jungle", Name = "Jungle", Cost = 400, Need = 2, CanUnlock = true },
					{
						Id = "Glacier",
						Name = "Montagnes glacées",
						Cost = 1200,
						Need = 5,
						Label = "pièces insuffisantes",
					},
					{
						Id = "Arctic",
						Name = "Toundra arctique",
						Cost = 3000,
						Need = 9,
						Soon = true,
						Label = "bientôt",
					},
				},
			})
			advance(0.1)
			gui:FindFirstChild("ZooButton").Activated:Fire()
			advance(0.1)
			local zroot = gui:FindFirstChild("ZooRoot")
			check(
				"zoo ui : le bouton ZOO ouvre directement l'interface du zoo (un seul MON ZOO)",
				zroot ~= nil and zroot.Visible == true and panel.Visible == false
			)
			check("zoo ui : ouverture = demande de vue au serveur", lastZoo() ~= nil and lastZoo().action == "view")
			local function find(text, root)
				for _, d in ipairs((root or zroot):GetDescendants()) do
					if d.ClassName == "TextButton" and d.Text:find(text, 1, true) then
						return d
					end
				end
				return nil
			end
			local function click(text)
				local b = find(text)
				if b then
					b.Activated:Fire()
					advance(0.25) -- cadence minimale du client entre deux actions
					return true
				end
				return false
			end
			UpdateRemote.OnClientEvent:Fire("ZooView", zview)
			advance(0.15) -- > MIN_INTERVAL (0,2 s) depuis la demande de vue, avec marge contre l'arrondi flottant de l'horloge virtuelle
			local tabs = zroot:FindFirstChild("Tabs")
			check(
				"zoo ui : sortie basique : 2 onglets visibles (ZOO, HABITATS), Calendrier / Construire / Boutique masques",
				find("ENCAISSER") ~= nil
					and tabs.Tab_menu.Visible == true
					and tabs.Tab_habitats.Visible == true
					and tabs.Tab_calendar.Visible == false
					and tabs.Tab_build.Visible == false
					and tabs.Tab_shop.Visible == false
			)
			check("zoo ui : sortie basique : pas de renommage", zroot:FindFirstChild("NameBox", true) == nil)
			check(
				"zoo ui : zones du bateau dans MON ZOO (ouverte, a ouvrir, fermee avec raison) ; « bientôt » masquee",
				zroot:FindFirstChild("Zone_Savanna", true) ~= nil
					and zroot:FindFirstChild("Zone_Glacier", true) ~= nil
					and zroot:FindFirstChild("Zone_Arctic", true) == nil
			)
			do
				local unlockLog = rawget(Remotes.ZoneUnlock, "_firedServer")
				local before = #unlockLog
				local b = find("OUVRIR")
				if b then
					b.Activated:Fire()
				end
				advance(0.05)
				check(
					"zoo ui : OUVRIR une zone envoie seulement son identifiant (ZoneUnlock)",
					b ~= nil and #unlockLog == before + 1 and unlockLog[#unlockLog][1] == "Jungle"
				)
			end
			tabs.Tab_habitats.Activated:Fire()
			advance(0.1)
			check(
				"zoo ui : sortie basique : habitats avec AMELIORER, sans STYLE ni DECORER",
				find("AMÉLIORER") ~= nil and find("DÉCORER") == nil and find("STYLE") == nil
			)
			do -- audit G3 : l'ecran « Habitat des X » n'offre pas non plus DECORER en sortie basique
				local basicOpen = zroot:FindFirstChild("Open_Buffalo", true)
				if basicOpen then
					basicOpen.Activated:Fire()
					advance(0.25)
				end
				check(
					"zoo ui : sortie basique : ecran Habitat des X sans DECORER (ni BOUTIQUE / CALENDRIER)",
					basicOpen ~= nil
						and zroot:FindFirstChild("HabitatTitle", true) ~= nil
						and find("DÉCORER") == nil
						and find("Avantages") ~= nil
				)
				click("Retour")
			end
			-- fonctions avancees : rallumees par le seul drapeau Launch (aucune autre ligne de code)
			local LaunchM = fakeRequire(WildRushFolder:FindFirstChild("Launch"))
			LaunchM.Flags.ZOO_TABS_ADVANCED = true
			tabs.Tab_menu.Activated:Fire()
			advance(0.25)
			check(
				"zoo ui : drapeau ZOO_TABS_ADVANCED = 5 onglets et renommage de retour",
				tabs.Tab_calendar.Visible == true and zroot:FindFirstChild("NameBox", true) ~= nil
			)
			check("zoo ui : solde affiche", zroot:FindFirstChild("Coins").Text:find("100\u{00A0}000") ~= nil)
			check(
				"zoo ui : ENCAISSER envoie { action = collect } sans montant",
				click("ENCAISSER")
					and lastZoo().action == "collect"
					and next(lastZoo(), nil) ~= nil
					and lastZoo().gained == nil
					and lastZoo().amount == nil
			)
			check("zoo ui : plus de reglage du billet (sans effet sur le revenu)", find("Prix du billet") == nil)
			-- habitats
			zroot:FindFirstChild("Tabs"):FindFirstChild("Tab_habitats").Activated:Fire()
			advance(0.1)
			check("zoo ui : habitats listes avec bouton AMELIORER", find("AMÉLIORER") ~= nil)
			check(
				"zoo ui : AMELIORER envoie l'espece seulement",
				click("AMÉLIORER")
					and lastZoo().action == "upgrade"
					and lastZoo().species == "Buffalo"
					and lastZoo().cost == nil
					and lastZoo().level == nil
			)
			check(
				"zoo ui : DECORER ouvre le detail",
				click("DÉCORER") and find("RETOUR") ~= nil and find("POSER") ~= nil
			)
			check(
				"zoo ui : POSER decoration envoie espece et objet",
				click("POSER")
					and lastZoo().action == "decorate"
					and lastZoo().species == "Buffalo"
					and lastZoo().item == "tree_acacia"
			)
			click("RETOUR")
			-- ecran « Habitat des X » : toucher un habitat de la liste
			local openBtn = zroot:FindFirstChild("Open_Buffalo", true)
			check("zoo ui : un habitat de la liste est tactile", openBtn ~= nil)
			if openBtn then
				openBtn.Activated:Fire()
				advance(0.25)
				-- ecran « Habitat des X » (refonte C2, reference zoo_ref_habitat.jpg ; rendu JAMAIS vu : faux Instances)
				local segs = 0
				for _, d in ipairs(zroot:FindFirstChild("HabitatLevel", true):GetDescendants()) do
					if d.Name:match("^Seg%d$") then
						segs += 1
					end
				end
				check(
					"zoo ui : ecran Habitat des X : titre, ◀ ▶ dessines, domptes, revenu, Niveau n + 9 segments",
					zroot:FindFirstChild("HabitatTitle", true).Text:find("Habitat des ", 1, true) == 1
						and zroot:FindFirstChild("PrevHabitat", true) ~= nil
						and zroot:FindFirstChild("NextHabitat", true) ~= nil
						and zroot:FindFirstChild("Tamed", true).Text:find("captur", 1, true) ~= nil
						and zroot:FindFirstChild("IncomeText", true) ~= nil
						and zroot:FindFirstChild("LevelText", true).Text == "Niveau 1"
						and segs == 9
				)
				check(
					"zoo ui : ecran d'habitat : Retour brun et Jouer vert",
					zroot:FindFirstChild("Back", true) ~= nil and zroot:FindFirstChild("PlayButton", true) ~= nil
				)
				check(
					"zoo ui : AMELIORER de l'ecran envoie l'espece seulement",
					click("AMÉLIORER")
						and lastZoo().action == "upgrade"
						and lastZoo().species == "Buffalo"
						and lastZoo().cost == nil
				)
				local title1 = zroot:FindFirstChild("HabitatTitle", true).Text
				zroot:FindFirstChild("NextHabitat", true).Activated:Fire()
				advance(0.25)
				check(
					"zoo ui : ▶ passe a l'habitat suivant",
					zroot:FindFirstChild("HabitatTitle", true).Text ~= title1
				)
				zroot:FindFirstChild("PrevHabitat", true).Activated:Fire()
				advance(0.25)
				check("zoo ui : Avantages ouvre la liste Lv 9 -> Lv 1", click("Avantages"))
				local perkRows = 0
				for _, d in ipairs(zroot:GetDescendants()) do
					if d.Name:match("^Perk_Lv%d$") then
						perkRows += 1
					end
				end
				check(
					"zoo ui : ecran Avantages : 9 cartes Lv et Retour",
					zroot:FindFirstChild("HabitatTitle", true).Text:find("Habitat des ", 1, true) == 1
						and perkRows == 9
						and zroot:FindFirstChild("Back", true) ~= nil
				)
				check(
					"zoo ui : lignes de niveau dans l'ordre Lv 9 -> Lv 1",
					zroot:FindFirstChild("Perk_Lv9", true).LayoutOrder
						< zroot:FindFirstChild("Perk_Lv1", true).LayoutOrder
				)
				check(
					"zoo ui : Retour des Avantages revient a l'ecran d'habitat",
					click("Retour") and zroot:FindFirstChild("HabitatLevel", true) ~= nil
				)
				check(
					"zoo ui : DECORER de l'ecran ouvre la decoration",
					click("DÉCORER") and find("POSER") ~= nil and find("NIVEAUX") ~= nil
				)
				click("NIVEAUX")
				check("zoo ui : NIVEAUX revient a l'ecran d'habitat", zroot:FindFirstChild("HabitatTitle", true) ~= nil)
				check(
					"zoo ui : Retour de l'ecran revient a la liste",
					click("Retour") and zroot:FindFirstChild("HabitatTitle", true) == nil and find("AMÉLIORER") ~= nil
				)
			end
			-- ENCLOS CLIQUABLES (IMPL-ENCLOS-CLIC, D1/D2c) : ZooUI:OpenPen sur faux Instances (rendu JAMAIS vu)
			do
				local ZooUIClass = fakeRequire(zooUiInst)
				local pgui = Inst.new("ScreenGui")
				local premote = Inst.new("RemoteEvent")
				local function fired()
					return #(rawget(premote, "_firedServer") or {})
				end
				local owned = { "Buffalo_Base", "Buffalo_Dore" }
				local pui = ZooUIClass.new(pgui, premote, function()
					return 100000
				end, {
					getVariants = function()
						return owned
					end,
				})
				pui:OnView(zview) -- vue deja recue (le panneau du zoo l'a demandee avant)
				local f0 = fired()
				pui:OpenPen({ Kind = "animal", Species = "Buffalo", Fresh = { "Buffalo_Dore" } })
				local proot = pui.root
				check(
					"enclos-clic : clic d'enclos = ecran Habitat des X, sans aucune demande au serveur (vue deja recue)",
					proot.Visible == true
						and fired() == f0
						and proot:FindFirstChild("HabitatTitle", true) ~= nil
						and proot:FindFirstChild("HabitatTitle", true).Text:find("Habitat des ", 1, true) == 1
				)
				local np = proot:FindFirstChild("NextPerk", true)
				check(
					"enclos-clic : l'ecran dit ce que fait la prochaine amelioration, avec AMELIORER et son cout",
					np ~= nil
						and np.Text:find("Prochaine amélioration (niv. ", 1, true) == 1
						and proot:FindFirstChild("UpgradeTop", true) ~= nil
						and proot:FindFirstChild("PerksButton", true) ~= nil
				)
				local dore = proot:FindFirstChild("Variant_Buffalo_Dore", true)
				local base = proot:FindFirstChild("Variant_Buffalo_Base", true)
				check(
					"enclos-clic : variantes possedees listees, NOUVEAU seulement sur la nouvelle",
					dore ~= nil
						and dore:FindFirstChild("NewTag") ~= nil
						and base ~= nil
						and base:FindFirstChild("NewTag") == nil
						and proot:FindFirstChild("Variant_Buffalo_Soleil", true) == nil
				)
				local upgrade = proot:FindFirstChild("UpgradeTop", true)
				upgrade.Activated:Fire()
				advance(0.25)
				local log = rawget(premote, "_firedServer") or {}
				check(
					"enclos-clic : AMELIORER passe par le chemin existant (intention upgrade, validee par le serveur)",
					log[#log] ~= nil and log[#log][1].action == "upgrade" and log[#log][1].species == "Buffalo"
				)
				pui:Close()
				check(
					"enclos-clic : fermeture propre (panneau cache, nouveautes oubliees)",
					proot.Visible == false and pui.penCard == nil and pui.freshFor == nil
				)
				pui:OpenPen({
					Kind = "locked",
					Title = "???",
					Lines = { "Débloque cette espèce : capture-la en course." },
				})
				check(
					"enclos-clic : enclos verrouille = « ??? » + condition, sans onglets ni demande",
					proot:FindFirstChild("PenTitle", true) ~= nil
						and proot:FindFirstChild("PenTitle", true).Text == "???"
						and proot:FindFirstChild("PenText", true).Text:find("Débloque cette espèce", 1, true) == 1
						and pui.tabBar.Visible == false
						and proot:FindFirstChild("HabitatTitle", true) == nil
						and fired() == #log
				)
				proot:FindFirstChild("PenOk", true).Activated:Fire()
				check("enclos-clic : OK ferme la carte de l'enclos", proot.Visible == false)
				pui:OpenPen({ Kind = "free", Title = "Parcelle libre", Lines = { "x" } })
				check(
					"enclos-clic : parcelle libre",
					proot:FindFirstChild("PenTitle", true).Text == "Parcelle libre" and fired() == #log
				)
				pui:SetTab("menu")
				check("enclos-clic : changer d'onglet quitte la carte d'enclos", pui.penCard == nil)
				pui:Close()
				-- jamais de vue recue : une seule demande, puis l'ecran d'habitat a l'arrivee de la vue
				local cold = ZooUIClass.new(Inst.new("ScreenGui"), premote, function()
					return 0
				end, {})
				local c0 = fired()
				cold:OpenPen({ Kind = "animal", Species = "Buffalo" })
				check(
					"enclos-clic : sans vue en memoire, une seule demande « view »",
					fired() == c0 + 1 and (rawget(premote, "_firedServer"))[c0 + 1][1].action == "view"
				)
				cold:OnView(zview)
				check(
					"enclos-clic : la vue arrivee affiche l'habitat de l'enclos",
					cold.root:FindFirstChild("HabitatTitle", true) ~= nil
				)
				cold:Close()
			end
			-- construire
			zroot:FindFirstChild("Tabs"):FindFirstChild("Tab_build").Activated:Fire()
			advance(0.1)
			local map = zroot:FindFirstChild("Content"):FindFirstChild("MapHolder"):FindFirstChild("Map")
			check(
				"zoo ui : carte du zoo avec les objets et le curseur",
				map ~= nil and map:FindFirstChild("Cursor") ~= nil and #map:GetChildren() >= #zview.Layout.Items + 1
			)
			check(
				"zoo ui : CHOISIR puis POSER ICI envoie une pose a la case du curseur",
				click("CHOISIR")
					and click("POSER ICI")
					and lastZoo().action == "place"
					and type(lastZoo().x) == "number"
					and type(lastZoo().z) == "number"
					and lastZoo().item ~= nil
			)
			local penButton
			for _, c in ipairs(map:GetChildren()) do
				if c.ClassName == "TextButton" and c.Text ~= "" then
					penButton = c
					break
				end
			end
			check("zoo ui : un enclos de la carte est selectionnable", penButton ~= nil)
			if penButton then
				penButton.Activated:Fire()
				advance(0.1)
				check(
					"zoo ui : objet selectionne = DEPLACER, TOURNER, RETIRER",
					find("DÉPLACER ICI") ~= nil
						and click("TOURNER")
						and lastZoo().action == "rotate"
						and type(lastZoo().uid) == "number"
				)
				check("zoo ui : RETIRER envoie l'identifiant", click("RETIRER") and lastZoo().action == "remove")
			end
			-- boutique
			zroot:FindFirstChild("Tabs"):FindFirstChild("Tab_shop").Activated:Fire()
			advance(0.1)
			check(
				"zoo ui : boutique, ACHETER envoie objet et quantite 1",
				click("ACHETER")
					and lastZoo().action == "buy"
					and lastZoo().qty == 1
					and type(lastZoo().item) == "string"
					and lastZoo().price == nil
			)
			check(
				"zoo ui : objets Robux signales et non cliquables",
				find("R$ BIENTÔT") ~= nil and find("R$ BIENTÔT").AutoButtonColor == false
			)
			-- calendrier
			zroot:FindFirstChild("Tabs"):FindFirstChild("Tab_calendar").Activated:Fire()
			advance(0.1)
			check(
				"zoo ui : calendrier, GRATUIT reclame le jour 1",
				click("GRATUIT") and lastZoo().action == "calendarClaim" and lastZoo().day == 1
			)
			-- calendrier de retour : l'offre Robux du jour 6 est masquee (« BIENTÔT » au lieu de « PAYANT R$ »)
			check(
				"zoo ui : 30 jours listes",
				find("JOUR 10") ~= nil and find("BIENTÔT") ~= nil and find("PAYANT R$") == nil
			)
			-- retour serveur
			UpdateRemote.OnClientEvent:Fire(
				"ZooResult",
				{ Action = "upgrade", Ok = false, Reason = "not_enough_coins" }
			)
			advance(0.05)
			check(
				"zoo ui : message d'erreur en francais",
				zroot:FindFirstChild("Message").Text == "Pièces insuffisantes."
			)
			UpdateRemote.OnClientEvent:Fire("ZooView", { Failed = true })
			advance(0.05)
			check(
				"zoo ui : sauvegarde indisponible = actions desactivees",
				find("ENCAISSER") == nil and find("ACHETER") == nil
			)
			UpdateRemote.OnClientEvent:Fire("ZooView", zview)
			-- rafraichissement periodique
			local before = #zlog
			advance(9)
			check("zoo ui : rafraichissement periodique de la vue", #zlog > before and lastZoo().action == "view")
			LaunchM.Flags.ZOO_TABS_ADVANCED = false
			zroot:FindFirstChild("Close").Activated:Fire()
			advance(0.1)
			local afterClose = #zlog
			advance(10)
			check("zoo ui : fermee, plus aucune requete", zroot.Visible == false and #zlog == afterClose)
			-- CALENDRIER DE RETOUR (Jeu-2-Rodeo-IMPL-CALENDRIER.md) : tuile du bateau, panneau, 30 cases, reclamation =
			-- seulement { action = "returnClaim", day } ; pastille rouge quand un jour est a reclamer ; ZOO_TABS_ADVANCED reste faux
			do
				local calBtn = gui:FindFirstChild("CalendarButton")
				check("calendrier ui : tuile « Calendrier » au bateau", calBtn ~= nil and calBtn.Text == "Calendrier")
				UpdateRemote.OnClientEvent:Fire("Progress", { Coins = 100000, Calendar = { Ready = 2, Streak = 1 } })
				advance(0.05)
				local badge = calBtn and calBtn:FindFirstChild("Badge")
				check(
					"calendrier ui : pastille rouge quand un jour est a reclamer",
					badge ~= nil and badge.Visible == true
				)
				calBtn.Activated:Fire()
				advance(0.1)
				local cpanel = gui:FindFirstChild("CalendarPanel")
				check(
					"calendrier ui : panneau ouvert, vue demandee au serveur, zoo avance toujours masque",
					cpanel ~= nil
						and cpanel.Visible == true
						and lastZoo().action == "view"
						and LaunchM.Flags.ZOO_TABS_ADVANCED == false
				)
				UpdateRemote.OnClientEvent:Fire("ZooView", ZAct.view(zs, { now = t0 + 8 * 86400, rewardMult = 1 }))
				advance(0.1)
				local grid = cpanel and cpanel:FindFirstChild("Grid")
				local cells = 0
				for d = 1, 30 do
					if grid and grid:FindFirstChild("Day" .. d) then
						cells += 1
					end
				end
				check("calendrier ui : 30 cases dessinees", cells == 30)
				local claimBtn = cpanel and cpanel:FindFirstChild("ClaimButton")
				check(
					"calendrier ui : bouton principal = jour a reclamer, pieces affichees",
					claimBtn ~= nil and claimBtn.Text:find("RÉCLAMER LE JOUR", 1, true) ~= nil
				)
				local n0 = #zlog
				claimBtn.Activated:Fire()
				advance(0.05)
				local req = lastZoo()
				check(
					"calendrier ui : reclamation = { action, day } seulement (aucun montant)",
					#zlog == n0 + 1
						and req.action == "returnClaim"
						and type(req.day) == "number"
						and req.gained == nil
						and req.coins == nil
				)
				claimBtn.Activated:Fire()
				advance(0.05)
				check("calendrier ui : double clic = une seule demande", #zlog == n0 + 1)
				UpdateRemote.OnClientEvent:Fire("ZooResult", { Action = "returnClaim", Ok = true, Gained = 40 })
				advance(0.05)
				local robux = false
				for _, d in ipairs(cpanel:GetDescendants()) do
					if (d.ClassName == "TextButton" or d.ClassName == "TextLabel") and d.Text:find("R$", 1, true) then
						robux = true
					end
				end
				check("calendrier ui : aucune mention Robux dans le panneau", not robux)
				cpanel:FindFirstChild("Close").Activated:Fire()
				advance(0.1)
				check("calendrier ui : la croix ferme le panneau", cpanel.Visible == false)
			end
		end
		check("client : aucune erreur d'interface", #warnings == before)
	end
end

-- SCENARIO 6c : depart au canon, DEJA EN SELLE sur la monture choisie --------------------------------------------------

do
	local gus = join(7007, "Gus")
	advance(1.5)
	check("canon : modele present sur la piste", trackFolder(gus):FindFirstChild("Cannon") ~= nil)
	fire(RunRemote, gus)
	advance(0.2)
	local cannon = events(gus, "Cannon")
	check(
		"canon : tir annonce au client, cavalier en selle",
		#cannon == 1 and cannon[1][3].Pos ~= nil and cannon[1][3].Mounted == true
	)
	check("canon : monture de depart = buffle par defaut", cannon[1] ~= nil and cannon[1][3].Animal == "Buffalo")
	check(
		"canon : plus de saut ni de lasso automatique au depart",
		#events(gus, "Leap") == 0 and #events(gus, "Captured") == 0
	)
	local started = events(gus, "RunStarted")[1]
	check("canon : RunStarted annonce la monture", started ~= nil and started[3].Animal == "Buffalo")
	local rootG = gus.Character.HumanoidRootPart
	advance(1)
	check("canon : le cavalier avance sur sa monture", rootG.CFrame.Position.Z < -3)
	local shoulderG = gus.Character.RightUpperArm.RightShoulder
	check("pose : bras normal (pas de vol au depart)", shoulderG.C0 == roblox.CFrame.new(1, 0.5, 0))
	advance(2)
	local endG = events(gus, "RunEnded")[1]
	print("  canon : fin de course = " .. tostring(endG and endG[3].Reason))
	check(
		"canon : pas de chute ni de fin parasite (fin par obstacle seulement ; la colere ne termine jamais la course)",
		endG == nil or endG[3].Reason == "Obstacle"
	)
end

-- SCENARIO 6d (regle du jeu) : rater un animal = PERDRE (objectif principal). Le saut reste LIBRE (aucune cible requise) mais
-- une retombee sans animal est une defaite « Missed » : offre de seconde chance habituelle, course gelee tant que l'offre
-- n'est pas resolue, revive 25 m en arriere. Une vraie defaite (obstacle) garde l'attente de l'ecran de fin. ---------------

do
	local DS = "WildRush_PlayerData_V2"
	dsData[DS] = dsData[DS] or {}
	dsData[DS]["Player_8008"] = { Version = 2, Coins = 2500, BestDistance = 0, ZoneUnlocked = { "Savanna" } }
	local hal = join(8008, "Hal")
	advance(1.5)
	-- phase 1 : piste VIDE pour ce joueur (ni obstacle ni animal) : chaque saut se termine forcement par une retombee
	local TrackM = fakeRequire(ServerScriptService:FindFirstChild("Services"):FindFirstChild("Track"))
	local origLiveHal = TrackM.LiveSegments
	TrackM.LiveSegments = function(self)
		if self.Player ~= hal then
			return origLiveHal(self)
		end
		local out = {}
		for _ in ipairs(origLiveHal(self)) do
			table.insert(out, { Animals = {}, Obstacles = {}, Crates = {} })
		end
		return out
	end
	local function jumpUntilOffer(p, n)
		local tries = 0
		while tries < 40 and #events(p, "ReviveOffer") < n and #events(p, "RunEnded") == 0 do
			tries += 1
			fire(Jump, p) -- Espace : saut sans cible et sans maintien
			for _ = 1, 150 do
				advance(1 / 60)
				if #events(p, "ReviveOffer") >= n then
					break
				end
			end
		end
		return #events(p, "ReviveOffer") >= n
	end
	fire(RunRemote, hal)
	advance(2.5) -- tir de canon
	local leaps0 = #events(hal, "Leap")
	local remounts0 = #events(hal, "Remount")
	-- (a) saut libre hors tutoriel : le saut part sans cible ; retombee sans animal = defaite + offre de revive
	check("saut libre : retombee sans animal -> offre de revive (defaite)", jumpUntilOffer(hal, 1))
	check("saut libre : la touche de saut fait toujours sauter (Leap), sans cible", #events(hal, "Leap") > leaps0)
	check("retombee sans animal : jamais remis en selle hors tutoriel", #events(hal, "Remount") == remounts0)
	check("retombee sans animal : pas encore de fin de course (offre ouverte)", #events(hal, "RunEnded") == 0)
	local offer1 = events(hal, "ReviveOffer")[1]
	check(
		"revive : offre d'achat envoyee apres un animal rate (produit Revive)",
		offer1 ~= nil and offer1[3].ProductId == 3740428299 and offer1[3].CoinAvailable == true
	)
	-- la course ne continue pas tant que l'offre n'est pas resolue
	local function rootZ(p)
		return p.Character.HumanoidRootPart.CFrame.Position.Z
	end
	local zOffer = rootZ(hal)
	advance(3)
	check(
		"offre Missed : la course reste gelee (position inchangee, aucune fin)",
		math.abs(rootZ(hal) - zOffer) < 1 and #events(hal, "RunEnded") == 0 and #events(hal, "Remount") == remounts0
	)
	-- (e) revive en pieces apres Missed : meme recul (40 m, R30) que pour les autres defaites
	fire(RunRemote, hal, "ReviveCoins")
	advance(1 / 60)
	local rv = events(hal, "Revived")
	check(
		"revive apres Missed : reapparition (raison Missed, par les pieces)",
		#rv == 1 and rv[1][3].Reason == "Missed" and rv[1][3].ByCoins == true
	)
	local back = rootZ(hal) - zOffer -- le joueur court vers -Z : reculer = Z plus grand
	check(
		-- refonte A (R30) : reapparition 40 m derriere le point de chute (Revive.BACK), plus 25 m
		"revive apres Missed : cavalier remis en selle 40 m en arriere (" .. tostring(back) .. " m)",
		back >= 39 and back < 45
	)
	check("revive apres Missed : la course reprend", #events(hal, "RunEnded") == 0)
	-- (d) deuxieme animal rate : la raison de fin est bien Missed (seconde chance en pieces deja utilisee)
	check("saut libre : second animal rate -> nouvelle offre", jumpUntilOffer(hal, 2))
	fire(RunRemote, hal, "DeclineRevive")
	advance(0.5)
	local endM = events(hal, "RunEnded")
	check("defaite : la raison peut etre Missed (animal rate)", #endM == 1 and endM[1][3].Reason == "Missed")
	TrackM.LiveSegments = origLiveHal

	-- (c) plongeon vers un animal a portee = capture, jamais de defaite
	local ida = join(8010, "Ida")
	advance(1.5)
	fire(RunRemote, ida)
	advance(2.5)
	local t = 0
	while
		t < 90
		and #events(ida, "Captured") == 0
		and #events(ida, "ReviveOffer") == 0
		and #events(ida, "RunEnded") == 0
	do
		bot(ida, 1)
		t += 1
	end
	check(
		"plongeon vers un animal a portee : capture, pas de defaite",
		#events(ida, "Captured") >= 1 and #events(ida, "ReviveOffer") == 0 and #events(ida, "RunEnded") == 0
	)

	-- vraie defaite : un joueur qui ne pilote plus finit par heurter un obstacle (offre, puis attente de l'ecran de fin)
	local ned = join(8009, "Ned")
	advance(1.5)
	fire(RunRemote, ned)
	advance(2.5)
	local offerAt, endedAt = nil, nil
	for _ = 1, 240 * 4 do
		advance(0.25)
		if not offerAt and #events(ned, "ReviveOffer") > 0 then
			offerAt = now
		end
		if #events(ned, "RunEnded") > 0 then
			endedAt = now
			break
		end
	end
	-- STRICT : un joueur passif doit perdre dans les 240 s ; sinon la piste est trop clemente (vrai signal) et on echoue
	check(
		"defaite observee en 240 s (joueur passif : offre Continuer puis fin de course)",
		offerAt ~= nil and endedAt ~= nil
	)
	if offerAt and endedAt then
		check("defaite : raison = Obstacle (joueur passif)", events(ned, "RunEnded")[1][3].Reason == "Obstacle")
		local offers = events(ned, "ReviveOffer")
		check(
			"revive : offre d'achat envoyee a la defaite (produit Revive)",
			#offers == 1 and offers[1][3].ProductId == 3740428299
		)
		check(
			"revive : la fin de course attend la fin de l'offre (10 s, ni plus ni beaucoup moins)",
			endedAt - offerAt >= 9.5 and endedAt - offerAt <= 12
		)
		check("revive : l'offre annonce 10 s au client", offers[1][3].Seconds == 10)
	end
end

-- SCENARIO 6e : zoo-bateau (hub) -------------------------------------------------------------------------------------

do
	local function seedHub(userId, coins, level, jungleDone)
		dsData["WildRush_PlayerData_V2"] = dsData["WildRush_PlayerData_V2"] or {}
		dsData["WildRush_PlayerData_V2"]["Player_" .. userId] = {
			Version = 2,
			Coins = coins,
			-- regle des zones : l'ile de la Jungle doit avoir ses 5 niveaux valides pour ouvrir la zone Jungle
			LevelClaimed = jungleDone and {
				Jungle = { ["1"] = true, ["2"] = true, ["3"] = true, ["4"] = true, ["5"] = true },
			} or {},
			Discovered = { "Buffalo" },
			BestDistance = 0,
			ZoneUnlocked = { "Savanna" },
			Variants = { "Buffalo_Base" },
			HubZones = { "Savanna" },
			Zoo = { version = 1, habitats = { Buffalo = { level = level, stored = 0, lastTick = 0 } } },
		}
	end
	local function lastHub(player)
		local all = events(player, "Hub")
		return all[#all] and all[#all][3]
	end
	GameConfigModule.Pause.Zoo = false -- les scenarios herites tournent sans bateau ; celui-ci teste le zoo-bateau actif
	-- joueur sans objectifs termines : meme riche et ameliore, la Jungle est refusee « objectifs de l'ile non termines »
	seedHub(9008, 5000, 3, false)
	local noObj = join(9008, "Nora")
	advance(1.5)
	fire(Remotes.ZoneUnlock, noObj, "Jungle")
	advance(0.3)
	local refusal = events(noObj, "Message")
	check(
		"zone : Jungle refusee sans les 5 niveaux de la Jungle (message objectifs, solde intact)",
		refusal[#refusal][3]:find("objectifs de l’île non terminés", 1, true) ~= nil
			and refusal[#refusal][3]:find("Jungle", 1, true) ~= nil
			and (function()
				local pv = events(noObj, "Progress")
				return pv[#pv][3].Coins == 5000 and pv[#pv][3].Zones[2].Reason == "objectives_missing"
			end)()
	)
	fire(Remotes.ZoneUnlock, noObj, "Arctic")
	advance(0.3)
	check(
		"zone : Arctic refusee (bientot) meme riche",
		(function()
			local pv = events(noObj, "Progress")
			local last = pv[#pv][3]
			return last.Coins == 5000 and last.Zones[6].Reason == "coming_soon" and last.Tier == 1
		end)()
	)
	-- recompense de boss gelee a la session precedente (BossPending du profil) : versee une fois a la connexion
	seedHub(9007, 10, 1, false)
	dsData["WildRush_PlayerData_V2"]["Player_9007"].BossPending = 300
	local pend = join(9007, "Pia")
	advance(1.5)
	local pendView = events(pend, "Progress")
	check("boss en attente persistee : versee a la connexion (10 + 300)", pendView[#pendView][3].Coins == 310)
	local pendMsgs = events(pend, "Message")
	local paidMsg = 0
	for _, e in ipairs(pendMsgs) do
		if tostring(e[3]):find("Récompense du boss versée : +300", 1, true) then
			paidMsg += 1
		end
	end
	check("boss en attente : message unique", paidMsg == 1)
	leave(pend)
	-- reconnexion : l'attente est soldee, pas de second versement
	local pend2 = join(9007, "Pia")
	advance(1.5)
	local pendView2 = events(pend2, "Progress")
	check("boss en attente : aucun second versement a la reconnexion", pendView2[#pendView2][3].Coins == 310)
	leave(pend2)
	seedHub(9009, 4100, 3, true) -- couts v95 (R11) : Jungle 4 000 pieces
	local hal2 = join(9009, "Ivo")
	advance(1.5)
	local h = lastHub(hal2)
	check("bateau : arrivee sur le bateau (Hub Enabled)", h ~= nil and h.Enabled == true and h.Center ~= nil)
	local rootI = hal2.Character.HumanoidRootPart
	-- v87 : au zoo le joueur est FIGE (ancre) sur le pont : plus jamais de chute sur la piste sous le hub
	check("bateau : joueur fige sur le pont, en hauteur", rootI.CFrame.Position.Y > 100 and rootI.Anchored == true)
	local trackI = workspace.WildRushWorld.Tracks:FindFirstChild("9009")
	check("zoo : piste et canon retires de la scene au hub", trackI == nil)
	local hubs = workspace.WildRushWorld:FindFirstChild("Hubs")
	local boat = hubs and hubs:FindFirstChild("Boat9009")
	check(
		"bateau : modele construit (coque, pont, canon de depart, ciel, enclos) : refonte C1",
		boat ~= nil
			and boat:FindFirstChild("BoatHull") ~= nil
			and boat.BoatHull:FindFirstChild("Deck") ~= nil
			and boat:FindFirstChild("LaunchCannon") ~= nil
			and boat.LaunchCannon:FindFirstChild("Barrel") ~= nil
			and boat:FindFirstChild("Sky") ~= nil
			and boat:FindFirstChild("Pen") ~= nil
	)
	local function flagCount(b)
		local n = 0
		for _, c in ipairs(b and b:FindFirstChild("BoatHull") and b.BoatHull:GetChildren() or {}) do
			if c.Name == "Flag" then
				n += 1
			end
		end
		return n
	end
	local size1 = flagCount(boat)
	check(
		"bateau (BoatFactory reel, faux moteur) : parcelles completes et budget de pieces tenu",
		boat ~= nil
			and (function()
				local pens, animals, bounded = 0, 0, true
				for _, c in ipairs(boat:GetChildren()) do
					if c.Name == "Pen" then
						pens += 1
					elseif c:GetAttribute("HubPen") ~= nil then
						animals += 1
						bounded = bounded
							and type(c:GetAttribute("HubWanderHX")) == "number"
							and c:GetAttribute("HubWanderHX") >= 0
							and c:GetAttribute("HubWanderHZ") >= 0
					end
				end
				return pens == boat:GetAttribute("PenSlots")
					and boat:GetAttribute("PartCount") <= boat:GetAttribute("PartBudget")
					and bounded
			end)()
	)
	-- zone sautee : refusee
	local ZoneUnlockRemote, HubEnterRemote = Remotes.ZoneUnlock, Remotes.HubEnter
	fire(ZoneUnlockRemote, hal2, "Glacier") -- lot 3 : zone 3 du bateau (ancien Desert, renommee par rang)
	advance(0.3)
	check(
		"zone : saut de zone refuse (message)",
		events(hal2, "Message")[#events(hal2, "Message")][3]:find("impossible") ~= nil
	)
	-- zone suivante : 4 000 pieces (v95), 2 ameliorations (ok avec le profil seede)
	fire(ZoneUnlockRemote, hal2, "Jungle")
	advance(0.5)
	local view = lastHub(hal2)
	local progress = events(hal2, "Progress")
	local pv = progress[#progress] and progress[#progress][3]
	check("zone : Jungle ouverte, 100 pieces restantes", pv ~= nil and pv.Coins == 100)
	local hubsAfter = workspace.WildRushWorld:FindFirstChild("Hubs")
	local boat2 = hubsAfter and hubsAfter:FindFirstChild("Boat9009")
	local size2 = flagCount(boat2)
	check("bateau : un fanion de plus apres ouverture d'une zone", size1 > 0 and size2 == size1 + 1)
	check(
		-- enclos manquants (v116, IMPL-ENCLOS-MANQUANTS) : avant « niveau 1 = 3 enclos seulement » (liste coupee a
		-- Levels.penSlots(1) = 3). Ce profil a deja joue : ses 4 habitats d'office (Hub.LegacyStarterSpecies : Buffle,
		-- Zebre, Elephant, Girafe) sont 4 especes capturees -> 4 enclos (jamais coupes), 0 « ??? » (3 places < 4),
		-- 2 rangees = 6 parcelles dont 2 libres.
		"bateau : niveau 1 = chaque espece capturee a son enclos (4, pas 3), parcelles libres pour completer la rangee",
		(function()
			local n, free = 0, 0
			for _, c in ipairs(boat2:GetChildren()) do
				if c.Name == "Pen" then
					if c:GetAttribute("Kind") == "free" then
						free += 1
					else
						n += 1
					end
				end
			end
			return n == 4 and free == 2 and boat2:GetAttribute("PenCount") == 4
		end)()
	)
	-- retour en course depuis le bateau : canon
	fire(RunRemote, hal2)
	advance(0.2)
	local hubNow = lastHub(hal2)
	check("depart : sortie du bateau (Hub Enabled = false)", hubNow ~= nil and hubNow.Enabled == false)
	check(
		"depart : la course commence depuis le bateau",
		#events(hal2, "RunStarted") >= 1 and #events(hal2, "Cannon") >= 1
	)
	check(
		"depart : la piste et le canon reviennent dans la scene",
		workspace.WildRushWorld.Tracks:FindFirstChild("9009") ~= nil
			and workspace.WildRushWorld.Tracks:FindFirstChild("9009"):FindFirstChild("Cannon") ~= nil
	)
	-- fin de course puis retour au bateau sans repasser par la partie precedente
	advance(0.3)
	local tries = 0
	while #events(hal2, "RunEnded") == 0 and tries < 60 do
		tries += 1
		advance(1)
	end
	check("fin de course : ecran de fin", #events(hal2, "RunEnded") >= 1)
	fire(HubEnterRemote, hal2)
	advance(0.3)
	local back = lastHub(hal2)
	check("retour : ZOO renvoie sur le bateau", back ~= nil and back.Enabled == true)
	check(
		"retour : la piste est de nouveau retiree au zoo",
		workspace.WildRushWorld.Tracks:FindFirstChild("9009") == nil
	)
	-- zone inexistante et arguments hostiles
	for _, bad in ipairs({ 42, "Mars", {} }) do
		fire(ZoneUnlockRemote, hal2, bad)
	end
	advance(0.3)
	GameConfigModule.Pause.Zoo = true
	check("zones : arguments hostiles sans erreur", #warnings == 0 or (function()
		for _, w in ipairs(warnings) do
			if w:find("ERREUR THREAD") then
				return false
			end
		end
		return true
	end)())
end

-- SCENARIO 6f : errance des animaux sauvages ----------------------------------------------------------------------

do
	local wan = join(9911, "Wan")
	advance(1.5)
	fire(RunRemote, wan)
	advance(0.5)
	local function positions()
		local out = {}
		for _, m in ipairs(trackFolder(wan):GetDescendants()) do
			if
				m.ClassName == "Model"
				and rawget(m, "_attrs").AnimalName
				and rawget(m, "_parent")
				and rawget(m, "_parent").Name == "Segment"
				and m.Name ~= "Runaway"
			then
				table.insert(out, { m, wildPos(m).X })
			end
		end
		return out
	end
	local before = positions()
	advance(2)
	local moved, total = 0, 0
	for _, pair in ipairs(before) do
		if pair[1].Parent ~= nil then
			total += 1
			if math.abs(wildPos(pair[1]).X - pair[2]) > 0.05 then
				moved += 1
			end
		end
	end
	check("errance : les animaux sauvages bougent (" .. moved .. "/" .. total .. ")", total > 0 and moved >= total // 2)
end

-- SCENARIO 6g : zoo en pause (par defaut) : pas de bateau, pas de zone, retour sur le depart ----------------------

do
	check("zoo reactive par defaut (Pause.Zoo = false dans GameConfig)", SHIPPED_ZOO_PAUSE == false)
	check("pause : le drapeau reste un interrupteur (force a true ici)", GameConfigModule.Pause.Zoo == true)
	local pz = join(9950, "Pausa")
	advance(1.5)
	check("pause : pas de bateau au lancement", #events(pz, "Hub") == 0)
	fire(Remotes.ZoneUnlock, pz, "Jungle")
	advance(0.2)
	local opened = false
	for _, e in ipairs(events(pz, "Message")) do
		if tostring(e[3]):find("NOUVELLE ZONE") then
			opened = true
		end
	end
	check("pause : zone payante non ouverte", not opened)
	fire(RunRemote, pz)
	advance(0.2)
	check("pause : la course demarre directement", #events(pz, "RunStarted") == 1)
	fire(Remotes.ProgressRequest, pz)
	advance(0.3)
	local lp = lastProgress(pz)
	check(
		"progression V2 : niveau 1 et objectifs envoyes au client",
		lp ~= nil
			and lp.Level ~= nil
			and lp.Level.Id == 1
			and lp.Level.Objectives[1].Kind == "Explorations"
			and lp.Level.Objectives[1].Target == 2 -- tables v95 : 2 explorations au niveau 1 (etait 4)
	)
end

-- SCENARIO 6h : zoo evolutif (chargement, actions, requetes hostiles, sauvegarde, panne DataStore) -----------------------

do
	local ZOO_STORE = "WildRush_Zoo_V1"
	local PROFILE_STORE = "WildRush_PlayerData_V2"
	dsData[ZOO_STORE] = dsData[ZOO_STORE] or {}
	dsData[PROFILE_STORE] = dsData[PROFILE_STORE] or {}
	local function zview(player)
		local all = events(player, "ZooView")
		return all[#all] and all[#all][3]
	end
	local function zresult(player)
		local all = events(player, "ZooResult")
		return all[#all] and all[#all][3]
	end
	local function coinsOf(player)
		fire(Remotes.ProgressRequest, player)
		advance(0.4)
		return lastProgress(player).Coins
	end

	check("Remote ZooAction cree", Remotes:FindFirstChild("ZooAction") ~= nil)
	-- profil et zoo existants : un habitat Zebra niveau 2, deux lampes, 100 pieces en caisse, derniere avance a l'epoque 0
	dsData[PROFILE_STORE]["Player_9960"] = {
		Version = 2,
		Coins = 5000,
		Discovered = { "Buffalo", "Lion" },
		BestDistance = 0,
		ZoneUnlocked = { "Savanna" },
		Variants = { "Buffalo_Base" },
		HubZones = { "Savanna" },
	}
	dsData[ZOO_STORE]["Zoo_9960"] = {
		version = 1,
		habitats = { Zebra = { level = 2, decor = {}, style = "safari" } },
		inventory = { lamp = 2 },
		cash = 100,
		lastTick = 1700000000 - 3600,
		ticket = 7,
	}
	local zed = join(9960, "Zed")
	advance(2)
	fire(Remotes.ZooAction, zed, { action = "view" })
	advance(0.3)
	local v = zview(zed)
	check(
		"zoo : vue envoyee au client",
		v ~= nil and v.Menu ~= nil and v.Habitats ~= nil and v.Layout ~= nil and v.Calendar ~= nil
	)
	if v then
		check(
			"zoo : habitat sauvegarde retrouve (Zebra niveau 2)",
			v.Habitats.Zebra ~= nil and v.Habitats.Zebra.Niveau == 2
		)
		check(
			"zoo : especes decouvertes = habitats (Buffalo, Lion) + animaux de depart",
			v.Habitats.Buffalo ~= nil and v.Habitats.Lion ~= nil and v.Habitats.Giraffe ~= nil
		)
		check(
			"zoo : un enclos place par habitat, tous accessibles",
			v.Accessibility == 1 and v.Habitats.Lion.Placed == true and v.Habitats.Lion.Reachable == true
		)
		check(
			"zoo : gain hors ligne 50 % verse dans la caisse, message de retour (D12)",
			v.Menu.Cash > 100 and v.Offline ~= nil and v.Offline.earned > 0 and v.Offline.capped == false
		)
		check("zoo : billet et inventaire repris", v.Ticket == 7 and v.Inventory.lamp == 2)
		check("zoo : menu complet", v.Menu.Series7 ~= nil and #v.Menu.Series30 == 30 and v.Menu.Satisfaction ~= nil)
	end

	-- D9 : un nouveau joueur n'a que l'habitat du Buffle ; un joueur existant garde ses 4 habitats d'origine
	do
		local newbie = join(9975, "Nova")
		advance(2)
		fire(Remotes.ZooAction, newbie, { action = "view" })
		advance(0.3)
		local nv = zview(newbie)
		local count = 0
		for _ in pairs(nv and nv.Habitats or {}) do
			count += 1
		end
		check("D9 : nouveau joueur = un seul habitat (Buffle)", nv ~= nil and count == 1 and nv.Habitats.Buffalo ~= nil)
		check(
			"D9 : joueur existant garde Zebre, Elephant, Girafe",
			v ~= nil and v.Habitats.Zebra ~= nil and v.Habitats.Elephant ~= nil and v.Habitats.Giraffe ~= nil
		)
		leave(newbie)
	end

	-- amelioration : prix serveur ; champs client ignores
	local coins0 = coinsOf(zed)
	advance(0.3)
	local progressBefore = #events(zed, "Progress")
	fire(Remotes.ZooAction, zed, { action = "upgrade", species = "Lion", cost = 1, coins = 1e9, level = 5 })
	advance(0.3)
	check(
		"zoo : ZooAction envoie un Progress au client apres une amelioration (solde a jour, B2)",
		#events(zed, "Progress") > progressBefore
	)
	local r = zresult(zed)
	check(
		"zoo : amelioration acceptee (prix serveur 320)",
		r ~= nil and r.Ok == true and r.Cost == 320 and coinsOf(zed) == coins0 - 320
	)
	check("zoo : habitat Lion niveau 2 dans la vue", zview(zed).Habitats.Lion.Niveau == 2)
	-- second habitat (ancien remote ZooUpgrade supprime en v107 : le zoo n'a plus qu'une entree, ZooAction)
	advance(0.3)
	local coins1 = coinsOf(zed)
	fire(Remotes.ZooAction, zed, { action = "upgrade", species = "Buffalo" })
	advance(0.4)
	check(
		"zoo : ZooAction upgrade Buffalo (prix serveur 80)",
		zview(zed).Habitats.Buffalo.Niveau == 2 and coinsOf(zed) == coins1 - 80
	)

	-- construction : poser, deplacer, tourner, supprimer
	advance(0.3)
	fire(Remotes.ZooAction, zed, { action = "place", item = "lamp", x = 10, z = 12, r = 0 })
	advance(0.3)
	local placed = zresult(zed)
	check("zoo : pose d'une lampe", placed ~= nil and placed.Ok == true and placed.Uid ~= nil)
	local function hasLamp()
		for _, it in ipairs(zview(zed).Layout.Items) do
			if it.id == "lamp" then
				return it
			end
		end
	end
	check("zoo : la lampe est dans le plan", hasLamp() ~= nil and zview(zed).Inventory.lamp == 1)
	advance(0.3)
	fire(Remotes.ZooAction, zed, { action = "move", uid = placed.Uid, x = 11, z = 12 })
	advance(0.3)
	check("zoo : deplacement", hasLamp() ~= nil and hasLamp().x == 11)
	advance(0.3)
	fire(Remotes.ZooAction, zed, { action = "remove", uid = placed.Uid })
	advance(0.3)
	check("zoo : suppression rend l'objet a l'inventaire", hasLamp() == nil and zview(zed).Inventory.lamp == 2)
	advance(0.3)
	fire(Remotes.ZooAction, zed, { action = "place", item = "lamp", x = 12, z = 12, r = 0 })
	advance(0.3)

	-- requetes hostiles : aucune erreur, aucune piece perdue ni gagnee
	local coins2 = coinsOf(zed)
	for _, bad in ipairs({
		"x",
		0 / 0,
		math.huge,
		true,
		{},
		{ action = 5 },
		{ action = "giveCoins", amount = 1e9 },
		{ action = "place", item = "lamp", x = 0 / 0, z = 1e308 },
		{ action = "setTicket", price = -5 },
		{ action = "buy", item = "fountain", qty = 1e9 },
		{ action = "calendarBuy", day = 6 },
		{ action = "upgrade", species = "../Coins" },
	}) do
		advance(0.2)
		fire(Remotes.ZooAction, zed, bad)
	end
	advance(0.5)
	check(
		"zoo : requetes hostiles sans erreur",
		(function()
			for _, w in ipairs(warnings) do
				if w:find("ERREUR THREAD") or w:find("erreur de course") then
					return false
				end
			end
			return true
		end)()
	)
	check("zoo : requetes hostiles, pieces inchangees", coinsOf(zed) == coins2)
	-- LOT 7 : recompense gratuite du calendrier versee UNE fois (montant serveur, jamais celui du client)
	do
		local c0 = coinsOf(zed)
		advance(0.3)
		fire(Remotes.ZooAction, zed, { action = "calendarReward", day = 1, gained = 1e9, amount = 1e9 })
		advance(0.5)
		local c1 = coinsOf(zed)
		advance(0.3)
		fire(Remotes.ZooAction, zed, { action = "calendarReward", day = 1 })
		advance(0.5)
		check(
			-- (montant du jour 1 reduit de 100 a 40 par le calendrier de retour ; borne haute = 40 x 3,2)
			"calendrier : recompense du jour 1 = montant serveur (40 x mult. d’ile), une seule fois",
			c1 - c0 >= 40 and c1 - c0 <= 128 and coinsOf(zed) == c1
		)
	end
	-- spam : cadence limitee
	local before = #events(zed, "ZooResult")
	for _ = 1, 30 do
		fire(Remotes.ZooAction, zed, { action = "setTicket", price = 9 })
	end
	advance(0.3)
	check("zoo : spam limite (cadence)", #events(zed, "ZooResult") - before <= 3)

	-- visiteurs : le temps passe, la caisse monte, la collecte verse au profil
	advance(0.3)
	fire(Remotes.ZooAction, zed, { action = "collect" })
	advance(0.3)
	local coins3 = coinsOf(zed)
	advance(130)
	fire(Remotes.ZooAction, zed, { action = "collect", gained = 1e9 })
	advance(0.4)
	local rc = zresult(zed)
	check(
		"zoo : collecte, gain calcule par le serveur",
		rc ~= nil
			and rc.Ok == true
			and rc.Gained ~= nil
			and rc.Gained > 0
			and rc.Gained < 1e6
			and coinsOf(zed) == coins3 + rc.Gained
	)

	-- D12 : plus de rattrapage hors ligne en visiteurs ; seules les minutes EN LIGNE en font venir (ici ~0,18 arrivee/min,
	-- billet 7) : on laisse tourner 15 min simulees pour que l'historique ait des visiteurs (sinon tirage a 0, pas un bug).
	advance(900)

	-- sauvegarde a la deconnexion
	leave(zed)
	advance(3)
	local savedZoo = dsData[ZOO_STORE]["Zoo_9960"]
	check("zoo : sauvegarde ecrite a la deconnexion", savedZoo ~= nil and savedZoo.version == 1)
	if savedZoo then
		check(
			"zoo : niveaux et inventaire sauvegardes",
			savedZoo.habitats.Lion ~= nil
				and savedZoo.habitats.Lion.level == 2
				and savedZoo.habitats.Zebra.level == 2
				and savedZoo.habitats.Buffalo.level == 2
		)
		check(
			"zoo : plan sauvegarde (lampe posee, enclos)",
			(function()
				local lamp, pens = false, 0
				for _, it in ipairs(savedZoo.layout.items) do
					if it.id == "lamp" then
						lamp = true
					elseif it.id == "pen" then
						pens += 1
					end
				end
				return lamp and pens >= 4
			end)()
		)
		check(
			"zoo : historique des visiteurs sauvegarde",
			savedZoo.stats.totals.visitors > 0 and next(savedZoo.stats.days) ~= nil
		)
		check(
			"zoo : aucun identifiant de produit ni de pass dans la sauvegarde",
			(function()
				local s = tostring(next(savedZoo.robuxGrants))
				return next(savedZoo.robuxGrants) == nil and s == "nil"
			end)()
		)
	end
	-- reconnexion : tout est retrouve
	local zed2 = join(9960, "Zed")
	advance(2)
	fire(Remotes.ZooAction, zed2, { action = "view" })
	advance(0.3)
	local v2 = zview(zed2)
	check(
		"zoo : reconnexion, habitats et plan retrouves",
		v2 ~= nil
			and v2.Habitats.Lion.Niveau == 2
			and v2.Accessibility == 1
			and (function()
				for _, it in ipairs(v2.Layout.Items) do
					if it.id == "lamp" then
						return true
					end
				end
				return false
			end)()
	)
	-- changement de nom du zoo : sans credit rien n'est vendu (boutique fermee), avec credit applique et consomme
	advance(0.3)
	fire(Remotes.ZooAction, zed2, { action = "rename", name = "Savane Royale" })
	advance(0.4)
	local rn = zresult(zed2)
	check(
		"zoo : renommage sans credit refuse (boutique fermee, rien a acheter)",
		rn ~= nil
			and rn.Action == "rename"
			and rn.Ok == false
			and rn.Reason == "not_for_sale"
			and zview(zed2).Name == "Mon zoo"
	)
	advance(0.3)
	fire(Remotes.ZooAction, zed2, { action = "rename", name = "Savane Royale", nameCredits = 50, credits = 50 })
	advance(0.4)
	check("zoo : credit envoye par le client ignore", zview(zed2).Name == "Mon zoo" and zview(zed2).NameCredits == 0)
	leave(zed2)
	advance(2)
	dsData[PROFILE_STORE]["Player_9962"] = {
		Version = 2,
		Coins = 10,
		Discovered = { "Buffalo" },
		BestDistance = 0,
		ZoneUnlocked = { "Savanna" },
		Variants = { "Buffalo_Base" },
		HubZones = { "Savanna" },
		ZooNameCredits = 1,
	}
	local nia = join(9962, "Nia")
	advance(2)
	fire(Remotes.ZooAction, nia, { action = "view" })
	advance(0.3)
	check(
		"zoo : credit de renommage visible dans la vue",
		zview(nia) ~= nil and zview(nia).NameCredits == 1 and zview(nia).Name == "Mon zoo"
	)
	advance(0.3)
	fire(Remotes.ZooAction, nia, { action = "rename", name = "merde" })
	advance(0.4)
	local rbad = zresult(nia)
	check(
		"zoo : nom interdit refuse, credit conserve",
		rbad ~= nil and rbad.Ok == false and rbad.Reason == "name_banned" and zview(nia).NameCredits == 1
	)
	advance(0.3)
	fire(Remotes.ZooAction, nia, { action = "rename", name = "  Zoo de Nia " })
	advance(0.6)
	local rok = zresult(nia)
	check(
		"zoo : renommage applique tout de suite (nom canonique, credit consomme)",
		rok ~= nil
			and rok.Ok == true
			and rok.Name == "Zoo de Nia"
			and zview(nia).Name == "Zoo de Nia"
			and zview(nia).NameCredits == 0
	)
	advance(0.3)
	fire(Remotes.ZooAction, nia, { action = "rename", name = "Autre nom" })
	advance(0.4)
	check("zoo : deuxieme renommage sans credit refuse", zresult(nia).Ok == false and zview(nia).Name == "Zoo de Nia")
	leave(nia)
	advance(3)
	check(
		"zoo : nom sauvegarde dans le zoo, credit consomme dans le profil",
		dsData[ZOO_STORE]["Zoo_9962"] ~= nil
			and dsData[ZOO_STORE]["Zoo_9962"].name == "Zoo de Nia"
			and dsData[PROFILE_STORE]["Player_9962"].ZooNameCredits == 0
	)
	local nia2 = join(9962, "Nia")
	advance(2)
	fire(Remotes.ZooAction, nia2, { action = "view" })
	advance(0.3)
	check("zoo : nom retrouve a la reconnexion", zview(nia2).Name == "Zoo de Nia")
	leave(nia2)
	advance(2)

	-- DataStore en panne au chargement : zoo en echec, JAMAIS ecrit, joueur informe
	dsData[PROFILE_STORE]["Player_9961"] = {
		Version = 2,
		Coins = 777,
		Discovered = { "Buffalo" },
		BestDistance = 0,
		ZoneUnlocked = { "Savanna" },
		Variants = { "Buffalo_Base" },
		HubZones = { "Savanna" },
	}
	local writes0 = dsWrites
	dsFail = true
	local yan = join(9961, "Yan")
	advance(60)
	dsFail = false
	advance(0.5)
	local yanCoins = coinsOf(yan)
	fire(Remotes.ZooAction, yan, { action = "buy", item = "lamp", qty = 1 })
	advance(0.4)
	local failed = zresult(yan)
	check(
		"zoo en echec de chargement : action refusee (save_unavailable)",
		failed ~= nil and failed.Ok == false and failed.Reason == "save_unavailable"
	)
	check("zoo en echec : pieces intactes", coinsOf(yan) == yanCoins)
	leave(yan)
	advance(3)
	check("zoo en echec : aucune ecriture du zoo", dsData[ZOO_STORE]["Zoo_9961"] == nil)
	local _ = writes0
	-- PROFIL seul en echec (zoo lisible) : le zoo n'est pas attache utilisable, aucun encaissement ni credit, rien d'ecrit
	dsData[PROFILE_STORE]["Player_9963"] = {
		Version = 2,
		Coins = 321,
		Discovered = { "Buffalo" },
		BestDistance = 0,
		ZoneUnlocked = { "Savanna" },
		Variants = { "Buffalo_Base" },
		HubZones = { "Savanna" },
	}
	dsData[ZOO_STORE]["Zoo_9963"] = {
		version = 1,
		habitats = { Zebra = { level = 2, decor = {}, style = "safari" } },
		inventory = {},
		cash = 500,
		lastTick = 1700000000,
		ticket = 1,
	}
	local zooBefore = dsData[ZOO_STORE]["Zoo_9963"]
	dsFailName = PROFILE_STORE
	local pf = join(9963, "Pia")
	advance(60)
	dsFailName = nil
	advance(0.5)
	local pfCoins = coinsOf(pf)
	fire(Remotes.ZooAction, pf, { action = "collect" })
	advance(0.4)
	local pfRes = zresult(pf)
	check(
		"profil en echec (zoo lisible) : encaissement refuse (save_unavailable)",
		pfRes ~= nil and pfRes.Ok == false and pfRes.Reason == "save_unavailable"
	)
	check("profil en echec (zoo lisible) : aucune piece creditee", coinsOf(pf) == pfCoins)
	fire(Remotes.ZooAction, pf, { action = "calendarClaim", day = 1 })
	advance(0.4)
	pfRes = zresult(pf)
	check(
		"profil en echec : calendrier refuse",
		pfRes ~= nil and pfRes.Ok == false and pfRes.Reason == "save_unavailable"
	)
	leave(pf)
	advance(3)
	check("profil en echec : zoo jamais reecrit", dsData[ZOO_STORE]["Zoo_9963"] == zooBefore)
	-- zoo de version future : jamais reecrit
	dsData[PROFILE_STORE]["Player_9962"] = {
		Version = 2,
		Coins = 10,
		Discovered = { "Buffalo" },
		BestDistance = 0,
		ZoneUnlocked = { "Savanna" },
		Variants = { "Buffalo_Base" },
		HubZones = { "Savanna" },
	}
	dsData[ZOO_STORE]["Zoo_9962"] = { version = 99, habitats = { Lion = { level = 5 } }, secret = "futur" }
	local fut = join(9962, "Fut")
	advance(2)
	fire(Remotes.ZooAction, fut, { action = "buy", item = "lamp", qty = 1 })
	advance(0.4)
	leave(fut)
	advance(3)
	check(
		"zoo de version future : refuse et jamais reecrit",
		zresult(fut) ~= nil
			and zresult(fut).Ok == false
			and dsData[ZOO_STORE]["Zoo_9962"].version == 99
			and dsData[ZOO_STORE]["Zoo_9962"].secret == "futur"
	)
end

-- SCENARIO 7 : arguments hostiles -----------------------------------------------------------------------------------

local eve = join(4004, "Eve")
advance(1.2)
fire(RunRemote, eve)
advance(0.1)
for _, bad in ipairs({ "x", 0 / 0, math.huge, {}, true, nil }) do
	fire(Move, eve, bad)
	fire(Jump, eve, bad)
	fire(Tame, eve, bad)
end
advance(2)
check(
	"arguments hostiles : pas d'erreur",
	(function()
		for _, w in ipairs(warnings) do
			if w:find("ERREUR THREAD") or w:find("erreur de course") then
				return false
			end
		end
		return true
	end)()
)

-- SCENARIO 6i : avantages d'habitat en course (PerkRuntime) : etat du zoo serveur -> frequence, colere, charge --------------

do
	local ZOO_STORE = "WildRush_Zoo_V1"
	local PROFILE_STORE = "WildRush_PlayerData_V2"
	dsData[ZOO_STORE] = dsData[ZOO_STORE] or {}
	dsData[PROFILE_STORE] = dsData[PROFILE_STORE] or {}
	local function seed(userId, habitats)
		dsData[PROFILE_STORE]["Player_" .. userId] = {
			Version = 2,
			Coins = 100,
			Discovered = { "Buffalo" },
			BestDistance = 0,
			ZoneUnlocked = { "Savanna" },
			Variants = { "Buffalo_Base" },
			HubZones = { "Savanna" },
		}
		dsData[ZOO_STORE]["Zoo_" .. userId] = {
			version = 1,
			habitats = habitats,
			inventory = {},
			cash = 0,
			lastTick = 1700000000 + math.floor(now),
			ticket = 0,
		}
	end
	-- A : habitat Buffle niveau 9 (colere +3 s, aimant, charge, variante rare) et Elephant niveau 1 (frequence x2).
	-- B : aucun habitat sauvegarde (le zoo ajoute seulement celui du Buffle decouvert, niveau 1).
	seed(9981, {
		Buffalo = { level = 9, decor = {}, style = "safari" },
		Elephant = { level = 1, decor = {}, style = "safari" },
	})
	seed(9982, {})
	local pA = join(9981, "PerkA")
	local pB = join(9982, "PerkB")
	advance(2)
	local ZooServiceModule = fakeRequire(ServerScriptService:FindFirstChild("Services"):FindFirstChild("ZooService"))
	local SegmentsModule = fakeRequire(WildRushFolder:FindFirstChild("Segments"))
	local AnimalsCfg = fakeRequire(WildRushFolder:FindFirstChild("AnimalConfig")).Animals
	local perksA, perksB = ZooServiceModule.runPerks(pA), ZooServiceModule.runPerks(pB)
	check(
		"habitats en course : etat serveur du zoo -> avantages du Buffle niveau 9",
		perksA.Buffalo ~= nil
			and perksA.Buffalo.Level == 9
			and perksA.Buffalo.AngerBonusSeconds == 3
			and perksA.Buffalo.AirMagnet == true
			and perksA.Buffalo.ChargeOnLand == true
	)
	check(
		"habitats en course : joueur sans niveau eleve = aucun bonus de colere ni de charge",
		perksB.Buffalo == nil or (perksB.Buffalo.AngerBonusSeconds == 0 and perksB.Buffalo.ChargeOnLand == false)
	)
	local weightsA, weightsB = ZooServiceModule.spawnWeights(pA), ZooServiceModule.spawnWeights(pB)
	check(
		"habitats en course : Zebre niveau 1 = poids x3 (frequence), Elephant >= x2, tous <= 3",
		weightsA ~= nil and weightsA.Zebra == 3 and weightsA.Elephant >= 2 and weightsA.Elephant <= 3
	)
	local boundedWeights = true
	for _, w in pairs(weightsA or {}) do
		if w < 1 or w > 3 then
			boundedWeights = false
		end
	end
	check("habitats en course : poids d'apparition dans [1, 3]", boundedWeights)
	check(
		"habitats en course : joueur B (habitats par defaut) : poids Zebre x3 aussi, rien d'autre de force",
		weightsB ~= nil and weightsB.Zebra == 3
	)
	local function zebras(weights)
		local n = 0
		for seedValue = 1, 12 do
			local gen = SegmentsModule.newGenerator(4242 + seedValue * 101, AnimalsCfg, GameConfigModule, weights)
			for _ = 1, 300 do
				for _, a in ipairs(gen:Next().Animals) do
					if a.Name == "Zebra" then
						n += 1
					end
				end
			end
		end
		return n
	end
	local zA, zNone = zebras(weightsA), zebras(nil)
	check(
		"habitats en course : le Zebre apparait plus souvent dans la cavalcade (" .. zA .. " > " .. zNone .. ")",
		zA > zNone * 1.15
	)

	-- la colere de la monture met plus longtemps a monter : pente du HUD (ratio / s) A ~ 0,75 / 15, B ~ 0,75 / 12
	local warningsBefore = #warnings
	fire(RunRemote, pA)
	fire(RunRemote, pB)
	advance(2.4)
	local function lastHud(p)
		local all = events(p, "Hud")
		return all[#all] and all[#all][3]
	end
	local function hasMessage(p, text)
		for _, e in ipairs(events(p, "Message")) do
			if tostring(e[3]) == text then
				return true
			end
		end
		return false
	end
	check(
		"charge du Buffle niveau 9 annoncee a l'atterrissage",
		hasMessage(pA, "CHARGE !") and not hasMessage(pB, "CHARGE !")
	)
	advance(2)
	-- pente de la colere (ratio par seconde) mesuree sur les HUD successifs apres la capture (un HUD tous les HudInterval s)
	local function angerSlope(p)
		local first, last, n = nil, nil, 0
		for _, e in ipairs(events(p, "Hud")) do
			local ratio = e[3].Anger
			if ratio > 0 then
				first = first or ratio
				last = ratio
				n += 1
			end
		end
		if n < 3 then
			return nil
		end
		return (last - first) / ((n - 1) * GameConfigModule.HudInterval)
	end
	local slopeA, slopeB = angerSlope(pA), angerSlope(pB)
	if slopeA and slopeB then
		check(
			"colere : pente du joueur A plus faible que celle de B (monte plus lentement)",
			slopeA > 0 and slopeB > 0 and slopeA < slopeB
		)
		check(
			"colere : ~ 0,75 / (12 + 3) pour A et 0,75 / 12 pour B",
			math.abs(slopeA - 0.75 / 15) < 0.012 and math.abs(slopeB - 0.75 / 12) < 0.012
		)
	else
		check("colere : echantillons HUD disponibles apres la capture", false)
	end
	advance(40)
	local endA = events(pA, "RunEnded")[1]
	check(
		"fin de course : pieces bonus d'habitat annoncees et plafonnees",
		endA == nil
			or (
				type(endA[3].PerkCoins) == "number"
				and endA[3].PerkCoins >= 0
				and endA[3].PerkCoins <= 500 -- Economy.MaxCoinsPerRun
			)
	)
	check("habitats en course : aucune erreur serveur", #warnings == warningsBefore)
	leave(pA)
	leave(pB)
	advance(0.5)
end

-- SCENARIO 6j : MANGER (Lion, habitat >= 3) : le joueur monte un Lion, un animal sauvage proche est mange --------------------

do
	local ZOO_STORE = "WildRush_Zoo_V1"
	local PROFILE_STORE = "WildRush_PlayerData_V2"
	dsData[ZOO_STORE] = dsData[ZOO_STORE] or {}
	dsData[PROFILE_STORE] = dsData[PROFILE_STORE] or {}
	local function seed(userId, habitats)
		dsData[PROFILE_STORE]["Player_" .. userId] = {
			Version = 2,
			Coins = 100,
			Discovered = { "Buffalo" },
			BestDistance = 0,
			ZoneUnlocked = { "Savanna" },
			Variants = { "Buffalo_Base" },
			HubZones = { "Savanna" },
		}
		dsData[ZOO_STORE]["Zoo_" .. userId] = {
			version = 1,
			habitats = habitats,
			inventory = {},
			cash = 0,
			lastTick = 1700000000 + math.floor(now),
			ticket = 0,
		}
	end
	seed(9983, { Lion = { level = 7, decor = {}, style = "safari" } })
	seed(9984, {})
	local pA = join(9983, "EatA")
	local pB = join(9984, "EatB")
	advance(2)
	local AnimalConfigModule = fakeRequire(WildRushFolder:FindFirstChild("AnimalConfig"))
	local TrackModule = fakeRequire(ServerScriptService:FindFirstChild("Services"):FindFirstChild("Track"))
	local startBefore = AnimalConfigModule.StartingAnimal
	AnimalConfigModule.StartingAnimal = "Lion" -- la monture de depart par defaut est le Lion
	-- Un animal sauvage (Zebre) est injecte juste devant le cavalier, une fois par course, quand `armed` est vrai.
	local armed = false
	local injected = setmetatable({}, { __mode = "k" })
	local lastPos = setmetatable({}, { __mode = "k" })
	local origAnimate, origLive = TrackModule.Animate, TrackModule.LiveSegments
	TrackModule.Animate = function(self, t, px, pz, dt)
		lastPos[self] = { px, pz }
		return origAnimate(self, t, px, pz, dt)
	end
	TrackModule.LiveSegments = function(self)
		-- seuls les animaux de depart restent visibles : la capture du canon donne forcement le Lion
		local out = {}
		for _, seg in ipairs(origLive(self)) do
			local keep = {}
			for _, spec in ipairs(seg.Animals) do
				if spec.Starter then
					table.insert(keep, spec)
				end
			end
			table.insert(out, { Animals = keep, Obstacles = {}, Crates = seg.Crates }) -- pas d'obstacle : le joueur ne pilote pas
		end
		local pos = lastPos[self]
		if armed and pos then
			local spec = injected[self]
			if not spec then
				spec = { Name = "Zebra", X = 0, Z = 0, Taken = false }
				injected[self] = spec
			end
			if not spec.Taken then
				spec.X, spec.Z = pos[1], pos[2] - 2
			end
			table.insert(out, { Animals = { spec }, Obstacles = {}, Crates = {} })
		end
		return out
	end
	local warningsBefore = #warnings
	fire(RunRemote, pA)
	fire(RunRemote, pB)
	advance(5)
	local function lastHud(p)
		local all = events(p, "Hud")
		return all[#all] and all[#all][3]
	end
	local function miam(p)
		local n = 0
		for _, e in ipairs(events(p, "Message")) do
			if tostring(e[3]) == "MIAM !" then
				n += 1
			end
		end
		return n
	end
	local hA0, hB0 = lastHud(pA), lastHud(pB)
	check("manger : sans animal proche, aucun repas", miam(pA) == 0 and miam(pB) == 0)
	armed = true
	advance(1.5)
	armed = false
	local hA1, hB1 = lastHud(pA), lastHud(pB)
	check("manger : joueur Lion niveau 7 : MIAM ! une seule fois", miam(pA) == 1)
	check("manger : joueur sans perks : rien n'est mange", miam(pB) == 0)
	local ate = false
	for self_, spec in pairs(injected) do
		ate = ate or spec.Taken == true
	end
	check("manger : l'animal injecte est retire (Taken) pour un seul joueur", ate)
	if hA0 and hA1 and hB0 and hB1 then
		check("manger : colere du Lion reculee (ratio A < ratio B)", hA1.Anger < hB1.Anger - 0.01 or hA1.Anger == 0)
	else
		check("manger : HUD disponibles", false)
	end
	-- la colere pleine ne termine plus la course (secousse) : les obstacles reviennent et le cavalier saute sans cible
	TrackModule.LiveSegments = origLive
	for _ = 1, 150 do
		if #events(pA, "RunEnded") > 0 and #events(pB, "RunEnded") > 0 then
			break
		end
		advance(1)
		fire(Remotes.Tame, pA, true)
		fire(Remotes.Tame, pA, false)
		fire(Remotes.Tame, pB, true)
		fire(Remotes.Tame, pB, false)
	end
	local endA, endB = events(pA, "RunEnded")[1], events(pB, "RunEnded")[1]
	check(
		"manger : pieces bonus Eat (3 par repas) comptees pour A, 0 pour B",
		endA ~= nil
			and endB ~= nil
			and endA[3].PerkCoins >= 3
			and endA[3].PerkCoins % 3 == 0
			and endA[3].PerkCoins <= 500
			and endB[3].PerkCoins == 0
	)
	check("manger : aucune erreur serveur", #warnings == warningsBefore)
	TrackModule.Animate, TrackModule.LiveSegments = origAnimate, origLive
	AnimalConfigModule.StartingAnimal = startBefore
	leave(pA)
	leave(pB)
	advance(0.5)
end

-- SCENARIO 6j-bis : COLERE PLEINE = SECOUSSE, la course continue (retour Studio v80) ------------------------------------------
-- Sans obstacle (le joueur ne pilote pas) : la jauge se remplit, la monture se secoue (evenement Tantrum, attribut Tantrum,
-- etat d'animation « buck »), la jauge repart de zero et la course CONTINUE : aucune fin, aucune offre de seconde chance,
-- aucune ejection, aucune perte de pieces ; plusieurs secousses de suite sont possibles.

do
	local PROFILE_STORE = "WildRush_PlayerData_V2"
	dsData[PROFILE_STORE] = dsData[PROFILE_STORE] or {}
	dsData[PROFILE_STORE]["Player_9990"] = {
		Version = 2,
		Coins = 250,
		Discovered = { "Buffalo" },
		BestDistance = 0,
		ZoneUnlocked = { "Savanna" },
		Variants = { "Buffalo_Base" },
		HubZones = { "Savanna" },
	}
	local p = join(9990, "Secousse")
	advance(2)
	local TrackModule = fakeRequire(ServerScriptService:FindFirstChild("Services"):FindFirstChild("Track"))
	local origLive = TrackModule.LiveSegments
	TrackModule.LiveSegments = function(self)
		local out = {}
		for _, seg in ipairs(origLive(self)) do
			local keep = {}
			for _, spec in ipairs(seg.Animals) do
				if spec.Starter then
					table.insert(keep, spec)
				end
			end
			table.insert(out, { Animals = keep, Obstacles = {}, Crates = {} })
		end
		return out
	end
	local warningsBefore = #warnings
	fire(RunRemote, p)
	local function mountOf()
		local folder = trackFolder(p)
		for _, c in ipairs(folder and folder:GetChildren() or {}) do
			if c.Name ~= "Runaway" and c:GetAttribute("WRMount") == true then
				return c
			end
		end
		return nil
	end
	-- jusqu'a la premiere secousse (buffle : AngerTime / AngerRateMult ~ 16 s apres la capture du canon)
	local sawTantrumAttr, sawBuck, hudBefore = false, false, nil
	local firstAt = nil
	for _ = 1, 40 * 60 do
		advance(1 / 60)
		local m = mountOf()
		if m and m:GetAttribute("Tantrum") == true then
			sawTantrumAttr = true
			sawBuck = sawBuck or m:GetAttribute("AnimState") == "buck"
		end
		if #events(p, "Tantrum") > 0 then
			firstAt = firstAt or now
		end
		if not firstAt then
			local h = events(p, "Hud")
			hudBefore = h[#h] and h[#h][3] or hudBefore
		end
		if firstAt and now - firstAt > 0.6 then
			break
		end
	end
	local tantrums = events(p, "Tantrum")
	check("colere pleine : evenement Tantrum envoye (secousse)", #tantrums >= 1)
	check(
		"colere pleine : duree annoncee = Rules.TANTRUM_TIME (~1,2 s)",
		tantrums[1] ~= nil and math.abs((tantrums[1][3].Duration or 0) - 1.2) < 1e-6
	)
	check("colere pleine : attribut Tantrum et animation « buck » sur la monture", sawTantrumAttr and sawBuck)
	check("colere pleine : jauge presque pleine juste avant", hudBefore ~= nil and hudBefore.Anger > 0.8)
	advance(1.2)
	local m = mountOf()
	check("secousse terminee : attribut Tantrum remis a faux", m ~= nil and m:GetAttribute("Tantrum") == false)
	local hudsAfter = events(p, "Hud")
	local hAfter = hudsAfter[#hudsAfter] and hudsAfter[#hudsAfter][3]
	check("apres la secousse : jauge repartie de zero", hAfter ~= nil and hAfter.Anger < 0.15)
	check("apres la secousse : AUCUNE fin de course", #events(p, "RunEnded") == 0)
	check("apres la secousse : aucune offre de seconde chance", #events(p, "ReviveOffer") == 0)
	check("apres la secousse : pieces intactes (aucune penalite)", hAfter ~= nil and hAfter.Coins >= 250)
	local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
	check("apres la secousse : cavalier toujours en selle (racine ancree)", root ~= nil and root.Anchored == true)
	local d0 = hAfter and hAfter.Distance or 0
	advance(20)
	local hs = events(p, "Hud")
	local hLater = hs[#hs] and hs[#hs][3]
	check("la course continue apres la secousse (distance croissante)", hLater ~= nil and hLater.Distance > d0 + 200)
	check("secousses repetees, toujours sans fin de course", #events(p, "Tantrum") >= 2 and #events(p, "RunEnded") == 0)
	check("secousse : aucune erreur serveur", #warnings == warningsBefore)
	TrackModule.LiveSegments = origLive
	leave(p)
	advance(0.5)
end

-- SCENARIO 6k : choix de la monture AVANT le canon (remote StartMount) et filet anti-vide ------------------------------

do
	dsData["WildRush_PlayerData_V2"] = dsData["WildRush_PlayerData_V2"] or {}
	dsData["WildRush_PlayerData_V2"]["Player_7500"] = {
		Version = 2,
		Coins = 0,
		Discovered = { "Buffalo", "Zebra" },
		BestDistance = 0,
		ZoneUnlocked = { "Savanna" },
		Variants = { "Buffalo_Base", "Zebra_Base" },
	}
	local p = join(7500, "Mia")
	advance(1.5)
	-- un choix non possede ou forge est ignore ; un choix possede est enregistre
	fire(Remotes.StartMount, p, "Lion_Base")
	fire(Remotes.StartMount, p, 42)
	fire(Remotes.StartMount, p, string.rep("x", 200))
	advance(0.3)
	fire(Remotes.StartMount, p, "Zebra_Base")
	advance(0.3)
	local view = lastProgress(p)
	check("monture de depart : variante possedee enregistree", view ~= nil and view.StartMount == "Zebra_Base")
	fire(RunRemote, p)
	advance(0.3)
	local cannon = events(p, "Cannon")[1]
	check(
		"monture de depart : le cavalier part du canon sur le zebre choisi",
		cannon ~= nil and cannon[3].Mounted == true and cannon[3].Animal == "Zebra"
	)
	local started = events(p, "RunStarted")[1]
	check("monture de depart : RunStarted annonce le zebre", started ~= nil and started[3].Animal == "Zebra")
	-- joueur qui n'a rien choisi, ou dont le choix est invalide : le buffle de depart
	dsData["WildRush_PlayerData_V2"]["Player_7501"] = {
		Version = 2,
		Coins = 0,
		Discovered = { "Buffalo" },
		BestDistance = 0,
		ZoneUnlocked = { "Savanna" },
		Variants = { "Buffalo_Base" },
		StartMount = "Lion_Base",
	}
	local q = join(7501, "Noa")
	advance(1.5)
	fire(RunRemote, q)
	advance(0.3)
	local cq = events(q, "Cannon")[1]
	check("monture de depart : choix non possede ignore = buffle", cq ~= nil and cq[3].Animal == "Buffalo")
	-- filet anti-vide : un joueur HORS course (bateau, apparition) tombe sous le sol : il est remis en place.
	-- (en course, le serveur recopie la position a chaque image : aucune chute possible)
	local r = join(7502, "Rae")
	advance(1.5)
	local root = r.Character.HumanoidRootPart
	root.CFrame = roblox.CFrame.new(0, -500, 0)
	advance(1.2)
	check("anti-vide : le joueur tombe est remis au-dessus du vide", root.CFrame.Position.Y > -40)
	root.CFrame = roblox.CFrame.new(0, -500, 0)
	advance(0.6)
	root.CFrame = roblox.CFrame.new(0, -500, 0)
	advance(1.2)
	check("anti-vide : chutes repetees = sol de secours (pas de boucle)", root.CFrame.Position.Y > 300)
	leave(r)
	leave(p)
	leave(q)
	advance(0.5)
end

-- SCENARIO 6l : caisses d'argent (D11) : non bloquantes, consommees une seule fois, valeur croissante, garde-fou -------------

do
	local PROFILE_STORE = "WildRush_PlayerData_V2"
	dsData[PROFILE_STORE] = dsData[PROFILE_STORE] or {}
	for _, id in ipairs({ 7600, 7601 }) do
		dsData[PROFILE_STORE]["Player_" .. id] = {
			Version = 2,
			Coins = 0,
			Discovered = { "Buffalo" },
			BestDistance = 0,
			ZoneUnlocked = { "Savanna" },
			Variants = { "Buffalo_Base" },
		}
	end
	local EconomyModule = fakeRequire(WildRushFolder:FindFirstChild("Economy"))
	local TrackModule = fakeRequire(ServerScriptService:FindFirstChild("Services"):FindFirstChild("Track"))
	local pA = join(7600, "CrateA")
	local pB = join(7601, "CrateB")
	advance(1.5)
	-- les caisses injectees suivent la position du cavalier : il les touche des qu'elles sont « armees ». Plus aucun animal,
	-- obstacle ni caisse reel : seules les caisses du test existent.
	local lastPos = setmetatable({}, { __mode = "k" })
	local pending = setmetatable({}, { __mode = "k" }) -- [track] = liste de caisses injectees encore en jeu
	local origAnimate, origLive = TrackModule.Animate, TrackModule.LiveSegments
	TrackModule.Animate = function(self, t, px, pz, dt)
		lastPos[self] = { px, pz }
		return origAnimate(self, t, px, pz, dt)
	end
	TrackModule.LiveSegments = function(self)
		local out = {}
		for _, seg in ipairs(origLive(self)) do
			local keep = {}
			for _, spec in ipairs(seg.Animals) do
				if spec.Starter then
					table.insert(keep, spec)
				end
			end
			table.insert(out, { Animals = keep, Obstacles = {}, Crates = {} })
		end
		local pos, list = lastPos[self], pending[self]
		if pos and list then
			for _, crate in ipairs(list) do
				if not crate.Taken then
					crate.X, crate.Z = pos[1], pos[2] - 2
				end
			end
			table.insert(out, { Animals = {}, Obstacles = {}, Crates = list })
		end
		return out
	end
	local function trackOf(p)
		for self_, _ in pairs(lastPos) do
			if self_.Player == p then
				return self_
			end
		end
		return nil
	end
	local function inject(p, zones)
		local track = trackOf(p)
		local list = pending[track] or {}
		for _, zone in ipairs(zones) do
			table.insert(list, { X = 0, Z = 0, Y = 1.6, Zone = zone, Taken = false })
		end
		pending[track] = list
		return list
	end
	local function hits(p)
		return events(p, "CrateHit")
	end
	local function lastHudOf(p)
		local all = events(p, "Hud")
		return all[#all] and all[#all][3]
	end
	local warningsBefore = #warnings
	fire(RunRemote, pA)
	fire(RunRemote, pB)
	advance(1.5)
	local endsBefore = #events(pA, "RunEnded")
	check("caisses : aucune caisse touchee sans caisse", #hits(pA) == 0 and #hits(pB) == 0)
	local dist0 = lastHudOf(pA) and lastHudOf(pA).Distance or 0

	-- 1. une caisse touchee : encaissee, la course continue (non bloquante), annoncee au client
	local hudBefore = #events(pA, "Hud")
	local speed0 = lastHudOf(pA) and lastHudOf(pA).Speed or 0
	local first = inject(pA, { "Savanna" })
	advance(0.5)
	do
		-- v87 (retour Studio « ca ralentit quand on se rapproche d'une caisse ») : la vitesse ne baisse jamais au contact
		local all, minSpeed = events(pA, "Hud"), math.huge
		for i = hudBefore + 1, #all do
			minSpeed = math.min(minSpeed, all[i][3].Speed)
		end
		check(
			"caisse : aucune baisse de vitesse a l'approche ni au contact (" .. speed0 .. " -> min " .. minSpeed .. ")",
			speed0 > 0 and minSpeed >= speed0 and minSpeed < math.huge
		)
	end
	local h1 = hits(pA)
	check("caisse : touchee = un evenement CrateHit", #h1 == 1)
	local a1 = h1[1] and h1[1][3]
	check(
		"caisse : montant, position et total annonces",
		a1 ~= nil
			and a1.Amount >= EconomyModule.crateValue(0, "Savanna")
			and a1.Total == a1.Amount
			and a1.Coins == a1.Amount
			and a1.Pos ~= nil
	)
	check(
		"caisse : valeur = Economy.crateValue a la distance de course (borne 30 a 75)",
		a1 ~= nil and a1.Amount >= 30 and a1.Amount <= 75
	)
	check("caisse : consommee (Taken)", first[1].Taken == true)
	check("caisse non bloquante : la course n'est pas terminee", #events(pA, "RunEnded") == endsBefore)
	advance(1.5)
	local hudAfter = lastHudOf(pA)
	check(
		"caisse non bloquante : la course continue (la distance augmente)",
		hudAfter ~= nil and hudAfter.Distance > dist0 and #events(pA, "RunEnded") == endsBefore
	)
	check("caisse : consommee une seule fois (aucun nouvel evenement en restant dessus)", #hits(pA) == 1)
	check("caisse : pieces creditees au profil", hudAfter ~= nil and hudAfter.Coins == a1.Amount)

	-- 2. la valeur croit avec la distance de course et avec l'ile (Neige x 3,2 contre Savane, meme instant)
	advance(6)
	local later = inject(pA, { "Savanna", "Snow" })
	advance(0.5)
	local h2 = hits(pA)
	local a2, a3 = h2[2] and h2[2][3], h2[3] and h2[3][3]
	check("caisses : deux caisses simultanees = deux evenements", #h2 == 3 and a2 ~= nil and a3 ~= nil)
	check("caisse : la valeur croit avec les metres de la course", a2 ~= nil and a1 ~= nil and a2.Amount > a1.Amount)
	check(
		"caisse : la valeur croit avec l'ile (Neige >= 3 x Savane)",
		a2 ~= nil and a3 ~= nil and a3.Amount >= 3 * a2.Amount
	)
	check("caisse : total cumule de la course", a3 ~= nil and a3.Total == a1.Amount + a2.Amount + a3.Amount)

	-- 3. garde-fou : 120 caisses d'un coup ne depassent jamais le plafond de la course (joueur B)
	local zones = {}
	for i = 1, 120 do
		zones[i] = "Savanna"
	end
	local hudB0 = #events(pB, "Hud")
	local speedB0 = lastHudOf(pB) and lastHudOf(pB).Speed or 0
	inject(pB, zones)
	advance(0.5)
	do
		-- rangee de 120 caisses traversee : vitesse constante (jamais en baisse)
		local all, ok = events(pB, "Hud"), true
		local prev = speedB0
		for i = hudB0 + 1, #all do
			ok = ok and all[i][3].Speed >= prev
			prev = all[i][3].Speed
		end
		check("caisses : vitesse constante a travers une rangee de 120 caisses", speedB0 > 0 and ok and #all > hudB0)
	end
	local totalB, nB, maxTotal = 0, 0, 0
	for _, e in ipairs(hits(pB)) do
		nB += 1
		totalB += e[3].Amount
		maxTotal = math.max(maxTotal, e[3].Total)
	end
	local capSav = EconomyModule.maxCoinsPerRun("Savanna")
	check("garde-fou : 120 caisses touchees", nB == 120)
	check("garde-fou : le total encaisse s'arrete au plafond de course", totalB == capSav and maxTotal == capSav)
	check("garde-fou : les caisses suivantes valent 0 piece", hits(pB)[120][3].Amount == 0)

	-- 4. fin de course : ligne « Caisses » (plus de distance ni de captures). La colere pleine ne termine plus la course
	-- (secousse) : les obstacles reviennent et les cavaliers sautent sans cible jusqu'a la fin.
	TrackModule.LiveSegments = origLive
	for _ = 1, 150 do
		if #events(pA, "RunEnded") > endsBefore and #events(pB, "RunEnded") > 0 then
			break
		end
		advance(1)
		for _, pl in ipairs({ pA, pB }) do
			fire(Remotes.Tame, pl, true)
			fire(Remotes.Tame, pl, false)
		end
	end
	local endA, endB = events(pA, "RunEnded")[#events(pA, "RunEnded")], events(pB, "RunEnded")[#events(pB, "RunEnded")]
	local bA, bB = endA and endA[3].Breakdown, endB and endB[3].Breakdown
	check(
		"fin de course : Breakdown sans distance ni captures",
		bA ~= nil
			and bA.DistanceCoins == nil
			and bA.CaptureCoins == nil
			and bA.PickupCoins == nil
			and bA.DistanceBonus == nil
	)
	do
		-- v87 : un saut sans cible ne termine plus la course (retour en selle) : les cavaliers roulent jusqu'a un obstacle et
		-- peuvent toucher de vraies caisses de la piste en chemin ; le detail doit compter TOUTES les caisses touchees.
		local n, sum = 0, 0
		for _, e in ipairs(hits(pA)) do
			n += 1
			sum += e[3].Amount
		end
		check(
			"fin de course : ligne Caisses (nombre et pieces = toutes les caisses touchees)",
			bA ~= nil and n >= 3 and bA.Crates == n and bA.CrateCoins == sum
		)
	end
	check(
		"fin de course : total = caisses + missions + bonus d'habitat",
		bA ~= nil and bA.Total == bA.CrateCoins + bA.MissionCoins + bA.PerkCoins
	)
	check("fin de course : CoinsRun = pieces de caisses", endA ~= nil and endA[3].CoinsRun == bA.CrateCoins)
	check(
		"fin de course : garde-fou dans le detail (joueur B)",
		bB ~= nil and bB.Crates == #hits(pB) and bB.Crates >= 120 and bB.CrateCoins == capSav
	)
	check("caisses : aucune erreur serveur", #warnings == warningsBefore)
	TrackModule.Animate, TrackModule.LiveSegments = origAnimate, origLive
	leave(pA)
	leave(pB)
	advance(0.5)
end

-- SCENARIO 9 : iles 2 a 5 (lot 3 : Glacier, Polar, Antique = Olympe + Grande Muraille ; conversion par rang des anciennes
-- sauvegardes Desert / Canyon violet / Neige, regions en sommeil ; modeles de repli) ----------------------------------------
-- Place en dernier : il fait avancer le temps virtuel, ce qui change les graines des scenarios sensibles a l'horloge (canon).

do
	local SpawnerModule = fakeRequire(WildRushFolder:FindFirstChild("Spawner"))
	local ModelFactoryModule =
		fakeRequire(ServerScriptService:FindFirstChild("Services"):FindFirstChild("ModelFactory"))
	local AnimalConfigModule = fakeRequire(WildRushFolder:FindFirstChild("AnimalConfig"))
	local VariantsModule = fakeRequire(WildRushFolder:FindFirstChild("Variants"))
	local NEW_SPECIES = {
		"Hippo",
		"Jaguar",
		"Parrot",
		"Boar",
		"Toucan",
		"Anaconda",
		"Fennec",
		"Jackal",
		"Falcon",
		"Oryx",
		"Puma",
		"Bat",
		"Monitor",
		"SnowPanther",
		"Mouflon",
		"Marmot",
		"Ptarmigan",
	}
	-- lot 3 : les 31 especes originelles des iles 3 a 5, sans modele approuve (repli procedural)
	local ORIGINALS = {
		"Goat",
		"Llama",
		"Fox",
		"Wolf",
		"Yak",
		"Moose",
		"Bear",
		"Lynx",
		"Eagle",
		"Seal",
		"ArcticFox",
		"Reindeer",
		"Hare",
		"KingPenguin",
		"Walrus",
		"MuskOx",
		"EmperorPenguin",
		"SnowOwl",
		"PolarBear",
		"Deer",
		"Tortoise",
		"Minotaur",
		"Hydra",
		"Horse",
		"Monkey",
		"Rooster",
		"Crane",
		"Pangolin",
		"Panda",
		"Kirin",
		"ChineseDragon",
	}
	for _, id in ipairs(ORIGINALS) do
		table.insert(NEW_SPECIES, id)
	end
	local DORMANT_SPECIES = {
		Fennec = true,
		Jackal = true,
		Falcon = true,
		Oryx = true,
		Puma = true,
		Bat = true,
		Monitor = true,
		SnowPanther = true,
		Mouflon = true,
		Marmot = true,
		Ptarmigan = true,
	}

	-- repli procedural (forme Tigre, aucun modele approuve) : les 48 especes se construisent sans erreur
	local fallbackOk = true
	for _, id in ipairs(NEW_SPECIES) do
		local okBuild, model = pcall(
			ModelFactoryModule.buildAnimal,
			id,
			AnimalConfigModule.Animals[id],
			VariantsModule.get(VariantsModule.baseId(id)),
			roblox.Color3.fromRGB(200, 200, 200)
		)
		if
			not okBuild
			or model == nil
			or model.PrimaryPart == nil
			or model.Name ~= id
			or rawget(model, "_attrs").AnimalName ~= id
		then
			fallbackOk = false
			print("repli procedural en echec : " .. id)
		end
		if ModelFactoryModule.hasSpecies(id) then
			fallbackOk = false -- aucune forme propre : repli Tigre
		end
	end
	check("modeles de repli : 48 especes construites sans erreur (forme Tigre, nom conserve)", fallbackOk)

	local function profileOf(extra)
		local profile = {
			Version = 2,
			Coins = 0,
			Discovered = { table.unpack(SAVANNA_TEN) },
			CapturedSpecies = { table.unpack(SAVANNA_TEN) },
			Explorations = 20, -- anciens compteurs globaux (migration des niveaux 1 a 4)
			RunMax = { DistinctAnimals = 4, Distance = 0, Swaps = 0 },
			IslandStats = savannaL5Stats(), -- tables v95 : niveau 5 de la Savane rempli hors boss
			BestDistance = 0,
			ZoneUnlocked = { "Savanna" },
			Variants = { table.unpack(SAVANNA_L5_VARIANTS) },
		}
		for k, v in pairs(extra or {}) do
			profile[k] = v
		end
		return profile
	end
	local function store(userId, profile)
		dsData["WildRush_PlayerData_V2"] = dsData["WildRush_PlayerData_V2"] or {}
		dsData["WildRush_PlayerData_V2"]["Player_" .. userId] = profile
		-- IMPL-HABITATS-NIVEAUX : zoo a la hauteur des niveaux remplis (Savane 20, Jungle 26 ameliorations)
		local levels = {}
		for id, l in pairs(SAVANNA_ZOO_20) do
			levels[id] = l
		end
		for id, l in pairs(JUNGLE_ZOO_26) do
			levels[id] = l
		end
		seedZoo(userId, levels)
	end
	local savannaDone = { "BuffleAlpha", "ElephantAncestral", "LionAncestral" }
	local function with(list, ...)
		local out = { table.unpack(list) }
		for _, v in ipairs({ ... }) do
			table.insert(out, v)
		end
		return out
	end

	-- Savane inchangee tant que le Lion n'est pas vaincu ; ensuite l'ile courante suit les boss vaincus
	store(7101, profileOf({ Trophies = { "BuffleAlpha", "ElephantAncestral" } }))
	local p1 = join(7101, "Ila")
	advance(1.5)
	fire(Remotes.ProgressRequest, p1)
	local v1 = lastProgress(p1)
	check(
		"iles : Lion non vaincu = Savane, 5 niveaux, boss = Lion",
		v1 ~= nil
			and v1.Island == "Savanna"
			and #v1.Map == 5
			and v1.BossId == "LionAncestral"
			and v1.BossStatus == "new"
	)

	store(7102, profileOf({ Trophies = savannaDone, JungleUnlocked = true, UnlockedIslands = { "Jungle" } }))
	local p2 = join(7102, "Ivo")
	advance(1.5)
	fire(Remotes.ProgressRequest, p2)
	local v2 = lastProgress(p2)
	check(
		"iles : Lion vaincu = niveaux de la Jungle (niveau 1 en cours)",
		v2 ~= nil
			and v2.Island == "Jungle"
			and #v2.Map == 5
			and v2.Map[1].State == "current"
			and v2.Level.Island == "Jungle"
			and v2.Level.Id == 1
	)
	check(
		"iles : Jungle courante, la Savane reste rejouable (rejeu du Lion)",
		v2.BossId == "LionAncestral" and v2.BossStatus == "replay"
	)

	local junglePath = { "GorillaAlpha", "JaguarAncestral", "AnacondaAncestral" }
	store(
		7103,
		profileOf({
			Trophies = with(savannaDone, table.unpack(junglePath)),
			JungleUnlocked = true,
			UnlockedIslands = { "Jungle", "Desert" }, -- ancienne sauvegarde : Desert = rang 3
		})
	)
	local p3 = join(7103, "Ida")
	advance(1.5)
	fire(Remotes.ProgressRequest, p3)
	local v3 = lastProgress(p3)
	check(
		"iles : Anaconda vaincu (ancien Desert ouvert) = Montagnes glacees courantes, niveau 1 « Contreforts »",
		v3 ~= nil
			and v3.Island == "Glacier"
			and #v3.Map == 5
			and v3.Map[1].Name == "Contreforts"
			and v3.Map[1].State == "current"
	)
	check(
		"iles : conversion par rang enregistree (Glacier ajoute, Desert garde)",
		v3 ~= nil
			and table.find(v3.UnlockedIslands, "Glacier") ~= nil
			and table.find(v3.UnlockedIslands, "Desert") ~= nil
			and table.find(v3.UnlockedIslands, "Polar") == nil
	)

	-- ancien joueur : Oryx vaincu (ile 3 terminee sous l'ancien nom) => l'ile 4 (Polar) est courante, sans recompense donnee
	store(
		7107,
		profileOf({
			Trophies = with(savannaDone, "AnacondaAncestral", "OryxAncestral"),
			JungleUnlocked = true,
			UnlockedIslands = { "Jungle", "Desert", "PurpleCanyon" },
		})
	)
	local p7 = join(7107, "Ina")
	advance(1.5)
	fire(Remotes.ProgressRequest, p7)
	local v7 = lastProgress(p7)
	check(
		"iles : Oryx vaincu (ancienne ile 3) = Terrains polaires courants, aucun trophee de la Montagne donne",
		v7 ~= nil
			and v7.Island == "Polar"
			and v7.Map[1].State == "current"
			and table.find(v7.Trophies, "EagleAncestral") == nil
	)

	store(
		7104,
		profileOf({
			Trophies = with(savannaDone, "AnacondaAncestral", "OryxAncestral", "PumaAncestral", "SnowPantherAncestral"),
			JungleUnlocked = true,
			UnlockedIslands = { "Jungle", "Desert", "PurpleCanyon", "Snow", "Glacier" },
			Discovered = with(
				SAVANNA_TEN,
				"Fennec",
				"Jackal",
				"Falcon",
				"Oryx",
				"SnowPanther",
				"Mouflon",
				"Marmot",
				"Ptarmigan"
			),
			CapturedSpecies = with(
				SAVANNA_TEN,
				"Fennec",
				"Jackal",
				"Falcon",
				"Oryx",
				"SnowPanther",
				"Mouflon",
				"Marmot",
				"Ptarmigan"
			),
			Explorations = 20,
			RunMax = { DistinctAnimals = 4, Distance = 3000, Swaps = 0 },
		})
	)
	local p4 = join(7104, "Iko")
	advance(1.5)
	fire(Remotes.ProgressRequest, p4)
	local v4 = lastProgress(p4)
	check(
		"iles : anciennes iles toutes terminees = derniere ile (Antique), niveaux termines affiches",
		v4 ~= nil and v4.Island == "Antique" and v4.Level.Done == true
	)
	check(
		"iles : les boss de l'Antique restent a gagner (Hydre ancestrale proposee en premiere victoire : defis facultatifs)",
		v4 ~= nil and v4.BossId == "HydraAncestral" and v4.BossStatus == "new"
	)

	-- boss de la Jungle : propose quand les objectifs du niveau 5 (hors boss) sont remplis, apres les deux premiers boss
	local jungleVariants = { "Buffalo_Base" }
	for _, id in ipairs({ "Gorilla", "Crocodile", "Tiger" }) do
		table.insert(jungleVariants, id .. "_Dore")
		table.insert(jungleVariants, id .. "_Noir")
	end
	store(
		7105,
		profileOf({
			Trophies = with(savannaDone, "GorillaAlpha", "JaguarAncestral"),
			JungleUnlocked = true,
			UnlockedIslands = { "Jungle" },
			Discovered = with(
				SAVANNA_TEN,
				"Gorilla",
				"Crocodile",
				"Tiger",
				"Rhino",
				"Hippo",
				"Jaguar",
				"Parrot",
				"Boar",
				"Toucan",
				"Anaconda"
			),
			CapturedSpecies = with(
				SAVANNA_TEN,
				"Gorilla",
				"Crocodile",
				"Tiger",
				"Rhino",
				"Hippo",
				"Jaguar",
				"Parrot",
				"Boar",
				"Toucan",
				"Anaconda"
			),
			Variants = jungleVariants,
			Explorations = 40,
			CoinsEarned = 12000,
			RunMax = { DistinctAnimals = 10, Distance = 3000, Swaps = 10, Survival = 60, CleanRuns = 3 },
			-- tables v95 (R12) : niveau 5 de la Jungle = 160 explorations, 36 000 pieces, 10 explorations de 3 000 m, 6 avec 10
			-- changements (etait 40 / 12 000 / 5 / 3) ; v103 : 260 explorations cumulees (160 avant), le reste inchange
			IslandStats = {
				Jungle = {
					Explorations = 260,
					CoinsEarned = 36000,
					RunMax = { DistinctAnimals = 10, Distance = 3000, Swaps = 10, Survival = 60, CleanRuns = 8 },
					DistRuns = { ["3000"] = 10 },
					SwapRuns = { ["10"] = 6 },
				},
			},
		})
	)
	local p5 = join(7105, "Ixa")
	advance(1.5)
	fire(Remotes.ProgressRequest, p5)
	local v5 = lastProgress(p5)
	check(
		"iles : Jungle niveau 5 rempli (hors boss) = Anaconda ancestrale proposee",
		v5 ~= nil
			and v5.Island == "Jungle"
			and v5.BossId == "AnacondaAncestral"
			and v5.BossStatus == "new"
			and v5.BossName == "Anaconda ancestrale"
	)

	-- course d'un joueur qui a ouvert toutes les iles : les 5 zones s'enchainent (annonces, obstacles, animaux de repli)
	local warningsBefore = #warnings
	local savedZoneSegments, savedDensity = GameConfigModule.ZoneSegments, SpawnerModule.CONFIG.DensityStart
	local savedEasy, savedHard = GameConfigModule.BlockChanceEasy, GameConfigModule.BlockChanceHard
	GameConfigModule.ZoneSegments = 1
	SpawnerModule.CONFIG.DensityStart = 2.5
	GameConfigModule.BlockChanceEasy, GameConfigModule.BlockChanceHard = 0, 0 -- le bot ne doit pas mourir : le test vise les zones, pas les obstacles
	store(
		7106,
		profileOf({
			Trophies = with(savannaDone, "AnacondaAncestral", "OryxAncestral", "PumaAncestral"),
			JungleUnlocked = true,
			UnlockedIslands = { "Jungle", "Desert", "PurpleCanyon", "Snow" },
		})
	)
	local p6 = join(7106, "Ily")
	advance(1.5)
	fire(RunRemote, p6)
	advance(0.1)
	local started6 = events(p6, "RunStarted")[1]
	check("iles : depart de course sur la Savane", started6 ~= nil and started6[3].Zone == "Savane")
	bot(p6, 30, false)
	local zoneNames = {}
	for _, e in ipairs(events(p6, "Zone")) do
		zoneNames[tostring(e[3])] = true
	end
	check(
		"iles : ancienne sauvegarde (3 anciennes iles) = Jungle, Montagnes glacees, Terrains polaires, Olympe, Grande Muraille annoncees",
		zoneNames["Jungle"]
			and zoneNames["Montagnes glacées"]
			and zoneNames["Terrains polaires"]
			and zoneNames["Antique : Olympe"]
			and zoneNames["Antique : Grande Muraille"]
	)
	check(
		"iles : aucune zone en sommeil annoncee",
		not zoneNames["Canyon désertique"] and not zoneNames["Canyon violet"] and not zoneNames["Montagnes enneigées"]
	)
	local seenNew, seenAny, seenDormant = {}, 0, false
	local isNew = {}
	for _, id in ipairs(NEW_SPECIES) do
		isNew[id] = true
	end
	local folder6 = trackFolder(p6)
	for _, m in ipairs(folder6 and folder6:GetDescendants() or {}) do
		if m.ClassName == "Model" and rawget(m, "_attrs").AnimalName and rawget(m, "_attrs").VariantId then
			seenAny += 1
			if isNew[rawget(m, "_attrs").AnimalName] then
				seenNew[rawget(m, "_attrs").AnimalName] = true
			end
			if DORMANT_SPECIES[rawget(m, "_attrs").AnimalName] then
				seenDormant = true
			end
		end
	end
	check(
		"iles : des animaux des nouvelles iles apparaissent sur la piste (modele de repli, variante de base)",
		seenAny > 0 and next(seenNew) ~= nil
	)
	check("iles : aucune espece des regions en sommeil sur la piste", not seenDormant)
	GameConfigModule.ZoneSegments, SpawnerModule.CONFIG.DensityStart = savedZoneSegments, savedDensity
	GameConfigModule.BlockChanceEasy, GameConfigModule.BlockChanceHard = savedEasy, savedHard
	check("iles : aucune erreur serveur pendant la course multi-zones", #warnings == warningsBefore)
end

-- SCENARIO 10 : tutoriel MINIMAL (depart direct en course, 3 bulles, PASSER, migration des anciens profils) ---------------------

do
	local PROFILE_STORE = "WildRush_PlayerData_V2"
	dsData[PROFILE_STORE] = dsData[PROFILE_STORE] or {}
	local savedPause, savedEnabled = GameConfigModule.Pause.Zoo, GameConfigModule.Tutorial.Enabled
	GameConfigModule.Pause.Zoo = false
	GameConfigModule.Tutorial.Enabled = true
	local warningsBefore = #warnings
	local GuideRemote = Remotes.Guide
	local function tut(player)
		local all = events(player, "Tutorial")
		return all[#all] and all[#all][3]
	end
	local function doneSteps(player)
		local out = {}
		for _, e in ipairs(events(player, "Tutorial")) do
			if e[3].Done then
				table.insert(out, e[3].Done)
			end
		end
		return out
	end
	local function has(list, n)
		return table.find(list, n) ~= nil
	end
	local function stored(userId)
		return dsData[PROFILE_STORE]["Player_" .. userId]
	end
	local function flagsOf(userId)
		local sv = stored(userId)
		return sv and sv.Tutorial and sv.Tutorial.Flags or {}
	end

	-- profil vide : le joueur est directement place en course d'entrainement (aucun ecran de hub, aucune explication)
	local tim = join(9100, "Tim")
	advance(2.5)
	local v = tut(tim)
	check(
		"tutoriel : profil vide -> etat envoye au client (3 etapes, PASSER disponible)",
		v ~= nil and v.Count == 3 and v.Finished == false and v.Step == 1 and v.CanSkip == true
	)
	local started = events(tim, "RunStarted")
	check(
		"tutoriel : premiere connexion = course d'entrainement lancee toute seule, sans toucher a JOUER",
		#started == 1 and started[1][3].Tutorial == true
	)
	local hubs = events(tim, "Hub")
	check(
		"tutoriel : le hub est cache pendant la course (aucun ecran de hub avant de courir)",
		#hubs >= 1 and hubs[#hubs][3].Enabled == false
	)
	check(
		"tutoriel : l'entree au hub annonce le depart automatique (Hub.Tutorial = true : le client masque le hub, G6)",
		#hubs >= 2 and hubs[1][3].Enabled == true and hubs[1][3].Tutorial == true
	)
	check(
		"tutoriel : aucune etape du zoo : pas de vue du zoo, pas de halo, pas de bouton SUITE (Ack/Hint/Place absents)",
		#events(tim, "ZooView") == 0 and v.Ack == nil and v.Hint == nil and v.Place == nil
	)
	check("tutoriel : l'arrivee au hub ne valide plus rien (aucune etape faite)", #doneSteps(tim) == 0)

	-- evenements forges par le client : tous ignores (le remote ne connait que Skip / Help)
	local forged = {
		"HubEntered",
		"ZooViewed",
		"ZooCollected",
		"RunStarted",
		"Steered",
		"ObstacleJumped",
		"RopeThrown",
		"MountChanged",
		"CourseFinished",
		"RecapAck",
		"PenPlaced",
		"HabitatUpgraded",
		"FinishAck",
		"Ack",
		"Practice",
		"Lasso",
		"Ride",
		"Tamed",
		"Photo",
		42,
		true,
	}
	for _, f in ipairs(forged) do
		fire(GuideRemote, tim, f)
		advance(0.25)
	end
	fire(GuideRemote, tim, { Step = 14 })
	fire(GuideRemote, tim)
	advance(0.3)
	check("tutoriel : evenements forges par le client ignores (etape inchangee)", tut(tim).Step == 1)
	check("tutoriel : aucune course d'entrainement relancee par « Practice »", #events(tim, "RunStarted") == 1)

	-- etape 1 : esquiver (evenement serveur : decalage lateral reel)
	fire(Move, tim, 1)
	advance(1.2)
	fire(Move, tim, 0)
	advance(0.3)
	check("tutoriel : decalage lateral reel -> etape 2", tut(tim).Step == 2 and has(doneSteps(tim), 1))

	-- animal rate DANS le tutoriel : jamais de defaite, le joueur est remis en selle (piste vide pour ce joueur)
	do
		local TrackM = fakeRequire(ServerScriptService:FindFirstChild("Services"):FindFirstChild("Track"))
		local origLive = TrackM.LiveSegments
		TrackM.LiveSegments = function(self)
			if self.Player ~= tim then
				return origLive(self)
			end
			local out = {}
			for _ in ipairs(origLive(self)) do
				table.insert(out, { Animals = {}, Obstacles = {}, Crates = {} })
			end
			return out
		end
		local leaps0, rem0 = #events(tim, "Leap"), #events(tim, "Remount")
		fire(Jump, tim)
		advance(2.5)
		TrackM.LiveSegments = origLive
		check("tutoriel : saut libre sans cible : le saut part", #events(tim, "Leap") > leaps0)
		check(
			"tutoriel : retombee sans animal : remis en selle (Remount), aucune fin ni offre",
			#events(tim, "Remount") > rem0 and #events(tim, "RunEnded") == 0 and #events(tim, "ReviveOffer") == 0
		)
	end

	-- etapes 2 et 3 : un bot joue la course (lasso, arrivee)
	for _ = 1, 24 do
		bot(tim, 5)
		if tut(tim).Finished then
			break
		end
	end
	local done = doneSteps(tim)
	check("tutoriel : corde lancee -> etape 2 validee", has(done, 2))
	check(
		"tutoriel : arrivee (~200 m) -> etape 3 validee, tutoriel termine",
		has(done, 3) and tut(tim).Finished == true and tut(tim).Step == 14
	)
	local ended = events(tim, "RunEnded")
	local last = ended[#ended] and ended[#ended][3]
	check(
		"tutoriel : fin garantie (TutorialDone), jamais de mort, course d'au moins 200 m et pas plus de 250 m",
		last ~= nil
			and last.Reason == "TutorialDone"
			and last.Tutorial == true
			and last.Distance >= 200
			and last.Distance <= 250
	)
	check(
		"tutoriel : plus de recapitulatif ni d'entrainement libre dans la fin de course",
		last ~= nil and last.Recap == nil and last.Practice == nil and last.Captures == 1
	)
	check("tutoriel : aucune offre de revive payante", #events(tim, "ReviveOffer") == 0)
	check("tutoriel : course d'entrainement : aucun boss", #events(tim, "Boss") == 0)
	fire(Remotes.ProgressRequest, tim)
	advance(0.5)
	local pv = lastProgress(tim)
	check("tutoriel : l'entrainement ne cree ni record ni exploration", pv ~= nil and pv.Zoo ~= nil)
	local saved = stored(9100)
	check(
		"tutoriel : etat termine sauvegarde des la fin (reprise)",
		saved ~= nil and saved.Tutorial ~= nil and saved.Tutorial.Step == 14
	)
	check(
		"tutoriel : record de distance non credite par l'entrainement",
		saved ~= nil and (saved.BestDistance or 0) == 0
	)
	-- regle changee (retour v95, R3) : la lecon est le Buffle deja possede ; le tutoriel ne debloque AUCUNE espece
	check(
		"tutoriel : aucune nouvelle espece ni variante (seul le Buffle reste possede)",
		saved ~= nil
			and #saved.Discovered == 1
			and saved.Discovered[1] == "Buffalo"
			and #saved.Variants == 1
			and saved.Variants[1] == "Buffalo_Base"
	)
	local lesson = saved and saved.Tutorial and saved.Tutorial.Species or ""
	check("tutoriel : espece de la lecon = Buffle (monture de depart)", lesson == "Buffalo")
	-- bonus de depart EXISTANT : une seule fois (drapeau), aucune nouvelle recompense
	check("tutoriel : bonus de depart verse une seule fois (drapeau)", has(flagsOf(9100), "CoinGrant"))
	local coinsAfter = lastProgress(tim).Coins
	check("tutoriel : assez de pieces pour la premiere amelioration (>= 80)", coinsAfter >= 80)
	-- retour au hub normal (le client le demande apres « Bravo ! ») : plus de bulle, ni de relance
	fire(Remotes.HubEnter, tim)
	advance(1)
	check(
		"tutoriel : retour au hub normal apres la fin",
		events(tim, "Hub")[#events(tim, "Hub")][3].Enabled == true and tut(tim).Finished == true
	)
	check(
		"tutoriel termine : le hub n'annonce plus de depart automatique (hub cliquable)",
		events(tim, "Hub")[#events(tim, "Hub")][3].Tutorial == nil
	)
	local startsBefore = #events(tim, "RunStarted")
	advance(2)
	check("tutoriel termine : aucune course relancee d'office", #events(tim, "RunStarted") == startsBefore)
	fire(RunRemote, tim)
	advance(0.3)
	local normal = events(tim, "RunStarted")
	check(
		"tutoriel termine : JOUER lance une course normale",
		#normal == startsBefore + 1 and normal[#normal][3].Tutorial ~= true
	)
	fire(GuideRemote, tim, "Skip")
	fire(GuideRemote, tim, "Practice")
	advance(0.3)
	check(
		"tutoriel : termine = definitif (Skip et Practice ignores, pas de nouvelle course)",
		tut(tim).Step == 14 and #events(tim, "RunStarted") == startsBefore + 1
	)
	-- retour v95 R4 : drapeaux d'interface (accueil des menus, premiere variante) vus UNE fois, dans profil.Tutorial.Flags
	do
		local coins0 = stored(9100) and stored(9100).Coins
		fire(GuideRemote, tim, "Flags")
		advance(0.2)
		local f1 = events(tim, "GuideFlags")
		check(
			"guide : Flags renvoie MenuIntro = false au premier passage",
			#f1 >= 1 and f1[#f1][3].MenuIntro == false and f1[#f1][3].VariantIntro == false
		)
		fire(GuideRemote, tim, "Seen", "MenuIntro")
		fire(GuideRemote, tim, "Seen", "CoinGrant") -- nom non autorise : ignore (jamais un drapeau de recompense)
		fire(GuideRemote, tim, "Seen", { "MenuIntro" })
		advance(0.2)
		local f2 = events(tim, "GuideFlags")
		check(
			"guide : Seen MenuIntro pose le drapeau",
			f2[#f2][3].MenuIntro == true and f2[#f2][3].VariantIntro == false
		)
		check(
			"guide : seul un drapeau d'interface est accepte, etape et pieces inchangees",
			tut(tim).Step == 14 and (coins0 == nil or stored(9100) == nil or stored(9100).Coins == coins0)
		)
	end
	leave(tim)
	advance(0.5)
	check(
		"guide : drapeau MenuIntro sauvegarde dans profil.Tutorial.Flags (aucun nouveau DataStore)",
		table.find(stored(9100).Tutorial.Flags, "MenuIntro") ~= nil
	)
	-- reconnexion apres la fin : ni course d'office ni bonus de nouveau
	local coinsSaved = stored(9100).Coins
	local again = join(9100, "Tim")
	advance(2.5)
	check(
		"tutoriel : reconnexion apres la fin : hub normal, aucune course d'office, aucun nouveau bonus",
		#events(again, "RunStarted") == 0 and tut(again).Finished == true and stored(9100).Coins == coinsSaved
	)
	leave(again)
	advance(0.5)

	-- PASSER : toujours possible, termine tout de suite, SANS bonus de depart
	local skipper = join(9104, "Skip")
	advance(2.5)
	check("tutoriel : PASSER disponible des le depart", tut(skipper) ~= nil and tut(skipper).CanSkip == true)
	fire(GuideRemote, skipper, "Skip")
	advance(0.5)
	local skippedEnd = events(skipper, "RunEnded")
	check(
		"tutoriel : PASSER termine le tutoriel et la course (Bravo puis hub cote client)",
		tut(skipper).Finished == true
			and stored(9104).Tutorial.Step == 14
			and #skippedEnd == 1
			and skippedEnd[1][3].Reason == "TutorialDone"
	)
	check(
		"tutoriel : PASSER ne verse aucun bonus",
		not has(flagsOf(9104), "CoinGrant") and (stored(9104).Coins or 0) == 0
	)
	leave(skipper)
	advance(0.5)

	-- reprise apres deconnexion au milieu du tutoriel minimal (etape 2) : meme profil, la course repart toute seule
	dsData[PROFILE_STORE]["Player_9101"] = {
		Version = 2,
		Coins = 0,
		Discovered = { "Buffalo" },
		BestDistance = 0,
		ZoneUnlocked = { "Savanna" },
		Variants = { "Buffalo_Base" },
		HubZones = { "Savanna" },
		Tutorial = { Step = 2, Flags = { "Mini" }, Replays = 0, Species = "Hyena" },
	}
	local resume = join(9101, "Rita")
	advance(2.5)
	check("tutoriel : reprise a l'etape sauvegardee (2)", tut(resume) ~= nil and tut(resume).Step == 2)
	local rs = events(resume, "RunStarted")
	check(
		"tutoriel : reprise = course d'entrainement relancee (mode impose par le serveur)",
		#rs == 1 and rs[1][3].Tutorial == true
	)
	fire(RunRemote, resume, "Boss") -- le client demande un boss : ignore
	advance(0.3)
	check("tutoriel : « Boss » demande pendant le tutoriel ignore", #events(resume, "Boss") == 0)
	leave(resume)
	advance(0.5)

	-- MIGRATION : tous les anciens etats du tutoriel en 13 etapes (termines OU en cours) sont consideres termines
	local function oldProfile(userId, tutorial, coins)
		dsData[PROFILE_STORE]["Player_" .. userId] = {
			Version = 2,
			Coins = coins or 0,
			Discovered = { "Buffalo" },
			BestDistance = 0,
			ZoneUnlocked = { "Savanna" },
			Variants = { "Buffalo_Base" },
			HubZones = { "Savanna" },
			Tutorial = tutorial,
		}
	end
	local cases = {
		{ 9110, { Step = 1, Flags = {}, Replays = 0, Species = "" }, "ancien tutoriel a l'etape 1" },
		{ 9111, { Step = 2, Flags = {}, Replays = 0, Species = "" }, "ancien tutoriel a l’etape 2 (zoo)" },
		{ 9112, { Step = 7, Flags = {}, Replays = 0, Species = "Hyena" }, "ancien tutoriel a l’etape 7 (lasso)" },
		{
			9113,
			{ Step = 11, Flags = {}, Replays = 1, Species = "Ostrich" },
			"ancien tutoriel a l’etape 11 (enclos)",
		},
		{
			9114,
			{ Step = 13, Flags = { "CoinGrant" }, Replays = 0, Species = "Hyena" },
			"ancien tutoriel a l'etape 13",
		},
		{ 9115, { Step = 14, Flags = { "CoinGrant" }, Replays = 2, Species = "Hyena" }, "ancien tutoriel termine" },
	}
	for _, c in ipairs(cases) do
		oldProfile(c[1], c[2], 7)
		local old = join(c[1], "Ancien" .. c[1])
		advance(2.5)
		check(
			"migration : " .. c[3] .. " = termine",
			tut(old) ~= nil and tut(old).Finished == true and tut(old).Step == 14
		)
		check("migration : " .. c[3] .. " : aucune course d’office, hub normal", #events(old, "RunStarted") == 0)
		fire(RunRemote, old)
		advance(0.3)
		local oldStart = events(old, "RunStarted")
		check(
			"migration : " .. c[3] .. " : JOUER = course normale",
			#oldStart == 1 and oldStart[1][3].Tutorial ~= true
		)
		leave(old)
		advance(0.5)
		check(
			"migration : " .. c[3] .. " : etat termine ecrit, champs conserves, aucune recompense versee ni reprise",
			stored(c[1]).Tutorial.Step == 14
				and stored(c[1]).Tutorial.Species == c[2].Species
				and stored(c[1]).Tutorial.Replays == c[2].Replays
				and (stored(c[1]).Coins or 0) == 7
				and has(flagsOf(c[1]), "CoinGrant") == (c[2].Flags[1] == "CoinGrant")
		)
	end

	-- migration : ancien profil avec progression et sans champ Tutorial = termine
	dsData[PROFILE_STORE]["Player_9102"] = {
		Version = 2,
		Coins = 300,
		Discovered = { "Buffalo", "Zebra" },
		BestDistance = 420,
		Explorations = 6,
		ZoneUnlocked = { "Savanna" },
		Variants = { "Buffalo_Base", "Zebra_Base" },
		HubZones = { "Savanna" },
	}
	local old = join(9102, "Vieux")
	advance(2.5)
	check("tutoriel : ancien profil avec progression = tutoriel termine", tut(old) ~= nil and tut(old).Finished == true)
	check("tutoriel : ancien profil : hub normal, aucune course d'office", #events(old, "RunStarted") == 0)
	fire(RunRemote, old)
	advance(0.3)
	local oldStart = events(old, "RunStarted")
	check("tutoriel : ancien profil : course normale", #oldStart == 1 and oldStart[1][3].Tutorial ~= true)
	leave(old)
	advance(0.5)

	-- profil dont le tutoriel est desactive (mode test) : aucun etat, course normale
	GameConfigModule.Tutorial.Enabled = false
	local free = join(9103, "Libre")
	advance(2.5)
	check("tutoriel desactive : aucune course d'office", #events(free, "RunStarted") == 0)
	fire(RunRemote, free)
	advance(0.3)
	check(
		"tutoriel desactive : course normale",
		#events(free, "RunStarted") == 1 and events(free, "RunStarted")[1][3].Tutorial ~= true
	)
	leave(free)
	advance(0.5)

	check("tutoriel : aucune erreur serveur pendant le scenario", #warnings == warningsBefore)
	GameConfigModule.Pause.Zoo, GameConfigModule.Tutorial.Enabled = savedPause, savedEnabled
end

-- SCENARIO 12 (fin de fichier) : seconde chance EN PIECES (lot 8, D4) : controle serveur, debit unique, limite de 3 revives -------------

do
	local DS = "WildRush_PlayerData_V2"
	local function seed(userId, extra)
		dsData[DS] = dsData[DS] or {}
		local profile = { Version = 2, Coins = 0, BestDistance = 0, ZoneUnlocked = { "Savanna" } }
		for k, v in pairs(extra or {}) do
			profile[k] = v
		end
		dsData[DS]["Player_" .. userId] = profile
	end
	-- avance jusqu'a ce que le joueur ait recu `n` offres (la course est alors gelee sur l'offre) ; renvoie vrai si atteint
	local function untilOffers(p, n, maxSeconds)
		local t = 0
		while #events(p, "ReviveOffer") < n and #events(p, "RunEnded") == 0 and t < maxSeconds do
			fire(Tame, p, true)
			fire(Tame, p, false)
			advance(0.25)
			t += 0.25
		end
		return #events(p, "ReviveOffer") >= n
	end

	-- 1. solde suffisant : debit unique, reapparition, seconde demande ignoree
	seed(9561, { Coins = 2500 })
	local rich = join(9561, "Rich")
	advance(1.5)
	fire(RunRemote, rich)
	advance(2.5)
	check("seconde chance : premiere offre recue", untilOffers(rich, 1, 120))
	local offer = events(rich, "ReviveOffer")[1]
	check(
		"seconde chance : l'offre affiche le prix en pieces (Savane 1 000) et l'achat possible",
		offer ~= nil and offer[3].CoinCost == 1000 and offer[3].CoinAvailable == true
	)
	fire(RunRemote, rich, "ReviveCoins")
	advance(0.2)
	local revived = events(rich, "Revived")
	local hits = events(rich, "CrateHit")
	local before = hits[#hits] and hits[#hits][3].Coins or 2500 -- solde juste avant l'achat (caisses ramassees pendant la course)
	check(
		"seconde chance : reapparition ET debit de 1 000 pieces ensemble",
		#revived == 1
			and revived[1][3].ByCoins == true
			and revived[1][3].Free == false
			and revived[1][3].Coins == before - 1000
	)
	fire(RunRemote, rich, "ReviveCoins")
	advance(0.2)
	check(
		"seconde chance : double message ignore (pas de second debit, pas de seconde reapparition)",
		#events(rich, "Revived") == 1
	)
	-- 2. deuxieme defaite de la meme course : la seconde chance en pieces est deja utilisee (1 par course), meme avec 1 500 pieces
	check("seconde chance : deuxieme offre dans la meme course", untilOffers(rich, 2, 120))
	local offer2 = events(rich, "ReviveOffer")[2]
	check(
		"seconde chance : une seule par course (deuxieme offre : pieces non proposees)",
		offer2 ~= nil and offer2[3].CoinAvailable == false
	)
	fire(RunRemote, rich, "ReviveCoins")
	advance(0.2)
	check("seconde chance : deuxieme achat refuse, rien de debite", #events(rich, "Revived") == 1)
	fire(RunRemote, rich, "DeclineRevive")
	advance(0.5)
	check("seconde chance : refus = fin de course normale", #events(rich, "RunEnded") == 1)

	-- 3. solde insuffisant : rien n'est debite, aucune reapparition
	seed(9562, { Coins = 0 }) -- 0 : apres la fusion lot 7, 999 pieces depassaient le seuil de 1 000 avant la defaite (gain de connexion ou caisses)
	local poor = join(9562, "Poor")
	advance(1.5)
	fire(RunRemote, poor)
	advance(2.5)
	check("solde insuffisant : offre recue (voie Robux)", untilOffers(poor, 1, 120))
	check("solde insuffisant : pieces non proposees", events(poor, "ReviveOffer")[1][3].CoinAvailable == false)
	fire(RunRemote, poor, "ReviveCoins")
	advance(0.2)
	check("solde insuffisant : aucune reapparition, aucun debit", #events(poor, "Revived") == 0)
	local msgs = events(poor, "Message")
	check(
		"solde insuffisant : motif annonce au joueur",
		msgs[#msgs] ~= nil and tostring(msgs[#msgs][3]):find("solde_insuffisant") ~= nil
	)
	fire(RunRemote, poor, "DeclineRevive")
	advance(0.5)

	-- 4. limite de 3 revives par course : 2 credits Robux + 1 seconde chance en pieces, puis plus aucune offre
	seed(9563, { Coins = 5000, Revives = 2 })
	local capped = join(9563, "Capped")
	advance(1.5)
	fire(RunRemote, capped)
	advance(2.5)
	check(
		"limite : les 2 credits sont consommes d'abord, puis offre",
		untilOffers(capped, 1, 240) and #events(capped, "Revived") == 2
	)
	fire(RunRemote, capped, "ReviveCoins")
	advance(0.2)
	local rv = events(capped, "Revived")
	check(
		"limite : la seconde chance en pieces est le 3e revive",
		#rv == 3 and rv[3][3].ByCoins == true and rv[3][3].Coins >= 4000 and rv[3][3].Coins < 5000
	)
	local ended = untilOffers(capped, 2, 240)
	check(
		"limite : 3 revives utilises = plus d'offre, la course se termine",
		ended == false and #events(capped, "RunEnded") == 1
	)
	check("limite : aucun debit supplementaire", #events(capped, "Revived") == 3)
end

-- SCENARIO 13 (fin de fichier) : ouverture des caisses de niveau (lot 6), remote valide, anti double ouverture, sauvegarde ------------

do
	local DS = "WildRush_PlayerData_V2"
	dsData[DS] = dsData[DS] or {}
	-- ancienne sauvegarde : une caisse Rare sans ile (lot 4) et une Legendaire Jungle
	dsData[DS]["Player_9571"] = {
		Version = 2,
		Coins = 100,
		BestDistance = 0,
		ZoneUnlocked = { "Savanna" },
		LevelClaimed = {},
		LevelCrates = { Rare = 1, ["Legendaire@Jungle"] = 1 },
	}
	local OpenCrate, CrateResult = Remotes.OpenCrate, Remotes.CrateResult
	check("caisses : remotes OpenCrate et CrateResult crees", OpenCrate ~= nil and CrateResult ~= nil)
	local function results(p)
		local out = {}
		for _, e in ipairs(rawget(CrateResult, "_fired")) do
			if e[1] == p then
				table.insert(out, e[2])
			end
		end
		return out
	end
	local p = join(9571, "Crates")
	advance(1.5)
	fire(Remotes.ProgressRequest, p)
	advance(0.5)
	local v = lastProgress(p)
	check(
		"caisses : la vue annonce les caisses (ancienne cle comptee sur la Savane) avec leur contenu fixe",
		v ~= nil
			and v.Crates ~= nil
			and #v.Crates == 2
			and v.Crates[1].Island == "Savanna"
			and v.Crates[1].Count == 1
			and v.Crates[1].Coins == 150
			and v.Crates[2].Key == "Legendaire@Jungle"
			and v.Crates[2].Coins > 1000
	)
	local coins0 = v.Coins
	-- arguments hostiles : aucun effet, aucune erreur
	local warnBefore = #warnings
	for _, bad in ipairs({ 5, true, {}, "", "Rare@Atlantis", "Mythique@Jungle", string.rep("x", 300), "Rare@Jungle" }) do
		fire(OpenCrate, p, bad)
	end
	fire(OpenCrate, p)
	advance(1.5)
	check(
		"caisses : arguments hostiles sans erreur ni versement",
		#warnings == warnBefore and lastProgress(p).Coins == coins0
	)
	-- ouverture valide (cle neuve de l'ile de depart : consomme l'ancienne cle)
	fire(OpenCrate, p, "Rare@Savanna")
	advance(0.5)
	local r = results(p)
	local last = r[#r]
	check(
		"caisses : ouverture acceptee, 150 pieces fixes",
		last ~= nil
			and last.Ok == true
			and last.Tier == "Rare"
			and last.Coins == 150
			and lastProgress(p).Coins == coins0 + 150
	)
	local msgs = events(p, "Message")
	check(
		"caisses : message de caisse ouverte",
		(function()
			for _, m in ipairs(msgs) do
				if tostring(m[3]):find("CAISSE Rare", 1, true) then
					return true
				end
			end
			return false
		end)()
	)
	-- anti double ouverture : la meme caisse demandee a nouveau (apres la fenetre de cadence)
	advance(1.2)
	fire(OpenCrate, p, "Rare@Savanna")
	fire(OpenCrate, p, "Rare")
	advance(0.5)
	r = results(p)
	last = r[#r]
	check(
		"caisses : seconde ouverture refusee, aucun versement",
		last ~= nil and last.Ok == false and last.Reason == "aucune_caisse" and lastProgress(p).Coins == coins0 + 150
	)
	-- cadence : plus de 5 demandes dans la seconde, les suivantes sont ignorees sans reponse
	advance(1.2)
	local before = #results(p)
	for _ = 1, 20 do
		fire(OpenCrate, p, "Legendaire@Savanna")
	end
	advance(0.2)
	check("caisses : cadence limitee (5 reponses au plus par seconde)", #results(p) - before == 5)
	-- l'autre caisse (Legendaire Jungle) s'ouvre normalement et la sauvegarde porte les deux ouvertures
	advance(1.2)
	fire(OpenCrate, p, "Legendaire@Jungle")
	advance(0.5)
	r = results(p)
	last = r[#r]
	check(
		"caisses : Legendaire Jungle ouverte (pieces fixes selon l'ile)",
		last.Ok == true
			and last.Coins > 1000
			and lastProgress(p).Coins == coins0 + 150 + last.Coins
			and #lastProgress(p).Crates == 0
	)
	advance(2)
	local stored = dsData[DS]["Player_9571"]
	local left = 0
	for _, n in pairs(stored.LevelCrates or {}) do
		left += n
	end
	check(
		"caisses : la sauvegarde reflete les ouvertures (plus aucune caisse, pieces creditees)",
		left == 0 and stored.Coins == coins0 + 150 + last.Coins
	)
	leave(p)
	advance(1)
	local again = join(9571, "Crates")
	advance(1.5)
	fire(Remotes.ProgressRequest, again)
	advance(0.5)
	check(
		"caisses : a la reconnexion, aucune caisse ressuscitee, pieces conservees",
		#lastProgress(again).Crates == 0 and lastProgress(again).Coins == coins0 + 150 + last.Coins
	)
end

-- SCENARIO FINAL : caisse de niveau pendant un gel du verrou de session (MemoryStore en panne) ------------------------
do
	local DS = "WildRush_PlayerData_V2"
	dsData[DS]["Player_9581"] = {
		Version = 2,
		Coins = 100,
		BestDistance = 0,
		ZoneUnlocked = { "Savanna" },
		LevelClaimed = {},
		LevelCrates = { ["Rare@Savanna"] = 1 },
	}
	local CrateResult = Remotes.CrateResult
	local function lastResult(p)
		local out
		for _, e in ipairs(rawget(CrateResult, "_fired")) do
			if e[1] == p then
				out = e[2]
			end
		end
		return out
	end
	memState.broken = true
	local p = join(9581, "Frozen")
	advance(1.5)
	fire(Remotes.ProgressRequest, p)
	advance(0.5)
	local coins0 = lastProgress(p).Coins
	fire(Remotes.OpenCrate, p, "Rare@Savanna")
	advance(0.5)
	local r = lastResult(p)
	check(
		"caisse gelee : refus credits_paused, aucune piece, caisse conservee",
		r ~= nil
			and r.Ok == false
			and r.Reason == "credits_paused"
			and lastProgress(p).Coins == coins0
			and #lastProgress(p).Crates == 1
	)
	memState.broken = false
	advance(30) -- le garde reprend le verrou (essais avec delai)
	advance(1.2)
	fire(Remotes.OpenCrate, p, "Rare@Savanna")
	advance(0.5)
	r = lastResult(p)
	check(
		"caisse apres reprise du verrou : ouverte, 150 pieces, une seule fois",
		r ~= nil
			and r.Ok == true
			and r.Coins == 150
			and lastProgress(p).Coins == coins0 + 150
			and #lastProgress(p).Crates == 0
	)
	leave(p)
	advance(1)
end

-- SCENARIO 8 : mode test Studio (profil temporaire) ------------------------------------------------------------------

do
	local function last(player, action)
		local all = events(player, action)
		return all[#all] and all[#all][3]
	end
	local function coinsOf(player)
		fire(Remotes.ProgressRequest, player)
		advance(0.4)
		return lastProgress(player).Coins
	end
	local savedPause = GameConfigModule.Pause.Zoo
	GameConfigModule.Pause.Zoo = false

	-- (a) Studio + API refusee : profil temporaire, jouable, jamais ecrit
	local function attempted(userId)
		return dsAttemptKeys["Player_" .. userId] == true or dsAttemptKeys["Zoo_" .. userId] == true
	end
	studioFlag, dsDenied, dsWriteAttempts = true, true, 0
	local s1 = join(7001, "Studiette")
	advance(8) -- 2 essais de lecture (0,5 s) puis profil temporaire
	local loaded = last(s1, "Loaded")
	check(
		"Studio + API refusee : profil temporaire, pas d'echec (SaveFailed=false, Ephemeral=true)",
		loaded ~= nil and loaded.SaveFailed == false and loaded.Ephemeral == true
	)
	fire(Remotes.ZooAction, s1, { action = "view" })
	advance(0.4)
	local v = last(s1, "ZooView")
	check(
		"Studio temporaire : vue du zoo exploitable (Failed=false, Ephemeral=true, menu present)",
		v ~= nil and v.Failed == false and v.Ephemeral == true and type(v.Menu) == "table"
	)
	local c0 = coinsOf(s1)
	fire(Remotes.ZooAction, s1, { action = "calendarReward", day = 1 })
	advance(0.5)
	local r = last(s1, "ZooResult")
	check("Studio temporaire : recompense du calendrier accordee en memoire", r ~= nil and r.Ok == true)
	check("Studio temporaire : pieces creditees en memoire", coinsOf(s1) > c0)
	advance(130) -- sauvegardes automatiques (60 s) et boucle du garde de verrou
	check("Studio temporaire : session toujours connectee (aucune expulsion par le garde)", s1.Parent == Players)
	check("Studio temporaire : aucun UpdateAsync / SetAsync tente en 2 minutes", not attempted(7001))
	leave(s1)
	advance(5)
	check("Studio temporaire : aucune ecriture au depart du joueur (flush)", not attempted(7001))

	-- (b) HORS Studio, meme panne : securite inchangee (profil en echec, credits refuses, rien d'ecrit)
	studioFlag, dsWriteAttempts = false, 0
	local s2 = join(7002, "Serveur")
	advance(60)
	loaded = last(s2, "Loaded")
	check(
		"hors Studio + lecture impossible : profil en echec (SaveFailed=true, Ephemeral=false)",
		loaded ~= nil and loaded.SaveFailed == true and loaded.Ephemeral == false
	)
	fire(Remotes.ZooAction, s2, { action = "calendarReward", day = 1 })
	advance(0.5)
	r = last(s2, "ZooResult")
	check(
		"hors Studio + echec : recompense refusee (save_unavailable)",
		r ~= nil and r.Ok == false and r.Reason == "save_unavailable"
	)
	leave(s2)
	advance(5)
	check("hors Studio + echec : aucune ecriture", not attempted(7002))
	-- IsStudio absent (faux runtime historique) : jamais de mode temporaire
	studioFlag, dsWriteAttempts = nil, 0
	local s3 = join(7003, "Inconnu")
	advance(60)
	loaded = last(s3, "Loaded")
	check("IsStudio indisponible : profil en echec, jamais temporaire", loaded ~= nil and loaded.SaveFailed == true)
	leave(s3)
	advance(5)

	-- (c) Studio AVEC acces API : profil normal (le mode temporaire ne se declenche pas sans echec de lecture)
	studioFlag, dsDenied, dsWriteAttempts = true, false, 0
	local s4 = join(7004, "Normale")
	advance(2)
	loaded = last(s4, "Loaded")
	check(
		"Studio + API disponible : profil normal (Ephemeral=false, SaveFailed=false)",
		loaded ~= nil and loaded.SaveFailed == false and loaded.Ephemeral == false
	)
	leave(s4)
	advance(5)
	check("Studio + API disponible : le profil normal est bien ecrit", attempted(7004))

	-- (d) Interface ZooUI (vrai script client sur faux Instances) : toujours un etat lisible, jamais un cadre vide
	do
		local uiSource = fs.readFile("src/StarterPlayer/StarterPlayerScripts/ZooUI.lua")
		local ZooUI = luau.load(uiSource, { debugName = "ZooUI", environment = withScript(WildRushFolder) })()
		local gui = Inst.new("ScreenGui")
		local remote = Inst.new("RemoteEvent")
		local ui = ZooUI.new(gui, remote, function()
			return 0
		end)
		local function text(name)
			local o = ui.root:FindFirstChild(name, true)
			return o and o.Text or nil
		end
		ui:Open()
		check(
			"ZooUI : ouverture = chargement lisible",
			ui.stateFrame.Visible == true and ui.stateText.Text == "Chargement du zoo…"
		)
		check(
			"ZooUI : onglets et contenu masques pendant le chargement",
			ui.tabBar.Visible == false and ui.content.Visible == false
		)
		check("ZooUI : demande de vue envoyee", #rawget(remote, "_firedServer") >= 1)
		advance(4.5) -- aucune vue : delai de 4 s
		check(
			"ZooUI : sans vue apres 4 s = Zoo indisponible + titre ZOO",
			ui.stateText.Text == "Zoo indisponible : la sauvegarde n’a pas pu être chargée"
				and ui.title.Text == "ZOO"
				and ui.retryButton.Visible == true
		)
		local sent = #rawget(remote, "_firedServer")
		ui:Retry()
		check(
			"ZooUI : Réessayer renvoie une demande et repasse en chargement",
			#rawget(remote, "_firedServer") == sent + 1 and ui.stateText.Text == "Chargement du zoo…"
		)
		ui:OnView({ Failed = true })
		check(
			"ZooUI : vue en echec = Zoo indisponible (pas de rectangle vide)",
			ui.stateFrame.Visible == true and ui.stateText.Text:find("Zoo indisponible", 1, true) ~= nil
		)
		check("ZooUI : fond semi-transparent (pas opaque)", ui.root.BackgroundTransparency >= 0.05)
		check(
			"ZooUI : empilement des enfants au-dessus du fond (ZIndex > racine)",
			ZooUI.zFor(ui.title, ui.root) > ui.root.ZIndex
				and ZooUI.zFor(ui.stateText, ui.root) > ZooUI.zFor(ui.stateFrame, ui.root)
		)
		local good = last(s1, "ZooView") -- vue reelle du serveur (mode test Studio)
		ui:OnView(good)
		check(
			"ZooUI : vue valide = contenu visible, etat masque",
			ui.content.Visible == true and ui.tabBar.Visible == true and ui.stateFrame.Visible == false
		)
		check("ZooUI : mode test Studio = banniere dans le panneau", ui.content:FindFirstChild("Row-1") ~= nil)
		ui:Close()
		check("ZooUI : fermeture", ui.root.Visible == false and text("Title") ~= nil)
	end
	studioFlag = nil
	GameConfigModule.Pause.Zoo = savedPause
end

-- REFONTE A, cause (b) sur le VRAI serveur : un animal sauvage droit devant tue (raison « Animal ») ; pendant les 3 s de
-- protection du depart, le meme contact ne tue pas.
GameConfigModule.Hitbox.AnimalHalfWidth = savedAnimalHalfWidth
do
	local DS = "WildRush_PlayerData_V2"
	dsData[DS] = dsData[DS] or {}
	dsData[DS]["Player_9301"] = { Version = 2, Coins = 0, BestDistance = 0, ZoneUnlocked = { "Savanna" } }
	local joe = join(9301, "Joe")
	advance(1.5)
	local root = joe.Character.HumanoidRootPart
	local TrackM = fakeRequire(ServerScriptService:FindFirstChild("Services"):FindFirstChild("Track"))
	local origLive = TrackM.LiveSegments
	local originX = nil
	TrackM.LiveSegments = function(self)
		if self.Player ~= joe or not originX then
			return origLive(self)
		end
		local pos = root.CFrame.Position
		-- un zebre sauvage colle devant le cavalier, rien d'autre sur la piste
		local spec = { Name = "Zebra", X = pos.X - originX, Z = pos.Z - 1 }
		return { { Animals = { spec }, Obstacles = {}, Crates = {} } }
	end
	fire(RunRemote, joe)
	advance(0.05)
	originX = root.CFrame.Position.X
	advance(1.5)
	check(
		"cause b : contact animal pendant la protection du depart : pas de defaite",
		#events(joe, "ReviveOffer") == 0 and #events(joe, "RunEnded") == 0
	)
	advance(2.5)
	local died = #events(joe, "ReviveOffer") > 0 or #events(joe, "RunEnded") > 0
	check("cause b : apres la protection, percuter un animal sauvage tue", died)
	if #events(joe, "RunEnded") == 0 then
		fire(RunRemote, joe, "DeclineRevive")
		advance(0.5)
	end
	local ended = events(joe, "RunEnded")
	check("cause b : raison de fin = Animal", #ended >= 1 and ended[1][3].Reason == "Animal")
	TrackM.LiveSegments = origLive
end

-- REFONTE A, R30 sur le VRAI serveur : revive juste devant un obstacle (jamais de mort), 40 m derriere l'obstacle mortel,
-- protection de 3 s, deux revives enchaines, limite de 3 par course.
do
	local DS = "WildRush_PlayerData_V2"
	dsData[DS] = dsData[DS] or {}
	dsData[DS]["Player_9302"] = { Version = 2, Coins = 0, BestDistance = 0, ZoneUnlocked = { "Savanna" }, Revives = 5 }
	local kim = join(9302, "Kim")
	advance(1.5)
	local root = kim.Character.HumanoidRootPart
	local TrackM = fakeRequire(ServerScriptService:FindFirstChild("Services"):FindFirstChild("Track"))
	local origLive = TrackM.LiveSegments
	local obstacles = {}
	local active = false
	TrackM.LiveSegments = function(self)
		if self.Player ~= kim or not active then
			return origLive(self)
		end
		return { { Animals = {}, Obstacles = obstacles, Crates = {} } }
	end
	local originX
	-- un rocher droit devant le cavalier (repere piste), a dz studs
	local function rockAhead(dz)
		local pos = root.CFrame.Position
		local o = { X = pos.X - originX, Z = pos.Z - dz, W = 6, D = 5, H = 12, Kind = "Rock" }
		table.insert(obstacles, o)
		return o
	end
	fire(RunRemote, kim)
	advance(0.05)
	originX = root.CFrame.Position.X
	active = true
	-- R11 : 3 premieres secondes : aucune collision mortelle (zone de depart degagee)
	advance(0.5)
	local startRock = rockAhead(1)
	advance(1)
	check(
		"depart : obstacle percute pendant les 3 premieres secondes : pas de mort",
		#events(kim, "Revived") == 0 and #events(kim, "RunEnded") == 0 and #events(kim, "ReviveOffer") == 0
	)
	check("depart : l'obstacle s'efface (zone degagee)", startRock.Destroyed == true)
	advance(2.2) -- fin de la protection du depart
	local killer = rockAhead(1)
	for _ = 1, 30 do
		advance(1 / 60)
		if #events(kim, "Revived") > 0 then
			break
		end
	end
	advance(1 / 60) -- pose du cavalier appliquee au pas suivant
	local rv = events(kim, "Revived")
	check("R30 : choc -> revive (credit)", #rv == 1 and #events(kim, "RunEnded") == 0)
	check("R30 : protection annoncee (3 s)", #rv == 1 and rv[1][3].Protect == 3)
	local back = root.CFrame.Position.Z - killer.Z
	check("R30 : reapparition >= 40 m derriere l'obstacle mortel (" .. string.format("%.1f", back) .. ")", back >= 39.5)
	check("R30 : l'obstacle mortel est degage (60 m)", killer.Destroyed == true)
	advance(0.2)
	-- revive juste devant un obstacle : pendant la protection, le contact ne tue jamais
	rockAhead(1)
	advance(1)
	check("R30 : obstacle touche pendant la protection : pas de mort", #events(kim, "Revived") == 1)
	check(
		"R30 : ni offre ni fin pendant la protection",
		#events(kim, "RunEnded") == 0 and #events(kim, "ReviveOffer") == 0
	)
	advance(2.5)
	-- deuxieme revive enchaine
	rockAhead(1)
	advance(0.2)
	check("R30 : deux revives enchaines", #events(kim, "Revived") == 2 and #events(kim, "RunEnded") == 0)
	advance(3.5)
	rockAhead(1)
	advance(0.2)
	check("R30 : troisieme revive", #events(kim, "Revived") == 3)
	advance(3.5)
	rockAhead(1)
	advance(0.5)
	check("R30 : limite de 3 revives par course", #events(kim, "Revived") == 3)
	check("R30 : au-dela, la course se termine", #events(kim, "RunEnded") == 1)
	active = false
	TrackM.LiveSegments = origLive
end

for _, fn in ipairs(closeFns) do
	task.spawn(fn)
end
advance(3)

print(string.format("runtime : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
