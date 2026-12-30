--!strict
-- Perf/AutoQuality : adapte la qualité EFFECTIVE au matériel, sans toucher au réglage enregistré du joueur.
-- La mesure ne commence qu'à la fin du chargement (terrain prêt, écran de chargement fermé, modèles arrivés : PerfKit.gateStep, attente
-- bornée) puis 15 s plus tard. Si le p10 des fps reste sous 24 pendant 10 s, une limite baisse d'un cran : d'abord une forêt allégée au même
-- niveau (Ski_DecorSoft : détail et ombres des arbres, presque aucun arbre en moins), puis le décor
-- (Ski_DecorCap : forêt, porteurs, pylônes, traces, particules), puis seulement la qualité générale (Ski_AutoCap : ombres, post-effets).
-- Réglage 1 ou 2 et médiane sous 16 images/s : décor 1 et qualité 1 d'un seul coup (PerfBudget.Auto.direct).
-- Remontée d'un cran après 60 s stables (p10 >= 33), blocage doublé quand une baisse annule une remontée (pas d'oscillation).
-- Logique pure et testée sous Lune : Shared/PerfKit (tests/perf_client.luau, tests/perf_rendu.luau). Le réglage du joueur (Ski_QualityBase)
-- reste le maximum ; quand il le change, aucune baisse automatique pendant 60 s.
-- Un message discret (attribut Ski_AutoQualityNotice, lu par UIController) prévient d'un changement de la qualité GÉNÉRALE seulement.
-- NON TESTÉ DANS STUDIO.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local PerfBudget = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("PerfBudget")) :: any
local PerfKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PerfKit")) :: any
local Probe = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PerfProbe")) :: any

local player = Players.LocalPlayer

-- Dernier modèle de décor reçu (DecorLoader les range un par un dans ReplicatedStorage.DecorModels ; attribut Loaded à la fin).
local startedAt = os.clock()
local lastModelAt = startedAt
local library: Instance? = nil
local function watchLibrary(lib: Instance)
	library = lib
	lastModelAt = os.clock()
	lib.ChildAdded:Connect(function()
		lastModelAt = os.clock()
	end)
end
do
	local lib = ReplicatedStorage:FindFirstChild("DecorModels")
	if lib then
		watchLibrary(lib)
	else
		local conn: RBXScriptConnection? = nil
		conn = ReplicatedStorage.ChildAdded:Connect(function(child)
			if child.Name == "DecorModels" and not library then
				watchLibrary(child)
				if conn then
					conn:Disconnect()
				end
			end
		end)
	end
end

-- Le réglage de base est publié par SettingsApply au démarrage de l'interface.
local base = player:GetAttribute("Ski_QualityBase")
while type(base) ~= "number" do
	player:GetAttributeChangedSignal("Ski_QualityBase"):Wait()
	base = player:GetAttribute("Ski_QualityBase")
end

local state = PerfKit.newAuto(PerfBudget.Auto, base :: number)
local gate = PerfKit.newGate(PerfBudget.Auto.gate)
gate.t = os.clock() - startedAt

local function publish()
	player:SetAttribute("Ski_DecorCap", state.decor)
	player:SetAttribute("Ski_DecorSoft", state.soft)
	player:SetAttribute("Ski_AutoCap", state.cap)
end
publish()

player:GetAttributeChangedSignal("Ski_QualityBase"):Connect(function()
	local b = player:GetAttribute("Ski_QualityBase")
	if type(b) == "number" then
		PerfKit.autoSetBase(state, b)
		publish()
	end
end)

-- Écran de chargement encore affiché (ReplicatedFirst/LoadingScreen détruit son ScreenGui à la fermeture).
local function loadingShown(): boolean
	local gui = player:FindFirstChildOfClass("PlayerGui")
	return gui ~= nil and gui:FindFirstChild("SkiLoading") ~= nil
end

-- WindowFocused est un ÉVÉNEMENT (pas une propriété) : l'état de la fenêtre se suit par les deux signaux.
local focused = true
UserInputService.WindowFocused:Connect(function()
	focused = true
end)
UserInputService.WindowFocusReleased:Connect(function()
	focused = false
end)

local noticeCount = 0
RunService.Heartbeat:Connect(function(dt)
	if not gate.open then
		local lib = library
		if
			PerfKit.gateStep(gate, dt, {
				terrain = Workspace:GetAttribute("TerrainReady") == true,
				loading = loadingShown(),
				modelsDone = lib ~= nil and lib:GetAttribute("Loaded") == true,
				sinceModel = os.clock() - lastModelAt,
			})
		then
			player:SetAttribute("Ski_PerfReady", true) -- PerfReporter : les rapports commencent après le chargement
			print(string.format("[AutoQuality] mesure des fps dans %d s (%s, %.0f s)", PerfBudget.Auto.warmupSec, gate.reason, gate.t))
		end
		return
	end
	local t0 = Probe.start()
	-- fenêtre inactive ou mesure guidée en cours (Perf/PerfSys coupe des éléments exprès) : les images ne comptent pas
	local paused = not focused or Workspace:GetAttribute("PerfTrial") ~= nil
	local before = state.cap
	local event, cap, decor = PerfKit.autoFrame(state, dt, paused)
	if event then
		publish()
		if cap ~= before then
			noticeCount += 1
			player:SetAttribute("Ski_AutoQualityNotice", (if event == "down" then "down:" else "up:") .. noticeCount)
		end
		print(string.format("[AutoQuality] %s -> qualité %d, décor %d%s (réglage du joueur %d)", event, cap, decor, if state.soft then " allégé" else "", state.base))
	end
	Probe.stop("autoquality", t0)
end)
