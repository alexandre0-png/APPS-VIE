--!strict
-- LiftService : construit les gares/pylônes/câbles des remontées ouvertes et gère l'embarquement, le trajet et le débarquement.
-- Autorité serveur : le serveur attribue le siège (LiftLogic.board), vérifie la distance et la position en trajet, libère à la déconnexion.
-- Le mouvement est déterministe (temps serveur) : aucune physique par siège, aucun CFrame serveur à 60 Hz. Le client propriétaire
-- positionne son personnage (voir StarterPlayerScripts/Lifts/LiftClient). NON TESTÉ DANS STUDIO.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local LiftLogic = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LiftLogic")) :: any
local DecorFit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DecorFit")) :: any
local Lifts = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Lifts")) :: any
local Limits = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Limits")) :: any
local Names = (require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Definitions")) :: any).Names

-- Pylônes et câbles se posent par raycast sur le terrain : attendre la fin de MountainBootstrap.
do
	local waited = 0
	while not Workspace:GetAttribute("TerrainReady") and waited < 180 do -- attente bornée : jamais de blocage définitif
		task.wait(0.5)
		waited += 0.5
	end
	if not Workspace:GetAttribute("TerrainReady") then
		warn("[LiftService] TerrainReady absent après 180 s : construction des remontées sans attendre")
	end
end

local BOARD_DISTANCE = 16 -- studs max entre le joueur et la gare basse pour monter
local DESYNC_TOLERANCE = 22 -- écart attendu/réel toléré en trajet (studs)
local DESYNC_STRIKES = 3 -- contrôles (0,5 s) avant éjection : la fenêtre AntiExploit est déjà bornée à la durée restante du trajet + 3 s
local BOARD_COOLDOWN = 1 -- secondes entre deux demandes d'un joueur
local WAIT_ABANDON = 28 -- distance au-delà de laquelle l'attente est annulée

-- Remotes : déclarées dans Remotes/Definitions et créées par le RemoteRouter (un seul écrivain d'instances). Ce service ne crée
-- aucune remote : tout envoi serveur → client passe par RemoteRouter.fire, tout appel client → serveur (LiftCancel) par
-- RemoteRouter.on (validation des arguments et débit limité par le routeur). L'embarquement n'est pas une remote : il part du
-- ProximityPrompt (déclenchement serveur), borné par BOARD_COOLDOWN et la distance à la gare.
local RemoteRouter: any = nil
do
	local mod = game:GetService("ServerScriptService"):FindFirstChild("RemoteRouter")
	if mod then
		local ok, res = pcall(require, mod)
		if ok then
			RemoteRouter = res
		else
			warn("[Lifts] RemoteRouter indisponible : " .. tostring(res))
		end
	end
end
local function send(name: string, player: Player, ...: any)
	if not RemoteRouter then
		return
	end
	local ok, err = pcall(RemoteRouter.fire, name, player, ...)
	if not ok then
		warn("[Lifts] envoi " .. name .. " : " .. tostring(err)) -- jamais d'erreur non protégée dans la boucle 2 Hz
	end
end
-- liftId, boardT, arrivalT, seat, carrier : voir Definitions.Names.LiftRide
local function sendRide(player: Player, payload: any)
	send(Names.LiftRide, player, payload)
end
local function sendEnd(player: Player, liftId: string, reason: string)
	send(Names.LiftEnd, player, liftId, reason) -- "arrived" | "desync" | "left" | "closed" | "complet" | "licence" | "cancelled"
end
local function sendNotify(player: Player, key: string)
	send(Names.Notify, player, key) -- clé de Locale : toast localisé côté client (UIController)
end
local function sendCorrected(player: Player, cf: CFrame, reason: string)
	send(Names.PositionCorrected, player, cf, reason) -- le client réinitialise sa glisse (téléportation de sortie)
end

type LiftRuntime = {
	lift: any,
	P: any,
	state: any,
	folder: Folder,
	exit: Vector3,
	bottomExit: Vector3,
	dir: Vector3,
	strikes: { [number]: number },
}
local runtimes: { [string]: LiftRuntime } = {}
local ridingLift: { [number]: string } = {}
local lastRequest: { [number]: number } = {}

local liftsFolder = Workspace:FindFirstChild("Lifts") or Instance.new("Folder")
liftsFolder.Name = "Lifts"
liftsFolder.Parent = Workspace

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
rayParams.FilterDescendantsInstances = { Workspace.Terrain }

local function groundY(x: number, near: number, z: number): number
	local hit = Workspace:Raycast(Vector3.new(x, near + 200, z), Vector3.new(0, -600, 0), rayParams)
	return if hit then hit.Position.Y else near
end

local function part(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Parent = parent
	return p
end

-- Gare de repli visible (abri : 4 poteaux, toit d'ardoise, neige dessus) posée sur le socle d'une gare : sans elle une remontée sans modèle Blender
-- n'est qu'une dalle de 14 studs, quasi invisible de loin. Enfants du socle : ils suivent son sort (le remplacement par un modèle les masque avec lui).
-- Aucune collision, aucune requête : purement visuel. `grand` : halle de télécabine (les cabines de 9 studs passent dessous), traversante.
local function stationHut(pad: Part, name: string, grand: boolean)
	local function piece(partName: string, size: Vector3, offset: Vector3, color: Color3, material: Enum.Material)
		local p = part(partName, size, pad.CFrame * CFrame.new(offset), color, material, pad)
		p:SetAttribute("PlaceholderLiftStation", true)
		return p
	end
	local hx, hz, h = 7, 9, 9.5
	if grand then
		hx, hz, h = 15, 24, 20
	end
	local post = if grand then 2 else 1.2
	for _, sx in ipairs({ -hx, hx }) do
		for _, sz in ipairs(if grand then { -hz, 0, hz } else { -hz, hz }) do
			piece(name .. "_Post", Vector3.new(post, h, post), Vector3.new(sx, h / 2 - 0.5, sz), Color3.fromRGB(62, 66, 74), Enum.Material.Metal)
		end
	end
	local roof = piece(name .. "_Roof", Vector3.new(hx * 2 + 3, 1, hz * 2 + 4), Vector3.new(0, h, 0), Color3.fromRGB(92, 94, 100), Enum.Material.Slate)
	roof.MaterialVariant = "Ski_Lauze"
	piece(name .. "_Snow", Vector3.new(hx * 2 + 2, 0.6, hz * 2 + 3), Vector3.new(0, h + 0.8, 0), Color3.fromRGB(238, 243, 249), Enum.Material.Snow)
end

-- Plaque de numéro d'un pylône (1 en bas), face à la montée, à hauteur d'yeux depuis le siège. Hors du pylône : le modèle Blender
-- masque les enfants de son repère. Texte dessiné à moins de 140 studs seulement.
local function pylonPlate(pylon: Part, index: number, dir: Vector3, groundLevel: number, folder: Folder)
	local base = pylon.Position
	local at = Vector3.new(base.X, math.min(groundLevel + 9, base.Y + pylon.Size.Y / 2 - 2), base.Z) - dir * 2.2
	local plate = part("PylonPlate", Vector3.new(2.6, 2.6, 0.2), CFrame.lookAt(at, at - dir), Color3.fromRGB(236, 196, 52), Enum.Material.Metal, folder)
	local gui = Instance.new("SurfaceGui")
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.MaxDistance = 140
	gui.LightInfluence = 1
	gui.Parent = plate
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextColor3 = Color3.fromRGB(24, 26, 30)
	label.Text = tostring(index)
	label.Parent = gui
end

local function build(lift: any): LiftRuntime
	local P = LiftLogic.prepare(lift)
	local t0 = Workspace:GetServerTimeNow()
	local folder = Instance.new("Folder")
	folder.Name = lift.id
	folder:SetAttribute("LiftId", lift.id)
	folder:SetAttribute("T0", t0)
	folder.Parent = liftsFolder

	local b = Vector3.new(lift.bottom.x, lift.bottom.y, lift.bottom.z)
	local top = Vector3.new(lift.top.x, lift.top.y, lift.top.z)
	local dir = Vector3.new(P.dirX, 0, P.dirZ)
	local look = CFrame.lookAt(b, b + dir)

	-- Gare basse : socle logique + ProximityPrompt d'embarquement (remplaçable par le modèle Blender de la gare).
	local pad = part("StationBottom", Vector3.new(14, 1, 14), look * CFrame.new(0, 0.5, 0), Color3.fromRGB(60, 60, 66), Enum.Material.Metal, folder)
	pad.CanQuery = true
	pad:SetAttribute("PlaceholderLiftStation", true)
	local stationModel = DecorFit.stationModel(lift.type, "bottom")
	if stationModel then
		pad:SetAttribute("ModelName", stationModel)
		CollectionService:AddTag(pad, "DecorPlaceholder")
	end
	CollectionService:AddTag(pad, "LiftBoard")
	if lift.type == "gondola" or lift.type == "carpet" then
		CollectionService:AddTag(pad, "Interior") -- gare couverte / tapis couvert : neige coupée à l'intérieur
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Monter" -- repli ; LiftHud (client) remplace par le texte localisé (clé lift.board)
	prompt.ObjectText = lift.name
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = pad
	prompt:SetAttribute("LiftId", lift.id)
	prompt:SetAttribute("TextKey", "lift.board")

	-- Gares piétonnes : zones sans glisse (tag NoGlide) autour des deux gares.
	for _, side in ipairs({ "bottom", "top" }) do
		local nb = LiftLogic.stationBox(lift, side)
		local z = part("NoGlide_" .. side, Vector3.new(nb.sx, nb.sy, nb.sz), CFrame.new(nb.cx, nb.cy, nb.cz), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, folder)
		z.Transparency = 1
		CollectionService:AddTag(z, Limits.NoGlideTag)
	end

	local topPad = part("StationTop", Vector3.new(14, 1, 14), CFrame.lookAt(top, top + dir) * CFrame.new(0, 0.5, 0), Color3.fromRGB(60, 60, 66), Enum.Material.Metal, folder)
	topPad:SetAttribute("PlaceholderLiftStation", true)
	-- Télécabine : halle Gare_Telecabine_Haute (33 × 52), pieds enterrés de 10 studs dans le talus aval. Autres remontées : le même abri
	-- traversant qu'en bas (Gare_Remontee, 18 × 22). L'abri procédural reste affiché tant que le modèle manque.
	local topModel = DecorFit.stationModel(lift.type, "top")
	if topModel then
		topPad:SetAttribute("ModelName", topModel)
		CollectionService:AddTag(topPad, "DecorPlaceholder")
	end
	stationHut(pad, "HutBottom", lift.type == "gondola")
	stationHut(topPad, "HutTop", lift.type == "gondola")

	-- Pylônes et câble (segments de ~90 studs) : sol par raycast sur le terrain. Le câble passe LiftLogic.cableRise au-dessus du chemin
	-- des pieds ; un tapis roulant n'a ni câble ni pylône.
	local rise = LiftLogic.cableRise(lift)
	if rise > 0 then
		local n = math.max(2, math.ceil(P.length / 90))
		local prev: Vector3? = nil
		for i = 0, n do
			local pt = LiftLogic.upPoint(P, P.length * i / n)
			local pos = Vector3.new(pt.x, pt.y + rise, pt.z)
			if i > 0 and i < n then
				local gy = groundY(pt.x, pt.y - 40, pt.z)
				local h = math.max(pos.Y - gy, 4)
				local pylon = part("Pylon", Vector3.new(2.5, h, 2.5), CFrame.new(pt.x, gy + h / 2, pt.z), Color3.fromRGB(110, 110, 118), Enum.Material.Metal, folder)
				pylon:SetAttribute("PlaceholderLiftPylon", true)
				pylon:SetAttribute("ModelName", DecorFit.pylonModel(h)) -- lu à la pose du tag (PylonVisuals) : toujours avant
				CollectionService:AddTag(pylon, "DecorPlaceholder")
				pylonPlate(pylon, i, dir, gy, folder)
			end
			if prev then
				local mid = (prev + pos) / 2
				local len = (pos - prev).Magnitude
				part("Cable", Vector3.new(0.3, 0.3, len), CFrame.lookAt(mid, pos), Color3.fromRGB(40, 40, 44), Enum.Material.Metal, folder)
			end
			prev = pos
		end
	end

	local exitDist = lift.exitDistance or 14
	local ex = top + dir * exitDist
	local exit = Vector3.new(ex.X, groundY(ex.X, ex.Y, ex.Z) + 3, ex.Z)
	local bx = b - dir * 8
	local bottomExit = Vector3.new(bx.X, groundY(bx.X, b.Y, bx.Z) + 3, bx.Z)
	folder:SetAttribute("Ready", true)
	return {
		lift = lift,
		P = P,
		state = LiftLogic.new(P, t0),
		folder = folder,
		exit = exit,
		bottomExit = bottomExit,
		dir = dir, -- sens de la montée (sortie orientée dans endRide)
		strikes = {},
	}
end

local function rootOf(player: Player): BasePart?
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hum or hum.Health <= 0 then
		return nil
	end
	return char:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Intégration Technique (2026-12-14, demande Glisse) : état de remontée publié côté SERVEUR sur le personnage
-- (attribut OnLift, nom = GlisseConfig.tracks.liftAttr) ; le retour au départ de la Glisse le refuse pendant l'attente
-- et le trajet. Téléportation de sortie déclarée à AntiExploit (closeWindow) pour éviter un recalage.
local LIFT_ATTR = "OnLift"
local AntiExploit = nil
do
	local mod = game:GetService("ServerScriptService"):FindFirstChild("AntiExploit")
	if mod then
		local ok, res = pcall(require, mod)
		AntiExploit = if ok then res else nil
	end
end

-- Progression (licences par niveau) et Missions : dépendances optionnelles (le service reste utilisable sans elles en Studio).
local function optionalModule(name: string): any
	local mod = game:GetService("ServerScriptService"):FindFirstChild(name)
	if mod then
		local ok, res = pcall(require, mod)
		if ok then
			return res
		end
	end
	return nil
end
local Progression = optionalModule("Progression")
local Missions = optionalModule("Missions")

local function setOnLift(userId: number, value: boolean)
	local player = Players:GetPlayerByUserId(userId)
	local char = player and player.Character
	if char then
		char:SetAttribute(LIFT_ATTR, if value then true else nil)
	end
end

-- Déclaration du trajet à AntiExploit (QA 2026-12-14) : le client déplace le personnage le long du câble, ce qui dépasse la vitesse
-- « à pied » ; sans déclaration le serveur recale le joueur. La fenêtre est BORNÉE (durée restante du trajet + marge, plafond) et
-- OUVERTE seulement quand le déplacement commence (pas pendant l'attente à la gare, où la marche reste contrôlée).
local WINDOW_MARGIN = 3 -- secondes après l'arrivée prévue
local WINDOW_CAP = 130 -- plafond absolu : un trajet dure au plus 120 s (validé par LiftLogic.validate) + marge
local WINDOW_LEAD = 1 -- ouverture 1 s avant l'embarquement (l'échantillonnage AntiExploit tourne toutes les 0,5 s)
local windowOpen: { [number]: boolean } = {}
local closingWindow = false -- fermeture émise par CE service (closeWindow tire Repositioned « server »)

local function closeRideWindow(userId: number)
	if not windowOpen[userId] then
		return
	end
	windowOpen[userId] = nil
	local player = Players:GetPlayerByUserId(userId)
	if not player or not AntiExploit then
		return
	end
	-- Racine du personnage SANS test de santé : un joueur mort pendant le trajet doit aussi fermer sa fenêtre.
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart") :: BasePart?
	if root and AntiExploit.closeWindow then
		closingWindow = true
		AntiExploit.closeWindow(player, root.CFrame) -- référence = position actuelle : ferme toute fenêtre restante
		closingWindow = false
	elseif AntiExploit.clearWindow then
		AntiExploit.clearWindow(player) -- plus de personnage : fenêtre remise à zéro sans référence
	end
end

local function openRideWindow(player: Player, rider: any, t: number)
	if windowOpen[player.UserId] or not (AntiExploit and AntiExploit.allowMovement) then
		return
	end
	windowOpen[player.UserId] = true
	AntiExploit.allowMovement(player, LiftLogic.movementWindow(rider, t, WINDOW_MARGIN, WINDOW_CAP))
end

-- Fin d'état de trajet. `deferWindow` : l'appelant ferme la fenêtre lui-même APRÈS sa téléportation de sortie (endRide).
local function clearRide(userId: number, deferWindow: boolean?)
	if not deferWindow then
		closeRideWindow(userId) -- fin garantie : arrivée, éjection, mort, respawn, départ du joueur
	end
	ridingLift[userId] = nil
	setOnLift(userId, false)
end

-- Toasts localisés (Notify → UIController) selon le motif de fin ; le niveau minimal est publié en attribut du joueur.
local END_TOAST = {
	complet = "lift.err.complet",
	licence = "lift.err.licence",
	left = "lift.err.left",
	desync = "lift.err.desync",
	closed = "lift.err.closed",
	cancelled = "lift.ok.cancelled",
}

local function endRide(player: Player, rt: LiftRuntime, reason: string, place: Vector3?)
	-- Téléportation d'abord, fermeture de la fenêtre ensuite (une seule fois, à la position de sortie imposée par le serveur).
	clearRide(player.UserId, true)
	rt.strikes[player.UserId] = nil
	player:SetAttribute("LiftBoardAt", nil)
	if player.Parent == nil then
		windowOpen[player.UserId] = nil
		return
	end
	local root = rootOf(player)
	if root and place then
		-- Sortie orientée dans le sens de la montée (vers la piste). Contrat de contrôle du personnage (Technique) : tout déplacement
		-- serveur passe par AntiExploit.reposition (notifie la glisse client via PositionCorrected, impose la référence, aucune infraction).
		local exitCFrame = CFrame.lookAt(place, place + rt.dir)
		local moved = AntiExploit and AntiExploit.reposition and AntiExploit.reposition(player, exitCFrame, if reason == "arrived" then "lift_exit" else "lift_board")
		if not moved then
			-- repli (AntiExploit absent : Studio isolé) : déplacement direct + signal au client
			root.CFrame = exitCFrame
			root.AssemblyLinearVelocity = Vector3.zero
			sendCorrected(player, root.CFrame, "teleport")
		end
	end
	closeRideWindow(player.UserId)
	sendEnd(player, rt.lift.id, reason)
	local toast = END_TOAST[reason]
	if toast then
		sendNotify(player, toast)
	end
end

-- Refus d'embarquement (aucun siège réservé) : motif au client + toast.
local function refuse(player: Player, liftId: string, reason: string)
	sendEnd(player, liftId, reason)
	local toast = END_TOAST[reason]
	if toast then
		sendNotify(player, toast)
	end
end

local function tryBoard(player: Player, liftId: string)
	local rt = runtimes[liftId]
	if not rt then
		return
	end
	local now = os.clock()
	if (lastRequest[player.UserId] or 0) + BOARD_COOLDOWN > now then
		return
	end
	lastRequest[player.UserId] = now
	if ridingLift[player.UserId] then
		return
	end
	local root = rootOf(player)
	if not root then
		return
	end
	-- Porte d'accès (Progression, décision serveur) : piste desservie (niveau du secteur + licence + nocturne) puis licence de la remontée.
	-- Le client n'apprend que le motif (LiftEnd "licence") ; le niveau minimal est publié sur le joueur (attribut LiftDeniedMinLevel).
	player:SetAttribute("LiftDeniedMinLevel", nil)
	-- Fermé par défaut : une remontée qui exige une licence ou une piste desservie n'est JAMAIS ouverte si Progression est absent
	-- ou en erreur (échec d'un contrôle d'accès = refus, pas d'embarquement par défaut).
	local gate = rt.lift.gateTrack
	local licenses = rt.lift.anyLicense or (rt.lift.license and { rt.lift.license }) or {} -- une seule de la liste suffit
	if gate or #licenses > 0 then
		local allowed = false
		if Progression then
			allowed = true
			if gate then
				if not Progression.canEnterTrack then
					allowed = false
				else
					local ok, res = pcall(Progression.canEnterTrack, player, gate)
					if not ok or type(res) ~= "table" then
						allowed = false
					else
						allowed = res.ok == true
					end
				end
			end
			if allowed and #licenses > 0 then
				for _, license in licenses do
					local ok, has = pcall(Progression.hasLicense, player, license)
					allowed = ok and has == true
					if allowed then
						break
					end
				end
			end
		end
		if not allowed then
			-- Niveau réel exigé (piste desservie + licence), quel que soit le contrôle qui a refusé.
			local okLevel, minLevel = pcall(function()
				return Progression.liftMinLevel(rt.lift)
			end)
			player:SetAttribute("LiftDeniedMinLevel", if okLevel and type(minLevel) == "number" then minLevel else nil)
			refuse(player, liftId, "licence")
			return
		end
	end
	local b = rt.lift.bottom
	if (root.Position - Vector3.new(b.x, b.y, b.z)).Magnitude > BOARD_DISTANCE + 6 then
		return -- trop loin (le prompt garantit ~10 studs, marge pour la latence)
	end
	local rider, why = LiftLogic.board(rt.state, Workspace:GetServerTimeNow(), player.UserId)
	if not rider then
		refuse(player, liftId, why or "complet")
		return
	end
	ridingLift[player.UserId] = liftId
	setOnLift(player.UserId, true)
	player:SetAttribute("LiftBoardAt", rider.boardT) -- horloge serveur du départ du siège : bandeau « Prochain siège dans X s »
	sendRide(player, { liftId = liftId, boardT = rider.boardT, arrivalT = rider.arrivalT, seat = rider.seat, carrier = rider.carrier })
end

-- Annulation d'une attente (avant le départ du siège) : décision serveur, réutilise LiftLogic.release ; jamais en trajet.
local function cancelWait(player: Player)
	local liftId = ridingLift[player.UserId]
	local rt = liftId and runtimes[liftId]
	if not rt then
		return
	end
	local rider = rt.state.riders[player.UserId]
	if not LiftLogic.canCancel(rider, Workspace:GetServerTimeNow()) then
		return -- déjà parti : une fois embarqué on ne descend plus (le trajet se termine à l'arrivée)
	end
	LiftLogic.release(rt.state, player.UserId)
	endRide(player, rt, "cancelled", nil)
end
do
	if RemoteRouter and RemoteRouter.on then
		local ok, err = pcall(function()
			RemoteRouter.on(Names.LiftCancel, cancelWait)
		end)
		if not ok then
			warn("[Lifts] LiftCancel non branchée : " .. tostring(err))
		end
	else
		warn("[Lifts] LiftCancel non branchée : RemoteRouter absent")
	end
end

local allowDev = Workspace:GetAttribute("DevTracks") == true
for _, def in ipairs(Lifts.list(allowDev)) do
	if def.enabled then
		local ok, res = pcall(build, def)
		if ok then
			runtimes[def.id] = res
			local pad = res.folder:FindFirstChild("StationBottom")
			local prompt = pad and pad:FindFirstChildOfClass("ProximityPrompt")
			if prompt then
				prompt.Triggered:Connect(function(player)
					tryBoard(player, def.id)
				end)
			end
		else
			warn(("[Lifts] échec de construction de %s : %s"):format(def.id, tostring(res)))
		end
	end
end

-- Modèles Blender (ServerStorage.DecorModels) sur les gares et pylônes construits ci-dessus ; repli procédural conservé.
do
	local ok, DecorSwap = pcall(function()
		return require(game:GetService("ServerScriptService"):WaitForChild("Tracks"):WaitForChild("DecorSwap"))
	end)
	if ok and DecorSwap then
		pcall(DecorSwap.swapAll, liftsFolder)
	end
end

-- Libération immédiate : déconnexion, mort, respawn.
local function release(userId: number)
	local liftId = ridingLift[userId]
	if liftId then
		local rt = runtimes[liftId]
		if rt then
			LiftLogic.release(rt.state, userId)
			rt.strikes[userId] = nil
		end
		clearRide(userId)
		local player = Players:GetPlayerByUserId(userId)
		if player then
			player:SetAttribute("LiftBoardAt", nil) -- mort ou respawn pendant l'attente : le bandeau disparaît
			sendEnd(player, liftId, "closed")
		end
	end
end
Players.PlayerRemoving:Connect(function(player)
	release(player.UserId)
	lastRequest[player.UserId] = nil -- le cooldown survit au respawn, il est purgé au départ du joueur
	windowOpen[player.UserId] = nil
end)
-- Déplacement serveur d'un passager par un AUTRE service (départ de course, manche de freestyle : AntiExploit.reposition) : le trajet
-- s'arrête aussitôt, siège et attribut OnLift libérés, client prévenu AVANT PositionCorrected. Sans cela, le client restait accroché au
-- câble puis le contrôle de désynchronisation le ramenait à la gare. Les recalages d'anomalie (« speed »…) ne libèrent pas le siège.
if AntiExploit and AntiExploit.Repositioned then
	AntiExploit.Repositioned:connect(function(player: Player, _cframe: CFrame, reason: string)
		if reason == "server" and not closingWindow and ridingLift[player.UserId] then
			windowOpen[player.UserId] = nil -- fenêtre déjà refermée par ce déplacement
			release(player.UserId)
		end
	end)
end
local function watchCharacter(player: Player)
	player.CharacterRemoving:Connect(function()
		release(player.UserId)
	end)
end
Players.PlayerAdded:Connect(watchCharacter)
for _, p in ipairs(Players:GetPlayers()) do
	watchCharacter(p)
end

-- Boucle de contrôle (2 Hz) : arrivées, abandon d'attente, désynchronisation.
local function checkRider(rt: LiftRuntime, t: number, userId: number, rider: any)
	local player = Players:GetPlayerByUserId(userId)
	local root = player and rootOf(player)
	if player and root and t >= rider.boardT - WINDOW_LEAD then
		openRideWindow(player, rider, t)
	end
	if not player or not root then
		LiftLogic.release(rt.state, userId)
		rt.strikes[userId] = nil
		clearRide(userId)
		if player then
			sendEnd(player, rt.lift.id, "closed") -- mort en trajet : le client cesse de déplacer le corps
			player:SetAttribute("LiftBoardAt", nil)
		end
	elseif t < rider.boardT then
		local b = rt.lift.bottom
		if (root.Position - Vector3.new(b.x, b.y, b.z)).Magnitude > WAIT_ABANDON then
			LiftLogic.release(rt.state, userId)
			endRide(player, rt, "left", nil)
		end
	else
		local e = LiftLogic.riderPosition(rt.P, rider, t)
		local d = (root.Position - Vector3.new(e.x, e.y, e.z)).Magnitude
		local s, eject = LiftLogic.strikeUpdate(rt.strikes[userId] or 0, d > DESYNC_TOLERANCE, DESYNC_STRIKES)
		rt.strikes[userId] = s
		if eject then
			LiftLogic.release(rt.state, userId)
			endRide(player, rt, "desync", rt.bottomExit)
		end
	end
end

local function checkLift(rt: LiftRuntime, t: number)
	for _, rider in ipairs(LiftLogic.update(rt.state, t)) do
		local player = Players:GetPlayerByUserId(rider.userId)
		if player then
			-- Arrivée RÉELLE : le personnage doit se trouver à la gare haute (écart attendu/réel dans la tolérance) ; sinon pas de
			-- récompense ni de téléportation de sortie (client qui n'a pas suivi le câble).
			local root = rootOf(player)
			local e = LiftLogic.riderPosition(rt.P, rider, rider.arrivalT)
			if root and (root.Position - Vector3.new(e.x, e.y, e.z)).Magnitude <= DESYNC_TOLERANCE then
				local okEnd, errEnd = pcall(endRide, player, rt, "arrived", rt.exit)
				if not okEnd then
					warn("[Lifts] endRide arrived : " .. tostring(errEnd)) -- une erreur ne doit jamais tuer la boucle 2 Hz
				end
				if Missions and Missions.report then
					pcall(Missions.report, player, "lift_ridden", { distance = rt.P.length })
				end
			else
				local okEnd, errEnd = pcall(endRide, player, rt, "desync", rt.bottomExit)
				if not okEnd then
					warn("[Lifts] endRide desync : " .. tostring(errEnd))
				end
			end
		else
			clearRide(rider.userId)
		end
	end
	for userId, rider in pairs(rt.state.riders) do
		-- un passager en erreur ne bloque pas les autres de la même remontée
		local ok, err = pcall(checkRider, rt, t, userId, rider)
		if not ok then
			warn("[Lifts] passager " .. tostring(userId) .. " : " .. tostring(err))
			pcall(function()
				LiftLogic.release(rt.state, userId)
				rt.strikes[userId] = nil
				clearRide(userId)
			end)
		end
	end
end

task.spawn(function()
	while true do
		task.wait(0.5)
		local t = Workspace:GetServerTimeNow()
		for _, rt in pairs(runtimes) do
			-- une remontée en erreur ne doit ni arrêter la boucle ni empêcher les autres de se contrôler
			local ok, err = pcall(checkLift, rt, t)
			if not ok then
				warn("[Lifts] contrôle " .. tostring(rt.lift.id) .. " : " .. tostring(err))
			end
		end
	end
end)
