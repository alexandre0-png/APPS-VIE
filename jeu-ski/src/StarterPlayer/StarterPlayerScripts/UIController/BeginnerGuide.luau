-- UIController/BeginnerGuide : repère du débutant (boussole du HUD) vers le pied du tapis « Le Petit Pas ». Calcul 4 fois par seconde au
-- plus, et seulement tant que le repère est utile ; la flèche elle-même est tournée par HudView. Aucune minimap, aucun objet dans le monde.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local GuideModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("GuideModel"))
local Hud = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("Hud"))
local Village = require(Config:WaitForChild("Village"))

local BeginnerGuide = {}

local PERIOD = 0.25 -- s
local BoardingEnds = { arrived = true } -- fins de trajet qui laissent le joueur en haut ; les autres le rendent à la gare

local route = GuideModel.new(Village.beginnerRoute.points)
BeginnerGuide.NameKey = "track.verte_petitpas.name" -- nom court de la piste : celui du tapis (« Zauberteppich… ») ne tient pas sur téléphone

-- env : { hud, descents() -> nombre ou nil, guideStep() -> booléen, busy() -> booléen, onNear() }
function BeginnerGuide.new(env)
	local player = Players.LocalPlayer
	local guide = { boarded = false }
	local elapsed = 0

	-- Embarquement ou départ d'une piste : le repère s'efface jusqu'au retour au village.
	function guide.markBoarded()
		guide.boarded = true
	end

	function guide.tick(dt: number)
		elapsed += dt
		if elapsed < PERIOD then
			return
		end
		elapsed = 0
		local status = player:GetAttribute("LiftStatus")
		local liftIdle = status == nil or status == "idle"
		if not liftIdle then
			guide.boarded = true
		elseif guide.boarded and guide.riding and not BoardingEnds[tostring(player:GetAttribute("LiftLastEnd"))] then
			guide.boarded = false -- attente annulée ou trajet interrompu : retour à la gare
		end
		guide.riding = not liftIdle
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if not root or not root:IsA("BasePart") then
			Hud.setGuide(env.hud, nil, nil, nil)
			return
		end
		local pos = root.Position
		if guide.boarded and liftIdle then
			local c, half = Village.center, Village.halfSize
			if math.abs(pos.X - c.x) < half.x and math.abs(pos.Z - c.z) < half.z then
				guide.boarded = false -- revenu au village (réapparition, marche)
			end
		end
		if not GuideModel.wanted({ descents = env.descents(), guideStep = env.guideStep(), boarded = guide.boarded, liftIdle = liftIdle, busy = env.busy() }) then
			Hud.setGuide(env.hud, nil, nil, nil)
			return
		end
		local x, z, distance = GuideModel.target(route, pos.X, pos.Z)
		Hud.setGuide(env.hud, x, z, distance)
		if distance <= GuideModel.NearStuds then
			env.onNear()
		end
	end

	return guide
end

return BeginnerGuide
