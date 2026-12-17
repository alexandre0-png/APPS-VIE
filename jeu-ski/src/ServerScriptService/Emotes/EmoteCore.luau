--!strict
-- EmoteCore : décisions serveur des emotes, SANS dépendance Roblox (testé sous Lune par tests/emotes.luau).
-- Le glue Roblox (lecture du personnage, attributs, boucle) est dans init.luau ; tout arrive ici par `deps` :
--   now() -> secondes ; data(player) -> inventory?, equipped? (nil si profil non chargé) ;
--   state(player) -> état du joueur pour EmoteRules (alive, seated, grounded, speed, glisseState, onLift…) ;
--   publish(player, itemId, seq) / clear(player) : écrivent / effacent les attributs du personnage.
-- Un seul écrivain : ce module décide, `publish` et `clear` ne sont appelés que d'ici.

local Core = {}
Core.__index = Core

function Core.new(cfg: any, rules: any, deps: any)
	return setmetatable({
		cfg = cfg,
		rules = rules,
		deps = deps,
		lastAt = {} :: { [any]: number },
		seq = {} :: { [any]: number },
		active = {} :: { [any]: any }, -- player -> { id, endsAt, overSince }
		played = 0,
		refused = {} :: { [string]: number },
		journal = {} :: { any },
		journalHead = 0,
	}, Core)
end

local function note(self: any, kind: string, player: any, id: string?, reason: string?)
	local entry = { t = self.deps.now(), user = self.deps.userId(player), kind = kind, id = id, reason = reason }
	local size = self.cfg.JournalSize
	self.journalHead = (self.journalHead % size) + 1
	self.journal[self.journalHead] = entry
end

-- Demande d'un joueur. Retour : ok, raison de refus (jamais renvoyée au client : refus silencieux, compté).
function Core:request(player: any, slot: any): (boolean, string?)
	local d = self.deps
	local inventory, equipped = d.data(player)
	if inventory == nil or equipped == nil then
		self.refused.no_profile = (self.refused.no_profile or 0) + 1
		return false, "no_profile"
	end
	local now = d.now()
	local ok, reason, id = self.rules.check(self.cfg, {
		slot = slot,
		equipped = equipped,
		inventory = inventory,
		state = d.state(player),
		now = now,
		lastAt = self.lastAt[player],
	})
	if not ok then
		local r = reason or "unknown"
		self.refused[r] = (self.refused[r] or 0) + 1
		-- un refus de cooldown est du bruit normal (double appui) : jamais journalisé ; le reste l'est
		if r ~= "cooldown" then
			note(self, "refuse", player, id, r)
		end
		return false, r
	end
	local def = self.cfg.Defs[id :: string]
	self.lastAt[player] = now
	local seq = (self.seq[player] or 0) + 1
	self.seq[player] = seq
	self.active[player] = { id = id, endsAt = now + def.duration, overSince = nil }
	self.played += 1
	note(self, "play", player, id, nil)
	d.publish(player, id :: string, seq)
	return true, nil
end

local function stop(self: any, player: any, reason: string)
	local a = self.active[player]
	if a == nil then
		return
	end
	self.active[player] = nil
	note(self, "end", player, a.id, reason)
	self.deps.clear(player)
end

-- Appelé ~4 fois par seconde tant qu'un emote est actif : fin de durée, ou état qui interdit de continuer.
function Core:tick()
	local now = self.deps.now()
	for player, a in self.active do
		if now >= a.endsAt then
			stop(self, player, "done")
		else
			local state = self.deps.state(player)
			local fast = self.rules.stateBlock(self.cfg, state, true) == "fast"
			if fast and a.overSince == nil then
				a.overSince = now
			elseif not fast then
				a.overSince = nil
			end
			if self.rules.shouldStop(self.cfg, state, a.overSince, now) then
				stop(self, player, "interrupted")
			end
		end
	end
end

function Core:hasActive(): boolean
	return next(self.active) ~= nil
end

-- Mort du personnage, déconnexion, respawn : état effacé sans toucher aux attributs (le personnage disparaît).
function Core:forget(player: any)
	self.active[player] = nil
end

-- Départ du joueur : plus aucune trace (cooldown compris).
function Core:remove(player: any)
	self.active[player] = nil
	self.lastAt[player] = nil
	self.seq[player] = nil
end

function Core:stats(): any
	local activeCount = 0
	for _ in self.active do
		activeCount += 1
	end
	return { played = self.played, active = activeCount, refused = table.clone(self.refused) }
end

-- Derniers événements du journal, du plus ancien au plus récent.
function Core:recent(): { any }
	local out = {}
	local size = self.cfg.JournalSize
	for i = 1, size do
		local e = self.journal[((self.journalHead + i - 1) % size) + 1]
		if e then
			table.insert(out, e)
		end
	end
	return out
end

return Core
