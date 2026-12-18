-- Tests Lune : PadNav (navigation de l'interface a la manette, audit G2). Objets factices seulement : GuiService,
-- UserInputService et boutons sont des tables. NON VERIFIE avec une vraie manette dans Studio (A natif, B natif).
local process = require("@lune/process")
local PadNav = require("../src/StarterPlayer/StarterPlayerScripts/PadNav")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- Arbre d'interface factice --------------------------------------------------------------------------------------------
local CLASSES = {
	ScreenGui = { LayerCollector = true },
	Frame = { GuiObject = true },
	TextButton = { GuiObject = true, GuiButton = true, TextButton = true },
	ImageButton = { GuiObject = true, GuiButton = true },
	PlayerGui = {},
}
local function node(class, name, parent, props)
	local n = { ClassName = class, Name = name, Parent = parent, _children = {} }
	for k, v in pairs(props or {}) do
		n[k] = v
	end
	if class ~= "PlayerGui" and class ~= "ScreenGui" and n.Visible == nil then
		n.Visible = true
	end
	if n.AbsolutePosition == nil then
		n.AbsolutePosition = { X = 0, Y = 0 }
	end
	function n:IsA(c)
		return c == self.ClassName or (CLASSES[self.ClassName] or {})[c] == true
	end
	function n:GetDescendants()
		local out = {}
		local function walk(x)
			for _, ch in ipairs(x._children) do
				table.insert(out, ch)
				walk(ch)
			end
		end
		walk(self)
		return out
	end
	if parent then
		table.insert(parent._children, n)
	end
	return n
end
local function btn(name, text, parent, x, y)
	return node("TextButton", name, parent, { Text = text, AbsolutePosition = { X = x or 0, Y = y or 0 } })
end

local pg = node("PlayerGui", "PlayerGui", nil)
local gui = node("ScreenGui", "WildRushUI", pg, { Enabled = true })
local play = btn("Play", "JOUER", gui, 300, 500)
local zooBtn = btn("Zoo", "ZOO", gui, 20, 500)
local endFrame = node("Frame", "EndScreen", gui, { Visible = false })
local retry = btn("EndRetry", "REJOUER", endFrame, 10, 400)
local hubBtn = btn("EndHub", "RETOUR AU ZOO", endFrame, 200, 400)
local panel = node("Frame", "ZooPanel", gui, { Visible = false })
local closeX = btn("X", "X", panel, 0, 0) -- croix en haut a gauche : jamais choisie
local tab = btn("Tab_menu", "ZOO", panel, 50, 10)
local collect = btn("Collect", "ENCAISSER", panel, 50, 200)
local revive = node("Frame", "Revive", gui, { Visible = false })
local coins = btn("ReviveCoins", "50 PIÈCES", revive, 10, 100)
local skip = btn("ReviveSkip", "X", revive, 0, 0)

-- Services factices
local gs = { SelectedObject = nil, AutoSelectGuiEnabled = false }
local lastInput = "Enum.UserInputType.Gamepad1"
local uis = {
	GetLastInputType = function()
		return lastInput
	end,
}
local screen = "hub" -- etat du jeu simule
local backs = {}
local nav = PadNav.new({
	GuiService = gs,
	UserInputService = uis,
	resolve = function()
		if screen == "hub" then
			return "hub", play
		elseif screen == "zoo" then
			return "zoo", PadNav.pickButton(panel)
		elseif screen == "end" then
			return "end", retry
		elseif screen == "revive" then
			return "revive", coins
		end
		return nil, nil -- en course
	end,
	onBack = function(context)
		table.insert(backs, context)
		if context == "zoo" then
			panel.Visible = false
			screen = "hub"
			return true
		elseif context == "revive" then
			revive.Visible = false
			screen = "run"
			return true
		end
		return false
	end,
})

-- 1. utilitaires purs
check("isGamepad : Gamepad1", PadNav.isGamepad("Enum.UserInputType.Gamepad1"))
check(
	"isGamepad : souris / tactile / clavier = non",
	not PadNav.isGamepad("Enum.UserInputType.MouseButton1")
		and not PadNav.isGamepad("Enum.UserInputType.Touch")
		and not PadNav.isGamepad("Enum.UserInputType.Keyboard")
		and not PadNav.isGamepad(nil)
)
check("usable : bouton visible dans un ScreenGui actif", PadNav.usable(play))
check("usable : parent cache = non", not PadNav.usable(retry))
check("usable : detache = non", not PadNav.usable(node("TextButton", "Lost", nil)))
gui.Enabled = false
check("usable : ScreenGui desactive = non", not PadNav.usable(play))
gui.Enabled = true
panel.Visible = true
check("pickButton : texte prefere (ENCAISSER), jamais la croix", PadNav.pickButton(panel) == collect)
collect.Visible = false
check("pickButton : sinon le plus haut a gauche, hors croix", PadNav.pickButton(panel) == tab)
collect.Visible = true
panel.Visible = false
check("pickButton : panneau cache = rien", PadNav.pickButton(panel) == nil)

-- 2. hub : JOUER selectionne a la manette
nav:Sync()
check("hub : JOUER selectionne a la manette", gs.SelectedObject == play and gs.AutoSelectGuiEnabled == true)

-- 3. panneau : bouton principal, puis B ferme et la selection d'avant revient
gs.SelectedObject = zooBtn -- le joueur est descendu sur ZOO puis a appuye sur A
nav:Sync()
check("hub : le module suit la selection du joueur (ZOO)", gs.SelectedObject == zooBtn)
panel.Visible = true
screen = "zoo"
nav:Sync()
check("panneau : bouton principal selectionne (ENCAISSER)", gs.SelectedObject == collect)
check("B : ferme le panneau", nav:Back() == true and backs[#backs] == "zoo" and panel.Visible == false)
check("fermeture : la selection d'avant revient (ZOO)", gs.SelectedObject == zooBtn)

-- 4. selection perdue (B natif de Roblox) : reposee sur le bouton principal
gs.SelectedObject = nil
nav:Sync()
check("selection perdue : reposee", gs.SelectedObject == zooBtn or gs.SelectedObject == play)

-- 5. course : selection retiree (A redevient le saut), B ne fait rien
screen = "run"
nav:Sync()
check("course : aucune selection (gestes de course intacts)", gs.SelectedObject == nil)
local nBacks = #backs
check("course : B sans effet", nav:Back() == false and #backs == nBacks)

-- 6. « Continuer ? » : seconde chance selectionnee, B refuse
revive.Visible = true
screen = "revive"
nav:Sync()
check("Continuer ? : bouton seconde chance selectionne (pas la croix)", gs.SelectedObject == coins)
check("Continuer ? : B refuse le revive", nav:Back() == true and backs[#backs] == "revive")
check("apres refus : en course, plus de selection", gs.SelectedObject == nil)

-- 7. fin de course : REJOUER
endFrame.Visible = true
screen = "end"
nav:Sync()
check("fin : REJOUER selectionne", gs.SelectedObject == retry)
check("fin : B ne ferme rien (aucun panneau)", nav:Back() == false)

-- 8. souris / tactile : aucune selection laissee par le module ; une selection posee ailleurs n'est pas touchee
lastInput = "Enum.UserInputType.MouseButton1"
nav:Sync()
check("souris : selection du module retiree", gs.SelectedObject == nil)
gs.SelectedObject = hubBtn -- posee par Roblox / un autre script
nav:Sync()
check("souris : selection etrangere conservee", gs.SelectedObject == hubBtn)
check("souris : B ignore", nav:Back() == false)
gs.SelectedObject = nil
lastInput = "Enum.UserInputType.Touch"
nav:Sync()
check("tactile : rien de selectionne", gs.SelectedObject == nil)
-- retour a la manette : selection reposee tout de suite
lastInput = "Enum.UserInputType.Gamepad1"
nav:Sync()
check("retour a la manette : REJOUER reselectionne", gs.SelectedObject == retry)

-- 9. robustesse : GetLastInputType qui leve = pas une manette, jamais d'erreur
local broken = PadNav.new({
	GuiService = { SelectedObject = nil },
	UserInputService = {
		GetLastInputType = function()
			error("indisponible")
		end,
	},
	resolve = function()
		return "hub", play
	end,
	onBack = function()
		return true
	end,
})
check("entree illisible : aucune erreur, aucune selection", pcall(function()
	broken:Sync()
end) and broken.deps.GuiService.SelectedObject == nil)

-- 10. le client ne s'en sert qu'a travers une table (aucune locale racine ajoutee) et branche les contextes attendus
local fs = require("@lune/fs")
local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
check(
	"client : PadNav charge sans locale racine",
	client:find("\nlocal PadNav") == nil and client:find("PadNav", 1, true) ~= nil
)
for _, ctx in ipairs({ '"hub"', '"end"', '"revive"', '"zoo"', '"shop"', '"missions"', '"map"', '"panel"' }) do
	check("client : contexte manette " .. ctx, client:find(ctx, 1, true) ~= nil)
end

print(string.format("padnav : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
