--!strict
-- GlisseClient : boucle de glisse du joueur local.
-- PreSimulation : commandes -> GlissePhysics (raycasts sol, lancer de sphère obstacles) -> CFrame/vitesse de la
-- HumanoidRootPart (client propriétaire réseau : la position est répliquée) -> pose procédurale -> chrono local.
-- RenderStepped : caméra et HUD.
-- Le corps physique est en PlatformStand avec une force anti-gravité ; son groupe (GlisseRider) collisionne avec
-- le décor mais pas avec les autres skieurs. Le contrôleur décide seul de la trajectoire (déterministe, identique
-- aux tests Lune) ; les rayons de sol et d'obstacles utilisent le groupe GlisseRider (ils ignorent les skieurs).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local Mods = ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Glisse")
local Config = require(Mods:WaitForChild("GlisseConfig"))
local Physics = require(Mods:WaitForChild("GlissePhysics"))
local GlisseInput = require(Mods:WaitForChild("GlisseInput"))
local CameraMath = require(Mods:WaitForChild("GlisseCameraMath"))
local Chrono = require(Mods:WaitForChild("GlisseChrono"))
local Pose = require(Mods:WaitForChild("GlissePose"))
local Ground = require(Mods:WaitForChild("GlisseGround"))
local Zones = require(Mods:WaitForChild("GlisseZones"))
local Tricks = require(Mods:WaitForChild("GlisseTricks"))
local RemotesClient = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Client"))
local RNames = RemotesClient.Names
local STATE = { Ride = 0, Air = 1, Crash = 2 } -- codes de GlisseSetState (Remotes.Definitions)

local here = script.Parent
local Controls = require(here:WaitForChild("Controls"))
local CameraSystem = require(here:WaitForChild("CameraSystem"))
local GlisseAnimator = require(here:WaitForChild("GlisseAnimator"))
local GlisseHud = require(here:WaitForChild("GlisseHud"))
local GlisseEffects = require(here:WaitForChild("GlisseEffects"))
local Runtime = require(here:WaitForChild("GlisseRuntime"))
local TrickSystem = require(here:WaitForChild("TrickSystem"))
local Controllers = {
	ski = require(here:WaitForChild("SkiController")),
	snowboard = require(here:WaitForChild("SnowboardController")),
}

local settings = {
	discipline = "ski",
	assist = Config.assist.enabledByDefault,
	reduced = false,
	riding = true,
}

local session: any = nil

-- Zones de piste en données (neige profonde de Montagne). Même règle de chargement que TrackBootstrap.
local trackZones: any = nil
do
	local ok, err = pcall(function()
		local Tracks = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Tracks")) :: any
		local TrackKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TrackKit")) :: any
		local allowDev = RunService:IsStudio() or Workspace:GetAttribute("DevTracks") == true
		trackZones = Zones.new(Config, TrackKit, Tracks.list(allowDev))
	end)
	if not ok then
		warn("[Glisse] zones de piste non chargées : neige selon le matériau seulement. " .. tostring(err))
	end
end
local inputState = GlisseInput.new(Config)
local chrono = Chrono.new(Config)
local camera = CameraSystem.new(Config, CameraMath)
local animator = GlisseAnimator.new(Config, Pose)
local remoteDiscipline: RemoteEvent? = nil
local remoteState: RemoteEvent? = nil
local remoteRestart: RemoteEvent? = nil
local restartPending = false
local restartSentAt = 0
-- déclarés plus bas (session, état physique) ; appelés par les remotes serveur -> client
local placeAt: (Vector3, number?) -> ()
local placeAtRoot: (CFrame) -> ()
local lastSentState = -1
local lastSentAt = 0
local hud: any
local controls: any

-- Remotes du socle, récupérées indépendamment : une remote absente ne coupe pas les autres (mode dégradé local).
local function getRemote(name: string): RemoteEvent?
	local ok, r = pcall(RemotesClient.get, name)
	if not ok then
		warn("[Glisse] remote " .. name .. " indisponible : " .. tostring(r))
		return nil
	end
	return r :: RemoteEvent
end

task.spawn(function()
	remoteDiscipline = getRemote(RNames.GlisseSetDiscipline)
	if remoteDiscipline then
		remoteDiscipline:FireServer(if settings.riding then settings.discipline else "none")
	end
end)
task.spawn(function()
	remoteState = getRemote(RNames.GlisseSetState)
end)
local tricks = TrickSystem.new(Config, Tricks, Runtime)
task.spawn(function()
	tricks.remoteGrab = getRemote(RNames.GlisseTrickGrab)
end)
task.spawn(function()
	-- Retour au départ serveur seulement si la demande ET l'accusé existent ; sinon replacement local.
	local ask = getRemote(RNames.GlisseRestart)
	local ack = getRemote(RNames.GlisseRestartOk)
	if ask and ack then
		-- Départ imposé par le serveur (CFrame aux pieds, regard dans le sens de la descente)
		ack.OnClientEvent:Connect(function(cf: any)
			restartPending = false
			if typeof(cf) == "CFrame" then
				placeAt(cf.Position, Physics.yawOf(cf.LookVector))
			end
		end)
		remoteRestart = ask
	end
end)
task.spawn(function()
	-- Recalage AntiExploit (CFrame de la HumanoidRootPart) : on repart de là, vitesse nulle
	local corrected = getRemote(RNames.PositionCorrected)
	if corrected then
		corrected.OnClientEvent:Connect(function(cf: any)
			if typeof(cf) == "CFrame" then
				placeAtRoot(cf)
			end
		end)
	end
end)

local function playerModuleControls(enable: boolean)
	local ok, pm = pcall(function()
		return require(player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule", 5) :: any)
	end)
	if ok and pm then
		local c = pm:GetControls()
		if enable then
			c:Enable()
		else
			c:Disable()
		end
	end
end

-- Liste d'exclusion des rayons : tous les personnages (rafraîchie régulièrement).
local function characterList(): { Instance }
	local list = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	return list
end

local function findGates(): { any }
	local gates = {}
	local tc = Config.tracks
	local tracks = Workspace:FindFirstChild(tc.folder)
	if not tracks then
		return gates
	end
	local function add(part: BasePart, kind: string)
		table.insert(gates, Chrono.gateFromPart(kind, part.Position, part.CFrame.LookVector, part.CFrame.RightVector, part.Size))
	end
	-- Pistes Montagne : portes taguées (attribut Kind), LookVector = sens de la descente
	for _, g in CollectionService:GetTagged(tc.gateTag) do
		local kind = Chrono.kindFromTrackGate(Config, g:GetAttribute(tc.kindAttr))
		if g:IsA("BasePart") and kind and g:IsDescendantOf(tracks) then
			add(g, kind)
		end
	end
	-- Piste d'essai Glisse : portes nommées
	for _, d in tracks:GetDescendants() do
		local kind = d:IsA("BasePart") and Chrono.kindFromDevName(Config, d.Name)
		if kind then
			add(d :: BasePart, kind)
		end
	end
	return gates
end

local function startPoint(): (Vector3?, number?)
	local tracks = Workspace:FindFirstChild(Config.tracks.folder)
	local start = tracks and tracks:FindFirstChild(Config.tracks.devStartName, true)
	if start and start:IsA("BasePart") then
		return start.Position, Physics.yawOf(start.CFrame.LookVector)
	end
	return nil, nil
end

-- Lacet de trajectoire à partir de l'orientation du corps (planche : corps de profil)
local function travelYaw(rootCf: CFrame): number
	local controller = Controllers[settings.discipline]
	return Physics.wrapAngle(Physics.yawOf(rootCf.LookVector) - controller.bodyYaw(Config, { switch = false }))
end

local function newContext()
	return Physics.newContext(Config, Vector3, settings.discipline, settings.assist)
end

local function sendState(code: number)
	local now = os.clock()
	if code ~= lastSentState and now - lastSentAt >= Config.net.stateMinInterval and remoteState then
		lastSentState = code
		lastSentAt = now
		remoteState:FireServer(code)
	end
end

local function enterRide()
	local s = session
	if not s then
		return
	end
	local hum: Humanoid = s.humanoid
	hum.PlatformStand = true
	for _, st in { Enum.HumanoidStateType.FallingDown, Enum.HumanoidStateType.Ragdoll, Enum.HumanoidStateType.GettingUp } do
		hum:SetStateEnabled(st, false)
	end
	local animate = s.character:FindFirstChild("Animate")
	if animate and animate:IsA("LocalScript") then
		animate.Enabled = false
	end
	local animatorObj = hum:FindFirstChildOfClass("Animator")
	if animatorObj then
		for _, track in animatorObj:GetPlayingAnimationTracks() do
			track:Stop(0.1)
		end
	end
	playerModuleControls(false)
	-- force anti-gravité : la simulation Roblox n'ajoute pas de chute entre deux pas du contrôleur
	local att = Instance.new("Attachment")
	att.Name = "GlisseAntiGravAtt"
	att.Parent = s.root
	local vf = Instance.new("VectorForce")
	vf.Name = "GlisseAntiGrav"
	vf.Attachment0 = att
	vf.RelativeTo = Enum.ActuatorRelativeTo.World
	vf.ApplyAtCenterOfMass = true
	vf.Force = Vector3.new(0, s.root.AssemblyMass * Workspace.Gravity, 0)
	vf.Parent = s.root
	s.force, s.forceAtt = vf, att
	-- état physique repris là où se trouve le personnage
	s.ctx = newContext()
	local feet = s.root.Position - Vector3.new(0, s.rootOffset, 0)
	s.state = Physics.newState(s.ctx, feet, travelYaw(s.root.CFrame))
	Runtime._state = s.state
	Runtime._discipline = settings.discipline
	camera:enable()
	settings.riding = true
	if remoteDiscipline then
		remoteDiscipline:FireServer(settings.discipline)
	end
end

local function exitRide()
	local s = session
	settings.riding = false
	Runtime._discipline = "none"
	if not s then
		return
	end
	s.humanoid.PlatformStand = false
	for _, st in { Enum.HumanoidStateType.FallingDown, Enum.HumanoidStateType.Ragdoll, Enum.HumanoidStateType.GettingUp } do
		s.humanoid:SetStateEnabled(st, true)
	end
	local animate = s.character:FindFirstChild("Animate")
	if animate and animate:IsA("LocalScript") then
		animate.Enabled = true
	end
	if s.force then
		s.force:Destroy()
		s.forceAtt:Destroy()
		s.force = nil
	end
	animator:clear(s.character)
	camera:disable()
	playerModuleControls(true)
	if s.effects then
		s.effects:update(0, true)
	end
	if remoteDiscipline then
		remoteDiscipline:FireServer("none")
	end
end

placeAt = function(pos: Vector3, yaw: number?)
	local s = session
	if not s or not settings.riding then
		return
	end
	s.ctx = newContext()
	s.state = Physics.newState(s.ctx, pos, yaw or s.spawnYaw)
	Runtime._state = s.state
	Chrono.cancel(chrono)
	inputState = GlisseInput.new(Config)
	inputState.assist = settings.assist
	camera:enable()
end

placeAtRoot = function(rootCf: CFrame)
	local s = session
	if not s then
		return
	end
	if not settings.riding or not s.state then
		-- à pied : la CFrame du serveur s'applique telle quelle
		s.root.AssemblyLinearVelocity = Vector3.zero
		s.root.CFrame = rootCf
		return
	end
	placeAt(rootCf.Position - Vector3.new(0, s.rootOffset, 0), travelYaw(rootCf))
end

-- Retour au départ : le SERVEUR choisit la destination, ouvre la fenêtre AntiExploit puis répond (GlisseRestartOk) ;
-- le client ne se déplace qu'à réception. Une demande refusée (délai, à pied) reste sans réponse : on peut
-- redemander après restartAckTimeout. Sans socle (remotes absentes) : replacement local.
local function restart()
	if not session or (restartPending and os.clock() - restartSentAt < Config.net.restartAckTimeout) then
		return
	end
	if not remoteRestart then
		local pos, yaw = startPoint()
		placeAt(pos or session.spawnPos, yaw)
		return
	end
	restartPending = true
	restartSentAt = os.clock()
	remoteRestart:FireServer()
end

local function setDiscipline(name: string)
	if not Controllers[name] or name == settings.discipline then
		return
	end
	local s = session
	if s and s.state and (s.state.crashed or not s.state.grounded) then
		return -- pas de changement en l'air ou pendant une chute
	end
	settings.discipline = name
	Runtime._discipline = name
	if s and s.state then
		s.ctx = newContext()
		s.state.skid, s.state.edge, s.state.switch = 0, 0, false
	end
	if remoteDiscipline and settings.riding then
		remoteDiscipline:FireServer(name)
	end
end

local function onAction(action: string)
	if action == "restart" then
		if settings.riding then
			restart()
		end
	elseif action == "ski" or action == "snowboard" then
		setDiscipline(action)
	elseif action == "switchDiscipline" then
		setDiscipline(if settings.discipline == "ski" then "snowboard" else "ski")
	elseif action == "assist" then
		settings.assist = not settings.assist
		inputState.assist = settings.assist
		if session and session.ctx then
			session.ctx.assist = settings.assist
		end
	elseif action == "comfort" then
		settings.reduced = not settings.reduced
		camera.reduced = settings.reduced
	elseif action == "toggleRide" then
		if settings.riding then
			exitRide()
		else
			enterRide()
		end
	end
end

controls = Controls.new(Config, onAction)
controls.glisseInput = GlisseInput
hud = GlisseHud.new(Config, controls, onAction)
tricks.onText = function(txt: string)
	hud:text(txt)
end
task.spawn(function()
	-- score freestyle VALIDÉ PAR LE SERVEUR (fin de session)
	local res = getRemote(RNames.FreestyleResult)
	if res then
		res.OnClientEvent:Connect(function(payload: any)
			hud:freestyleResult(payload)
		end)
	end
end)

local function onCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not humanoid or not root or (session and session.character == character) then
		return -- double appel (CharacterAdded + personnage déjà présent) : une seule session
	end
	if session and session.effects then
		session.effects:destroy()
	end
	local rootOffset = if humanoid.RigType == Enum.HumanoidRigType.R15 then humanoid.HipHeight + root.Size.Y / 2 else root.Size.Y / 2 + 2
	local list = characterList()
	local sample, params = Ground.newSampler(Config, list, trackZones, Zones)
	session = {
		character = character,
		humanoid = humanoid,
		root = root,
		rootOffset = rootOffset,
		sample = sample,
		params = params,
		spawnPos = root.Position - Vector3.new(0, rootOffset, 0),
		spawnYaw = Physics.yawOf(root.CFrame.LookVector),
		gates = findGates(),
		refresh = 0,
		effects = GlisseEffects.new(root, rootOffset, Config),
		ctx = nil,
		state = nil,
	}
	camera:setIgnore(list)
	humanoid.Died:Once(function()
		if session and session.character == character then
			camera:disable()
		end
	end)
	if settings.riding then
		enterRide()
	elseif remoteDiscipline then
		-- le serveur met tout nouveau personnage à pied ; on lui confirme l'état courant
		remoteDiscipline:FireServer("none")
	end
end

player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end

-- Resynchronisation de la discipline (M4) : un envoi refusé par la limite de débit laisserait le serveur dans un
-- autre état que le client (mauvais groupe de collision, mauvaise limite AntiExploit). Contrôle toutes les 2 s.
task.spawn(function()
	while true do
		task.wait(2)
		local s = session
		if s and remoteDiscipline and s.character.Parent then
			local desired = if settings.riding then settings.discipline else "none"
			if s.character:GetAttribute("GlisseDiscipline") ~= desired then
				remoteDiscipline:FireServer(desired)
			end
		end
	end
end)
local function watchCharacters(p: Player)
	p.CharacterAdded:Connect(function()
		if session then
			session.refresh = 0 -- liste d'exclusion des rayons mise à jour à la prochaine image
		end
	end)
end
Players.PlayerAdded:Connect(watchCharacters)
for _, p in Players:GetPlayers() do
	watchCharacters(p)
end

local UP = Vector3.yAxis
local tumble = 0

RunService.PreSimulation:Connect(function(dt: number)
	animator:updateOthers(player, dt)
	local s = session
	if not s or not settings.riding or not s.state or not s.root.Parent or s.humanoid.Health <= 0 then
		return
	end
	-- rafraîchissement périodique (nouveaux joueurs, portes de chrono posées par la session Montagne)
	s.refresh -= dt
	if s.refresh <= 0 then
		s.refresh = 2
		local list = characterList()
		s.params.FilterDescendantsInstances = list
		camera:setIgnore(list)
		s.gates = findGates()
	end

	-- Verrou de départ de course (attribut posé par le serveur pendant le compte à rebours) : la physique est suspendue, le
	-- coureur reste sur la ligne (ni entrées ni glissement) jusqu'au signal.
	if s.character:GetAttribute("RaceLocked") == true then
		return
	end

	local st = s.state
	local raw = controls:read()
	local inp = GlisseInput.update(inputState, raw, dt)
	tricks:update(raw, inp, st, dt) -- rotation de figure (modificateur) et grab
	inp.spin = Runtime.spinAxis
	Runtime.spinAxis = 0 -- consommée à chaque image (le TrickSystem la renouvelle)
	local prev = st.pos
	local events = Physics.step(s.ctx, st, inp, s.sample, dt)

	-- obstacles (murs, arbres) le long du déplacement
	local move = st.pos - prev
	local n = Ground.obstacle(Config, s.params, prev + UP * 2.2, move, 1.1)
	if n then
		Physics.collide(s.ctx, st, n, events)
		st.pos = prev
	end
	-- sécurité : chute hors du monde
	if st.pos.Y < Workspace.FallenPartsDestroyHeight + 40 then
		restart()
		return
	end

	-- orientation du corps
	local _, up, right = Physics.frame(s.ctx, st)
	local controller = Controllers[settings.discipline]
	local base = CFrame.fromMatrix(st.pos, right, up)
	local cf
	if st.crashed then
		tumble += st.speed * dt * 0.08
		cf = base * CFrame.new(0, 1.4, 0) * CFrame.Angles(-math.pi / 2 + math.sin(tumble) * 0.3, 0, math.sin(tumble * 0.7) * 0.6)
	else
		tumble = 0
		cf = base * CFrame.Angles(0, controller.bodyYaw(Config, st), 0) * CFrame.new(0, s.rootOffset, 0)
	end
	s.root.CFrame = cf
	s.root.AssemblyLinearVelocity = st.vel
	s.root.AssemblyAngularVelocity = Vector3.zero
	animator:apply(s.character, st, settings.discipline, dt)

	-- effets
	local snow = Config.snowTypes[st.snow] or Config.snowTypes[Config.defaultSnow]
	s.effects:update(controller.spray(st, snow), not st.grounded or st.crashed, st.snow, st.speed)

	-- chrono local (portes franchies entre deux positions de pieds)
	local now = os.clock()
	for _, g in s.gates do
		if Chrono.crossed(g, prev + UP * 2, st.pos + UP * 2) then
			if g.kind == "start" then
				Chrono.start(chrono, now)
				hud:message("start")
				Runtime.events:fire({ type = "chrono_start" }, st)
			elseif g.kind == "split" then
				Chrono.split(chrono, now)
			else
				local prevBest = chrono.best
				local t = Chrono.finish(chrono, now)
				if t then
					hud:message(if prevBest == nil or t < prevBest then "newBest" else "finish", Chrono.format(t))
					Runtime.events:fire({ type = "chrono_finish", time = t }, st)
				end
			end
		end
	end
	Chrono.update(chrono, now)

	tricks:onEvents(events, st)
	-- événements physiques
	for _, e in events do
		if e.type == "land" then
			camera:kick(math.clamp(e.impact / 70, 0, 1))
			s.effects:burst(10 + e.impact * 0.4)
			if e.switch then
				hud:message("switch")
			end
		elseif e.type == "crash" then
			camera:kick(1)
			s.effects:burst(30)
			hud:message("crash")
		elseif e.type == "nan_recovered" then
			warn("[Glisse] état numérique invalide corrigé")
		end
		Runtime.events:fire(e, st)
	end
	sendState(if st.crashed then STATE.Crash elseif st.grounded then STATE.Ride else STATE.Air)
end)

RunService:BindToRenderStep("GlisseCamera", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
	local s = session
	if s and settings.riding and s.state and s.root.Parent then
		camera:orbit(controls:takeOrbit())
		camera:update(s.root.Position - Vector3.new(0, s.rootOffset * 0.5, 0), s.state, dt)
	end
	hud:update(dt, s and s.state, Chrono.format(chrono.elapsed), Chrono.format(chrono.best), settings)
end)
