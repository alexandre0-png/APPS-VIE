-- CharacterSpawn (Technique) : apparition des personnages seulement quand le monde est prêt (revue transversale E1).
-- Players.CharacterAutoLoads = false (default.project.json) : sans cela, le premier joueur d'un serveur apparaît avant le
-- terrain et le VillageSpawn (construits par MountainBootstrap), et tombe dans le vide.
-- Apparition : après Workspace.TerrainReady (au plus READY_TIMEOUT s, puis apparition quand même pour ne bloquer personne).
-- Réapparition : Players.RespawnTime après la mort, tant que le joueur est présent.
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local CharacterSpawn = {}

CharacterSpawn.READY_TIMEOUT = 60

local started = false
local spawning: { [Player]: boolean } = {}

local function waitWorldReady(timeout: number): boolean
	local t0 = os.clock()
	while Workspace:GetAttribute("TerrainReady") ~= true do
		if os.clock() - t0 >= timeout then
			return false
		end
		task.wait(0.25)
	end
	return true
end

local function spawnCharacter(player: Player)
	if spawning[player] or player.Parent == nil then
		return
	end
	spawning[player] = true
	local ok, err = pcall(function()
		player:LoadCharacter()
	end)
	spawning[player] = nil
	if not ok then
		warn("[CharacterSpawn] LoadCharacter " .. player.UserId .. " : " .. tostring(err))
	end
end

local function watch(player: Player)
	player.CharacterAdded:Connect(function(character)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.Died:Once(function()
				task.wait(Players.RespawnTime)
				if player.Parent and player.Character == character then
					spawnCharacter(player)
				end
			end)
		end
	end)
	task.spawn(function()
		if not waitWorldReady(CharacterSpawn.READY_TIMEOUT) then
			warn("[CharacterSpawn] TerrainReady absent après " .. CharacterSpawn.READY_TIMEOUT .. " s : apparition quand même")
		end
		if player.Parent and not player.Character then
			spawnCharacter(player)
		end
	end)
end

function CharacterSpawn.init()
	if started then
		return
	end
	started = true
	if Players.CharacterAutoLoads then
		-- Filet : le projet Rojo le pose déjà à false ; sinon (place éditée à la main) on le force ici.
		Players.CharacterAutoLoads = false
	end
	Players.PlayerAdded:Connect(watch)
	for _, p in Players:GetPlayers() do
		watch(p)
	end
	Players.PlayerRemoving:Connect(function(p)
		spawning[p] = nil
	end)
end

return CharacterSpawn
