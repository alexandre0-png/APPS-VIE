-- ModuleScript : ReplicatedStorage/Shared/SpawnGuard
-- Garantit qu'un joueur a toujours un personnage dans la zone de jeu : (1) si aucun personnage n'apparaît dans les `noCharTimeout`
-- secondes (script d'arrivée planté, CharacterAutoLoads coupé), il est chargé ici ; (2) un joueur sous le sol, hors zone, trop haut ou en
-- chute libre est replacé au point de départ ; (3) chaque événement est tracé dans la console serveur avec le préfixe [Spawn] (journal DebugLog :
-- Studio ou Config.DEBUG_LOG seulement ; les anomalies, chargement forcé et boucle de sauvetages, restent des warn toujours affichés) ; (4) VAGUE 1 (rôle
-- « game ») : un joueur coincé dans une POCHE sans sortie (MapGeo.enclosed : eau comprise) plus de `pocketSeconds` est ramené à son dernier point
-- sûr (dernière position posée, hors poche et hors de l'eau), sinon au point de départ.
-- Les décisions sont dans Spawn (pur, testé) ; ce module n'applique que du Roblox. Aucune erreur ne sort d'ici (tout sous pcall).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Spawn = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Spawn"))
local DebugLog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DebugLog"))
local LogLine = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("LogLine")) -- warn court « [Module] message » sans spam (toujours affiché)

local SpawnGuard = {}

-- opts = { role = "game" | "hub", safeCFrame = function(player) -> CFrame, interval = 0.5, exempt = function(player) -> boolean (facultatif), onPlace = function(player) (facultatif : appelé après chaque replacement) }
-- exempt : joueur volontairement hors de la zone (salon du Château, hors carte) : ce filet l'ignore, son propre anti-coincé le surveille.
function SpawnGuard.attach(opts)
	local cfg = Spawn.PRESETS[opts.role] or Spawn.PRESETS.game
	local tally = Spawn.newTally()
	local noChar = {} -- Player -> secondes sans personnage
	local loading = {} -- Player -> true pendant un LoadCharacterAsync lancé ici
	local pocketFor = {} -- Player -> secondes passées dans une poche (VAGUE 1)
	local lastSafe = {} -- Player -> Vector3 du dernier point sûr (VAGUE 1)
	-- Géométrie de la carte (rôle « game » seulement) : sans elle, le filet fonctionne comme avant (aucune poche détectée).
	local geo = nil
	if opts.role == "game" and cfg.pocketSeconds then
		pcall(function()
			local Shared = ReplicatedStorage:WaitForChild("Shared")
			local Config = require(Shared:WaitForChild("Config"))
			local g = require(Shared:WaitForChild("MapGeo")).new(Config)
			g.pockets() -- grille calculée une fois au démarrage (pas au premier sauvetage)
			geo = g -- seulement si le calcul a réussi : jamais recalculé à chaque tour
		end)
	end
	-- Poche (consultation O(1) de la grille) à chaque tour ; l'eau (plus coûteuse) seulement dans une poche ou quand `withWater` (1 tour sur 4,
	-- pour le dernier point sûr). Les appelants sont déjà sous pcall.
	local function geoState(x, y, z, withWater)
		if not geo or type(x) ~= "number" or type(y) ~= "number" or type(z) ~= "number" then
			return false, false, false
		end
		local e = geo.enclosed(x, z)
		if e and y > geo.groundY(x, z) + 9 then
			e = false -- en l'air (pont, saut) : pas au sol de la poche
		end
		local checked = withWater == true or e
		local w = checked and geo.waterEdgeDist(x, z, false) < -1 and not geo.onDock(x, z)
		return e == true, w == true, checked
	end
	local ticks = {} -- Player -> compteur de tours (eau vérifiée 1 tour sur 4)
	local function log(msg)
		DebugLog.print("[Spawn] (" .. opts.role .. ") " .. msg)
	end

	local function safeCF(player)
		local ok, cf = pcall(opts.safeCFrame, player)
		if ok and typeof(cf) == "CFrame" then
			return cf
		end
		return CFrame.new(0, 10, 0)
	end

	local function place(player, root, reason)
		local n = tally.add(reason, os.clock())
		local cf = safeCF(player)
		local spot = lastSafe[player]
		if Spawn.rescueTarget(reason, spot ~= nil) == "lastSafe" then
			cf = CFrame.new(spot + Vector3.new(0, 3, 0))
		end
		pocketFor[player] = 0
		pcall(function()
			root.AssemblyLinearVelocity = Vector3.zero
			root.AssemblyAngularVelocity = Vector3.zero
			root.CFrame = cf
		end)
		if opts.onPlace then -- le script de jeu est prévenu (son contrôle de déplacement ne doit pas recaler ce sauvetage voulu)
			pcall(opts.onPlace, player)
		end
		log(player.Name .. " replacé (" .. reason .. ") vers " .. string.format("%.0f, %.0f, %.0f", cf.X, cf.Y, cf.Z) .. " [" .. tally.total .. " au total]")
		if n > 6 then
			LogLine.warn("Spawn", "(" .. opts.role .. ") plus de 6 sauvetages en une minute : un joueur retombe en boucle, vérifie le point de départ")
		end
	end

	Players.PlayerAdded:Connect(function(player)
		log(player.Name .. " arrivé (" .. #Players:GetPlayers() .. " joueur(s), CharacterAutoLoads = " .. tostring(Players.CharacterAutoLoads) .. ")")
		player.CharacterAdded:Connect(function(char)
			task.defer(function()
				local root = char:WaitForChild("HumanoidRootPart", 5)
				if root and player.Parent then
					local st = { hasChar = true, alive = true, x = root.Position.X, y = root.Position.Y, z = root.Position.Z, vy = 0 }
					local reason = Spawn.rescueReason(st, cfg)
					if reason then
						place(player, root, reason)
					end
				end
			end)
		end)
	end)

	task.spawn(function()
		while true do
			task.wait(opts.interval or 0.5)
			for _, player in ipairs(Players:GetPlayers()) do
				pcall(function()
					local char = player.Character
					local root = char and char:FindFirstChild("HumanoidRootPart")
					local hum = char and char:FindFirstChildOfClass("Humanoid")
					if not root then
						noChar[player] = (noChar[player] or 0) + (opts.interval or 0.5)
					else
						noChar[player] = 0
					end
					local pos = root and root.Position
					local st = {
						hasChar = root ~= nil, alive = hum == nil or hum.Health > 0, waited = noChar[player] or 0,
						x = pos and pos.X, y = pos and pos.Y, z = pos and pos.Z, vy = root and root.AssemblyLinearVelocity.Y or 0,
					}
					if pos then
						ticks[player] = ((ticks[player] or 0) + 1) % 4
						local checked
						st.enclosed, st.inWater, checked = geoState(pos.X, pos.Y, pos.Z, ticks[player] == 0)
						pocketFor[player] = st.enclosed and (pocketFor[player] or 0) + (opts.interval or 0.5) or 0
						st.enclosedFor = pocketFor[player]
						if geo and checked and Spawn.isSafeSpot(st, cfg) then
							lastSafe[player] = pos
						end
					end
					local reason = Spawn.rescueReason(st, cfg)
					if reason and reason ~= "nochar" and opts.exempt and opts.exempt(player) == true then
						reason = nil
					end
					if reason == "nochar" then
						if not loading[player] and player.Parent then
							loading[player] = true
							noChar[player] = 0
							tally.add("nochar", os.clock())
							LogLine.warn("Spawn", "(" .. opts.role .. ") " .. player.Name .. " sans personnage depuis " .. cfg.noCharTimeout .. " s : chargement forcé") -- anomalie : toujours affichée
							task.spawn(function()
								local ok, err = pcall(function()
									player:LoadCharacterAsync()
								end)
								if not ok then
									LogLine.warn("Spawn", "(" .. opts.role .. ") LoadCharacterAsync a échoué pour " .. player.Name .. " : " .. tostring(err))
								end
								loading[player] = nil
							end)
						end
					elseif reason and root then
						place(player, root, reason)
					end
				end)
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		noChar[player] = nil
		loading[player] = nil
		pocketFor[player] = nil
		lastSafe[player] = nil
		ticks[player] = nil
	end)
	log("filet de sécurité actif (sol " .. cfg.floorY .. ", demi-zone " .. cfg.half .. ")")
	return tally
end

return SpawnGuard
