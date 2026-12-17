-- WildView (client) : affiche les animaux sauvages a la frequence d'image a partir des instantanes du serveur (WildSync).
-- Fluidite (C) : le serveur ne deplace plus les modeles a 60 Hz (replication a ~20 Hz sans interpolation = saccades) ; il
-- publie position + vitesse (attributs WS / WV, ~10 Hz) et ce module avance chaque animal localement (extrapolation et
-- correction douce), oriente le corps (cap), le tangage des oiseaux et leur ombre au sol (WRShadow). Purement visuel :
-- collisions, atterrissages et captures restent decides par le serveur sur ses donnees. Appele depuis la boucle
-- RenderStepped d'AnimalAnimator (aucune connexion de plus). Animaux lointains (> FarDist) mis a jour 1 image sur FarEvery.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local WildSync = require(WildRush:WaitForChild("WildSync"))
local WildMotion = require(WildRush:WaitForChild("WildMotion"))

local WildView = {}
WildView.FarDist = 200 -- studs du point de reference (cavalier)
WildView.FarEvery = 3
WildView.RestAfter = 1.2 -- s sans instantane : l'animal est immobile, plus aucune ecriture

local views = {} -- [model] = { View, Pos, Vel, Shadow, Frame }
local started = false
local frame = 0

local function register(model: Instance)
	if views[model] or not model:IsA("Model") then
		return
	end
	views[model] = { View = WildSync.newView(), Frame = 0 }
end

local function unregister(model: Instance)
	views[model] = nil
end

function WildView.start()
	if started then
		return
	end
	started = true
	for _, m in ipairs(CollectionService:GetTagged(WildSync.Tag)) do
		register(m)
	end
	CollectionService:GetInstanceAddedSignal(WildSync.Tag):Connect(register)
	CollectionService:GetInstanceRemovedSignal(WildSync.Tag):Connect(unregister)
end

-- Nombre d'animaux sauvages actuellement animes (ligne [Perf]).
function WildView.count(): number
	local n = 0
	for model in pairs(views) do
		if model.Parent ~= nil then
			n += 1
		end
	end
	return n
end

-- Une image : focus = position du cavalier (ou nil).
function WildView.step(dt: number, now: number, focus: Vector3?)
	frame += 1
	local cfg = WildMotion.CONFIG
	for model, e in pairs(views) do
		if model.Parent ~= nil then
			local pos = model:GetAttribute(WildSync.Attr.Pos)
			if typeof(pos) == "Vector3" then
				local vel = model:GetAttribute(WildSync.Attr.Vel)
				if pos ~= e.Pos or vel ~= e.Vel then
					e.Pos, e.Vel = pos, vel
					local v = typeof(vel) == "Vector3" and vel or Vector3.zero
					WildSync.observe(e.View, pos.X, pos.Y, pos.Z, v.X, v.Y, v.Z, now)
				end
				local far = focus ~= nil and (pos - focus).Magnitude > WildView.FarDist
				-- au repos (aucun instantane depuis RestAfter s : pause, hub, piste masquee) : pose deja atteinte, rien a ecrire
				local resting = now - (e.View.St or now) > WildView.RestAfter
				if resting and e.Rested then
					continue
				end
				e.Rested = resting
				e.Frame += 1
				if not far or e.Frame >= WildView.FarEvery then
					local step = far and dt * e.Frame or dt
					e.Frame = 0
					local x, y, z, yaw = WildSync.sample(e.View, now, step)
					local vy = e.View.Vy or 0
					local pitch = y > 0.5 and WildSync.pitchFromVy(vy, cfg) or 0
					model:PivotTo(CFrame.new(x, y, z) * CFrame.Angles(pitch, yaw, 0))
					if y > 0.5 then
						local shadow = e.Shadow
						if not shadow or shadow.Parent ~= model then
							shadow = model:FindFirstChild("WRShadow")
							e.Shadow = shadow
						end
						if shadow then
							shadow.CFrame = CFrame.new(x, 0.06, z) * CFrame.Angles(0, 0, math.pi / 2)
						end
					end
				end
			end
		end
	end
end

return WildView
