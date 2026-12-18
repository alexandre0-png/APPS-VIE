--!strict
-- Perf/PerfSys : journal de diagnostic client, INACTIF par défaut. Activer : attribut Workspace PerfDebug = true (Studio : Explorer > Workspace >
-- Properties > Attributes > ajouter PerfDebug de type bool, coché ; ou ligne de commande Studio). Toutes les 10 s : une ligne [PerfSys] par système
-- (pièces, MeshParts, triangles ESTIMÉS, lumières, émetteurs, particules estimées, temps par image, éléments créés) + une ligne `_total`
-- (mémoire Lua / totale / graphique, fps moyenne, p10, p50, p90, qualité de base et limite automatique). Format : Shared/PerfKit.formatLine.
-- Les triangles viennent de Config/PerfBudget.Tris (assets/MESURES.txt), ce ne sont PAS des mesures du moteur. NON TESTÉ DANS STUDIO.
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

local DEFAULT_MESH = PerfBudget.DefaultTris.mesh
local DEFAULT_PART = PerfBudget.DefaultTris.part

-- Triangles estimés d'une unité (modèle, pièce ou dossier de blocs).
local function unitTris(u: Instance): number
	if u:IsA("Model") then
		local known = PerfBudget.Tris[u.Name]
		if known then
			return known
		end
		local n = 0
		for _, d in ipairs(u:GetDescendants()) do
			if d:IsA("MeshPart") then
				n += DEFAULT_MESH
			elseif d:IsA("BasePart") then
				n += DEFAULT_PART
			end
		end
		return n
	elseif u:IsA("MeshPart") then
		return DEFAULT_MESH
	elseif u:IsA("BasePart") then
		return DEFAULT_PART
	elseif u:IsA("Folder") then
		local n = 0
		for _, c in ipairs(u:GetChildren()) do
			n += unitTris(c)
		end
		return n
	end
	return 0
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
		elseif d:IsA("BasePart") then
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
				if p:IsA("BasePart") then
					village.parts += 1
					if p:IsA("MeshPart") then
						village.meshes += 1
					end
				end
			end
		elseif d:IsA("BasePart") then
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
	world.tris = world.parts * DEFAULT_PART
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

task.spawn(function()
	local nextAt = os.clock() + INTERVAL
	while true do
		task.wait(1)
		local on = Workspace:GetAttribute("PerfDebug") == true
		if on ~= Probe.enabled then
			Probe.enabled = on
			frames = 0
			table.clear(samples)
			nextAt = os.clock() + INTERVAL
			if on then
				print("[PerfSys] diagnostic ACTIF (attribut Workspace PerfDebug = true) : une série de lignes toutes les " .. INTERVAL .. " s")
			end
		end
		if on and os.clock() >= nextAt then
			nextAt = os.clock() + INTERVAL
			local ok, err = pcall(report)
			if not ok then
				warn("[PerfSys] " .. tostring(err))
			end
		end
	end
end)
