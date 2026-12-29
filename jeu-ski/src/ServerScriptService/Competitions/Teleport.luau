-- Teleport (Roblox) : déplacement serveur légitime d'un personnage (ligne de départ, apparition de bataille, placement de concours).
-- Passe UNIQUEMENT par AntiExploit.reposition (contrat de contrôle du personnage) : quitte un siège, déplace, impose la référence,
-- notifie le client (PositionCorrected) et attend son accusé sans compter d'infraction.
-- StreamingEnabled : une destination lointaine est d'abord chargée chez le client (RequestStreamAroundAsync), sinon le joueur arrive
-- au-dessus d'un sol absent et tombe. L'appel ne suspend JAMAIS l'appelant (boucle de manche) : chaque joueur attend dans son
-- propre fil, tous en parallèle, au plus Config/Competitions.Teleport.MaxWaitSeconds, puis tout est revérifié avant le déplacement.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Config.Competitions).Teleport

local Teleport = {}

local pending: { [Player]: any } = {} -- déplacement en attente de chargement (un seul par joueur : le dernier demandé gagne)

-- Vrai tant que le joueur attend le chargement de sa destination : sa position actuelle n'est pas encore significative.
function Teleport.isPending(player: Player): boolean
	return pending[player] ~= nil
end

local function rootOf(player: Player): (Model?, BasePart?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return character, if root and root:IsA("BasePart") then root else nil
end

local function stillGood(player: Player, character: Model?, opts: any): boolean
	if player.Parent == nil or player.Character ~= character then
		return false -- parti, mort puis réapparu : ce déplacement ne le concerne plus
	end
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid and humanoid.Health <= 0 then
		return false
	end
	if opts and opts.valid then
		local ok, res = pcall(opts.valid)
		return ok and res == true
	end
	return true
end

-- reason : "race_start" | "battle_spawn" | "contest_place" (Limits.Movement.RepositionReasons).
-- pos : { X, Y, Z } ; lookAt : { X, Y, Z }? (orientation horizontale).
-- opts (facultatif), utilisé seulement si le déplacement est différé : valid() -> boolean (la manche concerne toujours ce joueur ?),
-- arrived() (déplacé), cancelled() (abandonné).
-- Retour : true (déplacé tout de suite), "pending" (différé : zone en cours de chargement) ou false (refusé).
function Teleport.to(antiExploit, player: Player, pos, lookAt, reason: string, opts: any?): boolean | string
	if not antiExploit or type(antiExploit.reposition) ~= "function" then
		warn("[Competitions] AntiExploit.reposition indisponible : déplacement refusé (" .. tostring(reason) .. ")")
		return false
	end
	local from = Vector3.new(pos.X, pos.Y + 3, pos.Z)
	local cf = if lookAt then CFrame.lookAt(from, Vector3.new(lookAt.X, from.Y, lookAt.Z)) else CFrame.new(from)
	pending[player] = nil -- une demande plus récente remplace celle qui attendait
	local character, root = rootOf(player)
	if not character or not root then
		return false
	end
	if (root.Position - from).Magnitude <= Config.SkipDistance then
		return antiExploit.reposition(player, cf, reason) == true -- zone déjà chargée (rayon minimal de streaming)
	end
	local token = {}
	pending[player] = token
	local result = false
	local function finish()
		if pending[player] ~= token then
			return -- déjà déplacé, ou remplacé
		end
		pending[player] = nil
		local moved = stillGood(player, character, opts) and antiExploit.reposition(player, cf, reason) == true
		result = moved
		local after = if opts then (if moved then opts.arrived else opts.cancelled) else nil
		if after then
			local ok, err = pcall(after)
			if not ok then
				warn("[Competitions] après déplacement : " .. tostring(err))
			end
		end
	end
	task.spawn(function()
		pcall(function()
			player:RequestStreamAroundAsync(from, Config.StreamTimeout)
		end)
		finish()
	end)
	if pending[player] == token then
		task.delay(Config.MaxWaitSeconds, finish) -- réseau lent : le départ n'attend pas, le chargement continue
	end
	return if pending[player] == token then "pending" else result
end

return Teleport
