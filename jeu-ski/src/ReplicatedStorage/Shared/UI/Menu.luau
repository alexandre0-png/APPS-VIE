-- Shared/UI/Menu : état du menu principal (coque navigable). Pur.
-- Un écran est « available » seulement si son service est enregistré (needs = nil : intégré). Sinon « soon » :
-- l'écran s'affiche avec l'état « bientôt » et AUCUNE action (canAct = false). Jamais de bouton fictif actif.

local Menu = {}
Menu.__index = Menu

-- screens : Config.UI.Menu.Screens ; services : table { [nom] = true } partagée avec le contrôleur.
function Menu.new(screens, services)
	local self = setmetatable({}, Menu)
	self.screens = screens
	self.services = services or {}
	self.isOpen = false
	self.current = nil -- id de l'écran affiché
	self.focusIndex = 1
	self.history = {}
	self.onChange = nil
	self.index = {}
	for i, s in screens do
		self.index[s.id] = i
	end
	return self
end

function Menu:_changed()
	if self.onChange then
		self.onChange(self)
	end
end

function Menu:status(id: string): string?
	local i = self.index[id]
	if not i then
		return nil
	end
	local needs = self.screens[i].needs
	if needs == nil or self.services[needs] then
		return "available"
	end
	return "soon"
end

-- Action autorisée sur l'écran (boutons d'action actifs) : seulement si disponible.
function Menu:canAct(id: string): boolean
	return self:status(id) == "available"
end

function Menu:list()
	local out = {}
	for i, s in self.screens do
		out[i] = { id = s.id, needs = s.needs, status = self:status(s.id) }
	end
	return out
end

function Menu:open(id: string?)
	self.isOpen = true
	self.history = {}
	if id and self.index[id] then
		self.current = id
		self.focusIndex = self.index[id]
	else
		self.current = self.current or self.screens[1].id
		self.focusIndex = self.index[self.current]
	end
	self:_changed()
end

function Menu:close()
	if not self.isOpen then
		return
	end
	self.isOpen = false
	self.history = {}
	self:_changed()
end

function Menu:toggle()
	if self.isOpen then
		self:close()
	else
		self:open()
	end
end

-- Affiche un écran (disponible ou « bientôt »). Retourne faux si l'id est inconnu ou le menu fermé.
function Menu:select(id: string): boolean
	if not self.isOpen or not self.index[id] then
		return false
	end
	if self.current ~= id then
		if self.current then
			table.insert(self.history, self.current)
		end
		self.current = id
	end
	self.focusIndex = self.index[id]
	self:_changed()
	return true
end

-- Retour : écran précédent, sinon ferme le menu. Retourne vrai si le menu reste ouvert.
function Menu:back(): boolean
	if not self.isOpen then
		return false
	end
	local prev = table.remove(self.history)
	if prev then
		self.current = prev
		self.focusIndex = self.index[prev]
		self:_changed()
		return true
	end
	self:close()
	return false
end

-- Déplacement du focus dans la liste (manette/clavier), cyclique. Ne change pas l'écran affiché.
function Menu:moveFocus(delta: number): string
	local n = #self.screens
	self.focusIndex = ((self.focusIndex - 1 + delta) % n) + 1
	self:_changed()
	return self.screens[self.focusIndex].id
end

function Menu:setFocus(id: string)
	if self.index[id] then
		self.focusIndex = self.index[id]
	end
end

-- Écran précédent/suivant (L1/R1, Q/E) : affiche l'écran voisin en une action.
function Menu:step(delta: number): string?
	if not self.isOpen then
		return nil
	end
	local n = #self.screens
	local i = ((self.index[self.current or self.screens[1].id] - 1 + delta) % n) + 1
	local id = self.screens[i].id
	self:select(id)
	return id
end

function Menu:registerService(name: string)
	self.services[name] = true
	self:_changed()
end

function Menu:unregisterService(name: string)
	self.services[name] = nil
	self:_changed()
end

return Menu
