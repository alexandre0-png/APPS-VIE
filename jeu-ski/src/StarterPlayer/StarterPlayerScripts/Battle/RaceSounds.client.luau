-- RaceSounds : sons de course (compte à rebours 3-2-1, départ, points de contrôle, arrivée). NON testé en Studio.
-- Écoute RaceState (valeurs serveur) ; les ids viennent de Config/Sounds via les clés de Competitions.BattleHud.Sounds.
-- Le 3-2-1 visuel reste dans UIController/RaceOverlay (Interface) : ici le son seulement, aligné sur `goAt` (horloge serveur).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Competitions = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Competitions"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Client"))
local RaceModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("RaceModel"))
local SoundBank = require(script.Parent:WaitForChild("SoundBank"))

local bank = SoundBank.new()
local keys = Competitions.BattleHud.Sounds
local token = 0
local current = nil -- course suivie (RaceModel.track) : un message d'une autre course est muet

local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local raceState = Remotes.get(Remotes.Names.RaceState) :: RemoteEvent
raceState.OnClientEvent:Connect(function(state: any)
	local accepted
	current, accepted = RaceModel.track(current, state)
	if not accepted then
		return
	end
	if state.phase == "countdown" and type(state.goAt) == "number" then
		token += 1
		local mine = token
		for n = 3, 1, -1 do
			local delay = state.goAt - n - serverNow()
			if delay > -0.2 then
				task.delay(math.max(0, delay), function()
					if mine == token then
						bank:play(keys["countdown" .. n])
					end
				end)
			end
		end
		local goDelay = state.goAt - serverNow()
		if goDelay > -0.2 then
			task.delay(math.max(0, goDelay), function()
				if mine == token then
					bank:play(keys.go)
				end
			end)
		end
	elseif state.phase == "cancelled" or state.phase == "left" then
		token += 1 -- annule les sons en attente
	elseif state.phase == "event" and type(state.event) == "table" then
		if state.event.type == "checkpoint" then
			bank:play(keys.checkpoint)
		elseif state.event.type == "finish" then
			bank:play(keys.finish)
		end
	end
end)
