--!nocheck
-- Émulateur d'exécution Roblox pour Lune : cœur (ordonnanceur, instances STRICTES validées par le dump officiel, signaux,
-- environnement des scripts, require). Les services, la réplication / le streaming et le terrain sont dans les modules voisins.
-- Principe : tout accès à un membre absent du dump échoue comme dans Roblox (« X is not a valid member of Classe "Chemin" »),
-- toute valeur du mauvais type est refusée, toute erreur de thread est enregistrée (script, heure, pile). Voir docs/EXECUTION-REELLE.md.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local ROOT = if fs.isDir("src") then "." else "jeu-ski"
local API = serde.decode("json", fs.readFile(ROOT .. "/tools/api/roblox-api.json"))

local E = { API = API, ROOT = ROOT, roblox = roblox }
local Vector3, CFrame, Color3, UDim2, UDim, Vector2 = roblox.Vector3, roblox.CFrame, roblox.Color3, roblox.UDim2, roblox.UDim, roblox.Vector2
local realTypeof = typeof

----------------------------------------------------------------------------------------------------------------------
-- Classes (dump)
----------------------------------------------------------------------------------------------------------------------
local classCache = {}
local function classInfo(name: string)
	local ci = classCache[name]
	if ci ~= nil then
		return ci or nil
	end
	local c = API.classes[name]
	if not c then
		classCache[name] = false
		return nil
	end
	local chain, cur = {}, name
	while cur and API.classes[cur] do
		table.insert(chain, cur)
		cur = API.classes[cur].s
	end
	ci = { name = name, chain = chain, isA = {}, members = {}, owner = {}, defaults = {}, impl = {}, tags = {} }
	for i = #chain, 1, -1 do
		ci.isA[chain[i]] = true
		for n, m in API.classes[chain[i]].m do
			ci.members[n] = m
			ci.owner[n] = chain[i]
		end
	end
	for _, t in c.t or {} do
		ci.tags[t] = true
	end
	classCache[name] = ci
	return ci
end
E.classInfo = classInfo

----------------------------------------------------------------------------------------------------------------------
-- Monde : ordonnanceur à temps virtuel
----------------------------------------------------------------------------------------------------------------------
local World = {}
World.__index = World
E.World = World

local Inst = {} -- métatable des instances
E.Inst = Inst
local function isInst(v): boolean
	return type(v) == "table" and getmetatable(v) == Inst
end
E.isInst = isInst

local function fullName(inst): string
	local parts = {}
	local cur = inst
	while cur do
		local n = rawget(cur, "_p").Name
		if rawget(cur, "_c") == "DataModel" then
			break
		end
		table.insert(parts, 1, n)
		cur = rawget(cur, "_par")
	end
	return table.concat(parts, ".")
end
E.fullName = fullName

function E.newWorld(opts)
	opts = opts or {}
	local w = setmetatable({
		opts = opts,
		now = 0,
		dt = opts.dt or 1 / 30,
		frame = 0,
		heap = {},
		seq = 0,
		deferred = {},
		threads = setmetatable({}, { __mode = "k" }), -- co -> { peer, script }
		errors = {}, -- { t, peer, script, msg, trace }
		warnings = {}, -- warn() et avertissements moteur
		prints = {},
		unimplemented = {},
		notes = {}, -- constats de l'émulateur (hors erreurs) : clé -> { n, exemple }
		peers = {},
		nextId = 0,
		cpu = 0, -- secondes réelles consommées par les scripts
		longResumes = {},
		signalBehavior = opts.signalBehavior or "Immediate",
		epoch = opts.epoch or 1766500000,
		verbose = opts.verbose,
	}, World)
	return w
end

function World:note(key: string, example: string?)
	local n = self.notes[key]
	if not n then
		n = { n = 0, example = example }
		self.notes[key] = n
	end
	n.n += 1
end

-- Tas binaire (t, seq)
local function heapPush(h, e)
	local i = #h + 1
	h[i] = e
	while i > 1 do
		local p = i // 2
		local a, b = h[p], h[i]
		if a.t < b.t or (a.t == b.t and a.seq < b.seq) then
			break
		end
		h[p], h[i] = b, a
		i = p
	end
end
local function heapPop(h)
	local n = #h
	local top = h[1]
	h[1] = h[n]
	h[n] = nil
	n -= 1
	local i = 1
	while true do
		local l, r, s = i * 2, i * 2 + 1, i
		if l <= n and (h[l].t < h[s].t or (h[l].t == h[s].t and h[l].seq < h[s].seq)) then
			s = l
		end
		if r <= n and (h[r].t < h[s].t or (h[r].t == h[s].t and h[r].seq < h[s].seq)) then
			s = r
		end
		if s == i then
			break
		end
		h[i], h[s] = h[s], h[i]
		i = s
	end
	return top
end

function World:current()
	local co = coroutine.running()
	return self.threads[co]
end

function World:logError(info, msg, trace)
	local e = { t = self.now, peer = info and info.peer and info.peer.name or "?", script = info and info.script and fullName(info.script) or "?", msg = tostring(msg), trace = trace }
	table.insert(self.errors, e)
	if self.verbose then
		print(("[%.2f][%s] ERREUR %s : %s"):format(e.t, e.peer, e.script, e.msg))
	end
end

local clock = os.clock
function World:resume(co, ...)
	if coroutine.status(co) ~= "suspended" then
		return
	end
	local t0 = clock()
	local prev = self.resumeStart
	self.resumeStart = t0
	local ok, err = coroutine.resume(co, ...)
	local spent = clock() - t0
	self.resumeStart = prev
	if prev == nil then
		self.cpu += spent
		if spent > (self.opts.longResume or 1.0) then
			local info = self.threads[co]
			table.insert(self.longResumes, { t = self.now, seconds = spent, script = info and info.script and fullName(info.script) or "?", peer = info and info.peer and info.peer.name or "?" })
		end
	end
	if not ok then
		self:logError(self.threads[co], err, debug.traceback(co))
	end
end

function World:newThread(f, info)
	local co = if type(f) == "thread" then f else coroutine.create(f)
	if not self.threads[co] then
		self.threads[co] = info or self:current() or {}
	end
	return co
end

function World:spawn(f, ...)
	local co = self:newThread(f)
	self:resume(co, ...)
	return co
end

function World:schedule(t: number, co, ...)
	self.seq += 1
	heapPush(self.heap, { t = t, seq = self.seq, co = co, args = table.pack(...) })
end

function World:defer(f, ...)
	local co = self:newThread(f)
	table.insert(self.deferred, { co = co, args = table.pack(...) })
	return co
end

function World:flushDeferred()
	local guard = 0
	while #self.deferred > 0 do
		guard += 1
		if guard > 200 then
			self:note("file différée : plus de 200 tours dans une image (réentrance)")
			break
		end
		local batch = self.deferred
		self.deferred = {}
		for _, d in batch do
			if not d.cancelled then
				self:resume(d.co, table.unpack(d.args, 1, d.args.n))
			end
		end
	end
end

-- Bibliothèque task (commune aux deux côtés ; le thread porte son contexte).
function E.makeTask(w)
	local task = {}
	local cancelled = setmetatable({}, { __mode = "k" })
	w.cancelled = cancelled
	function task.spawn(f, ...)
		if type(f) ~= "function" and type(f) ~= "thread" then
			error("invalid argument #1 to 'spawn' (function or thread expected)", 2)
		end
		return w:spawn(f, ...)
	end
	function task.defer(f, ...)
		if type(f) ~= "function" and type(f) ~= "thread" then
			error("invalid argument #1 to 'defer' (function or thread expected)", 2)
		end
		return w:defer(f, ...)
	end
	function task.delay(s, f, ...)
		if type(f) ~= "function" and type(f) ~= "thread" then
			error("invalid argument #2 to 'delay' (function or thread expected)", 2)
		end
		local co = w:newThread(f)
		w:schedule(w.now + math.max(tonumber(s) or 0, 0), co, ...)
		return co
	end
	function task.wait(s)
		local co = coroutine.running()
		if not coroutine.isyieldable() then
			error("attempt to yield across metamethod/C-call boundary", 2)
		end
		local start = w.now
		-- une attente dure au moins une image (comme dans Roblox)
		w:schedule(w.now + math.max(tonumber(s) or 0, w.dt * 0.999), co)
		w.threads[co] = w.threads[co] or {}
		coroutine.yield()
		return w.now - start
	end
	function task.cancel(co)
		cancelled[co] = true
		if coroutine.status(co) == "suspended" then
			pcall(coroutine.close, co)
		end
	end
	function task.synchronize() end
	function task.desynchronize() end
	return task
end

function World:runDue()
	local h = self.heap
	local guard = 0
	while #h > 0 and h[1].t <= self.now + 1e-9 do
		local e = heapPop(h)
		if not self.cancelled[e.co] then
			self:resume(e.co, table.unpack(e.args, 1, e.args.n))
		end
		guard += 1
		if guard > 2000000 then
			error("ordonnanceur : trop de reprises dans une image")
		end
	end
end

-- Une image : minuteries, signaux d'image de chaque côté, réplication, file différée.
function World:step()
	self.frame += 1
	self.now += self.dt
	self:runDue()
	for _, peer in self.peers do
		if peer.active then
			peer:frame(self.dt)
		end
	end
	if self.afterFrame then
		self.afterFrame(self.dt)
	end
	self:flushDeferred()
end

function World:run(seconds: number)
	local target = self.now + seconds
	while self.now < target - 1e-9 do
		self:step()
	end
end

function World:runUntil(cond: () -> boolean, maxSeconds: number): boolean
	local target = self.now + maxSeconds
	while self.now < target do
		if cond() then
			return true
		end
		self:step()
	end
	return cond()
end

-- Saut d'horloge : avance de `seconds` en temps virtuel SANS simuler chaque image (heures, jours, semaines). Le temps avance par
-- pas de `step` secondes (défaut : seconds / 240, jamais moins d'une image). À chaque pas : les minuteries dues sont exécutées
-- (un thread qui se rendort n'est repris qu'au pas suivant), puis UNE image ordinaire est jouée de chaque côté (dt habituel :
-- aucun gestionnaire d'image ne reçoit un dt géant). os.time, os.date, os.clock, tick, time, DateTime.now et
-- workspace:GetServerTimeNow lisent tous `now` : ils restent cohérents entre eux pendant et après le saut.
-- Limite : une boucle « task.wait(5) » tourne une fois par pas, pas une fois toutes les 5 s ; un cumul de dt d'images sous-compte
-- le temps sauté. Tout ce qui se décide sur l'horloge (minuit UTC, lundi, fin de saison, expiration) est exact.
function World:jump(seconds: number, step: number?)
	local target = self.now + seconds
	local stride = math.max(step or seconds / 240, self.dt)
	self.jumped = (self.jumped or 0) + seconds
	while self.now < target - 1e-9 do
		self.frame += 1
		self.now = math.min(target, self.now + stride)
		self:runDue()
		for _, peer in self.peers do
			if peer.active then
				peer:frame(self.dt)
			end
		end
		if self.afterFrame then
			self.afterFrame(self.dt)
		end
		self:flushDeferred()
	end
end

----------------------------------------------------------------------------------------------------------------------
-- Signaux
----------------------------------------------------------------------------------------------------------------------
local Signal = {}
Signal.__index = Signal
E.Signal = Signal
local Connection = {}
Connection.__index = function(self, k)
	if k == "Connected" then
		return rawget(self, "_h").on
	end
	return Connection[k]
end
-- Coupe une connexion et tient le compteur des connexions vivantes de son côté (sonde de fuites : tools/emu/perf.luau).
local function cutHandler(h)
	if h.on then
		h.on = false
		local peer = h.info and h.info.peer
		if peer then
			peer.connLive = (peer.connLive or 0) - 1
			if h.key and peer.connBy then
				peer.connBy[h.key] = (peer.connBy[h.key] or 1) - 1
			end
		end
	end
end
E.cutHandler = cutHandler
function Connection.Disconnect(self)
	cutHandler(rawget(self, "_h"))
end
Connection.disconnect = Connection.Disconnect

function E.newSignal(w, name: string?)
	return setmetatable({ _w = w, _handlers = {}, _name = name or "Signal", _emuType = "RBXScriptSignal" }, Signal)
end
function Signal:Connect(fn)
	if type(fn) ~= "function" then
		error("Attempt to connect failed: Passed value is not a function", 2)
	end
	local info = self._w:current()
	local h = { fn = fn, on = true, info = info }
	if info and info.peer then
		info.peer.connLive = (info.peer.connLive or 0) + 1
		info.peer.connMade = (info.peer.connMade or 0) + 1
		-- par signal et par script (sonde : localise les connexions jamais coupées)
		local by = info.peer.connBy
		if not by then
			by = {}
			info.peer.connBy = by
		end
		h.key = (if info.script then fullName(info.script) else "?") .. " : " .. tostring(self._name)
		by[h.key] = (by[h.key] or 0) + 1
	end
	table.insert(self._handlers, h)
	if self._onConnect then
		self._onConnect(self)
	end
	return setmetatable({ _h = h, _emuType = "RBXScriptConnection" }, Connection)
end
Signal.connect = Signal.Connect
Signal.ConnectParallel = Signal.Connect
function Signal:Once(fn)
	local c
	c = self:Connect(function(...)
		c:Disconnect()
		fn(...)
	end)
	return c
end
function Signal:Wait()
	local co = coroutine.running()
	local w = self._w
	local c
	c = self:Connect(function(...)
		c:Disconnect()
		w:resume(co, ...)
	end)
	return coroutine.yield()
end
Signal.wait = Signal.Wait
function Signal:_fire(...)
	local hs = self._handlers
	local n = #hs
	if n == 0 then
		return
	end
	local w = self._w
	-- purge paresseuse des connexions coupées
	local live = 0
	for i = 1, n do
		if hs[i].on then
			live += 1
		end
	end
	if live < n then
		local kept = {}
		for i = 1, n do
			if hs[i].on then
				table.insert(kept, hs[i])
			end
		end
		self._handlers = kept
		hs = kept
		n = #kept
	end
	local snapshot = if n == 1 then hs else table.clone(hs)
	for i = 1, n do
		local h = snapshot[i]
		if h.on then
			local co = coroutine.create(h.fn)
			w.threads[co] = h.info or {}
			if w.signalBehavior == "Deferred" then
				table.insert(w.deferred, { co = co, args = table.pack(...) })
			else
				w:resume(co, ...)
			end
		end
	end
end
function Signal:_count(): number
	local n = 0
	for _, h in self._handlers do
		if h.on then
			n += 1
		end
	end
	return n
end

----------------------------------------------------------------------------------------------------------------------
-- typeof et types de données absents de Lune
----------------------------------------------------------------------------------------------------------------------
local function emuTypeof(v)
	if type(v) == "table" then
		local mt = getmetatable(v)
		if mt == Inst then
			return "Instance"
		end
		local t = rawget(v, "_emuType")
		if t then
			return t
		end
		return "table"
	end
	return realTypeof(v)
end
E.typeof = emuTypeof

local function simpleType(name: string, fields)
	local mt = {}
	mt.__index = mt
	mt.__newindex = function(self, k, v)
		if fields[k] == nil then
			error(("%s is not a valid member of %s"):format(tostring(k), name), 2)
		end
		rawset(self, k, v)
	end
	return function(init)
		local o = { _emuType = name }
		for k, v in fields do
			if v ~= E.NIL then
				o[k] = v
			end
		end
		for k, v in init or {} do
			o[k] = v
		end
		return setmetatable(o, mt), mt
	end
end
E.NIL = {}

local Enum = roblox.Enum
-- Enum strict : validé par le dump ; un item absent de la base de Lune mais présent dans le dump est synthétisé.
local synthItems = {}
local EnumProxy = setmetatable({}, {
	__index = function(_, enumName)
		local def = API.enums[enumName]
		if not def then
			error(('%s is not a valid member of "Enum"'):format(tostring(enumName)), 2)
		end
		local okE, real = pcall(function()
			return Enum[enumName]
		end)
		local proxy = setmetatable({ _emuType = "Enum", _name = enumName }, {
			__index = function(self, itemName)
				if itemName == "GetEnumItems" then
					return function()
						local out = {}
						for n in def do
							table.insert(out, self[n])
						end
						return out
					end
				end
				if def[itemName] == nil and not (enumName == "KeyCode" and itemName == "Unknown") then -- valeur 0, absente du dump
					error(('%s is not a valid member of "Enum.%s"'):format(tostring(itemName), enumName), 2)
				end
				if okE then
					local okI, item = pcall(function()
						return real[itemName]
					end)
					if okI then
						return item
					end
				end
				local key = enumName .. "." .. itemName
				local s = synthItems[key]
				if not s then
					s = setmetatable({ _emuType = "EnumItem", Name = itemName, Value = if def[itemName] then def[itemName].v else 0, EnumType = self }, {
						__tostring = function()
							return "Enum." .. key
						end,
					})
					synthItems[key] = s
				end
				return s
			end,
			__tostring = function()
				return "Enum." .. enumName
			end,
		})
		rawset(_, enumName, proxy)
		return proxy
	end,
})
E.Enum = EnumProxy
local function enumTypeName(item): string?
	if realTypeof(item) == "EnumItem" then
		return (string.gsub(tostring(item.EnumType), "^Enum%.", ""))
	elseif type(item) == "table" and rawget(item, "_emuType") == "EnumItem" then
		return item.EnumType._name
	end
	return nil
end
E.enumTypeName = enumTypeName

----------------------------------------------------------------------------------------------------------------------
-- Valeurs par défaut (dump) et contrôle de type des propriétés
----------------------------------------------------------------------------------------------------------------------
local function nums(s): { number }
	local out = {}
	for x in string.gmatch(tostring(s), "[%-%+%w%.]+") do
		local n = tonumber(x)
		if n == nil and (x == "inf" or x == "INF") then
			n = math.huge
		elseif n == nil and x == "-inf" then
			n = -math.huge
		end
		if n then
			table.insert(out, n)
		end
	end
	return out
end

-- Valeurs par défaut des services (documentation Roblox), absentes du dump.
local LUNE_PROBE = {}
local SERVICE_DEFAULTS = {
	Workspace = {
		FallenPartsDestroyHeight = -500,
		Gravity = 196.2,
		StreamingEnabled = false,
		StreamingMinRadius = 64,
		StreamingTargetRadius = 1024,
		AirDensity = 0.0012,
		GlobalWind = roblox.Vector3.new(0, 0, 0),
		AllowThirdPartySales = false,
	},
	Players = { RespawnTime = 5, CharacterAutoLoads = true, MaxPlayers = 50, PreferredPlayers = 50, BubbleChat = false, ClassicChat = true },
	Lighting = {
		Ambient = roblox.Color3.fromRGB(70, 70, 70),
		OutdoorAmbient = roblox.Color3.fromRGB(70, 70, 70),
		Brightness = 3,
		ClockTime = 14,
		TimeOfDay = "14:00:00",
		GeographicLatitude = 0,
		FogEnd = 100000,
		FogStart = 0,
		FogColor = roblox.Color3.fromRGB(192, 192, 192),
		ExposureCompensation = 0,
		GlobalShadows = true,
		EnvironmentDiffuseScale = 1,
		EnvironmentSpecularScale = 1,
		ShadowSoftness = 0.2,
		ColorShift_Top = roblox.Color3.new(0, 0, 0),
		ColorShift_Bottom = roblox.Color3.new(0, 0, 0),
	},
	SoundService = { DistanceFactor = 3.33, DopplerScale = 1, RolloffScale = 1, RespectFilteringEnabled = false },
	StarterPlayer = {
		CameraMaxZoomDistance = 128,
		CameraMinZoomDistance = 0.5,
		CharacterWalkSpeed = 16,
		CharacterJumpPower = 50,
		CharacterJumpHeight = 7.2,
		CharacterUseJumpPower = true,
		CharacterMaxSlopeAngle = 89,
		AutoJumpEnabled = true,
		NameDisplayDistance = 100,
		HealthDisplayDistance = 100,
		LoadCharacterAppearance = true,
	},
	StarterGui = { ShowDevelopmentGui = true, ResetPlayerGuiOnSpawn = true },
	GuiService = { MenuIsOpen = false, AutoSelectGuiEnabled = true, GuiNavigationEnabled = true, TouchControlsEnabled = true, ReducedMotionEnabled = false, PreferredTransparency = 1 },
	UserInputService = { MouseIconEnabled = true, MouseDeltaSensitivity = 1, ModalEnabled = false },
	RunService = {},
}

local function parseDefault(m)
	local d, v, cat = m.d, m.v, m.c
	if d == nil then
		if cat == "Primitive" then
			if v == "bool" then
				return false
			elseif v == "string" then
				return ""
			end
			return 0
		end
		return nil
	end
	if cat == "Class" then
		return nil
	elseif cat == "Enum" then
		local ok, item = pcall(function()
			return EnumProxy[v][d]
		end)
		return if ok then item else nil
	elseif v == "bool" then
		return d == "true" or d == true
	elseif v == "string" or v == "ContentId" or v == "Content" or v == "ProtectedString" or v == "BinaryString" then
		return if type(d) == "string" then d else ""
	elseif v == "int" or v == "int64" or v == "float" or v == "double" then
		return tonumber(d) or (d == "inf" and math.huge) or (d == "-inf" and -math.huge) or 0
	end
	local n = nums(d)
	if v == "Vector3" then
		return Vector3.new(n[1] or 0, n[2] or 0, n[3] or 0)
	elseif v == "Vector2" then
		return Vector2.new(n[1] or 0, n[2] or 0)
	elseif v == "Color3" then
		return Color3.new(n[1] or 0, n[2] or 0, n[3] or 0)
	elseif v == "CFrame" then
		if #n >= 12 then
			return CFrame.new(table.unpack(n, 1, 12))
		end
		return CFrame.new(n[1] or 0, n[2] or 0, n[3] or 0)
	elseif v == "UDim" then
		return UDim.new(n[1] or 0, n[2] or 0)
	elseif v == "UDim2" then
		return UDim2.new(n[1] or 0, n[2] or 0, n[3] or 0, n[4] or 0)
	elseif v == "BrickColor" then
		local ok, bc = pcall(roblox.BrickColor.new, d)
		return if ok then bc else roblox.BrickColor.new("Medium stone grey")
	elseif v == "Rect" then
		return roblox.Rect.new(n[1] or 0, n[2] or 0, n[3] or 0, n[4] or 0)
	elseif v == "NumberRange" then
		return roblox.NumberRange.new(n[1] or 0, n[2] or n[1] or 0)
	elseif v == "NumberSequence" then
		return roblox.NumberSequence.new(n[2] or 0, n[#n - 1] or n[2] or 0)
	elseif v == "ColorSequence" then
		return roblox.ColorSequence.new(Color3.new(n[2] or 1, n[3] or 1, n[4] or 1))
	elseif v == "Font" then
		local ok, f = pcall(function()
			return roblox.Font.new("rbxasset://fonts/families/SourceSansPro.json")
		end)
		return if ok then f else nil
	end
	return nil
end

local TYPEOF_OK = {
	Vector3 = true,
	Vector2 = true,
	CFrame = true,
	Color3 = true,
	UDim = true,
	UDim2 = true,
	BrickColor = true,
	Rect = true,
	NumberRange = true,
	NumberSequence = true,
	ColorSequence = true,
	Font = true,
	Faces = true,
	Axes = true,
	Ray = true,
	Region3 = true,
	Vector3int16 = true,
	Vector2int16 = true,
}

local function describe(v): string
	local t = emuTypeof(v)
	if t == "Instance" then
		return rawget(v, "_c")
	end
	return t
end

-- Retourne la valeur convertie ou lève l'erreur Roblox correspondante.
local function coerce(inst, k: string, m, v)
	local vt, cat = m.v, m.c
	if cat == "Primitive" then
		if vt == "bool" then
			if type(v) ~= "boolean" then
				error(("invalid argument #3 (boolean expected, got %s)"):format(describe(v)), 3)
			end
		elseif vt == "string" then
			if type(v) == "number" then
				return tostring(v)
			elseif type(v) ~= "string" then
				error(("invalid argument #3 (string expected, got %s)"):format(describe(v)), 3)
			end
		else
			if type(v) ~= "number" then
				error(("invalid argument #3 (number expected, got %s)"):format(describe(v)), 3)
			end
			if v ~= v then
				rawget(inst, "_peer").world:note(("NaN écrit dans %s.%s"):format(rawget(inst, "_c"), k), fullName(inst))
			end
		end
		return v
	elseif cat == "Enum" then
		local et = enumTypeName(v)
		if et then
			if et ~= vt then
				error(("invalid argument #3 (Enum.%s expected, got Enum.%s)"):format(vt, et), 3)
			end
			return v
		elseif type(v) == "string" or type(v) == "number" then
			local def = API.enums[vt]
			for name, item in def do
				if name == v or item.v == v then
					return EnumProxy[vt][name]
				end
			end
			error(('Invalid value "%s" for enum %s'):format(tostring(v), vt), 3)
		end
		error(("invalid argument #3 (Enum.%s expected, got %s)"):format(vt, describe(v)), 3)
	elseif cat == "Class" then
		if v == nil then
			return nil
		end
		if not isInst(v) then
			error(("invalid argument #3 (Instance expected, got %s)"):format(describe(v)), 3)
		end
		if vt ~= "Instance" and not rawget(v, "_ci").isA[vt] then
			error(("invalid argument #3 (%s expected, got %s)"):format(vt, rawget(v, "_c")), 3)
		end
		return v
	elseif TYPEOF_OK[vt] then
		if realTypeof(v) ~= vt then
			error(("invalid argument #3 (%s expected, got %s)"):format(vt, describe(v)), 3)
		end
		return v
	elseif vt == "ContentId" or vt == "Content" then
		if type(v) ~= "string" and realTypeof(v) ~= "Content" then
			error(("invalid argument #3 (string expected, got %s)"):format(describe(v)), 3)
		end
		return v
	elseif vt == "PhysicalProperties" then
		return v
	end
	return v -- types exotiques : non contrôlés
end
E.coerce = coerce

----------------------------------------------------------------------------------------------------------------------
-- Instances
----------------------------------------------------------------------------------------------------------------------
E.GET = {} -- [prop] = function(inst) -> valeur, traité  (propriétés calculées)
E.SET = {} -- [prop] = function(inst, v) -> traité
E.IMPL = {} -- [classe][méthode] = function(self, ...)
E.AFTER_NEW = {} -- [classe] = function(inst)

local function invalidMember(inst, k)
	error(('%s is not a valid member of %s "%s"'):format(tostring(k), rawget(inst, "_c"), fullName(inst)), 3)
end

local function resolveImpl(ci, name)
	local f = ci.impl[name]
	if f ~= nil then
		return f or nil
	end
	for _, cls in ci.chain do
		local t = E.IMPL[cls]
		if t and t[name] then
			ci.impl[name] = t[name]
			return t[name]
		end
	end
	ci.impl[name] = false
	return nil
end

local function securityOk(sec, write: boolean): boolean
	if type(sec) == "table" then
		sec = sec[if write then 2 else 1]
	end
	return sec == "None" or sec == nil
end

Inst.__index = function(self, k)
	if k == "Parent" then
		return rawget(self, "_par")
	end
	local p = rawget(self, "_p")
	local v = p[k]
	if v ~= nil then
		return v
	end
	local ci = rawget(self, "_ci")
	local m = ci.members[k]
	if m then
		local kind = m.k
		if kind == "F" then
			local f = resolveImpl(ci, k)
			if f then
				return f
			end
			local w = rawget(self, "_peer").world
			if not securityOk(m.s, false) then
				error(("The current thread cannot call '%s' (lacking capability %s)"):format(k, tostring(m.s)), 2)
			end
			local key = ci.owner[k] .. ":" .. k
			return function(...)
				w.unimplemented[key] = (w.unimplemented[key] or 0) + 1
				if m.t and table.find(m.t, "Yields") then
					w.task.wait()
				end
				return nil
			end
		elseif kind == "E" then
			local sigs = rawget(self, "_sig")
			local s = sigs[k]
			if not s then
				s = E.newSignal(rawget(self, "_peer").world, k)
				sigs[k] = s
				local hook = E.SIGNAL_HOOK and E.SIGNAL_HOOK[k]
				if hook then
					hook(self, s)
				end
			end
			return s
		elseif kind == "P" then
			if not securityOk(m.s, false) then
				error(("The current thread cannot access '%s.%s' (lacking capability %s)"):format(rawget(self, "_c"), k, tostring(m.s[1])), 2)
			end
			local g = E.GET[k]
			if g then
				local val, handled = g(self)
				if handled then
					return val
				end
			end
			local d = ci.defaults[k]
			if d == nil then
				-- Le dump ne donne aucune valeur par défaut pour les services (classes non créables) : table tenue à la main.
				local sd = SERVICE_DEFAULTS[rawget(self, "_c")]
				if sd and sd[k] ~= nil then
					ci.defaults[k] = sd[k]
					return sd[k]
				end
				if m.d == "__api_dump_class_not_creatable__" then
					-- Membre hérité d'une classe abstraite (BasePart, GuiObject…) : le dump est muet, la base de réflexion de Lune
					-- (rbx-dom) donne la vraie valeur par défaut de la classe concrète (CanCollide = true, Visible = true…).
					local cls = rawget(self, "_c")
					local probe = LUNE_PROBE[cls]
					if probe == nil then
						local okNew, inst = pcall(roblox.Instance.new, cls)
						probe = if okNew then inst else false
						LUNE_PROBE[cls] = probe
					end
					if probe then
						local okGet, val = pcall(function()
							return probe[k]
						end)
						if okGet and val ~= nil then
							ci.defaults[k] = val
							return val
						end
					end
				end
				if m.d == "__api_dump_class_not_creatable__" then
					rawget(self, "_peer").world:note("propriété de service lue sans valeur par défaut connue (dump muet, valeur neutre renvoyée)", rawget(self, "_c") .. "." .. tostring(k))
				end
				d = parseDefault(m)
				ci.defaults[k] = if d == nil then E.NIL else d
			elseif d == E.NIL then
				d = nil
			end
			return d
		else
			error(("%s is a callback member of %s; you can only set the callback value, get is not available"):format(k, rawget(self, "_c")), 2)
		end
	end
	if k == "ClassName" then
		return rawget(self, "_c")
	end
	local ch = rawget(self, "_ch")
	for i = 1, #ch do
		local c = ch[i]
		if rawget(c, "_p").Name == k then
			return c
		end
	end
	invalidMember(self, k)
	return nil
end

local function fireChanged(self, k)
	local sigs = rawget(self, "_sig")
	local s = sigs["__prop_" .. k]
	if s then
		s:_fire()
	end
	s = sigs.Changed
	if s then
		s:_fire(k)
	end
	local peer = rawget(self, "_peer")
	if peer.onProp then
		peer.onProp(self, k)
	end
end
E.fireChanged = fireChanged

Inst.__newindex = function(self, k, v)
	local ci = rawget(self, "_ci")
	local m = ci.members[k]
	if not m then
		invalidMember(self, k)
	end
	if m.k == "C" then
		rawget(self, "_cb")[k] = v
		local hook = E.CALLBACK_HOOK and E.CALLBACK_HOOK[k]
		if hook then
			hook(self, v)
		end
		return
	elseif m.k ~= "P" then
		error(('%s is not a valid member of %s "%s"'):format(tostring(k), rawget(self, "_c"), fullName(self)), 2)
	end
	if m.t and table.find(m.t, "ReadOnly") then
		error(("Unable to assign property %s. Property is read only"):format(k), 2)
	end
	if not E.trusted and not securityOk(m.s, true) then
		error(("The current thread cannot write '%s.%s' (lacking capability %s)"):format(rawget(self, "_c"), k, tostring(m.s[2])), 2)
	end
	if k == "Parent" then
		E.setParent(self, v, 2)
		return
	end
	v = coerce(self, k, m, v)
	local s = E.SET[k]
	if s and s(self, v) then
		return
	end
	local p = rawget(self, "_p")
	if p[k] == v then
		return
	end
	p[k] = v
	fireChanged(self, k)
end
Inst.__tostring = function(self)
	return rawget(self, "_p").Name
end

function E.rawNew(peer, className: string)
	local ci = classInfo(className)
	if not ci then
		error(('Unable to create an Instance of type "%s"'):format(tostring(className)), 3)
	end
	local w = peer.world
	w.nextId += 1
	local inst = setmetatable({ _ci = ci, _c = className, _p = { Name = className }, _ch = {}, _sig = {}, _cb = {}, _peer = peer, _id = w.nextId }, Inst)
	peer.count += 1
	peer.made = (peer.made or 0) + 1 -- total créé (sonde : rotation d'instances par minute)
	-- Registre FAIBLE des instances de ce côté : ce qui y reste hors arbre et non détruit est encore référencé par un script
	-- (le ramasse-miettes aurait sinon libéré l'objet) : c'est la définition d'une fuite d'instances. `_by` = script créateur.
	local reg = peer.registry
	if not reg then
		reg = setmetatable({}, { __mode = "k" })
		peer.registry = reg
	end
	reg[inst] = true
	local cur = w.threads[coroutine.running()]
	if cur and cur.script then
		rawset(inst, "_by", cur.script)
	end
	local after = E.AFTER_NEW[className]
	if after then
		after(inst)
	end
	return inst
end

-- Ancêtres / DataModel
local function inDataModel(inst): boolean
	local cur = inst
	while cur do
		if rawget(cur, "_c") == "DataModel" then
			return true
		end
		cur = rawget(cur, "_par")
	end
	return false
end
E.inDataModel = inDataModel

local function forDescendants(inst, fn)
	local ch = rawget(inst, "_ch")
	for i = 1, #ch do
		local c = ch[i]
		fn(c)
		forDescendants(c, fn)
	end
end
E.forDescendants = forDescendants

function E.setParent(self, newParent, level: number?)
	if newParent ~= nil and not isInst(newParent) then
		error(("invalid argument #3 (Instance expected, got %s)"):format(describe(newParent)), (level or 1) + 1)
	end
	local old = rawget(self, "_par")
	if old == newParent then
		return
	end
	if rawget(self, "_locked") then
		error(("The Parent property of %s is locked, current parent: NULL, new parent %s"):format(rawget(self, "_p").Name, newParent and rawget(newParent, "_p").Name or "NULL"), (level or 1) + 1)
	end
	if newParent then
		if rawget(newParent, "_peer") ~= rawget(self, "_peer") then
			error("émulateur : instance parentée dans l'autre DataModel (serveur/client)", (level or 1) + 1)
		end
		local cur = newParent
		while cur do
			if cur == self then
				error(("Attempt to set parent of %s to %s would result in circular reference"):format(fullName(self), fullName(newParent)), (level or 1) + 1)
			end
			cur = rawget(cur, "_par")
		end
	end
	local peer = rawget(self, "_peer")
	local wasIn = old ~= nil and inDataModel(old)
	if old then
		local ch = rawget(old, "_ch")
		local idx = table.find(ch, self)
		if idx then
			table.remove(ch, idx)
		end
	end
	rawset(self, "_par", newParent)
	if newParent then
		table.insert(rawget(newParent, "_ch"), self)
	end
	local nowIn = newParent ~= nil and inDataModel(newParent)
	-- évènements
	if old then
		local s = rawget(old, "_sig").ChildRemoved
		if s then
			s:_fire(self)
		end
		local cur = old
		while cur do
			local sd = rawget(cur, "_sig").DescendantRemoving
			if sd then
				sd:_fire(self)
				forDescendants(self, function(d)
					sd:_fire(d)
				end)
			end
			cur = rawget(cur, "_par")
		end
	end
	if peer.onAncestry then
		peer.onAncestry(self, old, newParent, wasIn, nowIn)
	end
	if newParent then
		local s = rawget(newParent, "_sig").ChildAdded
		if s then
			s:_fire(self)
		end
		local cur = newParent
		while cur do
			local sd = rawget(cur, "_sig").DescendantAdded
			if sd then
				sd:_fire(self)
				forDescendants(self, function(d)
					sd:_fire(d)
				end)
			end
			cur = rawget(cur, "_par")
		end
	end
	local function anc(i)
		local s = rawget(i, "_sig").AncestryChanged
		if s then
			s:_fire(self, newParent)
		end
	end
	anc(self)
	forDescendants(self, anc)
	fireChanged(self, "Parent")
end

function E.destroy(self)
	if rawget(self, "_destroyed") then
		return
	end
	local sd = rawget(self, "_sig").Destroying
	if sd then
		sd:_fire()
	end
	local peer = rawget(self, "_peer")
	if peer.onDestroy then
		peer.onDestroy(self)
	end
	if rawget(self, "_par") ~= nil then
		E.setParent(self, nil)
	end
	rawset(self, "_destroyed", true)
	rawset(self, "_locked", true)
	peer.count -= 1
	local ch = table.clone(rawget(self, "_ch"))
	for _, c in ch do
		E.destroy(c)
	end
	for _, s in rawget(self, "_sig") do
		for _, h in s._handlers do
			cutHandler(h)
		end
	end
end

----------------------------------------------------------------------------------------------------------------------
-- Côtés (serveur / client) : un DataModel chacun
----------------------------------------------------------------------------------------------------------------------
local Peer = {}
Peer.__index = Peer
E.Peer = Peer

function E.newPeer(w, name: string, kind: string)
	local peer = setmetatable({
		world = w,
		name = name,
		kind = kind, -- "server" | "client"
		count = 0,
		active = true,
		services = {},
		required = {}, -- ModuleScript -> { state, value, waiters }
		tagged = {}, -- tag -> { [inst] = true }
		tagSignals = {},
		frameSignals = {},
		renderSteps = {},
		closeFns = {},
	}, Peer)
	peer.game = E.rawNew(peer, "DataModel")
	rawget(peer.game, "_p").Name = if kind == "server" then "Game" else "Game"
	table.insert(w.peers, peer)
	return peer
end

function Peer:service(name: string, create: boolean?)
	local s = self.services[name]
	if s then
		return s
	end
	if create == false then
		return nil
	end
	local ci = classInfo(name)
	if not ci or not ci.tags.Service then
		return nil
	end
	s = E.rawNew(self, name)
	rawget(s, "_p").Name = if name == "Workspace" then "Workspace" else name
	self.services[name] = s
	E.setParent(s, self.game)
	return s
end

function Peer:frame(dt: number)
	local fs_ = self.frameSignals
	local w = self.world
	if self.kind == "client" then
		for _, rs in self.renderSteps do
			w:spawn(rs.fn, dt)
		end
		if fs_.PreRender then
			fs_.PreRender:_fire(dt)
		end
		if fs_.RenderStepped then
			fs_.RenderStepped:_fire(dt)
		end
	end
	if fs_.PreAnimation then
		fs_.PreAnimation:_fire(dt)
	end
	if fs_.Stepped then
		fs_.Stepped:_fire(w.now, dt)
	end
	if fs_.PreSimulation then
		fs_.PreSimulation:_fire(dt)
	end
	if fs_.Heartbeat then
		fs_.Heartbeat:_fire(dt)
	end
	if fs_.PostSimulation then
		fs_.PostSimulation:_fire(dt)
	end
end

----------------------------------------------------------------------------------------------------------------------
-- Scripts : environnement, require, exécution
----------------------------------------------------------------------------------------------------------------------
local BASE = {
	assert = assert,
	error = error,
	getmetatable = getmetatable,
	setmetatable = setmetatable,
	ipairs = ipairs,
	pairs = pairs,
	next = next,
	pcall = pcall,
	xpcall = xpcall,
	rawequal = rawequal,
	rawget = rawget,
	rawset = rawset,
	rawlen = rawlen,
	select = select,
	tonumber = tonumber,
	tostring = tostring,
	type = type,
	unpack = unpack,
	newproxy = newproxy,
	gcinfo = gcinfo,
	math = math,
	string = string,
	table = table,
	coroutine = coroutine,
	bit32 = bit32,
	utf8 = utf8,
	buffer = buffer,
	debug = debug,
	vector = vector,
}

function E.makeEnv(peer, scriptInst)
	local w = peer.world
	local env = {}
	for n, v in BASE do
		env[n] = v
	end
	for k, v in peer.globals do
		env[k] = v
	end
	env.script = scriptInst
	env.require = function(target)
		return E.require(peer, target, scriptInst)
	end
	env._G = peer.G
	env.shared = peer.shared
	return env
end

local sourceCache = {}
local function compile(source: string, name: string, env)
	local key = name
	local bc = sourceCache[key]
	if not bc or bc.source ~= source then
		local ok, res = pcall(luau.compile, source, { optimizationLevel = 1, debugLevel = 1 })
		if not ok then
			error(("%s: erreur de syntaxe : %s"):format(name, tostring(res)), 0)
		end
		bc = { source = source, code = res }
		sourceCache[key] = bc
	end
	return luau.load(bc.code, { debugName = name, environment = env })
end

function E.require(peer, target, from)
	local w = peer.world
	if not isInst(target) then
		if type(target) == "number" then
			error("émulateur : require(assetId) non pris en charge", 2)
		end
		error("Attempted to call require with invalid argument(s).", 2)
	end
	if rawget(target, "_c") ~= "ModuleScript" then
		error("Attempted to call require with invalid argument(s).", 2)
	end
	if rawget(target, "_peer") ~= peer then
		error("émulateur : require d'un module de l'autre DataModel", 2)
	end
	local st = peer.required[target]
	if st then
		if st.state == "done" then
			return st.value
		elseif st.state == "error" then
			error("Requested module experienced an error while loading", 2)
		else
			-- en cours : dépendance circulaire si la chaîne de require du thread courant passe par ce module
			local info = w:current()
			local chain = info and info.requireChain
			if chain and chain[target] then
				error("Requested module was required recursively", 2)
			end
			table.insert(st.waiters, coroutine.running())
			local ok, val = coroutine.yield()
			if not ok then
				error("Requested module experienced an error while loading", 2)
			end
			return val
		end
	end
	st = { state = "loading", waiters = {} }
	peer.required[target] = st
	local name = fullName(target)
	local env = E.makeEnv(peer, target)
	local okC, fn = pcall(compile, rawget(target, "_p").Source or "", name, env)
	if not okC then
		st.state = "error"
		w:logError({ peer = peer, script = target }, fn, "")
		error("Requested module experienced an error while loading", 2)
	end
	local parentInfo = w:current() or {}
	local chain = table.clone(parentInfo.requireChain or {})
	chain[target] = true
	local caller = coroutine.running()
	local finished, results = false, nil
	local co = coroutine.create(function()
		results = table.pack(fn())
		finished = true
	end)
	w.threads[co] = { peer = peer, script = target, requireChain = chain }
	local function settle()
		if coroutine.status(co) == "dead" then
			if finished and results.n == 1 then
				st.state = "done"
				st.value = results[1]
			else
				st.state = "error"
				if finished then
					w:logError({ peer = peer, script = target }, "Module code did not return exactly one value", "")
				end
			end
			for _, wco in st.waiters do
				w:resume(wco, st.state == "done", st.value)
			end
			st.waiters = {}
			return true
		end
		return false
	end
	local ok, err = coroutine.resume(co)
	if not ok then
		w:logError({ peer = peer, script = target }, err, debug.traceback(co))
	end
	if not settle() then
		-- le module a cédé la main : le demandeur attend sa fin (comme dans Roblox)
		st.yielded = true
		table.insert(st.waiters, caller)
		-- surveille la fin du thread du module
		local watcher
		watcher = function()
			if not settle() then
				w:schedule(w.now + w.dt, coroutine.create(watcher))
			end
		end
		w:schedule(w.now + w.dt, coroutine.create(watcher))
		local okW, val = coroutine.yield()
		if not okW then
			error("Requested module experienced an error while loading", 2)
		end
		return val
	end
	if st.state == "error" then
		error("Requested module experienced an error while loading", 2)
	end
	return st.value
end

-- Lance un Script / LocalScript dans son propre thread.
function E.runScript(peer, scriptInst)
	local w = peer.world
	if rawget(scriptInst, "_ran") then
		return
	end
	rawset(scriptInst, "_ran", true)
	local name = fullName(scriptInst)
	local env = E.makeEnv(peer, scriptInst)
	local okC, fn = pcall(compile, rawget(scriptInst, "_p").Source or "", name, env)
	if not okC then
		w:logError({ peer = peer, script = scriptInst }, fn, "")
		return
	end
	local co = coroutine.create(fn)
	w.threads[co] = { peer = peer, script = scriptInst }
	peer.scriptsRun = (peer.scriptsRun or 0) + 1
	w:resume(co)
	return co
end

return E
