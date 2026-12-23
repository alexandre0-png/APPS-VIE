-- CharacterSpawn (Technique) : apparition des personnages seulement quand le monde est prêt (revue transversale E1).
-- Players.CharacterAutoLoads = false (default.project.json) : sans cela, le premier joueur d'un serveur apparaît avant le
-- terrain et le VillageSpawn (construits par MountainBootstrap), et tombe dans le vide.
-- Apparition : après Workspace.TerrainReady (au plus READY_TIMEOUT s, puis apparition quand même pour ne bloquer personne).
-- Réapparition : Players.RespawnTime après la mort, tant que le joueur est présent.
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local CharacterSpawn = {}

-- 180 s (60 s auparavant) : la construction du monde consomme environ 55 s de calcul Luau mesurées dans l'émulateur
-- (docs/EXECUTION-REELLE.md), donc 60 s tombait en pleine construction : le joueur apparaissait en (0, 100, 0), sans sol ni
-- SpawnLocation, tombait dans le vide puis était replacé. Attendre est strictement préférable : TerrainReady est posé dans tous
-- les cas par MountainBootstrap, même si une étape échoue.
CharacterSpawn.READY_TIMEOUT = 180
CharacterSpawn.LATE_TIMEOUT = 240 -- attente supplémentaire de TerrainReady après une apparition forcée

local started = false
local spawning: { [Player]: boolean } = {}
local afterLoad: ((Player) -> ())? = nil -- Placement : replace au village un personnage apparu hors du plateau (monde incomplet)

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
	elseif afterLoad then
		local okAfter, errAfter = pcall(afterLoad, player)
		if not okAfter then
			warn("[CharacterSpawn] placement au village " .. player.UserId .. " : " .. tostring(errAfter))
		end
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
		local ready = waitWorldReady(CharacterSpawn.READY_TIMEOUT)
		if not ready then
			warn("[CharacterSpawn] TerrainReady absent après " .. CharacterSpawn.READY_TIMEOUT .. " s : apparition quand même")
		end
		if player.Parent and not player.Character then
			spawnCharacter(player)
		end
		-- Apparu avant le terrain : le monde est prêt plus tard, le joueur est alors replacé au village (il serait tombé dans le vide).
		if not ready and afterLoad and waitWorldReady(CharacterSpawn.LATE_TIMEOUT) and player.Parent then
			local okLate, errLate = pcall(afterLoad, player)
			if not okLate then
				warn("[CharacterSpawn] placement tardif au village " .. player.UserId .. " : " .. tostring(errLate))
			end
		end
	end)
end

-- opts.afterLoad(player) (facultatif) : appelé après chaque LoadCharacter réussi et après une apparition forcée avant TerrainReady.
function CharacterSpawn.init(opts: { afterLoad: ((Player) -> ())? }?)
	if started then
		return
	end
	started = true
	afterLoad = if opts then opts.afterLoad else nil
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
