--!strict
-- NightLights (client) : allume et éteint, avec un fondu lissé, les éclairages artificiels selon le niveau `lamps` (0..1)
-- de l'ambiance affichée. Appelé par AmbienceController ; purement local (aucune remote, rien n'est envoyé au serveur).
--
-- Cibles (tags CollectionService, posés par Montagne / SignBuilder) :
--  - NightLamp   : un objet portant une lumière (PointLight / SpotLight / SurfaceLight), éteinte par défaut ;
--  - NightWindow : parts de fenêtres -> Material Neon + couleur chaude (valeurs d'origine mémorisées puis restaurées) ;
--  - NightSign   : enseignes, même principe que NightWindow.
-- Compatible StreamingEnabled : GetTagged + GetInstanceAddedSignal / GetInstanceRemovedSignal (le signal de retrait part
-- aussi quand l'instance est détruite ou sort du streaming), aucune attente bloquante sur le contenu streamé, aucune connexion par instance.
-- Perf : sélection des éléments allumés à <= Night.UpdateHz (2 Hz), plafonnée par profil qualité (nightLightsMax pour les
-- lumières, nightEmissiveMax pour les surfaces Neon), les plus proches de la caméra d'abord. Le fondu n'utilise Heartbeat
-- que pendant qu'un élément change d'état.
--
-- Signal pour les autres systèmes (Montagne) : attribut local ReplicatedStorage.Ski_Night (bool, vrai quand le niveau
-- de lampes dépasse Night.OnThreshold, avec hystérésis) et Ski_Lamps (nombre 0..1). Ils ne sont écrits que par ce module,
-- côté client : ils ne se répliquent pas vers le serveur. Brancher un éclairage = lire l'attribut puis écouter
-- GetAttributeChangedSignal("Ski_Night").
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.Ambiences)
local AmbienceCore = require(ReplicatedStorage.Shared.AmbienceCore)

local NightLights = {}

type Record = {
	inst: Instance,
	kind: string, -- "lamp" | "window" | "sign"
	light: Light?, -- lamp : lumière pilotée
	baseBrightness: number,
	origEnabled: boolean,
	parts: { BasePart }, -- fenêtres / enseignes : la pièce taguée, ou les pièces d'un Model tagué
	origMaterials: { Enum.Material },
	origColors: { Color3 },
	origReflectances: { number },
	level: number, -- niveau affiché 0..1 (fondu)
	lit: boolean, -- sélectionné par le plafond de qualité
	neonApplied: boolean, -- vrai quand NOUS avons posé Neon + couleur chaude sur cette part
}

local NIGHT = Config.Night
local warmColor = Color3.fromRGB(NIGHT.WarmColor[1], NIGHT.WarmColor[2], NIGHT.WarmColor[3])

local records: { [Instance]: Record } = {}
local connections: { RBXScriptConnection } = {}
local running = false
local globalLevel = 0
local maxLights, maxEmissive = 0, 0
local fadeConnection: RBXScriptConnection? = nil
local nightState = false
local runToken: {}? = nil
local recordCount = 0 -- records + éléments en attente (plafond Night.MaxRecords)
local pending: { [Instance]: string } = {} -- lampes dont la lumière n'est pas encore répliquée (StreamingEnabled)
local warnedFull = false
local tagSets: { [Instance]: { [string]: boolean } } = {} -- tags actifs par instance (une instance peut en porter plusieurs)

local function positionOf(inst: Instance): Vector3?
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Model") then
		return inst:GetPivot().Position
	elseif inst:IsA("Attachment") then
		return inst.WorldPosition
	end
	local part = inst:FindFirstAncestorWhichIsA("BasePart")
	return if part then part.Position else nil
end

local function warnFull()
	if not warnedFull then
		warnedFull = true
		warn("[NightLights] plafond de " .. NIGHT.MaxRecords .. " éléments atteint : les suivants sont ignorés")
	end
end

local function findLight(inst: Instance): Light?
	return if inst:IsA("Light") then inst else inst:FindFirstChildWhichIsA("Light", true)
end

-- Suit un élément (lampe, fenêtre, enseigne). Compté dans recordCount dès la première prise en compte, y compris en attente.
local function register(kind: string, inst: Instance)
	if records[inst] then
		return
	end
	if kind ~= "lamp" and not inst:IsA("BasePart") and not inst:IsA("Model") then
		return
	end
	local counted = pending[inst] ~= nil
	if not counted then
		if not AmbienceCore.canRegister(recordCount, NIGHT.MaxRecords) then
			warnFull()
			return
		end
		recordCount += 1
	end
	local rec: Record = {
		inst = inst,
		kind = kind,
		light = nil,
		baseBrightness = 1,
		origEnabled = false,
		parts = {},
		origMaterials = {},
		origColors = {},
		origReflectances = {},
		level = 0,
		lit = false,
		neonApplied = false,
	}
	if kind == "lamp" then
		local light = findLight(inst)
		if not light then
			-- la lumière arrive après le tag (streaming) : liste d'attente bornée, relancée par la boucle à 2 Hz
			pending[inst] = kind
			return
		end
		if light.Enabled then
			-- lampe déjà allumée par le décor : elle ne dépend pas du cycle, on ne la pilote pas (rien à restaurer)
			pending[inst] = nil
			recordCount -= 1
			return
		end
		rec.light = light
		rec.baseBrightness = light.Brightness
		rec.origEnabled = light.Enabled
	else
		-- Part taguée, ou Model tagué : ses pièces (au plus 60, instantané à l'enregistrement)
		local found: { BasePart } = {}
		if inst:IsA("BasePart") then
			found[1] = inst
		else
			for _, d in inst:GetDescendants() do
				if d:IsA("BasePart") and #found < 60 then
					table.insert(found, d)
				end
			end
		end
		if #found == 0 then
			pending[inst] = nil
			recordCount -= 1
			return
		end
		for i, part in found do
			rec.parts[i] = part
			rec.origMaterials[i] = part.Material
			rec.origColors[i] = part.Color
			rec.origReflectances[i] = part.Reflectance
		end
	end
	pending[inst] = nil
	records[inst] = rec
end

local function forget(inst: Instance)
	if pending[inst] then
		pending[inst] = nil
		recordCount -= 1
	end
	local rec = records[inst]
	if rec then
		records[inst] = nil
		recordCount -= 1
		return rec
	end
	return nil
end

-- Relance l'enregistrement des lampes dont la lumière est arrivée en retard ; abandonne celles détruites.
local function retryPending()
	for inst, kind in pending do
		if not inst.Parent then
			forget(inst)
			tagSets[inst] = nil
		elseif findLight(inst) then
			register(kind, inst)
		end
	end
end

-- Restaure les valeurs d'origine (retrait du tag, arrêt du module).
local function restore(rec: Record)
	if rec.kind == "lamp" then
		local light = rec.light
		if light and light.Parent then
			light.Brightness = rec.baseBrightness
			light.Enabled = rec.origEnabled
		end
	elseif rec.neonApplied then
		-- seulement si nous avons posé le Neon et qu'il y est toujours (un autre script a pu changer le matériau)
		for i, part in rec.parts do
			if part.Parent and AmbienceCore.shouldRestoreNeon(true, part.Material == Enum.Material.Neon) then
				part.Material = rec.origMaterials[i]
				part.Color = rec.origColors[i]
				part.Reflectance = rec.origReflectances[i] or 0
			end
		end
		rec.neonApplied = false
	end
end

local function apply(rec: Record)
	local level = rec.level
	if rec.kind == "lamp" then
		local light = rec.light
		if light then
			light.Enabled = level > 0.01 or rec.origEnabled
			light.Brightness = rec.baseBrightness * level
		end
	else
		if level > 0.05 then
			rec.neonApplied = true
			for i, part in rec.parts do
				part.Material = Enum.Material.Neon
				-- teinte chaude dès l'allumage (vitrage de jour sombre : un mélange linéaire donnerait un beige gris au coucher)
				part.Color = rec.origColors[i]:Lerp(warmColor, AmbienceCore.windowWarmth(level))
				part.Reflectance = 0
			end
		elseif rec.neonApplied then
			restore(rec) -- ne touche la part que si nous y avons posé le Neon
		end
	end
end

local function targetOf(rec: Record): number
	return if rec.lit then globalLevel else 0
end

local function stopFade()
	if fadeConnection then
		fadeConnection:Disconnect()
		fadeConnection = nil
	end
end

local function fadeStep(dt: number)
	local step = dt / NIGHT.FadeSeconds
	local busy = false
	for inst, rec in records do
		if not inst.Parent then
			forget(inst) -- sécurité : instance détruite sans signal de retrait
			tagSets[inst] = nil
			continue
		end
		local goal = targetOf(rec)
		if rec.level ~= goal then
			rec.level = AmbienceCore.stepToward(rec.level, goal, step)
			apply(rec)
			busy = busy or rec.level ~= goal
		end
	end
	if not busy then
		stopFade()
	end
end

local function startFade()
	if running and not fadeConnection then
		fadeConnection = RunService.Heartbeat:Connect(fadeStep)
	end
end

-- Sélection des éléments allumés : les plus proches de la caméra d'abord, par famille (lumières / surfaces émissives).
local function selectGroup(wantLamp: boolean, cap: number, origin: Vector3)
	local list: { Record } = {}
	local distances: { number } = {}
	for inst, rec in records do
		if (rec.kind == "lamp") == wantLamp then
			local pos = if inst.Parent then positionOf(inst) else nil
			local d = if pos then (pos - origin).Magnitude else math.huge
			if d <= NIGHT.MaxDistance then
				table.insert(list, rec)
				table.insert(distances, d)
			else
				rec.lit = false -- hors portée : filtré avant la sélection
			end
		end
	end
	local lit = AmbienceCore.selectNearest(distances, if globalLevel > 0 then cap else 0)
	for i, rec in list do
		rec.lit = lit[i]
	end
end

local function refreshSelection()
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local origin = camera.CFrame.Position
	selectGroup(true, maxLights, origin)
	selectGroup(false, maxEmissive, origin)
	startFade()
end

local function anyLit(): boolean
	for _, rec in records do
		if rec.lit or rec.level > 0 then
			return true
		end
	end
	return false
end

local function publishNight()
	local isNight = AmbienceCore.isNight(globalLevel, nightState, NIGHT.OnThreshold, NIGHT.OffThreshold)
	if isNight ~= nightState then
		nightState = isNight
		ReplicatedStorage:SetAttribute("Ski_Night", isNight)
	end
	ReplicatedStorage:SetAttribute("Ski_Lamps", math.floor(globalLevel * 100 + 0.5) / 100)
end

-- Niveau 0..1 des éclairages (appelé par le contrôleur à chaque pas de transition ; très léger).
function NightLights.setLevel(level: number)
	local l = if level == level then math.clamp(level, 0, 1) else 0
	if l == globalLevel then
		return
	end
	local wasZero = globalLevel == 0
	globalLevel = l
	publishNight()
	if running and wasZero then
		refreshSelection() -- sortie de l'état éteint : sélection immédiate sans attendre le prochain cycle
	end
	startFade()
end

-- Plafonds du profil qualité (resolve().limits).
function NightLights.setLimits(lights: number, emissive: number)
	local changed = lights ~= maxLights or emissive ~= maxEmissive
	maxLights, maxEmissive = lights, emissive
	if changed and running then
		refreshSelection()
	end
end

local function onTagged(kind: string, inst: Instance)
	local set = tagSets[inst]
	if not set then
		set = {}
		tagSets[inst] = set
	end
	set[kind] = true
	register(kind, inst)
end

-- Retrait d'un tag : l'instance reste suivie tant qu'un autre de nos tags est présent (pilotée alors selon ce tag).
local function onUntagged(kind: string, inst: Instance)
	local set = tagSets[inst]
	if not set then
		return
	end
	set[kind] = nil
	local remaining = next(set)
	if remaining == nil then
		tagSets[inst] = nil
	end
	local rec = records[inst]
	if (rec and rec.kind == kind) or (not rec and pending[inst] ~= nil and pending[inst] == kind) or remaining == nil then
		local old = forget(inst)
		if old then
			restore(old)
		end
		if remaining ~= nil then
			register(remaining, inst)
		end
	end
end

local function watch(tag: string, kind: string)
	for _, inst in CollectionService:GetTagged(tag) do
		onTagged(kind, inst)
	end
	table.insert(
		connections,
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst)
			onTagged(kind, inst)
		end)
	)
	table.insert(
		connections,
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
			onUntagged(kind, inst)
		end)
	)
end

function NightLights.start()
	if running then
		return
	end
	running = true
	-- état initial explicite : Ski_Night est lisible (false) dès le démarrage, avant tout changement d'ambiance
	nightState = false
	ReplicatedStorage:SetAttribute("Ski_Night", false)
	ReplicatedStorage:SetAttribute("Ski_Lamps", 0)
	publishNight()
	watch(NIGHT.Tags.lamp, "lamp")
	watch(NIGHT.Tags.window, "window")
	watch(NIGHT.Tags.sign, "sign")
	local token = {}
	runToken = token
	task.spawn(function()
		local interval = 1 / NIGHT.UpdateHz
		while running and runToken == token do
			-- inactif quand tout est éteint et que rien n'est à éteindre : pas de travail à 2 Hz inutile
			if next(pending) ~= nil then
				retryPending()
			end
			if globalLevel > 0 or anyLit() then
				refreshSelection()
			end
			task.wait(interval)
		end
	end)
end

-- Arrêt complet : connexions déconnectées, valeurs d'origine restaurées, aucune référence conservée.
function NightLights.stop()
	running = false
	runToken = nil
	stopFade()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	for inst, rec in records do
		records[inst] = nil
		restore(rec)
	end
	table.clear(pending)
	table.clear(tagSets)
	recordCount = 0
	warnedFull = false
end

return NightLights
