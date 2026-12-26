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
				-- Option de monde `virtualClock` (campagnes de compétition) : sans le cumul du temps de calcul des scripts.
				-- Sur un serveur Roblox non saturé, os.clock avance au même rythme que le temps de jeu ; avec le cumul, un
				-- émulateur 2 à 3 fois plus lent que le temps réel fait voir aux validateurs du jeu (parabole d'un saut,
				-- vitesse d'un déplacement, datés par os.clock) un mouvement au ralenti qui n'existe pas en vrai.
				if w.opts and w.opts.virtualClock then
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
	-- Interface : tailles absolues approximées (pas de moteur de mise en page)
	------------------------------------------------------------------------------------------------------------------
	local function absSize(inst): any
		if isA(inst, "LayerCollector") then
			local peer = rawget(inst, "_peer")
			if isA(inst, "SurfaceGui") or isA(inst, "BillboardGui") then
				return Vector2.new(400, 200)
			end
			return peer.viewport or Vector2.new(1280, 720)
		end
		local par = rawget(inst, "_par")
		local ps = if par and isA(par, "GuiBase2d") then absSize(par) else Vector2.new(0, 0)
		local sz = rawget(inst, "_p").Size or UDim2.new(0, 0, 0, 0)
		return Vector2.new(ps.X * sz.X.Scale + sz.X.Offset, ps.Y * sz.Y.Scale + sz.Y.Offset)
	end
	local function absPos(inst): any
		if isA(inst, "LayerCollector") then
			return Vector2.new(0, 0)
		end
		local par = rawget(inst, "_par")
		if not par or not isA(par, "GuiBase2d") then
			return Vector2.new(0, 0)
		end
		local pp, ps = absPos(par), absSize(par)
		local pos = rawget(inst, "_p").Position or UDim2.new(0, 0, 0, 0)
		local anchor = rawget(inst, "_p").AnchorPoint or Vector2.new(0, 0)
		local sz = absSize(inst)
		return Vector2.new(pp.X + ps.X * pos.X.Scale + pos.X.Offset - anchor.X * sz.X, pp.Y + ps.Y * pos.Y.Scale + pos.Y.Offset - anchor.Y * sz.Y)
	end
	GET.AbsoluteSize = function(self)
		return absSize(self), true
	end
	GET.AbsolutePosition = function(self)
		return absPos(self), true
	end
	GET.AbsoluteContentSize = function(self)
		local par = rawget(self, "_par")
		local total = 0
		if par then
			for _, c in rawget(par, "_ch") do
				if isA(c, "GuiObject") then
					total += absSize(c).Y
				end
			end
		end
		return Vector2.new(par and absSize(par).X or 0, total), true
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
	local AN = impl("Animator")
	local function loadAnimation(self, anim)
		if not isInst(anim) or not isA(anim, "Animation") then
			error("Argument 1 missing or nil / Animation attendu pour LoadAnimation", 2)
		end
		local track = rawNew(rawget(self, "_peer"), "AnimationTrack")
		rawget(track, "_p").Animation = anim
		rawget(track, "_p").Length = 1
		return track
	end
	AN.LoadAnimation = loadAnimation
	function AN.GetPlayingAnimationTracks()
		return {}
	end
	local AT = impl("AnimationTrack")
	function AT.Play(self)
		rawget(self, "_p").IsPlaying = true
	end
	function AT.Stop(self)
		rawget(self, "_p").IsPlaying = false
		self.Stopped:_fire()
	end
	function AT.AdjustSpeed() end
	function AT.AdjustWeight() end
	function AT.GetMarkerReachedSignal(self, name)
		return E.newSignal(W(self), "Marker:" .. tostring(name))
	end
	local HU = impl("Humanoid")
	HU.LoadAnimation = loadAnimation
	function HU.GetPlayingAnimationTracks()
		return {}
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
				rawset(self, "_hstate", Enum.HumanoidStateType.Dead)
				self.Died:_fire()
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
	local UIS = impl("UserInputService")
	function UIS.GetLastInputType()
		return Enum.UserInputType.MouseMovement
	end
	function UIS.IsKeyDown(_, key)
		if E.enumTypeName(key) ~= "KeyCode" then
			error("invalid argument #1 to 'IsKeyDown' (KeyCode expected)", 2)
		end
		local keys = rawget(_, "_peer").keysDown
		return keys ~= nil and keys[key.Name] == true
	end
	function UIS.IsMouseButtonPressed(_, b)
		if E.enumTypeName(b) ~= "UserInputType" then
			error("invalid argument #1 to 'IsMouseButtonPressed' (UserInputType expected)", 2)
		end
		return false
	end
	function UIS.IsGamepadButtonDown()
		return false
	end
	function UIS.GetGamepadState()
		return {}
	end
	function UIS.GetConnectedGamepads()
		return {}
	end
	function UIS.GetGamepadConnected()
		return false
	end
	function UIS.GetFocusedTextBox()
		return nil
	end
	function UIS.GetMouseLocation()
		return Vector2.new(640, 360)
	end
	function UIS.GetMouseDelta()
		return Vector2.new(0, 0)
	end
	function UIS.GetKeysPressed()
		return {}
	end
	function UIS.GetStringForKeyCode(_, key)
		return tostring(key.Name)
	end
	GET.TouchEnabled = function(self)
		return rawget(self, "_peer").touch == true, true
	end
	GET.KeyboardEnabled = function(self)
		return rawget(self, "_peer").touch ~= true, true
	end
	GET.MouseEnabled = GET.KeyboardEnabled
	GET.GamepadEnabled = function()
		return false, true
	end
	local GS = impl("GuiService")
	function GS.GetGuiInset()
		return Vector2.new(0, 58), Vector2.new(0, 0)
	end
	function GS.IsTenFootInterface()
		return false
	end
	local CAS = impl("ContextActionService")
	local function bind(self, name, fn, touch, ...)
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
		peer.actions = peer.actions or {}
		peer.actions[name] = { fn = fn, inputs = { ... } }
	end
	function CAS.BindAction(self, name, fn, touch, ...)
		bind(self, name, fn, touch, ...)
	end
	function CAS.BindActionAtPriority(self, name, fn, touch, priority, ...)
		if type(priority) ~= "number" then
			error("BindActionAtPriority : priorité numérique attendue en 4e argument", 2)
		end
		bind(self, name, fn, touch, ...)
	end
	function CAS.UnbindAction(self, name)
		local peer = rawget(self, "_peer")
		if peer.actions then
			peer.actions[name] = nil
		end
	end
	function CAS.SetTitle() end
	function CAS.SetPosition() end
	function CAS.SetImage() end
	function CAS.GetButton()
		return nil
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
