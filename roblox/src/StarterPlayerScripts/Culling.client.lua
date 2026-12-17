-- LocalScript : StarterPlayer/StarterPlayerScripts/Culling
-- Masque les zones (territoires) éloignées du joueur : au-delà de Config.Culling.cullAt studs du bord d'une zone, ses Parts passent en transparence locale totale
-- (LocalTransparencyModifier = 1) et ses lumières, particules, faisceaux, feux et étiquettes allumés sont coupés (retenus dans Culling.held) ; en dessous de showAt,
-- seuls ceux-là sont rallumés (un effet éteint par le jeu ou par LightLod reste éteint). Rien n'est détruit ni
-- déplacé : les collisions et la réplication serveur ne changent pas. Découpé en lots par image, coupé par Config.Culling.enabled = false.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Culling = require(Shared:WaitForChild("Culling"))
if not Config.Culling.enabled then
	return
end
local player = Players.LocalPlayer

local zones = {} -- { x, z, radius, names = { dossiers }, culled, items = nil | { instances }, itemsAt }
for _, key in ipairs(Config.TERR_ORDER) do -- REFONTE (lot 2) : une zone par territoire (Config.TERR), rayon du territoire
	local t = Config.TERR[key]
	zones[#zones + 1] = { x = t.x, z = t.z, radius = t.r, names = { Config.territoryFolder(key), "ZoneDecor_" .. key }, culled = false } -- PASSE 4 DÉCOR : décor d'identité du domaine masqué avec lui
end

-- PASSE 3 MONDE : emprises hors carte (salles à pièges du Château, salon du Château) masquées de loin comme les domaines (Culling.offMapZones, pur)
pcall(function()
	local Castle = require(Shared:WaitForChild("Castle", 10))
	local okHall, CastleHall = pcall(function()
		return require(Shared:WaitForChild("CastleHall", 10))
	end)
	for _, z in ipairs(Culling.offMapZones(Castle, okHall and CastleHall or nil)) do
		zones[#zones + 1] = { x0 = z.x0, x1 = z.x1, z0 = z.z0, z1 = z.z1, names = { z.name }, root = z.root, culled = false }
	end
end)

local SWITCHABLE = { PointLight = true, SpotLight = true, SurfaceLight = true, ParticleEmitter = true, Beam = true, Fire = true, Smoke = true, Sparkles = true, BillboardGui = true, SurfaceGui = true, Highlight = true }

local function collect(zone)
	local world = zone.root == "Workspace" and workspace or workspace:FindFirstChild("World")
	local items = {}
	if world then
		for _, name in ipairs(zone.names) do
			local folder = world:FindFirstChild(name)
			if folder then
				for _, d in ipairs(folder:GetDescendants()) do
					if d:IsA("BasePart") or SWITCHABLE[d.ClassName] then
						items[#items + 1] = d
					end
				end
			end
		end
	end
	zone.items, zone.itemsAt = items, os.clock()
	return items
end

-- Applique l'état (masqué ou visible) à tous les éléments d'une zone, lot par lot (jamais plus de Config.Culling.batch par image).
local function apply(zone, hide)
	local items = (zone.items and os.clock() - zone.itemsAt < Config.Culling.refresh) and zone.items or collect(zone)
	for _, lot in ipairs(Culling.chunks(items, Config.Culling.batch)) do
		for _, d in ipairs(lot) do
			pcall(function()
				if d:IsA("BasePart") then
					d.LocalTransparencyModifier = hide and 1 or 0
				elseif hide then
					if d.Enabled then -- audit perf (#14) : on ne retient (et ne rallumera) que ce que CE script éteint
						Culling.held[d] = true
						d.Enabled = false
					end
				elseif Culling.held[d] then
					Culling.held[d] = nil
					d.Enabled = true
				end
			end)
		end
		task.wait()
	end
end

-- PASSE 3 MONDE : tour de contrôle 4 fois par seconde au plus (une téléportation dans les salles du Château les affiche en moins d'un quart de seconde ;
-- le contrôle ne coûte que quelques distances) ; distance = la plus petite entre le personnage et la caméra (une cinématique qui montre une zone l'affiche).
local TICK = math.min(Config.Culling.interval, 0.25)
task.spawn(function()
	while true do
		task.wait(TICK)
		local ok = pcall(function()
			local cam = workspace.CurrentCamera
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			local pos = root and root.Position or (cam and cam.CFrame.Position)
			if not pos then
				return
			end
			-- caméra prise en compte seulement pendant une cinématique ou un combat (Scriptable : elle peut montrer une zone loin du personnage) et si sa
			-- position est lisible ; caméra normale = autour du personnage, distance au personnage seule
			local okCam, camPos = pcall(function()
				if not cam or cam.CameraType ~= Enum.CameraType.Scriptable then
					return nil
				end
				local p = cam.CFrame.Position
				return (p and type(p.X) == "number" and type(p.Z) == "number") and p or nil
			end)
			camPos = okCam and camPos or nil
			for _, zone in ipairs(zones) do
				local d = Culling.distanceToZone(pos.X, pos.Z, zone)
				if camPos then
					d = math.min(d, Culling.distanceToZone(camPos.X, camPos.Z, zone))
				end
				local hide = Culling.decide(d, zone.culled, Config.Culling.cullAt, Config.Culling.showAt)
				if hide ~= zone.culled then
					zone.culled = hide
					apply(zone, hide)
				end
			end
		end)
		if not ok then
			warn("[Culling] désactivé pour cette session après une erreur")
			break
		end
	end
end)
