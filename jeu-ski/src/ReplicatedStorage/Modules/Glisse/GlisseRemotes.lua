--!strict
-- GlisseRemotes : déclaration unique des RemoteEvents de la glisse (interface minimale en attendant le module
-- Remotes de la session Technique, voir docs/INTERFACES.md ; à fusionner dedans sans changer les noms).
-- Ces remotes sont COSMÉTIQUES : discipline affichée et état visible (glisse / air / chute). Aucune valeur de jeu,
-- aucun temps, aucun score ne transite par elles.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local GlisseRemotes = {}

GlisseRemotes.FOLDER = "GlisseRemotes"
GlisseRemotes.Names = {
	SetDiscipline = "Glisse_SetDiscipline", -- client -> serveur : "ski" | "snowboard" | "none"
	SetState = "Glisse_SetState", -- client -> serveur : 0 glisse, 1 air, 2 chute
}
GlisseRemotes.States = { Ride = 0, Air = 1, Crash = 2 }
GlisseRemotes.Disciplines = { ski = true, snowboard = true, none = true }

-- Serveur : crée le dossier et les RemoteEvents (idempotent).
function GlisseRemotes.create(): Folder
	assert(RunService:IsServer(), "GlisseRemotes.create est réservé au serveur")
	local folder = ReplicatedStorage:FindFirstChild(GlisseRemotes.FOLDER)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = GlisseRemotes.FOLDER
		folder.Parent = ReplicatedStorage
	end
	for _, name in GlisseRemotes.Names do
		if not folder:FindFirstChild(name) then
			local r = Instance.new("RemoteEvent")
			r.Name = name
			r.Parent = folder
		end
	end
	return folder :: Folder
end

-- Client ou serveur : récupère un RemoteEvent (attente bornée côté client).
function GlisseRemotes.get(key: string): RemoteEvent?
	local name = GlisseRemotes.Names[key]
	assert(name, "remote inconnue : " .. key)
	local folder = ReplicatedStorage:WaitForChild(GlisseRemotes.FOLDER, 15)
	if not folder then
		warn("[Glisse] dossier de remotes introuvable : mode local sans réplication de la discipline")
		return nil
	end
	return folder:WaitForChild(name, 15) :: RemoteEvent?
end

return GlisseRemotes
