--!nocheck
-- Émulateur Roblox : joueurs, personnages, entrée d'un client, réplication différée serveur → client, StreamingEnabled,
-- RemoteEvent / RemoteFunction (latence, file d'attente avant connexion), DataStore, Marketplace, InsertService.
local roblox = require("@lune/roblox")

return function(E)
	local Vector3, CFrame, Vector2 = roblox.Vector3, roblox.CFrame, roblox.Vector2
	local IMPL, GET, SET = E.IMPL, E.GET, E.SET
	local isInst, fullName, rawNew, setParent, isA = E.isInst, E.fullName, E.rawNew, E.setParent, E.isA
	local Enum = E.Enum
	local I = IMPL.Instance
	local function impl(cls)
		IMPL[cls] = IMPL[cls] or {}
		return IMPL[cls]
	end
	local function W(inst)
		return rawget(inst, "_peer").world
	end
	local function P(inst)
		return rawget(inst, "_p")
	end

	local REPLICATED = { "ReplicatedFirst", "Lighting", "ReplicatedStorage", "StarterPlayer", "StarterGui", "StarterPack", "SoundService", "Teams", "Workspace", "Players" }
	local SCRIPT_CONTAINERS_CLIENT = { PlayerScripts = true, PlayerGui = true, Backpack = true, ReplicatedFirst = true }

	------------------------------------------------------------------------------------------------------------------
	-- Exécution automatique des scripts
	------------------------------------------------------------------------------------------------------------------
	local function shouldRun(peer, inst): boolean
		local cls = rawget(inst, "_c")
		if cls ~= "Script" and cls ~= "LocalScript" then
			return false
		end
		if P(inst).Enabled == false or P(inst).Disabled == true then
			return false
		end
		local runCtx = P(inst).RunContext
		local ctxName = runCtx and runCtx.Name or "Legacy"
		local cur = rawget(inst, "_par")
		if peer.kind == "server" then
			if cls == "LocalScript" or ctxName == "Client" then
				return false
			end
			while cur do
				local c = rawget(cur, "_c")
				if c == "ServerScriptService" or c == "Workspace" then
					return true
				end
				if c == "ServerStorage" or c == "ReplicatedStorage" or c == "StarterPlayer" or c == "StarterGui" or c == "ReplicatedFirst" then
					return ctxName == "Server" and c == "ReplicatedStorage"
				end
				cur = rawget(cur, "_par")
			end
			return false
		end
		if cls == "Script" and ctxName ~= "Client" then
			return false
		end
		while cur do
			local c = rawget(cur, "_c")
			if SCRIPT_CONTAINERS_CLIENT[c] then
				return true
			end
			if c == "Model" and peer.localPlayer and P(peer.localPlayer).Character == cur then
				return true
			end
			if c == "StarterPlayer" or c == "StarterGui" or c == "StarterPack" or c == "ReplicatedStorage" or c == "Workspace" and cls == "LocalScript" then
				if c ~= "Workspace" then
					return false
				end
			end
			cur = rawget(cur, "_par")
		end
		return false
	end

	local function runScriptsUnder(peer, inst)
		if not peer.running then
			return
		end
		local function visit(i)
			if shouldRun(peer, i) and not rawget(i, "_ran") then
				peer.world:defer(function()
					if not rawget(i, "_destroyed") and shouldRun(peer, i) then
						E.runScript(peer, i)
					end
				end)
			end
		end
		visit(inst)
		E.forDescendants(inst, visit)
	end

	------------------------------------------------------------------------------------------------------------------
	-- Crochets communs d'un côté : tags, index spatial, scripts
	------------------------------------------------------------------------------------------------------------------
	local function underWorkspace(peer, inst): boolean
		local ws = peer.services.Workspace
		local cur = inst
		while cur do
			if cur == ws then
				return true
			end
			cur = rawget(cur, "_par")
		end
		return false
	end

	local function commonAncestry(peer, inst, wasIn, nowIn)
		E.tagsOnAncestry(inst, wasIn, nowIn)
		local inWs = nowIn and underWorkspace(peer, inst)
		local function visit(i)
			if isA(i, "BasePart") then
				if inWs ~= (rawget(i, "_inWs") == true) then
					rawset(i, "_inWs", inWs or nil)
					E.indexPart(peer, i)
					if peer.onPartIndexed then
						peer.onPartIndexed(i, inWs)
					end
				end
			end
			if rawget(i, "_unit") ~= nil then
				rawset(i, "_unit", nil) -- l'unité de streaming dépend des ancêtres
			end
		end
		visit(inst)
		E.forDescendants(inst, visit)
		if nowIn then
			runScriptsUnder(peer, inst)
		end
	end

	function E.setupPeerHooks(peer)
		peer.partGrid = {}
		peer.bigParts = {}
		peer.onMoved = function(inst)
			if rawget(inst, "_inWs") then
				E.indexPart(peer, inst)
				if peer.onPartMoved then
					peer.onPartMoved(inst)
				end
			end
		end
	end

	------------------------------------------------------------------------------------------------------------------
	-- Serveur
	------------------------------------------------------------------------------------------------------------------
	function E.newServer(w)
		local peer = E.newPeer(w, "serveur", "server")
		w.server = peer
		w.clients = {}
		E.setupPeerHooks(peer)
		for _, n in
			{
				"Workspace",
				"Players",
				"ReplicatedStorage",
				"ReplicatedFirst",
				"ServerScriptService",
				"ServerStorage",
				"StarterPlayer",
				"StarterGui",
				"StarterPack",
				"Lighting",
				"SoundService",
				"RunService",
				"CollectionService",
				"TweenService",
				"HttpService",
				"Teams",
			}
		do
			peer:service(n)
		end
		E.setupGlobals(peer)
		local ws = peer.services.Workspace
		local terrain = rawNew(peer, "Terrain")
		setParent(terrain, ws)
		peer.terrainInst = terrain
		local cam = rawNew(peer, "Camera")
		setParent(cam, ws)
		peer.camera = cam
		-- grille de streaming (pièces du Workspace, cellules de 128 studs)
		peer.streamGrid = {}
		peer.onPartIndexed = function(part, inWs)
			E.streamIndex(peer, part, inWs)
		end
		peer.onPartMoved = function(part)
			E.streamIndex(peer, part, true)
		end
		peer.onAncestry = function(inst, old, new, wasIn, nowIn)
			commonAncestry(peer, inst, wasIn, nowIn)
			for _, c in w.clients do
				c:onServerAncestry(inst, old, new)
			end
		end
		peer.onProp = function(inst, k)
			for _, c in w.clients do
				c:onServerProp(inst, k)
			end
		end
		peer.onAttr = function(inst, k)
			for _, c in w.clients do
				c:onServerAttr(inst, k)
			end
		end
		peer.onTag = function(inst, tag, added)
			for _, c in w.clients do
				c:onServerTag(inst, tag, added)
			end
		end
		peer.onDestroy = function(inst)
			for _, c in w.clients do
				c:onServerDestroy(inst)
			end
		end
		return peer
	end

	-- Grille de streaming : cellule -> { [part] = true }
	local SCELL = 128
	local function sKey(cx, cz)
		return (cx + 4096) * 8192 + (cz + 4096)
	end
	function E.streamIndex(peer, part, inWs)
		local old = rawget(part, "_scell")
		local grid = peer.streamGrid
		if old then
			local list = grid[old]
			if list then
				list[part] = nil
			end
			rawset(part, "_scell", nil)
		end
		if not inWs then
			return
		end
		local p = E.partCF(part).Position
		local key = sKey(math.floor(p.X / SCELL), math.floor(p.Z / SCELL))
		local list = grid[key]
		if not list then
			list = {}
			grid[key] = list
		end
		list[part] = true
		rawset(part, "_scell", key)
	end

	------------------------------------------------------------------------------------------------------------------
	-- Personnage (rig R15 ou R6 minimal, fidèle aux noms des pièces et des joints)
	------------------------------------------------------------------------------------------------------------------
	local R15 = {
		{ "HumanoidRootPart", { 2, 2, 1 }, nil, nil, 0 },
		{ "LowerTorso", { 2, 0.4, 1 }, "HumanoidRootPart", "Root", -1 },
		{ "UpperTorso", { 2, 1.6, 1 }, "LowerTorso", "Waist", 0 },
		{ "Head", { 1.2, 1.2, 1.2 }, "UpperTorso", "Neck", 1.5 },
		{ "LeftUpperArm", { 1, 1.2, 1 }, "UpperTorso", "LeftShoulder", 0.5 },
		{ "LeftLowerArm", { 1, 1.2, 1 }, "LeftUpperArm", "LeftElbow", -0.3 },
		{ "LeftHand", { 1, 0.3, 1 }, "LeftLowerArm", "LeftWrist", -1 },
		{ "RightUpperArm", { 1, 1.2, 1 }, "UpperTorso", "RightShoulder", 0.5 },
		{ "RightLowerArm", { 1, 1.2, 1 }, "RightUpperArm", "RightElbow", -0.3 },
		{ "RightHand", { 1, 0.3, 1 }, "RightLowerArm", "RightWrist", -1 },
		{ "LeftUpperLeg", { 1, 1.2, 1 }, "LowerTorso", "LeftHip", -1.5 },
		{ "LeftLowerLeg", { 1, 1.2, 1 }, "LeftUpperLeg", "LeftKnee", -2.3 },
		{ "LeftFoot", { 1, 0.3, 1 }, "LeftLowerLeg", "LeftAnkle", -2.9 },
		{ "RightUpperLeg", { 1, 1.2, 1 }, "LowerTorso", "RightHip", -1.5 },
		{ "RightLowerLeg", { 1, 1.2, 1 }, "RightUpperLeg", "RightKnee", -2.3 },
		{ "RightFoot", { 1, 0.3, 1 }, "RightLowerLeg", "RightAnkle", -2.9 },
	}
	local R6 = {
		{ "HumanoidRootPart", { 2, 2, 1 }, nil, nil, 0 },
		{ "Torso", { 2, 2, 1 }, "HumanoidRootPart", "RootJoint", 0, "HumanoidRootPart" },
		{ "Head", { 2, 1, 1 }, "Torso", "Neck", 1.5, "Torso" },
		{ "Left Arm", { 1, 2, 1 }, "Torso", "Left Shoulder", 0, "Torso" },
		{ "Right Arm", { 1, 2, 1 }, "Torso", "Right Shoulder", 0, "Torso" },
		{ "Left Leg", { 1, 2, 1 }, "Torso", "Left Hip", -2, "Torso" },
		{ "Right Leg", { 1, 2, 1 }, "Torso", "Right Hip", -2, "Torso" },
	}
	E.HIP = 3 -- hauteur du centre du HumanoidRootPart au-dessus du sol

	local function buildCharacter(peer, player, pos)
		local w = peer.world
		local rig = if w.opts.rig == "R6" then R6 else R15
		local model = rawNew(peer, "Model")
		P(model).Name = P(player).Name
		local parts = {}
		for _, def in rig do
			local part = rawNew(peer, if def[1] == "HumanoidRootPart" or rig == R6 then "Part" else "MeshPart")
			local pp = P(part)
			pp.Name = def[1]
			pp.Size = Vector3.new(def[2][1], def[2][2], def[2][3])
			pp.CFrame = CFrame.new(pos + Vector3.new(0, def[5], 0))
			pp.CanCollide = def[1] == "HumanoidRootPart" or def[1] == "UpperTorso" or def[1] == "LowerTorso" or def[1] == "Torso" or def[1] == "Head"
			if def[1] == "HumanoidRootPart" then
				pp.Transparency = 1
			end
			parts[def[1]] = part
			rawset(part, "_par", model)
			table.insert(rawget(model, "_ch"), part)
			if def[3] then
				local motor = rawNew(peer, "Motor6D")
				P(motor).Name = def[4]
				P(motor).Part0 = parts[def[3]]
				P(motor).Part1 = part
				local holder = if def[6] then parts[def[6]] else part
				rawset(motor, "_par", holder)
				table.insert(rawget(holder, "_ch"), motor)
			end
		end
		local hum = rawNew(peer, "Humanoid")
		P(hum).RigType = if rig == R6 then Enum.HumanoidRigType.R6 else Enum.HumanoidRigType.R15
		P(hum).HipHeight = if rig == R6 then 0 else 2
		P(hum).Health = 100
		rawset(hum, "_par", model)
		table.insert(rawget(model, "_ch"), hum)
		local animator = rawNew(peer, "Animator")
		rawset(animator, "_par", hum)
		table.insert(rawget(hum, "_ch"), animator)
		local animate = rawNew(peer, "LocalScript")
		P(animate).Name = "Animate"
		P(animate).Source = "-- script Animate de Roblox (non émulé)\n"
		rawset(animate, "_par", model)
		table.insert(rawget(model, "_ch"), animate)
		P(model).PrimaryPart = parts.HumanoidRootPart
		P(model).ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		rawset(model, "_character", player)
		return model
	end

	local function pickSpawn(peer)
		local best = {}
		E.forDescendants(peer.services.Workspace, function(d)
			if rawget(d, "_c") == "SpawnLocation" and P(d).Enabled ~= false and (P(d).Neutral ~= false) then
				table.insert(best, d)
			end
		end)
		if #best == 0 then
			return nil
		end
		return best[1 + (peer.world.frame % #best)]
	end

	local PL = impl("Player")
	function PL.LoadCharacter(self)
		local peer = rawget(self, "_peer")
		if peer.kind ~= "server" then
			error("LoadCharacter can only be called by the backend server", 2)
		end
		local w = peer.world
		if rawget(self, "_par") == nil then
			error("LoadCharacter : le joueur n'est plus dans Players", 2)
		end
		w.task.wait(w.opts.loadCharacterDelay or 0.4) -- téléchargement de l'apparence
		if rawget(self, "_par") == nil then
			return
		end
		local old = P(self).Character
		if old then
			self.CharacterRemoving:_fire(old)
			E.destroy(old)
		end
		local spawn = pickSpawn(peer)
		local pos
		if spawn then
			pos = E.partCF(spawn).Position + Vector3.new(0, E.partSize(spawn).Y / 2 + E.HIP, 0)
		else
			pos = Vector3.new(0, 100, 0)
			w:note("LoadCharacter sans aucune SpawnLocation : apparition à (0, 100, 0)", P(self).Name)
		end
		local model = buildCharacter(peer, self, pos)
		rawset(self, "_spawnedAt", { t = w.now, pos = pos, spawn = spawn and fullName(spawn) or nil })
		setParent(model, peer.services.Workspace)
		for _, d in I.GetDescendants(model) do
			if isA(d, "BasePart") then
				rawset(d, "_netOwner", self)
			end
		end
		self.Character = model
		self.CharacterAdded:_fire(model)
		w.task.defer(function()
			self.CharacterAppearanceLoaded:_fire(model)
		end)
	end
	PL.LoadCharacterAsync = PL.LoadCharacter
	function PL.Kick(self, msg)
		local peer = rawget(self, "_peer")
		local w = peer.world
		w.kicks = w.kicks or {}
		table.insert(w.kicks, { t = w.now, player = P(self).Name, msg = msg, from = peer.name })
		local sp = if peer.kind == "server" then self else nil
		if sp then
			w.task.defer(function()
				E.removePlayer(w, sp)
			end)
		end
	end
	function PL.GetNetworkPing(self)
		return W(self).opts.latency or 0.05
	end
	function PL.RequestStreamAroundAsync(self, pos, timeout)
		if E.typeof(pos) ~= "Vector3" then
			error("invalid argument #1 to 'RequestStreamAroundAsync' (Vector3 expected, got " .. E.typeof(pos) .. ")", 2)
		end
		local peer = rawget(self, "_peer")
		local w = peer.world
		local client = if peer.kind == "client" then peer.client else w.clientOf and w.clientOf[self]
		if client then
			client.extraFocus = { pos = pos, untilT = w.now + 10 }
			client:streamTick(true)
		end
		w.task.wait(0.5)
	end
	function PL.GetMouse(self)
		if rawget(self, "_peer").kind ~= "client" then
			error("GetMouse : client uniquement", 2)
		end
		return rawNew(rawget(self, "_peer"), "PlayerMouse")
	end
	function PL.HasAppearanceLoaded(self)
		return P(self).Character ~= nil
	end
	function PL.IsInGroup()
		return false
	end
	function PL.GetRankInGroup()
		return 0
	end
	function PL.GetJoinData()
		return {}
	end
	function PL.IsFriendsWith()
		return false
	end
	SET.Character = function(self, v)
		P(self).Character = v
		E.fireChanged(self, "Character")
		return true
	end

	local PS = impl("Players")
	function PS.GetPlayers(self)
		local out = {}
		for _, c in rawget(self, "_ch") do
			if rawget(c, "_c") == "Player" then
				table.insert(out, c)
			end
		end
		return out
	end
	function PS.GetPlayerByUserId(self, id)
		if type(id) ~= "number" then
			error("invalid argument #1 to 'GetPlayerByUserId' (number expected, got " .. E.typeof(id) .. ")", 2)
		end
		for _, c in rawget(self, "_ch") do
			if rawget(c, "_c") == "Player" and P(c).UserId == id then
				return c
			end
		end
		return nil
	end
	function PS.GetPlayerFromCharacter(self, model)
		for _, c in rawget(self, "_ch") do
			if rawget(c, "_c") == "Player" and P(c).Character == model then
				return c
			end
		end
		return nil
	end
	function PS.GetNameFromUserIdAsync(self, id)
		W(self).task.wait(0.2)
		if type(id) ~= "number" or id <= 0 then
			error("Players:GetNameFromUserIdAsync() failed: Unknown user", 2)
		end
		return "Joueur" .. id
	end
	function PS.GetUserIdFromNameAsync(self)
		W(self).task.wait(0.2)
		return 1
	end
	function PS.GetUserThumbnailAsync(self, id)
		W(self).task.wait(0.2)
		return "rbxthumb://type=AvatarHeadShot&id=" .. tostring(id) .. "&w=150&h=150", true
	end
	GET.LocalPlayer = function(self)
		return rawget(self, "_peer").localPlayer, true
	end
	GET.RespawnTime = function()
		return 5, true
	end

	------------------------------------------------------------------------------------------------------------------
	-- Client : réplication et streaming
	------------------------------------------------------------------------------------------------------------------
	local Client = {}
	Client.__index = Client

	local function streamingMode(inst): string
		local m = P(inst).ModelStreamingMode
		return m and m.Name or "Default"
	end

	-- Unité de streaming d'une instance du Workspace : (racine, "persistent" | "atomic" | nil).
	local function unitOf(inst)
		local cached = rawget(inst, "_unit")
		if cached then
			return cached[1], cached[2]
		end
		local root, kind = nil, nil
		local cur = inst
		while cur and rawget(cur, "_c") ~= "Workspace" do
			if rawget(cur, "_c") == "Model" then
				local mode = streamingMode(cur)
				if mode == "Persistent" or mode == "PersistentPerPlayer" then
					root, kind = cur, "persistent"
				elseif mode == "Atomic" and kind ~= "persistent" then
					root, kind = cur, "atomic"
				end
				if rawget(cur, "_character") then
					root, kind = cur, "persistent" -- personnages : toujours répliqués (approximation)
				end
			end
			cur = rawget(cur, "_par")
		end
		rawset(inst, "_unit", { root or false, kind or false })
		return root or false, kind or false
	end

	local function hasPart(inst): boolean
		if isA(inst, "BasePart") then
			return true
		end
		for _, c in rawget(inst, "_ch") do
			if hasPart(c) then
				return true
			end
		end
		return false
	end

	function Client:inRange(pos, extra: number?): boolean
		local r = self.targetRadius + (extra or 0)
		local f = self.focus
		if f then
			local d = pos - f
			if d.X * d.X + d.Y * d.Y + d.Z * d.Z <= r * r then
				return true
			end
		end
		local x = self.extraFocus
		if x and x.untilT > self.world.now then
			local d = pos - x.pos
			if d.Magnitude <= math.max(self.minRadius, 256) + (extra or 0) then
				return true
			end
		end
		return false
	end

	-- L'instance serveur peut-elle exister chez ce client maintenant ?
	function Client:eligible(s): boolean
		local ws = self.server.services.Workspace
		if not self.streaming then
			return true
		end
		-- hors Workspace : toujours
		local cur, under = s, false
		while cur do
			if cur == ws then
				under = true
				break
			end
			cur = rawget(cur, "_par")
		end
		if not under or s == ws then
			return true
		end
		local cls = rawget(s, "_c")
		if cls == "Terrain" or cls == "Camera" then
			return true
		end
		local root, kind = unitOf(s)
		if kind == "persistent" then
			return true
		end
		if kind == "atomic" then
			return self.unitIn[root] == true
		end
		if isA(s, "BasePart") then
			return self.partIn[s] == true
		end
		if rawget(s, "_c") == "Model" then
			-- modèle « Default » : avec ModelStreamingBehavior = Improved, envoyé quand une de ses pièces l'est ; sans pièce : comme un dossier
			if self.improved and hasPart(s) then
				return self.modelNeeded[s] == true
			end
			return true
		end
		return true
	end

	function Client:enqueue(op)
		op.t = self.world.now + self.latency
		table.insert(self.queue, op)
	end

	function Client:tryAdd(s)
		if self.map[s] or self.pendingAdd[s] or rawget(s, "_destroyed") then
			return
		end
		local par = rawget(s, "_par")
		if not par then
			return
		end
		if not self.map[par] and not self.pendingAdd[par] then
			return
		end
		if rawget(s, "_c") == "Player" and s ~= self.player and false then
			return
		end
		-- PlayerGui / Backpack / PlayerScripts : seulement pour leur propriétaire
		if rawget(par, "_c") == "Player" and par ~= self.player and (rawget(s, "_c") == "PlayerGui" or rawget(s, "_c") == "Backpack" or rawget(s, "_c") == "StarterGear") then
			return
		end
		if not self:eligible(s) then
			return
		end
		self.pendingAdd[s] = true
		self:enqueue({ kind = "add", s = s })
	end

	function Client:addSubtree(s)
		self:tryAdd(s)
		if self.map[s] or self.pendingAdd[s] then
			for _, c in rawget(s, "_ch") do
				self:addSubtree(c)
			end
		end
	end

	local function copyState(self, s, c)
		local cp = P(c)
		for k, v in P(s) do
			if isInst(v) then
				local mapped = self.map[v]
				if mapped then
					cp[k] = mapped
				else
					self.pendingRefs[v] = self.pendingRefs[v] or {}
					table.insert(self.pendingRefs[v], { c, k })
				end
			else
				cp[k] = v
			end
		end
		local attrs = rawget(s, "_attrs")
		if attrs then
			rawset(c, "_attrs", table.clone(attrs))
		end
		local tags = rawget(s, "_tags")
		if tags then
			rawset(c, "_tags", table.clone(tags))
		end
	end

	function Client:deliverAdd(s)
		self.pendingAdd[s] = nil
		if self.map[s] or rawget(s, "_destroyed") then
			return
		end
		local par = rawget(s, "_par")
		local cpar = par and self.map[par]
		if not cpar or rawget(cpar, "_destroyed") then
			return
		end
		local peer = self.peer
		local c = rawNew(peer, rawget(s, "_c"))
		self.map[s] = c
		self.rev[c] = s
		copyState(self, s, c)
		local refs = self.pendingRefs[s]
		if refs then
			self.pendingRefs[s] = nil
			for _, r in refs do
				if not rawget(r[1], "_destroyed") then
					P(r[1])[r[2]] = c
					E.fireChanged(r[1], r[2])
				end
			end
		end
		self.received += 1
		setParent(c, cpar)
		if rawget(s, "_c") == "Model" and self.player and P(self.player).Character == s then
			-- le personnage local vient d'arriver
		end
		for _, ch in rawget(s, "_ch") do
			self:tryAdd(ch)
		end
	end

	function Client:onServerAncestry(s, old, new)
		if rawget(s, "_emuNoRepl") then
			return
		end
		local c = self.map[s]
		if new == nil then
			if c then
				self:enqueue({ kind = "remove", s = s })
			end
			return
		end
		if c then
			if self.map[new] then
				self:enqueue({ kind = "reparent", s = s })
			else
				self:enqueue({ kind = "remove", s = s })
			end
			return
		end
		if self.joined then
			self:addSubtree(s)
		end
	end
	function Client:onServerProp(s, k)
		if k == "Parent" then
			return
		end
		if self.map[s] then
			-- personnage possédé par ce client : la position vient du client, pas du serveur (sauf téléportation serveur)
			self:enqueue({ kind = "prop", s = s, k = k, v = P(s)[k] })
		end
	end
	function Client:onServerAttr(s, k)
		if self.map[s] then
			local attrs = rawget(s, "_attrs")
			self:enqueue({ kind = "attr", s = s, k = k, v = attrs and attrs[k] })
		end
	end
	function Client:onServerTag(s, tag, added)
		if self.map[s] then
			self:enqueue({ kind = "tag", s = s, k = tag, v = added })
		end
	end
	function Client:onServerDestroy(s)
		if self.map[s] then
			self:enqueue({ kind = "remove", s = s })
		end
		self.pendingAdd[s] = nil
	end

	function Client:apply(op)
		local s = op.s
		local kind = op.kind
		if kind == "add" then
			self:deliverAdd(s)
			return
		end
		local c = self.map[s]
		if kind == "fire" then
			op.fn()
			return
		end
		if not c or rawget(c, "_destroyed") then
			return
		end
		self.applying = true
		if kind == "prop" then
			local v = op.v
			if isInst(v) then
				v = self.map[v]
			end
			local k = op.k
			if k == "CFrame" and isA(c, "BasePart") then
				P(c).CFrame = v
				E.fireChanged(c, "CFrame")
				E.fireChanged(c, "Position")
				if self.peer.onMoved then
					self.peer.onMoved(c)
				end
			elseif k == "Position" or k == "Orientation" or k == "Rotation" then
				-- dérivés de CFrame : déjà couverts
			elseif k == "Character" then
				P(c).Character = v
				E.fireChanged(c, "Character")
				if v then
					c.CharacterAdded:_fire(v)
				end
			elseif k == "Health" and isA(c, "Humanoid") then
				SET.Health(c, v)
			else
				if P(c)[k] ~= v then
					P(c)[k] = v
					E.fireChanged(c, k)
				end
			end
		elseif kind == "attr" then
			local attrs = rawget(c, "_attrs")
			if not attrs then
				attrs = {}
				rawset(c, "_attrs", attrs)
			end
			if attrs[op.k] ~= op.v then
				attrs[op.k] = op.v
				local sigs = rawget(c, "_sig")
				local sg = sigs["__attr_" .. op.k]
				if sg then
					sg:_fire()
				end
				sg = sigs.AttributeChanged
				if sg then
					sg:_fire(op.k)
				end
			end
		elseif kind == "tag" then
			if op.v then
				E.addTag(c, op.k)
			else
				E.removeTag(c, op.k)
			end
		elseif kind == "remove" then
			self.map[s] = nil
			self.rev[c] = nil
			local function forget(si)
				for _, ch in rawget(si, "_ch") do
					local cc = self.map[ch]
					if cc then
						self.map[ch] = nil
						self.rev[cc] = nil
					end
					forget(ch)
				end
			end
			forget(s)
			E.destroy(c)
		elseif kind == "reparent" then
			local np = self.map[rawget(s, "_par")]
			if np then
				setParent(c, np)
			end
		end
		self.applying = false
	end

	function Client:pump()
		local q = self.queue
		local now = self.world.now
		local budget = self.addBudget
		local i = self.qHead
		while i <= #q do
			local op = q[i]
			if op.t > now + 1e-9 then
				break
			end
			if op.kind == "add" then
				if budget <= 0 then
					break
				end
				budget -= 1
			end
			q[i] = false
			i += 1
			local ok, err = pcall(self.apply, self, op)
			if not ok then
				self.applying = false
				self.world:logError({ peer = self.peer }, "réplication : " .. tostring(err), "")
			end
		end
		self.qHead = i
		if i > 4096 and i > #q / 2 then
			local nq = {}
			for j = i, #q do
				table.insert(nq, q[j])
			end
			self.queue = nq
			self.qHead = 1
		end
		-- fin du chargement initial
		if self.joined and not self.peer.loaded and self.qHead > #self.queue then
			self.peer.loaded = true
			self.loadedAt = now
			local sig = rawget(self.peer.game, "_sig").Loaded
			if sig then
				sig:_fire()
			end
		end
	end

	-- Streaming : pièces et unités atomiques dans le rayon autour du foyer (personnage ou ReplicationFocus).
	function Client:streamTick(force: boolean?)
		if not self.streaming or not self.joined then
			return
		end
		local w = self.world
		local player = self.player
		local focus = nil
		local rf = P(player).ReplicationFocus
		if rf and isA(rf, "BasePart") then
			focus = E.partCF(rf).Position
		else
			local char = P(player).Character
			local hrp = char and I.FindFirstChild(char, "HumanoidRootPart")
			if hrp then
				focus = E.partCF(hrp).Position
			end
		end
		self.focus = focus
		self.peer.focusPos = focus
		local centers = {}
		if focus then
			table.insert(centers, { focus, self.targetRadius })
		end
		if self.extraFocus and self.extraFocus.untilT > w.now then
			table.insert(centers, { self.extraFocus.pos, math.max(self.minRadius, 256) })
		end
		local grid = self.server.streamGrid
		for _, c in centers do
			local pos, r = c[1], c[2]
			for cx = math.floor((pos.X - r) / SCELL), math.floor((pos.X + r) / SCELL) do
				for cz = math.floor((pos.Z - r) / SCELL), math.floor((pos.Z + r) / SCELL) do
					local list = grid[sKey(cx, cz)]
					if list then
						for part in list do
							if not self.partIn[part] then
								local pp = E.partCF(part).Position
								local size = E.partSize(part)
								local d = (pp - pos).Magnitude - math.max(size.X, size.Y, size.Z) / 2
								if d <= r then
									self.partIn[part] = true
									local root, kind = unitOf(part)
									if kind == "atomic" then
										if not self.unitIn[root] then
											self.unitIn[root] = true
											self.streamedUnits += 1
											self:needAncestors(root)
											self:addSubtree(root)
										end
									elseif kind ~= "persistent" then
										self.streamedParts += 1
										self:needAncestors(part)
										self:addSubtree(part)
									end
								end
							end
						end
					end
				end
			end
		end
	end

	-- Un descendant devient nécessaire : ses modèles « Default » ancêtres doivent exister chez le client.
	function Client:needAncestors(s)
		local chain = {}
		local cur = rawget(s, "_par")
		while cur and rawget(cur, "_c") ~= "Workspace" do
			table.insert(chain, 1, cur)
			cur = rawget(cur, "_par")
		end
		for _, a in chain do
			if rawget(a, "_c") == "Model" then
				self.modelNeeded[a] = true
			end
			self:tryAdd(a)
		end
	end

	------------------------------------------------------------------------------------------------------------------
	-- Entrée d'un joueur
	------------------------------------------------------------------------------------------------------------------
	function E.addPlayer(w, userId: number, name: string, copts)
		copts = copts or {}
		local server = w.server
		local players = server.services.Players
		local sp = rawNew(server, "Player")
		local pp = P(sp)
		pp.Name = name
		pp.UserId = userId
		pp.DisplayName = name
		pp.AccountAge = 400
		pp.LocaleId = copts.locale or "fr-fr"
		pp.MembershipType = Enum.MembershipType.None
		for _, cls in { "PlayerGui", "Backpack", "StarterGear" } do
			local child = rawNew(server, cls)
			rawset(child, "_par", sp)
			table.insert(rawget(sp, "_ch"), child)
		end

		-- DataModel du client
		local peer = E.newPeer(w, "client:" .. name, "client")
		E.setupPeerHooks(peer)
		peer.viewport = copts.viewport or Vector2.new(1280, 720)
		peer.touch = copts.touch == true
		peer.joinedAt = w.now
		for _, n in
			{
				"Workspace",
				"Players",
				"ReplicatedStorage",
				"ReplicatedFirst",
				"StarterPlayer",
				"StarterGui",
				"StarterPack",
				"Lighting",
				"SoundService",
				"RunService",
				"CollectionService",
				"TweenService",
				"Teams",
			}
		do
			peer:service(n)
		end
		E.setupGlobals(peer)
		local sws = server.services.Workspace
		local client = setmetatable({
			world = w,
			server = server,
			peer = peer,
			player = sp,
			map = {},
			rev = {},
			pendingAdd = {},
			pendingRefs = {},
			queue = {},
			qHead = 1,
			received = 0,
			latency = w.opts.latency or 0.05,
			addBudget = w.opts.replicationPerFrame or 600,
			streaming = sws.StreamingEnabled == true,
			targetRadius = sws.StreamingTargetRadius,
			minRadius = sws.StreamingMinRadius,
			improved = (sws.ModelStreamingBehavior.Name == "Improved"),
			partIn = {},
			unitIn = {},
			modelNeeded = {},
			streamedParts = 0,
			streamedUnits = 0,
			joined = false,
		}, Client)
		peer.client = client
		peer.streaming = client.streaming
		peer.streamRadius = client.targetRadius
		w.clientOf = w.clientOf or {}
		w.clientOf[sp] = client
		table.insert(w.clients, client)
		client.name = name
		-- services répliqués : correspondance directe
		client.map[server.game] = peer.game
		for _, n in REPLICATED do
			local ss, cs = server.services[n], peer:service(n)
			if ss then
				client.map[ss] = cs
				client.rev[cs] = ss
				-- propriétés du service (Lighting, Workspace…)
				for k, v in P(ss) do
					if not isInst(v) then
						P(cs)[k] = v
					end
				end
				local attrs = rawget(ss, "_attrs")
				if attrs then
					rawset(cs, "_attrs", table.clone(attrs))
				end
			end
		end
		-- Terrain et caméra du client
		local cws = peer.services.Workspace
		local cterrain = rawNew(peer, "Terrain")
		setParent(cterrain, cws)
		peer.terrainInst = cterrain
		client.map[server.terrainInst] = cterrain
		client.rev[cterrain] = server.terrainInst
		local cam = rawNew(peer, "Camera")
		P(cam).CFrame = CFrame.new(0, 20, 0)
		setParent(cam, cws)
		peer.camera = cam
		client.map[server.camera] = cam

		peer.onAncestry = function(inst, old, new, wasIn, nowIn)
			commonAncestry(peer, inst, wasIn, nowIn)
		end
		peer.onProp = function(inst, k)
			-- pièces du personnage local : la position part vers le serveur (propriété réseau du client)
			if k == "CFrame" and not client.applying then
				local s = client.rev[inst]
				if s and rawget(s, "_netOwner") == sp then
					if not rawget(s, "_p").Anchored then
						rawset(sp, "_clientMovedAt", w.now) -- le client pilote son personnage : la physique de l'émulateur s'efface
						P(s).CFrame = P(inst).CFrame
						E.streamIndex(server, s, rawget(s, "_inWs") == true)
						E.indexPart(server, s)
					end
				end
			end
		end

		-- 1. le joueur entre côté serveur
		setParent(sp, players)
		players.PlayerAdded:_fire(sp)

		-- 2. côté client : LocalPlayer d'abord, puis ReplicatedFirst, puis le reste
		peer.running = true
		client.joined = true
		local cplayer = rawNew(peer, "Player")
		client.map[sp] = cplayer
		client.rev[cplayer] = sp
		for k, v in P(sp) do
			if not isInst(v) then
				P(cplayer)[k] = v
			end
		end
		peer.localPlayer = cplayer
		setParent(cplayer, peer.services.Players)
		local pscripts = rawNew(peer, "PlayerScripts")
		setParent(pscripts, cplayer)
		client.playerScripts = pscripts
		-- PlayerModule de Roblox (module de contrôles / caméra), copié comme les autres scripts par défaut
		w.task.delay(w.opts.playerModuleDelay or 0.3, function()
			local pm = rawNew(peer, "ModuleScript")
			P(pm).Name = "PlayerModule"
			P(pm).Source =
				"local controls = {}\nfunction controls:Enable() end\nfunction controls:Disable() end\nfunction controls:GetMoveVector() return Vector3.zero end\nlocal pm = {}\nfunction pm:GetControls() return controls end\nfunction pm:GetCameras() return {} end\nreturn pm\n"
			setParent(pm, pscripts)
		end)

		local order = copts.joinOrder or REPLICATED
		for _, n in order do
			local ss = server.services[n]
			if ss then
				for _, ch in rawget(ss, "_ch") do
					if ch ~= sp then
						client:addSubtree(ch)
					end
				end
			end
		end
		for _, ch in rawget(sp, "_ch") do
			client:addSubtree(ch)
		end
		-- ReplicatedFirst arrive immédiatement (avant tout le reste)
		local rfDone = {}
		for idx, op in client.queue do
			if op.kind == "add" then
				local cur = op.s
				local inRF = false
				while cur do
					if rawget(cur, "_c") == "ReplicatedFirst" then
						inRF = true
						break
					end
					cur = rawget(cur, "_par")
				end
				if inRF then
					client:deliverAdd(op.s)
					rfDone[idx] = true
				end
			end
		end
		local rest = {}
		for idx, op in client.queue do
			if not rfDone[idx] then
				table.insert(rest, op)
			end
		end
		client.queue = rest
		client.qHead = 1

		-- 3. StarterPlayerScripts → PlayerScripts : copié enfant par enfant, chaque LocalScript démarre dès qu'il est posé
		local sps = I.FindFirstChild(server.services.StarterPlayer, "StarterPlayerScripts")
		if sps then
			w.task.spawn(function()
				-- attend que tout le sous-arbre soit arrivé chez le client
				local function complete(s): boolean
					if not client.map[s] then
						return false
					end
					for _, ch in rawget(s, "_ch") do
						if not complete(ch) then
							return false
						end
					end
					return true
				end
				while not complete(sps) do
					w.task.wait()
				end
				local csps = client.map[sps]
				local kids = table.clone(rawget(csps, "_ch"))
				local orderMode = copts.scriptOrder or w.opts.scriptOrder or "scriptsFirst"
				if orderMode == "reverse" then
					local rev = {}
					for i = #kids, 1, -1 do
						table.insert(rev, kids[i])
					end
					kids = rev
				elseif orderMode == "scriptsFirst" then
					-- ordre hostile : les LocalScript d'abord, leurs modules voisins ensuite (c'est l'ordre qui a cassé en Studio)
					table.sort(kids, function(a, b)
						local la, lb = rawget(a, "_c") == "LocalScript", rawget(b, "_c") == "LocalScript"
						if la ~= lb then
							return la
						end
						return rawget(a, "_id") < rawget(b, "_id")
					end)
				end
				for _, kid in kids do
					local copy = I.Clone(kid)
					if copy then
						setParent(copy, pscripts)
					end
					if w.opts.playerScriptsGap ~= 0 then
						w.task.wait(w.opts.playerScriptsGap or 0)
					end
				end
				client.playerScriptsDone = w.now
			end)
		end
		return client
	end

	function E.removePlayer(w, sp)
		local server = w.server
		local client = w.clientOf and w.clientOf[sp]
		if rawget(sp, "_par") == nil then
			return
		end
		server.services.Players.PlayerRemoving:_fire(sp)
		local char = P(sp).Character
		if char then
			E.destroy(char)
		end
		w.task.defer(function()
			E.destroy(sp)
		end)
		if client then
			client.peer.active = false
			client.left = true
			local idx = table.find(w.clients, client)
			if idx then
				table.remove(w.clients, idx)
			end
		end
	end

	------------------------------------------------------------------------------------------------------------------
	-- Remotes
	------------------------------------------------------------------------------------------------------------------
	local function sanitize(v, mapInst, depth: number, w)
		if depth > 40 then
			return nil
		end
		local t = type(v)
		if t == "table" then
			if isInst(v) then
				return mapInst(v)
			end
			if rawget(v, "_emuType") then
				return v
			end
			local out = {}
			local arr, dict = 0, 0
			for k in v do
				if type(k) == "number" then
					arr += 1
				else
					dict += 1
				end
			end
			if arr > 0 and dict > 0 then
				w:note("table mixte (indices numériques ET clés) envoyée par remote : la partie clés est perdue par Roblox")
			end
			for k, x in v do
				if type(k) == "string" or type(k) == "number" then
					if not (arr > 0 and dict > 0 and type(k) ~= "number") then
						out[k] = sanitize(x, mapInst, depth + 1, w)
					end
				else
					w:note("clé de table non sérialisable envoyée par remote (" .. E.typeof(k) .. ")")
				end
			end
			return out
		elseif t == "function" or t == "thread" then
			w:note("fonction ou thread envoyé par remote (devient nil)")
			return nil
		end
		return v
	end
	local function packArgs(w, mapInst, ...)
		local args = table.pack(...)
		for i = 1, args.n do
			args[i] = sanitize(args[i], mapInst, 0, w)
		end
		return args
	end

	local function clientOfPeer(inst)
		return rawget(inst, "_peer").client
	end

	-- File d'attente côté récepteur tant qu'aucun gestionnaire n'est connecté (comportement de Roblox).
	local function fireQueued(inst, sigName: string, args)
		local sig = inst[sigName]
		if sig:_count() == 0 then
			local q = rawget(inst, "_rq")
			if not q then
				q = {}
				rawset(inst, "_rq", q)
				sig._onConnect = function(s)
					local pending = rawget(inst, "_rq")
					if pending and #pending > 0 then
						rawset(inst, "_rq", {})
						rawget(inst, "_peer").world:defer(function()
							for _, a in pending do
								s:_fire(table.unpack(a, 1, a.n))
							end
						end)
					end
				end
			end
			if #q >= 256 then
				W(inst):note("file d'un RemoteEvent sans gestionnaire saturée (256) : évènements perdus", fullName(inst))
				return
			end
			table.insert(q, args)
			return
		end
		sig:_fire(table.unpack(args, 1, args.n))
	end

	for _, cls in { "RemoteEvent", "UnreliableRemoteEvent" } do
		local RE = impl(cls)
		function RE.FireServer(self, ...)
			local client = clientOfPeer(self)
			if not client then
				error("FireServer can only be called from the client", 2)
			end
			local w = client.world
			local s = client.rev[self]
			if not s then
				w:note("FireServer sur un RemoteEvent créé côté client (jamais reçu par le serveur)", fullName(self))
				return
			end
			local args = packArgs(w, function(i)
				return client.rev[i]
			end, ...)
			client.remoteUp = (client.remoteUp or 0) + 1
			w.task.delay(client.latency, function()
				if rawget(s, "_destroyed") or rawget(client.player, "_par") == nil then
					return
				end
				fireQueued(s, "OnServerEvent", table.pack(client.player, table.unpack(args, 1, args.n)))
			end)
		end
		function RE.FireClient(self, player, ...)
			if rawget(self, "_peer").kind ~= "server" then
				error("FireClient can only be called from the server", 2)
			end
			if not isInst(player) or rawget(player, "_c") ~= "Player" then
				error("FireClient: player argument must be a Player object", 2)
			end
			local w = W(self)
			local client = w.clientOf and w.clientOf[player]
			if not client or client.left then
				return
			end
			local args = packArgs(w, function(i)
				return client.map[i]
			end, ...)
			client.remoteDown = (client.remoteDown or 0) + 1
			local s = self
			client:enqueue({
				kind = "fire",
				fn = function()
					local c = client.map[s]
					if not c then
						-- la remote n'est pas encore répliquée chez ce client : l'évènement attend son arrivée
						local tries = 0
						local function retry()
							tries += 1
							local cc = client.map[s]
							if cc then
								fireQueued(cc, "OnClientEvent", args)
							elseif tries < 600 and not rawget(s, "_destroyed") then
								w.task.delay(0.1, retry)
							end
						end
						w.task.delay(0.1, retry)
						return
					end
					fireQueued(c, "OnClientEvent", args)
				end,
			})
		end
		function RE.FireAllClients(self, ...)
			if rawget(self, "_peer").kind ~= "server" then
				error("FireAllClients can only be called from the server", 2)
			end
			for _, pl in PS.GetPlayers(rawget(self, "_peer").services.Players) do
				RE.FireClient(self, pl, ...)
			end
		end
	end
	local prevHook = E.SIGNAL_HOOK
	prevHook.OnServerEvent = function(inst)
		if rawget(inst, "_peer").kind ~= "server" then
			error("OnServerEvent can only be used on the server", 3)
		end
	end
	prevHook.OnClientEvent = function(inst)
		if rawget(inst, "_peer").kind ~= "client" then
			error("OnClientEvent can only be used on the client", 3)
		end
	end
	E.CALLBACK_HOOK = {
		OnServerInvoke = function(inst)
			if rawget(inst, "_peer").kind ~= "server" then
				error("OnServerInvoke can only be set on the server", 3)
			end
		end,
		OnClientInvoke = function(inst)
			if rawget(inst, "_peer").kind ~= "client" then
				error("OnClientInvoke can only be set on the client", 3)
			end
		end,
		ProcessReceipt = function(inst)
			if rawget(inst, "_peer").kind ~= "server" then
				error("ProcessReceipt can only be set on the server", 3)
			end
		end,
	}
	local RFn = impl("RemoteFunction")
	function RFn.InvokeServer(self, ...)
		local client = clientOfPeer(self)
		if not client then
			error("InvokeServer can only be called from the client", 2)
		end
		local w = client.world
		local s = client.rev[self]
		if not s then
			error("émulateur : InvokeServer sur une RemoteFunction locale", 2)
		end
		local args = packArgs(w, function(i)
			return client.rev[i]
		end, ...)
		local co = coroutine.running()
		w.task.delay(client.latency, function()
			local waited = 0
			while not rawget(s, "_cb").OnServerInvoke do
				w.task.wait(0.25)
				waited += 0.25
				if waited == 5 then
					w:note("InvokeServer sans OnServerInvoke après 5 s (attente infinie côté client)", fullName(s))
				end
				if waited > 600 then
					return
				end
			end
			local res = table.pack(pcall(rawget(s, "_cb").OnServerInvoke, client.player, table.unpack(args, 1, args.n)))
			w.task.wait(client.latency)
			if res[1] then
				local out = packArgs(w, function(i)
					return client.map[i]
				end, table.unpack(res, 2, res.n))
				w:resume(co, true, out)
			else
				w:logError(w:current(), res[2], "")
				w:resume(co, false, "InvokeServer : le rappel serveur a échoué")
			end
		end)
		local ok, out = coroutine.yield()
		if not ok then
			error(out, 2)
		end
		return table.unpack(out, 1, out.n)
	end

	------------------------------------------------------------------------------------------------------------------
	-- DataStore
	------------------------------------------------------------------------------------------------------------------
	local function dsCheck(self, w)
		local mode = w.opts.dataStore or "ok"
		if mode == "apiDisabled" then
			error("502: API Services rejected request with error. HTTP 403 (Forbidden)", 3)
		end
	end
	local function storable(v, path: string, depth: number)
		local t = type(v)
		if t == "string" or t == "boolean" or v == nil then
			return
		elseif t == "number" then
			if v ~= v or v == math.huge or v == -math.huge then
				error(("104: Cannot store %s in data store. Data stores can only accept valid UTF-8 characters."):format("nan/inf à " .. path), 4)
			end
			return
		elseif t == "table" and not isInst(v) and not rawget(v, "_emuType") then
			if depth > 60 then
				error("104: Cannot store cyclic table in data store.", 4)
			end
			local n, arr = 0, 0
			for k in v do
				n += 1
				if type(k) == "number" then
					arr += 1
				elseif type(k) ~= "string" then
					error(("104: Cannot store Dictionary in data store. Data stores can only accept valid UTF-8 characters. (clé %s à %s)"):format(E.typeof(k), path), 4)
				end
			end
			if arr > 0 and arr ~= n then
				error(("104: Cannot store Array in data store. Data stores can only accept valid UTF-8 characters. (table mixte à %s)"):format(path), 4)
			end
			if arr > 0 and arr ~= #v then
				error(("104: Cannot store Array in data store (tableau à trous à %s)"):format(path), 4)
			end
			for k, x in v do
				storable(x, path .. "." .. tostring(k), depth + 1)
			end
			return
		end
		error(("104: Cannot store %s in data store. Data stores can only accept valid UTF-8 characters."):format(E.typeof(v)), 4)
	end
	local function deep(v)
		if type(v) ~= "table" then
			return v
		end
		local out = {}
		for k, x in v do
			out[k] = deep(x)
		end
		return out
	end
	local function checkKey(key)
		if type(key) ~= "string" then
			error("invalid argument #1 (string expected, got " .. E.typeof(key) .. ")", 4)
		end
		if #key == 0 or #key > 50 then
			error("102: Key name can't be empty or exceed 50 character limit.", 4)
		end
	end
	local DSS = impl("DataStoreService")
	local function getStore(self, name, scope, ordered)
		local peer = rawget(self, "_peer")
		if peer.kind ~= "server" then
			error("DataStoreService: DataStore can't be accessed from client", 3)
		end
		local w = peer.world
		if (w.opts.dataStore or "ok") == "unpublished" then
			error("You must publish this place to the web to access DataStore.", 3)
		end
		if type(name) ~= "string" or #name == 0 or #name > 50 then
			error("101: DataStore name can't be empty or exceed 50 character limit.", 3)
		end
		w.dataStores = w.dataStores or {}
		local key = (if ordered then "O:" else "D:") .. name .. "/" .. tostring(scope or "global")
		local st = w.dataStores[key]
		if not st then
			st = rawNew(peer, if ordered then "OrderedDataStore" else "DataStore")
			rawset(st, "_data", {})
			rawset(st, "_ordered", ordered)
			w.dataStores[key] = st
		end
		return st
	end
	function DSS.GetDataStore(self, name, scope)
		return getStore(self, name, scope, false)
	end
	function DSS.GetOrderedDataStore(self, name, scope)
		return getStore(self, name, scope, true)
	end
	function DSS.GetGlobalDataStore(self)
		return getStore(self, "__global", nil, false)
	end
	function DSS.GetRequestBudgetForRequestType(self, t)
		if E.enumTypeName(t) ~= "DataStoreRequestType" then
			error("invalid argument #1 to 'GetRequestBudgetForRequestType' (DataStoreRequestType expected)", 2)
		end
		return 100
	end
	local GDS = impl("GlobalDataStore")
	local function latency(self)
		local w = W(self)
		w.dsCalls = (w.dsCalls or 0) + 1
		w.task.wait(w.opts.dataStoreLatency or 0.15)
		dsCheck(self, w)
		return w
	end
	function GDS.GetAsync(self, key)
		checkKey(key)
		latency(self)
		return deep(rawget(self, "_data")[key]), {}
	end
	function GDS.SetAsync(self, key, value)
		checkKey(key)
		if value == nil then
			error("105: Argument 2 missing or nil (SetAsync)", 2)
		end
		if rawget(self, "_ordered") and (type(value) ~= "number" or value % 1 ~= 0) then
			error("103: double is not allowed in data stores / OrderedDataStore : entier attendu", 2)
		end
		storable(value, key, 0)
		latency(self)
		rawget(self, "_data")[key] = deep(value)
	end
	function GDS.UpdateAsync(self, key, fn)
		checkKey(key)
		if type(fn) ~= "function" then
			error("invalid argument #2 to 'UpdateAsync' (function expected)", 2)
		end
		local w = latency(self)
		local data = rawget(self, "_data")
		local co = coroutine.create(fn)
		w.threads[co] = w:current() or {}
		local res = table.pack(coroutine.resume(co, deep(data[key]), {}))
		if not res[1] then
			error(res[2], 2)
		end
		if coroutine.status(co) ~= "dead" then
			error("Callbacks cannot yield (UpdateAsync : la fonction de transformation a cédé la main)", 2)
		end
		local new = res[2]
		if new == nil then
			return nil
		end
		if rawget(self, "_ordered") and (type(new) ~= "number" or new % 1 ~= 0) then
			error("103: OrderedDataStore : entier attendu", 2)
		end
		storable(new, key, 0)
		data[key] = deep(new)
		return deep(new), {}
	end
	function GDS.RemoveAsync(self, key)
		checkKey(key)
		latency(self)
		local data = rawget(self, "_data")
		local old = data[key]
		data[key] = nil
		return deep(old)
	end
	function GDS.IncrementAsync(self, key, delta)
		checkKey(key)
		latency(self)
		local data = rawget(self, "_data")
		data[key] = (data[key] or 0) + (delta or 1)
		return data[key]
	end
	local ODS = impl("OrderedDataStore")
	function ODS.GetSortedAsync(self, ascending, pageSize, minV, maxV)
		if type(ascending) ~= "boolean" then
			error("invalid argument #1 to 'GetSortedAsync' (boolean expected)", 2)
		end
		if type(pageSize) ~= "number" or pageSize < 1 or pageSize > 100 or pageSize % 1 ~= 0 then
			error("PageSize must be an integer within range [1, 100]", 2)
		end
		latency(self)
		local items = {}
		for k, v in rawget(self, "_data") do
			if (minV == nil or v >= minV) and (maxV == nil or v <= maxV) then
				table.insert(items, { key = k, value = v })
			end
		end
		table.sort(items, function(a, b)
			if a.value == b.value then
				return a.key < b.key
			end
			if ascending then
				return a.value < b.value
			end
			return a.value > b.value
		end)
		local pages = rawNew(rawget(self, "_peer"), "DataStorePages")
		rawset(pages, "_items", items)
		rawset(pages, "_page", 1)
		rawset(pages, "_size", pageSize)
		P(pages).IsFinished = #items <= pageSize
		return pages
	end
	local PG = impl("Pages")
	function PG.GetCurrentPage(self)
		local items, page, size = rawget(self, "_items"), rawget(self, "_page"), rawget(self, "_size")
		local out = {}
		for i = (page - 1) * size + 1, math.min(#items, page * size) do
			table.insert(out, { key = items[i].key, value = items[i].value })
		end
		return out
	end
	function PG.AdvanceToNextPageAsync(self)
		if P(self).IsFinished then
			error("No pages to advance to", 2)
		end
		W(self).task.wait(0.15)
		local page = rawget(self, "_page") + 1
		rawset(self, "_page", page)
		P(self).IsFinished = #rawget(self, "_items") <= page * rawget(self, "_size")
	end

	------------------------------------------------------------------------------------------------------------------
	-- Marketplace, InsertService
	------------------------------------------------------------------------------------------------------------------
	local MK = impl("MarketplaceService")
	function MK.UserOwnsGamePassAsync(self, userId, passId)
		if type(userId) ~= "number" or type(passId) ~= "number" then
			error("UserOwnsGamePassAsync : (number, number) attendus", 2)
		end
		local w = W(self)
		w.task.wait(0.2)
		if passId <= 0 then
			error("MarketplaceService:UserOwnsGamePassAsync() failed because HTTP 400 (identifiant de passe invalide)", 2)
		end
		return false
	end
	function MK.PlayerOwnsAsset(self)
		W(self).task.wait(0.2)
		return false
	end
	function MK.GetProductInfo(self, id, infoType)
		if type(id) ~= "number" then
			error("invalid argument #1 to 'GetProductInfo' (number expected)", 2)
		end
		if infoType ~= nil and E.enumTypeName(infoType) ~= "InfoType" then
			error("invalid argument #2 to 'GetProductInfo' (InfoType expected)", 2)
		end
		local w = W(self)
		w.task.wait(0.2)
		if id <= 0 then
			error("MarketplaceService:getProductInfo() failed because HTTP 400 (Bad Request)", 2)
		end
		return { Name = "Produit " .. id, Description = "", PriceInRobux = 99, IsForSale = false, ProductId = id, AssetId = id, Creator = { Id = 1, Name = "?" } }
	end
	MK.GetProductInfoAsync = MK.GetProductInfo
	local function prompt(self, sigName, player, id, ...)
		if not isInst(player) or rawget(player, "_c") ~= "Player" then
			error("Prompt : Player attendu en premier argument", 3)
		end
		if type(id) ~= "number" then
			error("Prompt : identifiant numérique attendu", 3)
		end
		local w = W(self)
		w.prompts = w.prompts or {}
		table.insert(w.prompts, { t = w.now, kind = sigName, id = id, from = rawget(self, "_peer").name })
		local extra = table.pack(...)
		w.task.delay(1, function()
			self[sigName]:_fire(player, id, false, table.unpack(extra, 1, extra.n))
		end)
	end
	function MK.PromptGamePassPurchase(self, player, id)
		prompt(self, "PromptGamePassPurchaseFinished", player, id)
	end
	function MK.PromptProductPurchase(self, player, id)
		prompt(self, "PromptProductPurchaseFinished", player, id)
	end
	function MK.PromptPurchase(self, player, id)
		prompt(self, "PromptPurchaseFinished", player, id)
	end
	local IS = impl("InsertService")
	function IS.LoadAsset(self, id)
		local peer = rawget(self, "_peer")
		if peer.kind ~= "server" then
			error("InsertService:LoadAsset can only be called from the server", 2)
		end
		if type(id) ~= "number" then
			error("invalid argument #1 to 'LoadAsset' (number expected, got " .. E.typeof(id) .. ")", 2)
		end
		local w = peer.world
		w.loadAssets = (w.loadAssets or 0) + 1
		w.task.wait(w.opts.loadAssetDelay or 0.3)
		if (w.opts.loadAsset or "fail") == "fail" then
			error("InsertService:LoadAsset() failed: HTTP 403 (Forbidden) / Asset is not trusted for this place", 2)
		end
		local container = rawNew(peer, "Model")
		P(container).Name = "Model"
		local model = rawNew(peer, "Model")
		P(model).Name = "Asset_" .. id
		local part = rawNew(peer, "MeshPart")
		P(part).Name = "Mesh"
		P(part).Size = Vector3.new(4, 4, 4)
		P(part).Anchored = false -- un modèle importé n'est pas forcément ancré
		setParent(part, model)
		P(model).PrimaryPart = part
		setParent(model, container)
		return container
	end

	return E
end
