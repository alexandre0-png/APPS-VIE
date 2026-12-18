--!strict
-- Placement : garantit qu'un joueur qui apparaît (première connexion, réapparition) se retrouve AU VILLAGE (zone de départ du jeu) et jamais
-- au milieu d'une piste ni dans le vide. Le point d'apparition normal est la SpawnLocation « VillageSpawn » (VillageBuilder) ; ce filet
-- replace le personnage quand elle est absente ou ignorée (SpawnLocation manquante, apparition forcée avant le terrain).
-- Déplacement par AntiExploit.reposition (raison « spawn ») : le client est prévenu et aucune infraction n'est comptée.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WorldAudit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("WorldAudit")) :: any
local Village = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Village")) :: any

local Placement = {}

local LIFT = 4 -- studs au-dessus du point d'apparition (le personnage se pose, sans traverser la place)

-- Point d'apparition cible : la SpawnLocation taguée si elle existe, sinon la formule de Config/Village (même point que VillageBuilder).
function Placement.target(): Vector3
	for _, inst in ipairs(CollectionService:GetTagged("VillageSpawn")) do
		if inst:IsA("BasePart") then
			return inst.Position + Vector3.new(0, LIFT, 0)
		end
	end
	local p = WorldAudit.villageSpawnPoint(Village)
	return Vector3.new(p.x, p.y + LIFT, p.z)
end

-- Replace le joueur au village s'il n'y est pas (ou s'il est tombé sous le plateau). Retourne true si déplacé.
function Placement.place(player: Player, antiExploit: any?): boolean
	local character = player.Character
	if not character then
		return false
	end
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if not root or not root:IsA("BasePart") or player.Character ~= character then
		return false
	end
	local pos = root.Position
	if not WorldAudit.needsRespawnFix(Village, pos.X, pos.Y, pos.Z) then
		return false
	end
	local cf = CFrame.new(Placement.target())
	local moved = false
	if antiExploit and type(antiExploit.reposition) == "function" then
		local ok, res = pcall(antiExploit.reposition, player, cf, "spawn")
		moved = ok and res == true
	end
	if not moved then
		character:PivotTo(cf)
	end
	pcall(function()
		player:RequestStreamAroundAsync(cf.Position, 5) -- le village est chargé côté client avant que le joueur ne le voie
	end)
	print(("[Monde] joueur %d replacé au village (apparu en %.0f, %.0f, %.0f)"):format(player.UserId, pos.X, pos.Y, pos.Z))
	return true
end

return Placement
