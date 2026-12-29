--!nocheck
-- Émulateur Roblox : globaux des scripts, méthodes d'Instance et services (comportement documenté de Roblox, erreurs comprises).
-- Tout ce qui existe dans le dump mais n'est pas émulé ici est compté dans world.unimplemented (jamais silencieux).
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

return function(E)
	local API = E.API
	local Vector3, CFrame, Color3, UDim2, Vector2 = roblox.Vector3, roblox.CFrame, roblox.Color3, roblox.UDim2, roblox.Vector2
	local IMPL, GET, SET = E.IMPL, E.GET, E.SET
	local isInst, fullName, rawNew, setParent = E.isInst, E.fullName, E.rawNew, E.setParent
	local Enum = E.Enum

	local function impl(cls: string)
		local t = IMPL[cls]
		if not t then
			t = {}
			IMPL[cls] = t
		end
		return t
	end
	local function isA(inst, cls: string): boolean
		return rawget(inst, "_ci").isA[cls] == true
	end
	E.isA = isA
	local function W(inst)
		return rawget(inst, "_peer").world
	end
	local function checkSelf(self, method: string)
		if not isInst(self) then
			error(("Expected ':' not '.' calling member function %s"):format(method), 3)
		end
	end
	local function serverOnly(self, what: string)
		if rawget(self, "_peer").kind ~= "server" then
			error(("%s can only be called from the server"):format(what), 3)
		end
	end
	local function clientOnly(self, what: string)
		if rawget(self, "_peer").kind ~= "client" then
			error(("%s can only be called from a client"):format(what), 3)
		end
	end

	------------------------------------------------------------------------------------------------------------------
	-- Types de données absents de Lune
	------------------------------------------------------------------------------------------------------------------
	local RaycastParams = {}
	do
		local ctor = nil
		function RaycastParams.new()
			local o = {
				_emuType = "RaycastParams",
				FilterDescendantsInstances = {},
				FilterType = Enum.RaycastFilterType.Exclude,
				IgnoreWater = false,
				CollisionGroup = "Default",
				RespectCanCollide = false,
				BruteForceAllSlow = false,
			}
			return setmetatable(o, {
				__index = function(_, k)
					if k == "AddToFilter" then
						return function(self, x)
							local list = table.clone(self.FilterDescendantsInstances)
							if isInst(x) then
								table.insert(list, x)
							else
								for _, i in x do
									table.insert(list, i)
								end
							end
							self.FilterDescendantsInstances = list
						end
					end
					error(("%s is not a valid member of RaycastParams"):format(tostring(k)), 2)
				end,
				__newindex = function(_, k)
					error(("%s is not a valid member of RaycastParams"):format(tostring(k)), 2)
				end,
			})
		end
		_ = ctor
	end
	local OverlapParams = {
		new = function()
			return setmetatable(
				{ _emuType = "OverlapParams", FilterDescendantsInstances = {}, FilterType = Enum.RaycastFilterType.Exclude, MaxParts = 0, CollisionGroup = "Default", RespectCanCollide = false },
				{
					__index = function(_, k)
						error(("%s is not a valid member of OverlapParams"):format(tostring(k)), 2)
					end,
					__newindex = function(_, k)
						error(("%s is not a valid member of OverlapParams"):format(tostring(k)), 2)
					end,
				}
			)
		end,
	}
	local TweenInfo = {
		new = function(time_, style, dir, repeatCount, reverses, delay_)
			if time_ ~= nil and type(time_) ~= "number" then
				error("invalid argument #1 to 'new' (number expected)", 2)
			end
			if style ~= nil and E.enumTypeName(style) ~= "EasingStyle" then
				error("invalid argument #2 to 'new' (EasingStyle expected)", 2)
			end
			if dir ~= nil and E.enumTypeName(dir) ~= "EasingDirection" then
				error("invalid argument #3 to 'new' (EasingDirection expected)", 2)
			end
			return table.freeze({
				_emuType = "TweenInfo",
				Time = time_ or 1,
				EasingStyle = style or Enum.EasingStyle.Quad,
				EasingDirection = dir or Enum.EasingDirection.Out,
				RepeatCount = repeatCount or 0,
				Reverses = reverses or false,
				DelayTime = delay_ or 0,
			})
		end,
	}
	local Random = {}
	do
		local RandomMT = {}
		RandomMT.__index = RandomMT
		local function nextU32(self): number
			-- xorshift32 : déterministe, mais PAS la suite de Roblox (PCG32). Seule la forme de l'API est émulée.
			local x = self._s
			x = bit32.bxor(x, bit32.lshift(x, 13))
			x = bit32.bxor(x, bit32.rshift(x, 17))
			x = bit32.bxor(x, bit32.lshift(x, 5))
			self._s = x
			return x
		end
		function RandomMT:NextNumber(a, b)
			local u = nextU32(self) / 4294967296
			if a == nil then
				return u
			end
			return a + (b - a) * u
		end
		function RandomMT:NextInteger(a, b)
			if type(a) ~= "number" or type(b) ~= "number" then
				error("invalid argument to 'NextInteger' (number expected)", 2)
			end
			if b < a then
				error("invalid argument #2 to 'NextInteger' (interval is empty)", 2)
			end
			return a + (nextU32(self) % (b - a + 1))
		end
		function RandomMT:NextUnitVector()
			local z = self:NextNumber(-1, 1)
			local a = self:NextNumber(0, math.pi * 2)
			local r = math.sqrt(1 - z * z)
			return Vector3.new(r * math.cos(a), r * math.sin(a), z)
		end
		function RandomMT:Shuffle(t)
			for i = #t, 2, -1 do
				local j = self:NextInteger(1, i)
				t[i], t[j] = t[j], t[i]
			end
		end
		function RandomMT:Clone()
			return setmetatable({ _emuType = "Random", _s = self._s }, RandomMT)
		end
		function Random.new(seed)
			local s = bit32.band(math.floor((seed or 0x9E3779B9) * 2654435761) % 4294967296, 0xFFFFFFFF)
			if s == 0 then
				s = 0x6D2B79F5
			end
			return setmetatable({ _emuType = "Random", _s = s }, RandomMT)
		end
	end
	local DateTime = {}
	do
		local MT = {}
		MT.__index = MT
		function MT:ToUniversalTime()
			local d = os.date("!*t", self.UnixTimestamp)
			return { Year = d.year, Month = d.month, Day = d.day, Hour = d.hour, Minute = d.min, Second = d.sec, Millisecond = 0 }
		end
		MT.ToLocalTime = MT.ToUniversalTime
		function MT:ToIsoDate()
			return os.date("!%Y-%m-%dT%H:%M:%SZ", self.UnixTimestamp)
		end
		function MT:FormatUniversalTime(fmt)
			return os.date("!%Y-%m-%d %H:%M:%S", self.UnixTimestamp)
		end
		MT.FormatLocalTime = MT.FormatUniversalTime
		local function make(t)
			return setmetatable({ _emuType = "DateTime", UnixTimestamp = math.floor(t), UnixTimestampMillis = math.floor(t * 1000) }, MT)
		end
		E.makeDateTime = make
		function DateTime.fromUnixTimestamp(t)
			return make(t)
		end
		function DateTime.fromUnixTimestampMillis(t)
			return make(t / 1000)
		end
	end

	------------------------------------------------------------------------------------------------------------------
	-- Globaux d'un côté
	------------------------------------------------------------------------------------------------------------------
	function E.setupGlobals(peer)
		local w = peer.world
		local g = {}
		peer.globals = g
		peer.G = {}
		peer.shared = {}
		g.game = peer.game
		g.Game = peer.game
		g.workspace = peer:service("Workspace")
		g.Workspace = g.workspace
		g.Enum = Enum
		g.task = w.task
		g.typeof = E.typeof
		for _, n in
			{
				"Vector3",
				"Vector2",
				"CFrame",
				"Color3",
				"UDim",
				"UDim2",
				"BrickColor",
				"Rect",
				"NumberRange",
				"NumberSequence",
				"NumberSequenceKeypoint",
				"ColorSequence",
				"ColorSequenceKeypoint",
				"Font",
				"Faces",
				"Axes",
				"Ray",
				"Region3",
				"Vector3int16",
				"Vector2int16",
				"Region3int16",
				"PhysicalProperties",
			}
		do
			g[n] = roblox[n]
		end
		g.RaycastParams = RaycastParams
		g.OverlapParams = OverlapParams
		g.TweenInfo = TweenInfo
		g.Random = Random
		g.DateTime = setmetatable({
			now = function()
				return E.makeDateTime(w.epoch + w.now)
			end,
		}, { __index = DateTime })
		g.Instance = {
			new = function(className, parent)
				if type(className) ~= "string" then
					error("invalid argument #1 to 'new' (string expected, got " .. type(className) .. ")", 2)
				end
				local ci = E.classInfo(className)
				if not ci then
					error(('Unable to create an Instance of type "%s"'):format(className), 2)
				end
				if ci.tags.NotCreatable or ci.tags.Service then
					error(('Unable to create an Instance of type "%s"'):format(className), 2)
				end
				local inst = rawNew(peer, className)
				if parent ~= nil then
					setParent(inst, parent, 2)
				end
				return inst
			end,
			fromExisting = function(inst)
				return IMPL.Instance.Clone(inst)
			end,
		}
		local function emit(kind, ...)
			local parts = table.pack(...)
			for i = 1, parts.n do
				parts[i] = tostring(parts[i])
			end
			local text = table.concat(parts, " ")
			local info = w:current()
			local rec = { t = w.now, peer = peer.name, script = info and info.script and fullName(info.script) or "?", text = text }
			table.insert(if kind == "warn" then w.warnings else w.prints, rec)
			if w.verbose then
				print(("[%.2f][%s]%s %s"):format(w.now, peer.name, if kind == "warn" then " WARN" else "", text))
			end
		end
		g.print = function(...)
			emit("print", ...)
		end
		g.warn = function(...)
			emit("warn", ...)
		end
		-- os.clock avance avec le temps virtuel ET le temps réel consommé par le script (les budgets en ms restent significatifs).
		g.os = setmetatable({
			clock = function()
				-- Options de monde `virtualClock` (campagnes de compétition) ou `clockSansCpu` (campagnes joueur), synonymes : sans le
				-- cumul du temps de calcul des scripts. Sur un serveur Roblox non saturé, os.clock avance au rythme du temps de jeu ;
				-- avec le cumul, un émulateur plus lent que le temps réel fait voir aux validateurs du jeu (parabole d'un saut,
				-- vitesse dérivée de os.clock) un mouvement au ralenti qui n'existe pas en vrai. Le temps passé dans la reprise en
				-- cours reste compté (budgets en ms).
				if w.opts and (w.opts.virtualClock or w.opts.clockSansCpu) then
					return w.now + (if w.resumeStart then os.clock() - w.resumeStart else 0)
				end
				return w.now + w.cpu + (if w.resumeStart then os.clock() - w.resumeStart else 0)
			end,
			time = function(t)
				if t ~= nil then
					return os.time(t)
				end
				return math.floor(w.epoch + w.now)
			end,
			date = function(fmt, t)
				return os.date(fmt, t or math.floor(w.epoch + w.now))
			end,
			difftime = os.difftime,
		}, {
			__index = function(_, k)
				error(("%s is not a valid member of os"):format(tostring(k)), 2)
			end,
		})
		g.tick = function()
			return w.epoch + w.now
		end
		g.time = function()
			return w.now
		end
		g.elapsedTime = g.time
		g.wait = function(s)
			local dtw = w.task.wait(math.max(tonumber(s) or 0, 0.03))
			return dtw, w.now
		end
		g.spawn = function(f)
			w.task.delay(0.03, f)
		end
		g.delay = function(s, f)
			w.task.delay(s, f)
		end
		g.settings = function()
			return setmetatable({}, {
				__index = function()
					error("settings() : accès réservé aux plugins", 2)
				end,
			})
		end
		g.UserSettings = function()
			if peer.kind ~= "client" then
				error("UserSettings() : indisponible côté serveur dans l'émulateur", 2)
			end
			local us = peer.userSettings
			if not us then
				us = rawNew(peer, "UserSettings")
				peer.userSettings = us
				local ugs = rawNew(peer, "UserGameSettings")
				rawget(ugs, "_p").Name = "UserGameSettings"
				setParent(ugs, us)
			end
			return us
		end
		return g
	end

	------------------------------------------------------------------------------------------------------------------
	-- Instance
	------------------------------------------------------------------------------------------------------------------
	local I = impl("Instance")
	function I.FindFirstChild(self, name, recursive)
		checkSelf(self, "FindFirstChild")
		name = tostring(name)
		local ch = rawget(self, "_ch")
		for i = 1, #ch do
			if rawget(ch[i], "_p").Name == name then
				return ch[i]
			end
		end
		if recursive then
			for i = 1, #ch do
				local r = I.FindFirstChild(ch[i], name, true)
				if r then
					return r
				end
			end
		end
		return nil
	end
	local function knownClass(cls)
		if type(cls) ~= "string" then
			error("invalid argument #1 (string expected, got " .. E.typeof(cls) .. ")", 3)
		end
	end
	function I.FindFirstChildOfClass(self, cls)
		checkSelf(self, "FindFirstChildOfClass")
		knownClass(cls)
		for _, c in rawget(self, "_ch") do
			if rawget(c, "_c") == cls then
				return c
			end
		end
		return nil
	end
	function I.FindFirstChildWhichIsA(self, cls, recursive)
		checkSelf(self, "FindFirstChildWhichIsA")
		knownClass(cls)
		for _, c in rawget(self, "_ch") do
			if isA(c, cls) then
				return c
			end
		end
		if recursive then
			for _, c in rawget(self, "_ch") do
				local r = I.FindFirstChildWhichIsA(c, cls, true)
				if r then
					return r
				end
			end
		end
		return nil
	end
	function I.FindFirstAncestor(self, name)
		local cur = rawget(self, "_par")
		while cur do
			if rawget(cur, "_p").Name == name then
				return cur
			end
			cur = rawget(cur, "_par")
		end
		return nil
	end
	function I.FindFirstAncestorOfClass(self, cls)
		knownClass(cls)
		local cur = rawget(self, "_par")
		while cur do
			if rawget(cur, "_c") == cls then
				return cur
			end
			cur = rawget(cur, "_par")
		end
		return nil
	end
	function I.FindFirstAncestorWhichIsA(self, cls)
		knownClass(cls)
		local cur = rawget(self, "_par")
		while cur do
			if isA(cur, cls) then
				return cur
			end
			cur = rawget(cur, "_par")
		end
		return nil
	end
	function I.FindFirstDescendant(self, name)
		return I.FindFirstChild(self, name, true)
	end
	function I.GetChildren(self)
		checkSelf(self, "GetChildren")
		return table.clone(rawget(self, "_ch"))
	end
	I.getChildren = I.GetChildren
	I.children = I.GetChildren
	function I.GetDescendants(self)
		checkSelf(self, "GetDescendants")
		local out = {}
		E.forDescendants(self, function(d)
			table.insert(out, d)
		end)
		return out
	end
	function I.IsA(self, cls)
		checkSelf(self, "IsA")
		knownClass(cls)
		return isA(self, cls)
	end
	I.isA = I.IsA
	function I.IsDescendantOf(self, anc)
		if anc == nil then
			return rawget(self, "_par") == nil
		end
		local cur = rawget(self, "_par")
		while cur do
			if cur == anc then
				return true
			end
			cur = rawget(cur, "_par")
		end
		return false
	end
	function I.IsAncestorOf(self, d)
		return d ~= nil and I.IsDescendantOf(d, self)
	end
	function I.GetFullName(self)
		return fullName(self)
	end
	function I.Destroy(self)
		checkSelf(self, "Destroy")
		E.destroy(self)
	end
	I.Remove = function(self)
		setParent(self, nil)
	end
	function I.ClearAllChildren(self)
		for _, c in table.clone(rawget(self, "_ch")) do
			E.destroy(c)
		end
	end
	function I.WaitForChild(self, name, timeout)
		checkSelf(self, "WaitForChild")
		if type(name) ~= "string" then
			error("invalid argument #1 to 'WaitForChild' (string expected)", 2)
		end
		local found = I.FindFirstChild(self, name)
		if found then
			return found
		end
		local w = W(self)
		local co = coroutine.running()
		local done = false
		local conn
		local info = w:current()
		local waiting = { inst = self, name = name, t = w.now, script = info and info.script, peer = rawget(self, "_peer").name, timeout = timeout }
		w.waiting = w.waiting or {}
		w.waiting[waiting] = true
		conn = self.ChildAdded:Connect(function(c)
			if not done and rawget(c, "_p").Name == name then
				done = true
				conn:Disconnect()
				w.waiting[waiting] = nil
				w:resume(co, c)
			end
		end)
		-- un enfant renommé après coup compte aussi : sondage léger
		if timeout then
			w.task.delay(timeout, function()
				if not done then
					done = true
					conn:Disconnect()
					w.waiting[waiting] = nil
					w:resume(co, nil)
				end
			end)
		else
			w.task.delay(5, function()
				if not done then
					waiting.warned = true
					table.insert(w.warnings, {
						t = w.now,
						peer = waiting.peer,
						script = waiting.script and fullName(waiting.script) or "?",
						text = ("Infinite yield possible on '%s:WaitForChild(\"%s\")'"):format(fullName(self), name),
						engine = true,
					})
				end
			end)
		end
		return coroutine.yield()
	end

	-- Attributs
	local ATTR_TYPES = {
		string = true,
		boolean = true,
		number = true,
		UDim = true,
		UDim2 = true,
		BrickColor = true,
		Color3 = true,
		Vector2 = true,
		Vector3 = true,
		CFrame = true,
		NumberSequence = true,
		ColorSequence = true,
		NumberRange = true,
		Rect = true,
		Font = true,
		EnumItem = true,
	}
	function I.SetAttribute(self, name, value)
		checkSelf(self, "SetAttribute")
		if type(name) ~= "string" then
			error("invalid argument #1 to 'SetAttribute' (string expected)", 2)
		end
		if #name == 0 or #name > 100 or string.find(name, "[^%w_]") or string.sub(name, 1, 3) == "RBX" then
			error(("Attribute name '%s' is invalid (letters, digits and underscore only, at most 100 characters, must not start with RBX)"):format(name), 2)
		end
		local t = E.typeof(value)
		if value ~= nil and not ATTR_TYPES[t] then
			error(("%s is not a supported attribute type"):format(if t == "Instance" then "Instance" else t), 2)
		end
		local attrs = rawget(self, "_attrs")
		if not attrs then
			attrs = {}
			rawset(self, "_attrs", attrs)
		end
		if attrs[name] == value then
			return
		end
		attrs[name] = value
		local sigs = rawget(self, "_sig")
		local s = sigs["__attr_" .. name]
		if s then
			s:_fire()
		end
		s = sigs.AttributeChanged
		if s then
			s:_fire(name)
		end
		local peer = rawget(self, "_peer")
		if peer.onAttr then
			peer.onAttr(self, name)
		end
	end
	function I.GetAttribute(self, name)
		checkSelf(self, "GetAttribute")
		if type(name) ~= "string" then
			error("invalid argument #1 to 'GetAttribute' (string expected)", 2)
		end
		local attrs = rawget(self, "_attrs")
		return attrs and attrs[name]
	end
	function I.GetAttributes(self)
		return table.clone(rawget(self, "_attrs") or {})
	end
	function I.GetAttributeChangedSignal(self, name)
		local sigs = rawget(self, "_sig")
		local key = "__attr_" .. name
		local s = sigs[key]
		if not s then
			s = E.newSignal(W(self), key)
			sigs[key] = s
		end
		return s
	end
	function I.GetPropertyChangedSignal(self, prop)
		local m = rawget(self, "_ci").members[prop]
		if not m or m.k ~= "P" then
			error(("%s is not a valid property name."):format(tostring(prop)), 2)
		end
		local sigs = rawget(self, "_sig")
		local key = "__prop_" .. prop
		local s = sigs[key]
		if not s then
			s = E.newSignal(W(self), key)
			sigs[key] = s
		end
		return s
	end

	-- Tags (CollectionService) : GetTagged ne voit que les instances DANS le DataModel.
	local function tagSet(peer, tag: string)
		local s = peer.tagged[tag]
		if not s then
			s = {}
			peer.tagged[tag] = s
		end
		return s
	end
	local function tagSignal(peer, tag: string, kind: string)
		local key = kind .. ":" .. tag
		local s = peer.tagSignals[key]
		if not s then
			s = E.newSignal(peer.world, key)
			peer.tagSignals[key] = s
		end
		return s
	end
	function E.addTag(inst, tag: string)
		if type(tag) ~= "string" then
			error("invalid argument #2 to 'AddTag' (string expected)", 3)
		end
		local tags = rawget(inst, "_tags")
		if not tags then
			tags = {}
			rawset(inst, "_tags", tags)
		end
		if tags[tag] then
			return
		end
		tags[tag] = true
		local peer = rawget(inst, "_peer")
		if E.inDataModel(inst) then
			tagSet(peer, tag)[inst] = true
			local s = peer.tagSignals["added:" .. tag]
			if s then
				s:_fire(inst)
			end
		end
		if peer.onTag then
			peer.onTag(inst, tag, true)
		end
	end
	function E.removeTag(inst, tag: string)
		local tags = rawget(inst, "_tags")
		if not tags or not tags[tag] then
			return
		end
		tags[tag] = nil
		local peer = rawget(inst, "_peer")
		if tagSet(peer, tag)[inst] then
			tagSet(peer, tag)[inst] = nil
			local s = peer.tagSignals["removed:" .. tag]
			if s then
				s:_fire(inst)
			end
		end
		if peer.onTag then
			peer.onTag(inst, tag, false)
		end
	end
	-- Entrée / sortie du DataModel : met à jour les ensembles de tags (appelé par le crochet d'ascendance).
	function E.tagsOnAncestry(inst, wasIn: boolean, nowIn: boolean)
		if wasIn == nowIn then
			return
		end
		local peer = rawget(inst, "_peer")
		local function visit(i)
			local tags = rawget(i, "_tags")
			if tags then
				for tag in tags do
					if nowIn then
						tagSet(peer, tag)[i] = true
						local s = peer.tagSignals["added:" .. tag]
						if s then
							s:_fire(i)
						end
					else
						tagSet(peer, tag)[i] = nil
						local s = peer.tagSignals["removed:" .. tag]
						if s then
							s:_fire(i)
						end
					end
				end
			end
		end
		visit(inst)
		E.forDescendants(inst, visit)
	end
	function I.AddTag(self, tag)
		E.addTag(self, tag)
	end
	function I.RemoveTag(self, tag)
		E.removeTag(self, tag)
	end
	function I.HasTag(self, tag)
		local tags = rawget(self, "_tags")
		return tags ~= nil and tags[tag] == true
	end
	function I.GetTags(self)
		local out = {}
		for t in rawget(self, "_tags") or {} do
			table.insert(out, t)
		end
		return out
	end
	local CS = impl("CollectionService")
	function CS.AddTag(_, inst, tag)
		if not isInst(inst) then
			error("invalid argument #1 to 'AddTag' (Instance expected)", 2)
		end
		E.addTag(inst, tag)
	end
	function CS.RemoveTag(_, inst, tag)
		E.removeTag(inst, tag)
	end
	function CS.HasTag(_, inst, tag)
		return I.HasTag(inst, tag)
	end
	function CS.GetTags(_, inst)
		return I.GetTags(inst)
	end
	function CS.GetTagged(self, tag)
		if type(tag) ~= "string" then
			error("invalid argument #1 to 'GetTagged' (string expected)", 2)
		end
		local out = {}
		for inst in tagSet(rawget(self, "_peer"), tag) do
			table.insert(out, inst)
		end
		table.sort(out, function(a, b)
			return rawget(a, "_id") < rawget(b, "_id")
		end)
		return out
	end
	function CS.GetInstanceAddedSignal(self, tag)
		return tagSignal(rawget(self, "_peer"), tag, "added")
	end
	function CS.GetInstanceRemovedSignal(self, tag)
		return tagSignal(rawget(self, "_peer"), tag, "removed")
	end

	-- Clone
	local REF_PROPS =
		{ "PrimaryPart", "Part0", "Part1", "Adornee", "Attachment0", "Attachment1", "Value", "SoundGroup", "CameraSubject", "SelectionImageObject", "NextSelectionDown", "NextSelectionUp" }
	local function cloneInto(src, map, peer)
		if rawget(src, "_p").Archivable == false then
			return nil
		end
		local c = rawNew(peer, rawget(src, "_c"))
		map[src] = c
		local cp = rawget(c, "_p")
		for k, v in rawget(src, "_p") do
			cp[k] = v
		end
		local attrs = rawget(src, "_attrs")
		if attrs then
			rawset(c, "_attrs", table.clone(attrs))
		end
		local tags = rawget(src, "_tags")
		if tags then
			rawset(c, "_tags", table.clone(tags))
		end
		for _, ch in rawget(src, "_ch") do
			local cc = cloneInto(ch, map, peer)
			if cc then
				rawset(cc, "_par", c)
				table.insert(rawget(c, "_ch"), cc)
			end
		end
		return c
	end
	E.cloneInto = cloneInto
	function I.Clone(self)
		checkSelf(self, "Clone")
		local map = {}
		local c = cloneInto(self, map, rawget(self, "_peer"))
		if not c then
			return nil
		end
		for _, copy in map do
			local p = rawget(copy, "_p")
			for _, k in REF_PROPS do
				local v = p[k]
				if v ~= nil and isInst(v) and map[v] then
					p[k] = map[v]
				end
			end
		end
		return c
	end
	I.clone = I.Clone

	------------------------------------------------------------------------------------------------------------------
	-- DataModel
	------------------------------------------------------------------------------------------------------------------
	local DM = impl("DataModel")
	local SERVER_SERVICES = { ServerScriptService = true, ServerStorage = true }
	function DM.GetService(self, name)
		checkSelf(self, "GetService")
		if type(name) ~= "string" then
			error("invalid argument #1 to 'GetService' (string expected)", 2)
		end
		local peer = rawget(self, "_peer")
		local ci = E.classInfo(name)
		if not ci or not ci.tags.Service then
			error(("'%s' is not a valid Service name"):format(name), 2)
		end
		if name == "UserGameSettings" then
			error("'UserGameSettings' is not a valid Service name", 2)
		end
		if peer.kind == "client" and (name == "DataStoreService" or name == "MessagingService" or name == "MemoryStoreService") then
			-- le service s'obtient, mais ses méthodes échouent côté client
		end
		return peer:service(name)
	end
	local SP = impl("ServiceProvider")
	function SP.GetService(self, name)
		-- UserSettings():GetService("UserGameSettings")
		local found = I.FindFirstChildOfClass(self, name)
		if not found then
			error(("'%s' is not a valid Service name"):format(tostring(name)), 2)
		end
		return found
	end
	DM.getService = DM.GetService
	DM.service = DM.GetService
	function DM.FindService(self, name)
		return rawget(self, "_peer"):service(name, false)
	end
	function DM.IsLoaded(self)
		local peer = rawget(self, "_peer")
		return peer.kind == "server" or peer.loaded == true
	end
	function DM.BindToClose(self, fn)
		serverOnly(self, "BindToClose")
		if type(fn) ~= "function" then
			error("invalid argument #1 to 'BindToClose' (function expected)", 2)
		end
		table.insert(rawget(self, "_peer").closeFns, { fn = fn, info = W(self):current() })
	end
	function DM.GetObjects()
		error("GetObjects : réservé aux plugins", 2)
	end
	GET.PlaceId = function(self)
		return W(self).opts.placeId or 0, true
	end
	GET.GameId = function(self)
		return W(self).opts.gameId or 0, true
	end
	GET.JobId = function(self)
		-- En Studio : chaîne vide. En ligne : GUID.
		-- opts.jobId : deux mondes sur la même plateforme sont deux serveurs, chacun avec son identifiant.
		return (if W(self).opts.studio == false then (W(self).opts.jobId or "00000000-0000-4000-8000-000000000001") else ""), true
	end
	GET.CreatorId = function(self)
		return W(self).opts.creatorId or 0, true
	end
	GET.PrivateServerId = function()
		return "", true
	end

	------------------------------------------------------------------------------------------------------------------
	-- RunService
	------------------------------------------------------------------------------------------------------------------
	local RS = impl("RunService")
	function RS.IsServer(self)
		return rawget(self, "_peer").kind == "server"
	end
	function RS.IsClient(self)
		return rawget(self, "_peer").kind == "client"
	end
	function RS.IsStudio(self)
		return W(self).opts.studio ~= false
	end
	function RS.IsRunning()
		return true
	end
	function RS.IsRunMode()
		return false
	end
	function RS.IsEdit()
		return false
	end
	function RS.BindToRenderStep(self, name, priority, fn)
		clientOnly(self, "BindToRenderStep")
		if type(name) ~= "string" or type(priority) ~= "number" or type(fn) ~= "function" then
			error("BindToRenderStep : arguments (string, number, function) attendus", 2)
		end
		local peer = rawget(self, "_peer")
		table.insert(peer.renderSteps, { name = name, priority = priority, fn = fn })
		table.sort(peer.renderSteps, function(a, b)
			return a.priority < b.priority
		end)
	end
	function RS.UnbindFromRenderStep(self, name)
		local peer = rawget(self, "_peer")
		for i = #peer.renderSteps, 1, -1 do
			if peer.renderSteps[i].name == name then
				table.remove(peer.renderSteps, i)
			end
		end
	end
	E.SIGNAL_HOOK = {}
	for _, n in { "Heartbeat", "Stepped", "RenderStepped", "PreRender", "PreSimulation", "PostSimulation", "PreAnimation" } do
		E.SIGNAL_HOOK[n] = function(inst, sig)
			if rawget(inst, "_c") == "RunService" then
				local peer = rawget(inst, "_peer")
				if (n == "RenderStepped" or n == "PreRender") and peer.kind == "server" then
					error(("%s event can only be used from local scripts"):format(n), 3)
				end
				peer.frameSignals[n] = sig
			end
		end
	end

	------------------------------------------------------------------------------------------------------------------
	-- Géométrie : BasePart, Model, Attachment
	------------------------------------------------------------------------------------------------------------------
	local function moved(inst)
		local peer = rawget(inst, "_peer")
		if peer.onMoved then
			peer.onMoved(inst)
		end
	end
	local function partCF(inst)
		return rawget(inst, "_p").CFrame or CFrame.new(0, 0, 0)
	end
	E.partCF = partCF
	local function partSize(inst)
		return rawget(inst, "_p").Size or inst.Size
	end
	E.partSize = partSize
	GET.Position = function(self)
		if isA(self, "BasePart") then
			return partCF(self).Position, true
		end
		return nil, false
	end
	SET.Position = function(self, v)
		if isA(self, "BasePart") then
			local cf = partCF(self)
			rawget(self, "_p").CFrame = CFrame.new(v) * (cf - cf.Position)
			E.fireChanged(self, "Position")
			E.fireChanged(self, "CFrame")
			moved(self)
			return true
		end
		return false
	end
	SET.CFrame = function(self, v)
		if isA(self, "BasePart") then
			local p = v.Position
			if p.X ~= p.X or p.Y ~= p.Y or p.Z ~= p.Z then
				W(self):note("CFrame NaN écrit sur une pièce", fullName(self))
			end
			rawget(self, "_p").CFrame = v
			E.fireChanged(self, "CFrame")
			E.fireChanged(self, "Position")
			moved(self)
			return true
		end
		return false
	end
	GET.Orientation = function(self)
		if isA(self, "BasePart") then
			local rx, ry, rz = partCF(self):ToOrientation()
			return Vector3.new(math.deg(rx), math.deg(ry), math.deg(rz)), true
		end
		return nil, false
	end
	SET.Orientation = function(self, v)
		if isA(self, "BasePart") then
			local cf = partCF(self)
			rawget(self, "_p").CFrame = CFrame.new(cf.Position) * CFrame.fromOrientation(math.rad(v.X), math.rad(v.Y), math.rad(v.Z))
			E.fireChanged(self, "Orientation")
			E.fireChanged(self, "CFrame")
			moved(self)
			return true
		end
		return false
	end
	GET.Rotation = GET.Orientation
	SET.Rotation = function(self, v)
		if isA(self, "BasePart") then
			return SET.Orientation(self, v)
		end
		return false
	end
	SET.Size = function(self, v)
		if isA(self, "BasePart") then
			local x, y, z = v.X, v.Y, v.Z
			local cx, cy, cz = math.clamp(x, 0.001, 2048), math.clamp(y, 0.001, 2048), math.clamp(z, 0.001, 2048)
			if cx ~= x or cy ~= y or cz ~= z then
				W(self):note(("taille de pièce hors [0,001 ; 2048] ramenée par le moteur (%s)"):format(rawget(self, "_p").Name), ("%s : %.3f × %.3f × %.3f"):format(fullName(self), x, y, z))
				v = Vector3.new(cx, cy, cz)
			end
			rawget(self, "_p").Size = v
			E.fireChanged(self, "Size")
			moved(self)
			return true
		end
		return false
	end
	GET.Mass = function(self)
		local s = partSize(self)
		return s.X * s.Y * s.Z * 0.7, true
	end
	GET.AssemblyMass = GET.Mass
	GET.AssemblyRootPart = function(self)
		return self, true
	end
	local BP = impl("BasePart")
	function BP.GetMass(self)
		return (GET.Mass(self))
	end
	function BP.SetNetworkOwner(self, player)
		serverOnly(self, "SetNetworkOwner")
		if rawget(self, "_p").Anchored then
			error("Network Ownership API cannot be called on Anchored parts or parts welded to Anchored parts.", 2)
		end
		if not E.inDataModel(self) or not I.IsDescendantOf(self, rawget(self, "_peer"):service("Workspace")) then
			error("Can only call Network Ownership API on a part that is descendant of Workspace", 2)
		end
		rawset(self, "_netOwner", player)
	end
	function BP.GetNetworkOwner(self)
		serverOnly(self, "GetNetworkOwner")
		return rawget(self, "_netOwner")
	end
	function BP.SetNetworkOwnershipAuto(self)
		serverOnly(self, "SetNetworkOwnershipAuto")
	end
	function BP.CanSetNetworkOwnership(self)
		return not rawget(self, "_p").Anchored, nil
	end
	function BP.ApplyImpulse() end
	function BP.ApplyAngularImpulse() end
	function BP.GetTouchingParts()
		return {}
	end
	function BP.GetConnectedParts()
		return {}
	end
	function BP.BreakJoints() end
	function BP.GetVelocityAtPosition(self)
		return self.AssemblyLinearVelocity
	end
	local PV = impl("PVInstance")
	local function modelParts(model)
		local parts = {}
		E.forDescendants(model, function(d)
			if isA(d, "BasePart") then
				table.insert(parts, d)
			end
		end)
		return parts
	end
	local function modelPivot(model)
		local pp = rawget(model, "_p").PrimaryPart
		if pp then
			return partCF(pp)
		end
		local wp = rawget(model, "_wp")
		if wp then
			return wp
		end
		local parts = modelParts(model)
		if #parts == 0 then
			return CFrame.new(0, 0, 0)
		end
		local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
		for _, p in parts do
			local c, s = partCF(p).Position, partSize(p)
			lo = Vector3.new(math.min(lo.X, c.X - s.X / 2), math.min(lo.Y, c.Y - s.Y / 2), math.min(lo.Z, c.Z - s.Z / 2))
			hi = Vector3.new(math.max(hi.X, c.X + s.X / 2), math.max(hi.Y, c.Y + s.Y / 2), math.max(hi.Z, c.Z + s.Z / 2))
		end
		return CFrame.new((lo + hi) / 2)
	end
	function PV.GetPivot(self)
		if isA(self, "BasePart") then
			return partCF(self)
		end
		return modelPivot(self)
	end
	function PV.PivotTo(self, cf)
		if E.typeof(cf) ~= "CFrame" then
			error("invalid argument #1 to 'PivotTo' (CFrame expected, got " .. E.typeof(cf) .. ")", 2)
		end
		if isA(self, "BasePart") then
			self.CFrame = cf
			return
		end
		local pivot = modelPivot(self)
		local delta = cf * pivot:Inverse()
		for _, p in modelParts(self) do
			p.CFrame = delta * partCF(p)
		end
		if not rawget(self, "_p").PrimaryPart then
			rawset(self, "_wp", cf)
		end
	end
	local MD = impl("Model")
	function MD.GetBoundingBox(self)
		local parts = modelParts(self)
		if #parts == 0 then
			return CFrame.new(0, 0, 0), Vector3.new(0, 0, 0)
		end
		local lo, hi = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
		for _, p in parts do
			local c, s = partCF(p).Position, partSize(p)
			local r = s / 2 -- approximation : boîte alignée sur les axes sans la rotation de chaque pièce
			lo = Vector3.new(math.min(lo.X, c.X - r.X), math.min(lo.Y, c.Y - r.Y), math.min(lo.Z, c.Z - r.Z))
			hi = Vector3.new(math.max(hi.X, c.X + r.X), math.max(hi.Y, c.Y + r.Y), math.max(hi.Z, c.Z + r.Z))
		end
		return CFrame.new((lo + hi) / 2), hi - lo
	end
	function MD.GetExtentsSize(self)
		local _, size = MD.GetBoundingBox(self)
		return size
	end
	function MD.ScaleTo(self, scale)
		if type(scale) ~= "number" or scale <= 0 then
			error("ScaleTo : facteur strictement positif attendu", 2)
		end
		local old = rawget(self, "_scale") or 1
		local k = scale / old
		rawset(self, "_scale", scale)
		local pivot = modelPivot(self)
		for _, p in modelParts(self) do
			local rel = pivot:ToObjectSpace(partCF(p))
			rawget(p, "_p").Size = partSize(p) * k
			p.CFrame = pivot * (CFrame.new(rel.Position * k) * (rel - rel.Position))
		end
	end
	function MD.GetScale(self)
		return rawget(self, "_scale") or 1
	end
	function MD.MoveTo(self, pos)
		local pivot = modelPivot(self)
		PV.PivotTo(self, CFrame.new(pos) * (pivot - pivot.Position))
	end
	function MD.SetPrimaryPartCFrame(self, cf)
		if not rawget(self, "_p").PrimaryPart then
			error("Model:SetPrimaryPartCFrame() failed because no PrimaryPart has been set, or the PrimaryPart no longer exists. Please set Model.PrimaryPart before using this.", 2)
		end
		PV.PivotTo(self, cf)
	end
	function MD.GetPrimaryPartCFrame(self)
		local pp = rawget(self, "_p").PrimaryPart
		if not pp then
			error("Model:GetPrimaryPartCFrame() failed because no PrimaryPart has been set", 2)
		end
		return partCF(pp)
	end
	function MD.TranslateBy(self, delta)
		for _, p in modelParts(self) do
			p.CFrame = partCF(p) + delta
		end
	end
	SET.PrimaryPart = function(self, v)
		if v ~= nil and not I.IsDescendantOf(v, self) then
			-- Roblox accepte l'affectation mais la remet à nil si la pièce n'est pas un descendant
			W(self):note("Model.PrimaryPart affecté à une pièce qui n'est pas (encore) un descendant du modèle", fullName(self))
		end
		return false
	end
	GET.WorldPivot = function(self)
		return modelPivot(self), true
	end
	GET.WorldPosition = function(self)
		local par = rawget(self, "_par")
		local base = if par and isA(par, "BasePart") then partCF(par) else CFrame.new(0, 0, 0)
		return base:PointToWorldSpace(rawget(self, "_p").Position or Vector3.new(0, 0, 0)), true
	end
	GET.WorldCFrame = function(self)
		local par = rawget(self, "_par")
		local base = if par and isA(par, "BasePart") then partCF(par) else CFrame.new(0, 0, 0)
		return base * (rawget(self, "_p").CFrame or CFrame.new(rawget(self, "_p").Position or Vector3.new(0, 0, 0))), true
	end

	------------------------------------------------------------------------------------------------------------------
	-- Interface : mise en page minimale (documentation Roblox : GuiBase2d.AbsoluteSize / AbsolutePosition, UDim2, AnchorPoint,
	-- SizeConstraint, UIScale, UIPadding, UIAspectRatioConstraint, UISizeConstraint, UIListLayout, UIGridLayout, ScrollingFrame,
	-- ScreenGui.IgnoreGuiInset / ScreenInsets). Pas de moteur de texte, pas d'AutomaticSize, pas de UIFlexItem ni de retour
	-- à la ligne des listes : assez pour détecter un bouton hors écran, recouvert ou trop petit pour le doigt.
	-- Repères : `rectOf` travaille en pixels d'ÉCRAN (origine en haut à gauche de la fenêtre). AbsolutePosition est exprimée,
	-- comme dans Roblox, dans le repère situé SOUS la barre supérieure : un ScreenGui en IgnoreGuiInset a une AbsolutePosition
	-- de (0, -hauteur de la barre). Incertitude notée : le décalage dû aux encoches (zone sûre de l'appareil).
	------------------------------------------------------------------------------------------------------------------
	local ZERO2 = Vector2.new(0, 0)
	local function topbarOf(peer): number
		local gi = peer.guiInset
		return if gi then gi.Y else 58
	end
	local function uiChild(inst, cls: string)
		local ch = rawget(inst, "_ch")
		for i = 1, #ch do
			if rawget(ch[i], "_c") == cls then
				return ch[i]
			end
		end
		return nil
	end
	local function ownScale(inst): number
		local s = uiChild(inst, "UIScale")
		return if s then s.Scale else 1
	end
	-- produit des UIScale des ancêtres (inst exclu) : il multiplie les décalages en pixels (Offset) de inst
	local function ancScale(inst): number
		local s, cur = 1, rawget(inst, "_par")
		while cur and isA(cur, "GuiBase2d") do
			s *= ownScale(cur)
			cur = rawget(cur, "_par")
		end
		return s
	end
	local rectOf

	-- Marges d'un ScreenGui : gauche, haut, droite, bas (pixels d'écran).
	local function screenInsets(gui): (number, number, number, number)
		local peer = rawget(gui, "_peer")
		local p = rawget(gui, "_p")
		local mode = if p.ScreenInsets ~= nil then p.ScreenInsets.Name elseif p.IgnoreGuiInset == true then "DeviceSafeInsets" else "CoreUISafeInsets"
		if not isA(gui, "ScreenGui") or mode == "None" then
			return 0, 0, 0, 0
		end
		local d = peer.safeInset or { 0, 0, 0, 0 }
		if mode == "DeviceSafeInsets" then
			return d[1], d[2], d[3], d[4]
		end
		return d[1], d[2] + topbarOf(peer), d[3], d[4]
	end

	-- Zone dans laquelle les enfants de `par` sont placés : x, y, largeur, hauteur (pixels d'écran).
	local function contentBox(par, memo): (number, number, number, number)
		local r = rectOf(par, memo)
		local x, y, w, h = r[1], r[2], r[3], r[4]
		if rawget(par, "_c") == "ScrollingFrame" then
			local p = rawget(par, "_p")
			local cs = p.CanvasSize
			if cs then
				local s = ancScale(par) * ownScale(par)
				w = math.max(w, w * cs.X.Scale + cs.X.Offset * s)
				h = math.max(h, h * cs.Y.Scale + cs.Y.Offset * s)
			end
			local cp = p.CanvasPosition
			if cp then
				x -= cp.X
				y -= cp.Y
			end
		end
		local pad = uiChild(par, "UIPadding")
		if pad then
			local s = ancScale(par) * ownScale(par)
			local pl, pr, pt, pb = pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom
			local l, rr = w * pl.Scale + pl.Offset * s, w * pr.Scale + pr.Offset * s
			local t, b = h * pt.Scale + pt.Offset * s, h * pb.Scale + pb.Offset * s
			x, y, w, h = x + l, y + t, math.max(0, w - l - rr), math.max(0, h - t - b)
		end
		return x, y, w, h
	end

	-- Taille d'un GuiObject dans une zone parente de cw × ch.
	local function sizeIn(inst, cw: number, ch: number): (number, number)
		local p = rawget(inst, "_p")
		local sz = p.Size or UDim2.new(0, 0, 0, 0)
		local s = ancScale(inst)
		local bw, bh = cw, ch
		local sc = p.SizeConstraint
		if sc then
			if sc.Name == "RelativeXX" then
				bh = cw
			elseif sc.Name == "RelativeYY" then
				bw = ch
			end
		end
		local w, h = bw * sz.X.Scale + sz.X.Offset * s, bh * sz.Y.Scale + sz.Y.Offset * s
		local lim = uiChild(inst, "UISizeConstraint")
		if lim then
			local mn, mx = lim.MinSize, lim.MaxSize
			w = math.clamp(w, mn.X * s, math.max(mn.X * s, mx.X * s))
			h = math.clamp(h, mn.Y * s, math.max(mn.Y * s, mx.Y * s))
		end
		local ar = uiChild(inst, "UIAspectRatioConstraint")
		if ar and ar.AspectRatio > 0 then
			local ratio = ar.AspectRatio
			if ar.AspectType.Name == "ScaleWithParentSize" then
				if ar.DominantAxis.Name == "Height" then
					h = ch
					w = h * ratio
				else
					w = cw
					h = w / ratio
				end
			elseif h > 0 and w / h > ratio then
				w = h * ratio -- FitWithinMaxSize : la plus grande taille au bon rapport qui tient dans la taille calculée
			else
				h = w / ratio
			end
		end
		local own = ownScale(inst)
		return math.max(0, w) * own, math.max(0, h) * own
	end

	local function laidOut(par)
		local out = {}
		for _, c in rawget(par, "_ch") do
			if isA(c, "GuiObject") and rawget(c, "_p").Visible ~= false then
				table.insert(out, c)
			end
		end
		return out
	end
	local function sortKids(kids, layout)
		local so = layout.SortOrder
		if so and so.Name == "LayoutOrder" then
			local idx = {}
			for i, c in kids do
				idx[c] = i
			end
			table.sort(kids, function(a, b)
				local la, lb = rawget(a, "_p").LayoutOrder or 0, rawget(b, "_p").LayoutOrder or 0
				if la ~= lb then
					return la < lb
				end
				return idx[a] < idx[b]
			end)
		elseif so and so.Name == "Name" then
			table.sort(kids, function(a, b)
				return rawget(a, "_p").Name < rawget(b, "_p").Name
			end)
		end
	end
	local function alignOffset(name: string, free: number): number
		if name == "Center" then
			return free / 2
		elseif name == "Right" or name == "Bottom" then
			return free
		end
		return 0
	end

	-- Emplacements des enfants d'un parent à UIListLayout ou UIGridLayout : { [enfant] = { x, y, w, h } }, étendue du contenu.
	local function slotsOf(par, memo)
		local key = memo and memo.slots
		if key and key[par] ~= nil then
			return key[par] or nil
		end
		local list = uiChild(par, "UIListLayout")
		local grid = if list then nil else uiChild(par, "UIGridLayout")
		local slots = nil
		if list or grid then
			local cx, cy, cw, ch = contentBox(par, memo)
			local s = ancScale(par) * ownScale(par)
			local kids = laidOut(par)
			sortKids(kids, list or grid)
			slots = { extent = { 0, 0 } }
			if list then
				local vertical = list.FillDirection.Name == "Vertical"
				local pad = list.Padding
				local gap = (if vertical then ch else cw) * pad.Scale + pad.Offset * s
				local sizes, total, cross = {}, 0, 0
				for i, c in kids do
					local w, h = sizeIn(c, cw, ch)
					sizes[i] = { w, h }
					total += (if vertical then h else w) + (if i > 1 then gap else 0)
					cross = math.max(cross, if vertical then w else h)
				end
				local ha, va = list.HorizontalAlignment.Name, list.VerticalAlignment.Name
				local cursor = if vertical then alignOffset(va, ch - total) else alignOffset(ha, cw - total)
				for i, c in kids do
					local w, h = sizes[i][1], sizes[i][2]
					if vertical then
						slots[c] = { cx + alignOffset(ha, cw - w), cy + cursor, w, h }
						cursor += h + gap
					else
						slots[c] = { cx + cursor, cy + alignOffset(va, ch - h), w, h }
						cursor += w + gap
					end
				end
				slots.extent = if vertical then { cross, total } else { total, cross }
			else
				local cs, cp = grid.CellSize, grid.CellPadding
				local w, h = cw * cs.X.Scale + cs.X.Offset * s, ch * cs.Y.Scale + cs.Y.Offset * s
				local gx, gy = cw * cp.X.Scale + cp.X.Offset * s, ch * cp.Y.Scale + cp.Y.Offset * s
				local horizontal = grid.FillDirection.Name == "Horizontal"
				local room = if horizontal then cw else ch
				local cell, gapMain = if horizontal then w else h, if horizontal then gx else gy
				local per = math.max(1, math.floor((room + gapMain + 1e-3) / math.max(cell + gapMain, 1e-3)))
				local maxCells = grid.FillDirectionMaxCells
				if maxCells and maxCells > 0 then
					per = math.min(per, maxCells)
				end
				local lines = math.ceil(#kids / per)
				local usedMain = math.min(#kids, per) * cell + math.max(0, math.min(#kids, per) - 1) * gapMain
				local ox = if horizontal then alignOffset(grid.HorizontalAlignment.Name, cw - usedMain) else 0
				for i, c in kids do
					local a, b = (i - 1) % per, (i - 1) // per
					local col, row = if horizontal then a else b, if horizontal then b else a
					slots[c] = { cx + ox + col * (w + gx), cy + row * (h + gy), w, h }
				end
				slots.extent = if horizontal then { usedMain, lines * h + math.max(0, lines - 1) * gy } else { lines * w + math.max(0, lines - 1) * gx, usedMain }
			end
		end
		if key then
			key[par] = slots or false
		end
		return slots
	end

	-- Rectangle d'un objet d'interface en pixels d'écran : { x, y, largeur, hauteur }. memo : table facultative (un audit
	-- complet la passe pour ne calculer chaque objet qu'une fois ; elle n'est valable que tant que rien n'est modifié).
	rectOf = function(inst, memo)
		local r = memo and memo[inst]
		if r then
			return r
		end
		if isA(inst, "LayerCollector") then
			if isA(inst, "SurfaceGui") or isA(inst, "BillboardGui") then
				r = { 0, 0, 400, 200 }
			else
				local vp = rawget(inst, "_peer").viewport or Vector2.new(1280, 720)
				local l, t, rr, b = screenInsets(inst)
				r = { l, t, math.max(0, vp.X - l - rr), math.max(0, vp.Y - t - b) }
			end
		else
			local par = rawget(inst, "_par")
			if not par or not isA(par, "GuiBase2d") or not isA(inst, "GuiObject") then
				r = { 0, 0, 0, 0 }
			else
				local slots = slotsOf(par, memo)
				local slot = slots and slots[inst]
				if slot then
					r = slot
				else
					local cx, cy, cw, ch = contentBox(par, memo)
					local w, h = sizeIn(inst, cw, ch)
					local p = rawget(inst, "_p")
					local pos = p.Position or UDim2.new(0, 0, 0, 0)
					local anchor = p.AnchorPoint or ZERO2
					local s = ancScale(inst)
					r = { cx + cw * pos.X.Scale + pos.X.Offset * s - anchor.X * w, cy + ch * pos.Y.Scale + pos.Y.Offset * s - anchor.Y * h, w, h }
				end
			end
		end
		if memo then
			memo[inst] = r
		end
		return r
	end

	E.Layout = { rectOf = rectOf, topbarOf = topbarOf, contentBox = contentBox }
	function E.Layout.newMemo()
		return { slots = {} }
	end
	-- L'objet est-il affiché ? (chaîne Visible / Enabled jusqu'au PlayerGui)
	function E.Layout.shown(inst): boolean
		local cur = inst
		while cur do
			local p = rawget(cur, "_p")
			if isA(cur, "GuiObject") then
				if p.Visible == false then
					return false
				end
			elseif isA(cur, "LayerCollector") then
				return p.Enabled ~= false and rawget(cur, "_par") ~= nil and rawget(rawget(cur, "_par"), "_c") == "PlayerGui"
			else
				return false
			end
			cur = rawget(cur, "_par")
		end
		return false
	end
	-- Rectangle visible : intersection avec l'écran et les ancêtres qui découpent (ClipsDescendants, CanvasGroup, ScrollingFrame).
	-- Retourne x, y, w, h (w ou h <= 0 : rien de visible) et le premier ancêtre défilant (ScrollingFrame) s'il y en a un.
	function E.Layout.clipped(inst, memo)
		local r = rectOf(inst, memo)
		local vp = rawget(inst, "_peer").viewport or Vector2.new(1280, 720)
		local x0, y0, x1, y1 = math.max(r[1], 0), math.max(r[2], 0), math.min(r[1] + r[3], vp.X), math.min(r[2] + r[4], vp.Y)
		local scroller = nil
		local cur = rawget(inst, "_par")
		while cur and isA(cur, "GuiObject") do
			local cls = rawget(cur, "_c")
			if cls == "ScrollingFrame" and not scroller then
				scroller = cur
			end
			if cls == "CanvasGroup" or cur.ClipsDescendants == true then
				local c = rectOf(cur, memo)
				x0, y0, x1, y1 = math.max(x0, c[1]), math.max(y0, c[2]), math.min(x1, c[1] + c[3]), math.min(y1, c[2] + c[4])
			end
			cur = rawget(cur, "_par")
		end
		return x0, y0, x1 - x0, y1 - y0, scroller
	end

	GET.AbsoluteSize = function(self)
		local r = rectOf(self)
		return Vector2.new(r[3], r[4]), true
	end
	GET.AbsolutePosition = function(self)
		local r = rectOf(self)
		return Vector2.new(r[1], r[2] - topbarOf(rawget(self, "_peer"))), true
	end
	GET.AbsoluteContentSize = function(self)
		local par = rawget(self, "_par")
		if not par or not isA(par, "GuiBase2d") then
			return ZERO2, true
		end
		local slots = slotsOf(par, nil)
		if not slots then
			return ZERO2, true
		end
		return Vector2.new(slots.extent[1], slots.extent[2]), true
	end
	GET.AbsoluteCanvasSize = function(self)
		local _, _, w, h = contentBox(self, nil)
		return Vector2.new(w, h), true
	end
	GET.AbsoluteWindowSize = function(self)
		local r = rectOf(self)
		return Vector2.new(r[3], r[4]), true
	end
	GET.TextBounds = function(self)
		local p = rawget(self, "_p")
		local size = p.TextSize or 14
		return Vector2.new(#(p.Text or "") * size * 0.5, size), true
	end
	GET.TextFits = function()
		return true, true
	end
	GET.ViewportSize = function(self)
		return rawget(self, "_peer").viewport or Vector2.new(1280, 720), true
	end
	GET.GuiState = nil
	local GO = impl("GuiObject")
	function GO.TweenPosition(self, pos)
		self.Position = pos
		return true
	end
	function GO.TweenSize(self, size)
		self.Size = size
		return true
	end
	function GO.TweenSizeAndPosition(self, size, pos)
		self.Size = size
		self.Position = pos
		return true
	end
	local TB = impl("TextBox")
	function TB.CaptureFocus() end
	function TB.ReleaseFocus() end
	function TB.IsFocused()
		return false
	end

	------------------------------------------------------------------------------------------------------------------
	-- Tween, sons, particules, animations
	------------------------------------------------------------------------------------------------------------------
	local TS = impl("TweenService")
	function TS.Create(self, inst, info, goals)
		if not isInst(inst) then
			error("TweenService:Create failed because Instance is null", 2)
		end
		if E.typeof(info) ~= "TweenInfo" then
			error("Unable to cast value to TweenInfo", 2)
		end
		if type(goals) ~= "table" then
			error("Unable to cast value to Dictionary", 2)
		end
		local ci = rawget(inst, "_ci")
		for k, v in goals do
			local m = ci.members[k]
			if not m or m.k ~= "P" then
				error(("TweenService:Create no property named '%s' for object '%s'"):format(tostring(k), rawget(inst, "_p").Name), 2)
			end
			local t = m.v
			local okT = ({
				float = true,
				double = true,
				int = true,
				bool = true,
				Vector3 = true,
				Vector2 = true,
				CFrame = true,
				Color3 = true,
				UDim = true,
				UDim2 = true,
				Rect = true,
				NumberRange = true,
				Vector2int16 = true,
				EnumItem = true,
			})[t]
			if not okT then
				error(("TweenService:Create property named '%s' cannot be tweened due to type mismatch (property is a '%s', but given type is '%s')"):format(k, t, E.typeof(v)), 2)
			end
			local okV = pcall(E.coerce, inst, k, m, v)
			if not okV then
				error(("TweenService:Create property named '%s' cannot be tweened due to type mismatch (property is a '%s', but given type is '%s')"):format(k, t, E.typeof(v)), 2)
			end
		end
		local tw = rawNew(rawget(self, "_peer"), "Tween")
		rawset(tw, "_tween", { inst = inst, info = info, goals = goals, token = 0 })
		rawget(tw, "_p").Instance = inst
		rawget(tw, "_p").TweenInfo = info
		return tw
	end
	function TS.GetValue(_, alpha)
		return alpha
	end
	local TW = impl("Tween")
	function TW.Play(self)
		local st = rawget(self, "_tween")
		local w = W(self)
		st.token += 1
		local token = st.token
		rawget(self, "_p").PlaybackState = Enum.PlaybackState.Playing
		w.task.delay(st.info.DelayTime + st.info.Time, function()
			if st.token ~= token then
				return
			end
			if not rawget(st.inst, "_destroyed") then
				for k, v in st.goals do
					local ok, err = pcall(function()
						st.inst[k] = v
					end)
					if not ok then
						w:logError(w:current(), "Tween : " .. tostring(err), "")
					end
				end
			end
			rawget(self, "_p").PlaybackState = Enum.PlaybackState.Completed
			self.Completed:_fire(Enum.PlaybackState.Completed)
		end)
	end
	function TW.Cancel(self)
		local st = rawget(self, "_tween")
		st.token += 1
		rawget(self, "_p").PlaybackState = Enum.PlaybackState.Cancelled
		self.Completed:_fire(Enum.PlaybackState.Cancelled)
	end
	function TW.Pause(self)
		rawget(self, "_tween").token += 1
		rawget(self, "_p").PlaybackState = Enum.PlaybackState.Paused
	end
	local SO = impl("Sound")
	function SO.Play(self)
		rawget(self, "_p").IsPlaying = true
		rawget(self, "_p").Playing = true
	end
	function SO.Stop(self)
		rawget(self, "_p").IsPlaying = false
		rawget(self, "_p").Playing = false
	end
	SO.Pause = SO.Stop
	SO.Resume = SO.Play
	local PE = impl("ParticleEmitter")
	function PE.Emit(_, n)
		if n ~= nil and type(n) ~= "number" then
			error("invalid argument #1 to 'Emit' (number expected)", 2)
		end
	end
	function PE.Clear() end
	-- Animator / AnimationTrack (documentation Roblox) : une piste jouée figure dans GetPlayingAnimationTracks et tire
	-- Animator.AnimationPlayed ; Stop tire Stopped. Aucune pose n'est calculée : l'émulateur retient seulement QUI joue, pour
	-- savoir si l'Animator de Roblox écrit les Motor6D pendant l'image (tools/emu/lib/joueur.luau).
	local AN = impl("Animator")
	local function animatorOf(inst)
		if rawget(inst, "_c") == "Animator" then
			return inst
		end
		return I.FindFirstChildOfClass(inst, "Animator")
	end
	local function loadAnimation(self, anim)
		if not isInst(anim) or not isA(anim, "Animation") then
			error("Argument 1 missing or nil / Animation attendu pour LoadAnimation", 2)
		end
		local track = rawNew(rawget(self, "_peer"), "AnimationTrack")
		local tp = rawget(track, "_p")
		tp.Animation = anim
		tp.Length = 1
		tp.IsPlaying = false
		tp.Speed = 1
		rawset(track, "_animator", animatorOf(self))
		return track
	end
	AN.LoadAnimation = loadAnimation
	local function playing(animator)
		local list = rawget(animator, "_tracks")
		if not list then
			list = {}
			rawset(animator, "_tracks", list)
		end
		return list
	end
	E.playingTracks = playing
	function AN.GetPlayingAnimationTracks(self)
		return table.clone(playing(self))
	end
	local AT = impl("AnimationTrack")
	function AT.Play(self, _fade, weight, speed)
		local p = rawget(self, "_p")
		if speed ~= nil then
			p.Speed = speed
		end
		if weight ~= nil then
			p.WeightTarget = weight
		end
		local animator = rawget(self, "_animator")
		if p.IsPlaying or not animator or rawget(animator, "_destroyed") then
			return
		end
		p.IsPlaying = true
		table.insert(playing(animator), self)
		local sig = rawget(animator, "_sig").AnimationPlayed
		if sig then
			sig:_fire(self)
		end
		local hum = rawget(animator, "_par")
		sig = hum and rawget(hum, "_sig").AnimationPlayed
		if sig then
			sig:_fire(self)
		end
	end
	function AT.Stop(self)
		local p = rawget(self, "_p")
		if not p.IsPlaying then
			return
		end
		p.IsPlaying = false
		local animator = rawget(self, "_animator")
		if animator then
			local list = playing(animator)
			local idx = table.find(list, self)
			if idx then
				table.remove(list, idx)
			end
		end
		self.Stopped:_fire()
	end
	function AT.AdjustSpeed(self, speed)
		rawget(self, "_p").Speed = speed or 1
	end
	function AT.AdjustWeight(self, weight)
		rawget(self, "_p").WeightTarget = weight or 1
	end
	function AT.GetMarkerReachedSignal(self, name)
		return E.newSignal(W(self), "Marker:" .. tostring(name))
	end
	local HU = impl("Humanoid")
	HU.LoadAnimation = function(self, anim)
		local animator = animatorOf(self)
		if not animator then
			error("LoadAnimation requires the Humanoid object to have an Animator", 2)
		end
		return loadAnimation(animator, anim)
	end
	function HU.GetPlayingAnimationTracks(self)
		local animator = animatorOf(self)
		return if animator then table.clone(playing(animator)) else {}
	end
	function HU.GetState(self)
		return rawget(self, "_hstate") or Enum.HumanoidStateType.Running
	end
	function HU.ChangeState(self, st)
		if E.enumTypeName(st) ~= "HumanoidStateType" then
			error("invalid argument #1 to 'ChangeState' (HumanoidStateType expected)", 2)
		end
		local old = HU.GetState(self)
		rawset(self, "_hstate", st)
		self.StateChanged:_fire(old, st)
	end
	function HU.SetStateEnabled(self, st, on)
		if E.enumTypeName(st) ~= "HumanoidStateType" then
			error("invalid argument #1 to 'SetStateEnabled' (HumanoidStateType expected)", 2)
		end
		if type(on) ~= "boolean" then
			error("invalid argument #2 to 'SetStateEnabled' (boolean expected)", 2)
		end
	end
	function HU.GetStateEnabled()
		return true
	end
	function HU.Move(self, dir)
		rawget(self, "_p").MoveDirection = dir
	end
	function HU.MoveTo(self, pos)
		rawget(self, "_p").WalkToPoint = pos
	end
	function HU.TakeDamage(self, n)
		self.Health = math.max(0, self.Health - n)
	end
	function HU.UnequipTools() end
	function HU.GetAccessories()
		return {}
	end
	function HU.ApplyDescription() end
	function HU.GetAppliedDescription(self)
		return rawNew(rawget(self, "_peer"), "HumanoidDescription")
	end
	function HU.BuildRigFromAttachments() end
	SET.Health = function(self, v)
		if not isA(self, "Humanoid") then
			return false
		end
		local p = rawget(self, "_p")
		local old = p.Health
		if old == nil then
			old = 100
		end
		v = math.clamp(v, 0, self.MaxHealth)
		p.Health = v
		if v ~= old then
			E.fireChanged(self, "Health")
			self.HealthChanged:_fire(v)
			if v <= 0 and old > 0 then
				local was = rawget(self, "_hstate") or Enum.HumanoidStateType.Running
				rawset(self, "_hstate", Enum.HumanoidStateType.Dead)
				local sc = rawget(self, "_sig").StateChanged
				if sc then
					sc:_fire(was, Enum.HumanoidStateType.Dead)
				end
				self.Died:_fire()
				local onDied = rawget(self, "_onDied") -- suites données par le moteur (tools/emu/net.luau, E.armDeath)
				if onDied then
					onDied()
				end
			end
		end
		return true
	end
	GET.RootPart = function(self)
		local par = rawget(self, "_par")
		return par and I.FindFirstChild(par, "HumanoidRootPart"), true
	end
	GET.FloorMaterial = function(self)
		return rawget(self, "_floor") or Enum.Material.Air, true
	end

	------------------------------------------------------------------------------------------------------------------
	-- Services divers
	------------------------------------------------------------------------------------------------------------------
	local HS = impl("HttpService")
	local guid = 0
	function HS.GenerateGUID(_, wrap)
		guid += 1
		local s = ("%08X-0000-4000-8000-%012X"):format(guid, guid * 7919)
		return if wrap == false then s else "{" .. s .. "}"
	end
	function HS.JSONEncode(_, v)
		local function clean(x, depth)
			if depth > 60 then
				error("JSONEncode : table trop profonde ou cyclique", 3)
			end
			if type(x) == "table" then
				local out = {}
				for k, y in x do
					if type(k) ~= "string" and type(k) ~= "number" then
						error("Unable to JSONEncode : clé non sérialisable", 3)
					end
					out[k] = clean(y, depth + 1)
				end
				return out
			elseif type(x) == "function" or type(x) == "thread" then
				return nil
			elseif type(x) == "userdata" or isInst(x) then
				return nil
			elseif type(x) == "number" and (x ~= x or x == math.huge or x == -math.huge) then
				return nil
			end
			return x
		end
		return serde.encode("json", clean(v, 0))
	end
	function HS.JSONDecode(_, s)
		if type(s) ~= "string" then
			error("invalid argument #1 to 'JSONDecode' (string expected)", 2)
		end
		local ok, v = pcall(serde.decode, "json", s)
		if not ok then
			error("Can't parse JSON", 2)
		end
		return v
	end
	function HS.GetAsync()
		error("HttpService : requêtes HTTP désactivées (émulateur)", 2)
	end
	HS.PostAsync = HS.GetAsync
	HS.RequestAsync = HS.GetAsync
	local ST = impl("Stats")
	function ST.GetTotalMemoryUsageMb(self)
		return 400 + rawget(self, "_peer").count * 0.004
	end
	function ST.GetMemoryUsageMbForTag(self, tag)
		if E.enumTypeName(tag) ~= "DeveloperMemoryTag" then
			error("invalid argument #1 to 'GetMemoryUsageMbForTag' (DeveloperMemoryTag expected)", 2)
		end
		return 10
	end
	GET.HeartbeatTime = function(self)
		return W(self).dt, true
	end
	GET.HeartbeatTimeMs = function(self)
		return W(self).dt * 1000, true
	end
	local CP = impl("ContentProvider")
	function CP.PreloadAsync(self, list, cb)
		if type(list) ~= "table" then
			error("Unable to cast value to Objects", 2)
		end
		for _, item in list do
			if not isInst(item) and type(item) ~= "string" then
				error("Unable to cast to Array (PreloadAsync : instances ou chaînes attendues)", 2)
			end
		end
		local w = W(self)
		w.task.wait(0.05 + 0.02 * #list)
		if cb then
			for _, item in list do
				cb(if type(item) == "string" then item else "", Enum.AssetFetchStatus.Success)
			end
		end
	end
	local PH = impl("PhysicsService")
	function PH.RegisterCollisionGroup(self, name)
		serverOnly(self, "RegisterCollisionGroup")
		local peer = rawget(self, "_peer")
		peer.collisionGroups = peer.collisionGroups or { Default = true }
		if peer.collisionGroups[name] then
			error("Could not create collision group, one with that name already exists.", 2)
		end
		peer.collisionGroups[name] = true
	end
	function PH.CollisionGroupSetCollidable(self, a, b, on)
		local peer = rawget(self, "_peer")
		local groups = peer.collisionGroups or { Default = true }
		if not groups[a] or not groups[b] then
			error("Both collision groups must be valid.", 2)
		end
		if type(on) ~= "boolean" then
			error("invalid argument #3 to 'CollisionGroupSetCollidable' (boolean expected)", 2)
		end
	end
	function PH.IsCollisionGroupRegistered(self, name)
		local groups = rawget(self, "_peer").collisionGroups or { Default = true }
		return groups[name] == true
	end
	SET.CollisionGroup = function(self, v)
		local w = W(self)
		local server = w.server
		local groups = server and server.collisionGroups or { Default = true }
		if not groups[v] then
			w:note(("CollisionGroup « %s » affecté avant son enregistrement"):format(tostring(v)), fullName(self))
		end
		return false
	end
	------------------------------------------------------------------------------------------------------------------
	-- Entrées : clavier, souris, tactile, manette (documentation Roblox : UserInputService, InputObject, ContextActionService,
	-- GuiService, HapticService, GuiButton.Activated). Un profil de périphérique par client : peer.keyboard, peer.touch,
	-- peer.gamepad (tools/emu/net.luau, options de E.addPlayer). Les aides de scénario sont dans E.Input.
	-- Ordre de traitement d'une entrée, comme dans Roblox : interface (bouton sous le pointeur, objet sélectionné à la manette),
	-- puis actions de ContextActionService par priorité décroissante (la plus récente d'abord à priorité égale ; une action
	-- qui ne retourne pas Pass absorbe l'entrée), puis UserInputService.InputBegan / Changed / Ended avec gameProcessedEvent.
	-- Incertitudes notées (rapport) : gameProcessedEvent vaut vrai ici quand une action liée absorbe l'entrée ; les sticks ne
	-- tirent que InputChanged ; UnbindAction ne rappelle pas l'action avec Cancel.
	------------------------------------------------------------------------------------------------------------------
	local PAD_CODES = {
		"ButtonA",
		"ButtonB",
		"ButtonX",
		"ButtonY",
		"ButtonL1",
		"ButtonR1",
		"ButtonL2",
		"ButtonR2",
		"ButtonL3",
		"ButtonR3",
		"ButtonStart",
		"ButtonSelect",
		"DPadLeft",
		"DPadRight",
		"DPadUp",
		"DPadDown",
		"Thumbstick1",
		"Thumbstick2",
	}
	local ZERO3 = Vector3.new(0, 0, 0)
	function E.setupInput(peer)
		peer.input = {
			keys = peer.keysDown or {}, -- [nom de KeyCode] = true (clavier)
			mouse = {}, -- [nom de UserInputType] = true
			mousePos = nil,
			pad = { down = {}, objs = {} },
			objs = {}, -- InputObject réutilisés (clavier, souris)
			touches = {},
			actions = {}, -- ContextActionService : [nom] = { fn, inputs, priority, seq, info }
			seq = 0,
			last = if peer.touch and not peer.keyboard then Enum.UserInputType.Touch else Enum.UserInputType.MouseMovement,
			haptics = { calls = 0, motors = {} },
			log = {}, -- compteurs : began, changed, ended, sunk, gui
		}
		peer.keysDown = peer.input.keys
	end
	local function inputOf(peer)
		if not peer.input then
			E.setupInput(peer)
		end
		return peer.input
	end
	local function uisOf(peer)
		return peer:service("UserInputService")
	end
	local function count(inp, k: string)
		inp.log[k] = (inp.log[k] or 0) + 1
	end

	local function newInputObject(peer, typeName: string, keyName: string?)
		local o = rawNew(peer, "InputObject")
		peer.count -= 1 -- objet du moteur, hors arbre : il ne compte pas dans la sonde de fuites
		local p = rawget(o, "_p")
		p.UserInputType = Enum.UserInputType[typeName]
		p.KeyCode = Enum.KeyCode[keyName or "Unknown"]
		p.UserInputState = Enum.UserInputState.None
		p.Position = ZERO3
		p.Delta = ZERO3
		return o
	end
	local function cachedObject(peer, cache, typeName: string, keyName: string?)
		local k = typeName .. ":" .. (keyName or "")
		local o = cache[k]
		if not o then
			o = newInputObject(peer, typeName, keyName)
			cache[k] = o
		end
		return o
	end

	local function setLastInput(peer, t)
		local inp = inputOf(peer)
		if inp.last ~= t then
			inp.last = t
			local sig = rawget(uisOf(peer), "_sig").LastInputTypeChanged
			if sig then
				sig:_fire(t)
			end
		end
	end

	-- ContextActionService : appelle les actions liées à cette entrée. Retourne vrai si l'une l'absorbe.
	local function casDispatch(peer, obj): boolean
		local inp = inputOf(peer)
		local p = rawget(obj, "_p")
		local list = {}
		for _, a in inp.actions do
			for _, i in a.inputs do
				if i == p.KeyCode or i == p.UserInputType then
					table.insert(list, a)
					break
				end
			end
		end
		if #list == 0 then
			return false
		end
		table.sort(list, function(a, b)
			if a.priority ~= b.priority then
				return a.priority > b.priority
			end
			return a.seq > b.seq
		end)
		local w = peer.world
		for _, a in list do
			if inp.actions[a.name] == a then
				local result = nil
				local co = coroutine.create(function()
					result = a.fn(a.name, p.UserInputState, obj)
				end)
				w.threads[co] = a.info or { peer = peer }
				w:resume(co)
				if result ~= Enum.ContextActionResult.Pass then
					return true
				end
			end
		end
		return false
	end

	-- Tire une entrée. phase : "Began" | "Changed" | "Ended". gui : l'interface a déjà pris l'entrée (bouton, objet actif).
	local function fireInput(peer, obj, phase: string, gui: boolean?): boolean
		local inp = inputOf(peer)
		local p = rawget(obj, "_p")
		setLastInput(peer, p.UserInputType)
		local processed = gui == true
		if processed then
			count(inp, "gui")
		elseif casDispatch(peer, obj) then
			processed = true
			count(inp, "sunk")
		end
		count(inp, string.lower(phase))
		local sig = rawget(uisOf(peer), "_sig")["Input" .. phase]
		if sig then
			sig:_fire(obj, processed)
		end
		peer.world:flushDeferred()
		return processed
	end

	-- Interface sous un point de l'écran --------------------------------------------------------------------------------
	local function playerGui(peer)
		local lp = peer.localPlayer
		return lp and I.FindFirstChild(lp, "PlayerGui")
	end
	local function sinks(inst): boolean
		if not isA(inst, "GuiObject") then
			return false
		end
		if rawget(inst, "_ci").members.Interactable and inst.Interactable == false then
			return false
		end
		return inst.Active == true or isA(inst, "GuiButton") or rawget(inst, "_c") == "TextBox"
	end
	-- Objet d'interface le plus haut sous (x, y) qui prend les entrées (bouton, TextBox, objet Active), ou nil.
	-- Ordre : DisplayOrder des ScreenGui, puis ordre de dessin (ZIndex entre frères, enfants au-dessus du parent).
	function E.guiAt(peer, x: number, y: number, memo)
		local pg = playerGui(peer)
		if not pg then
			return nil
		end
		memo = memo or E.Layout.newMemo()
		local guis = {}
		for i, g in rawget(pg, "_ch") do
			if isA(g, "ScreenGui") and rawget(g, "_p").Enabled ~= false then
				table.insert(guis, { g = g, order = rawget(g, "_p").DisplayOrder or 0, i = i })
			end
		end
		table.sort(guis, function(a, b)
			if a.order ~= b.order then
				return a.order < b.order
			end
			return a.i < b.i
		end)
		local found = nil
		local function visit(inst, clipX0, clipY0, clipX1, clipY1)
			local kids = {}
			for i, c in rawget(inst, "_ch") do
				if isA(c, "GuiObject") and rawget(c, "_p").Visible ~= false then
					table.insert(kids, { c = c, z = rawget(c, "_p").ZIndex or 1, i = i })
				end
			end
			table.sort(kids, function(a, b)
				if a.z ~= b.z then
					return a.z < b.z
				end
				return a.i < b.i
			end)
			for _, k in kids do
				local c = k.c
				local r = E.Layout.rectOf(c, memo)
				local inside = x >= r[1] and x < r[1] + r[3] and y >= r[2] and y < r[2] + r[4]
				local inClip = x >= clipX0 and x < clipX1 and y >= clipY0 and y < clipY1
				if inside and inClip and sinks(c) then
					found = c
				end
				local cx0, cy0, cx1, cy1 = clipX0, clipY0, clipX1, clipY1
				if rawget(c, "_c") == "CanvasGroup" or c.ClipsDescendants == true then
					cx0, cy0, cx1, cy1 = math.max(cx0, r[1]), math.max(cy0, r[2]), math.min(cx1, r[1] + r[3]), math.min(cy1, r[2] + r[4])
				end
				visit(c, cx0, cy0, cx1, cy1)
			end
		end
		local vp = peer.viewport or Vector2.new(1280, 720)
		for _, e in guis do
			visit(e.g, 0, 0, vp.X, vp.Y)
		end
		return found
	end

	local function fireOn(inst, name: string, ...)
		if rawget(inst, "_destroyed") then
			return
		end
		local sig = rawget(inst, "_sig")[name]
		if sig then
			sig:_fire(...)
		end
	end
	-- Pointeur (souris ou doigt) : appui puis relâchement. Retourne la cible d'interface de l'appui (ou nil).
	local function pointerDown(peer, obj, x: number, y: number)
		local target = E.guiAt(peer, x, y)
		if target then
			fireOn(target, "InputBegan", obj)
			if isA(target, "GuiButton") then
				fireOn(target, "MouseButton1Down", x, y)
			end
		end
		fireInput(peer, obj, "Began", target ~= nil)
		return target
	end
	local function pointerUp(peer, obj, x: number, y: number, downTarget)
		local target = E.guiAt(peer, x, y)
		if downTarget and not rawget(downTarget, "_destroyed") then
			fireOn(downTarget, "InputEnded", obj)
		end
		if target and isA(target, "GuiButton") then
			fireOn(target, "MouseButton1Up", x, y)
			if target == downTarget then
				fireOn(target, "MouseButton1Click")
				fireOn(target, "Activated", obj, 1)
			end
		end
		fireInput(peer, obj, "Ended", (downTarget or target) ~= nil)
		return target
	end

	-- Aides de scénario ------------------------------------------------------------------------------------------------
	local Input = {}
	E.Input = Input
	Input.rectOf = function(inst, memo)
		return E.Layout.rectOf(inst, memo)
	end

	-- Touche du clavier. Refusée sur un profil sans clavier (téléphone).
	function Input.key(peer, keyName: string, down: boolean)
		local inp = inputOf(peer)
		if not peer.keyboard then
			error(("touche %s : ce profil de périphérique n'a pas de clavier"):format(keyName), 2)
		end
		if (inp.keys[keyName] == true) == (down == true) then
			return false
		end
		inp.keys[keyName] = down or nil
		local obj = cachedObject(peer, inp.objs, "Keyboard", keyName)
		rawget(obj, "_p").UserInputState = if down then Enum.UserInputState.Begin else Enum.UserInputState.End
		return fireInput(peer, obj, if down then "Began" else "Ended")
	end

	-- Clic gauche de la souris en (x, y) : appui et relâchement au même endroit.
	function Input.mouseClick(peer, x: number, y: number)
		local inp = inputOf(peer)
		if not peer.keyboard then
			error("clic de souris : ce profil de périphérique n'a pas de souris", 2)
		end
		inp.mousePos = Vector2.new(x, y)
		local obj = cachedObject(peer, inp.objs, "MouseButton1")
		local p = rawget(obj, "_p")
		p.Position = Vector3.new(x, y, 0)
		p.UserInputState = Enum.UserInputState.Begin
		inp.mouse.MouseButton1 = true
		local target = pointerDown(peer, obj, x, y)
		p.UserInputState = Enum.UserInputState.End
		inp.mouse.MouseButton1 = nil
		pointerUp(peer, obj, x, y, target)
		return target
	end

	-- Doigt posé en (x, y) : retourne le toucher (à passer à touchMove / touchEnd). Le même InputObject sert pendant toute la
	-- vie du toucher (documentation Roblox, UserInputService.TouchStarted).
	function Input.touchBegin(peer, x: number, y: number)
		local inp = inputOf(peer)
		if not peer.touch then
			error("toucher : ce profil de périphérique n'a pas d'écran tactile", 2)
		end
		local obj = newInputObject(peer, "Touch")
		local p = rawget(obj, "_p")
		p.Position = Vector3.new(x, y, 0)
		p.UserInputState = Enum.UserInputState.Begin
		local touch = { obj = obj, x = x, y = y, x0 = x, y0 = y, t0 = peer.world.now }
		table.insert(inp.touches, touch)
		touch.target = pointerDown(peer, obj, x, y)
		fireOn(uisOf(peer), "TouchStarted", obj, touch.target ~= nil)
		return touch
	end
	function Input.touchMove(peer, touch, x: number, y: number)
		local p = rawget(touch.obj, "_p")
		p.Delta = Vector3.new(x - touch.x, y - touch.y, 0)
		p.Position = Vector3.new(x, y, 0)
		p.UserInputState = Enum.UserInputState.Change
		touch.x, touch.y = x, y
		if touch.target and not rawget(touch.target, "_destroyed") then
			fireOn(touch.target, "InputChanged", touch.obj)
		end
		fireInput(peer, touch.obj, "Changed", touch.target ~= nil)
		fireOn(uisOf(peer), "TouchMoved", touch.obj, touch.target ~= nil)
	end
	function Input.touchEnd(peer, touch)
		local inp = inputOf(peer)
		local p = rawget(touch.obj, "_p")
		p.UserInputState = Enum.UserInputState.End
		local idx = table.find(inp.touches, touch)
		if idx then
			table.remove(inp.touches, idx)
		end
		pointerUp(peer, touch.obj, touch.x, touch.y, touch.target)
		fireOn(uisOf(peer), "TouchEnded", touch.obj, touch.target ~= nil)
		local moved = math.abs(touch.x - touch.x0) + math.abs(touch.y - touch.y0)
		if moved < 10 and peer.world.now - touch.t0 < 0.5 then
			fireOn(uisOf(peer), "TouchTap", { Vector2.new(touch.x, touch.y) }, touch.target ~= nil)
		end
	end
	function Input.tap(peer, x: number, y: number)
		local touch = Input.touchBegin(peer, x, y)
		Input.touchEnd(peer, touch)
		return touch.target
	end

	-- Manette 1.
	local function padObject(peer, keyName: string)
		local inp = inputOf(peer)
		return cachedObject(peer, inp.pad.objs, "Gamepad1", keyName)
	end
	local function needPad(peer, what: string)
		if not peer.gamepad then
			error(what .. " : aucune manette branchée sur ce profil (option gamepad, ou E.Input.connectGamepad)", 3)
		end
	end
	local DPAD = { DPadUp = "NextSelectionUp", DPadDown = "NextSelectionDown", DPadLeft = "NextSelectionLeft", DPadRight = "NextSelectionRight" }
	local DIR = { DPadUp = { 0, -1 }, DPadDown = { 0, 1 }, DPadLeft = { -1, 0 }, DPadRight = { 1, 0 } }
	local function selectable(inst): boolean
		return isInst(inst) and not rawget(inst, "_destroyed") and isA(inst, "GuiObject") and inst.Selectable == true and E.Layout.shown(inst)
	end
	-- Déplacement de la sélection : lien explicite (NextSelectionUp…), sinon l'objet sélectionnable le plus proche dans la
	-- direction (approximation de la navigation automatique de Roblox, dont l'algorithme exact n'est pas documenté).
	local function moveSelection(peer, code: string)
		local gs = peer:service("GuiService")
		local sel = rawget(gs, "_p").SelectedObject
		if not sel or not selectable(sel) then
			return false
		end
		local nxt = rawget(sel, "_p")[DPAD[code]]
		if not (nxt and selectable(nxt)) then
			nxt = nil
			local memo = E.Layout.newMemo()
			local r = E.Layout.rectOf(sel, memo)
			local sx, sy = r[1] + r[3] / 2, r[2] + r[4] / 2
			local d = DIR[code]
			local best = math.huge
			local pg = playerGui(peer)
			if pg then
				E.forDescendants(pg, function(c)
					if c ~= sel and isA(c, "GuiObject") and selectable(c) then
						local x0, y0, cw, ch = E.Layout.clipped(c, memo)
						if cw > 0 and ch > 0 then
							local dx, dy = x0 + cw / 2 - sx, y0 + ch / 2 - sy
							local along = dx * d[1] + dy * d[2]
							local across = math.abs(dx * d[2]) + math.abs(dy * d[1])
							if along > 1 and across <= along * 2 then
								local score = along + across * 2
								if score < best then
									best, nxt = score, c
								end
							end
						end
					end
				end)
			end
		end
		if nxt then
			gs.SelectedObject = nxt
			return true
		end
		return false
	end

	function Input.padButton(peer, keyName: string, down: boolean)
		needPad(peer, "bouton " .. keyName)
		local inp = inputOf(peer)
		if not table.find(PAD_CODES, keyName) then
			error("bouton de manette inconnu : " .. keyName, 2)
		end
		if (inp.pad.down[keyName] == true) == (down == true) then
			return false
		end
		if keyName == "ButtonStart" then
			return true -- réservé par Roblox (menu système) : aucun script du jeu ne le reçoit
		end
		inp.pad.down[keyName] = down or nil
		local obj = padObject(peer, keyName)
		local p = rawget(obj, "_p")
		p.UserInputState = if down then Enum.UserInputState.Begin else Enum.UserInputState.End
		if keyName == "ButtonR2" or keyName == "ButtonL2" then
			p.Position = Vector3.new(0, 0, if down then 1 else 0)
		end
		-- interface : A active l'objet sélectionné, la croix déplace la sélection
		local gs = peer:service("GuiService")
		local sel = rawget(gs, "_p").SelectedObject
		local gui = false
		if sel and selectable(sel) then
			if keyName == "ButtonA" then
				gui = true
				if down then
					fireOn(sel, "InputBegan", obj)
				else
					fireOn(sel, "InputEnded", obj)
					if isA(sel, "GuiButton") then
						fireOn(sel, "MouseButton1Click")
						fireOn(sel, "Activated", obj, 1)
					end
				end
			elseif DPAD[keyName] then
				gui = true
				if down then
					moveSelection(peer, keyName)
				end
			end
		end
		return fireInput(peer, obj, if down then "Began" else "Ended", gui)
	end
	-- Gâchette analogique (ButtonR2 / ButtonL2) : z de 0 à 1.
	function Input.padTrigger(peer, keyName: string, z: number)
		needPad(peer, "gâchette " .. keyName)
		local inp = inputOf(peer)
		local obj = padObject(peer, keyName)
		local p = rawget(obj, "_p")
		local was = inp.pad.down[keyName] == true
		p.Position = Vector3.new(0, 0, z)
		if z > 0 and not was then
			inp.pad.down[keyName] = true
			p.UserInputState = Enum.UserInputState.Begin
			fireInput(peer, obj, "Began")
		elseif z <= 0 and was then
			inp.pad.down[keyName] = nil
			p.UserInputState = Enum.UserInputState.End
			fireInput(peer, obj, "Ended")
		else
			p.UserInputState = Enum.UserInputState.Change
			fireInput(peer, obj, "Changed")
		end
	end
	-- Stick analogique (Thumbstick1 / Thumbstick2) : x, y de -1 à 1 (y positif = vers le haut, comme dans Roblox).
	function Input.padStick(peer, stickName: string, x: number, y: number)
		needPad(peer, "stick " .. stickName)
		if stickName ~= "Thumbstick1" and stickName ~= "Thumbstick2" then
			error("stick inconnu : " .. stickName, 2)
		end
		local obj = padObject(peer, stickName)
		local p = rawget(obj, "_p")
		local old = p.Position
		p.Position = Vector3.new(math.clamp(x, -1, 1), math.clamp(y, -1, 1), 0)
		p.Delta = p.Position - old
		p.UserInputState = Enum.UserInputState.Change
		fireInput(peer, obj, "Changed")
	end
	-- Branche ou débranche la manette 1 en cours de partie.
	function Input.connectGamepad(peer, on: boolean)
		inputOf(peer)
		if peer.gamepad == (on == true) then
			return
		end
		peer.gamepad = on == true
		local uis = uisOf(peer)
		E.fireChanged(uis, "GamepadEnabled")
		fireOn(uis, if on then "GamepadConnected" else "GamepadDisconnected", Enum.UserInputType.Gamepad1)
		peer.world:flushDeferred()
	end
	-- Change la taille de la fenêtre (rotation d'un téléphone) : Camera.ViewportSize et AbsoluteSize des ScreenGui changent.
	function Input.setViewport(peer, size)
		peer.viewport = size
		if peer.camera then
			E.fireChanged(peer.camera, "ViewportSize")
		end
		local pg = playerGui(peer)
		if pg then
			for _, g in rawget(pg, "_ch") do
				if isA(g, "LayerCollector") then
					E.fireChanged(g, "AbsoluteSize")
				end
			end
		end
		peer.world:flushDeferred()
	end

	local UIS = impl("UserInputService")
	function UIS.GetLastInputType(self)
		return inputOf(rawget(self, "_peer")).last
	end
	function UIS.IsKeyDown(self, key)
		if E.enumTypeName(key) ~= "KeyCode" then
			error("invalid argument #1 to 'IsKeyDown' (KeyCode expected)", 2)
		end
		return inputOf(rawget(self, "_peer")).keys[key.Name] == true
	end
	function UIS.IsMouseButtonPressed(self, b)
		if E.enumTypeName(b) ~= "UserInputType" then
			error("invalid argument #1 to 'IsMouseButtonPressed' (UserInputType expected)", 2)
		end
		return inputOf(rawget(self, "_peer")).mouse[b.Name] == true
	end
	local function padArgs(what: string, gamepad, key)
		if E.enumTypeName(gamepad) ~= "UserInputType" then
			error(("invalid argument #1 to '%s' (UserInputType expected)"):format(what), 3)
		end
		if key ~= nil and E.enumTypeName(key) ~= "KeyCode" then
			error(("invalid argument #2 to '%s' (KeyCode expected)"):format(what), 3)
		end
	end
	function UIS.IsGamepadButtonDown(self, gamepad, key)
		padArgs("IsGamepadButtonDown", gamepad, key)
		if key == nil then
			error("Argument 2 missing or nil", 2)
		end
		local peer = rawget(self, "_peer")
		return peer.gamepad == true and gamepad.Name == "Gamepad1" and inputOf(peer).pad.down[key.Name] == true
	end
	-- Un InputObject par bouton et par stick de la manette (documentation : « an array of InputObjects for all available inputs »).
	function UIS.GetGamepadState(self, gamepad)
		padArgs("GetGamepadState", gamepad)
		local peer = rawget(self, "_peer")
		if not peer.gamepad or gamepad.Name ~= "Gamepad1" then
			return {}
		end
		local out = {}
		for _, code in PAD_CODES do
			table.insert(out, padObject(peer, code))
		end
		return out
	end
	function UIS.GetConnectedGamepads(self)
		return if rawget(self, "_peer").gamepad then { Enum.UserInputType.Gamepad1 } else {}
	end
	function UIS.GetGamepadConnected(self, gamepad)
		padArgs("GetGamepadConnected", gamepad)
		return rawget(self, "_peer").gamepad == true and gamepad.Name == "Gamepad1"
	end
	function UIS.GetSupportedGamepadKeyCodes(self, gamepad)
		padArgs("GetSupportedGamepadKeyCodes", gamepad)
		local out = {}
		if rawget(self, "_peer").gamepad and gamepad.Name == "Gamepad1" then
			for _, code in PAD_CODES do
				table.insert(out, Enum.KeyCode[code])
			end
		end
		return out
	end
	function UIS.GamepadSupports(self, gamepad, key)
		padArgs("GamepadSupports", gamepad, key)
		return rawget(self, "_peer").gamepad == true and gamepad.Name == "Gamepad1" and table.find(PAD_CODES, key.Name) ~= nil
	end
	function UIS.GetFocusedTextBox()
		return nil
	end
	function UIS.GetMouseLocation(self)
		local peer = rawget(self, "_peer")
		local vp = peer.viewport or Vector2.new(1280, 720)
		return inputOf(peer).mousePos or Vector2.new(vp.X / 2, vp.Y / 2)
	end
	function UIS.GetMouseDelta()
		return Vector2.new(0, 0)
	end
	function UIS.GetKeysPressed(self)
		local peer = rawget(self, "_peer")
		local inp = inputOf(peer)
		local out = {}
		for name in inp.keys do
			table.insert(out, cachedObject(peer, inp.objs, "Keyboard", name))
		end
		return out
	end
	function UIS.GetStringForKeyCode(_, key)
		return tostring(key.Name)
	end
	GET.TouchEnabled = function(self)
		return rawget(self, "_peer").touch == true, true
	end
	GET.KeyboardEnabled = function(self)
		local peer = rawget(self, "_peer")
		if peer.keyboard == nil then
			return peer.touch ~= true, true
		end
		return peer.keyboard == true, true
	end
	GET.MouseEnabled = GET.KeyboardEnabled
	GET.GamepadEnabled = function(self)
		return rawget(self, "_peer").gamepad == true, true
	end

	-- GuiService : marge de la barre supérieure (documentation GuiService:GetGuiInset : coin haut-gauche puis bas-droite ;
	-- 58 pixels de haut avec la barre actuelle, 36 avec l'ancienne : réglable par l'option guiInset du client).
	local GS = impl("GuiService")
	function GS.GetGuiInset(self)
		return Vector2.new(0, topbarOf(rawget(self, "_peer"))), Vector2.new(0, 0)
	end
	function GS.IsTenFootInterface(self)
		return rawget(self, "_peer").tenFoot == true
	end
	function GS.Select(self, parent)
		local found = nil
		E.forDescendants(parent, function(d)
			if not found and selectable(d) then
				found = d
			end
		end)
		if found then
			self.SelectedObject = found
		end
	end
	SET.SelectedObject = function(self, v)
		local p = rawget(self, "_p")
		local old = p.SelectedObject
		if old == v then
			return true
		end
		p.SelectedObject = v
		if old and not rawget(old, "_destroyed") then
			fireOn(old, "SelectionLost")
		end
		if v then
			fireOn(v, "SelectionGained")
		end
		E.fireChanged(self, "SelectedObject")
		return true
	end

	-- HapticService : la vibration n'existe que sur une manette branchée (le téléphone n'est pas modélisé). Chaque ordre est
	-- compté (peer.input.haptics) pour les contrôles de débit.
	local HP = impl("HapticService")
	local function hapticArgs(what: string, inputType, motor)
		if E.enumTypeName(inputType) ~= "UserInputType" then
			error(("invalid argument #1 to '%s' (UserInputType expected)"):format(what), 3)
		end
		if motor ~= nil and E.enumTypeName(motor) ~= "VibrationMotor" then
			error(("invalid argument #2 to '%s' (VibrationMotor expected)"):format(what), 3)
		end
	end
	function HP.IsVibrationSupported(self, inputType)
		hapticArgs("IsVibrationSupported", inputType)
		return rawget(self, "_peer").gamepad == true and inputType.Name == "Gamepad1"
	end
	function HP.IsMotorSupported(self, inputType, motor)
		hapticArgs("IsMotorSupported", inputType, motor)
		return rawget(self, "_peer").gamepad == true and inputType.Name == "Gamepad1" and (motor.Name == "Large" or motor.Name == "Small")
	end
	function HP.SetMotor(self, inputType, motor, value)
		hapticArgs("SetMotor", inputType, motor)
		if type(value) ~= "number" then
			error("invalid argument #3 to 'SetMotor' (number expected)", 2)
		end
		local peer = rawget(self, "_peer")
		local h = inputOf(peer).haptics
		h.calls += 1
		if value ~= value then
			peer.world:note("HapticService:SetMotor reçoit NaN")
		end
		h.motors[motor.Name] = value
		h.last = peer.world.now
	end
	function HP.GetMotor(self, inputType, motor)
		hapticArgs("GetMotor", inputType, motor)
		return inputOf(rawget(self, "_peer")).haptics.motors[motor.Name] or 0
	end

	-- HapticEffect : effet bref ou en boucle (téléphone, manette). Compté dans peer.input.haptics.effects.
	local HE = impl("HapticEffect")
	function HE.Play(self)
		clientOnly(self, "Play")
		local h = inputOf(rawget(self, "_peer")).haptics
		h.effects = (h.effects or 0) + 1
	end
	function HE.Stop(_self) end

	local CAS = impl("ContextActionService")
	local function bind(self, name, fn, touch, priority, ...)
		clientOnly(self, "BindAction")
		if type(name) ~= "string" or type(fn) ~= "function" or type(touch) ~= "boolean" then
			error("BindAction : (string, function, boolean, ...) attendus", 3)
		end
		for _, input in { ... } do
			local et = E.enumTypeName(input)
			if et ~= "KeyCode" and et ~= "UserInputType" and et ~= "PlayerActions" then
				error("BindAction : entrée invalide (KeyCode ou UserInputType attendu)", 3)
			end
		end
		local peer = rawget(self, "_peer")
		local inp = inputOf(peer)
		inp.seq += 1
		local action = { name = name, fn = fn, inputs = { ... }, priority = priority, seq = inp.seq, info = W(self):current(), touch = touch }
		local old = inp.actions[name]
		if old and old.button and not rawget(old.button, "_destroyed") then
			E.destroy(old.button)
		end
		inp.actions[name] = action
		peer.actions = inp.actions
		-- createTouchButton : sur un appareil tactile, Roblox ajoute un bouton à l'écran (ContextActionGui). Taille et place
		-- par défaut citées de mémoire des scripts de Roblox (45 px sur petit écran, 70 px sinon) : incertitude notée.
		if touch and peer.touch then
			local pg = playerGui(peer)
			if pg then
				local gui = I.FindFirstChild(pg, "ContextActionGui")
				local frame
				if not gui then
					gui = rawNew(peer, "ScreenGui")
					rawget(gui, "_p").Name = "ContextActionGui"
					rawget(gui, "_p").ResetOnSpawn = false
					frame = rawNew(peer, "Frame")
					local fp = rawget(frame, "_p")
					fp.Name = "ContextButtonFrame"
					fp.BackgroundTransparency = 1
					fp.Size = UDim2.new(0.3, 0, 0.5, 0)
					fp.Position = UDim2.new(0.7, 0, 0.5, 0)
					setParent(frame, gui)
					setParent(gui, pg)
				else
					frame = I.FindFirstChild(gui, "ContextButtonFrame")
				end
				local vp = peer.viewport or Vector2.new(1280, 720)
				local px = if math.min(vp.X, vp.Y) <= 500 then 45 else 70
				local button = rawNew(peer, "ImageButton")
				local bp = rawget(button, "_p")
				bp.Name = "ContextActionButton"
				bp.BackgroundTransparency = 1
				bp.Size = UDim2.new(0, px, 0, px)
				setParent(button, frame)
				action.button = button
				local obj = newInputObject(peer, "Touch")
				local function call(state)
					rawget(obj, "_p").UserInputState = state
					if inp.actions[name] == action then
						action.fn(name, state, obj)
					end
				end
				button.InputBegan:Connect(function(i)
					if rawget(i, "_p").UserInputType == Enum.UserInputType.Touch then
						call(Enum.UserInputState.Begin)
					end
				end)
				button.InputEnded:Connect(function(i)
					if rawget(i, "_p").UserInputType == Enum.UserInputType.Touch then
						call(Enum.UserInputState.End)
					end
				end)
			end
		end
	end
	function CAS.BindAction(self, name, fn, touch, ...)
		bind(self, name, fn, touch, 2000, ...)
	end
	function CAS.BindActionAtPriority(self, name, fn, touch, priority, ...)
		if type(priority) ~= "number" then
			error("BindActionAtPriority : priorité numérique attendue en 4e argument", 2)
		end
		bind(self, name, fn, touch, priority, ...)
	end
	function CAS.UnbindAction(self, name)
		local inp = inputOf(rawget(self, "_peer"))
		local a = inp.actions[name]
		if a then
			inp.actions[name] = nil
			if a.button and not rawget(a.button, "_destroyed") then
				E.destroy(a.button)
			end
		end
	end
	function CAS.UnbindAllActions(self)
		for name in table.clone(inputOf(rawget(self, "_peer")).actions) do
			CAS.UnbindAction(self, name)
		end
	end
	local function actionButton(self, name)
		local a = inputOf(rawget(self, "_peer")).actions[name]
		return a and a.button
	end
	function CAS.SetTitle(self, name, title)
		local b = actionButton(self, name)
		if b then
			local label = I.FindFirstChild(b, "ActionTitle")
			if not label then
				label = rawNew(rawget(self, "_peer"), "TextLabel")
				rawget(label, "_p").Name = "ActionTitle"
				setParent(label, b)
			end
			rawget(label, "_p").Text = tostring(title)
		end
	end
	function CAS.SetPosition(self, name, pos)
		if E.typeof(pos) ~= "UDim2" then
			error("invalid argument #2 to 'SetPosition' (UDim2 expected)", 2)
		end
		local b = actionButton(self, name)
		if b then
			rawget(b, "_p").Position = pos
		end
	end
	function CAS.SetImage(self, name, image)
		local b = actionButton(self, name)
		if b then
			rawget(b, "_p").Image = tostring(image)
		end
	end
	function CAS.GetButton(self, name)
		return actionButton(self, name)
	end
	function CAS.GetAllBoundActionInfo(self)
		local out = {}
		for name, a in inputOf(rawget(self, "_peer")).actions do
			out[name] = { inputTypes = a.inputs, priorityLevel = a.priority, createTouchButton = a.touch }
		end
		return out
	end
	local SG = impl("StarterGui")
	local function coreCall(self, what: string, name)
		clientOnly(self, what)
		local peer = rawget(self, "_peer")
		if type(name) ~= "string" then
			error(what .. " : nom (string) attendu", 3)
		end
		-- Les CoreScripts enregistrent leurs SetCore quelques secondes après l'entrée en jeu.
		if W(self).now - (peer.joinedAt or 0) < (W(self).opts.coreScriptsDelay or 2) then
			error(("%s: %s has not been registered by the CoreScripts"):format(what, name), 3)
		end
	end
	function SG.SetCore(self, name)
		coreCall(self, "SetCore", name)
	end
	function SG.GetCore(self, name)
		coreCall(self, "GetCore", name)
		return nil
	end
	function SG.SetCoreGuiEnabled(self, t, on)
		clientOnly(self, "SetCoreGuiEnabled")
		if E.enumTypeName(t) ~= "CoreGuiType" then
			error("invalid argument #1 to 'SetCoreGuiEnabled' (CoreGuiType expected)", 2)
		end
		if type(on) ~= "boolean" then
			error("invalid argument #2 to 'SetCoreGuiEnabled' (boolean expected)", 2)
		end
	end
	function SG.GetCoreGuiEnabled()
		return true
	end
	local RF = impl("ReplicatedFirst")
	function RF.RemoveDefaultLoadingScreen(self)
		clientOnly(self, "RemoveDefaultLoadingScreen")
	end
	local SS = impl("SoundService")
	function SS.PlayLocalSound(self, sound)
		if not isInst(sound) or not isA(sound, "Sound") then
			error("PlayLocalSound : Sound attendu", 2)
		end
	end
	local LG = impl("Lighting")
	function LG.GetSunDirection()
		return Vector3.new(0, 1, 0)
	end
	function LG.GetMoonDirection()
		return Vector3.new(0, -1, 0)
	end
	function LG.GetMinutesAfterMidnight(self)
		return self.ClockTime * 60
	end
	function LG.SetMinutesAfterMidnight(self, m)
		self.ClockTime = (m / 60) % 24
	end
	local TX = impl("TextService")
	function TX.GetTextSize(_, text, size)
		return Vector2.new(#tostring(text) * size * 0.5, size)
	end
	local BE = impl("BindableEvent")
	function BE.Fire(self, ...)
		self.Event:_fire(...)
	end
	local BF = impl("BindableFunction")
	function BF.Invoke(self, ...)
		local cb = rawget(self, "_cb").OnInvoke
		if not cb then
			return coroutine.yield() -- attend indéfiniment, comme Roblox
		end
		return cb(...)
	end
	local CAM = impl("Camera")
	function CAM.WorldToViewportPoint(self, p)
		local cf = rawget(self, "_p").CFrame or CFrame.new(0, 0, 0)
		local rel = cf:PointToObjectSpace(p)
		local vp = rawget(self, "_peer").viewport or Vector2.new(1280, 720)
		local depth = -rel.Z
		local f = if depth > 0 then (vp.Y / 2) / (math.tan(math.rad(35)) * depth) else 0
		return Vector3.new(vp.X / 2 + rel.X * f, vp.Y / 2 - rel.Y * f, depth), depth > 0
	end
	CAM.WorldToScreenPoint = CAM.WorldToViewportPoint
	function CAM.ViewportPointToRay(self, x, y)
		local cf = rawget(self, "_p").CFrame or CFrame.new(0, 0, 0)
		return roblox.Ray.new(cf.Position, cf.LookVector)
	end
	CAM.ScreenPointToRay = CAM.ViewportPointToRay
	local PP = impl("ProximityPrompt")
	function PP.InputHoldBegin() end
	function PP.InputHoldEnd() end

	return E
end
