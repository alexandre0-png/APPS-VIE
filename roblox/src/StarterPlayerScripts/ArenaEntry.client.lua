-- LocalScript : StarterPlayerScripts/ArenaEntry
-- Retour Studio (refonte v3, « soucis au niveau de l'entrée de l'arène ») : le colisée Blender est posé sans collision ni requête (Assets.place) :
-- la caméra de Roblox ne s'y accroche donc pas et pouvait se retrouver DANS ses murs (écran rempli de blanc). Ici, côté client seulement :
--   * quand la caméra est dans l'entrée ou dans l'épaisseur des murs (Shared/ArenaGate.cameraFade, pur et testé), le colisée est estompé
--     (LocalTransparencyModifier 0,7), puis rendu dès que la caméra en sort ;
--   * les pièces non texturées du colisée plus claires que ArenaGate.MAX_LUMA (blanc pur) sont ramenées à une pierre claire (même teinte).
-- Modification LOCALE seulement (rien n'est répliqué) ; 10 contrôles par seconde, écriture seulement au changement d'état. Aucune erreur ne sort (pcall).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local AG = require(Shared:WaitForChild("ArenaGate"))

local FADE = 0.7
local A = Config.Map2 and Config.Map2.arena
local S = { model = nil, parts = {}, faded = false }

local function findModel()
	local world = workspace:FindFirstChild("World")
	local decor = world and world:FindFirstChild("BlenderDecor")
	return decor and decor:FindFirstChild("Decor_arena_colosseum") or nil
end

local function soften(p)
	pcall(function()
		if p:IsA("MeshPart") and p.TextureID ~= "" then
			return -- texture : la couleur n'est pas appliquée
		end
		local c = p.Color
		local r, g, b = AG.soften(c.R * 255, c.G * 255, c.B * 255)
		if math.abs(r - c.R * 255) > 0.5 or math.abs(g - c.G * 255) > 0.5 then
			p.Color = Color3.fromRGB(r, g, b)
		end
	end)
end

local function refreshModel()
	local m = findModel()
	if m == S.model then
		return
	end
	S.model, S.parts, S.faded = m, {}, false
	if not m then
		return
	end
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then
			S.parts[#S.parts + 1] = d
			soften(d)
		end
	end
end

local function apply(fade)
	S.faded = fade
	local v = fade and FADE or 0
	for _, p in ipairs(S.parts) do
		pcall(function()
			p.LocalTransparencyModifier = v
		end)
	end
end

if A then
	task.spawn(function()
		local n = 0
		while true do
			task.wait(0.1)
			pcall(function()
				n = n + 1
				if n % 20 == 1 then
					refreshModel() -- le décor Blender arrive après le démarrage (et peut être reconstruit)
				end
				local cam = workspace.CurrentCamera
				if not (cam and S.model) then
					return
				end
				local p = cam.CFrame.Position
				local want = AG.cameraFade(A, p.X, p.Y, p.Z)
				if want ~= S.faded then
					apply(want)
				end
			end)
		end
	end)
end
