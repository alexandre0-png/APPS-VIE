--!strict
-- PlayerControls : contrôles de marche par défaut de Roblox (PlayerModule), coupés pendant la glisse et rendus à pied.
-- Résolus UNE fois, au démarrage, dans un fil à part : set() ne suspend jamais (il est appelé depuis PreSimulation). Tant que la
-- résolution est en cours, l'état voulu est retenu puis appliqué ; le joueur garde donc ses contrôles (jamais inerte).
-- Deux emplacements (Workspace.PlayerScriptsUseInputActionSystem) :
--   1. nouveaux scripts : StarterPlayer.PlayerModule.ControlModule (require rend l'instance unique : Enable / Disable) ;
--   2. anciens scripts  : PlayerScripts.PlayerModule, méthode GetControls().
-- Aucun des deux avant TIMEOUT, ou module illisible : échec retenu, jamais retenté (la glisse fonctionne sans).
local PlayerControls = {}
PlayerControls.__index = PlayerControls

PlayerControls.TIMEOUT = 15 -- s
local STEP = 0.1

-- deps = { starterPlayer, playerScripts = () -> Instance?, load = require, spawn, wait, warn }
function PlayerControls.new(deps: any): any
	return setmetatable({ d = deps, controls = nil :: any, status = "pending", wanted = nil :: boolean? }, PlayerControls)
end

local function usable(c: any): boolean
	return type(c) == "table" and type(c.Enable) == "function" and type(c.Disable) == "function"
end

-- Une tentative : contrôles, ou nil (pas encore là) ; `failed` = trouvé mais inutilisable.
local function find(d: any): (any, boolean)
	local pm = d.starterPlayer and d.starterPlayer:FindFirstChild("PlayerModule")
	local control = pm and pm:FindFirstChild("ControlModule")
	if control then
		local ok, c = pcall(d.load, control)
		if ok and usable(c) then
			return c, false
		end
		return nil, true
	end
	local scripts = d.playerScripts()
	local legacy = scripts and scripts:FindFirstChild("PlayerModule")
	if legacy then
		local ok, c = pcall(function()
			return d.load(legacy):GetControls()
		end)
		if ok and usable(c) then
			return c, false
		end
		return nil, true
	end
	return nil, false
end

local function apply(self: any)
	local c = self.controls
	if c then
		pcall(function()
			if self.wanted then
				c:Enable()
			else
				c:Disable()
			end
		end)
	end
end

function PlayerControls:start()
	self.d.spawn(function()
		local waited = 0
		while true do
			local c, failed = find(self.d)
			if c then
				self.controls, self.status = c, "ready"
				if self.wanted == false then
					apply(self) -- la glisse a commencé pendant la recherche ; sinon les contrôles sont déjà actifs
				end
				return
			end
			if failed or waited >= PlayerControls.TIMEOUT then
				self.status = "failed"
				self.d.warn("[Glisse] contrôles de marche introuvables (PlayerModule " .. (if failed then "illisible" else "absent") .. ") : glisse sans les couper")
				return
			end
			self.d.wait(STEP)
			waited += STEP
		end
	end)
end

function PlayerControls:set(enable: boolean)
	self.wanted = enable
	apply(self)
end

return PlayerControls
