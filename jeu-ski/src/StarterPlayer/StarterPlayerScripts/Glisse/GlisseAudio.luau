--!strict
-- GlisseAudio : sons LOCAUX de la glisse (vent selon la vitesse, carre, dérapage, décollage, réception, chute, portes
-- de chrono). Mixage pur dans GlisseAudioMix ; identifiants et volumes dans GlisseConfig.audio (aucun id en dur ici).
-- Les sons passent par le SoundGroup « Effects » (volume des effets du menu, SettingsApply). Un identifiant vide = son
-- manquant : rien n'est créé, silence (liste pour l'utilisateur : docs/SONS_GLISSE.md). NON testé en Studio.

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

function GlisseAudio.new(cfg: any, Mix: any, parent: Instance): any
	local ac = cfg.audio
	local folder = Instance.new("Folder")
	folder.Name = "GlisseAudio"
	folder.Parent = parent
	local self = setmetatable({
		cfg = cfg,
		Mix = Mix,
		folder = folder,
		sounds = {} :: { [string]: Sound },
		levels = { wind = 0, carve = 0, skid = 0 },
		active = false,
	}, GlisseAudio)
	local sg = group(ac.soundGroup)
	for name, def in ac.sounds do
		if Mix.available(cfg, name) then
			local s = Instance.new("Sound")
			s.Name = name
			s.SoundId = def.id
			s.Volume = if def.looped then 0 else def.volume
			s.PlaybackSpeed = def.pitch or 1
			s.Looped = def.looped == true
			s.RollOffMaxDistance = 60
			s.SoundGroup = sg
			s.Parent = folder
			self.sounds[name] = s
		end
	end
	return self
end

-- Le SoundGroup peut être créé après nous (SettingsApply au chargement des données) : rattachement paresseux.
function GlisseAudio:_regroup()
	local sg = group(self.cfg.audio.soundGroup)
	if sg then
		for _, s in self.sounds do
			if s.SoundGroup ~= sg then
				s.SoundGroup = sg
			end
		end
	end
end

-- Boucles (vent, carre, dérapage) lissées ; st = nil -> tout s'éteint.
function GlisseAudio:update(st: any?, dt: number)
	local ac = self.cfg.audio
	local target = if st then self.Mix.loops(self.cfg, st) else nil
	local k = 1 - math.exp(-ac.smoothing * math.clamp(dt, 0, 0.1))
	for _, name in { "wind", "carve", "skid" } do
		local s = self.sounds[name]
		local goal = if target then target[name].volume else 0
		self.levels[name] += (goal - self.levels[name]) * k
		if s then
			local vol = self.levels[name] * ac.sounds[name].volume
			s.Volume = vol
			if target then
				s.PlaybackSpeed = (ac.sounds[name].pitch or 1) * target[name].pitch
			end
			if vol > 0.005 and not s.IsPlaying then
				self:_regroup()
				s:Play()
			elseif vol <= 0.005 and s.IsPlaying then
				s:Stop()
			end
		end
	end
end

-- Événement physique ou de chrono -> son ponctuel.
function GlisseAudio:event(e: any)
	local name, rel = self.Mix.oneShot(self.cfg, e)
	local s = name and self.sounds[name]
	if s then
		local def = self.cfg.audio.sounds[name]
		s.Volume = def.volume * rel
		s.TimePosition = 0
		s:Play()
	end
end

function GlisseAudio:stopAll()
	for _, s in self.sounds do
		s:Stop()
	end
	self.levels.wind, self.levels.carve, self.levels.skid = 0, 0, 0
end

function GlisseAudio:destroy()
	self.folder:Destroy()
end

return GlisseAudio
