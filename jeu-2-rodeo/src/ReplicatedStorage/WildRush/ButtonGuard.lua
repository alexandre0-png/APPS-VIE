-- ButtonGuard : fiabilite des boutons (retour v103 « les boutons bugent un peu », Jeu-2-Rodeo-IMPL-BOUTONS.md).
--   * anti-rebond par cle (try) : un double clic n'envoie qu'UNE demande au serveur (JOUER, REJOUER, coffre, RECLAMER,
--     seconde chance, pause) ; le serveur reste seul juge, ceci evite seulement les doublons et les messages d'erreur ;
--   * etat « occupe » borne (hold / release / busy) : il se libere TOUJOURS seul apres son delai, meme si la reponse du
--     serveur n'arrive jamais (erreur, remote perdue) : jamais de bouton bloque sur « … » ;
--   * setEnabled : un bouton desactive puis reactive retrouve Active = true (sinon Roblox ne declenche plus Activated a
--     la souris ni au toucher : cause du bouton RECLAMER du calendrier qui ne repondait jamais) ;
--   * passive : un calque decoratif (voile, flash, bandeau) n'intercepte aucun clic ni la selection manette ;
--   * audits « duck typing » (GetChildren, IsA, Visible, Size, ZIndex) : voiles cliquables visibles, boutons dessines
--     sous un fond, boutons de taille nulle. Testables sous Lune avec de faux objets (tests/boutons.luau).
-- Aucune regle de jeu ici.
local ButtonGuard = {}
ButtonGuard.__index = ButtonGuard

-- Fenetres d'anti-rebond (s) par action. Assez courtes pour ne jamais gener un joueur qui reclique expres.
ButtonGuard.WINDOW = {
	Run = 1.0, -- JOUER / REJOUER / BOSS / Jouer d'un panneau : une seule demande de depart
	Chest = 1.5, -- coffre gratuit
	Claim = 2.5, -- RECLAMER une mission (par mission)
	Revive = 1.0, -- seconde chance en pieces / Robux
	Pause = 0.5, -- pause / reprise
}
-- Delai maximal d'un etat « occupe » sans reponse du serveur (s) : au-dela, le bouton est rendu.
ButtonGuard.HOLD = 6

local function nowOf(self)
	local ok, t = pcall(self.clock)
	return (ok and type(t) == "number") and t or 0
end

-- clock : fonction () -> secondes (os.clock par defaut ; injectee par les tests).
function ButtonGuard.new(clock)
	return setmetatable({ clock = clock or os.clock, last = {}, held = {} }, ButtonGuard)
end

-- Anti-rebond : vrai (et note l'instant) si `key` n'a pas servi depuis `window` s ; faux sinon (demande ignoree).
function ButtonGuard:try(key, window)
	local t = nowOf(self)
	local w = tonumber(window) or ButtonGuard.WINDOW[key] or 0.5
	local last = self.last[key]
	if last ~= nil and t - last < w and t >= last then
		return false
	end
	self.last[key] = t
	return true
end

-- Oublie l'anti-rebond de `key` (ex. le serveur a repondu : un nouveau clic est permis tout de suite).
function ButtonGuard:reset(key)
	self.last[key] = nil
end

-- Etat occupe : vrai si `key` vient d'etre pris ; faux s'il l'etait deja (demande en cours). Libere seul apres timeout.
function ButtonGuard:hold(key, timeout)
	if self:busy(key) then
		return false
	end
	self.held[key] = nowOf(self) + (tonumber(timeout) or ButtonGuard.HOLD)
	return true
end

function ButtonGuard:release(key)
	self.held[key] = nil
end

-- Vrai tant que `key` est occupe et que son delai n'est pas depasse (un etat expire est efface).
function ButtonGuard:busy(key)
	local deadline = self.held[key]
	if deadline == nil then
		return false
	end
	if nowOf(self) >= deadline then
		self.held[key] = nil
		return false
	end
	return true
end

-- ===== proprietes des objets d'interface (pcall : propriete absente sur un faux objet ou une ancienne version) =====

local function set(obj, prop, value)
	pcall(function()
		obj[prop] = value
	end)
end

-- Bouton actif / desactive : Active suit l'etat (Roblox ne declenche Activated que si Active = true), couleur au survol.
function ButtonGuard.setEnabled(button, enabled)
	local on = enabled ~= false
	set(button, "Active", on)
	set(button, "AutoButtonColor", on)
	return button
end

-- Calque decoratif : n'avale aucun clic, n'est jamais selectionne a la manette.
function ButtonGuard.passive(obj)
	set(obj, "Active", false)
	set(obj, "Selectable", false)
	set(obj, "Interactable", false)
	return obj
end

-- ===== audits (tests, diagnostic) =====

local function isA(obj, class)
	local ok, yes = pcall(function()
		return obj:IsA(class)
	end)
	return ok and yes == true
end

local function get(obj, prop)
	local ok, v = pcall(function()
		return obj[prop]
	end)
	if not ok then
		return nil
	end
	return v -- (false garde : Visible = false)
end

local function isButton(obj)
	return isA(obj, "GuiButton") or isA(obj, "TextButton") or isA(obj, "ImageButton")
end
ButtonGuard.isButton = isButton

-- Taille en pixels d'un objet d'apres sa chaine de parents (UDim2 : echelle * parent + decalage). viewW/viewH : ecran.
function ButtonGuard.pixelSize(obj, viewW, viewH)
	local chain = {}
	local node = obj
	while node ~= nil and isA(node, "GuiObject") do
		table.insert(chain, 1, node)
		node = get(node, "Parent")
	end
	local w, h = viewW, viewH
	for _, n in ipairs(chain) do
		local s = get(n, "Size")
		if s ~= nil then
			w = s.X.Scale * w + s.X.Offset
			h = s.Y.Scale * h + s.Y.Offset
		end
	end
	return w, h
end

-- Visible a l'ecran : l'objet et tous ses parents d'interface sont visibles.
function ButtonGuard.shown(obj)
	local node = obj
	while node ~= nil and isA(node, "GuiObject") do
		if get(node, "Visible") == false then
			return false
		end
		node = get(node, "Parent")
	end
	return node ~= nil
end

local function walk(root, fn)
	local function rec(node)
		for _, c in ipairs(node:GetChildren()) do
			fn(c)
			rec(c)
		end
	end
	if root then
		rec(root)
	end
end

-- Calques non-boutons VISIBLES, Active = true, couvrant au moins `frac` (0,5) de l'ecran et absents de `allow`
-- ({ [Name] = true }) : chacun avale tous les clics en dessous de lui.
function ButtonGuard.blockingLayers(root, viewW, viewH, allow, frac)
	local out = {}
	local need = (frac or 0.5) * viewW * viewH
	walk(root, function(obj)
		if
			isA(obj, "GuiObject")
			and not isButton(obj)
			and get(obj, "Active") == true
			and ButtonGuard.shown(obj)
			and not (allow and allow[get(obj, "Name")])
		then
			local w, h = ButtonGuard.pixelSize(obj, viewW, viewH)
			if w * h >= need then
				table.insert(out, obj)
			end
		end
	end)
	return out
end

-- Boutons visibles dont le ZIndex est plus bas que celui d'un de leurs parents d'interface : sous un ScreenGui en
-- ZIndexBehavior Global, ils sont DESSINES DERRIERE ce fond (visibles a travers, ou caches).
function ButtonGuard.buriedButtons(root)
	local out = {}
	walk(root, function(obj)
		if isButton(obj) and ButtonGuard.shown(obj) then
			local z = get(obj, "ZIndex") or 1
			local node = get(obj, "Parent")
			while node ~= nil and isA(node, "GuiObject") do
				if (get(node, "ZIndex") or 1) > z then
					table.insert(out, obj)
					break
				end
				node = get(node, "Parent")
			end
		end
	end)
	return out
end

-- Boutons visibles de taille (ou de parent de taille) nulle : impossibles a toucher.
function ButtonGuard.zeroSizeButtons(root, viewW, viewH)
	local out = {}
	walk(root, function(obj)
		if isButton(obj) and ButtonGuard.shown(obj) then
			local w, h = ButtonGuard.pixelSize(obj, viewW, viewH)
			if w < 1 or h < 1 then
				table.insert(out, obj)
			end
		end
	end)
	return out
end

return ButtonGuard
