-- PadNav : navigation de l'interface a la MANETTE (audit G2). Actif seulement quand le dernier type d'entree est une
-- manette : souris, clavier et tactile ne voient aucune selection.
--   - selection posee sur le bouton principal du contexte : JOUER au hub, REJOUER a l'ecran de fin, seconde chance sur
--     « Continuer ? », bouton principal de chaque panneau ;
--   - A active le bouton selectionne (comportement natif de Roblox avec GuiService.SelectedObject) ;
--   - B ferme le panneau ouvert ou refuse le revive (deps.onBack) ;
--   - en quittant un panneau, la selection d'avant revient (ex. le bouton ZOO qui l'avait ouvert) ;
--   - en course (aucun contexte), la selection posee ici est retiree : A redevient le saut (Controls).
-- Toutes les dependances Roblox sont injectees (deps.GuiService, deps.UserInputService, deps.RunService) : testable
-- sous Lune avec des objets factices (tests/padnav.luau). NON VERIFIE avec une vraie manette dans Studio.
local PadNav = {}
PadNav.__index = PadNav

PadNav.SYNC_PERIOD = 0.2 -- s : filet de securite (selection perdue, panneau ouvert sans evenement)
-- Boutons jamais choisis comme bouton principal : croix et retours (B s'en charge)
PadNav.SKIP_NAMES = { Close = true, Back = true, ReviveSkip = true, Skip = true }
-- Textes preferes pour le bouton principal d'un panneau (sinon : le bouton visible le plus haut, puis le plus a gauche)
PadNav.PREFER = { "ENCAISSER", "AMÉLIORER", "ACHETER", "RÉCUPÉRER", "JOUER", "REJOUER", "Jouer" }

local function isA(obj, class): boolean
	local ok, res = pcall(function()
		return obj:IsA(class)
	end)
	return ok and res == true
end

-- Vrai si le type d'entree (Enum ou texte) est une manette.
function PadNav.isGamepad(inputType): boolean
	return inputType ~= nil and tostring(inputType):find("Gamepad") ~= nil
end

-- Un objet est utilisable s'il existe, est visible et que tous ses parents d'interface le sont (ScreenGui active).
function PadNav.usable(obj): boolean
	if obj == nil or obj.Parent == nil then
		return false
	end
	local node = obj
	while node ~= nil do
		if isA(node, "GuiObject") then
			if node.Visible == false then
				return false
			end
		elseif isA(node, "LayerCollector") then
			return node.Enabled ~= false
		else
			return true -- au-dessus de l'interface (PlayerGui, ...) : rien d'autre a verifier
		end
		node = node.Parent
	end
	return false -- detache de l'arbre
end

-- Vrai si obj est root ou l'un de ses descendants.
function PadNav.inside(obj, root): boolean
	local node = obj
	while node ~= nil do
		if node == root then
			return true
		end
		node = node.Parent
	end
	return false
end

local function textOf(button): string
	if isA(button, "TextButton") then
		return tostring(button.Text or "")
	end
	return ""
end

-- Bouton principal d'un panneau : un texte prefere (PREFER), sinon le bouton visible le plus haut puis le plus a gauche.
-- Les croix « X » et les retours (SKIP_NAMES) ne sont jamais choisis.
function PadNav.pickButton(root, prefer)
	if root == nil or not PadNav.usable(root) then
		return nil
	end
	local list = {}
	for _, d in ipairs(root:GetDescendants()) do
		if
			isA(d, "GuiButton")
			and not PadNav.SKIP_NAMES[d.Name]
			and textOf(d) ~= "X"
			and d.Selectable ~= false
			and PadNav.usable(d)
		then
			table.insert(list, d)
		end
	end
	for _, word in ipairs(prefer or PadNav.PREFER) do
		for _, b in ipairs(list) do
			if textOf(b):find(word, 1, true) == 1 then
				return b
			end
		end
	end
	table.sort(list, function(a, b)
		local pa, pb = a.AbsolutePosition, b.AbsolutePosition
		if pa.Y ~= pb.Y then
			return pa.Y < pb.Y
		end
		return pa.X < pb.X
	end)
	return list[1]
end

-- deps = { GuiService, UserInputService, RunService?, resolve = fn() -> (contexte|nil, bouton|nil, racine|nil),
--          onBack = fn(contexte) -> bool }
function PadNav.new(deps)
	local self = setmetatable({}, PadNav)
	self.deps = deps
	self.context = nil
	self.owned = nil -- dernier objet selectionne PAR CE MODULE (jamais de retrait d'une selection posee ailleurs)
	self.memory = {} -- contexte -> bouton selectionne en le quittant (restaure au retour)
	return self
end

function PadNav:IsPad(): boolean
	local uis = self.deps.UserInputService
	local ok, last = pcall(function()
		return uis:GetLastInputType()
	end)
	return ok and PadNav.isGamepad(last)
end

function PadNav:Select(obj)
	local gs = self.deps.GuiService
	if obj ~= nil and not PadNav.usable(obj) then
		obj = nil
	end
	self.owned = obj
	pcall(function()
		if obj ~= nil then
			gs.AutoSelectGuiEnabled = true
		end
		gs.SelectedObject = obj
	end)
end

-- Recalcule la selection. A appeler a chaque changement d'ecran (et periodiquement par Start).
function PadNav:Sync()
	local gs = self.deps.GuiService
	local current = gs.SelectedObject
	if not self:IsPad() then
		-- souris / clavier / tactile : aucune selection laissee par ce module
		if self.owned ~= nil and current == self.owned then
			self:Select(nil)
		end
		self.owned = nil
		self.context = nil
		return
	end
	local context, target, root = self.deps.resolve()
	if context ~= self.context then
		if self.context ~= nil and current ~= nil then
			self.memory[self.context] = current -- selection du contexte quitte (restauree au retour)
		end
		self.context = context
		if context ~= nil then
			local remembered = self.memory[context]
			self.memory[context] = nil
			if remembered ~= nil and PadNav.usable(remembered) then
				target = remembered
			end
		end
		self:Select(context and target or nil)
		return
	end
	if context == nil then
		if current ~= nil and current == self.owned then
			self:Select(nil) -- en course : A redevient le saut
		end
		return
	end
	if not PadNav.usable(current) then
		self:Select(target) -- selection perdue (B natif, bouton cache, panneau redessine) : bouton principal
	elseif root ~= nil and not PadNav.inside(current, root) then
		-- retour v103 (IMPL-BOUTONS) : la navigation native de Roblox ignore les voiles ; la selection sortie du panneau
		-- ouvert (vers une tuile du bateau cachee DERRIERE la carte du guide ou la pause) revient a son bouton principal
		self:Select(target)
	elseif current ~= self.owned then
		self.owned = current -- le joueur a deplace la selection a la croix : on la suit
	end
end

-- B : ferme le panneau ou refuse le revive. Retourne vrai si l'appui a ete utilise.
function PadNav:Back(): boolean
	if not self:IsPad() or self.context == nil then
		return false
	end
	local used = self.deps.onBack(self.context) == true
	if used then
		self.memory[self.context] = nil
		self:Sync()
	end
	return used
end

-- Branche les evenements (B, changement de type d'entree, filet periodique). Retourne self.
function PadNav:Start()
	local uis, rs = self.deps.UserInputService, self.deps.RunService
	uis.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.ButtonB then
			self:Back()
		end
	end)
	pcall(function()
		uis.LastInputTypeChanged:Connect(function()
			self:Sync()
		end)
	end)
	if rs then
		local acc = 0
		rs.Heartbeat:Connect(function(dt)
			acc += dt
			if acc >= PadNav.SYNC_PERIOD then
				acc = 0
				self:Sync()
			end
		end)
	end
	return self
end

return PadNav
