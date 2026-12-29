--!strict
-- WorldAuditClient : équivalent client du rapport de monde, pour ce qui est LOCAL (le serveur ne le voit pas) : forêt, piquets, PNJ/dameuses/canons,
-- porteurs des remontées, modèles de décor reçus (liste des noms manquants), traînées. 45 s après TerrainReady puis toutes les 120 s (5 passes).
-- Format : « [Monde] catégorie : trouvé N / attendu ≥ M » ; catégorie sous le seuil → warn avec la cause probable ; résumé « [Monde] OK » ou
-- « [Monde] INCOMPLET : liste ». Désactivable : attribut Workspace WorldAudit = false. Lecture seule. NON TESTÉ DANS STUDIO (logique pure : tests/world_audit.luau).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Core = require(Shared:WaitForChild("WorldAudit")) :: any
local DecorLoad = require(Shared:WaitForChild("DecorLoad")) :: any
local Lifts = require(Config:WaitForChild("Lifts")) :: any
local WorldLife = require(Config:WaitForChild("WorldLife")) :: any
local DecorModels = require(Config:WaitForChild("DecorModels")) :: any
local DecorAssets = DecorLoad.loadable(require(Config:WaitForChild("DecorAssets")) :: any) -- sans les modèles jamais posés (non chargés)

local player = Players.LocalPlayer

local function num(inst: Instance?, attr: string): number
	local v = inst and inst:GetAttribute(attr)
	return if type(v) == "number" then v else 0
end

-- Porteurs attendus : remontées construites (Ready, T0) dont le milieu est à portée de la caméra (même règle que LiftVisuals).
local function carriers(): (number, number)
	local cam = Workspace.CurrentCamera
	local root = Workspace:FindFirstChild("Lifts")
	if not cam or not root then
		return 0, 0
	end
	local allowDev = Workspace:GetAttribute("AllowDevContent") == true
	local expected, alive = 0, 0
	for _, lift in ipairs(Lifts.list(allowDev)) do
		local folder = if lift.enabled then root:FindFirstChild(lift.id) else nil
		if folder and folder:GetAttribute("Ready") and type(folder:GetAttribute("T0")) == "number" then
			local mid = Vector3.new((lift.bottom.x + lift.top.x) / 2, (lift.bottom.y + lift.top.y) / 2, (lift.bottom.z + lift.top.z) / 2)
			if (cam.CFrame.Position - mid).Magnitude < WorldLife.LiftVisuals.activeDistance + (lift.top.y - lift.bottom.y) then
				expected += 1
				local group = folder:FindFirstChild("Carriers_" .. lift.id)
				if num(group, "Carriers") > 0 then -- porteurs suivis par LiftVisuals (les plus lointains ne sont pas affichés)
					alive += 1
				end
			end
		end
	end
	return alive, expected
end

local function run(): (boolean, { any })
	while Workspace:GetAttribute("PerfTrial") ~= nil do
		task.wait(1) -- mesure guidée : forêt ou porteurs coupés exprès, le rapport attend la remise en état
	end
	local forest = Workspace:FindFirstChild("ForestLocal")
	local poles = Workspace:FindFirstChild("PolesLocal")
	local npcPlanned = num(Workspace:FindFirstChild("NpcSkiersLocal"), "Planned")
		+ num(Workspace:FindFirstChild("PedestriansLocal"), "Planned")
		+ num(Workspace:FindFirstChild("AmbientLocal"), "Planned")
	local alive, wanted = carriers()

	local lib = ReplicatedStorage:FindFirstChild("DecorModels")
	local present: { [string]: boolean } = {}
	for _, m in ipairs(if lib then lib:GetChildren() else {}) do
		present[m.Name] = true
	end
	-- piquets : créés par petits paquets quand la caméra se déplace ; laisser finir le passage en cours avant de compter
	for _ = 1, 6 do
		if not poles or num(poles, "Alive") >= num(poles, "Wanted") then
			break
		end
		task.wait(0.5)
	end
	local names = Core.clientModelNames(DecorModels.Models, DecorLoad.needsClient, DecorAssets)
	local missing = Core.missingNames(names, present)

	local anyNpc = WorldLife.NpcSkiers.enabled or WorldLife.Pedestrians.enabled or #WorldLife.Ambient.groomers > 0
	local cats = Core.clientCategories({
		forestEnabled = WorldLife.Forest.enabled,
		forestAlive = num(forest, "Alive"),
		forestPlanned = num(forest, "Planned"),
		polesPlanned = num(poles, "Planned"),
		polesPlanExpected = if WorldLife.Poles.enabled then 1 else 0,
		polesWanted = num(poles, "Wanted"),
		polesAlive = num(poles, "Alive"),
		npcPlanned = npcPlanned,
		npcExpected = if anyNpc then 1 else 0,
		carriersAlive = alive,
		carriersExpected = wanted,
		decorPresent = #names - #missing,
		decorExpected = #names,
		trailReady = if player:GetAttribute("TrailFxReady") == true then 1 else 0,
	}, WorldLife.Forest.maxItems.pc)

	print("[Monde] ===== rapport du monde (client) =====")
	for _, c in ipairs(cats) do
		print(Core.line(c))
		if not c.ok then
			warn(("[Monde] ⚠ %s : %d manquant(s). Cause probable : %s"):format(c.label, c.expected - c.found, c.cause))
			if c.id == "forest_alive" and forest and forest:GetAttribute("EnvReady") == false then
				warn("[Monde] forêt : ForestWorld.env a échoué (voir « [Forest] monde indisponible » plus haut)")
			elseif c.id == "forest_alive" and not forest then
				warn("[Monde] forêt : dossier Workspace.ForestLocal absent, ForestClient n'a pas démarré (WorldLife.Forest.enabled ?)")
			elseif c.id == "decor_models_client" and #missing > 0 then
				warn("[Monde] modèles manquants côté client (" .. #missing .. ") : " .. table.concat(missing, ", "))
			end
		end
	end
	local ok, summary = Core.summary(cats)
	if ok then
		print(summary)
	else
		warn(summary)
	end
	return ok, cats
end

task.spawn(function()
	local waited = 0
	while Workspace:GetAttribute("TerrainReady") ~= true and waited < 300 do
		task.wait(0.5)
		waited += 0.5
	end
	for runIndex = 1, Core.SCHEDULE.maxRuns do
		local delay = Core.delayBefore(runIndex)
		if delay then
			task.wait(delay)
		end
		if Workspace:GetAttribute("WorldAudit") == false then
			return -- désactivé (relu avant chaque passe)
		end
		local ok, err = pcall(run)
		if not ok then
			warn("[Monde] rapport client en échec : " .. tostring(err))
		end
	end
end)
