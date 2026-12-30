-- RaceScenery : décor LOCAL des courses (portillon animé et arche de chrono au départ, ligne d'arrivée avec bannière, tableau des
-- records) et podium 3D après une course ou un concours de freestyle. NON testé en Studio.
-- État piloté par le serveur : RaceState (lobby -> countdown { goAt } -> running ; event finish) et RaceResult / FreestyleState.ended.
-- Positions : Shared/SceneLayout (pur, testé). Aucune collision, aucune réplication, aucune autorité : l'ouverture du portillon est
-- cosmétique (le départ réel, les chronos et les faux départs sont jugés par le serveur).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = ReplicatedStorage:WaitForChild("Config")
local Locale = require(Config.Locale)
local LocaleUI = require(Config.LocaleUI)
local Tracks = require(Config.Tracks)
local PerfBudget = require(Config:WaitForChild("PerfBudget"))
local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Client"))
local Names = Remotes.Names
local Scene = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SceneLayout"))
local TrackKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TrackKit"))
local TrackPrep = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("TrackPrep")) :: any
local Feed = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("CompetitionFeedModel"))
local RaceModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("RaceModel"))
local Text = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("Text"))

Locale.merge(LocaleUI)

local player = Players.LocalPlayer

-- Animations de scène (clips race_*, finish_celebrate, podium_*) par Anim/AnimActor : cosmétique, local, facultatif.
local AnimActor: any = nil
task.spawn(function()
	local anim = script.Parent.Parent:WaitForChild("Anim", 10)
	local mod = anim and anim:WaitForChild("AnimActor", 10)
	if mod then
		local ok, m = pcall(require, mod)
		if ok then
			AnimActor = m
		end
	end
end)
local function scene(state: string, seconds: number)
	if AnimActor then
		AnimActor.pin(state, seconds)
	end
end
local text = Text.new(Locale)
local language = text:pickLanguage(nil, player.LocaleId)
local function t(key: string, params: { [string]: any }?): string
	return text:t(key, language, params)
end
local function serverNow(): number
	return Workspace:GetServerTimeNow()
end

local PANEL_DISTANCE = 260 -- studs : au-delà, un panneau n'est plus lisible, son texte n'est plus dessiné
local BUILD_RADIUS, DROP_RADIUS, MAX_BUILT = 400, 600, 3
local WHITE, GOLD = Color3.fromRGB(255, 255, 255), Color3.fromRGB(255, 214, 102)
local DARK, RED = Color3.fromRGB(28, 36, 50), Color3.fromRGB(200, 40, 40)
local FONT = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Bold)

local function part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = true, false, false, false, false
	p.Parent = parent
	return p
end

local function v3(p: any, y: number?): Vector3
	return Vector3.new(p.x, y or p.y, p.z)
end

local function panel(p: Part, face: Enum.NormalId, ppu: number): (TextLabel, SurfaceGui)
	local sg = Instance.new("SurfaceGui")
	sg.Face = face
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = ppu
	sg.LightInfluence = 0
	sg.MaxDistance = PANEL_DISTANCE
	sg.Parent = p
	local l = Instance.new("TextLabel")
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = 1
	l.FontFace = FONT
	l.TextScaled = true
	l.TextColor3 = WHITE
	l.Text = ""
	l.Parent = sg
	return l, sg
end

----------------------------------------------------------------------------------------------------
-- Pistes : portillon, arche + compteur, arrivée, tableau des records (construits à proximité seulement)
----------------------------------------------------------------------------------------------------
type Built = { folder: Folder, barrier: Part, closedPos: Vector3, openPos: Vector3, counter: TextLabel, board: TextLabel, startPos: Vector3, trackId: string, open: boolean }
local built: { [string]: Built } = {}
local nameCache: { [string]: string } = {}

local function nameOf(key: string): string
	local p = Players:GetPlayerByUserId(tonumber(key) or -1)
	if p then
		return p.DisplayName
	end
	if nameCache[key] then
		return nameCache[key]
	end
	nameCache[key] = "…"
	task.spawn(function()
		local ok, n = pcall(Players.GetNameFromUserIdAsync, Players, tonumber(key) or 0)
		nameCache[key] = if ok and type(n) == "string" then n else "?"
	end)
	return nameCache[key]
end

local function buildTrack(track: any): Built?
	local ok, prep = pcall(TrackKit.prepare, track)
	if not ok then
		return nil
	end
	local c0, c1 = TrackKit.pointAt(prep, 0), TrackKit.pointAt(prep, prep.length)
	local startHw = (track.start and track.start.halfWidth) or 16
	local finishHw = (track.finish and track.finish.halfWidth) or 22
	local pisteHw = (track.bounds and track.bounds.pisteHalfWidth) or startHw
	-- orientation du départ = celle des emplacements des coureurs (RaceController.startSlots : vers le premier point à franchir)
	local firstCp = track.checkpoints and track.checkpoints[1]
	local target = if firstCp and type(firstCp.s) == "number" and firstCp.s < prep.length then TrackKit.pointAt(prep, firstCp.s) else c1
	local g = Scene.startGate({ x = c0.x, y = c0.y, z = c0.z }, target.x - c0.x, target.z - c0.z, startHw)
	local f = Scene.finishLine({ x = c1.x, y = c1.y, z = c1.z }, c1.tx, c1.tz, finishHw)
	local bd = Scene.recordBoard({ x = c0.x, y = c0.y, z = c0.z }, c0.tx, c0.tz, startHw, pisteHw)
	local folder = Instance.new("Folder")
	folder.Name = "RaceScenery_" .. track.id
	local G = Scene.Gate
	for i, p in g.posts do
		part(folder, "GatePost" .. i, Vector3.new(G.PostWidth, G.ArchHeight, G.PostWidth), CFrame.new(v3(p, p.y + G.ArchHeight / 2)), DARK, Enum.Material.Metal)
	end
	part(folder, "Arch", Vector3.new(g.width + 4, G.ArchThickness, 1.4), CFrame.lookAt(v3(g.arch), v3(g.arch) + Vector3.new(g.tangent.x, 0, g.tangent.z)), DARK, Enum.Material.Metal)
	local counterPart = part(
		folder,
		"Counter",
		Vector3.new(G.CounterSize[1], G.CounterSize[2], 0.2),
		CFrame.lookAt(v3(g.counter), v3(g.counter) - Vector3.new(g.tangent.x, 0, g.tangent.z)),
		Color3.fromRGB(10, 14, 22)
	)
	local counter = panel(counterPart, Enum.NormalId.Front, 30)
	counter.TextColor3 = GOLD
	counter.Text = "0.00"
	-- barrière rouge en travers de la piste (X = latéral) ; s'ouvre en montant
	local barrier = part(folder, "Barrier", Vector3.new(g.width, 0.5, 0.5), CFrame.lookAt(v3(g.barrierClosed), v3(g.barrierClosed) + Vector3.new(g.tangent.x, 0, g.tangent.z)), RED)
	-- arrivée : deux portiques, bannière avec texte, ligne au sol
	for i, p in f.posts do
		part(folder, "FinishPost" .. i, Vector3.new(G.PostWidth, G.ArchHeight, G.PostWidth), CFrame.new(v3(p, p.y + G.ArchHeight / 2)), DARK, Enum.Material.Metal)
	end
	local banner = part(folder, "FinishBanner", Vector3.new(f.width + 2, 3, 0.3), CFrame.lookAt(v3(f.banner), v3(f.banner) - Vector3.new(f.tangent.x, 0, f.tangent.z)), Color3.fromRGB(20, 20, 24))
	local bl = panel(banner, Enum.NormalId.Front, 24)
	bl.Text = "🏁 " .. t("ui.comp.finish_line.label") .. " 🏁"
	part(folder, "FinishLine", Vector3.new(f.width, 0.2, 2), CFrame.lookAt(v3(f.line), v3(f.line) + Vector3.new(f.tangent.x, 0, f.tangent.z)), WHITE, Enum.Material.Neon)
	-- tableau des records
	local board =
		part(folder, "RecordBoard", Vector3.new(bd.size[1], bd.size[2], 0.4), CFrame.lookAt(v3(bd.center), v3(bd.center) + Vector3.new(bd.facing.x, 0, bd.facing.z)), Color3.fromRGB(14, 20, 32))
	part(folder, "BoardLeg", Vector3.new(0.8, bd.center.y - c0.y, 0.8), CFrame.new(bd.center.x, c0.y + (bd.center.y - c0.y) / 2, bd.center.z), DARK, Enum.Material.Metal)
	local boardLabel = panel(board, Enum.NormalId.Front, 40)
	boardLabel.TextScaled = false
	boardLabel.TextSize = 22
	boardLabel.TextXAlignment = Enum.TextXAlignment.Left
	boardLabel.TextYAlignment = Enum.TextYAlignment.Top
	boardLabel.Text = t("ui.comp.board.label")
	folder.Parent = Workspace
	return {
		folder = folder,
		barrier = barrier,
		closedPos = v3(g.barrierClosed),
		openPos = v3(g.barrierOpen),
		counter = counter,
		board = boardLabel,
		startPos = v3(c0),
		trackId = track.id,
		open = false,
	}
end

local function setBarrier(b: Built, open: boolean)
	if b.open == open then
		return
	end
	b.open = open
	TweenService:Create(b.barrier, TweenInfo.new(if open then 0.6 else 0.3, Enum.EasingStyle.Quad), { Position = if open then b.openPos else b.closedPos }):Play()
end

-- Tableau : 5 meilleurs temps du classement global (cache 60 s, une requête à la fois, hors course)
local lastBoardFetch: { [string]: number } = {}
local boardFn = Remotes.get(Names.RequestRaceBoard) :: RemoteFunction
local function refreshBoard(b: Built)
	local now = os.clock()
	if lastBoardFetch[b.trackId] and now - lastBoardFetch[b.trackId] < 60 then
		return
	end
	lastBoardFetch[b.trackId] = now
	task.spawn(function()
		local ok, rows = pcall(function()
			return boardFn:InvokeServer(b.trackId, "classic", "all")
		end)
		if not ok or type(rows) ~= "table" or not b.folder.Parent then
			return
		end
		local lines = { t("ui.comp.board.label") }
		for i = 1, math.min(5, #rows) do
			local r = rows[i]
			if type(r) == "table" and type(r.key) == "string" and type(r.value) == "number" then
				table.insert(lines, string.format("%d. %s  %s", i, nameOf(r.key), Feed.formatTime(r.value)))
			end
		end
		b.board.Text = table.concat(lines, "\n")
	end)
end

----------------------------------------------------------------------------------------------------
-- Course en cours : état serveur -> portillon et compteur
----------------------------------------------------------------------------------------------------
local READY_MAX = 90 -- s : décompte le plus long (12 partants à 6 s d'écart en slalom), au-delà valeur ignorée
local current = nil -- course suivie (RaceModel.track) : un message d'une course quittée ne touche pas au décor de la suivante
local active = { trackId = nil :: string?, goAt = nil :: number?, finalTime = nil :: string? }

local function activeBuilt(): Built?
	return if active.trackId then built[active.trackId] else nil
end

local raceState = Remotes.get(Names.RaceState) :: RemoteEvent
raceState.OnClientEvent:Connect(function(state: any)
	local accepted
	current, accepted = RaceModel.track(current, state)
	if not accepted then
		return
	end
	if state.phase == "lobby" and type(state.trackId) == "string" then
		active.trackId, active.goAt, active.finalTime = state.trackId, nil, nil
		local b = activeBuilt()
		if b then
			setBarrier(b, false)
		end
	elseif state.phase == "countdown" and type(state.goAt) == "number" then
		active.goAt = state.goAt
		local untilGo = state.goAt - serverNow()
		if untilGo > 0.2 and untilGo < READY_MAX then
			scene("raceReady", untilGo) -- position de départ jusqu'au top (le serveur juge le départ)
			task.delay(untilGo, function()
				if active.goAt == state.goAt then
					scene("raceGo", 0.7)
				end
			end)
		end
		local b = activeBuilt()
		if b then
			setBarrier(b, false)
			task.delay(math.max(0, state.goAt - serverNow()), function()
				if active.goAt == state.goAt and b.folder.Parent then
					setBarrier(b, true)
				end
			end)
		end
	elseif state.phase == "cancelled" or state.phase == "left" then
		if AnimActor then
			AnimActor.unpin()
		end
		local b = activeBuilt()
		if b then
			setBarrier(b, true)
		end
		active.trackId, active.goAt, active.finalTime = nil, nil, nil
	elseif state.phase == "event" and type(state.event) == "table" and state.event.type == "finish" then
		local v = Feed.finishView(state.event)
		active.finalTime = if v then v.time else nil
		if v and state.event.key == tostring(player.UserId) then
			scene("finish", 2.5)
		end
	end
end)

-- Compteur : écrit sur changement ; en qualité 1 et 2, au plus PerfBudget.Hud.textHz fois par seconde (chaque écriture redessine le panneau).
local shownCounter: { [TextLabel]: string } = setmetatable({}, { __mode = "k" }) :: any
local lastCounterAt = 0
local function setCounter(b: Built, value: string, force: boolean?)
	if shownCounter[b.counter] == value then
		return
	end
	local now = os.clock()
	local slow = (player:GetAttribute("Ski_Quality") or PerfBudget.Hud.chronoFrameFrom) < PerfBudget.Hud.chronoFrameFrom
	if slow and not force and now - lastCounterAt < 1 / PerfBudget.Hud.textHz then
		return
	end
	lastCounterAt = now
	shownCounter[b.counter] = value
	b.counter.Text = value
end

RunService.RenderStepped:Connect(function()
	local b = activeBuilt()
	if not b or not b.folder.Parent then
		return
	end
	-- Portillon dérivé de l'état de la course à chaque image : un décor construit APRÈS l'annonce du décompte (joueur
	-- téléporté de loin sur la ligne, décor bâti à proximité toutes les 2 s) se ferme puis s'ouvre quand même au signal.
	if active.goAt then
		setBarrier(b, serverNow() >= active.goAt)
	end
	if active.finalTime then
		setCounter(b, active.finalTime, true)
	elseif active.goAt then
		local dt = serverNow() - active.goAt
		setCounter(b, if dt < 0 then tostring(math.ceil(-dt)) else Feed.formatTime(dt))
	end
end)

-- Départs des pistes : calculés UNE fois (cache partagé des préparations), une piste par image. Aucune préparation dans la boucle.
local starts: { { track: any, pos: Vector3 } } = {}

task.spawn(function()
	for _, track in Tracks.list(false) do
		if track.trace and #track.trace >= 2 and track.start then
			local ok, prep = pcall(TrackPrep.get, TrackKit, track)
			if ok then
				local c = TrackKit.pointAt(prep, 0)
				table.insert(starts, { track = track, pos = Vector3.new(c.x, c.y, c.z) })
			end
			task.wait()
		end
	end
	while true do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local count = 0
			for id, b in built do
				count += 1
				if (root.Position - b.startPos).Magnitude > DROP_RADIUS then
					b.folder:Destroy()
					built[id] = nil
					count -= 1
				end
			end
			local nearest, nearestDist
			for _, s in starts do
				local track, d = s.track, (root.Position - s.pos).Magnitude
				if not built[track.id] and d < BUILD_RADIUS and count < MAX_BUILT then
					local okB, b = pcall(buildTrack, track)
					if okB and b then
						built[track.id] = b
						count += 1
					end
				end
				if built[track.id] and d < 150 and (not nearestDist or d < nearestDist) then
					nearest, nearestDist = built[track.id], d
				end
			end
			if nearest and (not active.trackId or active.trackId ~= nearest.trackId) then
				refreshBoard(nearest)
			end
		end
		task.wait(2)
	end
end)

----------------------------------------------------------------------------------------------------
-- Podium 3D (course ou freestyle) : devant le joueur, 15 s, sans collision
----------------------------------------------------------------------------------------------------
local podiumFolder: Folder? = nil
local MEDAL = { "🥇", "🥈", "🥉" }

local function showPodium(entries: any, valueOf: (any) -> string)
	if type(entries) ~= "table" or #entries < 2 then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local cam = Workspace.CurrentCamera
	if not root or not cam then
		return
	end
	if podiumFolder then
		podiumFolder:Destroy()
	end
	local look = cam.CFrame.LookVector
	local layout = Scene.podium({ x = root.Position.X, y = root.Position.Y - 3, z = root.Position.Z }, look.X, look.Z)
	local folder = Instance.new("Folder")
	folder.Name = "PodiumScenery"
	podiumFolder = folder
	for _, e in entries do
		if e.key == tostring(player.UserId) then
			scene("podium" .. tostring(e.rank), 8) -- le joueur fait la pose de son rang (cosmétique ; le classement vient du serveur)
		end
		local step = layout.steps[e.rank]
		if step then
			local p = part(
				folder,
				"Step" .. e.rank,
				Vector3.new(step.size[1], step.size[2], step.size[3]),
				CFrame.lookAt(v3(step.center), v3(step.center) + Vector3.new(step.facing.x, 0, step.facing.z)),
				if e.rank == 1 then GOLD else Color3.fromRGB(190, 200, 214)
			)
			local bb = Instance.new("BillboardGui")
			bb.Size = UDim2.fromOffset(180, 56)
			bb.StudsOffset = Vector3.new(0, step.size[2] / 2 + 3, 0)
			bb.AlwaysOnTop = false
			bb.MaxDistance = 90
			bb.Parent = p
			local l = Instance.new("TextLabel")
			l.Size = UDim2.fromScale(1, 1)
			l.BackgroundTransparency = 1
			l.FontFace = FONT
			l.TextScaled = true
			l.TextColor3 = WHITE
			l.TextStrokeTransparency = 0.4
			l.Text = MEDAL[e.rank] .. " " .. nameOf(e.key) .. "\n" .. valueOf(e)
			l.Parent = bb
		end
	end
	folder.Parent = Workspace
	task.delay(15, function()
		if podiumFolder == folder then
			folder:Destroy()
			podiumFolder = nil
		end
	end)
end

local raceResult = Remotes.get(Names.RaceResult) :: RemoteEvent
raceResult.OnClientEvent:Connect(function(r: any)
	if not RaceModel.concludes(current, r) then
		return
	end
	-- course conclue : le compteur s'arrête sur le temps final (ou s'efface), le portillon reste ouvert et le tableau des records
	-- de la piste recommence à se rafraîchir (il ne le fait pas pendant une course)
	local b = activeBuilt()
	if b then
		setCounter(b, active.finalTime or "0.00", true)
		setBarrier(b, true)
	end
	current = nil
	active.trackId, active.goAt, active.finalTime = nil, nil, nil
	if type(r) == "table" and r.status == "finished" then
		showPodium(Feed.podiumView(r.podium), function(e)
			return e.time or ""
		end)
	end
end)

local freestyleState = Remotes.get(Names.FreestyleState) :: RemoteEvent
freestyleState.OnClientEvent:Connect(function(state: any)
	if type(state) == "table" and state.phase == "ended" then
		showPodium(Feed.podiumView(state.podium), function(e)
			return tostring(e.total or "")
		end)
	elseif type(state) == "table" and (state.phase == "running" or state.phase == "left") and podiumFolder then
		podiumFolder:Destroy()
		podiumFolder = nil
	end
end)
