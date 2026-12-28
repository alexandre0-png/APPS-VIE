--!strict
-- GlisseServer : côté serveur de la glisse. Remotes cosmétiques (via RemoteRouter : validation + limitation de
-- fréquence + signalement AntiExploit), équipement visible, groupes de collision, retour au départ dont le serveur
-- impose la destination, piste d'essai. Règles en logique pure : GlissePolicy (tests/glisse_securite.luau).
-- Aucune donnée de jeu (temps, score, monnaie) n'est traitée ici.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Modules.Glisse.GlisseConfig)
local Names = require(ReplicatedStorage.Remotes.Definitions).Names
local Policy = require(script.Parent.GlissePolicy)
local Equipment = require(script.Parent.GlisseEquipment)
local DevTrack = require(script.Parent.DevTrack)
local Zones = require(ReplicatedStorage.Modules.Glisse.GlisseZones)
local Limits = require(ReplicatedStorage.Config.Limits)

-- Services du socle Technique (isolés : la glisse fonctionne même si l'un d'eux manque)
local function optional(name: string): any
	local inst = ServerScriptService:FindFirstChild(name)
	if not inst then
		warn("[Glisse] service " .. name .. " absent")
		return nil
	end
	local ok, mod = pcall(require, inst)
	if not ok then
		warn("[Glisse] require " .. name .. " : " .. tostring(mod))
		return nil
	end
	return mod
end
local RemoteRouter = optional("RemoteRouter")
local Progression = optional("Progression")
local FreestyleApi = require(script.Parent.FreestyleApi)
local AntiExploit = optional("AntiExploit")
-- Descente en cours et dernière descente (mesures serveur) : piste visée par « Recommencer ». Absent : piste sous le joueur.
local DescentApi: any = nil
do
	local ok, mod = pcall(function()
		return require(script.Parent.DescentApi)
	end)
	DescentApi = if ok and type(mod) == "table" then mod else nil
end

-- Groupes de collision (matrice dans GlissePolicy.collisions)
local okGroup = pcall(function()
	PhysicsService:RegisterCollisionGroup(Policy.RIDER_GROUP)
	for _, pair in Policy.collisions do
		PhysicsService:CollisionGroupSetCollidable(pair[1], pair[2], pair[3])
	end
end)
if not okGroup then
	warn("[Glisse] groupe de collision non créé : les skieurs se heurteront entre eux")
end

local function setGroup(character: Model, group: string)
	if not okGroup then
		return
	end
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") then
			d.CollisionGroup = group
		end
	end
end

local function applyDiscipline(player: Player, discipline: string)
	local character = player.Character
	if not character then
		return
	end
	character:SetAttribute("GlisseDiscipline", discipline)
	Equipment.equip(character, discipline)
	setGroup(character, Policy.groupFor(discipline))
end

-- Départ imposé par le serveur (CFrame aux pieds, regard dans le sens de la descente) ------------------------------
-- Accès à une piste (licence, niveau) : Progression.canEnterTrack(player, trackId).ok. Piste sans identifiant (piste
-- d'essai) : libre ; piste identifiée mais service Progression absent : refus.
local function canEnter(player: Player?, trackId: any): boolean
	if type(trackId) ~= "string" then
		return true -- piste d'essai sans identifiant
	end
	if player == nil or not Progression or type(Progression.canEnterTrack) ~= "function" then
		return false -- piste identifiée mais accès invérifiable : refus
	end
	local ok, res = pcall(Progression.canEnterTrack, player, trackId)
	return ok and type(res) == "table" and res.ok == true
end

-- `preferred` : pistes à essayer d'abord, dans l'ordre (GlisseZones.restartOrder) ; à défaut, le départ le plus proche.
local function startCFrame(near: Vector3?, player: Player?, preferred: { string }): CFrame?
	-- 1. Piste Montagne : plateforme taguée TrackSpawn (ACCESSIBLE au joueur), regard vers sa porte
	local best, bestRank, bestD = nil, math.huge, math.huge
	for _, pad in CollectionService:GetTagged(Config.tracks.spawnTag) do
		if pad:IsA("BasePart") and pad:IsDescendantOf(Workspace) and canEnter(player, pad:GetAttribute(Config.tracks.trackIdAttr)) then
			local d = if near then (pad.Position - near).Magnitude else 0
			local rank = table.find(preferred, pad:GetAttribute(Config.tracks.trackIdAttr) :: any) or math.huge
			if rank < bestRank or (rank == bestRank and d < bestD) then
				best, bestRank, bestD = pad, rank, d
			end
		end
	end
	do
		local pad = best
		if pad then
			local pos = pad.Position + Vector3.new(0, pad.Size.Y / 2 + 0.1, 0)
			for _, g in CollectionService:GetTagged(Config.tracks.gateTag) do
				if
					g:IsA("BasePart")
					and g:GetAttribute(Config.tracks.kindAttr) == Config.tracks.gateKinds.start
					and g:GetAttribute(Config.tracks.trackIdAttr) == pad:GetAttribute(Config.tracks.trackIdAttr)
				then
					local to = Vector3.new(g.Position.X, pos.Y, g.Position.Z)
					if (to - pos).Magnitude > 1 then
						return CFrame.lookAt(pos, to)
					end
				end
			end
			return CFrame.new(pos)
		end
	end
	-- 2. Piste d'essai Glisse
	local tracks = Workspace:FindFirstChild(Config.tracks.folder)
	local start = tracks and tracks:FindFirstChild(Config.tracks.devStartName, true)
	if start and start:IsA("BasePart") then
		return start.CFrame
	end
	return nil
end

-- Retour au départ ---------------------------------------------------------------------------------------------------
local restartStates: { [Player]: any } = {}

local function restartStateOf(player: Player): any
	local st = restartStates[player]
	if not st then
		st = Policy.newRestartState()
		restartStates[player] = st
	end
	return st
end

-- Fermeture de fenêtre AntiExploit avec référence imposée : API `AntiExploit.closeWindow(player, refCFrame)`
-- demandée à Technique (allowUntil = 0 ; last = ref ; suspicious = 0). Avec elle, le retour au départ se fait SANS
-- fenêtre libre : le serveur téléporte lui-même. Sans elle : mode dégradé (fenêtre courte + contrôle d'arrivée).
local hasCloseWindow = AntiExploit ~= nil and type(AntiExploit.closeWindow) == "function"
if AntiExploit and not hasCloseWindow then
	warn("[Glisse] AntiExploit.closeWindow absent : retour au départ en mode dégradé (fenêtre de 2 s, risque documenté)")
end

local function rootOffsetOf(character: Model): number
	return Equipment.rootOffset(character)
end

-- CFrame de HumanoidRootPart au départ (comme AntiExploit) : hauteur des hanches, corps de profil en planche.
local function rootRefAt(character: Model, target: CFrame): CFrame
	local bodyYaw = Policy.bodyYaw(Config, character:GetAttribute("GlisseDiscipline"))
	return target * CFrame.new(0, rootOffsetOf(character), 0) * CFrame.Angles(0, bodyYaw, 0)
end

-- Mode dégradé uniquement : contrôle d'arrivée pendant la fenêtre AntiExploit.
local function watchArrival(player: Player, character: Model, st: any, token: number, target: CFrame)
	task.spawn(function()
		while true do
			task.wait(Config.net.restartPollInterval)
			if player.Parent == nil or st.pending == nil or st.pending.token ~= token then
				return
			end
			if player.Character ~= character then
				Policy.cancelRestart(st)
				return
			end
			local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local dist = if root then ((root.Position - Vector3.new(0, rootOffsetOf(character), 0)) - target.Position).Magnitude else math.huge
			local verdict = Policy.checkArrival(st, os.clock(), dist, Config.net)
			if verdict == "arrived" then
				-- arrivé : la position actuelle devient la référence AntiExploit (si closeWindow est disponible)
				if hasCloseWindow and root then
					AntiExploit.closeWindow(player, root.CFrame)
				end
				return
			elseif verdict == nil then
				return
			elseif verdict == "missed" then
				-- Sans closeWindow, un replacement serveur serait défait par AntiExploit (référence = dernière
				-- position vue dans la fenêtre) : on se limite au signalement (si l'écart est franc) et à la demande
				-- de recalage au client.
				if AntiExploit and Policy.missedIsSuspicious(dist, Config.net) then
					AntiExploit.flag(player, "movement", string.format("restart_missed d=%.0f", dist))
				end
				if RemoteRouter then
					RemoteRouter.fire(Names.PositionCorrected, player, rootRefAt(character, target), "teleport")
				end
				return
			end
		end
	end)
end

-- Zone où un retour au départ est permis : pistes Montagne (même règle de chargement que TrackBootstrap) et piste
-- d'essai Glisse. Hors piste (village, remontée qui survole, arène) : refusé.
local trackArea = nil
do
	local ok, err = pcall(function()
		local Tracks = require(ReplicatedStorage.Config.Tracks) :: any
		local TrackKit = require(ReplicatedStorage.Shared.TrackKit) :: any
		local allowDev = Workspace:GetAttribute("DevTracks") == true
		trackArea = Zones.newTrackArea(Config, TrackKit, Tracks.list(allowDev))
	end)
	if not ok then
		-- Sans pistes, onTrack est toujours faux : le retour au départ serait refusé partout. Erreur visible (rouge
		-- dans la sortie) levée dans un fil séparé : le script continue (remotes, équipement), cf. Pieges n°1.
		local msg = "[Glisse] ERREUR : pistes non chargées, retour au départ indisponible : " .. tostring(err)
		task.spawn(error, msg, 0)
		Workspace:SetAttribute("GlisseTracksError", tostring(err))
	end
end
local devTrackModel: Model? = nil

local function insideBox(cf: CFrame, size: Vector3, pos: Vector3): boolean
	local p = cf:PointToObjectSpace(pos)
	return math.abs(p.X) <= size.X / 2 and math.abs(p.Y) <= size.Y / 2 and math.abs(p.Z) <= size.Z / 2
end

local function onTrackAt(feet: Vector3): boolean
	if trackArea and Zones.onTrack(trackArea, feet.X, feet.Y, feet.Z) then
		return true
	end
	if devTrackModel and devTrackModel.Parent then
		local cf, size = devTrackModel:GetBoundingBox()
		return insideBox(cf, size + Vector3.new(0, Config.tracks.maxHeightAboveTrack * 2, 0), feet)
	end
	return false
end

local function inNoGlideZone(pos: Vector3): boolean
	for _, zone in CollectionService:GetTagged(Limits.NoGlideTag) do
		if zone:IsA("BasePart") and insideBox(zone.CFrame, zone.Size, pos) then
			return true
		end
	end
	return false
end

-- Course ou concours en cours (Competitions/Activity, exclusion mutuelle course/bataille/freestyle) : retour au départ
-- refusé (une téléportation en course disqualifierait le joueur ; en concours, elle figerait la manche). Résolu au
-- premier besoin (Competitions est initialisé par Main après le chargement des scripts).
local competitionsActivity: any = nil
local function inCompetition(player: Player): boolean
	if competitionsActivity == nil then
		local inst = ServerScriptService:FindFirstChild("Competitions")
		if inst and inst:IsA("ModuleScript") then
			local ok, mod = pcall(require, inst)
			if ok and type(mod) == "table" and type(mod.activity) == "function" then
				local ok2, act = pcall(mod.activity)
				competitionsActivity = if ok2 and type(act) == "table" then act else nil
			end
		end
	end
	if competitionsActivity == nil or type(competitionsActivity.current) ~= "function" then
		return false
	end
	local ok, cur = pcall(competitionsActivity.current, competitionsActivity, tostring(player.UserId))
	return ok and cur ~= nil
end

-- Contexte serveur du joueur pour GlissePolicy (tous les champs sont des booléens : rien n'est laissé « inconnu »).
local function restartInfo(player: Player, character: Model?): any
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local feet = if root and character then root.Position - Vector3.new(0, rootOffsetOf(character), 0) else nil
	local liftAttr = Config.tracks.liftAttr
	return {
		alive = humanoid ~= nil and humanoid.Health > 0,
		discipline = character and character:GetAttribute("GlisseDiscipline"),
		seated = humanoid ~= nil and humanoid.SeatPart ~= nil,
		-- écrivain unique : LiftService, sur le personnage
		onLift = character ~= nil and character:GetAttribute(liftAttr) == true,
		inMatch = character ~= nil and character:GetAttribute(Limits.InMatchAttribute) == true,
		inCompetition = inCompetition(player),
		noGlide = feet ~= nil and inNoGlideZone(feet),
		onTrack = feet ~= nil and onTrackAt(feet),
		-- sous le monde (chute dans le vide) : retour au départ de secours, sans délai ni contrôle de piste
		-- jamais en mode dégradé (fenêtre libre non refermable : pas d'exemption de délai)
		inVoid = (hasCloseWindow or (AntiExploit ~= nil and type(AntiExploit.reposition) == "function"))
			and feet ~= nil
			and feet.Y < (tonumber(Workspace.FallenPartsDestroyHeight) or -500) + Config.net.voidServerMargin,
	}
end

-- Refus motivé (message localisé côté client) ; attente = secondes avant la prochaine demande possible.
local function deny(player: Player, reason: string?, st: any)
	if RemoteRouter and reason and reason ~= "invalid" then
		local wait = if reason == "cooldown" then math.max(0, st.nextAllowed - os.clock()) else 0
		pcall(RemoteRouter.fire, Names.GlisseRestartDenied, player, reason, math.ceil(wait))
	end
end

-- Pistes visées par « Recommencer », dans l'ordre : descente en cours, dernière descente (si le joueur y est encore), piste sous
-- lui. Mesures serveur (DescentApi, position répliquée) ; le client ne choisit rien.
local function restartTracks(player: Player, character: Model?, root: BasePart?, inVoid: boolean): { string }
	if not trackArea or not character or not root then
		return {}
	end
	local live = DescentApi and DescentApi.getLive(player)
	local feet = root.Position - Vector3.new(0, rootOffsetOf(character), 0)
	return Zones.restartOrder(trackArea, {
		current = live and live.trackId,
		last = DescentApi and DescentApi.lastTrack(player),
		x = feet.X,
		y = feet.Y,
		z = feet.Z,
		inVoid = inVoid,
	})
end

local function onRestart(player: Player)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local st = restartStateOf(player)
	local info = restartInfo(player, character)
	local target = startCFrame(root and root.Position, player, restartTracks(player, character, root, info.inVoid))
	info.hasStart = target ~= nil
	local ok, why, token = Policy.requestRestart(st, os.clock(), info, Config.net)
	if not ok or not target or not character or not token then
		deny(player, why or "no_start", st)
		return
	end
	-- Charger la zone de départ chez le client AVANT de le déplacer (StreamingEnabled) ; peut suspendre.
	pcall(function()
		player:RequestStreamAroundAsync(target.Position, 5)
	end)
	-- Revérification après la suspension (mort, réapparition, retour à pied, annulation, délai dépassé)
	local after = restartInfo(player, player.Character)
	after.sameCharacter = player.Parent ~= nil and player.Character == character
	local armed, whyArm = Policy.armRestart(st, token, os.clock(), after, Config.net)
	if not armed then
		deny(player, whyArm, st)
		return
	end
	local rootNow = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	-- une session freestyle ne survit jamais à une téléportation (manche de concours bornée)
	FreestyleApi.endSession(player, true)
	-- Contrat de contrôle (socle) : AntiExploit.reposition déplace, impose la référence et prévient le client
	-- (PositionCorrected) ; seul moyen de déplacer un joueur quand il existe.
	if AntiExploit and type(AntiExploit.reposition) == "function" and rootNow then
		local okMove, moved = pcall(AntiExploit.reposition, player, rootRefAt(character, target), "glisse_restart")
		if okMove and moved then
			Policy.cancelRestart(st) -- terminé (le délai entre deux demandes reste actif)
			if RemoteRouter then
				RemoteRouter.fire(Names.GlisseRestartOk, player, target)
			end
			return
		end
	end
	if hasCloseWindow and rootNow then
		-- Téléportation serveur, sans aucune fenêtre libre : référence AntiExploit = départ.
		local ref = rootRefAt(character, target)
		rootNow.AssemblyLinearVelocity = Vector3.zero
		rootNow.CFrame = ref
		AntiExploit.closeWindow(player, ref)
		Policy.cancelRestart(st) -- terminé (le délai entre deux demandes reste actif)
		if RemoteRouter then
			RemoteRouter.fire(Names.GlisseRestartOk, player, target)
		end
		return
	end
	-- Mode dégradé : fenêtre courte, le client se déplace, contrôle d'arrivée.
	if AntiExploit then
		AntiExploit.allowMovement(player, Config.net.restartAllowSeconds)
	end
	if RemoteRouter then
		RemoteRouter.fire(Names.GlisseRestartOk, player, target)
	end
	watchArrival(player, character, st, token, target)
end

-- « Aller au départ » (carte plein écran, panneau « Départs ») -------------------------------------------------------
-- Le client n'envoie QUE l'identifiant de piste. Décision serveur (Shared/GoToStart, testée sous Lune) : piste ouverte, licence
-- (Progression.canEnterTrack), joueur libre (ni course, ni épreuve, ni remontée, ni bataille, ni chute), dans la zone du départ
-- (arrivée d'une remontée ouverte qui le dessert, ou plateau de départ : données Config/Lifts et Config/World), délai de 8 s.
-- Placement par AntiExploit.reposition (raison « go_to_start »), jamais une position choisie par le client.
local goToStartLast: { [Player]: number } = {}
-- Modules de données chargés sous pcall : leur absence désactive seulement « Aller au départ », jamais la glisse.
local function loadShared(path: () -> any): any
	local ok, mod = pcall(path)
	return if ok then mod else nil
end
local GoToStart = loadShared(function()
	return require(ReplicatedStorage.Shared.GoToStart)
end) :: any
local GoToStartConfig = loadShared(function()
	return require(ReplicatedStorage.Config.GoToStart)
end) :: any
local TracksConfig = loadShared(function()
	return require(ReplicatedStorage.Config.Tracks)
end) :: any
local LiftsConfig = loadShared(function()
	return require(ReplicatedStorage.Config.Lifts)
end) :: any
local WorldConfig = loadShared(function()
	return require(ReplicatedStorage.Config.World)
end) :: any
local TrackKitShared = loadShared(function()
	return require(ReplicatedStorage.Shared.TrackKit)
end) :: any
local goToStartContext = restartInfo
local goToStartPreps: { [string]: any } = {}

local function goToStartResult(player: Player, ok: boolean, info: string)
	if RemoteRouter then
		pcall(RemoteRouter.fire, Names.GoToStartResult, player, ok, info)
	end
end

local function onGoToStart(player: Player, trackId: string)
	if not (GoToStart and GoToStartConfig and TracksConfig and LiftsConfig and WorldConfig and TrackKitShared) then
		goToStartResult(player, false, "closed")
		return
	end
	local def = TracksConfig.get(trackId)
	local open = def ~= nil and def.devOnly ~= true and def.loadAtStart == true
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local info = goToStartContext(player, character)
	local prep = nil
	if open and def then
		prep = goToStartPreps[trackId]
		if not prep then
			prep = TrackKitShared.prepare(def, 4)
			goToStartPreps[trackId] = prep
		end
	end
	-- Tables { x, y, z } : c'est le contrat de Shared/GoToStart (champs en minuscules). Un Vector3 n'y répond que par les alias
	-- minuscules du moteur ; la table rend la décision identique sous Roblox, sous Lune et dans l'émulateur.
	local startPos = { x = 0, y = 0, z = 0 }
	if prep then
		local p = TrackKitShared.pointAt(prep, 0)
		startPos = { x = p.x, y = p.y, z = p.z }
	end
	local feet = { x = 0, y = 0, z = 0 }
	if root and character then
		local f = root.Position - Vector3.new(0, rootOffsetOf(character), 0)
		feet = { x = f.X, y = f.Y, z = f.Z }
	end
	local ok, why = GoToStart.decide({
		trackOpen = open and prep ~= nil,
		licence = open and canEnter(player, trackId),
		alive = info.alive,
		seated = info.seated,
		onLift = info.onLift,
		inMatch = info.inMatch,
		inCompetition = info.inCompetition,
		raceLocked = character ~= nil and character:GetAttribute(Config.tracks.raceLockAttr) == true,
		falling = character ~= nil and character:GetAttribute("GlisseState") == 2,
		inArea = root ~= nil and prep ~= nil and GoToStart.inArea(LiftsConfig.list(false), WorldConfig.plains, startPos, feet, GoToStartConfig),
		now = os.clock(),
		lastRequest = goToStartLast[player],
	}, GoToStartConfig)
	if not ok or not character or not prep then
		goToStartResult(player, false, why or "closed")
		return
	end
	goToStartLast[player] = os.clock()
	local tgt = GoToStart.target(TrackKitShared, prep, GoToStartConfig, player.UserId)
	local feetPos = Vector3.new(tgt.x, tgt.y, tgt.z)
	local target = CFrame.lookAt(feetPos, feetPos + Vector3.new(tgt.lx, 0, tgt.lz))
	pcall(function()
		player:RequestStreamAroundAsync(target.Position, 5)
	end)
	-- revérification après la suspension (réapparition, mort)
	if player.Parent == nil or player.Character ~= character then
		return
	end
	FreestyleApi.endSession(player, true)
	if AntiExploit and type(AntiExploit.reposition) == "function" then
		local okMove, moved = pcall(AntiExploit.reposition, player, rootRefAt(character, target), "go_to_start")
		if okMove and moved then
			goToStartResult(player, true, trackId)
			return
		end
	end
	goToStartLast[player] = nil -- non placé : la demande ne consomme pas le délai
	goToStartResult(player, false, "busy")
end

-- Piste d'essai : attribut Workspace DevTracks = true seulement (jamais automatique en Studio : le test Studio doit montrer le vrai jeu). En production, Workspace.Tracks est encore vide à ce moment
-- (MountainBootstrap construit les pistes plus tard) : sans ce garde-fou, la piste d'essai et son SpawnLocation isolé
-- étaient construits à chaque démarrage (revue transversale, C2).
if Workspace:GetAttribute("DevTracks") == true then
	devTrackModel = DevTrack.build(Config)
end

if RemoteRouter then
	-- Les arguments arrivent déjà validés (types, bornes, liste autorisée) et limités en fréquence.
	RemoteRouter.on(Names.GlisseSetDiscipline, applyDiscipline)
	RemoteRouter.on(Names.GlisseSetState, function(player: Player, state: number)
		local character = player.Character
		if character then
			character:SetAttribute("GlisseState", state)
		end
	end)
	RemoteRouter.on(Names.GlisseRestart, onRestart)
	RemoteRouter.on(Names.RequestGoToStart, onGoToStart)
else
	warn("[Glisse] RemoteRouter absent : discipline et état non répliqués, retour au départ local uniquement")
end

local function onCharacter(player: Player, character: Model)
	if restartStates[player] then
		Policy.cancelRestart(restartStates[player])
	end
	-- Au spawn : à pied (groupe Default). Le client demande ensuite ski/snowboard ; ainsi un joueur à pied ne se
	-- retrouve jamais dans le groupe des skieurs sans contrôleur de glisse actif.
	character:WaitForChild("HumanoidRootPart", 10)
	local discipline = Policy.spawnDiscipline()
	character:SetAttribute("GlisseDiscipline", discipline)
	Equipment.equip(character, discipline)
	setGroup(character, Policy.groupFor(discipline))
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.Died:Once(function()
			if restartStates[player] then
				Policy.cancelRestart(restartStates[player])
			end
		end)
	end
	local conn = character.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") and okGroup then
			d.CollisionGroup = Policy.groupFor(character:GetAttribute("GlisseDiscipline"))
		end
	end)
	character.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			conn:Disconnect()
		end
	end)
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	onPlayer(player)
end
Players.PlayerRemoving:Connect(function(player: Player)
	restartStates[player] = nil
	goToStartLast[player] = nil
end)
