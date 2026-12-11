-- LocalScript : StarterPlayer/StarterPlayerScripts/PetAnimWorld   (éclosion 3D + animations)
-- Anime PAR PIÈCE les pets Blender posés dans le monde (tag « Bob », hors pets procéduraux « PetFace » qui ont déjà leur visage animé) avec
-- ReplicatedStorage/Shared/PetAnim en mode « cframe » : les pièces ancrées par le serveur sont déplacées localement (racine.CFrame * repos * pose),
-- rien n'est répliqué, aucun coût réseau. État par pet : PetAnim.worldState (Hatch puis Happy juste après l'éclosion, Walk s'il se déplace, Sleep la nuit,
-- sinon Idle). Compatible avec la respiration « Bob » de Client.client.lua (déplacement rigide du modèle entier : la pose reste relative à la racine).
-- Budget : pets à moins de RADIUS studs de la caméra, au plus MAX_PETS (les plus proches), choix refait toutes les 0,5 s ; au-delà de HALF_RATE studs,
-- une image sur deux. Interrupteur : Config.Animations.petAnim3D. Une erreur coupe l'animation pour la session (poses de repos restituées).
-- LOT 20 : les pets SUIVEURS (balise « Follower ») sont aussi animés : Run / Fly / Swim selon leur famille quand ils se déplacent (PetAnimMotion, interrupteur
-- petMove ; sinon Walk), arrêt doux (fondu) puis repos. Au repos, respiration / regard / tic (AutoIdle, interrupteur petIdle) pour les IDLE_MAX pets les plus
-- proches seulement : coût borné (aucune boucle de plus, une gigue toutes les 6 à 12 s). Espèce lue dans l'attribut Species (Builder.pet) ; mouvement global
-- (envol, inclinaison) NON appliqué (partsOnly : le suivi et la respiration « Bob » du client déplacent déjà le modèle entier ; seules les pièces s'animent). Une seule boucle (RenderStepped) pour tous les pets ; pilotes libérés hors du rayon.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local PetAnim = require(Shared:WaitForChild("PetAnim"))

local RADIUS = 90
local MAX_PETS = 30
local HALF_RATE = 45
local IDLE_MAX = 12 -- lot 20 : pets au plus avec gigues d'Idle (les plus proches)
local POP_WAIT = 0.75 -- s : on laisse finir l'apparition (mise à l'échelle « PopIn ») avant de mesurer la pose de repos

local drivers = {} -- modèle -> { anim, last = Vector3, speed, skip }
local active = {}
local failed = false
local pickClock = 0

local function release(model)
	local d = drivers[model]
	if d then
		drivers[model] = nil
		pcall(function()
			d.anim:Destroy()
		end)
	end
end

local function bornAgo(model)
	local born = model:GetAttribute("Born")
	local now = workspace:GetServerTimeNow()
	if type(born) == "number" and type(now) == "number" then
		return now - born
	end
	return nil
end

-- Choix des pets animés : les plus proches de la caméra, dans le rayon.
local function pick(camPos)
	local list = {}
	for _, tag in ipairs({ "Bob", "Follower" }) do -- lot 20 : suiveurs aussi
		for _, m in ipairs(CollectionService:GetTagged(tag)) do
			if m:IsA("Model") and m.Parent and m.PrimaryPart and not CollectionService:HasTag(m, "PetFace") then
				local dist = (m.PrimaryPart.Position - camPos).Magnitude
				if dist < RADIUS then
					list[#list + 1] = { m = m, dist = dist, follower = tag == "Follower" }
				end
			end
		end
	end
	table.sort(list, function(a, b)
		return a.dist < b.dist
	end)
	local keep = {}
	local out = {}
	for i = 1, math.min(MAX_PETS, #list) do
		keep[list[i].m] = true
		list[i].idle = i <= IDLE_MAX
		out[#out + 1] = list[i]
	end
	for m in pairs(drivers) do
		if not keep[m] then
			release(m)
		end
	end
	return out
end

local function stepAll(dt)
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	pickClock = pickClock - dt
	if pickClock <= 0 then
		pickClock = 0.5
		active = pick(cam.CFrame.Position)
	end
	local night = PetAnim.isNight(Lighting.ClockTime)
	for _, e in ipairs(active) do
		local m = e.m
		local root = m.PrimaryPart
		if m.Parent and root then
			local ago = bornAgo(m)
			if not (ago and ago < POP_WAIT) then
				local d = drivers[m]
				if not d then
					local sp = m:GetAttribute("Species")
					local h = 2
					pcall(function()
						h = m:GetExtentsSize().Y
					end)
					d = { anim = PetAnim.new(m, { mode = "cframe", manual = true, species = type(sp) == "string" and sp or nil, scale = h, partsOnly = true }), last = root.Position, speed = 0, acc = 0, flip = false }
					drivers[m] = d
				elseif d.anim.rootSize ~= root.Size then -- remis à l'échelle (forme 2, apparition) : nouvelle pose de repos
					d.anim:Recapture()
				end
				local pos = root.Position
				local flat = Vector3.new(pos.X - d.last.X, 0, pos.Z - d.last.Z).Magnitude
				d.last = pos
				d.speed = d.speed * 0.8 + (dt > 0 and flat / dt or 0) * 0.2
				d.anim.AutoIdle = e.idle == true and Config.animEnabled("petIdle")
				local prof = d.anim.profile
				d.anim:Want(PetAnim.worldWant({ speed = d.speed, bornAgo = ago, night = night, follower = e.follower, move = prof and prof.move or nil, moveOn = Config.animEnabled("petMove") }))
				d.acc = d.acc + dt
				d.flip = not d.flip
				if e.dist < HALF_RATE or d.flip then
					d.anim:Step(d.acc)
					d.acc = 0
				end
			end
		else
			release(m)
		end
	end
end

RunService.RenderStepped:Connect(function(dt)
	if failed then
		return
	end
	if not Config.animEnabled("petAnim3D") then
		if next(drivers) then
			for m in pairs(drivers) do
				release(m)
			end
			active = {}
		end
		return
	end
	local ok, err = pcall(stepAll, math.min(dt, 0.1))
	if not ok then
		failed = true
		warn("[PetAnimWorld] animation des pets désactivée pour la session : " .. tostring(err))
		for m in pairs(drivers) do
			release(m)
		end
	end
end)
