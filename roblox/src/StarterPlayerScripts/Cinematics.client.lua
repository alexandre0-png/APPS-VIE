-- LocalScript : StarterPlayer/StarterPlayerScripts/Cinematics
-- Cinématiques courtes, aux moments clés seulement : intro (la ferme, Mère Poule, les œufs, le but) et mini tutoriel au premier lancement,
-- première zone débloquée, premier pet rare. Toutes skippables (bouton, Entrée, manette B), réglables dans Config.Cinematics, exécutées
-- sous pcall (Easing.guard), et JAMAIS bloquantes : le joueur garde le contrôle de son personnage, le jeu continue, la caméra est
-- restituée quoi qu'il arrive (fin, skip, mort, attaque, erreur, délai de sécurité). La logique (séquences, durées, skip, reprise, file)
-- est dans le module pur Cinema, testé hors de Roblox.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Debris = game:GetService("Debris")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Easing = require(Shared:WaitForChild("Easing"))
local Cinema = require(Shared:WaitForChild("Cinema")).new(Easing)
local CinematicKitMod = require(Shared:WaitForChild("CinematicKit"))
local Kit = CinematicKitMod.new(Easing, Cinema)
local Castle = require(Shared:WaitForChild("Castle"))
local ZoneIntro = require(Shared:WaitForChild("ZoneIntro")) -- mission vol/gardiens : cinématique de première entrée dans chaque zone
local TourPlan = require(Shared:WaitForChild("TourPlan")) -- lot 24 : visite guidée des lieux (plan pur, repères réels de la carte)
local MapGeo = require(Shared:WaitForChild("MapGeo"))
local UpgradeMod = require(Shared:WaitForChild("Upgrade")).new(Config, Easing)
local Remotes = ReplicatedStorage:WaitForChild("Remotes")
local RAction = Remotes:WaitForChild("Action")

local BIND_NAME = "ChipeCine"
local director = Cinema.director()
local plans = {} -- id -> { seq, resolved = { CFrame par plan }, startedAt }
local activeId = nil
local saved = nil -- caméra du joueur avant la cinématique
local bound = false
local state = nil
local lastCh = nil
local failed = {}
local tryTour = nil -- lot 24 : visite guidée (définie plus bas, après le suivi du danger)
local tourApi = {} -- retour Studio : { start, ctx } renseignés plus bas (chemin de test Studio ChipeTestIntro)

---------------------------------------------------------------- Interface : barres de cinéma, légende, bouton Passer
local gui = Instance.new("ScreenGui")
gui.Name = "ChipeCine"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 60
gui.Enabled = false
gui.Parent = player:WaitForChild("PlayerGui")

local function bar(anchorY, height)
	local f = Instance.new("Frame")
	f.AnchorPoint = Vector2.new(0, anchorY)
	f.Position = UDim2.fromScale(0, anchorY)
	f.Size = UDim2.fromScale(1, height)
	f.BackgroundColor3 = Color3.new(0, 0, 0)
	f.BackgroundTransparency = 0.1
	f.BorderSizePixel = 0
	f.Parent = gui
	return f
end
local topBar, bottomBar = bar(0, 0.09), bar(1, 0.2)
do -- lot 24 : bandeau haut d'au moins 60 px (boutons Passer de 44 px lisibles et touchables sur téléphone), bandeau bas d'au moins 72 px (sous-titres)
	local c1 = Instance.new("UISizeConstraint")
	c1.MinSize = Vector2.new(0, 60)
	c1.Parent = topBar
	local c2 = Instance.new("UISizeConstraint")
	c2.MinSize = Vector2.new(0, 72)
	c2.Parent = bottomBar
end

local caption = Instance.new("TextLabel")
caption.BackgroundTransparency = 1
caption.Size = UDim2.new(0.84, 0, 0.62, 0)
caption.AnchorPoint = Vector2.new(0.5, 0.5)
caption.Position = UDim2.fromScale(0.5, 0.6)
caption.Font = Enum.Font.GothamBold
caption.TextColor3 = Color3.fromRGB(255, 244, 220)
caption.TextStrokeTransparency = 0.5
caption.TextWrapped = true
caption.TextScaled = true
caption.Text = ""
caption.Parent = bottomBar
local limit = Instance.new("UITextSizeConstraint")
limit.MaxTextSize = 28
limit.MinTextSize = 12
limit.Parent = caption

-- Refonte du début de jeu : l'en-tête (« Visite des lieux : … 2/5 ») est dans le bandeau BAS, au-dessus du sous-titre : en haut à gauche il passait sous les
-- boutons du menu Roblox et débordait sur « Tout passer » sur téléphone. Taille réduite seule si le texte est long (jamais de débordement).
local header = Instance.new("TextLabel")
header.BackgroundTransparency = 1
header.AnchorPoint = Vector2.new(0.5, 0)
header.Position = UDim2.new(0.5, 0, 0, 4)
header.Size = UDim2.new(0.84, 0, 0.26, 0)
header.Font = Enum.Font.GothamBold
header.TextSize = 16
header.TextScaled = true
header.TextColor3 = Color3.fromRGB(255, 214, 120)
header.Text = ""
header.Parent = bottomBar
do
	local hl = Instance.new("UITextSizeConstraint")
	hl.MaxTextSize = 16
	hl.MinTextSize = 11
	hl.Parent = header
end

local function button(text, xOffset, width)
	local b = Instance.new("TextButton")
	b.AnchorPoint = Vector2.new(1, 0.5)
	b.Position = UDim2.new(1, xOffset, 0.5, 0)
	b.Size = UDim2.fromOffset(width, 44) -- lot 24 : cible tactile >= 44 px
	b.BackgroundColor3 = Color3.fromRGB(255, 210, 63)
	b.TextColor3 = Color3.fromRGB(43, 34, 0)
	b.Font = Enum.Font.GothamBold
	b.TextSize = 15
	b.Text = text
	b.Parent = topBar
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, 10)
	c.Parent = b
	return b
end
local skipBtn = button("Passer ▶", -12, 120)
local skipAllBtn = button("Tout passer", -142, 130)
skipAllBtn.BackgroundColor3 = Color3.fromRGB(75, 91, 81)
skipAllBtn.TextColor3 = Color3.fromRGB(244, 255, 246)

-- Carton de titre au centre (cinématiques à titre : « 🏰 Le Château », « ✦ SECRET ✦ »), jamais cliquable.
local titleCard = Instance.new("TextLabel")
titleCard.BackgroundTransparency = 1
titleCard.AnchorPoint = Vector2.new(0.5, 0.5)
titleCard.Position = UDim2.fromScale(0.5, 0.42)
titleCard.Size = UDim2.fromScale(0.8, 0.14)
titleCard.Font = Enum.Font.GothamBlack
titleCard.TextScaled = true
titleCard.TextColor3 = Color3.fromRGB(255, 244, 220)
titleCard.TextStrokeTransparency = 0.3
titleCard.TextTransparency = 1
titleCard.Text = ""
titleCard.Active = false
titleCard.Parent = gui
local titleLimit = Instance.new("UITextSizeConstraint")
titleLimit.MaxTextSize = 54
titleLimit.MinTextSize = 18
titleLimit.Parent = titleCard

local TITLES = { intro = "🎬 Il était une fois…", tutorial = "🎓 Comment jouer", firstZone = "🔓 Nouveau domaine", firstRare = "✨ Pet rare !", tour = "Visite des lieux" } -- (en-tête du bandeau bas)

-- Lot 24 : fondu au noir entre deux prises éloignées (prises `fade = true` de la visite), jamais cliquable.
local fadeFrame = Instance.new("Frame")
fadeFrame.Size = UDim2.fromScale(1, 1)
fadeFrame.BackgroundColor3 = Color3.new(0, 0, 0)
fadeFrame.BackgroundTransparency = 1
fadeFrame.BorderSizePixel = 0
fadeFrame.Active = false
fadeFrame.ZIndex = 0
fadeFrame.Parent = gui

---------------------------------------------------------------- Caméra : toujours restituée
local function takeCamera()
	local cam = workspace.CurrentCamera
	if cam and not saved then
		saved = { cameraType = cam.CameraType, subject = cam.CameraSubject, fov = cam.FieldOfView }
		cam.CameraType = Enum.CameraType.Scriptable
	end
end

local function giveCameraBack()
	local cam = workspace.CurrentCamera
	if cam and saved then
		cam.CameraType = (saved.cameraType == Enum.CameraType.Scriptable) and Enum.CameraType.Custom or saved.cameraType
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		cam.CameraSubject = hum or saved.subject
		if type(saved.fov) == "number" then
			cam.FieldOfView = saved.fov -- le champ de vision d'une cinématique n'est jamais gardé
		end
	end
	saved = nil
end

local function exitCinematic()
	if bound then
		bound = false
		pcall(function()
			RunService:UnbindFromRenderStep(BIND_NAME)
		end)
	end
	pcall(giveCameraBack)
	gui.Enabled = false
	fadeFrame.BackgroundTransparency = 1
	activeId = nil
	plans = {}
	player:SetAttribute("CineActive", nil) -- lot 24 : le HUD (carte d'objectif, infobulles) réapparaît : la visite s'enchaîne sur le tutoriel
end

-- Sortie de secours : quoi qu'il arrive, tout s'arrête et la caméra revient au joueur. Rien n'est considéré comme vu.
local function emergency(reason)
	director.abort()
	exitCinematic()
	if reason then
		warn("[Cinematics] arrêt : " .. tostring(reason))
	end
end

local function markSeen(id)
	pcall(function()
		RAction:FireServer("cineSeen", id)
	end)
end

---------------------------------------------------------------- Ancres de caméra
local function plotCFrame()
	local attr = player:GetAttribute("PlotCF")
	if typeof(attr) == "CFrame" then
		return attr
	end
	local spawn = player.RespawnLocation
	if spawn and spawn:IsA("BasePart") then
		return spawn.CFrame * CFrame.new(0, -1.2, 20) -- le spawn est à (0, 1.2, -20) dans le repère de la base
	end
	return nil
end

local function rivalCF(i)
	local x, z = Config.rivalCenter(i)
	return CFrame.new(x, Config.rivalHeight(i), z)
end

local anchors = {
	arena = function()
		return CFrame.new(0, 0, 0)
	end,
	abs = function() -- lot 24 : prises en coordonnées monde (TourPlan)
		return CFrame.new(0, 0, 0)
	end,
	hen = function()
		local m = CollectionService:GetTagged("Hen")[1]
		local body = m and m.PrimaryPart
		return body and CFrame.new(body.Position.X, 0, body.Position.Z) or nil
	end,
	rival1 = function()
		return rivalCF(1)
	end,
	rival2 = function()
		return rivalCF(2)
	end,
	rival3 = function()
		return rivalCF(3)
	end,
	base = plotCFrame,
	world = function(ctx)
		return ctx and ctx.cf or nil
	end,
	castle = function()
		local x, z = Castle.toWorld(1, 0, 0)
		return CFrame.new(x, 0, z)
	end,
	castle_chest = function()
		local x, z = Castle.toWorld(Castle.ROOMS, 0, Castle.ROOM_LENGTH - 5)
		return CFrame.new(x, 0, z)
	end,
	pad = function(ctx)
		local pc = plotCFrame()
		if not pc or not ctx or not ctx.slot then
			return nil
		end
		local lx, lz = Config.padLocal(ctx.slot)
		return pc * CFrame.new(lx, 1.4, lz)
	end,
}

local function toWorld(acf, v)
	return acf:PointToWorldSpace(Vector3.new(v[1], v[2], v[3]))
end

---------------------------------------------------------------- Mise en scène
local function sparkleAt(position)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.Transparency = 1
	p.Size = Vector3.new(1, 1, 1)
	p.Position = position
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(Color3.fromRGB(255, 232, 150), Color3.fromRGB(255, 255, 255))
	e.Rate = 0
	e.Lifetime = NumberRange.new(1, 2)
	e.Speed = NumberRange.new(6, 18)
	e.SpreadAngle = Vector2.new(180, 180)
	e.LightEmission = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.4), NumberSequenceKeypoint.new(1, 0) })
	e.Parent = p
	p.Parent = workspace
	e:Emit(50)
	Debris:AddItem(p, 3)
end

-- Texte sûr : un plan peut n'avoir qu'un titre (ex. « Bienvenue ! » du kit) ; affecter nil à .Text lève une erreur côté client.
local function safeText(v)
	if type(v) == "string" then
		return v
	elseif type(v) == "number" then
		return tostring(v)
	end
	return ""
end

local function onShot(id, index)
	local plan = plans[id]
	local shot = plan and plan.seq and plan.seq.shots[index]
	if not shot then
		return
	end
	caption.Text = safeText(shot.text)
	caption.TextTransparency = 1
	TweenService:Create(caption, TweenInfo.new(0.3), { TextTransparency = 0 }):Play()
	header.Text = safeText(TITLES[id] or ZoneIntro.title(id) or "🎬") .. (type(shot.place) == "string" and (" : " .. shot.place) or "") .. "   " .. index .. "/" .. #plan.seq.shots
	if shot.fade and index > 1 then -- lot 24 : changement de lieu adouci (noir bref puis retour)
		fadeFrame.BackgroundTransparency = 0
		TweenService:Create(fadeFrame, TweenInfo.new(0.45, Enum.EasingStyle.Quad), { BackgroundTransparency = 1 }):Play()
	end
	if type(shot.title) == "string" and shot.title ~= "" then
		titleCard.Text = shot.title
		titleCard.TextTransparency = 1
		TweenService:Create(titleCard, TweenInfo.new(0.35, Enum.EasingStyle.Back), { TextTransparency = 0 }):Play()
		task.delay(math.max(0.8, (tonumber(shot.dur) or 2) - 0.5), function()
			TweenService:Create(titleCard, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
		end)
	end
	if shot.fx == "sparkle" or shot.fx == "sparks" or shot.fx == "crack" or shot.fx == "flash" then
		pcall(sparkleAt, toWorld(plan.resolved[index], shot.look) + Vector3.new(0, 2, 0))
	end
end

local function step()
	local now = os.clock()
	local cur = director.current
	local curPlan = cur and plans[cur.id]
	local tnow = now
	if curPlan and curPlan.kit then
		tnow = curPlan.requestedAt + Kit.virtualElapsed(curPlan.def, now - curPlan.requestedAt) -- le ralenti fait avancer le temps des prises plus lentement
	end
	local id, ev = director.update(tnow)
	if not id then
		exitCinematic()
		return
	end
	if not ev then
		return
	end
	if ev.finished then
		markSeen(id)
		if not director.current then
			exitCinematic()
		end
		return
	end
	local plan = plans[id]
	if not plan then
		return emergency("plan inconnu : " .. tostring(id))
	end
	if activeId ~= id then
		activeId = id
		plan.startedAt = now
	end
	if now - plan.startedAt > (plan.kit and Kit.realTotal(plan.def) or plan.seq.total) + Config.Cinematics.watchdog then
		return emergency("délai de sécurité dépassé")
	end
	if ev.shotChanged then
		onShot(id, ev.shot)
	end
	local cam = workspace.CurrentCamera
	local acf = plan.resolved[ev.shot]
	if plan.kit then
		local shot = plan.seq.shots[ev.shot]
		local kpos, klook, kfov = Kit.cameraAt(shot, ev.progress)
		local off = Kit.shakeOffset(shot, ev.progress, now)
		cam.CFrame = CFrame.lookAt(toWorld(acf, kpos) + Vector3.new(off[1], off[2], off[3]), toWorld(acf, klook))
		cam.FieldOfView = kfov
	else
		local pos, look = Cinema.cameraAt(plan.seq.shots[ev.shot], ev.progress)
		cam.CFrame = CFrame.lookAt(toWorld(acf, pos), toWorld(acf, look))
	end
	skipAllBtn.Visible = #director.queue > 0
end

local function safeStep()
	local ok, err = pcall(step)
	if not ok then
		local id = activeId
		if id then
			failed[id] = true
		end
		emergency(err)
	end
end

local function enter()
	player:SetAttribute("CineActive", true) -- lot 24 : attribut LOCAL (jamais lu par le serveur) : masque la carte d'objectif et les infobulles
	gui.Enabled = true
	skipAllBtn.Visible = false
	takeCamera()
	if not bound then
		bound = true
		RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Camera.Value + 1, safeStep)
	end
end

---------------------------------------------------------------- Lancer, passer
local function warnOnce(name, err)
	warn("[Cinematics] « " .. name .. " » désactivée pour cette session après une erreur : " .. tostring(err))
	emergency()
end

-- Retourne true si la cinématique a démarré ou été mise en file. Ne lève jamais d'erreur.
local function begin(id, def, ctx, chain, kit)
	local zone = ZoneIntro.isId(id) -- mission vol/gardiens : les cinématiques de zone ont leur propre interrupteur (ZoneIntro.enabled)
	local function gate()
		if zone then
			return Config.Cinematics.enabled == true and ZoneIntro.enabled == true
		end
		if kit then
			return Config.Cinematics.enabled == true
		end
		return Config.cineEnabled(id)
	end
	if failed[id] or not gate() then
		return false
	end
	if kit then
		local built = Kit.build(def) -- 8 secondes réelles au plus, prises validées
		if not built then
			return false
		end
		def = built
	end
	local ok, seq = pcall(Cinema.sequence, def)
	if not ok or not seq then
		return false
	end
	local resolved = {}
	for i, shot in ipairs(seq.shots) do
		local f = anchors[shot.anchor]
		local okAnchor, cf = pcall(function()
			return f and f(ctx)
		end)
		if not (okAnchor and cf) then
			return false -- ancre pas encore prête (monde non chargé) : pas de cinématique plutôt qu'un plan cassé
		end
		resolved[i] = cf
	end
	local started = false
	Easing.guard(function()
		return gate()
	end, failed, id, function()
		local result = director.request(id, seq, os.clock(), chain)
		if result == "refused" then
			return
		end
		plans[id] = { seq = seq, resolved = resolved, startedAt = nil, kit = kit == true, def = def, requestedAt = os.clock(), skipOnTap = def.skipOnTap == true }
		started = true
		if result == "playing" then
			enter()
		end
	end, warnOnce)
	return started
end

local function skipCurrent()
	local id = director.skip(os.clock())
	if id then
		markSeen(id)
		if id == "base_niveau" then -- passer la caméra de la montée de niveau passe aussi l'animation de la maison (le serveur remet la maison en place seul)
			local ev = game:GetService("ReplicatedStorage"):FindFirstChild("SkipBaseUpgrade")
			if ev then
				ev:Fire()
			end
		end
	end
	if not director.current then
		exitCinematic()
	end
end

local function skipEverything()
	for _, id in ipairs(director.skipAll()) do
		markSeen(id)
	end
	exitCinematic()
end

skipBtn.Activated:Connect(skipCurrent)
skipAllBtn.Activated:Connect(skipEverything)
UserInputService.InputBegan:Connect(function(input, processed)
	if processed or not director.isActive() then
		return
	end
	-- une cinématique d'éclosion se passe d'un simple tap dans le monde (un tap sur l'interface, par exemple l'inventaire, ne la passe pas et ne la bloque pas)
	local cp = director.current and plans[director.current.id]
	-- Refonte du début de jeu : une cinématique « skipOnTap » (visite des lieux, éclosions, montée de niveau) se passe aussi avec N'IMPORTE QUELLE touche du clavier
	-- ou bouton de manette (pas le stick) : un joueur qui veut bouger n'a pas à chercher le bouton « Passer ».
	local pad = input.UserInputType == Enum.UserInputType.Gamepad1 and string.sub(input.KeyCode.Name, 1, 6) == "Button"
	if cp and cp.skipOnTap and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.Keyboard or pad) then
		skipCurrent()
		return
	end
	if input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.ButtonB then
		skipCurrent()
	end
end)

---------------------------------------------------------------- Abandon : le joueur est attaqué ou meurt
Remotes:WaitForChild("Notify").OnClientEvent:Connect(function(_msg, sfx)
	if (sfx == "caught" or sfx == "hurt") and director.isActive() then
		emergency() -- un gardien ou un voleur s'en prend à lui : retour immédiat au jeu
	end
end)
local function watchCharacter(char)
	local hum = char:WaitForChild("Humanoid", 10)
	if hum then
		hum.Died:Connect(function()
			emergency()
		end)
	end
end
player.CharacterAdded:Connect(watchCharacter)
if player.Character then
	task.spawn(watchCharacter, player.Character)
end

---------------------------------------------------------------- Déclencheurs (moments clés uniquement)
-- Premier lancement : intro puis mini tutoriel (le tutoriel est mis en file derrière l'intro). Nouveaux joueurs seulement.
local function onFirstState()
	local t0 = os.clock()
	while os.clock() - t0 < 20 and not (player.Character and player.Character:FindFirstChild("HumanoidRootPart") and plotCFrame()) do
		task.wait(0.25)
	end
	task.wait(1.5) -- laisse le jeu s'afficher
	-- Retour Studio (« il n'y a plus le tuto de base ni l'animation de départ ») : la visite et le tutoriel ne se jouent d'eux-mêmes que sur un profil NEUF
	-- (0 chapitre, 0 éclosion, visite jamais vue). Un profil Studio qui a déjà joué ne les revoit pas : menu Plus « Revoir la visite des lieux » /
	-- « Rejouer le tutoriel », ou, EN STUDIO SEULEMENT, l'attribut booléen ChipeTestIntro = true sur Workspace : visite rejouée à chaque arrivée puis tutoriel relancé.
	if RunService:IsStudio() and workspace:GetAttribute("ChipeTestIntro") == true then
		if tourApi.start and TourPlan.canPlayNow(tourApi.ctx()) and tourApi.start() then
			local t1 = os.clock()
			while director.isActive() and os.clock() - t1 < 30 do
				task.wait(0.25)
			end
		end
		pcall(function()
			RAction:FireServer("onbReplay") -- le serveur ne relance que si le tutoriel est terminé ou passé
		end)
		return
	end
	if not state or state.story.ch ~= 0 or state.hatched ~= 0 then
		return
	end
	-- lot 24 : la VISITE GUIDÉE (5 lieux, 14 s) remplace l'intro conte à la toute première arrivée (une seule cinématique, puis le tutoriel en 5 étapes) ;
	-- si le joueur est occupé (combat, château, danger), elle est retentée quelques fois puis remise à la prochaine connexion (jamais marquée vue sans avoir démarré).
	if tryTour and tryTour(true) then
		return
	end
	-- vague 1 (A4-01 / A3-B1) : l'intro ne se joue qu'à la TOUTE PREMIÈRE arrivée (mémorisée dès son démarrage, même si le joueur part avant la fin) ;
	-- le mini tutoriel caméra n'est plus enchaîné quand le guidage serveur (state.onb) est actif : une seule source de guidage à la fois
	-- (il reste rejouable depuis le menu Plus).
	local playIntro = Config.cineEnabled("intro") and not state.cine.intro
	local playTutorial = Config.cineEnabled("tutorial") and not state.cine.tutorial and type(state.onb) ~= "table"
	if playIntro then
		if begin("intro", Config.CINE.intro, {}, false) then
			markSeen("intro")
		end
		if playTutorial then
			begin("tutorial", Config.CINE.tutorial, {}, true)
		end
	elseif playTutorial then
		begin("tutorial", Config.CINE.tutorial, {}, false)
	end

end

Remotes:WaitForChild("State").OnClientEvent:Connect(function(snap)
	local first = state == nil
	state = snap
	if first then
		lastCh = snap.story.ch
		task.spawn(onFirstState)
		return
	end
	-- première zone débloquée : le chapitre vient d'atteindre le seuil d'un domaine
	if snap.story.ch > lastCh and not snap.cine.firstZone and snap.carry == 0 then
		for idx, zone in ipairs(Config.ZONES) do
			if zone.chapter > 0 and zone.chapter == snap.story.ch then
				begin("firstZone", Config.cineFirstZone(idx), {}, false)
			end
		end
	end
	lastCh = snap.story.ch
end)

-- Premier pet rare (même critère que les confettis) ; l'emplacement vient du serveur.
Remotes:WaitForChild("Hatch").OnClientEvent:Connect(function(info)
	if not state or state.cine.firstRare or state.carry > 0 then
		return
	end
	local def = Config.PETS[info.p]
	if not def or not (Config.tierAtLeast(def.tier, "rareCine") or info.m > 1 or (Config.sizeRank(info.s) or 0) >= 4) then
		return
	end
	begin("firstRare", Config.cineFirstRare(Config.petName(info.p, info.s, info.m), Config.TIERS[def.tier].name, "+" .. Config.fmt(info.inc) .. "/s."), { slot = info.slot }, false)
end)

---------------------------------------------------------------- Plans du CinematicKit : éclosions, château, alerte des gardiens
-- Suivi du danger : dernier coup reçu, dernière alerte de gardien (poursuite). Aucune cinématique à caméra si le joueur est en danger.
local lastHurtAt, lastAlertAt, alertShown, lastAlertFx, lastHatchCine = -100, -100, 0, nil, -100
local function dangerCtx(ignoreTrapRoom)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	local inRoom = false
	if root and not ignoreTrapRoom then
		inRoom = Castle.roomAt(root.Position.X, root.Position.Z) ~= nil
	end
	return {
		hp = player:GetAttribute("Hp"), maxHp = player:GetAttribute("MaxHp"), sinceHit = os.clock() - lastHurtAt,
		chased = os.clock() - lastAlertAt < 8, inTrapRoom = inRoom, dead = not (hum and hum.Health > 0),
	}
end

-- Alerte « ❗ » (gardien ou chevalier qui repère le joueur) : aucun mouvement de caméra ; un à-coup de champ de vision, un carton et un peu de tremblement.
local function alertPunch()
	if not Kit.canAlert(dangerCtx(true), os.clock(), lastAlertFx, alertShown) then
		return
	end
	lastAlertFx = os.clock()
	alertShown += 1
	local A = CinematicKitMod.ALERT
	pcall(function()
		local cam = workspace.CurrentCamera
		local baseFov = cam.FieldOfView
		TweenService:Create(cam, TweenInfo.new(0.12, Enum.EasingStyle.Quad), { FieldOfView = baseFov - A.fovPunch }):Play()
		task.delay(0.12, function()
			TweenService:Create(cam, TweenInfo.new(A.seconds - 0.12, Enum.EasingStyle.Sine), { FieldOfView = baseFov }):Play()
		end)
		local label = Instance.new("TextLabel")
		label.BackgroundTransparency = 1
		label.AnchorPoint = Vector2.new(0.5, 0.5)
		label.Position = UDim2.fromScale(0.5, 0.3)
		label.Size = UDim2.fromOffset(120, 100)
		label.Font = Enum.Font.GothamBlack
		label.TextScaled = true
		label.TextColor3 = Color3.fromRGB(255, 80, 70)
		label.TextStrokeTransparency = 0.2
		label.Text = (type(A.title) == "string" and A.title) or "❗"
		label.Active = false
		local g = Instance.new("ScreenGui")
		g.Name = "ChipeAlert"
		g.ResetOnSpawn = false
		g.DisplayOrder = 55
		label.Parent = g
		g.Parent = player:WaitForChild("PlayerGui")
		TweenService:Create(label, TweenInfo.new(A.seconds, Enum.EasingStyle.Quint), { TextTransparency = 1, Size = UDim2.fromOffset(180, 150) }):Play()
		Debris:AddItem(g, A.seconds + 0.2)
		local hum = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if hum then -- tremblement léger (décalage de caméra du personnage), remis à zéro quoi qu'il arrive
			task.spawn(function()
				local t0 = os.clock()
				while os.clock() - t0 < A.seconds and hum.Parent do
					local k = (1 - (os.clock() - t0) / A.seconds) * A.shake * 0.25
					hum.CameraOffset = Vector3.new(math.sin(os.clock() * 60) * k, math.cos(os.clock() * 53) * k, 0)
					task.wait()
				end
				hum.CameraOffset = Vector3.zero
			end)
		end
	end)
end

Remotes:WaitForChild("Notify").OnClientEvent:Connect(function(msg, sfx)
	if sfx == "hurt" or sfx == "caught" then
		lastHurtAt = os.clock()
	elseif sfx == "growl" or sfx == "bark" then
		lastAlertAt = os.clock()
		alertPunch()
	elseif sfx == "fanfare" and Config.cineEnabled("chateau") and Kit.canPlay(dangerCtx(true)) then
		begin("chateau_victoire", CinematicKitMod.PLANS.chateau_victoire, {}, false, true)
	elseif sfx == "event" and type(msg) == "string" and msg:find("Le Château", 1, true) and Config.cineEnabled("chateau") and Kit.canPlay(dangerCtx()) then
		begin("chateau_entree", CinematicKitMod.PLANS.chateau_entree, {}, false, true)
	end
end)

-- Éclosion : commun et rare sans cinématique ; épique court ; légendaire, mythique, cosmique et secret complets ; au plus une toutes les 20 s.
Remotes:WaitForChild("Hatch").OnClientEvent:Connect(function(info)
	local def = Config.PETS[info.p]
	if Config.HATCH_FX and Config.HATCH_FX.Enabled and Config.HATCH_FX.replaceCine then -- lot 10 : l'écran d'éclosion HatchFx remplace ce plan (zoom géré par HatchFx)
		return
	end
	if not def or not Config.cineEnabled("eclosion") or os.clock() - lastHatchCine < 20 or director.isActive() then
		return
	end
	local plan = CinematicKitMod.hatchPlan(def.tier, Config.tierAtLeast(def.tier, "fullCine"))
	if not plan or not Kit.canPlay(dangerCtx()) then
		return
	end
	if begin(plan.id .. "_" .. tostring(def.tier), plan, { slot = info.slot }, false, true) then
		lastHatchCine = os.clock()
	end
end)

-- Montée de niveau de la base : plan court en orbite autour de la base (jamais en danger ; le premier niveau reçu à la connexion ne déclenche rien).
do
	local lastLevel = nil
	local function onLevel()
		local lv = player:GetAttribute("BaseLevel")
		if type(lv) ~= "number" then
			return
		end
		local previous = lastLevel
		lastLevel = lv
		-- caméra large : propriétaire seul (cet attribut est celui du joueur local), sans œuf porté, pas poursuivi, pas de cinématique en cours
		local dctx = dangerCtx()
		if previous and lv > previous and Config.cineEnabled("base") and UpgradeMod.canFrame(true, player:GetAttribute("Carry"), dctx.chased, dctx.dead, director.isActive()) and Kit.canPlay(dctx) then
			begin("base_niveau", CinematicKitMod.PLANS.base_niveau, {}, false, true)
		end
	end
	player:GetAttributeChangedSignal("BaseLevel"):Connect(onLevel)
	onLevel()
end

-- Mission vol/gardiens : cinématique de PREMIÈRE ENTRÉE dans chaque zone (ZoneIntro), une fois par joueur (d.cine, mémorisé dès le début : un départ
-- en cours de route ne la rejoue pas), seulement au calme (ni œuf porté, ni poursuite, ni coup récent, ni autre cinématique). Vérifié 2 fois par seconde.
task.spawn(function()
	local lastZoneAt, playedNow = -1000, {}
	while true do
		task.wait(0.5)
		local ok, err = pcall(function()
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
			if not (state and root) or director.isActive() then
				return
			end
			local p = root.Position
			local hc, hb = workspace:GetAttribute("HallCenter"), workspace:GetAttribute("HallBox")
			local inHall = typeof(hc) == "Vector3" and typeof(hb) == "Vector3" and math.abs(p.X - hc.X) <= hb.X / 2 + 4 and math.abs(p.Z - hc.Z) <= hb.Z / 2 + 4 and math.abs(p.Y - hc.Y) <= hb.Y + 20
			local key = ZoneIntro.zoneAt(Config, p.X, p.Z, inHall)
			if not key then
				return
			end
			local dctx = dangerCtx(true)
			local seen = {}
			for k, v in pairs(state.cine or {}) do
				seen[k] = v
			end
			for k in pairs(playedNow) do
				seen[k] = true
			end
			if not ZoneIntro.shouldPlay(key, { seen = seen, carrying = (state.carry or 0) > 0, chased = dctx.chased, hurtRecently = dctx.sinceHit < 6, busy = dctx.dead, lastAt = lastZoneAt, now = os.clock() }) then
				return
			end
			local def = ZoneIntro.def(key)
			local cx, cy, cz = ZoneIntro.center(Config, key, p.X, p.Z, inHall and { x = hc.X, y = hc.Y, z = hc.Z } or nil)
			if def and cx and begin(def.id, def, { cf = CFrame.new(cx, cy, cz) }, false) then
				playedNow[def.id] = true
				lastZoneAt = os.clock()
				markSeen(def.id)
			end
		end)
		if not ok then
			warn("[Cinematics] zones : " .. tostring(err))
		end
	end
end)

---------------------------------------------------------------- Lot 24 : VISITE GUIDÉE (5 lieux, 14 s, passable d'un appui : cinématique de départ, P4-4)
-- Plan pur TourPlan (repères réels : Config.Map2, Config.TERR, Config.CAROUSEL, MapGeo, base du joueur ; repli si un repère manque). Lecture par le même
-- directeur que les autres cinématiques : skippable (bouton 44 px, toucher, Entrée, manette B), caméra rendue quoi qu'il arrive (fin, passage, erreur,
-- délai de sécurité, mort, attaque, combat, château). Mémorisée côté serveur (d.cine.tour, liste blanche Config.CINE_IDS, profil assaini par Data)
-- DÈS SON DÉMARRAGE : un départ en cours de route ne la rejoue pas ; rejouable depuis le menu Plus.
local battle = { active = false, at = -100 }
task.spawn(function()
	local rb = Remotes:WaitForChild("Battle", 30)
	if not rb then
		return
	end
	rb.OnClientEvent:Connect(function(msg)
		local k = type(msg) == "table" and msg.k or nil
		if k == "start" or k == "turn" or k == "pick" or k == "picked" then
			battle.active, battle.at = true, os.clock()
			if director.current and director.current.id == TourPlan.ID then
				emergency("combat") -- un combat démarre : la visite s'arrête, la caméra revient au joueur
			end
		elseif k == "end" then
			battle.active, battle.at = false, os.clock()
		end
	end)
end)

local function tourCtx()
	local d = dangerCtx(true)
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local castle = false
	if root then
		local okZone, zone = pcall(Config.lightingZoneAt, root.Position.X, root.Position.Z)
		castle = (okZone and zone == "castle") or Castle.roomAt(root.Position.X, root.Position.Z) ~= nil
	end
	local carry = player:GetAttribute("Carry")
	return {
		enabled = Config.cineEnabled("tour"),
		battle = battle.active and os.clock() - battle.at < 90,
		castle = castle,
		carrying = (type(carry) == "number" and carry > 0) or (state ~= nil and type(state.carry) == "number" and state.carry > 0),
		chased = d.chased,
		dead = d.dead,
		busy = director.isActive(),
	}
end

-- Base du joueur (PlotCF : centre et façade) pour le plan ; nil = repli du plan (première base de la carte).
local function tourBase()
	local cf = plotCFrame()
	if not cf then
		return nil
	end
	local look = cf.LookVector
	return { x = cf.Position.X, y = cf.Position.Y, z = cf.Position.Z, fx = look.X, fz = look.Z }
end

local function startTour()
	local okPlan, plan = pcall(function()
		return TourPlan.build(Config, MapGeo.new(Config), tourBase())
	end)
	if not okPlan or not TourPlan.check(plan) then
		warn("[Cinematics] visite : plan invalide (" .. tostring(plan) .. ")")
		return false
	end
	return begin(TourPlan.ID, plan, {}, false)
end

tourApi.start, tourApi.ctx = startTour, tourCtx

-- Première arrivée : true si la visite a démarré OU est remise à plus tard dans cette session (le joueur est occupé) ; false = pas de visite (intro classique).
tryTour = function(auto)
	if not auto then
		return false
	end
	local okPlay, why = TourPlan.shouldAutoPlay(state, tourCtx())
	if okPlay then
		if startTour() then
			markSeen(TourPlan.ID)
			task.delay(0.2, markSeen, "intro") -- l'intro conte n'est pas jouée en plus (une seule cinématique de départ) ; elle reste dans le menu Plus.
			-- Décalée : le serveur jette une même action répétée à moins de 0,08 s (anti-rafale par action).
			return true
		end
		return false
	end
	if why == "combat" or why == "château" or why == "danger" or why == "occupé" then
		task.spawn(function()
			for _ = 1, 45 do
				task.wait(2)
				local again, reason = TourPlan.shouldAutoPlay(state, tourCtx())
				if again then
					if startTour() then
						markSeen(TourPlan.ID)
						task.delay(0.2, markSeen, "intro")
					end
					return
				end
				if not (reason == "combat" or reason == "château" or reason == "danger" or reason == "occupé") then
					return
				end
			end
		end)
		return true
	end
	return false
end

-- Pendant la visite : entrée au château ou combat = arrêt immédiat (caméra rendue).
task.spawn(function()
	while true do
		task.wait(0.5)
		if director.current and director.current.id == TourPlan.ID then
			local c = tourCtx()
			if c.castle or c.battle or c.dead then
				emergency("visite interrompue")
			end
		end
	end
end)

-- Message bref quand la visite est demandée depuis le menu alors que le joueur est occupé (aucune cinématique imposée en plein danger).
local notice = Instance.new("TextLabel")
notice.Name = "TourNotice"
notice.AnchorPoint = Vector2.new(0.5, 0)
notice.Position = UDim2.new(0.5, 0, 0, 70)
notice.Size = UDim2.fromOffset(320, 44)
notice.BackgroundColor3 = Color3.fromRGB(32, 30, 48)
notice.BackgroundTransparency = 0.1
notice.TextColor3 = Color3.fromRGB(255, 244, 220)
notice.Font = Enum.Font.GothamBold
notice.TextSize = 15
notice.TextWrapped = true
notice.Visible = false
notice.Active = false
notice.Text = ""
do
	local ng = Instance.new("ScreenGui")
	ng.Name = "ChipeCineNotice"
	ng.ResetOnSpawn = false
	ng.DisplayOrder = 61
	ng.Parent = player:WaitForChild("PlayerGui")
	notice.Parent = ng
	local nc = Instance.new("UICorner")
	nc.CornerRadius = UDim.new(0, 10)
	nc.Parent = notice
end
local function showNotice(text)
	text = (type(text) == "string" and text) or ""
	notice.Text = text
	notice.Visible = true
	task.delay(3, function()
		if notice.Text == text then
			notice.Visible = false
		end
	end)
end

-- Revoir (menu Plus) : événement local déclenché par l'interface.
local replay = Instance.new("BindableEvent")
replay.Name = "ReplayCinematic"
replay.Parent = ReplicatedStorage
replay.Event:Connect(function(kind)
	if not Config.Cinematics.replay then
		return
	end
	if kind == "intro" then
		if begin("intro", Config.CINE.intro, {}, false) then
			begin("tutorial", Config.CINE.tutorial, {}, true)
		end
	elseif kind == "tutorial" then
		begin("tutorial", Config.CINE.tutorial, {}, false)
	elseif kind == TourPlan.ID then -- lot 24 : revoir la visite des lieux (mêmes garde-fous : jamais en combat, au château ou en danger)
		local okNow = TourPlan.canPlayNow(tourCtx())
		if not okNow then
			showNotice("La visite sera possible hors combat, hors château et sans danger.")
		elseif not startTour() then
			showNotice("La visite n'est pas disponible pour l'instant.")
		end
	end
end)
