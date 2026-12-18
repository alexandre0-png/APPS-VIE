--!strict
-- AnimTakeover : prise de contrôle PROPRE des Motor6D d'un personnage (comptage de références, restauration exacte).
-- Logique pure : les opérations Roblox sont injectées (`ops`) par StarterPlayerScripts/Anim/AnimBinding, ce qui permet de la tester sous Lune.
-- ops = { disable(key) -> état précédent, restore(key, état), stopTracks(key), connect(key) -> déconnecteur, mark(key, bool) }
-- Contrat : premier `acquire` -> coupe le script Animate (mémorise Enabled), arrête les pistes de l'Animator et surveille les nouvelles
-- pistes ; dernier `release` (ou `destroy` quand le personnage disparaît) -> restaure Animate tel qu'il était (jamais activé s'il était coupé
-- avant nous), déconnecte, retire le marquage. Un respawn crée un autre personnage : l'ancienne entrée est détruite avec lui.
local AnimTakeover = {}
AnimTakeover.__index = AnimTakeover

function AnimTakeover.new(ops: any): any
	return setmetatable({ ops = ops, entries = {} :: { [any]: any } }, AnimTakeover)
end

function AnimTakeover:acquire(key: any): boolean
	local e = self.entries[key]
	if e == nil then
		e = { refs = 0 }
		e.prev = self.ops.disable(key)
		self.ops.stopTracks(key)
		e.disconnect = self.ops.connect(key)
		self.ops.mark(key, true)
		self.entries[key] = e
	end
	e.refs += 1
	return true
end

function AnimTakeover:release(key: any)
	local e = self.entries[key]
	if e == nil then
		return
	end
	e.refs -= 1
	if e.refs <= 0 then
		self:destroy(key)
	end
end

-- Fin immédiate (personnage détruit ou remplacé) : restaure sans tenir compte du nombre de références.
function AnimTakeover:destroy(key: any)
	local e = self.entries[key]
	if e == nil then
		return
	end
	self.entries[key] = nil
	if e.disconnect then
		e.disconnect()
	end
	self.ops.restore(key, e.prev)
	self.ops.mark(key, false)
end

function AnimTakeover:held(key: any): boolean
	return self.entries[key] ~= nil
end

return AnimTakeover
