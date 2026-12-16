-- BossHud : affichage du combat de boss (client). Une ligne d'etat COURTE (nom, phase, vie du boss en cases dessinees, coeurs
-- du joueur en chiffre) et le bandeau des couloirs (une case par couloir, rouge qui clignote = charge a venir).
-- Aucun symbole de police special (ni █ ni ♥) : risque de carre. Les messages d'evenement sont renvoyes au client (toasts),
-- avec le NOM REEL du boss (jamais « LION » en dur).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameConfig = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("GameConfig"))
local Strings = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("Strings"))
local UiKit = require(script.Parent:WaitForChild("UiKit"))

local BossHud = {}
BossHud.__index = BossHud

local GREEN = Color3.fromRGB(60, 170, 70)
local RED = Color3.fromRGB(230, 40, 35)
local DIM_RED = Color3.fromRGB(130, 30, 30)
local WHITE = Color3.fromRGB(255, 255, 255)

function BossHud.new(gui)
	local self = setmetatable({}, BossHud)
	local strip = Instance.new("Frame")
	strip.Name = "LaneStrip"
	strip.BackgroundTransparency = 1
	strip.Visible = false
	strip.Parent = gui
	self.strip = strip
	self.cells = {}
	for i = 1, GameConfig.LaneCount do
		local cell = Instance.new("Frame")
		cell.Name = "Lane" .. i
		cell.Size = UDim2.new(1 / GameConfig.LaneCount - 0.01, 0, 1, 0)
		cell.Position = UDim2.new((i - 1) / GameConfig.LaneCount, 0, 0, 0)
		cell.BackgroundColor3 = GREEN
		cell.BorderSizePixel = 0
		cell.Parent = strip
		UiKit.round(cell, 6)
		self.cells[i] = cell
	end
	self.info = UiKit.label(gui, "BossInfo", "", UDim2.new(0.2, 0, 0.17, 0), UDim2.new(0.6, 0, 0.05, 0))
	self.info.Visible = false
	self.lanes = nil -- { Lanes = ensemble, T0, Time, Charging }
	self.state = { Name = nil, Stage = 0, Stages = 3, Hp = 0, Hearts = 0, Trial = nil }
	return self
end

function BossHud:Layout(L)
	self.info.Position = UDim2.new(0, L.Boss.x, 0, L.Boss.y)
	self.info.Size = UDim2.new(0, L.Boss.w, 0, math.max(L.Boss.h, 26))
	self.strip.Position = UDim2.new(0, L.Lanes.x, 0, L.Lanes.y + math.max(L.Boss.h, 26) - L.Boss.h)
	self.strip.Size = UDim2.new(0, L.Lanes.w, 0, L.Lanes.h)
end

-- Retour a l'etat normal du bandeau : sans cela, les cases restent blanches/rouges apres la charge.
function BossHud:ClearLanes()
	self.lanes = nil
	self.strip.Visible = false
	for _, cell in ipairs(self.cells) do
		cell.BackgroundColor3 = GREEN
	end
end

function BossHud:Clear()
	self:ClearLanes()
	self.info.Visible = false
	self.state.Trial = nil
end

function BossHud:Name()
	return Strings.upper(self.state.Name or "LE BOSS")
end

-- Ligne courte : « LION ANCESTRAL · PHASE 1/3 · BOSS 3 · TOI 3 » ; l'epreuve passe par les toasts.
function BossHud:Render()
	local st = self.state
	self.info.Text = string.format(
		"%s · PHASE %d/%d · BOSS %d · TOI %d",
		self:Name(),
		st.Stage,
		st.Stages,
		math.max(st.Hp, 0),
		math.max(st.Hearts, 0)
	)
	self.info.Visible = true
end

-- Clignotement du bandeau (appele a chaque image par la camera).
function BossHud:Step()
	local info = self.lanes
	if not info then
		return
	end
	local remaining = info.Charging and 0 or math.max(info.Time - (os.clock() - info.T0), 0)
	local blink = info.Charging or remaining < 0.45 or math.floor(os.clock() * 6) % 2 == 0
	for i, cell in ipairs(self.cells) do
		if info.Lanes[i] then
			cell.BackgroundColor3 = info.Charging and WHITE or (blink and RED or DIM_RED)
		else
			cell.BackgroundColor3 = GREEN
		end
	end
end

-- Evenement « Boss » du serveur. Retourne le texte du toast a montrer (ou nil) et un son eventuel.
function BossHud:OnEvent(data)
	local phase = data.Phase
	local st = self.state
	if phase == "Start" then
		self.state = { Name = data.Name, Stage = 0, Stages = data.Stages or 3, Hp = 0, Hearts = data.Hearts or 3 }
		self:Render()
		return self:Name() .. " ARRIVE !"
	elseif phase == "Stage" then
		st.Stage, st.Stages, st.Hp, st.Trial = data.Stage or 1, data.Stages or 3, data.Hp or 0, nil
		self:Render()
		return string.format("PHASE %d : %s", data.Stage or 1, Strings.upper(data.Name or st.Name or ""))
	elseif phase == "Telegraph" or phase == "Feint" then
		local set = {}
		for _, lane in ipairs(data.Lanes or {}) do
			set[lane] = true
		end
		local time = data.Time
		if phase == "Feint" and self.lanes then
			time = math.max(self.lanes.Time - (os.clock() - self.lanes.T0), 0.4)
		end
		self.lanes = { Lanes = set, T0 = os.clock(), Time = time or 1.4, Charging = false }
		self.strip.Visible = true
		if phase == "Feint" then
			return "FEINTE : LES COULOIRS CHANGENT !"
		elseif data.Aim == "aimed" then
			return self:Name() .. " TE VISE : BOUGE !"
		end
		return "QUITTE LES COULOIRS ROUGES !"
	elseif phase == "Charge" then
		local info = self.lanes
		if info then
			info.Charging = true
			-- fin de la charge : retour au vert apres un court delai ; le jeton evite d'ecraser un nouvel evenement
			task.delay(0.9, function()
				if self.lanes == info then
					self:ClearLanes()
				end
			end)
		end
		return nil, "BossCharge"
	elseif phase == "Trial" then
		self:ClearLanes()
		st.Trial = data
		self:Render()
		return string.format("SAUTE SUR UN ANIMAL %s !", Strings.upper(data.NeedLabel or data.Need or ""))
	elseif phase == "TrialResult" then
		st.Trial = nil
		self:Render()
		return data.Ok and "BONNE MONTURE : LE BOSS ENCAISSE !" or "MAUVAISE MONTURE : TU ES BLESSÉ !"
	elseif phase == "Damage" then
		st.Hp = data.Hp or 0
		self:Render()
	elseif phase == "Wound" then
		st.Hearts = data.Hearts or 0
		self:Render()
	elseif phase == "PhaseBreak" then
		self:ClearLanes()
		st.Trial = nil
		self:Render()
		return self:Name() .. " RECULE : CHOISIS TA MONTURE !"
	elseif phase == "Defeated" then
		self:Clear()
		return nil, "BossDefeated"
	end
	return nil
end

return BossHud
