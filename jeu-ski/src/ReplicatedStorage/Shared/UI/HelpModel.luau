-- Shared/UI/HelpModel : quand afficher l'aide des touches de glisse. Pur, horloge injectée.
-- 1. pendant les premières descentes du compte (cfg.HelpDescents) ; 2. dans un snowpark tant que le joueur n'y a pas réussi cfg.HelpTricks
-- figures. Une course sur une piste envoie DEUX fins (RaceResult et DescentResult, dans un ordre variable) : une seule descente comptée.

local HelpModel = {}
HelpModel.__index = HelpModel

HelpModel.SameRunMinSeconds = 8 -- s : écart toujours admis entre les deux fins d'une même descente

local function count(v: any): number
	return if type(v) == "number" and v == v and v > 0 and v < math.huge then math.floor(v) else 0
end

-- cfg : { HelpDescents, HelpTricks }. descents = nil : profil encore inconnu, aucune aide affichée à tort.
function HelpModel.new(cfg)
	return setmetatable({ cfg = cfg, descents = nil :: number?, tricks = 0, inPark = false, race = nil :: any, ended = nil :: any }, HelpModel)
end

-- Compteurs du profil serveur : ne font jamais reculer ceux de la session.
function HelpModel:known(descents: number, tricks: number)
	self.descents = math.max(self.descents or 0, count(descents))
	self.tricks = math.max(self.tricks, count(tricks))
end

-- Départ d'une course : la descente mesurée pendant celle-ci sera celle de la course.
function HelpModel:raceStarted(trackId: any)
	self.race = { trackId = trackId, counted = false }
end

-- Course quittée, annulée ou sans classement : seule la descente mesurée comptera.
function HelpModel:raceAborted()
	self.race = nil
end

function HelpModel:_count()
	self.descents = (self.descents or 0) + 1
end

-- RaceResult « finished ». Retour : vrai si cette descente vient d'être comptée.
function HelpModel:raceFinished(trackId: any, now: number): boolean
	local race = self.race
	self.race = nil
	if race and race.trackId == trackId and race.counted then
		return false -- DescentResult est arrivé avant (course à plusieurs : le classement attend les autres)
	end
	self.ended = { trackId = trackId, at = now }
	self:_count()
	return true
end

-- DescentResult d'une descente finie ; duration = durée mesurée par le serveur (s). Retour : vrai si comptée.
function HelpModel:descentFinished(trackId: any, now: number, duration: any): boolean
	local race, ended = self.race, self.ended
	if race and race.trackId == trackId then
		if race.counted then
			return false
		end
		race.counted = true
	elseif ended and ended.trackId == trackId then
		self.ended = nil
		-- partie avant la fin de la course = la même descente ; une nouvelle descente dure au moins aussi longtemps que cet écart
		if now - ended.at < math.max(count(duration), HelpModel.SameRunMinSeconds) then
			return false
		end
	end
	self:_count()
	return true
end

-- Figure réussie (réception validée par la glisse). Seules comptent les vraies figures (rotation, salto, grab, grind) dans un snowpark :
-- un simple saut ne montre pas que les touches sont connues.
function HelpModel:trick(trick: any)
	if not self.inPark or type(trick) ~= "table" then
		return
	end
	if count(trick.spin) > 0 or (type(trick.flips) == "number" and trick.flips ~= 0) or trick.grab ~= nil or trick.grind ~= nil then
		self.tricks += 1
	end
end

function HelpModel:visible(): boolean
	if self.descents ~= nil and self.descents < self.cfg.HelpDescents then
		return true
	end
	return self.inPark and self.descents ~= nil and self.tricks < self.cfg.HelpTricks
end

-- Figures déjà validées par le serveur (succès « tricks_10 »), pour ne pas réapprendre les touches à un habitué.
function HelpModel.savedTricks(progression: any): number
	local ach = type(progression) == "table" and progression.ach
	if type(ach) ~= "table" then
		return 0
	end
	if type(ach.done) == "table" and ach.done.tricks_10 == true then
		return 10
	end
	return count(type(ach.progress) == "table" and ach.progress.tricks_10)
end

return HelpModel
