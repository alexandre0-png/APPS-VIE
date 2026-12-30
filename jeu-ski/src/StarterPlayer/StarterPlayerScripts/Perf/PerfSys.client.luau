--!strict
-- Perf/PerfSys : journal de diagnostic client, INACTIF par défaut. Activer : attribut Workspace PerfDebug = true (Studio : Explorer > Workspace >
-- Properties > Attributes > ajouter PerfDebug de type bool, coché ; ou ligne de commande Studio). Toutes les 10 s : une ligne [PerfSys] par système
-- (pièces, MeshParts, triangles ESTIMÉS, lumières, émetteurs, particules estimées, temps par image, éléments créés) + une ligne `_total`
-- (mémoire Lua / totale / graphique, fps moyenne, p10, p50, p90, qualité de base et limite automatique). Format : Shared/PerfKit.formatLine.
-- Une pièce masquée (Transparency ou LocalTransparencyModifier à 1) ne compte ni en pièces ni en triangles.
-- Les triangles viennent de Config/PerfBudget.Tris (comptés dans les FBX), ce ne sont PAS des mesures du moteur. NON TESTÉ DANS STUDIO.
-- MESURE GUIDÉE (même attribut) : 60 s après l'activation, ombres du soleil, porteurs, forêt, bâtiments et post-effets sont coupés tour à tour
-- pendant 8 s puis remis en état ; une ligne `[PerfSys] essai=…` par élément puis un résumé trié. Rester immobile : il suffit de copier l'Output.
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local Workspace = game:GetService("Workspace")

local PerfBudget = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("PerfBudget")) :: any
local PerfKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PerfKit")) :: any
local Probe = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PerfProbe")) :: any

local player = Players.LocalPlayer
local INTERVAL = PerfBudget.Diag.intervalSec
local SYSTEMS = { -- système -> dossier du Workspace
	forest = "ForestLocal",
	poles = "PolesLocal",
	marks = "MarksLocal",
	lifts = "Lifts", -- gares, câbles et porteurs locaux (Lifts/LiftVisuals)
	pylons = "PylonsLocal",
	plantings = "PlantingsLocal",
	npc = "NpcSkiersLocal",
	pedestrians = "PedestriansLocal",
	avalanche = "AvalancheLocal",
	ambient = "AmbientLocal",
}

local frames = 0
local sampleFrames, sampleAcc = 0, 0
local samples: { number } = {}
RunService.Heartbeat:Connect(function(dt)
	if not Probe.enabled then
		return
	end
	frames += 1
	sampleFrames += 1
	sampleAcc += dt
	if sampleAcc >= 0.5 then
		table.insert(samples, sampleFrames / sampleAcc)
		sampleFrames, sampleAcc = 0, 0
	end
end)

local function unitTris(u: Instance): number
	return PerfKit.treeTris(PerfBudget, u)
end

local function countLights(root: Instance, row: { [string]: number })
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("Light") then
			if d.Enabled then
				row.lights = (row.lights or 0) + 1
			end
		elseif d:IsA("ParticleEmitter") then
			if d.Enabled then
				row.emitters = (row.emitters or 0) + 1
				row.particles = (row.particles or 0) + d.Rate * d.Lifetime.Max -- vivantes estimées en régime établi
			end
		elseif d:IsA("BasePart") and PerfKit.drawn(d) then
			row.parts = (row.parts or 0) + 1
			if d:IsA("MeshPart") then
				row.meshes = (row.meshes or 0) + 1
			end
		end
	end
end

local function memoryTag(name: string): number
	local ok, v = pcall(function()
		return Stats:GetMemoryUsageMbForTag((Enum.DeveloperMemoryTag :: any)[name])
	end)
	return if ok and type(v) == "number" then v else 0
end

local function percentiles(): (number, number, number, number)
	local avg = 0
	for _, v in ipairs(samples) do
		avg += v
	end
	avg = if #samples > 0 then avg / #samples else 0
	return avg, PerfKit.percentile(samples, 0.1) or 0, PerfKit.percentile(samples, 0.5) or 0, PerfKit.percentile(samples, 0.9) or 0
end

local started = os.clock()
local function report()
	local rows = Probe.drain(frames)
	-- systèmes locaux : comptage des instances vivantes du dossier
	for sys, folderName in pairs(SYSTEMS) do
		local folder = Workspace:FindFirstChild(folderName)
		local row = rows[sys]
		if not row then
			row = {}
			rows[sys] = row
		end
		if folder then
			row.parts, row.meshes, row.lights, row.emitters, row.particles = 0, 0, 0, 0, 0
			countLights(folder, row)
			if sys ~= "forest" or not row.tris then
				row.tris = unitTris(folder)
			end
		end
	end
	-- décor du village remplacé par des modèles (DecorSwap : attribut SwappedFrom) et totaux de la scène
	local village = { parts = 0, meshes = 0, tris = 0, lights = 0, emitters = 0, particles = 0 }
	local world = { parts = 0, meshes = 0, lights = 0, emitters = 0, particles = 0 }
	local lights, particles = { lights = 0, emitters = 0, particles = 0 }, { lights = 0, emitters = 0, particles = 0 }
	local scanned = 0
	for _, d in ipairs(Workspace:GetDescendants()) do
		scanned += 1
		if scanned % 4000 == 0 then
			task.wait() -- parcours étalé : le journal ne doit pas créer de saccade
		end
		if d:IsA("Model") and d:GetAttribute("SwappedFrom") ~= nil then
			village.tris += unitTris(d)
			for _, p in ipairs(d:GetDescendants()) do
				if p:IsA("BasePart") and PerfKit.drawn(p) then
					village.parts += 1
					if p:IsA("MeshPart") then
						village.meshes += 1
					end
				end
			end
		elseif d:IsA("BasePart") and PerfKit.drawn(d) then
			world.parts += 1
			if d:IsA("MeshPart") then
				world.meshes += 1
			end
		elseif d:IsA("Light") and d.Enabled then
			lights.lights += 1
		elseif d:IsA("ParticleEmitter") and d.Enabled then
			particles.emitters += 1
			particles.particles += d.Rate * d.Lifetime.Max
		end
	end
	rows.village = (function()
		local r = rows.village or {}
		for k, v in pairs(village) do
			r[k] = v
		end
		return r
	end)()
	-- triangles de toute la scène : table par modèle (LOD compris), 12 par pièce simple visible ; terrain et personnages d'autrui non détaillés
	local visited = 0
	world.tris = PerfKit.treeTris(PerfBudget, Workspace, function()
		visited += 1
		if visited % 4000 == 0 then
			task.wait()
		end
	end)
	rows.world = rows.world or {}
	for k, v in pairs(world) do
		rows.world[k] = v
	end
	rows.lights = { lights = lights.lights }
	rows.particles = { emitters = particles.emitters, particles = particles.particles }
	local t = os.clock() - started
	local names = {}
	for sys in pairs(rows) do
		table.insert(names, sys)
	end
	table.sort(names)
	for _, sys in ipairs(names) do
		print(PerfKit.formatLine(t, sys, rows[sys]))
	end
	local avg, p10, p50, p90 = percentiles()
	print(PerfKit.formatSummary(t, {
		luaMb = collectgarbage("count") / 1024,
		totalMb = Stats:GetTotalMemoryUsageMb(),
		gfxMeshMb = memoryTag("GraphicsMeshParts"),
		gfxTexMb = memoryTag("GraphicsTexture"),
		fps = avg,
		p10 = p10,
		p50 = p50,
		p90 = p90,
		quality = player:GetAttribute("Ski_QualityBase") or player:GetAttribute("Ski_Quality") or 0,
		cap = player:GetAttribute("Ski_AutoCap") or 4,
	}))
	frames = 0
	table.clear(samples)
end

----------------------------------------------------------------------------------------------------
-- Mesure guidée : chaque élément est coupé puis remis exactement en état. `off()` coupe et renvoie la fonction de remise en état.
----------------------------------------------------------------------------------------------------
local TRIAL = PerfBudget.Diag.trial

-- Rend invisibles les pièces sous les dossiers donnés (elles restent solides : le joueur ne tombe pas), y compris celles qui arrivent pendant l'essai.
local function hideParts(roots: { Instance? }): () -> ()
	local before: { [BasePart]: number } = {}
	local conns: { RBXScriptConnection } = {}
	local function hide(d: Instance)
		if d:IsA("BasePart") and before[d] == nil then
			before[d] = d.LocalTransparencyModifier
			d.LocalTransparencyModifier = 1
		end
	end
	for _, r in pairs(roots) do
		for _, d in ipairs((r :: Instance):GetDescendants()) do
			hide(d)
		end
		table.insert(conns, (r :: Instance).DescendantAdded:Connect(hide))
	end
	return function()
		for _, c in ipairs(conns) do
			c:Disconnect()
		end
		for d, v in pairs(before) do
			d.LocalTransparencyModifier = v
		end
	end
end

local ELEMENTS: { { name: string, off: () -> () -> () } } = {
	{
		name = "ombres",
		off = function()
			local before = Lighting.GlobalShadows
			Lighting.GlobalShadows = false
			return function()
				Lighting.GlobalShadows = before
			end
		end,
	},
	{
		name = "porteurs", -- LiftVisuals lit Workspace.PerfTrial et retire tous ses porteurs (affichage et calcul)
		off = function()
			return function() end
		end,
	},
	{
		name = "foret",
		off = function()
			local forest = Workspace:FindFirstChild("ForestLocal")
			if forest then
				forest.Parent = nil
			end
			return function()
				if forest then
					forest.Parent = Workspace
				end
			end
		end,
	},
	{
		name = "batiments",
		off = function()
			return hideParts({ Workspace:FindFirstChild("Village"), Workspace:FindFirstChild("Landmarks") })
		end,
	},
	{
		name = "posteffets",
		off = function()
			local cut: { PostEffect } = {}
			for _, root in ipairs({ Lighting :: Instance, Workspace.CurrentCamera :: Instance }) do
				for _, e in ipairs(root:GetChildren()) do
					if e:IsA("PostEffect") and e.Enabled then
						e.Enabled = false
						table.insert(cut, e)
					end
				end
			end
			return function()
				for _, e in ipairs(cut) do
					e.Enabled = true
				end
			end
		end,
	},
}

local function active(): boolean
	return Workspace:GetAttribute("PerfDebug") == true
end

-- Images par seconde pendant `seconds` (nil si le diagnostic est coupé entre-temps).
local function measure(seconds: number): number?
	local n, elapsed = 0, 0
	while elapsed < seconds do
		elapsed += task.wait()
		n += 1
		if not active() then
			return nil
		end
	end
	return n / elapsed
end

local function runTrials()
	print(("[PerfSys] mesure guidée : %d éléments, %d s chacun. Reste immobile, fenêtre au premier plan."):format(#ELEMENTS, TRIAL.offSec))
	local results = {}
	for _, e in ipairs(ELEMENTS) do
		Workspace:SetAttribute("PerfTrial", "attente") -- Perf/AutoQuality ne compte aucune image pendant la mesure guidée
		if not measure(TRIAL.settleSec) then
			break
		end
		local before = measure(TRIAL.baseSec)
		if not before then
			break
		end
		Workspace:SetAttribute("PerfTrial", e.name)
		local ok, restore = pcall(e.off)
		local during = if ok and measure(TRIAL.settleSec) then measure(TRIAL.offSec - TRIAL.settleSec) else nil
		Workspace:SetAttribute("PerfTrial", "attente")
		if ok then
			local okBack, err = pcall(restore)
			if not okBack then
				warn("[PerfSys] remise en état de " .. e.name .. " : " .. tostring(err))
			end
		else
			warn("[PerfSys] essai " .. e.name .. " impossible : " .. tostring(restore))
		end
		if not active() then
			break
		end
		if during then
			local r = { name = e.name, before = before, during = during }
			table.insert(results, r)
			print(PerfKit.formatTrial(r))
		end
	end
	Workspace:SetAttribute("PerfTrial", nil)
	print(PerfKit.formatTrialSummary(results))
end

task.spawn(function()
	local nextAt = os.clock() + INTERVAL
	local trialAt: number? = nil
	while true do
		task.wait(1)
		local on = active()
		if on ~= Probe.enabled then
			Probe.enabled = on
			frames = 0
			table.clear(samples)
			nextAt = os.clock() + INTERVAL
			trialAt = if on then os.clock() + TRIAL.afterSec else nil
			if on then
				print("[PerfSys] diagnostic ACTIF (attribut Workspace PerfDebug = true) : une série de lignes toutes les " .. INTERVAL .. " s")
			end
		end
		if on and trialAt and os.clock() >= trialAt then
			trialAt = nil -- une seule mesure guidée par activation
			local ok, err = pcall(runTrials)
			if not ok then
				Workspace:SetAttribute("PerfTrial", nil)
				warn("[PerfSys] mesure guidée : " .. tostring(err))
			end
			frames = 0
			table.clear(samples)
			nextAt = os.clock() + INTERVAL
		elseif on and os.clock() >= nextAt then
			nextAt = os.clock() + INTERVAL
			local ok, err = pcall(report)
			if not ok then
				warn("[PerfSys] " .. tostring(err))
			end
		end
	end
end)
