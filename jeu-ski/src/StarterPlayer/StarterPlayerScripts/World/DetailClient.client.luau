--!strict
-- DetailClient : en qualité de décor 1 ou 2, masque LOCALEMENT les détails de façade et le mobilier du village au-delà de 120 studs
-- (Config/PerfBudget.Details). Les pièces sont choisies et étiquetées par le serveur (DecorFit.isDetail, tag DecorDetail) : jamais un vitrage,
-- une lueur, la neige, un lampadaire, un objet solide ou une invite. Par bâtiment entier, 2 fois par seconde, avec hystérésis. En qualité 3 et 4 tout
-- est rétabli. Le streaming est suivi pièce par pièce. NON TESTÉ DANS STUDIO.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = ReplicatedStorage:WaitForChild("Config")
local DecorFit = require(Shared:WaitForChild("DecorFit")) :: any
local PerfKit = require(Shared:WaitForChild("PerfKit")) :: any
local Probe = require(Shared:WaitForChild("PerfProbe")) :: any
local DecorModels = require(Config:WaitForChild("DecorModels")) :: any
local PerfBudget = require(Config:WaitForChild("PerfBudget")) :: any

local cfg = PerfBudget.Details
local player = Players.LocalPlayer

local halfOf: { [string]: number } = {} -- demi-largeur au sol : la distance est comptée depuis le bord du bâtiment
for _, m in ipairs(DecorModels.Models) do
	halfOf[m.name] = math.max(m.size[1], m.size[3]) / 2
end

type Group = { model: Model, half: number, parts: { [BasePart]: boolean }, count: number, hidden: boolean }
local groups: { [Model]: Group } = {}
local owner: { [BasePart]: Group } = {}

local function add(inst: Instance)
	if not inst:IsA("BasePart") or owner[inst] or not inst:IsDescendantOf(Workspace) then
		return
	end
	local model = inst:FindFirstAncestorWhichIsA("Model")
	while model and model:GetAttribute("SwappedFrom") == nil do
		model = model:FindFirstAncestorWhichIsA("Model")
	end
	if not model then
		return
	end
	local g = groups[model]
	if not g then
		g = { model = model, half = halfOf[model.Name] or 0, parts = {}, count = 0, hidden = false }
		groups[model] = g
	end
	g.parts[inst] = true
	g.count += 1
	owner[inst] = g
	if g.hidden then
		inst.LocalTransparencyModifier = 1 -- arrivée par le streaming dans un bâtiment déjà allégé
	end
end

-- Pièce sortie par le streaming ou détruite : rendue dans son état d'origine (Roblox peut la ressortir telle quelle).
local function remove(inst: Instance)
	local part = inst :: BasePart
	local g = owner[part]
	if not g then
		return
	end
	owner[part] = nil
	g.parts[part] = nil
	g.count -= 1
	part.LocalTransparencyModifier = 0
	if g.count == 0 then
		groups[g.model] = nil
		g.model:SetAttribute(PerfKit.HIDDEN, nil)
	end
end

local function apply(g: Group, hidden: boolean)
	g.hidden = hidden
	for part in pairs(g.parts) do
		part.LocalTransparencyModifier = if hidden then 1 else 0
	end
	g.model:SetAttribute(PerfKit.HIDDEN, if hidden then true else nil) -- lu par PerfKit.treeTris ([PerfSys])
end

CollectionService:GetInstanceAddedSignal(DecorFit.DETAIL_TAG):Connect(add)
CollectionService:GetInstanceRemovedSignal(DecorFit.DETAIL_TAG):Connect(remove)
for _, inst in ipairs(CollectionService:GetTagged(DecorFit.DETAIL_TAG)) do
	add(inst)
end

while true do
	local cam = Workspace.CurrentCamera
	-- pendant l'essai « batiments » de la mesure guidée, PerfSys masque puis rétablit toutes ces pièces
	if cam and Workspace:GetAttribute("PerfTrial") ~= "batiments" then
		local t0 = Probe.start()
		local camPos = cam.CFrame.Position
		local quality = PerfKit.decorQuality(player:GetAttribute("Ski_Quality"), player:GetAttribute("Ski_DecorCap"), 3)
		for _, g in pairs(groups) do
			local hidden = false
			if quality <= cfg.maxQuality then
				local p = g.model:GetPivot().Position
				local d = math.sqrt((p.X - camPos.X) ^ 2 + (p.Y - camPos.Y) ^ 2 + (p.Z - camPos.Z) ^ 2) - g.half
				hidden = PerfKit.hideFar(cfg, quality, g.hidden, d)
			end
			if hidden ~= g.hidden then
				apply(g, hidden)
			end
		end
		Probe.stop("village", t0)
	end
	task.wait(cfg.intervalSec)
end
