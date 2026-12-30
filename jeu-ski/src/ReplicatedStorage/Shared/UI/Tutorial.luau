-- Shared/UI/Tutorial : machine à états du tutoriel progressif (12 étapes du cahier des charges). Pur.
-- États : offer (proposition à l'arrivée) -> active -> done | skipped. Skippable à tout moment ; jamais bloquant.
-- Une étape dont le service requis est absent devient « informative » (bouton Suivant seulement, étiquette « bientôt »).
-- Une étape à action se valide par notify(action) ; « Suivant » apparaît après fallbackAfter secondes.
-- passedBy : actions qui prouvent que l'étape est dépassée (le joueur a pris de l'avance) : elle se passe seule, puis l'action est
-- proposée à la suivante. minShow : leçon affichée au moins ce temps VISIBLE (carte à l'écran), même si le geste est fait tout de suite
-- (carte marquée « réussi ») ou si la descente finit avant ; elle se passe alors seule et « Suivant » est offert.
-- resumeAt : étape où reprendre si la session précédente s'est arrêtée ici (le joueur réapparaît au village).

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
	self:_enter()
	self.overtaken = nil -- action qui a dépassé des leçons pas encore affichées assez longtemps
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

-- Nouvelle étape courante : temps écoulé, temps visible et geste repartent de zéro.
function Tutorial:_enter()
	self.stepElapsed = 0
	self.shownFor = 0
	self.done = false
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
		self:_enter()
		self:_changed()
	end
end

-- Rejoue depuis le début (paramètres > revoir le tutoriel).
function Tutorial:restart()
	self.status = "active"
	self.index = 1
	self.overtaken = nil
	self:_enter()
	self:_changed()
end

function Tutorial:skip()
	if self:isVisible() then
		self.status = "skipped"
		self:_changed()
	end
end

-- La leçon courante a-t-elle été lue assez longtemps ?
function Tutorial:_shown(): boolean
	return self.shownFor >= (self:step().minShow or 0)
end

function Tutorial:_next()
	if self.index >= #self.cfg.Steps then
		self.status = "done"
	else
		self.index += 1
		self:_enter()
	end
end

-- Le joueur a pris de l'avance (`overtaken`) : les étapes dépassées sont franchies, sauf une leçon pas encore lue.
function Tutorial:_catchUp()
	while self.overtaken and self.status == "active" do
		local step = self:step()
		local last = step.action == self.overtaken and not self:isInfo(step)
		if not last and not (step.passedBy and table.find(step.passedBy, self.overtaken)) then
			self.overtaken = nil
		elseif self:_shown() then
			self:_next()
			if last then
				self.overtaken = nil
			end
		else
			self.done = self.done or last
			return
		end
	end
end

-- Passe à l'étape suivante ; termine après la dernière.
function Tutorial:advance()
	if self.status ~= "active" then
		return
	end
	self:_next()
	self:_catchUp()
	self:_changed()
end

-- Événement de jeu ; valide l'étape courante si l'action correspond (et que l'étape n'est pas informative).
function Tutorial:notify(action: string): boolean
	if self.status ~= "active" then
		return false
	end
	local step = self:step()
	if step.action == action and not self:isInfo(step) then
		if self:_shown() then
			self:advance()
		elseif not self.done then
			self.done = true -- réussi : la carte le dit, puis passe quand elle a été lue
			self:_changed()
		end
		return true
	end
	if self.overtaken == nil and step.passedBy and table.find(step.passedBy, action) then
		self.overtaken = action
		self:_catchUp()
		self:_changed()
		return true
	end
	return false
end

-- Temps écoulé sur l'étape (dt secondes). visible = faux : carte masquée (récapitulatif, menu, course), le temps de lecture ne compte pas.
function Tutorial:tick(dt: number, visible: boolean?)
	if self.status ~= "active" or not (dt > 0) then
		return
	end
	self.stepElapsed += dt
	if visible == false then
		return
	end
	self.shownFor += dt
	if (self.done or self.overtaken) and self:_shown() then
		if self.overtaken then
			self:_catchUp()
			self:_changed()
		else
			self:advance()
		end
	end
end

-- « Suivant » visible : étape sans action, informative, réussie ou dépassée par le joueur, ou délai de secours écoulé.
function Tutorial:canContinue(): boolean
	if self.status ~= "active" then
		return false
	end
	local step = self:step()
	if step.action == nil or self:isInfo(step) or self.done or self.overtaken ~= nil then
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
		done = self.done,
		try = if self:isInfo(step) then nil else step.try,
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
	local index = self.index
	-- descente finie : les leçons encore à l'écran sont déjà acquises (quitter maintenant ne fait pas refaire la descente)
	while self.overtaken and index < #self.cfg.Steps do
		local step = self.cfg.Steps[index]
		if step.action ~= self.overtaken and not (step.passedBy and table.find(step.passedBy, self.overtaken)) then
			break
		end
		index += 1
	end
	self.best = math.max(self.best, index)
	return { status = status, index = self.best }
end

return Tutorial
