-- TameRing (client) : cercle de chargement de la CAPTURE (refonte B, R21 / R22). Le serveur decide (Capture.lua) ; le client
-- dessine : Start (duree), Cancel (sauter, mourir, changer de monture), Complete (capture : eclat + disparition).
-- Anneau de Segments pieces neon posees au sol autour de la monture (ancre : la racine du cavalier, assis sur la monture),
-- rempli en continu dans le sens horaire, couleur rouge -> jaune -> vert (Capture.ringColor). Boss : anneau plus grand.
-- Pieces locales (jamais repliquees), sans collision ni requete ; aucune image a televerser.
-- Retours v95 (R7) : le cercle se joue a CHAQUE atterrissage, espece nouvelle ou deja possedee (le serveur l'envoie dans
-- tous les cas) ; il est plus epais, un peu au-dessus du sol (decor bas) et sa piste claire est visible des le depart.
-- Retours v103 (remplace R7 v95 pour l'affichage) : le cercle n'est DESSINE que pour une nouveaute (Capture.showRing) ; pour
-- un animal deja possede, la capture suit son cours en silence (etat garde pour Hold/Sync, aucun segment, aucun eclat).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Capture = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("Capture"))

local TameRing = {}
TameRing.__index = TameRing

TameRing.Segments = 28
TameRing.Radius = 5.2
TameRing.BossRadius = 9
TameRing.Width = 0.6 -- epaisseur d'un segment (studs) ; boss : BossWidth
TameRing.BossWidth = 0.8
TameRing.Height = 0.3 -- centre des segments au-dessus du sol (studs)
TameRing.TrackColor = Color3.fromRGB(235, 235, 225) -- piste (temps restant) : claire, lisible sur l'herbe
TameRing.TrackTransparency = 0.35

-- deps = { GetAnchor = function() -> Vector3 ou nil (position de la monture / du boss) }
function TameRing.new(deps)
	local self = setmetatable({}, TameRing)
	self.deps = deps or {}
	self.folder = Instance.new("Folder")
	self.folder.Name = "TameRing"
	self.folder.Parent = workspace
	self.parts = {}
	for i = 1, TameRing.Segments do
		local p = Instance.new("Part")
		p.Name = "Seg" .. i
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.Size = Vector3.new(TameRing.Width, 0.22, 1.1)
		p.Transparency = 1
		p.Parent = self.folder
		self.parts[i] = p
	end
	self.active = nil -- { T0, Need, Boss }
	self.conn = (RunService.RenderStepped or RunService.Heartbeat):Connect(function()
		self:Update()
	end)
	return self
end

-- owned (optionnel) : especes deja capturees (NewBadge.owned), repli de Capture.showRing.
function TameRing:Start(data, owned)
	local need = tonumber(data and (data.TameTime or data.Time)) or 3
	self.active = {
		T0 = os.clock(),
		Need = math.max(need, 0.1),
		Boss = data and data.Boss == true,
		Silent = not Capture.showRing(data, owned), -- animal deja possede : minuterie sans affichage
	}
	if self.active.Silent then
		for _, p in ipairs(self.parts) do
			p.Transparency = 1
		end
	end
end

-- Cercle dessine en ce moment ? (tests, diagnostic)
function TameRing:Visible(): boolean
	return self.active ~= nil and not self.active.Silent
end

-- Progression imposee par le serveur (HUD) : recale l'horloge locale.
function TameRing:Sync(ratio)
	local a = self.active
	if a and type(ratio) == "number" then
		a.T0 = os.clock() - math.clamp(ratio, 0, 1) * a.Need
		a.Held = nil
	end
end

-- Pause solo : le cercle reste fige au rapport serveur (ratio) jusqu'a la reprise (Sync). Sans rapport : fige ou il est.
function TameRing:Hold(ratio)
	local a = self.active
	if a then
		a.Held = type(ratio) == "number" and math.clamp(ratio, 0, 1) or math.clamp((os.clock() - a.T0) / a.Need, 0, 1)
	end
end

-- Avertissement de colere (AngerWarn, 1,5 s avant) : l'anneau clignote en rouge autour de la monture (hors capture).
function TameRing:Warn(lead)
	self.warnUntil = os.clock() + (tonumber(lead) or 1.5)
end

function TameRing:Cancel()
	self.active = nil
	self.warnUntil = nil -- fin de course : l'avertissement de colere ne doit pas clignoter au bateau
	for _, p in ipairs(self.parts) do
		p.Transparency = 1
	end
end

function TameRing:Complete()
	local silent = self.active and self.active.Silent
	self.active = nil
	if silent then
		return -- animal deja possede : ni cercle ni eclat
	end
	-- eclat : tout l'anneau vert vif, puis s'efface
	for _, p in ipairs(self.parts) do
		p.Color = Color3.fromRGB(120, 255, 120)
		p.Transparency = 0
	end
	task.delay(0.35, function()
		if not self.active then
			for _, p in ipairs(self.parts) do
				p.Transparency = 1
			end
		end
	end)
end

function TameRing:Update()
	local a = self.active
	if not a and self.warnUntil then
		local left = self.warnUntil - os.clock()
		local anchor = self.deps.GetAnchor and self.deps.GetAnchor(false)
		if left <= 0 or typeof(anchor) ~= "Vector3" then
			self.warnUntil = nil
			for _, p in ipairs(self.parts) do
				p.Transparency = 1
			end
			return
		end
		local on = math.floor(left * 6) % 2 == 0 -- clignote a ~3 Hz
		local center = Vector3.new(anchor.X, TameRing.Height, anchor.Z)
		local n = #self.parts
		for i, p in ipairs(self.parts) do
			local ang = (i - 1) / n * math.pi * 2
			local pos = center + Vector3.new(math.sin(ang) * TameRing.Radius, 0, -math.cos(ang) * TameRing.Radius)
			p.CFrame = CFrame.lookAt(pos, center) * CFrame.Angles(0, math.pi / 2, 0)
			p.Color = Color3.fromRGB(235, 45, 40)
			p.Transparency = on and 0.1 or 0.8
		end
		return
	end
	if not a or a.Silent then
		return
	end
	local anchor = self.deps.GetAnchor and self.deps.GetAnchor(a.Boss)
	if typeof(anchor) ~= "Vector3" then
		return
	end
	local ratio = a.Held or math.clamp((os.clock() - a.T0) / a.Need, 0, 1)
	local r, g, b = Capture.ringColor(ratio)
	local color = Color3.fromRGB(r, g, b)
	local radius = a.Boss and TameRing.BossRadius or TameRing.Radius
	local n = #self.parts
	local lit = math.floor(ratio * n + 0.5)
	local center = Vector3.new(anchor.X, TameRing.Height, anchor.Z)
	for i, p in ipairs(self.parts) do
		local ang = (i - 1) / n * math.pi * 2
		local pos = center + Vector3.new(math.sin(ang) * radius, 0, -math.cos(ang) * radius)
		p.CFrame = CFrame.lookAt(pos, center) * CFrame.Angles(0, math.pi / 2, 0)
		p.Size = Vector3.new(a.Boss and TameRing.BossWidth or TameRing.Width, 0.22, radius * 2 * math.pi / n * 0.8)
		if i <= lit then
			p.Color = color
			p.Transparency = 0
		else
			p.Color = TameRing.TrackColor
			p.Transparency = TameRing.TrackTransparency -- piste du cercle visible des le depart (temps restant lisible)
		end
	end
end

function TameRing:Destroy()
	if self.conn then
		self.conn:Disconnect()
	end
	self.folder:Destroy()
end

return TameRing
