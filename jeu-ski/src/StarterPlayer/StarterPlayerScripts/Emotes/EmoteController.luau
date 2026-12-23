--!strict
-- EmoteController (client) : joue les emotes publiés par le serveur (attributs SkiEmote / SkiEmoteSeq du personnage) et
-- envoie les demandes du joueur local (remote PlayEmote). Animation procédurale par Motor6D (EmoteRig), aucun modèle
-- d'animation externe. Une seule connexion de mise à jour (PreSimulation) tant qu'au moins un emote est animé.
-- Limites (Config/Emotes.View) : rayon, animations d'autres joueurs, tasses vivantes. Interruption : vitesse du tronc, état
-- du personnage, mouvement demandé (joueur local), attribut effacé par le serveur. Aucune fuite : tout est détruit au respawn
-- du personnage et au départ du joueur. NON TESTÉ DANS STUDIO.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local cfg = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Emotes"))
local Rules = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("EmoteRules"))
local Anim = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("EmoteAnim"))
local EmoteState = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("EmoteState"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Client"))
local Rig = require(script.Parent:WaitForChild("EmoteRig"))
-- Rendu par clips (AnimKit) en R15 ; l'ancien rendu procédural (EmoteAnim + EmoteRig) reste le repli R6 / clip absent.
-- La validation (durée, arrêt sur mouvement, cooldown, serveur) est inchangée : seul le rendu des articulations diffère.
local Kit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimKit")) :: any
local AnimBinding = require(script.Parent.Parent:WaitForChild("Anim"):WaitForChild("AnimBinding")) :: any

local player = Players.LocalPlayer
local CLIENT_COOLDOWN_MARGIN = 0.25 -- s : le serveur mesure le cooldown à la réception, le client à l'envoi

local Controller = {}

type Session = {
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	rig: any,
	id: string,
	def: any,
	seq: any,
	startedAt: number,
	cup: boolean,
	isLocal: boolean,
	overSince: number?,
}

local sessions: { [Model]: Session } = {}
local watchers: { [Player]: { chars: { RBXScriptConnection }, player: { RBXScriptConnection } } } = {}
local frameConn: RBXScriptConnection? = nil
local started = false
local cups = 0
local data: { inventory: any, equipped: any } = { inventory = {}, equipped = {} }
local busyProvider: (() -> boolean)? = nil
local remote: RemoteEvent? = nil
local lastRequestAt = -1e9

-- État du personnage lu comme le serveur (mêmes champs : Shared/EmoteRules).
local function readState(character: Model, humanoid: Humanoid, root: BasePart, isLocal: boolean): any
	local b = cfg.Blockers
	local glisse = character:GetAttribute(b.glisseState)
	local hstate = humanoid:GetState()
	return {
		alive = humanoid.Health > 0 and hstate ~= Enum.HumanoidStateType.Dead,
		seated = humanoid.SeatPart ~= nil,
		grounded = hstate ~= Enum.HumanoidStateType.Freefall and hstate ~= Enum.HumanoidStateType.Jumping and hstate ~= Enum.HumanoidStateType.Flying,
		speed = root.AssemblyLinearVelocity.Magnitude,
		glisseState = if type(glisse) == "number" then glisse else nil,
		onLift = character:GetAttribute(b.lift) == true,
		raceLocked = character:GetAttribute(b.race) == true,
		inMatch = character:GetAttribute(b.match) == true,
		inCompetition = isLocal and busyProvider ~= nil and busyProvider() == true,
	}
end

local function localParts(): (Model?, Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if character and humanoid and root and root:IsA("BasePart") then
		return character, humanoid, root
	end
	return nil, nil, nil
end

local function disconnectFrame()
	if frameConn then
		frameConn:Disconnect()
		frameConn = nil
	end
end

local function stopSession(character: Model)
	local s = sessions[character]
	if s == nil then
		return
	end
	sessions[character] = nil
	s.rig:release()
	if s.bind then
		s.bind:release()
	end
	if s.cup then
		cups -= 1
	end
	EmoteState.set(character, false)
	if next(sessions) == nil then
		disconnectFrame()
	end
end

local function step()
	local now = os.clock()
	for character, s in sessions do
		local valid = character.Parent ~= nil and s.humanoid.Parent ~= nil and s.root.Parent ~= nil
		local pose = if valid then Anim.sample(s.def.kind, now - s.startedAt) else nil
		if pose == nil then
			stopSession(character)
			continue
		end
		local state = readState(character, s.humanoid, s.root, s.isLocal)
		local fast = Rules.stateBlock(cfg, state, true) == "fast"
		if fast and s.overSince == nil then
			s.overSince = now
		elseif not fast then
			s.overSince = nil
		end
		local stop = Rules.shouldStop(cfg, state, s.overSince, now)
		-- joueur local : un ordre de déplacement ou un saut interrompt aussitôt (sans attendre la vitesse)
		if s.isLocal and (s.humanoid.MoveDirection.Magnitude > 0.1 or s.humanoid.Jump) then
			stop = true
		end
		if stop then
			stopSession(character)
		elseif s.bind and s.clip then
			Kit.sample(s.clip, math.min(now - s.startedAt, s.clip.dur), s.animPose, false)
			s.bind:write(s.animPose)
		else
			s.rig:apply(pose)
		end
	end
end

local function ensureFrame()
	if frameConn == nil then
		frameConn = RunService.PreSimulation:Connect(step)
	end
end

local function othersAnimated(): number
	local n = 0
	for _, s in sessions do
		if not s.isLocal then
			n += 1
		end
	end
	return n
end

local function startSession(plr: Player, character: Model)
	local id = character:GetAttribute(cfg.Attr.id)
	local def = if type(id) == "string" then cfg.Defs[id] else nil
	if def == nil or Anim.kinds[def.kind] == nil then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart")
	if humanoid == nil or root == nil or not root:IsA("BasePart") or humanoid.Health <= 0 then
		return
	end
	local isLocal = plr == player
	local seq = character:GetAttribute(cfg.Attr.seq)
	local current = sessions[character]
	if current ~= nil and current.seq == seq and current.id == id then
		return -- même demande reçue deux fois (attributs id puis seq) : on ne redémarre pas
	end
	stopSession(character) -- rejouer remplace l'animation en cours
	if not isLocal then
		local _, _, lroot = localParts()
		if lroot == nil or (root.Position - lroot.Position).Magnitude > cfg.View.radius then
			return
		end
		if othersAnimated() >= cfg.View.maxAnimated then
			return
		end
	end
	local rig = Rig.new(character)
	if rig == nil then
		return
	end
	local hasCup = false
	if def.cup and cups < cfg.View.maxCups and rig:attachCup(def.cup) then
		hasCup = true
		cups += 1
	end
	local clip = if def.clip and not rig.r6 then AnimBinding.getClip(def.clip) else nil
	local bind = if clip then AnimBinding.new(character, "emote") else nil
	if bind then
		bind:acquire()
	end
	EmoteState.set(character, true)
	sessions[character] = {
		bind = bind,
		clip = if bind then clip else nil,
		animPose = if bind then Kit.newPose() else nil,
		character = character,
		humanoid = humanoid,
		root = root,
		rig = rig,
		id = id :: string,
		seq = seq,
		def = def,
		startedAt = os.clock(),
		cup = hasCup,
		isLocal = isLocal,
		overSince = nil,
	}
	ensureFrame()
end

local function dropConns(list: { RBXScriptConnection })
	for _, c in list do
		c:Disconnect()
	end
	table.clear(list)
end

local function bindCharacter(plr: Player, character: Model)
	local w = watchers[plr]
	if w == nil then
		return
	end
	dropConns(w.chars)
	table.insert(
		w.chars,
		character:GetAttributeChangedSignal(cfg.Attr.seq):Connect(function()
			startSession(plr, character)
		end)
	)
	table.insert(
		w.chars,
		character:GetAttributeChangedSignal(cfg.Attr.id):Connect(function()
			if character:GetAttribute(cfg.Attr.id) == "" then
				stopSession(character)
			else
				startSession(plr, character) -- l'id peut arriver après le numéro de séquence ; sans effet si déjà démarré
			end
		end)
	)
	table.insert(
		w.chars,
		character.AncestryChanged:Connect(function(_, parent)
			if parent == nil then
				stopSession(character)
			end
		end)
	)
end

local function watch(plr: Player)
	if watchers[plr] then
		return
	end
	watchers[plr] = { chars = {}, player = {} }
	table.insert(
		watchers[plr].player,
		plr.CharacterAdded:Connect(function(character)
			bindCharacter(plr, character)
		end)
	)
	if plr.Character then
		bindCharacter(plr, plr.Character)
	end
end

local function unwatch(plr: Player)
	local w = watchers[plr]
	if w == nil then
		return
	end
	watchers[plr] = nil
	dropConns(w.chars)
	dropConns(w.player)
	local character = plr.Character
	if character then
		stopSession(character)
	end
end

function Controller.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		local ok, r = pcall(Remotes.get, Remotes.Names.PlayEmote)
		if ok then
			remote = r :: RemoteEvent
		end
	end)
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(unwatch)
	for _, plr in Players:GetPlayers() do
		watch(plr)
	end
end

-- Inventaire et équipement du joueur local (UIController : State, serveur autoritaire).
function Controller.setData(inventory: any, equipped: any)
	data.inventory = if type(inventory) == "table" then inventory else {}
	data.equipped = if type(equipped) == "table" then equipped else {}
end

-- L'interface indique si le joueur est dans une épreuve (course, bataille, freestyle) : verrou côté client.
function Controller.setBusyProvider(fn: (() -> boolean)?)
	busyProvider = fn
end

local function localState(): any
	local character, humanoid, root = localParts()
	if character == nil or humanoid == nil or root == nil then
		return { alive = false }
	end
	return readState(character, humanoid, root, true)
end

-- État pour l'interface : motif de verrouillage de la barre (nil = libre), cooldown restant, emote en cours.
function Controller.status(): { block: string?, cooldownLeft: number, playing: boolean }
	local now = os.clock()
	local character = player.Character
	return {
		block = Rules.stateBlock(cfg, localState(), false),
		cooldownLeft = math.max(0, cfg.Cooldown + CLIENT_COOLDOWN_MARGIN - (now - lastRequestAt)),
		playing = character ~= nil and sessions[character] ~= nil,
	}
end

-- Demande d'un emote (slot 1..4). Préfiltre local avec les règles du serveur ; le serveur reste l'autorité.
function Controller.request(slot: number): (boolean, string?)
	local now = os.clock()
	local ok, reason = Rules.check(cfg, {
		slot = slot,
		equipped = data.equipped,
		inventory = data.inventory,
		state = localState(),
		now = now,
		lastAt = lastRequestAt + CLIENT_COOLDOWN_MARGIN,
	})
	if not ok then
		return false, reason
	end
	if remote == nil then
		return false, "unavailable"
	end
	lastRequestAt = now
	remote:FireServer(slot)
	return true, nil
end

-- Pour les tests d'intégration et le débogage : nombre de sessions et de tasses vivantes.
function Controller.counts(): { sessions: number, cups: number }
	local n = 0
	for _ in sessions do
		n += 1
	end
	return { sessions = n, cups = cups }
end

return Controller
