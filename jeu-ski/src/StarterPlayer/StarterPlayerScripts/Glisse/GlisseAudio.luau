--!strict
-- GlisseAudio : sons LOCAUX de la glisse : vent léger / fort selon la vitesse, glisse, carre, dérapage (boucles), décollage,
-- réception, chute, portes de chrono, pas dans la neige à pied. Mixage pur : GlisseAudioMix. Identifiants et volumes de
-- base : Config/Sounds (source unique, champ `vol`) ; aucun identifiant ici. Un son d'id 0 ou absent est ignoré sans
-- avertissement ; un son pas encore approuvé par la modération Roblox reste simplement muet.
-- SoundGroup « Effects » (volume des effets du menu, SettingsApply). NON testé en Studio.

local SoundService = game:GetService("SoundService")

local GlisseAudio = {}
GlisseAudio.__index = GlisseAudio

local function group(name: string): SoundGroup?
	local g = SoundService:FindFirstChild(name)
	if g and g:IsA("SoundGroup") then
		return g
	end
	return nil
end

-- Sounds : table Config/Sounds (ou nil : tout reste muet).
function GlisseAudio.new(cfg: any, Mix: any, Sounds: any, parent: Instance): any
	local ac = cfg.audio
	local folder = Instance.new("Folder")
	folder.Name = "GlisseAudio"
	folder.Parent = parent
	local self = setmetatable({
		cfg = cfg,
		Mix = Mix,
		folder = folder,
		sounds = {} :: { [string]: { sound: Sound, vol: number, loop: boolean } },
		steps = {} :: { { sound: Sound, vol: number } },
		levels = {} :: { [string]: number },
		stepClock = 0,
		stepIndex = 0,
	}, GlisseAudio)
	local sg = group(ac.soundGroup)
	local function make(role: string): any
		local id, entry = Mix.resolve(cfg, Sounds, role)
		if not id then
			return nil
		end
		local s = Instance.new("Sound")
		s.Name = role
		s.SoundId = id
		s.Looped = entry.loop == true
		s.Volume = 0
		s.SoundGroup = sg
		s.Parent = folder
		return { sound = s, vol = math.clamp(tonumber(entry.vol) or 0.5, 0, 1), loop = entry.loop == true }
	end
	for role in ac.roles do
		if not string.match(role, "^step%d$") then
			local h = make(role)
			if h then
				self.sounds[role] = h
			end
		end
	end
	for i = 1, 9 do
		local h = ac.roles["step" .. i] and make("step" .. i)
		if h then
			table.insert(self.steps, h)
		end
	end
	for _, name in Mix.LOOPS do
		self.levels[name] = 0
	end
	return self
end

-- Le SoundGroup peut être créé après nous (SettingsApply au chargement des données) : rattachement paresseux.
function GlisseAudio:_regroup(s: Sound)
	if s.SoundGroup == nil then
		s.SoundGroup = group(self.cfg.audio.soundGroup)
	end
end

-- Boucles lissées ; st = nil -> tout s'éteint en fondu.
function GlisseAudio:update(st: any?, dt: number)
	local ac = self.cfg.audio
	local target = if st then self.Mix.loops(self.cfg, st) else nil
	if target and self.shape then
		self.shape(st, target) -- retours liés à la carre et plafond de boucles (GlisseFeedback), posé par GlisseClient
	end
	local k = 1 - math.exp(-ac.smoothing * math.clamp(dt, 0, 0.1))
	for _, name in self.Mix.LOOPS do
		local goal = if target then target[name].volume else 0
		self.levels[name] += (goal - self.levels[name]) * k
		local h = self.sounds[name]
		if h then
			local s = h.sound
			local vol = self.levels[name] * h.vol
			s.Volume = vol
			if target then
				s.PlaybackSpeed = target[name].pitch
			end
			if vol > 0.005 and not s.IsPlaying then
				self:_regroup(s)
				s:Play()
			elseif vol <= 0.005 and s.IsPlaying then
				s:Stop()
			end
		end
	end
end

-- Sons de glisse en cours de lecture (boucles comprises).
function GlisseAudio:playing(): number
	local n = 0
	for _, h in self.sounds do
		if h.sound and h.sound.IsPlaying then
			n += 1
		end
	end
	return n
end

-- Événement physique ou de chrono -> son ponctuel.
function GlisseAudio:event(e: any)
	local role, rel = self.Mix.oneShot(self.cfg, e)
	local h = role and self.sounds[role]
	if h and self.allow and not self.allow(role, self:playing()) then
		return -- budget de sons simultanés atteint (GlisseFeedback.allowOneShot)
	end
	if h then
		local s = h.sound
		self:_regroup(s)
		s.Volume = h.vol * rel
		s.TimePosition = 0
		s:Play()
	end
end

-- À pied : pas dans la neige selon la vitesse de marche (sons tirés à tour de rôle).
function GlisseAudio:walk(speed: number, onGround: boolean, dt: number)
	if #self.steps == 0 then
		return
	end
	local interval = if onGround then self.Mix.stepInterval(self.cfg, speed) else nil
	if not interval then
		self.stepClock = 0
		return
	end
	self.stepClock += dt
	if self.stepClock >= interval then
		self.stepClock = 0
		self.stepIndex = self.stepIndex % #self.steps + 1
		local h = self.steps[self.stepIndex]
		self:_regroup(h.sound)
		h.sound.Volume = h.vol
		h.sound.PlaybackSpeed = 0.92 + 0.16 * ((self.stepIndex * 0.37) % 1)
		h.sound:Play()
	end
end

function GlisseAudio:stopAll()
	for _, h in self.sounds do
		h.sound:Stop()
	end
	for name in self.levels do
		self.levels[name] = 0
	end
end

function GlisseAudio:destroy()
	self.folder:Destroy()
end

return GlisseAudio
