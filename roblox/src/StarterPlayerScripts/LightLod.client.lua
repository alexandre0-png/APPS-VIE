-- LocalScript : StarterPlayer/StarterPlayerScripts/LightLod
-- Niveau de détail des effets (lot graphismes, budget mobile) : au plus Config.GRAPHICS.perf.maxPointLights PointLight de la carte sont allumées (les plus proches de la
-- caméra, à moins de lightRange studs, choix de Graphics.selectLights) ; les émetteurs de particules, faisceaux, feux, fumées et étincelles au-delà de fxCullAt studs sont
-- coupés et rallumés sous fxShowAt (hystérésis de Culling.decide). Rien n'est détruit ni déplacé ; seules les propriétés Enabled changent, et SEULEMENT pour les objets que ce
-- script a lui-même coupés (un effet éteint par le jeu n'est jamais rallumé). Local au joueur. Coupé par Config.GRAPHICS.enabled = false ; une erreur le désactive.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Graphics = require(Shared:WaitForChild("Graphics"))
local Culling = require(Shared:WaitForChild("Culling"))
if not Config.GRAPHICS.enabled then
	return
end
local perf = Config.GRAPHICS.perf

local FX = { ParticleEmitter = true, Beam = true, Fire = true, Smoke = true, Sparkles = true, Trail = true }
-- Audit perf (#13) : plus de World:GetDescendants() complet toutes les `rescan` s. Les lumières et effets sont suivis par DescendantAdded / DescendantRemoving
-- du dossier World (un seul parcours complet, à son apparition ou s'il est remplacé). `rescan` ne sert plus qu'à purger les tables d'état (petites).
local lights, fx = {}, {} -- ensembles instance -> true (au plus quelques centaines)
local heldOff = {} -- instance -> true : coupée par ce script
local culled = {} -- instance d'effet -> true : au-delà de fxCullAt
local lastScan = -math.huge
local tracked = { world = nil, conns = {} }

local function position(inst)
	local par = inst.Parent
	while par and not par:IsA("BasePart") and not par:IsA("Attachment") do
		par = par.Parent
	end
	if par and par:IsA("Attachment") then
		return par.WorldPosition
	end
	return par and par.Position or nil
end

local function consider(d)
	if d:IsA("PointLight") then
		lights[d] = true
	elseif FX[d.ClassName] then
		fx[d] = true
	end
end

local function forget(d)
	if heldOff[d] then -- l'objet quitte World (détruit ou déplacé) : il retrouve l'état que ce script lui avait pris
		pcall(function()
			d.Enabled = true
		end)
	end
	lights[d], fx[d], heldOff[d], culled[d] = nil, nil, nil, nil
end

-- Suit le dossier World courant (nil : rien). Appelé à chaque passe ; ne fait quelque chose que si World a changé.
local function track(world)
	if world == tracked.world then
		return
	end
	for _, c in ipairs(tracked.conns) do
		c:Disconnect()
	end
	tracked.world, tracked.conns = world, {}
	lights, fx = {}, {}
	if not world then
		return
	end
	tracked.conns[1] = world.DescendantAdded:Connect(consider)
	tracked.conns[2] = world.DescendantRemoving:Connect(forget)
	for _, d in ipairs(world:GetDescendants()) do -- une seule fois par dossier World
		consider(d)
	end
end

local function prune()
	lastScan = os.clock()
	for inst in pairs(heldOff) do -- objets disparus : on les oublie (pas de fuite)
		if not inst.Parent then
			heldOff[inst] = nil
			culled[inst] = nil
		end
	end
	for inst in pairs(culled) do
		if not inst.Parent then
			culled[inst] = nil
		end
	end
end

local function setEnabled(inst, on)
	if on then
		if heldOff[inst] and not Culling.held[inst] then -- audit perf (#14) : jamais une instance coupée par Culling.client (zone masquée)
			heldOff[inst] = nil
			inst.Enabled = true
		end
	elseif inst.Enabled then
		heldOff[inst] = true
		inst.Enabled = false
	end
end

task.spawn(function()
	while true do
		task.wait(perf.interval)
		local ok = pcall(function()
			local cam = workspace.CurrentCamera
			if not cam then
				return
			end
			track(workspace:FindFirstChild("World"))
			if os.clock() - lastScan > perf.rescan then
				prune()
			end
			local cp = cam.CFrame.Position
			-- lumières : les plus proches seulement (celles coupées par le jeu sont ignorées, sauf si c'est ce script qui les a coupées)
			local pool, poolPos = {}, {}
			for l in pairs(lights) do
				if l.Parent and (l.Enabled or heldOff[l]) then
					local pos = position(l)
					if pos then
						pool[#pool + 1] = l
						poolPos[#poolPos + 1] = { x = pos.X, y = pos.Y, z = pos.Z }
					end
				end
			end
			local on = Graphics.selectLights(poolPos, { x = cp.X, y = cp.Y, z = cp.Z }, perf.maxPointLights, perf.lightRange)
			for i, l in ipairs(pool) do
				setEnabled(l, on[i])
			end
			-- effets lointains
			for e in pairs(fx) do
				if e.Parent and (e.Enabled or heldOff[e]) then
					local pos = position(e)
					if pos then
						local d = (pos - cp).Magnitude
						local hide = Culling.decide(d, culled[e] == true, perf.fxCullAt, perf.fxShowAt)
						culled[e] = hide or nil
						setEnabled(e, not hide)
					end
				end
			end
		end)
		if not ok then
			warn("[LightLod] désactivé pour cette session après une erreur")
			break
		end
	end
end)
