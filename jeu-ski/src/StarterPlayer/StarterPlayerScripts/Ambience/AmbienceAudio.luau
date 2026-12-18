-- AmbienceAudio (client) : boucles d'ambiance selon l'ambiance et la météo (vent léger / fort, montagne, nuit).
-- Un Sound par clé de Config/Sounds, créé une seule fois, volume interpolé (fondu enchaîné, Config/Ambiences.Audio.FadeSeconds),
-- Playing = false (Pause) à volume 0. Clé absente ou id 0 : aucune instance, aucun bruit, aucune erreur (jamais d'id inventé).
-- Les sons sont routés dans le SoundGroup « Ambience » de SoundService (volume réglé par SettingsApply ; le groupe est créé ici
-- seulement s'il manque, avec le même nom, donc sans doublon). La logique de mixage est pure : AmbienceCore.mixSounds.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Ambiences"))
local AmbienceCore = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AmbienceCore"))

local AmbienceAudio = {}

local catalog: any = nil
local sounds: { [string]: Sound } = {}
local levels: { [string]: number } = {}

local function loadCatalog(): any
	if catalog then
		return catalog
	end
	local module = ReplicatedStorage:FindFirstChild("Config") and ReplicatedStorage.Config:FindFirstChild("Sounds")
	if module and module:IsA("ModuleScript") then
		local ok, result = pcall(require, module)
		catalog = if ok and type(result) == "table" then result else {}
	else
		catalog = {}
	end
	return catalog
end

local function group(): SoundGroup
	local existing = SoundService:FindFirstChild(Config.Audio.Group)
	if existing and existing:IsA("SoundGroup") then
		return existing
	end
	local created = Instance.new("SoundGroup")
	created.Name = Config.Audio.Group
	created.Parent = SoundService
	return created
end

local function soundFor(key: string, id: number): Sound
	local s = sounds[key]
	if s and s.Parent then
		return s
	end
	s = Instance.new("Sound")
	s.Name = "Ski_Ambience_" .. key
	s.SoundId = "rbxassetid://" .. string.format("%d", id)
	s.Looped = true
	s.Volume = 0
	s.SoundGroup = group()
	s.Parent = SoundService
	sounds[key] = s
	levels[key] = 0
	return s
end

local RunService = game:GetService("RunService")
local targets: { [string]: number } = {}
local fadeConnection: RBXScriptConnection? = nil

local function applyLevel(s: Sound, level: number)
	if math.abs(s.Volume - level) > 0.002 or level == 0 then
		s.Volume = level
	end
	if level <= 0.001 then
		if s.IsPlaying then
			s:Pause() -- Playing = false à volume 0 : pas de décodage inutile
		end
	elseif not s.IsPlaying then
		s:Play()
	end
end

-- Fondu fluide entre deux mises à jour du mixage (1 à 4 Hz) : Heartbeat connecté seulement tant qu'un volume n'a pas atteint
-- sa cible ; boucle sur 4 sons au plus, aucune allocation.
local function fadeStep(dt: number)
	local busy = false
	for key, s in sounds do
		local goal = targets[key] or 0
		local level = levels[key]
		if level ~= goal then
			level = AmbienceCore.fadeVolume(level, goal, dt, Config.Audio.FadeSeconds)
			levels[key] = level
			applyLevel(s, level)
			busy = busy or level ~= goal
		end
	end
	if not busy and fadeConnection then
		fadeConnection:Disconnect()
		fadeConnection = nil
	end
end

-- ambienceId : ambiance affichée ; weather : météo lissée ; interior 0..1 ; maxLayers : profil soundLayers.
-- Calcule les volumes CIBLES (bas débit) ; le fondu lui-même est fait image par image par fadeStep.
function AmbienceAudio.update(ambienceId: string, weather: any, interior: number, maxLayers: number, _dt: number?)
	local cat = loadCatalog()
	local mix = AmbienceCore.mixSounds(Config, cat, ambienceId, weather, interior, maxLayers)
	for _, key in mix.keys do
		local id = AmbienceCore.soundId(cat, key)
		local goal = mix.volumes[key] or 0
		if id and (goal > 0 or sounds[key]) then
			soundFor(key, id)
			if targets[key] ~= goal then
				targets[key] = goal
			end
		end
	end
	if not fadeConnection and next(sounds) ~= nil then
		for key in sounds do
			if levels[key] ~= (targets[key] or 0) then
				fadeConnection = RunService.Heartbeat:Connect(fadeStep)
				break
			end
		end
	end
end

-- Nettoyage complet (aucun Sound conservé).
function AmbienceAudio.stop()
	if fadeConnection then
		fadeConnection:Disconnect()
		fadeConnection = nil
	end
	table.clear(targets)
	for key, s in sounds do
		s:Destroy()
		sounds[key] = nil
		levels[key] = nil
	end
end

return AmbienceAudio
