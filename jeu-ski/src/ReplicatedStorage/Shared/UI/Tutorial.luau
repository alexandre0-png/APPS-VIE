-- Shared/UI/Tutorial : machine à états du tutoriel progressif (12 étapes du cahier des charges). Pur.
-- États : offer (proposition à l'arrivée) -> active -> done | skipped. Skippable à tout moment ; jamais bloquant.
-- Une étape dont le service requis est absent devient « informative » (bouton Suivant seulement, étiquette « bientôt »).
-- Une étape à action se valide par notify(action) ; « Suivant » apparaît après fallbackAfter secondes.
-- passedBy : actions qui prouvent que l'étape est dépassée (le joueur a pris de l'avance) : elle se passe seule, puis l'action est
-- proposée à la suivante. resumeAt : étape où reprendre si la session précédente s'est arrêtée ici (le joueur réapparaît au village).

local Tutorial = {}
Tutorial.__index = Tutorial

-- cfg : Config.UI.Tutorial ; services : { [nom] = true } ; saved : { status, index } venant du profil ou nil.
function Tutorial.new(cfg, services, saved)
	local self = setmetatable({}, Tutorial)
	self.cfg = cfg
	self.services = services or {}
	self.status = "offer"
	self.index = 1
	self.best = 1 -- plus haute étape enregistrée : le serveur refuse tout retour en arrière, l'étape sauvegardée ne baisse donc jamais
	self.stepElapsed = 0
	self.onChange = nil
	if type(saved) == "table" then
		if saved.status == "done" or saved.status == "skipped" then
			self.status = "idle"
		elseif saved.status == "active" and type(saved.index) == "number" then
			self.status = "active"
			local index = if saved.index == saved.index then math.floor(math.clamp(saved.index, 1, #cfg.Steps)) else 1
			self.index, self.best = index, index
			local resumeAt = cfg.Steps[index].resumeAt
			for i = 1, if resumeAt then index else 0 do
				if cfg.Steps[i].id == resumeAt then
					self.index = i
				end
			end
		end
	end
	return self
end

function Tutorial:_changed()
	if self.onChange then
		self.onChange(self)
	end
end

function Tutorial:total(): number
	return #self.cfg.Steps
end

function Tutorial:step()
	return self.cfg.Steps[self.index]
end

-- Étape informative : son service requis n'est pas disponible.
function Tutorial:isInfo(step): boolean
	return step.needs ~= nil and not self.services[step.needs]
end

function Tutorial:isVisible(): boolean
	return self.status == "offer" or self.status == "active"
end

function Tutorial:start()
	if self.status == "offer" or self.status == "idle" then
		self.status = "active"
		self.index = 1
		self.stepElapsed = 0
		self:_changed()
	end
end

-- Rejoue depuis le début (paramètres > revoir le tutoriel).
function Tutorial:restart()
	self.status = "active"
	self.index = 1
	self.stepElapsed = 0
	self:_changed()
end

function Tutorial:skip()
	if self:isVisible() then
		self.status = "skipped"
		self:_changed()
	end
end

-- Passe à l'étape suivante ; termine après la dernière.
function Tutorial:advance()
	if self.status ~= "active" then
		return
	end
	if self.index >= #self.cfg.Steps then
		self.status = "done"
	else
		self.index += 1
		self.stepElapsed = 0
	end
	self:_changed()
end

-- Événement de jeu ; valide l'étape courante si l'action correspond (et que l'étape n'est pas informative).
function Tutorial:notify(action: string): boolean
	if self.status ~= "active" then
		return false
	end
	local step = self:step()
	if step.action == action and not self:isInfo(step) then
		self:advance()
		return true
	end
	-- Le joueur a pris de l'avance : toutes les étapes que cette action dépasse sont franchies d'un coup.
	local moved = false
	while step.passedBy and table.find(step.passedBy, action) and self.index < #self.cfg.Steps do
		self.index += 1
		self.stepElapsed = 0
		moved = true
		step = self:step()
	end
	if not moved then
		return false
	end
	if step.action == action and not self:isInfo(step) then
		self:advance() -- signale aussi le changement
	else
		self:_changed()
	end
	return true
end

-- Temps écoulé sur l'étape (dt secondes).
function Tutorial:tick(dt: number)
	if self.status == "active" and dt > 0 then
		self.stepElapsed += dt
	end
end

-- « Suivant » visible : étape sans action, informative, ou délai de secours écoulé.
function Tutorial:canContinue(): boolean
	if self.status ~= "active" then
		return false
	end
	local step = self:step()
	if step.action == nil or self:isInfo(step) then
		return true
	end
	return self.stepElapsed >= (step.fallbackAfter or 10)
end

-- Vue pour l'affichage de l'étape courante.
function Tutorial:view()
	local step = self:step()
	return {
		id = step.id,
		index = self.index,
		total = #self.cfg.Steps,
		titleKey = "ui.tuto." .. step.id .. ".title",
		bodyKey = "ui.tuto." .. step.id .. ".body",
		hint = step.hint,
		info = self:isInfo(step),
		canContinue = self:canContinue(),
		waitingAction = step.action ~= nil and not self:isInfo(step),
	}
end

-- À sauvegarder côté serveur (SetTutorialState) : statut et étape.
function Tutorial:serialize()
	local status = self.status
	if status == "offer" then
		status = "new"
	end
	self.best = math.max(self.best, self.index)
	return { status = status, index = self.best }
end

return Tutorial
