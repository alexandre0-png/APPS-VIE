-- HubZoo (client) : la scene du ZOO hors course (retour v87 « on doit voir notre zoo tout le temps, sauf quand on joue »).
--  * cavalier (et monture) caches localement au hub : le zoo est la scene, pas le personnage (fige et ancre par le serveur) ;
--  * animaux des enclos qui se promenent (deplacement LOCAL des modeles marques HubPen par BoatFactory) : rectangle
--    interieur de l'enclos (HubWanderHX / HubWanderHZ, ZooDeck.wanderRect) : jamais a travers une cloture ni dans l'abri ;
--  * retours 2 zoo : plusieurs animaux par enclos (un par variante possedee), chacun dans sa cellule (memes attributs) ;
--    ceux marques ZooRig (articules, les plus proches de la camera) passent en marche / repos par attribut LOCAL ;
--  * helices des dirigeables qui tournent (pales marquees Spin, deplacement local) ;
--  * fondu court au clic JOUER (zoo -> course) et au retour au zoo ;
--  * retours v95 (R8, « zone grise en rejouant vite ») : au depart, le voile reste pose jusqu'a ce que la NOUVELLE piste
--    soit la (sol sous le cavalier + monture, au plus RunReveal.MaxWait s) ; chien de garde : aucun voile plein ecran ne
--    reste pose au-dela de son echeance (RunReveal) ; un retrait force est journalise « [RenderDiag] voile ... ».
--  * diagnostic « [HubDiag] » (RenderDiag.hubStart) a chaque arrivee au zoo.
-- Tout est cosmetique et sous pcall : une erreur ici ne bloque jamais le jeu. NON VERIFIE hors Studio : rendu reel.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local HubScene = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("HubScene"))
local RunReveal = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("RunReveal"))

local HubZoo = {}
HubZoo.FadeTime = 0.45
HubZoo.FadeColor = Color3.fromRGB(226, 238, 250) -- fondu discret couleur ciel (plus de flash blanc)
HubZoo.HideEvery = 0.5 -- s entre deux passes « cavalier cache »

local state = {
	Mode = "boot",
	Player = nil,
	Diag = nil,
	Veil = nil,
	HideT = 0,
	Animals = {}, -- [model] = { Base = Vector3, Seed = number, Rect = { cx, cz, hx, hz } }
	Blades = {}, -- [BasePart] = CFrame d'origine
	ScanT = 0,
	Reveal = RunReveal.new(), -- voile : depart en attente de la piste, echeance du chien de garde
	ReadyT = 0,
}

-- Source du cadrage camera retenu (client : hubState.frame), lu par le releve [HubDiag] (valeurs HubCamera.Profile).
function HubZoo.setFrameSource(fn)
	state.FrameFn = type(fn) == "function" and fn or nil
end

function HubZoo.mode(): string
	return state.Mode
end

local function setLocalAlpha(model, alpha)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") or d:IsA("Decal") then
			if d.LocalTransparencyModifier ~= alpha then
				d.LocalTransparencyModifier = alpha
			end
		end
	end
end

local function myBoat()
	local world = workspace:FindFirstChild("WildRushWorld")
	local hubs = world and world:FindFirstChild("Hubs")
	return hubs and state.Player and hubs:FindFirstChild("Boat" .. tostring(state.Player.UserId))
end

local function scanAnimals()
	local out, blades = {}, {}
	local boat = myBoat()
	if boat then
		for _, d in ipairs(boat:GetChildren()) do
			local base = d:IsA("Model") and d:GetAttribute("HubPen")
			if typeof(base) == "Vector3" then
				local hx, hz = d:GetAttribute("HubWanderHX"), d:GetAttribute("HubWanderHZ")
				local half = d:GetAttribute("HubWanderHalf") or HubScene.WanderHalf -- ancien carre (repli)
				out[d] = state.Animals[d]
					or {
						Base = base,
						Seed = d:GetAttribute("HubSeed") or 0,
						Rig = d:GetAttribute("ZooRig") == true,
						-- borne a l'enclos (serveur) : rectangle centre sur Base
						Rect = {
							cx = 0,
							cz = 0,
							hx = type(hx) == "number" and hx or half,
							hz = type(hz) == "number" and hz or half,
						},
					}
			end
		end
		local hull = boat:FindFirstChild("BoatHull")
		if hull then
			-- descendants : les helices du modele Blender (Helice_*) sont dans le sous-modele « HullArt »
			for _, p in ipairs(hull:GetDescendants()) do
				if p:IsA("BasePart") and p:GetAttribute("Spin") then
					blades[p] = state.Blades[p] or p.CFrame
				end
			end
		end
	end
	state.Animals = out
	state.Blades = blades
end

local function step(dt)
	if state.Mode ~= "hub" then
		return
	end
	state.HideT -= dt
	if state.HideT <= 0 then
		state.HideT = HubZoo.HideEvery
		pcall(function()
			local character = state.Player and state.Player.Character
			if character then
				setLocalAlpha(character, 1) -- cavalier cache au zoo (remis a 0 par riderVisibility en course)
			end
		end)
	end
	state.ScanT -= dt
	if state.ScanT <= 0 then
		state.ScanT = 1
		pcall(scanAnimals)
	end
	local t = os.clock()
	for model, info in pairs(state.Animals) do
		if model.Parent then
			-- cap lisse (HubScene.wanderStep) : plus de tours sur place quand l'enclos est petit (retour v95 R9)
			local prev = info.Walk
			local dx, dz, heading, walk = HubScene.wanderStep(info.Walk, t, dt, info.Seed, info.Rect)
			info.Walk = walk
			pcall(function()
				model:PivotTo(CFrame.new(info.Base + Vector3.new(dx, 0, dz)) * CFrame.Angles(0, heading, 0))
				if info.Rig and prev then
					-- animal articule (ZooHerd.RigMax les plus proches) : pattes qui marchent seulement s'il avance
					-- (attribut LOCAL lu par AnimalAnimator ; les autres animaux gardent une pose figee)
					local moving = math.sqrt((dx - prev.X) ^ 2 + (dz - prev.Z) ^ 2) / math.max(dt, 1e-3)
						>= HubScene.MinTurnSpeed
					local want = moving and "walk" or "idle"
					if model:GetAttribute("AnimState") ~= want then
						model:SetAttribute("AnimState", want)
					end
				end
			end)
		end
	end
	local spin = t * 6
	for blade, cf in pairs(state.Blades) do
		if blade.Parent then
			blade.CFrame = cf * CFrame.Angles(0, 0, spin) -- pales dans le plan XY : rotation autour de l'axe Z (helice)
		end
	end
end

local function veil()
	if state.Veil and state.Veil.Parent then
		return state.Veil
	end
	local playerGui = state.Player and state.Player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return nil
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = "WildRushFade"
	screen.IgnoreGuiInset = true
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 50
	local frame = Instance.new("Frame")
	frame.Name = "Veil"
	frame.Size = UDim2.new(1, 0, 1, 0)
	frame.BackgroundColor3 = HubZoo.FadeColor
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Active = false
	frame.Parent = screen
	screen.Parent = playerGui
	state.Veil = frame
	return frame
end

local function fadeOut(frame, time)
	TweenService:Create(
		frame,
		TweenInfo.new(time or HubZoo.FadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 }
	):Play()
end

-- Fondu court (flash blanc qui s'efface) : masque le changement de scene zoo <-> course.
function HubZoo.transition()
	pcall(function()
		local frame = veil()
		if frame then
			RunReveal.clear(state.Reveal, os.clock())
			frame.BackgroundTransparency = 0
			fadeOut(frame)
		end
	end)
end

-- Voile progressif (sequence du canon : fin du vol en attendant le depart serveur) : alpha 0 = couvert, 1 = degage.
-- Un voile pose (alpha < 1) a une echeance (RunReveal.CoverHold) : le chien de garde le retire s'il reste oublie.
function HubZoo.veilTo(alpha: number, time: number?)
	pcall(function()
		local frame = veil()
		if frame then
			local a = math.clamp(alpha, 0, 1)
			if a < 1 then
				RunReveal.cover(state.Reveal, os.clock(), RunReveal.CoverHold)
			else
				RunReveal.clear(state.Reveal, os.clock())
			end
			TweenService:Create(
				frame,
				TweenInfo.new(time or HubZoo.FadeTime, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
				{ BackgroundTransparency = a }
			):Play()
		end
	end)
end

-- Piste du nouveau run presente cote client : sol (« Ground » d'un segment) sous le cavalier ET monture (WRMount).
function HubZoo.trackReady(): boolean
	local player = state.Player
	local character = player and player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local world = workspace:FindFirstChild("WildRushWorld")
	local tracks = world and world:FindFirstChild("Tracks")
	local folder = tracks and player and tracks:FindFirstChild(tostring(player.UserId))
	if not (root and folder) then
		return false
	end
	local grounds, mount = {}, false
	for _, child in ipairs(folder:GetChildren()) do
		if child:IsA("Model") and child:GetAttribute("WRMount") == true then
			mount = true
		end
		local ground = child:FindFirstChild("Ground")
		if ground and ground:IsA("BasePart") then
			local p, size = ground.Position, ground.Size
			table.insert(grounds, { cx = p.X, cz = p.Z, hx = size.X / 2, hz = size.Z / 2 })
		end
	end
	local rp = root.Position
	return mount and RunReveal.groundUnder(grounds, rp.X, rp.Z)
end

-- Depart de course (RunStarted) : la scene reste couverte jusqu'a ce que la piste soit la (au plus RunReveal.MaxWait s),
-- puis le voile s'efface : la camera ne montre jamais le vide gris d'une piste pas encore recue.
function HubZoo.revealRun()
	pcall(function()
		local frame = veil()
		if frame then
			-- un tween plus recent annule le precedent (voile du canon) : voile pose tout de suite
			TweenService:Create(frame, TweenInfo.new(0), { BackgroundTransparency = 0 }):Play()
			frame.BackgroundTransparency = 0
			RunReveal.gate(state.Reveal, os.clock())
			state.ReadyT = 0
		end
	end)
end

-- Voile : decision a chaque image (RunReveal) ; jamais bloquant.
local function stepReveal(dt)
	local rv = state.Reveal
	if rv.Phase == "idle" then
		-- retour v98 S3 : un voile « retire » mais reste a moitie visible (fondu interrompu) est pose a 1 de force
		local frame = state.Veil
		if frame and frame.Parent and RunReveal.settle(rv, os.clock(), frame.BackgroundTransparency) then
			frame.BackgroundTransparency = 1
			rv.IdleSince = nil
		end
		return
	end
	local ready = nil
	if rv.Phase == "gate" then
		state.ReadyT -= dt
		if state.ReadyT <= 0 then
			state.ReadyT = 0.1
			local ok, r = pcall(HubZoo.trackReady)
			ready = ok and r == true
		end
	end
	local phase = rv.Phase
	local held = os.clock() - rv.Since
	local action = RunReveal.step(rv, os.clock(), ready)
	if action then
		local frame = state.Veil
		if frame and frame.Parent then
			fadeOut(frame, RunReveal.FadeTime)
		end
		if action == "force" then
			print(
				string.format(
					"[RenderDiag] voile retire de force : phase=%s tenu=%.1fs piste=%s",
					phase,
					held,
					tostring(phase == "gate" and "absente" or "?")
				)
			)
		end
	end
end

-- "hub" : zoo (cavalier cache, animaux en promenade, diagnostic) ; "run" : course (le reste du client reprend la main).
function HubZoo.setMode(mode: string, _data)
	local was = state.Mode
	state.Mode = mode == "hub" and "hub" or "run"
	if state.Mode == "hub" then
		state.HideT, state.ScanT = 0, 0
		if was ~= "hub" and was ~= "boot" then
			HubZoo.transition() -- retour de course : fondu vers le zoo
		end
		if state.Diag and state.Diag.hubStart then
			pcall(state.Diag.hubStart, {
				Player = state.Player,
				Mode = HubZoo.mode,
				Frame = state.FrameFn,
			})
		end
	else
		state.Animals = {}
		state.Blades = {}
		if state.Diag and state.Diag.hubStop then
			pcall(state.Diag.hubStop)
		end
		pcall(function()
			local character = state.Player and state.Player.Character
			if character then
				setLocalAlpha(character, 0)
			end
		end)
	end
end

function HubZoo.start(player, renderDiag)
	state.Player = player or Players.LocalPlayer
	state.Diag = renderDiag
	RunService.Heartbeat:Connect(function(dt)
		pcall(stepReveal, dt) -- voile : avant le reste (actif en course comme au zoo)
		local ok, err = pcall(step, dt)
		if not ok then
			state.Mode = "run" -- on coupe plutot que de spammer l'erreur a chaque image
			warn("[WildRush] HubZoo : " .. tostring(err))
		end
	end)
end

return HubZoo
