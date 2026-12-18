-- UIController/UISounds : joue les sons d'interface (clic, survol, ouverture, erreur, toast, gains, niveau…) dans le SoundGroup
-- « Effects » (piloté par le curseur de volume des effets). Identifiants uniquement via Config/Sounds ; son absent ou
-- non approuvé = silence, sans erreur. Coupé en partie par « réduire les effets ».
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local SoundModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("SoundModel"))
local Sounds = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Sounds"))

local UISounds = {}

local MIN_INTERVAL = 0.06 -- secondes : évite de saturer (survols rapides)
local lastPlayed: { [string]: number } = {}

local function group(): SoundGroup?
	local g = SoundService:FindFirstChild("Effects")
	if g and g:IsA("SoundGroup") then
		return g
	end
	return nil
end

function UISounds.play(name: string, reduceEffects: boolean)
	local info = SoundModel.resolve(Sounds, name, reduceEffects)
	if not info then
		return
	end
	local now = os.clock()
	if lastPlayed[name] and now - lastPlayed[name] < MIN_INTERVAL then
		return
	end
	lastPlayed[name] = now
	local sound = Instance.new("Sound")
	sound.Name = "UI_" .. name
	sound.SoundId = info.assetId
	sound.Volume = info.volume
	sound.SoundGroup = group()
	sound.Parent = SoundService
	sound.Ended:Connect(function()
		sound:Destroy()
	end)
	sound:Play()
	-- filet de sécurité : un son qui ne se charge jamais (non approuvé) ne reste pas indéfiniment
	task.delay(8, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

return UISounds
