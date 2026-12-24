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
	-- R6 (documentation Roblox, « Avatar character specifications ») : 6 pièces + HumanoidRootPart ; RootJoint est dans
	-- HumanoidRootPart, les 5 autres Motor6D dans Torso. C0 / C1 : valeurs classiques du rig R6 (repères tournés), citées de
	-- mémoire : incertitude notée dans le rapport (elles ne servent qu'aux scripts qui lisent C0, ex. Emotes/EmoteRig).
	local R6 = {
		{ "HumanoidRootPart", { 2, 2, 1 }, nil, nil, 0 },
		{ "Torso", { 2, 2, 1 }, "HumanoidRootPart", "RootJoint", 0, "HumanoidRootPart" },
		{ "Head", { 2, 1, 1 }, "Torso", "Neck", 1.5, "Torso" },
		{ "Left Arm", { 1, 2, 1 }, "Torso", "Left Shoulder", 0, "Torso", -1.5 },
		{ "Right Arm", { 1, 2, 1 }, "Torso", "Right Shoulder", 0, "Torso", 1.5 },
		{ "Left Leg", { 1, 2, 1 }, "Torso", "Left Hip", -2, "Torso", -0.5 },
		{ "Right Leg", { 1, 2, 1 }, "Torso", "Right Hip", -2, "Torso", 0.5 },
	}
	local R6_JOINT = {
		RootJoint = { { 0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0 }, { 0, 0, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0 } },
		Neck = { { 0, 1, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0 }, { 0, -0.5, 0, -1, 0, 0, 0, 0, 1, 0, 1, 0 } },
		["Left Shoulder"] = { { -1, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0 }, { 0.5, 0.5, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0 } },
		["Right Shoulder"] = { { 1, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0 }, { -0.5, 0.5, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0 } },
		["Left Hip"] = { { -1, -1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0 }, { -0.5, 1, 0, 0, 0, -1, 0, 1, 0, 1, 0, 0 } },
		["Right Hip"] = { { 1, -1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0 }, { 0.5, 1, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0 } },
	}
	-- Décalage latéral des membres du R15 (bras ±1,5 ; jambes ±0,5), pour que la pose de repos ne soit pas dégénérée.
	local R15_X = { Left = -1, Right = 1 }
	local function sideX(name: string): number
		local side = if string.sub(name, 1, 4) == "Left" then "Left" elseif string.sub(name, 1, 5) == "Right" then "Right" else nil
		if not side then
			return 0
		end
		local limb = string.find(name, "Arm", 1, true) or string.find(name, "Hand", 1, true)
		return R15_X[side] * (if limb then 1.5 else 0.5)
	end
	E.HIP = 3 -- hauteur du centre du HumanoidRootPart au-dessus du sol

	-- Variantes d'avatar (option par client `rig`, sinon option du monde, sinon R15) :
	--   "R15"             : rig complet (15 pièces + HumanoidRootPart, 15 Motor6D dont « Root » dans LowerTorso) ;
	--   "R6"              : 6 pièces, Motor6D « RootJoint » dans HumanoidRootPart, Humanoid.RigType = R6 ;
	--   "R15-sans-root"   : R15 dont LowerTorso est soudé à la racine par un Weld (aucun Motor6D « Root ») ;
	--   "R15-sans-bassin" : R15 sans LowerTorso (ni Root, ni Waist ; hanches et torse rattachés à la racine).
	-- Les deux dernières ne sont pas des avatars Roblox standards : elles servent à éprouver les replis du jeu.
	local function rigOf(peer, player): string
		local copts = rawget(player, "_copts")
		return (copts and copts.rig) or peer.world.opts.rig or "R15"
	end
	E.rigOf = rigOf

	local function buildCharacter(peer, player, pos)
		local kind = rigOf(peer, player)
		local r6 = kind == "R6"
		local rig = if r6 then R6 else R15
		local model = rawNew(peer, "Model")
		P(model).Name = P(player).Name
		local parts = {}
		for _, def in rig do
			local name = def[1]
			if kind == "R15-sans-bassin" and name == "LowerTorso" then
				continue
			end
			local part = rawNew(peer, if name == "HumanoidRootPart" or r6 then "Part" else "MeshPart")
			local pp = P(part)
			pp.Name = name
			pp.Size = Vector3.new(def[2][1], def[2][2], def[2][3])
			pp.CFrame = CFrame.new(pos + Vector3.new(def[7] or sideX(name), def[5], 0))
			pp.CanCollide = name == "HumanoidRootPart" or name == "UpperTorso" or name == "LowerTorso" or name == "Torso" or name == "Head"
			if name == "HumanoidRootPart" then
				pp.Transparency = 1
			end
			parts[name] = part
			rawset(part, "_par", model)
			table.insert(rawget(model, "_ch"), part)
			local parentName, jointName = def[3], def[4]
			if parentName then
				local jointClass = "Motor6D"
				if kind == "R15-sans-root" and jointName == "Root" then
					jointClass, jointName = "Weld", "RootWeld"
				elseif kind == "R15-sans-bassin" then
					if jointName == "Waist" then
						jointClass, jointName, parentName = "Weld", "RootWeld", "HumanoidRootPart"
					elseif parentName == "LowerTorso" then
						parentName = "UpperTorso"
					end
				end
				local parent = parts[parentName]
				local motor = rawNew(peer, jointClass)
				local mp = P(motor)
				mp.Name = jointName
				mp.Part0 = parent
				mp.Part1 = part
				local j6 = r6 and R6_JOINT[jointName]
				if j6 then
					mp.C0 = CFrame.new(table.unpack(j6[1]))
					mp.C1 = CFrame.new(table.unpack(j6[2]))
				else
					-- repos : C0 = position relative des centres, C1 = identité (Part1 = Part0 * C0 * Transform * C1⁻¹)
					mp.C0 = P(parent).CFrame:ToObjectSpace(pp.CFrame)
					mp.C1 = CFrame.new(0, 0, 0)
				end
				local holder = if def[6] then parts[def[6]] else part
				rawset(motor, "_par", holder)
				table.insert(rawget(holder, "_ch"), motor)
			end
		end
		local hum = rawNew(peer, "Humanoid")
		P(hum).RigType = if r6 then Enum.HumanoidRigType.R6 else Enum.HumanoidRigType.R15
		P(hum).HipHeight = if r6 then 0 else 2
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
		rawset(model, "_rigKind", kind)
		return model
	end

	-- Assemblage : les pièces reliées à la racine par Motor6D / Weld / WeldConstraint la suivent.
	--   Part1.CFrame = Part0.CFrame * C0 * Transform * C1⁻¹   (Motor6D ; Weld : sans Transform ; WeldConstraint : écart figé).
	-- Roblox le fait dans son solveur à chaque pas ; ici une fois par image, pour les personnages dont la racine ou une
	-- articulation a été écrite (`_poseDirty`). Motor6D.Transform n'est pas répliqué : côté serveur les articulations restent
	-- au repos. useTransform = false : pose de repos (serveur).
	local JOINT = { Motor6D = true, Weld = true, WeldConstraint = true, Motor = true }
	function E.solveCharacter(peer, model, useTransform: boolean)
		local root = I.FindFirstChild(model, "HumanoidRootPart")
		if not root then
			return 0
		end
		local joints = {}
		E.forDescendants(model, function(d)
			local cls = rawget(d, "_c")
			if JOINT[cls] and P(d).Enabled ~= false then
				local p0, p1 = P(d).Part0, P(d).Part1
				if p0 and p1 and not rawget(p0, "_destroyed") and not rawget(p1, "_destroyed") then
					if cls == "WeldConstraint" and rawget(d, "_rel") == nil then
						rawset(d, "_rel", E.partCF(p0):ToObjectSpace(E.partCF(p1)))
					end
					table.insert(joints, d)
				end
			end
		end)
		local done = { [root] = true }
		local moved = 0
		local progress = true
		while progress do
			progress = false
			for _, j in joints do
				local jp = P(j)
				local p0, p1 = jp.Part0, jp.Part1
				local from, to, forward
				if done[p0] and not done[p1] then
					from, to, forward = p0, p1, true
				elseif done[p1] and not done[p0] then
					from, to, forward = p1, p0, false
				end
				if to then
					local rel
					if rawget(j, "_c") == "WeldConstraint" then
						rel = rawget(j, "_rel")
					else
						local c0, c1 = jp.C0 or CFrame.new(0, 0, 0), jp.C1 or CFrame.new(0, 0, 0)
						local tr = if useTransform and rawget(j, "_c") == "Motor6D" then jp.Transform else nil
						rel = if tr then c0 * tr * c1:Inverse() else c0 * c1:Inverse()
					end
					local cf = if forward then E.partCF(from) * rel else E.partCF(from) * rel:Inverse()
					P(to).CFrame = cf
					if rawget(to, "_inWs") then
						E.indexPart(peer, to)
						if peer.kind == "server" then
							E.streamIndex(peer, to, true)
						end
					end
					done[to] = true
					moved += 1
					progress = true
				end
			end
		end
		return moved
	end

	-- Marque le personnage d'une racine ou d'une articulation qui vient d'être écrite.
	local function markPose(inst)
		local cur = rawget(inst, "_par")
		for _ = 1, 3 do
			if not cur then
				return
			end
			if rawget(cur, "_c") == "Model" then
				if rawget(cur, "_character") or I.FindFirstChildOfClass(cur, "Humanoid") then
					rawset(cur, "_poseDirty", true)
				end
				return
			end
			cur = rawget(cur, "_par")
		end
	end
	E.markPose = markPose
	for _, k in { "CFrame", "Position", "Orientation" } do
		local prev = SET[k]
		SET[k] = function(self, v)
			local handled = prev(self, v)
			if handled and P(self).Name == "HumanoidRootPart" then
				markPose(self)
			end
			return handled
		end
	end
	for _, k in { "Transform", "C0", "C1" } do
		SET[k] = function(self)
			if rawget(self, "_c") == "Motor6D" or rawget(self, "_c") == "Weld" then
				markPose(self)
			end
			return false
		end
	end

	-- Résout, en fin d'image, les personnages marqués : copie du client propriétaire (avec ses Transform), copie serveur (repos),
	-- puis copies des AUTRES clients (la racine pilotée par le propriétaire leur parvient par la réplication de la physique ;
	-- modélisée ici sans latence ; chacun y applique ses propres Transform, qui ne sont pas répliqués).
	function E.solveDirtyCharacters(w)
		for _, client in w.clients do
			local sp = client.player
			local schar = P(sp).Character
			if schar and not rawget(schar, "_destroyed") then
				local cchar = client.map[schar]
				local moved = rawget(schar, "_poseDirty") or (cchar and rawget(cchar, "_poseDirty"))
				if moved then
					rawset(schar, "_poseDirty", nil)
					E.solveCharacter(w.server, schar, false)
					if cchar and not rawget(cchar, "_destroyed") then
						rawset(cchar, "_poseDirty", nil)
						E.solveCharacter(client.peer, cchar, true)
					end
				end
				local sroot = I.FindFirstChild(schar, "HumanoidRootPart")
				for _, other in w.clients do
					if other ~= client then
						local ochar = other.map[schar]
						if ochar and not rawget(ochar, "_destroyed") and (moved or rawget(ochar, "_poseDirty")) then
							rawset(ochar, "_poseDirty", nil)
							local oroot = sroot and other.map[sroot]
							if oroot then
								P(oroot).CFrame = P(sroot).CFrame
								if rawget(oroot, "_inWs") then
									E.indexPart(other.peer, oroot)
								end
							end
							E.solveCharacter(other.peer, ochar, true)
						end
					end
				end
			end
		end
	end

	-- Mort d'un personnage (documentation Roblox : Humanoid.Died, Humanoid.BreakJointsOnDeath, Players.RespawnTime,
	-- Players.CharacterAutoLoads). À Health = 0 : Died est tiré (services.luau), les articulations sont rompues si
	-- BreakJointsOnDeath (défaut true ; modélisé par la destruction des Motor6D : incertitude notée), puis, seulement si
	-- CharacterAutoLoads est vrai, le personnage est rechargé après RespawnTime secondes (défaut 5). Avec
	-- CharacterAutoLoads = false (cas de ce jeu) Roblox ne fait RIEN de plus : c'est au jeu d'appeler LoadCharacter.
	function E.armDeath(peer, player, model)
		local w = peer.world
		local hum = I.FindFirstChildOfClass(model, "Humanoid")
		if not hum then
			return
		end
		rawset(hum, "_onDied", function()
			w.deaths = w.deaths or {}
			table.insert(w.deaths, { t = w.now, player = P(player).Name })
			if hum.BreakJointsOnDeath ~= false then
				for _, d in I.GetDescendants(model) do
					if rawget(d, "_c") == "Motor6D" then
						E.destroy(d)
					end
				end
			end
			local players = peer.services.Players
			if players.CharacterAutoLoads == true then
				w.task.delay(players.RespawnTime or 5, function()
					if rawget(player, "_par") ~= nil and P(player).Character == model then
						player:LoadCharacter()
					end
				end)
			end
		end)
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
		rawset(self, "_spawnCount", (rawget(self, "_spawnCount") or 0) + 1)
		E.armDeath(peer, self, model)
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
				if P(c).Name == "HumanoidRootPart" then
					E.markPose(c)
				end
				E.fireChanged(c, "CFrame")
				E.fireChanged(c, "Position")
				if self.peer.onMoved then
					self.peer.onMoved(c)
				end
			elseif k == "Position" or k == "Orientation" or k == "Rotation" then
				-- dérivés de CFrame : déjà couverts
			elseif k == "Character" then
				local oldChar = P(c).Character
				if oldChar ~= nil and oldChar ~= v and not rawget(oldChar, "_removingFired") then
					rawset(oldChar, "_removingFired", true)
					c.CharacterRemoving:_fire(oldChar)
				end
				P(c).Character = v
				E.fireChanged(c, "Character")
				if v then
					if c == self.peer.localPlayer then
						E.resetGuiOnSpawn(self.peer, oldChar ~= nil)
					end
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
			-- personnage d'un joueur : CharacterRemoving est tiré chez le client juste AVANT le retrait (documentation Roblox)
			local owner = rawget(c, "_c") == "Model" and rawget(s, "_character")
			local cowner = owner and self.map[owner]
			if cowner and P(cowner).Character == c and not rawget(c, "_removingFired") then
				rawset(c, "_removingFired", true)
				cowner.CharacterRemoving:_fire(c)
			end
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

	-- Réapparition côté client (documentation Roblox, LayerCollector.ResetOnSpawn et StarterGui.ResetPlayerGuiOnSpawn) :
	-- les LayerCollector de PlayerGui dont ResetOnSpawn est vrai (défaut) sont détruits ; ceux qui viennent de StarterGui y sont
	-- copiés de nouveau. Une interface créée par script avec ResetOnSpawn laissé à vrai disparaît donc à la réapparition.
	-- Incertitude : le moment exact (avant CharacterAdded) n'est pas documenté ; le résultat (interface détruite) l'est.
	function E.resetGuiOnSpawn(peer, respawn: boolean)
		local lp = peer.localPlayer
		local pg = lp and I.FindFirstChild(lp, "PlayerGui")
		if not pg or not respawn then
			return
		end
		local sg = peer.services.StarterGui
		if sg and sg.ResetPlayerGuiOnSpawn == false then
			return
		end
		for _, g in table.clone(rawget(pg, "_ch")) do
			if isA(g, "LayerCollector") and g.ResetOnSpawn ~= false then
				peer.world:note("ScreenGui détruit à la réapparition (ResetOnSpawn = true)", fullName(g))
				E.destroy(g)
			end
		end
		if sg then
			for _, g in rawget(sg, "_ch") do
				if isA(g, "LayerCollector") and g.ResetOnSpawn ~= false then
					local copy = I.Clone(g)
					if copy then
						setParent(copy, pg)
					end
				end
			end
		end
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
		rawset(sp, "_copts", copts)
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
		-- Profil de périphérique (tools/emu/services.luau, « Entrées ») : clavier-souris par défaut ; touch = tactile sans clavier ;
		-- gamepad = manette 1 branchée (en plus du clavier, sauf keyboard = false).
		peer.gamepad = copts.gamepad == true
		peer.keyboard = if copts.keyboard ~= nil then copts.keyboard == true else copts.touch ~= true
		peer.tenFoot = copts.tenFoot == true
		peer.guiInset = copts.guiInset -- Vector2 : hauteur de la barre supérieure (défaut 58 ; documentation GuiService:GetGuiInset)
		peer.safeInset = copts.safeInset -- { left, top, right, bottom } en pixels : encoche / coins arrondis (zone sûre)
		E.setupInput(peer)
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
			-- le personnage d'un joueur qui part est retiré : CharacterRemoving est tiré aussi dans ce cas (ordre exact par
			-- rapport à PlayerRemoving non documenté : incertitude notée)
			if not rawget(char, "_destroyed") then
				sp.CharacterRemoving:_fire(char)
			end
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
