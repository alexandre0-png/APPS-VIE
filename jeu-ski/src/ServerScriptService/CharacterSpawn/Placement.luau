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
local STREAM_TIMEOUT = 5 -- s : au-delà, déplacement quand même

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

-- Personnages dont le placement attend le chargement du village : un second appel laisserait la racine ancrée (il lirait l'ancrage du premier).
local pending: { [Instance]: boolean } = setmetatable({}, { __mode = "k" }) :: any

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
	-- Le village est chargé chez le client AVANT le déplacement (sinon il y arrive au-dessus d'un sol absent). Le personnage est
	-- immobilisé pendant ce temps : apparu dans le vide, il tomberait sous le plancher de destruction. Fil propre au joueur.
	if pending[character] then
		return false
	end
	pending[character] = true
	local wasAnchored = root.Anchored
	root.Anchored = true
	pcall(function()
		player:RequestStreamAroundAsync(cf.Position, STREAM_TIMEOUT)
	end)
	root.Anchored = wasAnchored
	pending[character] = nil
	if player.Parent == nil or player.Character ~= character or root.Parent == nil then
		return false -- parti ou réapparu pendant le chargement : la nouvelle apparition a son propre placement
	end
	local moved = false
	if antiExploit and type(antiExploit.reposition) == "function" then
		local ok, res = pcall(antiExploit.reposition, player, cf, "spawn")
		moved = ok and res == true
	end
	if not moved then
		character:PivotTo(cf)
	end
	print(("[Monde] joueur %d replacé au village (apparu en %.0f, %.0f, %.0f)"):format(player.UserId, pos.X, pos.Y, pos.Z))
	return true
end

return Placement
