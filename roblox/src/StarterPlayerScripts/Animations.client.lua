-- LocalScript : StarterPlayer/StarterPlayerScripts/Animations
-- Animations locales (aucun coût réseau). Chaque animation est activable dans Config.Animations et exécutée par Easing.guard :
-- sous pcall, et désactivée pour la session si elle lève une erreur. Les valeurs (courbes, phases, confettis) viennent du module
-- pur Easing, testé hors de Roblox. Aucune animation n'est nécessaire au gameplay.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Easing = require(Shared:WaitForChild("Easing"))
local PetGaze = require(Shared:WaitForChild("PetGaze")) -- lot 26 (P3-5) : yeux des pets procéduraux vers la caméra
local gazeCfg = PetGaze.cfg(Config, false)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")

local failed = {}
-- enabled (facultatif) : prédicat d'activation propre à cette animation (par défaut Config.animEnabled(name)).
local function run(name, fn, enabled)
	return Easing.guard(enabled or Config.animEnabled, failed, name, fn, function(n, err)
		warn("[Animations] « " .. n .. " » désactivée pour cette session après une erreur : " .. tostring(err))
	end)
end

-- Audit perf (#10, #11) : niveau de détail par distance à la caméra (Culling.lodDue, Config.AnimLod, testé hors de Roblox) : sous `near` studs chaque
-- image, jusqu'à `far` une image sur `every` (décalée par élément), au-delà rien. Sans caméra : tout est animé (comportement d'avant).
local Culling = require(Shared:WaitForChild("Culling"))
local lod = { frame = 0, cam = nil }
RunService.RenderStepped:Connect(function() -- connectée avant les animations : compteur d'image et position de caméra partagés
	lod.frame = (lod.frame + 1) % 1000000
	local cam = workspace.CurrentCamera
	lod.cam = cam and cam.CFrame.Position or nil
end)
local function lodDue(pos, slot)
	if lod.cam == nil or pos == nil then
		return true
	end
	return Culling.lodDue((pos - lod.cam).Magnitude, lod.frame, slot, Config.AnimLod)
end
local function anyEggAnim()
	return Config.animEnabled("eggShake") or Config.animEnabled("eggBounce") or Config.animEnabled("hatchSquash")
end
local function masterOn()
	return Config.Animations.enabled == true
end

local state = nil
Remotes:WaitForChild("State").OnClientEvent:Connect(function(snap)
	state = snap
end)

---------------------------------------------------------------- Œufs : tremblement, blanchissement, rebond, squash & stretch
-- Les œufs à animer (pads, nids) portent le tag EggShake ; l'attribut Ends (heure d'éclosion) n'existe que sur les pads.
local eggData = setmetatable({}, { __mode = "k" })

local function eggInfo(egg)
	local d = eggData[egg]
	if not d then
		d = {
			base = egg.CFrame,
			color = egg.Color,
			mesh = egg:FindFirstChildOfClass("SpecialMesh"),
			phase = (egg.Position.X * 0.37 + egg.Position.Z * 0.51) % 3.2, -- désynchronise les rebonds
		}
		eggData[egg] = d
	end
	return d
end

RunService.RenderStepped:Connect(function()
	if not (Config.animEnabled("eggShake") or Config.animEnabled("eggBounce") or Config.animEnabled("hatchSquash")) then
		return
	end
	local eggs = CollectionService:GetTagged("EggShake")
	if #eggs == 0 then
		return
	end
	local now, t = os.time(), os.clock()
	-- audit perf (#10) : seuls les œufs « dus » (Culling.lodDue) sont calculés et écrits ; un œuf qui sort de portée est remis une fois à sa pose de repos
	local active, rest = {}, {}
	for i, egg in ipairs(eggs) do
		local d = eggInfo(egg)
		d.y, d.rx, d.rz, d.sx, d.sy, d.whiten = 0, 0, 0, 1, 1, 0
		if lodDue(d.base.Position, i) then
			d.idle = false
			local ends = egg:GetAttribute("Ends")
			d.left = ends and (ends - now) or 99
			active[#active + 1] = egg
		elseif Culling.lodTier(lod.cam and (d.base.Position - lod.cam).Magnitude or nil, Config.AnimLod) == "off" and not d.idle then
			d.idle = true
			d.left = 99
			rest[#rest + 1] = egg
		end
	end
	if #active == 0 and #rest == 0 then
		return
	end
	run("eggShake", function() -- tremble les 4 dernières secondes, blanchit dans la dernière seconde et demie
		for _, egg in ipairs(active) do
			local d = eggData[egg]
			if d.left < 4 then
				local a = (4 - d.left) / 4
				d.rx = math.sin(t * 29) * 0.08 * a
				d.rz = math.sin(t * 35) * 0.12 * a
				d.whiten = d.left < 1.5 and (1.5 - d.left) / 1.5 * (0.5 + 0.5 * math.sin(t * 22)) or 0
			end
		end
	end)
	run("eggBounce", function() -- petit saut périodique tant que l'éclosion n'est pas imminente
		for _, egg in ipairs(active) do
			local d = eggData[egg]
			if d.left >= 4 then
				d.y, d.sx, d.sy = Easing.eggHop(t, d.phase, 0.6)
			end
		end
	end)
	run("hatchSquash", function() -- l'œuf pulse (écrasé puis étiré) dans les 2 dernières secondes : vrai squash & stretch non uniforme
		for _, egg in ipairs(active) do
			local d = eggData[egg]
			if d.left < 2 then
				local sx, sy = Easing.squashStretch((t * 1.6) % 1, 0.18 + 0.2 * (2 - d.left) / 2)
				d.sx, d.sy = d.sx * sx, d.sy * sy
			end
		end
	end)
	run("eggWrite", function() -- audit perf (#10) : plus de pcall muet ; une erreur est signalée (warn) et coupe l'écriture pour la session
		for _, list in ipairs({ active, rest }) do
			for _, egg in ipairs(list) do
				local d = eggData[egg]
				egg.CFrame = d.base * CFrame.new(0, d.y, 0) * CFrame.Angles(d.rx, 0, d.rz)
				if d.mesh then
					d.mesh.Scale = Vector3.new(d.sx, d.sy, d.sx)
				end
				egg.Color = d.color:Lerp(Color3.new(1, 1, 1), d.whiten)
			end
		end
	end, anyEggAnim)
end)

-- Halos des œufs (anneau du légendaire qui tourne, sphère du glitch qui scintille) : modification locale de la soudure et de la transparence.
-- Niveau de détail (Culling.lodDue, Config.AnimLod) : sous `near` studs de la caméra, chaque image (visuel inchangé) ; jusqu'à `far`, une image sur
-- `every` ; au-delà, le halo garde sa dernière pose (zone masquée par Culling : far >= cullAt, testé).
local haloBase = setmetatable({}, { __mode = "k" })
RunService.RenderStepped:Connect(function()
	run("eggHalo", function()
		local t = os.clock()
		for i, halo in ipairs(CollectionService:GetTagged("EggHalo")) do
			local weld = halo:FindFirstChild("HaloWeld")
			if weld and lodDue(halo.Position, i) then
				local base = haloBase[halo]
				if not base then
					base = weld.C0
					haloBase[halo] = base
				end
				local spin = halo:GetAttribute("Spin") or 0
				local off = CFrame.new()
				local trans = halo:GetAttribute("BaseT") or 0.5
				if spin ~= 0 then
					off = CFrame.Angles(0, t * spin, 0)
				end
				if halo:GetAttribute("Flicker") then
					local k = math.floor(t * 10)
					local r = (math.sin(k * 12.9898 + weld.Part0.Position.X) * 43758.5453) % 1
					if r > 0.8 then
						off = CFrame.new((r - 0.9) * 2.4, 0, 0)
					end
					if r > 0.65 then
						trans = math.min(1, trans + 0.3)
					end
				end
				weld.C0 = off * base
				halo.Transparency = trans
			end
		end
	end)
end)

-- Aura des raretés élevées : sur appareil tactile sans clavier (ou Config.REVEAL.forceReduced), le pilier de lumière et la moitié des particules sont coupés.
local UserInputService = game:GetService("UserInputService")
local auraTrimmed = setmetatable({}, { __mode = "k" })
task.spawn(function()
	while true do
		task.wait(0.5)
		run("auraReduced", function()
			if Config.REVEAL.forceReduced or (UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled) then
				for _, a in ipairs(CollectionService:GetTagged("AuraFx")) do
					if not auraTrimmed[a] then
						auraTrimmed[a] = true
						for _, d in ipairs(a:GetChildren()) do
							if d:IsA("Beam") then
								d.Enabled = false
							elseif d:IsA("ParticleEmitter") then
								d.Rate = d.Rate / 2
							end
						end
					end
				end
			end
		end)
	end
end)

-- Marqueurs d'éléments interactifs (nids, secrets) : l'anneau doré pulse doucement.
RunService.RenderStepped:Connect(function()
	run("interactMarkers", function()
		local t = os.clock()
		for i, m in ipairs(CollectionService:GetTagged("Interactive")) do
			if lodDue(m.Position, i) then -- audit perf (#11) : rayon caméra
				local base = m:GetAttribute("BaseT") or 0.35
				m.Transparency = math.clamp(base + math.sin(t * 3 + m.Position.X * 0.1) * 0.25, 0, 1)
			end
		end
	end)
end)

-- Œufs portés : ils rebondissent pendant la course (modification locale de la soudure). Niveau de détail comme les halos (Culling.lodDue) ;
-- la pose de repos (soudure d'origine) est toujours relevée à la première vue, même hors de portée.
local carryBase = setmetatable({}, { __mode = "k" })
RunService.RenderStepped:Connect(function()
	run("eggBounce", function()
		local t = os.clock()
		for i, egg in ipairs(CollectionService:GetTagged("CarryEgg")) do
			local weld = egg:FindFirstChildOfClass("Weld")
			if weld then
				local base = carryBase[egg]
				if not base then
					base = weld.C0
					carryBase[egg] = base
				end
				if lodDue(egg.Position, i) then
					local hum = egg.Parent and egg.Parent:FindFirstChildOfClass("Humanoid")
					local moving = hum ~= nil and hum.MoveDirection.Magnitude > 0.1
					weld.C0 = base * CFrame.new(0, Easing.runBounce(t + base.Y * 0.4, moving), 0)
				end
			end
		end
	end)
end)

-- Audit perf serveur #12 : compte à rebours des œufs posés (« 🥚 4m05  🛡 ») calculé ICI à partir des attributs Ends et ShieldUntil de l'œuf, à l'heure
-- du serveur (EggTimer.text, pur et testé) ; le serveur n'écrit plus le Text qu'au changement d'état (EggTimer.serverKey). Pas une animation : jamais coupé
-- par Config.Animations. Seules les étiquettes à portée d'affichage (MaxDistance + marge) sont recalculées ; une erreur coupe la boucle pour la session et
-- l'étiquette garde le texte du serveur (mis à jour à la minute).
local EggTimer = require(Shared:WaitForChild("EggTimer"))
task.spawn(function()
	local function always()
		return true
	end
	while not failed.eggTimer do
		task.wait(0.25)
		run("eggTimer", function()
			local nowRaw = workspace:GetServerTimeNow()
			local now = type(nowRaw) == "number" and nowRaw or os.time()
			local cam = workspace.CurrentCamera
			local cp = cam and cam.CFrame.Position or nil
			for _, egg in ipairs(CollectionService:GetTagged("EggShake")) do
				local ends = egg:GetAttribute("Ends")
				local g = type(ends) == "number" and egg:FindFirstChild("Label") or nil
				local lbl = g and g:IsA("BillboardGui") and g:FindFirstChild("Text")
				if lbl and lbl:IsA("TextLabel") and (cp == nil or (egg.Position - cp).Magnitude <= g.MaxDistance + 10) then
					local txt = EggTimer.text(Config, ends, egg:GetAttribute("ShieldUntil"), now)
					if txt and lbl.Text ~= txt then
						lbl.Text = txt
					end
				end
			end
		end, always)
	end
end)

---------------------------------------------------------------- Pets : apparition (squash & stretch), onde de choc
-- Approximation : les modèles de pets sont faits de plusieurs Parts, on ne peut donc les mettre à l'échelle que de façon uniforme.
-- Le squash & stretch du pet est rendu par une échelle uniforme qui suit la courbe verticale ; celui de l'œuf (avant éclosion) est réel.
CollectionService:GetInstanceAddedSignal("PopIn"):Connect(function(model)
	local born = model:GetAttribute("Born")
	local serverNow = workspace:GetServerTimeNow()
	if not born or type(serverNow) ~= "number" or serverNow - born > 2 then
		return
	end
	local squash = Config.animEnabled("hatchSquash")
	if not (squash or Config.animEnabled("popIn")) then
		return
	end
	task.spawn(function()
		run(squash and "hatchSquash" or "popIn", function()
			local t0 = os.clock()
			local base = model:GetScale() -- échelle posée par le serveur (hauteur cible) : l'animation en est relative, jamais absolue
			while model.Parent do
				local a = math.min(1, (os.clock() - t0) / 0.7)
				model:ScaleTo(base * Easing.popScale(a, squash)) -- plafonné : le pet n'apparaît jamais plus gros que nature
				if a >= 1 then
					model:ScaleTo(base)
					break
				end
				RunService.RenderStepped:Wait()
			end
		end)
	end)
end)

CollectionService:GetInstanceAddedSignal("Shockwave"):Connect(function(ring)
	run("shockwave", function()
		local big = ring:GetAttribute("Big")
		local d = big and 40 or 22
		TweenService:Create(ring, TweenInfo.new(big and 0.7 or 0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.new(0.3, d, d), Transparency = 1 }):Play()
	end)
end)

---------------------------------------------------------------- Récolte : l'œuf s'envole en arc vers le joueur
CollectionService:GetInstanceAddedSignal("FlyEgg"):Connect(function(egg)
	local target = Players:GetPlayerByUserId(egg:GetAttribute("Target") or 0)
	local start = egg:GetAttribute("Start")
	if not (target and start) then
		return
	end
	local baseSize = egg.Size
	task.spawn(function()
		run("harvest", function()
			local t0 = os.clock()
			while egg.Parent do
				local a = math.min(1, (os.clock() - t0) / 0.4)
				local root = target.Character and target.Character:FindFirstChild("HumanoidRootPart")
				if not root then
					break
				end
				local e = a * a * (3 - 2 * a)
				local pos = start:Lerp(root.Position + Vector3.new(0, 4, 0), e) + Vector3.new(0, math.sin(a * math.pi) * 4, 0)
				egg.CFrame = CFrame.new(pos)
				egg.Size = baseSize * (1 - 0.6 * a)
				if a >= 1 then
					break
				end
				RunService.RenderStepped:Wait()
			end
			if egg.Parent then
				egg.Transparency = 1
			end
		end)
	end)
end)

---------------------------------------------------------------- Visage des pets : clignement, regard, bouche
-- Paupières (LidL/LidR) et bouche (Mouth) sont des Parts du modèle ; les yeux se déplacent légèrement. Seuls les pets proches de la
-- caméra sont animés, au plus MAX_FACES par image (tourniquet), pour rester léger avec beaucoup de joueurs.
local MAX_FACES = 24
local FACE_RANGE = 70
local faceCache = setmetatable({}, { __mode = "k" })
local faceCursor = 0

local function facePart(body, model, name)
	local p = model:FindFirstChild(name)
	if p then
		return { part = p, rel = body.CFrame:ToObjectSpace(p.CFrame) }
	end
	return nil
end

local function faceOf(model)
	local c = faceCache[model]
	if c then
		return c
	end
	local body = model.PrimaryPart
	if not body then
		return nil
	end
	c = {
		body = body,
		R = body.Size.X / 2,
		seed = model:GetAttribute("Seed") or 0,
		eyeL = facePart(body, model, "EyeL"), eyeR = facePart(body, model, "EyeR"),
		shineL = facePart(body, model, "ShineL"), shineR = facePart(body, model, "ShineR"),
		lidL = facePart(body, model, "LidL"), lidR = facePart(body, model, "LidR"),
		mouth = facePart(body, model, "Mouth"),
		lidShown = false, lastMouth = 0,
	}
	if c.mouth then
		c.mouthSize = c.mouth.part.Size
	end
	faceCache[model] = c
	return c
end

RunService.RenderStepped:Connect(function()
	if not (Config.animEnabled("petBlink") or Config.animEnabled("petLook") or Config.animEnabled("petMouth")) then
		return
	end
	local cam = workspace.CurrentCamera
	local models = CollectionService:GetTagged("PetFace")
	if not cam or #models == 0 then
		return
	end
	local camPos, nowServer, t = cam.CFrame.Position, workspace:GetServerTimeNow(), os.clock()
	if type(nowServer) ~= "number" then
		nowServer = os.time()
	end
	local near = {}
	for _, m in ipairs(models) do
		local body = m.PrimaryPart
		if body and (body.Position - camPos).Magnitude < FACE_RANGE then
			local born = m:GetAttribute("Born")
			if not born or nowServer - born > 1.2 then -- pas pendant l'apparition (le modèle change d'échelle)
				near[#near + 1] = m
			end
		end
	end
	local list = near
	if #near > MAX_FACES then
		list = {}
		for k = 0, MAX_FACES - 1 do
			list[#list + 1] = near[(faceCursor + k) % #near + 1]
		end
		faceCursor = (faceCursor + MAX_FACES) % #near
	end
	run("petBlink", function()
		for _, m in ipairs(list) do
			local c = faceOf(m)
			if c and c.lidL and c.lidR then
				local closed = Easing.blinkOpenness(t, c.seed) < 0.45
				if closed ~= c.lidShown then
					c.lidShown = closed
					c.lidL.part.Transparency = closed and 0 or 1
					c.lidR.part.Transparency = closed and 0 or 1
				end
			end
		end
	end)
	run("petLook", function()
		for _, m in ipairs(list) do
			local c = faceOf(m)
			if c then
				local dx, dy = Easing.look(t, c.seed)
				local base = c.body.CFrame
				if gazeCfg.eyes then -- lot 26 : regard mêlé vers la caméra quand elle est devant le visage et proche (sinon errance seule, comme avant)
					local rel = base:PointToObjectSpace(camPos)
					dx, dy = PetGaze.eyeLook(rel.X, rel.Y, rel.Z, dx, dy, gazeCfg.eyeWeight, rel.Magnitude > gazeCfg.eyeRange)
				end
				local off = CFrame.new(dx * 0.06 * c.R, dy * 0.05 * c.R, 0)
				for _, key in ipairs({ "eyeL", "eyeR", "shineL", "shineR" }) do
					local e = c[key]
					if e then
						e.part.CFrame = base * e.rel * off
					end
				end
			end
		end
	end)
	run("petMouth", function()
		for _, m in ipairs(list) do
			local c = faceOf(m)
			if c and c.mouth then
				local open = Easing.mouthOpen(t, c.seed)
				if open ~= c.lastMouth then
					c.lastMouth = open
					local sz = c.mouthSize
					c.mouth.part.Size = Vector3.new(sz.X, sz.Y * (1 + open * 2.5), sz.Z)
					c.mouth.part.CFrame = c.body.CFrame * c.mouth.rel * CFrame.new(0, -open * 0.04 * c.R, 0)
				end
			end
		end
	end)
end)

---------------------------------------------------------------- Mère Poule : elle picore (la tête pivote autour du cou)
local henCache = setmetatable({}, { __mode = "k" })
RunService.RenderStepped:Connect(function()
	run("hen", function()
		local t = os.clock()
		for _, model in ipairs(CollectionService:GetTagged("Hen")) do
			local body = model.PrimaryPart
			if body then
				local c = henCache[model]
				if not c then
					c = { parts = {}, seed = model:GetAttribute("Seed") or 0 }
					for _, name in ipairs({ "HenHead", "HenComb", "HenBeak", "HenWattle", "HenEyeL", "HenEyeR" }) do
						local p = model:FindFirstChild(name)
						if p then
							c.parts[#c.parts + 1] = { part = p, rel = body.CFrame:ToObjectSpace(p.CFrame) }
						end
					end
					henCache[model] = c
				end
				local neck = CFrame.new(0, 1.3, -1.2) -- pivot du cou (repère du corps)
				local rot = neck * CFrame.Angles(-Easing.peck(t, c.seed) * 0.7, 0, 0) * neck:Inverse()
				local base = body.CFrame
				for _, e in ipairs(c.parts) do
					e.part.CFrame = base * rot * e.rel
				end
			end
		end
	end)
end)

---------------------------------------------------------------- Barrières de zone (portails) : pulsation et dissolution à l'ouverture
local gateState = setmetatable({}, { __mode = "k" })

local function setGateOpen(gate)
	gate.CanCollide = false
	gate.Transparency = 1
	local lbl = gate:FindFirstChild("Label")
	if lbl then
		lbl.Enabled = false
	end
	gateState[gate] = "open"
end

local function openGateAnimated(gate)
	gateState[gate] = "opening"
	gate.CanCollide = false -- on peut passer pendant que la barrière se dissout
	local started = run("zones", function()
		local lbl = gate:FindFirstChild("Label")
		if lbl then
			lbl.Enabled = false
		end
		local sparks = Instance.new("ParticleEmitter")
		sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
		sparks.Color = ColorSequence.new(Color3.fromRGB(255, 120, 140), Color3.fromRGB(255, 255, 255))
		sparks.Rate = 0
		sparks.Lifetime = NumberRange.new(0.8, 1.6)
		sparks.Speed = NumberRange.new(10, 26)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.LightEmission = 1
		sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.6), NumberSequenceKeypoint.new(1, 0) })
		sparks.Parent = gate
		sparks:Emit(90)
		Debris:AddItem(sparks, 2.5)
		local tween = TweenService:Create(gate, TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Transparency = 1, Size = gate.Size * 1.12 })
		tween.Completed:Connect(function()
			pcall(setGateOpen, gate)
		end)
		tween:Play()
	end)
	if not started then
		setGateOpen(gate) -- animation désactivée ou en erreur : ouverture immédiate
	end
end

-- Audit perf (#11) : la boucle passe par run (« zoneGates », toujours active : l'état ouvert/fermé et la collision LOCALE ne dépendent pas des réglages
-- d'animation) ; une erreur est signalée (warn) puis la boucle est réessayée au plus toutes les 5 s (avant : erreur répétée à chaque image ; jamais coupée
-- pour de bon, car une barrière restée solide bloquerait un domaine débloqué). Seule la pulsation est bornée par la distance.
local gateFailAt = nil
local function gatesOn()
	return true
end
RunService.RenderStepped:Connect(function()
	if not (state and type(state.story) == "table") then
		return
	end
	local gates = CollectionService:GetTagged("ZoneGate")
	if #gates == 0 then
		return
	end
	if failed.zoneGates then
		gateFailAt = gateFailAt or os.clock()
		if os.clock() - gateFailAt < 5 then
			return
		end
		failed.zoneGates, gateFailAt = nil, nil
	end
	run("zoneGates", function()
		local t = os.clock()
		for i, gate in ipairs(gates) do
			local rival = gate:GetAttribute("Rival") or 0
			local gs = gateState[gate]
			if Config.zoneUnlocked(state.story.ch, rival) then
				if gs == nil or not Config.animEnabled("zones") then
					if gs ~= "open" then
						setGateOpen(gate) -- déjà ouverte à l'arrivée (ou animations coupées) : pas de mise en scène
					end
				elseif gs == "closed" then
					openGateAnimated(gate)
				end
			else
				local steady = gate:GetAttribute("Steady") == true -- PASSE 2 MONDE : barrière invisible / vantail de bois : aucune pulsation
				if gs ~= "closed" then
					gate.CanCollide = gate:GetAttribute("Visual") ~= true -- RETOURS STUDIO 4 : le vantail de bois (Visual) ne bloque jamais : seule la barrière invisible bloque
					local lbl = gate:FindFirstChild("Label")
					if lbl then
						lbl.Enabled = true
					end
					if steady then
						local bt = gate:GetAttribute("BaseT")
						gate.Transparency = type(bt) == "number" and bt or 0
					end
					gateState[gate] = "closed"
				end
				if not steady and lodDue(gate.Position, i) then -- pulsation seulement à portée de caméra (au-delà, la barrière garde sa dernière transparence)
					if not run("zones", function()
						gate.Transparency = 0.5 + 0.2 * Easing.gatePulse(t + rival, 2.2)
					end) then
						gate.Transparency = 0.6
					end
				end
			end
		end
	end, gatesOn)
end)

---------------------------------------------------------------- Récompenses : confettis stylisés ; prise d'œuf / capture : secousse du champ de vision
local fx = Instance.new("ScreenGui")
fx.Name = "ChipeFX"
fx.ResetOnSpawn = false
fx.IgnoreGuiInset = true
fx.DisplayOrder = 50
fx.Parent = player:WaitForChild("PlayerGui")

local function uiConfetti(burst)
	for i = 1, burst.count do
		local p = Easing.confettiParticle(i, burst.count, burst)
		local f = Instance.new("Frame")
		f.Size = UDim2.fromOffset(p.w, p.h)
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = UDim2.fromScale(0.5, 0.4)
		f.BackgroundColor3 = Color3.fromHSV(p.hue, 0.75, 1)
		f.BorderSizePixel = 0
		f.Rotation = (i * 37) % 360
		f.Parent = fx
		local dx = math.cos(p.angle) * p.speed * burst.life * 0.5
		local dy = math.sin(p.angle) * p.speed * burst.life * 0.5 + 520 * burst.life * burst.life * 0.5 -- + gravité
		TweenService:Create(f, TweenInfo.new(burst.life, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Position = UDim2.new(0.5, dx, 0.4, dy),
			Rotation = f.Rotation + p.spin * burst.life,
			BackgroundTransparency = 1,
		}):Play()
		Debris:AddItem(f, burst.life + 0.1)
	end
end

local kicking = false
local function fovKick(kind)
	local k = Easing.FOV_KICK[kind]
	local cam = workspace.CurrentCamera
	if not k or not cam or kicking then
		return
	end
	kicking = true
	TweenService:Create(cam, TweenInfo.new(k.time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true), { FieldOfView = cam.FieldOfView + k.delta }):Play()
	task.delay(k.time * 2 + 0.05, function()
		kicking = false
	end)
end

Remotes:WaitForChild("Notify").OnClientEvent:Connect(function(_msg, sfx)
	local burst = Easing.rewardBurst(sfx)
	if burst then
		run("reward", function()
			uiConfetti(burst)
		end)
	end
	if sfx == "steal" or sfx == "caught" then
		run("characterPop", function()
			fovKick(sfx)
		end)
	end
end)

Remotes:WaitForChild("Hatch").OnClientEvent:Connect(function(info)
	local t0 = os.clock()
	while player:GetAttribute("CineActive") == true and os.clock() - t0 < 90 do -- pas d'effet de récompense pendant la cinématique de départ
		task.wait(0.25)
	end
	local def = Config.PETS[info.p]
	if def and (Config.tierAtLeast(def.tier, "announce") or info.m > 1 or (Config.sizeRank(info.s) or 0) >= 4) then
		run("reward", function()
			uiConfetti(Easing.REWARD.rare)
		end)
	end
end)

-- Carrousel d'œufs de la place (mission Monde) : rotation PUREMENT visuelle côté client ; le serveur ne lit jamais la position d'un œuf (offre fixe, aucun tirage).
-- Audit perf (#11) : sous run (« eggCarousel », actif avec l'interrupteur général des animations) et borné par la distance du centre du carrousel à la caméra.
RunService.RenderStepped:Connect(function()
	run("eggCarousel", function()
		local t = os.clock()
		for i, egg in ipairs(CollectionService:GetTagged("EggCarouselEgg")) do
			local cx, cz, y = egg:GetAttribute("CX") or 0, egg:GetAttribute("CZ") or 0, egg:GetAttribute("Y") or 4
			if lodDue(Vector3.new(cx, y, cz), i) then
				local a = (egg:GetAttribute("A0") or 0) + math.rad((egg:GetAttribute("Deg") or 16) * t)
				local r = egg:GetAttribute("R") or 8
				egg.CFrame = CFrame.new(cx + math.cos(a) * r, y + math.sin(t * 1.6 + a) * 0.25, cz + math.sin(a) * r) * CFrame.Angles(0, t * 0.8, 0)
			end
		end
	end, masterOn)
end)

-- Lot 20 : runes du nouveau Grand Œuf (balise « RunePulse », attribut RuneIdx, posées par Decor.tagPulse) : elles s'allument une par une en tournant
-- (Easing.runePulse, Config.LOT20.runes). 15 pas par seconde, seulement si la caméra est à moins de `range` studs ; au plus 6 pièces. Purement visuel et local.
task.spawn(function()
	local R = (Config.LOT20 and Config.LOT20.runes) or {}
	while true do
		task.wait(1 / 15)
		run("runes", function()
			local list = CollectionService:GetTagged("RunePulse")
			if #list == 0 then
				return
			end
			local cam = workspace.CurrentCamera
			if cam and (cam.CFrame.Position - list[1].Position).Magnitude > (R.range or 140) then
				return
			end
			local t = os.clock()
			for _, p in ipairs(list) do
				p.Transparency = Easing.runePulse(p:GetAttribute("RuneIdx") or 1, R.count or 6, t, R.period, R.trMin, R.trMax)
			end
		end)
	end
end)

-- Lot 19 : portillons Blender (balise « FenceGate », posée par Builder.tagGate) : le vantail s'ouvre à 80° autour de sa charnière quand le joueur approche
-- (moins de 9 studs) et se referme quand il s'éloigne. Purement visuel et local ; 5 vérifications par seconde, au plus quelques portillons sur la carte.
task.spawn(function()
	local open = setmetatable({}, { __mode = "k" })
	while true do
		task.wait(0.2)
		run("gates", function()
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			for _, door in ipairs(CollectionService:GetTagged("FenceGate")) do
				local hinge, rest = door:GetAttribute("HingeCF"), door:GetAttribute("RestCF")
				if hinge and rest then
					local near = hrp ~= nil and (hrp.Position - hinge.Position).Magnitude < 9
					local cur = open[door] or 0
					local goal = near and 1 or 0
					if cur ~= goal then
						cur = goal > cur and math.min(1, cur + 0.5) or math.max(0, cur - 0.34)
						open[door] = cur
						door.CFrame = hinge * CFrame.Angles(0, -math.rad(80) * Easing.outQuad(cur), 0) * rest
					end
				end
			end
		end)
	end
end)
