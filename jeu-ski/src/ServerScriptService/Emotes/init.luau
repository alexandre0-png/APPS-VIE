-- Emotes (serveur) : remote PlayEmote(slot 1..4). Seul écrivain des attributs de personnage SkiEmote / SkiEmoteSeq.
-- Décisions dans EmoteCore (pur, testé sous Lune) ; ce fichier ne fait que lire l'état du personnage et écrire les attributs.
-- Validation : slot entier 1..4 (RemoteRouter), objet possédé ET équipé dans ce slot, joueur vivant, au sol, vitesse sous
-- Config/Emotes.StartMaxSpeed, ni en remontée (OnLift), ni verrouillé de course (RaceLocked), ni en match (InMatch), ni
-- inscrit à une épreuve (Competitions.activity), ni en l'air / chute (GlisseState) ; cooldown de 3 s par joueur.
-- Un refus est silencieux (compté dans stats) : le client préfiltre déjà avec les mêmes règles.
-- NON TESTÉ DANS STUDIO : lecture de l'état Humanoid et diffusion par attributs (voir docs/CHECKLIST-TEST-STUDIO.md).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Names = require(ReplicatedStorage.Remotes.Definitions).Names
local cfg = require(ReplicatedStorage.Config.Emotes)
local Rules = require(ReplicatedStorage.Shared.EmoteRules)
local Core = require(script.EmoteCore)

local TICK = 0.25 -- s : cadence de surveillance des emotes actifs

local Emotes = {}
local core: any = nil

function Emotes.stats()
	return if core then core:stats() else { played = 0, active = 0, refused = {} }
end

function Emotes.recent()
	return if core then core:recent() else {}
end

local AIRBORNE = {
	[Enum.HumanoidStateType.Freefall] = true,
	[Enum.HumanoidStateType.Jumping] = true,
	[Enum.HumanoidStateType.Flying] = true,
}

function Emotes.init(deps)
	local PlayerData = deps.playerData
	local router = deps.router
	local activity = deps.activity -- Competitions.activity() : exclusion mutuelle course / bataille / freestyle (facultatif)
	assert(PlayerData and router, "PlayerData et RemoteRouter requis")

	local function inCompetition(player: Player): boolean
		if activity == nil or type(activity.current) ~= "function" then
			return false
		end
		local ok, cur = pcall(activity.current, activity, tostring(player.UserId))
		return ok and cur ~= nil
	end

	local function readState(player: Player): any
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if character == nil or humanoid == nil or root == nil then
			return { alive = false }
		end
		local b = cfg.Blockers
		local glisse = character:GetAttribute(b.glisseState)
		local hstate = humanoid:GetState()
		return {
			alive = humanoid.Health > 0 and hstate ~= Enum.HumanoidStateType.Dead,
			seated = humanoid.SeatPart ~= nil,
			grounded = not AIRBORNE[hstate],
			speed = root.AssemblyLinearVelocity.Magnitude,
			glisseState = if type(glisse) == "number" then glisse else nil,
			onLift = character:GetAttribute(b.lift) == true,
			raceLocked = character:GetAttribute(b.race) == true,
			inMatch = character:GetAttribute(b.match) == true,
			inCompetition = inCompetition(player),
		}
	end

	core = Core.new(cfg, Rules, {
		now = os.clock,
		userId = function(player: Player)
			return player.UserId
		end,
		data = function(player: Player)
			return PlayerData.get(player, "inventory"), PlayerData.get(player, "equipped")
		end,
		state = readState,
		publish = function(player: Player, id: string, seq: number)
			local character = player.Character
			if character then
				character:SetAttribute(cfg.Attr.id, id)
				character:SetAttribute(cfg.Attr.seq, seq)
			end
		end,
		clear = function(player: Player)
			local character = player.Character
			if character then
				character:SetAttribute(cfg.Attr.id, "")
			end
		end,
	})

	local looping = false
	local function ensureLoop()
		if looping then
			return
		end
		looping = true
		task.spawn(function()
			while core:hasActive() do
				task.wait(TICK)
				core:tick()
			end
			looping = false
		end)
	end

	router.on(Names.PlayEmote, function(player: Player, slot: number)
		core:request(player, slot)
		if core:hasActive() then
			ensureLoop()
		end
	end)

	-- Respawn et mort : l'état serveur est oublié ; les attributs sont ceux du personnage, qui disparaît avec lui.
	local connections: { [Player]: RBXScriptConnection } = {}
	local function watch(player: Player)
		if connections[player] then
			return
		end
		connections[player] = player.CharacterAdded:Connect(function(character: Model)
			core:forget(player)
			local humanoid = character:WaitForChild("Humanoid", 10)
			if humanoid and humanoid:IsA("Humanoid") then
				humanoid.Died:Once(function()
					core:forget(player)
					if character.Parent then
						character:SetAttribute(cfg.Attr.id, "")
					end
				end)
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		local conn = connections[player]
		if conn then
			conn:Disconnect()
			connections[player] = nil
		end
		core:remove(player)
	end)
end

return Emotes
