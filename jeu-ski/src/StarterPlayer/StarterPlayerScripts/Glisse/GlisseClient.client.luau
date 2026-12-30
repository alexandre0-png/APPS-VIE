--!strict
-- GlisseClient : boucle de glisse du joueur local.
-- PreSimulation : commandes -> GlissePhysics (raycasts sol, lancer de sphère obstacles) -> CFrame/vitesse de la
-- HumanoidRootPart (client propriétaire réseau : la position est répliquée) -> pose procédurale -> chrono local.
-- RenderStepped : caméra et HUD.
-- Le corps physique est en PlatformStand avec une force anti-gravité ; son groupe (GlisseRider) collisionne avec
-- le décor mais pas avec les autres skieurs. Le contrôleur décide seul de la trajectoire (déterministe, identique
-- aux tests Lune) ; les rayons de sol et d'obstacles utilisent le groupe GlisseRider (ils ignorent les skieurs).
--
-- Contrat de contrôle avec le serveur et les autres systèmes (décisions pures : GlisseClientRules) :
--   - remontée (attribut OnLift) ou siège : la glisse se retire (ni CFrame, ni force, ni caméra) et se réinstalle à la
--     sortie, resynchronisée sur la CFrame courante ;
--   - zones NoGlide et attribut InMatch : passage automatique à pied, retour à la glisse en sortant (si le joueur glissait) ;
--   - tout déplacement imposé par le serveur (fin de remontée, départ de course, apparition, recalage AntiExploit
--     PositionCorrected) est adopté : état repris à la nouvelle position, orienté dans la direction donnée ;
--   - retour au départ : refus motivé du serveur (GlisseRestartDenied) affiché ; chute dans le vide : une demande de
--     secours, et la physique continue (jamais de personnage figé).
-- Réglages : attributs du joueur Ski_* posés par le menu (Interface/SettingsApply), suivis en direct.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")
local UserInputService = game:GetService("UserInputService")
local HapticService: any = nil
pcall(function()
	HapticService = game:GetService("HapticService")
end)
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
local Rules = require(Mods:WaitForChild("GlisseClientRules"))
local Messages = require(Mods:WaitForChild("GlisseMessages"))
local ScoreFx = require(Mods:WaitForChild("GlisseScoreFx"))
local HudLayout = require(Mods:WaitForChild("GlisseHudLayout"))
local Draft = require(Mods:WaitForChild("GlisseDraft"))
local Grind = require(Mods:WaitForChild("GlisseGrind"))
local AudioMix = require(Mods:WaitForChild("GlisseAudioMix"))
local AnimLink = require(Mods:WaitForChild("GlisseAnimLink")) :: any
local RootPose = require(Mods:WaitForChild("GlisseRootPose")) :: any
local ROOT_TYPES = { CFrame = CFrame, Vector3 = Vector3, up = Vector3.yAxis }
local Feedback = require(Mods:WaitForChild("GlisseFeedback")) :: any
local ConfigFolder = ReplicatedStorage:WaitForChild("Config")
local LinkConfig = require(ConfigFolder:WaitForChild("GlisseLink")) :: any
local PerfBudget = require(ConfigFolder:WaitForChild("PerfBudget")) :: any
local Limits = require(ConfigFolder:WaitForChild("Limits")) :: any
local Locale = require(ConfigFolder:WaitForChild("Locale")) :: any
-- Sons du jeu (source unique des identifiants et volumes) ; absent : glisse muette, sans erreur
local Sounds: any = nil
do
	local mod = ConfigFolder:WaitForChild("Sounds", 5)
	if mod and mod:IsA("ModuleScript") then
		local ok, m = pcall(require, mod)
		Sounds = if ok then m else nil
	end
end
local Text = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("Text")) :: any
local RemotesClient = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Client"))
local RNames = RemotesClient.Names
local STATE = { Ride = 0, Air = 1, Crash = 2 } -- codes de GlisseSetState (Remotes.Definitions)

local here = script.Parent
local Controls = require(here:WaitForChild("Controls"))
local CameraSystem = require(here:WaitForChild("CameraSystem"))
local GlisseAnimator = require(here:WaitForChild("GlisseAnimator"))
local GlisseHud = require(here:WaitForChild("GlisseHud"))
local GlisseEffects = require(here:WaitForChild("GlisseEffects"))
GlisseEffects.use(Feedback)
local GlisseAudio = require(here:WaitForChild("GlisseAudio"))
local Runtime = require(here:WaitForChild("GlisseRuntime"))
local TrickSystem = require(here:WaitForChild("TrickSystem"))
local PlayerControls = require(here:WaitForChild("PlayerControls")) :: any
local Controllers = {
	ski = require(here:WaitForChild("SkiController")),
	snowboard = require(here:WaitForChild("SnowboardController")),
}

-- Réglages effectifs (menu Interface -> attributs Ski_* ; touches de secours si l'interface est absente)
local settings = {
	discipline = "ski",
	assist = if Config.assist.enabledByDefault then "strong" else "off",
	reduced = false,
	sensitivity = 1,
	particleScale = 1,
	reduceEffects = false,
	cameraShake = true, -- secousses de caméra ; coupées, la vibration de la manette l'est aussi (accessibilité)
	wantRide = true, -- préférence du joueur (G / L3 / bouton)
	riding = true, -- état effectif (faux si à pied, volontairement ou dans une zone sans glisse)
}

local session: any = nil
local block: string? = nil -- raison de suspension courante (GlisseClientRules.ridingBlock)
local pendingClear = 0 -- contrôles consécutifs sans blocage (hystérésis de sortie de zone)
local pendingDiscipline: string? = nil -- changement demandé en l'air : appliqué à la réception

-- Interface (UIController) : HUD définitif, textes localisés, tutoriel. Optionnelle (mode dégradé sans elle).
local UIC: any = nil
local text = Text.new(Locale)
local function t(key: string, params: { [string]: any }?): string
	if UIC and type(UIC.text) == "function" then
		local ok, s = pcall(UIC.text, key, params)
		if ok and type(s) == "string" then
			return s
		end
	end
	return text:t(key, Locale.Default, params)
end

-- Zones de piste en données (neige profonde de Montagne). Même règle de chargement que TrackBootstrap.
local trackZones: any = nil
do
	local ok, err = pcall(function()
		local Tracks = require(ConfigFolder:WaitForChild("Tracks")) :: any
		local TrackKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TrackKit")) :: any
		local allowDev = Workspace:GetAttribute("DevTracks") == true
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

-- Budget de la glisse selon la qualité choisie (Config/PerfBudget.Glisse) ; appareil tactile plafonné.
local function glisseBudget(): any
	return (Feedback.budget(PerfBudget, player:GetAttribute("Ski_Quality"), UserInputService.TouchEnabled))
end

local budget = glisseBudget() -- relu par applyQuality (changement de qualité), jamais par image

-- Vibration de la manette : grand moteur = chocs, petit moteur = texture de carre et de dérapage (GlisseFeedback.haptic).
-- Seulement si la manette est la dernière entrée utilisée (pas de vibration d'une manette posée pendant qu'on joue au clavier).
local padActive = false
local touchActive = false -- dernière entrée = écran tactile (téléphone, tablette)
local function notePad(kind: any)
	local name = if typeof(kind) == "EnumItem" then kind.Name else ""
	if string.sub(name, 1, 7) == "Gamepad" then
		padActive, touchActive = true, false
	elseif name == "Keyboard" or name == "Touch" or string.sub(name, 1, 11) == "MouseButton" then
		padActive, touchActive = false, name == "Touch"
	end
end
pcall(function()
	notePad(UserInputService:GetLastInputType())
	UserInputService.LastInputTypeChanged:Connect(notePad)
end)
local hapticMem = Feedback.newHaptic()
local hapticOn = false
local function setMotors(large: number, small: number)
	local ok = pcall(function()
		local pad = Enum.UserInputType.Gamepad1
		if HapticService:IsVibrationSupported(pad) then
			HapticService:SetMotor(pad, Enum.VibrationMotor.Large, large)
			HapticService:SetMotor(pad, Enum.VibrationMotor.Small, small)
		end
	end)
	-- un ordre d'arrêt qui échoue laisse hapticOn vrai : il sera renvoyé
	if ok or large > 0 or small > 0 then
		hapticOn = large > 0 or small > 0
	end
end
-- Téléphone : HapticService ne connaît que les manettes ; un HapticEffect bref (GameplayCollision) marque les chocs (réception
-- forte, chute). La texture continue de la carre reste réservée à la manette. Créé au premier choc ; refusé : jamais retenté.
local phoneEffect: any = nil
local phoneBroken = false
local function phoneShock()
	if phoneBroken then
		return
	end
	local ok = pcall(function()
		if phoneEffect == nil then
			local e = Instance.new("HapticEffect")
			e.Name = "GlisseChoc"
			e.Type = Enum.HapticEffectType.GameplayCollision
			e.Parent = Workspace
			phoneEffect = e
		end
		phoneEffect:Play()
	end)
	phoneBroken = not ok
end
local function stopHaptics()
	hapticMem.large, hapticMem.small, hapticMem.sentLarge, hapticMem.sentSmall = 0, 0, 0, 0
	if hapticOn then
		setMotors(0, 0)
	end
end

local othersFx = GlisseEffects.Others.new(Config)
local restartFlow = Rules.newRestart()
local tutorial = Rules.newTutorial()
local menuBrake = Rules.newMenuBrake()
local draftLevel = 0 -- aspiration lissée (0..1)

-- Coureurs devant (en course) : positions et vitesses répliquées des autres skieurs proches.
local function draftTarget(s: any, st: any): number
	if s.character:GetAttribute(Config.draft.raceAttr) ~= true then
		return 0
	end
	local others = {}
	for _, p in Players:GetPlayers() do
		local c = p.Character
		local r = c and c:FindFirstChild("HumanoidRootPart") :: BasePart?
		-- seulement derrière un AUTRE coureur en course (jamais derrière un ami hors course servant de lièvre)
		if p ~= player and c and r and c:GetAttribute(Config.draft.raceAttr) == true and (r.Position - s.root.Position).Magnitude < Config.draft.range * 2 then
			table.insert(others, { pos = r.Position, vel = r.AssemblyLinearVelocity })
		end
	end
	if #others == 0 then
		return 0
	end
	return Draft.target(Config, { pos = s.root.Position, vel = st.vel }, others)
end
local remoteDiscipline: RemoteEvent? = nil
local remoteState: RemoteEvent? = nil
local remoteRestart: RemoteEvent? = nil
-- déclarés plus bas (session, état physique) ; appelés par les remotes serveur -> client
local placeAt: (Vector3, number?) -> ()
local placeAtRoot: (CFrame, boolean?) -> ()
local lastSentState = -1
local lastSentAt = 0
local hud: any
local controls: any

local function hudCall(name: string, ...: any)
	local h = UIC and UIC.Hud
	local fn = h and h[name]
	if type(fn) == "function" then
		pcall(fn, ...)
	end
end

local function notifyTutorial(action: string)
	if UIC and type(UIC.notifyAction) == "function" then
		pcall(UIC.notifyAction, action)
	end
end

local function cancelChrono()
	Chrono.cancel(chrono)
	hudCall("resetTimer")
end

-- Remotes du socle, récupérées indépendamment : une remote absente ne coupe pas les autres (mode dégradé local).
local function getRemote(name: string): RemoteEvent?
	local ok, r = pcall(RemotesClient.get, name)
	if not ok then
		warn("[Glisse] remote " .. name .. " indisponible : " .. tostring(r))
		return nil
	end
	return r :: RemoteEvent
end

local function fireDiscipline()
	if remoteDiscipline then
		remoteDiscipline:FireServer(if settings.riding then settings.discipline else "none")
	end
end

task.spawn(function()
	remoteDiscipline = getRemote(RNames.GlisseSetDiscipline)
	fireDiscipline()
end)
task.spawn(function()
	remoteState = getRemote(RNames.GlisseSetState)
end)
local tricks = TrickSystem.new(Config, Tricks, Runtime)
tricks.Grind = Grind

-- Rails et boîtes (tag Config.grind.tag) : géométrie par pièce, liste des rails proches rafraîchie régulièrement.
local railCache: { [Instance]: any } = {}
local nearbyRails: { any } = {}
local railCheck = 0
local function refreshRails(feet: Vector3)
	local list = {}
	for _, inst in CollectionService:GetTagged(Config.grind.tag) do
		if inst:IsA("BasePart") then
			local r = railCache[inst]
			if r == nil then
				r = Grind.railFromPart(Config, Vector3, inst.CFrame, inst.Size, inst:GetAttribute("Kind"), inst:GetFullName()) or false
				railCache[inst] = r
			end
			if r and (r.p0 - feet).Magnitude < r.length + Config.grind.nearRadius then
				table.insert(list, r)
			end
		end
	end
	nearbyRails = list
end
CollectionService:GetInstanceRemovedSignal(Config.grind.tag):Connect(function(inst)
	railCache[inst] = nil
end)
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
			Rules.restartAck(restartFlow)
			if typeof(cf) == "CFrame" then
				placeAt(cf.Position, Physics.yawOf(cf.LookVector))
			end
		end)
		remoteRestart = ask
	end
	-- Refus motivé : message localisé (délai restant, remontée, compétition, zone, hors piste)
	local denied = getRemote(RNames.GlisseRestartDenied)
	if denied then
		denied.OnClientEvent:Connect(function(reason: any, wait: any)
			local key, params = Rules.restartDenied(restartFlow, os.clock(), reason, wait)
			if hud then
				hud:message("denied", key, params)
			end
		end)
	end
end)
task.spawn(function()
	-- Recalage AntiExploit (CFrame de la HumanoidRootPart) : on repart de là, vitesse nulle
	local corrected = getRemote(RNames.PositionCorrected)
	if corrected then
		corrected.OnClientEvent:Connect(function(cf: any, reason: any)
			if typeof(cf) == "CFrame" then
				placeAtRoot(cf, not Rules.correctionIsBody(reason))
			end
		end)
	end
end)

-- Contrôles de marche de Roblox : résolus une seule fois, ici, hors de la boucle de physique (voir PlayerControls).
local walkControls = PlayerControls.new({
	starterPlayer = StarterPlayer,
	playerScripts = function(): Instance?
		return player:FindFirstChild("PlayerScripts")
	end,
	load = require :: any,
	spawn = task.spawn,
	wait = task.wait,
	warn = warn,
})
walkControls:start()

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

-- Portes de chrono : reconstruites seulement quand une porte apparaît ou disparaît (signaux), plus de balayage.
local gatesDirty = true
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
do
	local function dirty()
		gatesDirty = true
	end
	CollectionService:GetInstanceAddedSignal(Config.tracks.gateTag):Connect(dirty)
	CollectionService:GetInstanceRemovedSignal(Config.tracks.gateTag):Connect(dirty)
	local function watchTracks(folder: Instance)
		folder.DescendantAdded:Connect(function(d)
			if d:IsA("BasePart") and Chrono.kindFromDevName(Config, d.Name) then
				dirty()
			end
		end)
		folder.DescendantRemoving:Connect(function(d)
			if d:IsA("BasePart") and Chrono.kindFromDevName(Config, d.Name) then
				dirty()
			end
		end)
		dirty()
	end
	local existing = Workspace:FindFirstChild(Config.tracks.folder)
	if existing then
		watchTracks(existing)
	end
	Workspace.ChildAdded:Connect(function(c)
		if c.Name == Config.tracks.folder then
			watchTracks(c)
		end
	end)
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
-- Lu sur l'axe DROIT de la trajectoire (l'axe avant devient vertical pendant un salto) : même lecture que le serveur.
local function travelYaw(rootCf: CFrame): number
	local controller = Controllers[settings.discipline]
	local travel = rootCf * CFrame.Angles(0, -controller.bodyYaw(Config, { switch = false }), 0)
	local up: Vector3 = Vector3.new(0, 1, 0)
	local f = up:Cross(travel.RightVector)
	if f.Magnitude < 1e-6 then
		return Physics.yawOf(travel.LookVector)
	end
	return Physics.yawOf(f)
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

-- Installe la glisse sur le personnage (PlatformStand, force anti-gravité, état repris à la CFrame courante).
local function mountRide()
	local s = session
	if not s or s.mounted then
		return
	end
	s.mounted = true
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
	walkControls:set(false)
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
	-- état physique repris là où se trouve le personnage, vitesse nulle
	s.ctx = newContext()
	local feet = s.root.Position - Vector3.new(0, s.rootOffset, 0)
	s.state = Physics.newState(s.ctx, feet, travelYaw(s.root.CFrame))
	s.lastWritten = nil
	Runtime._state = s.state
	Runtime._discipline = settings.discipline
	inputState = GlisseInput.new(Config)
	inputState.assist = Physics.assistLevel(Config, settings.assist)
	inputState.turnAssist = settings.turnAssist == true
	camera:enable()
end

-- Retire la glisse. toWalk : rend les contrôles Roblox et l'animation (à pied) ; sinon le personnage reste sous le
-- contrôle d'un autre système (remontée, siège), qui gère lui-même PlatformStand.
-- Rend la marche (contrôles Roblox, animation, PlatformStand) ; sans effet de bord si elle est déjà rendue. Appelée
-- même quand la glisse est déjà retirée (fin de remontée directement en zone piétonne, siège puis zone).
local function restoreWalk(s: any)
	s.humanoid.PlatformStand = false
	local animate = s.character:FindFirstChild("Animate")
	if animate and animate:IsA("LocalScript") then
		animate.Enabled = true
	end
	walkControls:set(true)
end

local function unmountRide(toWalk: boolean)
	local s = session
	if not s then
		return
	end
	if toWalk then
		restoreWalk(s)
	end
	if not s.mounted then
		return
	end
	s.mounted = false
	for _, st in { Enum.HumanoidStateType.FallingDown, Enum.HumanoidStateType.Ragdoll, Enum.HumanoidStateType.GettingUp } do
		s.humanoid:SetStateEnabled(st, true)
	end
	if s.force then
		s.force:Destroy()
		s.forceAtt:Destroy()
		s.force = nil
	end
	s.state = nil
	Runtime._state = nil
	animator:clear(s.character)
	camera:disable()
	stopHaptics()
	if s.effects then
		s.effects:update(0, true)
	end
	if s.audio then
		s.audio:stopAll()
	end
end

-- Applique l'état effectif : glisse seulement si le joueur la veut et qu'aucun contexte ne l'interdit.
local function applyRideState()
	local s = session
	local shouldRide = settings.wantRide and Rules.keepsRide(block)
	local wasRiding = settings.riding
	settings.riding = shouldRide
	-- lus par Anim/FootAnim (animations à pied, chaussage des skis) : cosmétique seulement
	player:SetAttribute("Ski_Want", settings.wantRide == true)
	player:SetAttribute("Ski_Riding", shouldRide == true)
	Runtime._discipline = if shouldRide then settings.discipline else "none"
	if not s then
		return
	end
	if shouldRide then
		mountRide()
	else
		-- à pied et siège : contrôles rendus (sauter pour quitter un siège) ; remontée : LiftClient garde la main
		unmountRide(block ~= "lift")
		if wasRiding then
			cancelChrono()
			Rules.cancelRestart(restartFlow)
		end
	end
	-- sur la remontée le serveur garde la discipline (pose et groupe) ; à pied : « none »
	if wasRiding ~= shouldRide and (shouldRide or block == nil or Rules.blockIsWalk(block)) then
		fireDiscipline()
	end
end

placeAt = function(pos: Vector3, yaw: number?)
	local s = session
	if not s or not settings.riding or not s.mounted then
		return
	end
	s.ctx = newContext()
	s.state = Physics.newState(s.ctx, pos, yaw or s.spawnYaw)
	s.lastWritten = nil
	Runtime._state = s.state
	cancelChrono()
	inputState = GlisseInput.new(Config)
	inputState.assist = Physics.assistLevel(Config, settings.assist)
	inputState.turnAssist = settings.turnAssist == true
	camera:enable()
end

-- fromServerMove : true = téléportation serveur (LookVector = direction de la descente) ; false = recalage
-- AntiExploit (CFrame du corps, planche de profil).
placeAtRoot = function(rootCf: CFrame, fromServerMove: boolean?)
	local s = session
	if not s then
		return
	end
	if not settings.riding or not s.state then
		-- à pied ou glisse suspendue : la CFrame du serveur s'applique telle quelle
		s.root.AssemblyLinearVelocity = Vector3.zero
		s.root.CFrame = rootCf
		return
	end
	local yaw = if fromServerMove then Physics.yawOf(rootCf.LookVector) else travelYaw(rootCf)
	placeAt(rootCf.Position - Vector3.new(0, s.rootOffset, 0), yaw)
end

-- Retour au départ : le SERVEUR choisit la destination, ouvre la fenêtre AntiExploit puis répond (GlisseRestartOk) ou
-- refuse avec un motif (GlisseRestartDenied). Le client ne se déplace qu'à réception. Sans socle : replacement local.
local function restart()
	if not session then
		return
	end
	local r, wait = Rules.requestRestart(restartFlow, os.clock(), Config.net, remoteRestart ~= nil)
	if r == "local" then
		local pos, yaw = startPoint()
		placeAt(pos or session.spawnPos, yaw)
	elseif r == "send" and remoteRestart then
		remoteRestart:FireServer()
	elseif r == "cooldown" then
		hud:message("denied", "ui.glisse.restart_wait.hint", { s = wait })
	end
end

local function setDiscipline(name: string)
	if not Controllers[name] then
		return
	end
	local s = session
	if s and s.state and (s.state.crashed or not s.state.grounded) then
		pendingDiscipline = name -- appliqué à la prochaine réception (jamais de changement en l'air)
		return
	end
	pendingDiscipline = nil
	if name == settings.discipline then
		return
	end
	settings.discipline = name
	if settings.riding then
		Runtime._discipline = name
	end
	if s and s.state then
		s.ctx = newContext()
		s.state.skid, s.state.edge, s.state.switch = 0, 0, false
	end
	if remoteDiscipline and settings.riding then
		remoteDiscipline:FireServer(name)
	end
end

-- Choix de discipline : par l'interface quand elle existe (un seul état, persisté par le menu), sinon local.
local function chooseDiscipline(name: string)
	if UIC and UIC.Hud and type(UIC.Hud.setDiscipline) == "function" then
		pcall(UIC.Hud.setDiscipline, name) -- pose Ski_Discipline, appliqué par l'écouteur d'attribut
		notifyTutorial("choose_discipline")
	else
		setDiscipline(name)
	end
end

local function setAssist(level: string)
	settings.assist = level
	inputState.assist = Physics.assistLevel(Config, level)
	if session and session.ctx then
		Physics.setAssist(session.ctx, level)
	end
end

local function applyQuality()
	budget = glisseBudget()
	if session and session.effects then
		session.effects:setQuality(settings.particleScale, settings.reduceEffects)
		session.effects:setBudget(budget.maxRate, budget.maxBurst)
	end
	if session and session.audio then
		-- sons : dérapage selon l'angle, carre plus aiguë, puis plafond de boucles et de sons simultanés
		session.audio.shape = function(st: any, loops: any)
			local disc = Config.disciplines[settings.discipline]
			Feedback.audio(LinkConfig.feedback, st, loops, if disc then disc.skidMaxAngle else 0)
			Feedback.limitLoops(budget, loops, AudioMix.LOOPS)
		end
		session.audio.allow = function(role: string, playing: number): boolean
			return Feedback.allowOneShot(budget, playing, role)
		end
	end
	othersFx:setQuality(settings.particleScale, settings.reduceEffects)
	othersFx:setBudget(budget.maxEmitters - 2)
end

-- Attributs du menu (Interface/SettingsApply) : lus au démarrage et à chaque changement.
local SETTING_ATTRS = {
	"Ski_Discipline",
	"Ski_Assist",
	"Ski_CameraSensitivity",
	"Ski_ReduceCameraMotion",
	"Ski_ReduceEffects",
	"Ski_ParticleScale",
	"Ski_TurnAssist",
	"Ski_CameraShake",
	"Ski_Quality", -- budget de la glisse (Config/PerfBudget.Glisse) : relu par applyQuality
}
local function readSettings()
	local attrs = {}
	for _, name in SETTING_ATTRS do
		attrs[name] = player:GetAttribute(name)
	end
	local v = Rules.settingsFrom(Config, attrs)
	if v.discipline then
		setDiscipline(v.discipline)
	end
	if v.assist then
		setAssist(v.assist)
	end
	settings.sensitivity = v.cameraSensitivity
	settings.reduced = v.reduceCamera
	camera.reduced = v.reduceCamera
	camera.noShake = not v.cameraShake
	settings.cameraShake = v.cameraShake ~= false
	settings.turnAssist = v.turnAssist
	inputState.turnAssist = v.turnAssist
	settings.particleScale = v.particleScale
	settings.reduceEffects = v.reduceEffects
	applyQuality()
end
for _, name in SETTING_ATTRS do
	player:GetAttributeChangedSignal(name):Connect(readSettings)
end

local function onAction(action: string)
	if action == "restart" then
		if settings.riding then
			restart()
		end
	elseif action == "ski" or action == "snowboard" then
		chooseDiscipline(action)
	elseif action == "switchDiscipline" then
		chooseDiscipline(if (pendingDiscipline or settings.discipline) == "ski" then "snowboard" else "ski") -- 2e appui en l'air : annule le 1er
	elseif action == "assist" then
		if UIC == nil then -- secours sans interface (le menu Paramètres gère l'assistance)
			setAssist(if settings.assist == "off" then "strong" else "off")
		end
	elseif action == "comfort" then
		if UIC == nil then
			settings.reduced = not settings.reduced
			camera.reduced = settings.reduced
		end
	elseif action == "toggleRide" then
		if block ~= nil and not Rules.blockIsWalk(block) then
			return -- remontée, siège ou départ de course : rien à faire
		end
		if block ~= nil then
			-- zone piétonne : le bouton dit « Chausser », il ne doit jamais retirer les skis en silence (le débutant montait au tapis sans skis)
			settings.wantRide = true
			hud:message("info", "ui.glisse.zone_ready.hint")
			return
		end
		settings.wantRide = not settings.wantRide
		applyRideState()
	end
end

controls = Controls.new(Config, onAction)
controls.glisseInput = GlisseInput
hud = GlisseHud.new({ cfg = Config, controls = controls, onAction = onAction, Messages = Messages, ScoreFx = ScoreFx, HudLayout = HudLayout, t = t, external = false })
tricks.onTrick = function(trick: any, info: any)
	-- hors snowpark le serveur ne compte pas les figures : nom seulement, pas de chiffres trompeurs
	hud:trickLanded(trick, info, session ~= nil and session.inPark == true)
	Runtime.events:fire({ type = "trick", trick = trick }, session and session.state)
end
tricks.onComboBanked = function(value: number)
	if not (session and session.inPark) then
		return
	end
	hud:comboBanked(value)
	if session and session.audio then
		session.audio:event({ type = "combo_banked" })
	end
end
local comboLostAt = -math.huge
tricks.onComboLost = function(value: number)
	if not (session and session.inPark) then
		return
	end
	comboLostAt = os.clock()
	hud:comboLost(value) -- remplace le message de chute de la même image (un seul message, le plus utile)
	if session and session.audio then
		session.audio:event({ type = "combo_lost" })
	end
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
task.spawn(function()
	-- Interface : HUD définitif (chrono, vitesse, discipline), textes, tutoriel. Absente : HUD prototype.
	local mod = player:WaitForChild("PlayerScripts"):WaitForChild("UIController", 20)
	if mod and mod:IsA("ModuleScript") then
		local ok, m = pcall(require, mod)
		if ok and type(m) == "table" then
			UIC = m
			hud:setExternal(type(m.Hud) == "table")
			readSettings()
		end
	end
end)

local evaluateContextNow: (any) -> () -- défini après le test de zone

local function onCharacter(character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not humanoid or not root or (session and session.character == character) then
		return -- double appel (CharacterAdded + personnage déjà présent) : une seule session
	end
	if session then
		if session.effects then
			session.effects:destroy()
		end
		if session.audio then
			session.audio:destroy()
		end
	end
	-- nouveau personnage : chrono, demande de retour au départ et messages remis à zéro
	cancelChrono()
	Rules.cancelRestart(restartFlow)
	hud:clearMessages()
	block = nil
	pendingClear = 0
	local rootOffset = if humanoid.RigType == Enum.HumanoidRigType.R15 then humanoid.HipHeight + root.Size.Y / 2 else root.Size.Y / 2 + 2
	local list = characterList()
	local sample, params = Ground.newSampler(Config, list, trackZones, Zones)
	-- lecteur léger (hauteur + normale) pour l'animation ; lèvre : chaque point part de la hauteur du point précédent
	local probe = Ground.newProbe(Config, params)
	local function lipGround(x: number, z: number, ref: number): number?
		return (probe(x, ref, z))
	end
	session = {
		character = character,
		humanoid = humanoid,
		root = root,
		rootOffset = rootOffset,
		sample = sample,
		params = params,
		probe = probe,
		lipGround = lipGround,
		spawnPos = root.Position - Vector3.new(0, rootOffset, 0),
		spawnYaw = Physics.yawOf(root.CFrame.LookVector),
		gates = findGates(),
		refresh = 0,
		zoneCheck = 0,
		effects = GlisseEffects.new(root, rootOffset, Config),
		audio = GlisseAudio.new(Config, AudioMix, Sounds, root),
		mounted = false,
		lastWritten = nil :: Vector3?,
		ctx = nil,
		state = nil,
	}
	applyQuality()
	camera:setIgnore(list)
	humanoid.Died:Once(function()
		if session and session.character == character then
			camera:disable()
			if session.audio then
				session.audio:stopAll()
			end
		end
	end)
	settings.riding = false -- le serveur met tout nouveau personnage à pied : applyRideState renvoie l'état voulu
	evaluateContextNow(session) -- réapparition au village : à pied d'emblée, sans glisse furtive ni message
	applyRideState()
	if not settings.riding then
		fireDiscipline()
	end
end

-- Resynchronisation de la discipline (M4) : un envoi refusé par la limite de débit laisserait le serveur dans un
-- autre état que le client (mauvais groupe de collision, mauvaise limite AntiExploit). Contrôle toutes les 2 s.
task.spawn(function()
	while true do
		task.wait(2)
		local s = session
		if s and remoteDiscipline and s.character.Parent and (block == nil or Rules.blockIsWalk(block)) then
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

-- Zones sans glisse (même test de boîte que le serveur et AntiExploit)
local function inTagged(tag: string, pos: Vector3): boolean
	for _, zone in CollectionService:GetTagged(tag) do
		if zone:IsA("BasePart") then
			local lp = zone.CFrame:PointToObjectSpace(pos)
			local h = zone.Size / 2
			if math.abs(lp.X) <= h.X and math.abs(lp.Y) <= h.Y and math.abs(lp.Z) <= h.Z then
				return true
			end
		end
	end
	return false
end

local function contextOf(s: any): string?
	local liftAttr = Config.tracks.liftAttr
	return Rules.ridingBlock({
		onLift = s.character:GetAttribute(liftAttr) == true, -- écrivain unique : LiftService (personnage)
		seated = s.humanoid.SeatPart ~= nil,
		raceLocked = s.character:GetAttribute(Config.tracks.raceLockAttr) == true, -- écrivain unique : Compétitions
		inMatch = s.character:GetAttribute(Limits.InMatchAttribute) == true,
		noGlide = s.inZone == true,
	})
end

-- Contexte immédiat (nouveau personnage) : zone balayée tout de suite, suspension fixée sans hystérésis ni message.
evaluateContextNow = function(s: any)
	s.inZone = inTagged(Limits.NoGlideTag, s.root.Position - Vector3.new(0, s.rootOffset, 0))
	s.zoneCheck = Config.net.zoneCheckInterval
	block = contextOf(s)
	pendingClear = 0
end

-- Contexte du personnage -> suspension éventuelle. Attributs lus à chaque image (le signal de départ d'une course est
-- appliqué sans délai) ; zones NoGlide balayées toutes les zoneCheckInterval s ; sortie de zone avec hystérésis.
local function checkContext(s: any, dt: number)
	s.zoneCheck -= dt
	if s.zoneCheck <= 0 then
		s.zoneCheck = Config.net.zoneCheckInterval
		local feet = s.root.Position - Vector3.new(0, s.rootOffset, 0)
		s.inZone = inTagged(Limits.NoGlideTag, feet)
		-- snowpark (zone où le serveur compte les figures) : chiffres de score affichés seulement là
		s.inPark = inTagged(Config.freestyle.zoneTag, feet)
		if player:GetAttribute("Ski_InPark") ~= s.inPark then
			player:SetAttribute("Ski_InPark", s.inPark) -- lu par UIController : aide des touches et indice de figures
		end
		s.zoneTick = true
	end
	local reason = contextOf(s)
	local tick = s.zoneTick
	s.zoneTick = false
	if reason == block then
		pendingClear = 0
		return
	end
	if reason == nil and Rules.exitNeedsConfirm(block) then
		if tick then
			pendingClear += 1
		end
		if pendingClear < 2 then
			return -- sortie de zone confirmée au contrôle suivant (pas de bascule en bord de zone)
		end
	end
	pendingClear = 0
	local before = block
	block = reason
	if reason ~= nil and Rules.blockIsWalk(reason) and settings.wantRide and before == nil then
		hud:message("info", "ui.glisse.zone.hint")
	end
	applyRideState()
end

-- Personnages : branchés APRÈS toutes les définitions (onCharacter appelle evaluateContextNow ; un personnage déjà
-- présent est traité immédiatement)
player.CharacterAdded:Connect(onCharacter)
if player.Character then
	task.spawn(onCharacter, player.Character)
end
readSettings()

local UP = Vector3.yAxis
-- Liaison d'animation du joueur local : budget par qualité (Config/PerfBudget.Glisse), lecteur de sol, temps avant la lèvre
local animEnv: any = { probe = nil, rootOffset = 3, tLip = nil, rays = true }

RunService.PreSimulation:Connect(function(dt: number)
	animator:updateOthers(player, dt)
	local cam = Workspace.CurrentCamera
	othersFx:update(Players:GetPlayers(), player, if cam then cam.CFrame.Position else nil, dt)
	local s = session
	if not s or not s.root.Parent or s.humanoid.Health <= 0 then
		stopHaptics() -- mort, respawn : la manette ne reste jamais sur son dernier ordre
		return
	end
	checkContext(s, dt)
	if gatesDirty then
		gatesDirty = false
		s.gates = findGates()
	end
	if not settings.riding or not s.state or not s.mounted then
		stopHaptics()
		if s.audio then
			s.audio:update(nil, dt)
			-- à pied : pas dans la neige (vitesse horizontale, au sol)
			local v = s.root.AssemblyLinearVelocity
			local onFoot = block == nil or Rules.blockIsWalk(block) -- pas sur une remontée ni un siège
			s.audio:walk(Vector3.new(v.X, 0, v.Z).Magnitude, onFoot and s.humanoid.FloorMaterial ~= Enum.Material.Air, dt)
		end
		return
	end
	-- rafraîchissement périodique de la liste d'exclusion des rayons (nouveaux joueurs)
	s.refresh -= dt
	if s.refresh <= 0 then
		s.refresh = 2
		local list = characterList()
		s.params.FilterDescendantsInstances = list
		camera:setIgnore(list)
	end
	-- déplacement imposé par le serveur depuis la dernière image : adopté (jamais annulé par la physique locale)
	local st = s.state
	if s.lastWritten and Rules.externalMove(Config, (s.root.Position - s.lastWritten).Magnitude, st.speed, dt) then
		placeAtRoot(s.root.CFrame, true)
		st = s.state
	end
	-- verrou de départ (« hold ») : glisse installée mais figée sur la ligne, vitesse nulle, aucune entrée
	if Rules.blockKind(block) == "hold" then
		local hold = s.state
		hold.vel = Vector3.zero
		hold.speed = 0
		s.root.AssemblyLinearVelocity = Vector3.zero
		s.root.AssemblyAngularVelocity = Vector3.zero
		if s.lastWritten then
			s.root.CFrame = s.root.CFrame - s.root.Position + s.lastWritten
		end
		s.lastWritten = s.root.Position
		s.audio:update(nil, dt)
		stopHaptics()
		return
	end

	local raw = controls:read(dt)
	local inp = GlisseInput.update(inputState, raw, dt)
	-- menu ouvert : pas de pause (multijoueur), commandes neutralisées et freinage doux jusqu'à l'arrêt
	Rules.menuInput(menuBrake, Config, inp, player:GetAttribute("Ski_MenuOpen") == true, dt)
	-- aspiration derrière un coureur (course seulement) : traînée réduite, bornée
	draftLevel = Draft.smooth(Config, draftLevel, if st.grounded then draftTarget(s, st) else 0, dt)
	inp.draft = draftLevel
	tricks:update(raw, inp, st, dt) -- rotation de figure (modificateur) et grab
	inp.spin = Runtime.spinAxis
	Runtime.spinAxis = 0 -- consommée à chaque image (le TrickSystem la renouvelle)
	railCheck -= dt
	if railCheck <= 0 then
		railCheck = 0.25
		refreshRails(st.pos)
	end
	Physics.setRails(s.ctx, if #nearbyRails > 0 then nearbyRails else nil, Grind)
	local prev = st.pos
	local events = Physics.step(s.ctx, st, inp, s.sample, dt)
	-- grind en cours : compteur de points en direct (calcul local, le serveur valide à la sortie)
	if st.grind and st.grind.time >= Config.grind.minDuration then
		hud:grindLive(Grind.points(Config, st.grind.time, st.grind.rail.kind))
	else
		hud:grindLive(nil)
	end

	-- obstacles (murs, arbres) le long du déplacement
	local move = st.pos - prev
	local n = Ground.obstacle(Config, s.params, prev + UP * 2.2, move, 1.1)
	if n then
		Physics.collide(s.ctx, st, n, events)
		st.pos = prev
	end
	-- chute dans le vide : une demande de secours au serveur ; la simulation continue (réapparition au pire)
	if st.pos.Y < Workspace.FallenPartsDestroyHeight + Config.net.voidMargin then
		if remoteRestart and Rules.voidRescue(restartFlow, os.clock(), Config.net.voidCooldown) then
			remoteRestart:FireServer()
		elseif not remoteRestart then
			local pos, yaw = startPoint()
			placeAt(pos or s.spawnPos, yaw)
			stopHaptics()
			return
		end
	end
	-- discipline demandée en l'air : appliquée dès que les skis touchent la neige
	if pendingDiscipline and st.grounded and not st.crashed then
		setDiscipline(pendingDiscipline)
	end

	-- orientation du corps : repère de la physique, inclinaison visuelle lissée par la liaison d'animation, normale
	-- exacte de la physique, salto, chute orientée (Modules/Glisse/GlisseRootPose : même code rejoué contre le validateur)
	local controller = Controllers[settings.discipline]
	local link = animator:drive(s.character, st, settings.discipline, dt)
	local cf = RootPose.compose(ROOT_TYPES, Physics, AnimLink, LinkConfig, s.ctx, st, link, s.rootOffset, controller.bodyYaw(Config, st), dt)
	s.root.CFrame = cf
	s.root.AssemblyLinearVelocity = st.vel
	s.root.AssemblyAngularVelocity = Vector3.zero
	s.lastWritten = cf.Position
	-- lèvre d'un tremplin ou d'une crête devant : cherchée 10 fois par seconde, confirmée par deux recherches, décomptée entre
	animEnv.probe = s.probe
	animEnv.rootOffset = s.rootOffset
	animEnv.rays = budget.ikRays
	animEnv.tLip = AnimLink.lipTrack(link, LinkConfig, Config.world, st.grounded and not st.crashed and budget.lipRays, st.pos.X, st.pos.Y, st.pos.Z, st.vel.X, st.vel.Z, s.lipGround, dt)
	animator:apply(s.character, st, settings.discipline, dt, tricks.grab, animEnv)

	-- effets et sons
	local snow = Config.snowTypes[st.snow] or Config.snowTypes[Config.defaultSnow]
	-- gerbe : la plus forte de la règle de la discipline et de la règle carre × vitesse / angle de dérapage
	local skidMax = Config.disciplines[settings.discipline].skidMaxAngle
	local sprayAmount = math.max(controller.spray(st, snow), Feedback.spray(LinkConfig.feedback, st, if snow then snow.spray else 0, skidMax))
	s.effects:update(sprayAmount, not st.grounded or st.crashed or st.grinding == true, st.snow, st.speed, st.carving)
	s.audio:update(st, dt)
	hudCall("setSpeed", st.speed)

	-- chrono local (portes franchies entre deux positions de pieds)
	local now = os.clock()
	for _, g in s.gates do
		if Chrono.crossed(g, prev + UP * 2, st.pos + UP * 2) then
			if g.kind == "start" then
				Chrono.start(chrono, now)
				hud:message("start", "ui.glisse.start.hint")
				hudCall("startTimer")
				notifyTutorial("start_run")
				local e = { type = "chrono_start" }
				s.audio:event(e)
				Runtime.events:fire(e, st)
			elseif g.kind == "split" then
				Chrono.split(chrono, now)
				s.audio:event({ type = "chrono_split" })
			else
				local prevBest = chrono.best
				local time = Chrono.finish(chrono, now)
				if time then
					local best = prevBest == nil or time < prevBest
					hud:message(if best then "newBest" else "finish", if best then "ui.glisse.new_best.hint" else "ui.glisse.finish.hint", { time = Chrono.format(time) })
					hudCall("stopTimer")
					local e = { type = "chrono_finish", time = time }
					s.audio:event(e)
					Runtime.events:fire(e, st)
				end
			end
		end
	end
	Chrono.update(chrono, now)

	tricks:onEvents(events, st)
	-- gestes du tutoriel (virer, freiner, sauter)
	for _, action in Rules.tutorialUpdate(tutorial, Config, inp, st, dt, events) do
		notifyTutorial(action)
	end
	-- événements physiques
	for _, e in events do
		if e.type == "land" then
			camera:kick(math.clamp(e.impact / 70, 0, 1))
			-- gerbe proportionnelle à l'impact ET à la vitesse
			s.effects:burst(Config.effects.landBurst + e.impact * 0.4 + st.speed * Config.effects.landBurstPerSpeed)
			if e.switch then
				hud:message("switch", "ui.glisse.switch.hint")
			end
		elseif e.type == "crash" then
			camera:kick(1)
			s.effects:burst(20 + st.speed * 0.2)
			if os.clock() - comboLostAt > 0.1 then
				hud:message("crash", "ui.glisse.crash.hint")
			end
		elseif e.type == "snow_stop" then
			-- arrêt neige : gerbe proportionnelle à la vitesse de départ
			s.effects:burst(Config.snowStop.burst + (e.peak or 0) * 0.4)
			camera:kick(0.25)
		elseif e.type == "nan_recovered" then
			warn("[Glisse] état numérique invalide corrigé")
		end
		s.audio:event(e)
		Feedback.hapticEvent(hapticMem, LinkConfig.feedback, e)
		if touchActive and settings.cameraShake and not settings.reduceEffects and Feedback.phoneShock(hapticMem, LinkConfig.feedback, e, now) then
			phoneShock()
		end
		Runtime.events:fire(e, st)
	end
	-- vibration : coupée avec les secousses de caméra (accessibilité) ou la réduction d'effets ; ordres à cadence bornée
	local large, small = Feedback.haptic(hapticMem, LinkConfig.feedback, st, skidMax, dt, padActive and settings.cameraShake and not settings.reduceEffects)
	if Feedback.hapticDue(hapticMem, budget, large, small, dt) then
		setMotors(large, small)
	end
	sendState(if st.crashed then STATE.Crash elseif st.grounded then STATE.Ride else STATE.Air)
end)

local function walkKey(): string
	local src = controls.lastSource
	return if src == "gamepad" then "L3" elseif src == "touch" then t("ui.glisse.ride.btn") else "G"
end

RunService:BindToRenderStep("GlisseCamera", Enum.RenderPriority.Camera.Value + 1, function(dt: number)
	local s = session
	if s and settings.riding and s.state and s.mounted and s.root.Parent then
		local dx, dy = controls:takeOrbit()
		camera:orbit(dx * settings.sensitivity, dy * settings.sensitivity)
		camera:update(s.root.Position - Vector3.new(0, s.rootOffset * 0.5, 0), s.state, dt)
	else
		controls:takeOrbit() -- rien ne s'accumule pendant la marche ou la remontée
	end
	hud:update(dt, {
		state = if s and s.mounted then s.state else nil,
		riding = settings.riding,
		discipline = pendingDiscipline or settings.discipline, -- un choix en attente de réception se voit tout de suite
		chronoText = Chrono.format(chrono.elapsed),
		bestText = Chrono.format(chrono.best),
		source = controls.lastSource,
		walkKey = walkKey(),
		canToggle = block == nil or Rules.blockIsWalk(block),
	})
end)
