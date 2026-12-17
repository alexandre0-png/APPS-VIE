-- ZStack : empilement des panneaux sous un ScreenGui en ZIndexBehavior GLOBAL (cas du ScreenGui « WildRushUI » cree par
-- Instance.new). Retour v95 R11 « la boutique n'a pas de croix pour la quitter » : le panneau de la boutique est a
-- ZIndex 21 et sa croix (comme son titre et ses boutons du pied) restait a ZIndex 1, donc dessinee DERRIERE le panneau.
-- Regle : chaque descendant GuiObject a un ZIndex >= celui de son parent + 1 (les valeurs plus hautes deja posees, par
-- exemple les fenetres de confirmation, sont gardees). Sans effet visible en ZIndexBehavior Sibling.
-- Logique par « duck typing » (GetChildren, IsA, ZIndex) : testable sous Lune avec de faux objets.
local ZStack = {}

local function isGui(obj): boolean
	local ok, yes = pcall(function()
		return obj:IsA("GuiObject")
	end)
	return ok and yes == true
end

local function zOf(obj): number
	local ok, z = pcall(function()
		return obj.ZIndex
	end)
	return (ok and type(z) == "number") and z or 0
end

-- ZIndex qu'un objet doit avoir sous `parent` (jamais plus bas que parent + 1).
function ZStack.want(obj, parent): number
	return math.max(zOf(obj), zOf(parent) + 1)
end

-- Passe complete (ordre de l'arbre) sur les descendants de root. Retourne le nombre d'objets remontes.
function ZStack.fix(root): number
	local n = 0
	local function walk(node)
		for _, child in ipairs(node:GetChildren()) do
			if isGui(child) then
				local z = ZStack.want(child, node)
				if z ~= zOf(child) then
					child.ZIndex = z
					n += 1
				end
			end
			walk(child)
		end
	end
	if root then
		walk(root)
	end
	return n
end

-- Passe immediate + suivi des ajouts (DescendantAdded). Retourne root.
function ZStack.watch(root)
	ZStack.fix(root)
	pcall(function()
		root.DescendantAdded:Connect(function(d)
			if isGui(d) and d.Parent then
				d.ZIndex = ZStack.want(d, d.Parent)
				ZStack.fix(d)
			end
		end)
	end)
	return root
end

return ZStack
