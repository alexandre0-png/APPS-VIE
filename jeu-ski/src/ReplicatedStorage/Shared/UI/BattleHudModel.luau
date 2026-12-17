--!strict
-- Shared/UI/BattleHudModel : état d'affichage du combat de neige (HUD), PUR et testé sous Lune.
-- Entrées : événements `BattleEvent` du serveur (non fiables : validés ici) ; sorties : vue (vie, munitions, score, killfeed,
-- projectiles à dessiner, marqueurs de touche, zone). Le client n'a AUCUNE autorité : tout ce qui est affiché vient du serveur,
-- sauf la prédiction visuelle de la trajectoire (formule partagée SnowBallistics) et la jauge de charge locale.

local Model = {}
Model.__index = Model

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function vec(p: any): any
	if type(p) == "table" or typeof(p) == "Vector3" then
		if isFinite(p.X) and isFinite(p.Y) and isFinite(p.Z) then
			return { X = p.X, Y = p.Y, Z = p.Z }
		end
	end
	return nil
end

-- cfg : Config/Competitions.Battle ; hud : Config/Competitions.BattleHud ; ballistics : Shared/SnowBallistics (injecté : modèle pur).
function Model.new(cfg: any, hud: any, me: string, ballistics: any)
	return setmetatable({
		cfg = cfg,
		hud = hud,
		me = me,
		ballistics = ballistics,
		projectiles = {}, -- [id] = { id, owner, origin, vel, t0 }
		order = {},
		killfeed = {},
		hitMarkers = {}, -- { t, kill }
		impacts = {}, -- { pos, reason, t } consommés par les effets
		damageFlashes = {}, -- { t, from?, fromPos? }
		damageNumbers = {}, -- { t, pos, damage, kill } : chiffres flottants des coups portés par moi
		banner = nil, -- { kind, t, round?, winner? }
		status = nil, -- dernier état personnel du serveur
		dead = false,
		inMatch = false,
		lastThrowAt = -math.huge,
	}, Model)
end

local function trim(list: { any }, max: number)
	while #list > max do
		table.remove(list, 1)
	end
end

-- Applique un événement serveur. now = horloge serveur (GetServerTimeNow).
function Model:onEvent(ev: any, now: number)
	if type(ev) ~= "table" or type(ev.type) ~= "string" then
		return
	end
	local t = ev.type
	if t == "status" then
		self.inMatch = ev.phase == "running" or ev.phase == "countdown" or ev.phase == "intermission"
		if not self.inMatch then
			self.status = nil
			return
		end
		self.status = {
			phase = ev.phase,
			hp = if isFinite(ev.hp) then math.clamp(ev.hp, 0, 10000) else 0,
			maxHp = if isFinite(ev.maxHp) and ev.maxHp > 0 then ev.maxHp else self.cfg.MaxHealth,
			ammo = if isFinite(ev.ammo) then math.max(0, ev.ammo) else 0,
			maxAmmo = if isFinite(ev.maxAmmo) and ev.maxAmmo > 0 then ev.maxAmmo else self.cfg.Snowball.MaxAmmo,
			alive = ev.alive ~= false,
			protectedUntil = if isFinite(ev.protectedUntil) then ev.protectedUntil else nil,
			respawnAt = if isFinite(ev.respawnAt) then ev.respawnAt else nil,
			score = if isFinite(ev.score) then ev.score else 0,
			scores = if type(ev.scores) == "table" then ev.scores else {},
			faction = ev.faction,
			team = ev.team,
			round = if isFinite(ev.round) then ev.round else 1,
			rounds = if isFinite(ev.rounds) then ev.rounds else 1,
			roundEndsAt = if isFinite(ev.roundEndsAt) then ev.roundEndsAt else nil,
			scoreLimit = if isFinite(ev.scoreLimit) then ev.scoreLimit else nil,
			ring = if type(ev.ring) == "table" and isFinite(ev.ring.X) and isFinite(ev.ring.Z) and isFinite(ev.ring.radius) then { X = ev.ring.X, Z = ev.ring.Z, radius = ev.ring.radius } else nil,
			zones = if type(ev.zones) == "table" then ev.zones else nil,
		}
		self.dead = not self.status.alive
	elseif t == "throw" then
		local origin, v0 = vec(ev.origin), vec(ev.vel)
		if not origin or not v0 or type(ev.owner) ~= "string" or not isFinite(ev.id) then
			return
		end
		if not self.projectiles[ev.id] then
			table.insert(self.order, ev.id)
		end
		self.projectiles[ev.id] = { id = ev.id, owner = ev.owner, origin = origin, vel = v0, t0 = if isFinite(ev.at) then ev.at else now }
		while #self.order > self.hud.MaxVisibleProjectiles do
			self.projectiles[table.remove(self.order, 1)] = nil
		end
	elseif t == "impact" then
		self.projectiles[ev.id] = nil
		for i, id in self.order do
			if id == ev.id then
				table.remove(self.order, i)
				break
			end
		end
		local p = vec(ev.pos)
		if p then
			table.insert(self.impacts, { pos = p, reason = if type(ev.reason) == "string" then ev.reason else "world", t = now })
			trim(self.impacts, self.hud.MaxImpacts)
		end
	elseif t == "hit" then
		if ev.attacker == self.me then
			table.insert(self.hitMarkers, { t = now, kill = false })
			local at = vec(ev.pos)
			if at and isFinite(ev.damage) then
				table.insert(self.damageNumbers, { t = now, pos = at, damage = math.floor(math.clamp(ev.damage, 0, 9999) + 0.5) })
				trim(self.damageNumbers, 8)
			end
		end
		if ev.victim == self.me then
			table.insert(self.damageFlashes, { t = now, from = ev.attacker, fromPos = vec(ev.from) })
			trim(self.damageFlashes, 4)
		end
		trim(self.hitMarkers, 6)
	elseif t == "eliminated" then
		table.insert(self.killfeed, {
			killer = if type(ev.killer) == "string" then ev.killer else nil,
			victim = if type(ev.victim) == "string" then ev.victim else "?",
			t = now,
			counted = ev.counted == true,
		})
		trim(self.killfeed, self.hud.KillfeedMax)
		if ev.killer == self.me then
			table.insert(self.hitMarkers, { t = now, kill = true })
		end
		if ev.victim == self.me then
			self.dead = true
		end
	elseif t == "respawn" then
		if ev.player == self.me then
			self.dead = false
		end
	elseif t == "go" or t == "round_start" then
		self.banner = { kind = t, t = now, round = if isFinite(ev.round) then ev.round else 1 }
	elseif t == "round_end" then
		local wins = {}
		if type(ev.wins) == "table" then
			for f, n in ev.wins do
				if isFinite(n) then
					wins[tostring(f)] = math.floor(n)
				end
			end
		end
		self.banner = { kind = t, t = now, round = ev.round, winner = ev.winner, wins = wins }
	elseif t == "recovered" then
		if ev.player == self.me then
			self.banner = { kind = t, t = now }
		end
	elseif t == "ended" then
		self.banner = { kind = t, t = now, reason = ev.reason }
		self.projectiles, self.order = {}, {}
	elseif t == "zone_captured" or t == "zone_lost" or t == "zone_neutral" then
		table.insert(self.killfeed, { zone = ev.zone, kind = t, faction = ev.faction, t = now })
		trim(self.killfeed, self.hud.KillfeedMax)
	end
end

-- Supprime ce qui a expiré (killfeed, marqueurs, projectiles, bannière) ; appelé à chaque image.
function Model:expire(now: number)
	local h = self.hud
	local function purge(list: { any }, ttl: number)
		local i = 1
		while i <= #list do
			if now - list[i].t > ttl then
				table.remove(list, i)
			else
				i += 1
			end
		end
	end
	purge(self.killfeed, h.KillfeedSeconds)
	purge(self.hitMarkers, h.HitMarkerSeconds)
	purge(self.damageFlashes, math.max(h.DamageFlashSeconds, h.HurtArrowSeconds))
	purge(self.damageNumbers, h.DamageNumberSeconds)
	purge(self.impacts, h.ImpactSeconds)
	if self.banner and now - self.banner.t > (if self.banner.kind == "round_end" then h.RoundEndBannerSeconds else h.BannerSeconds) then
		self.banner = nil
	end
	-- projectiles : durée de vie maximale (le serveur envoie l'impact ; secours si le message est perdu)
	local i = 1
	while i <= #self.order do
		local p = self.projectiles[self.order[i]]
		if not p or now - p.t0 > self.cfg.Snowball.MaxLifetime + 0.5 then
			self.projectiles[self.order[i]] = nil
			table.remove(self.order, i)
		else
			i += 1
		end
	end
end

-- Positions à dessiner : { { id, owner, pos } }.
function Model:projectilePositions(now: number): { any }
	local out = {}
	for _, id in self.order do
		local p = self.projectiles[id]
		if p then
			local dt = math.clamp(now - p.t0, 0, self.cfg.Snowball.MaxLifetime)
			table.insert(out, { id = id, owner = p.owner, pos = self.ballistics.positionAt(p.origin, p.vel, dt, self.cfg.Snowball) })
		end
	end
	return out
end

-- Peut-on lancer ? (confort : le serveur revalide cadence, munitions, état). Retour : ok, raison.
function Model:canThrow(now: number): (boolean, string?)
	local s = self.status
	if not s or s.phase ~= "running" then
		return false, "not_running"
	end
	if self.dead or not s.alive then
		return false, "dead"
	end
	if now - self.lastThrowAt < self.cfg.Snowball.FireCooldown then
		return false, "cooldown"
	end
	if s.ammo < 1 then
		return false, "no_ammo"
	end
	return true
end

function Model:markThrown(now: number)
	self.lastThrowAt = now
end

-- Charge ∈ [0, 1] après `held` secondes de pression.
function Model.charge(held: number, hud: any): number
	if not isFinite(held) or held <= 0 then
		return 0
	end
	return math.clamp(held / hud.ChargeSeconds, 0, 1)
end

-- Direction de visée unitaire (rayon caméra) ; nil si invalide. Le serveur renormalise et revalide.
function Model.aimDirection(dir: any): any
	local d = vec(dir)
	if not d then
		return nil
	end
	local len = math.sqrt(d.X * d.X + d.Y * d.Y + d.Z * d.Z)
	if len < 1e-6 then
		return nil
	end
	return { X = d.X / len, Y = d.Y / len, Z = d.Z / len }
end

-- Fraction de vie (0..1) pour la barre.
function Model:healthFraction(): number
	local s = self.status
	if not s or s.maxHp <= 0 then
		return 0
	end
	return math.clamp(s.hp / s.maxHp, 0, 1)
end

-- Secondes avant la réapparition (0 si en vie).
function Model:respawnIn(now: number): number
	local s = self.status
	if not self.dead or not s or not s.respawnAt then
		return 0
	end
	return math.max(0, s.respawnAt - now)
end

-- Direction d'où vient un coup, en degrés relatifs à la caméra : 0 = devant, 90 = à droite, 180 = derrière, -90 = à gauche.
-- look = direction horizontale de la caméra ; me / from = positions monde (X, Z). nil si la direction est indéterminée.
function Model.bearing(lookX: number, lookZ: number, meX: number, meZ: number, fromX: number, fromZ: number): number?
	local dx, dz = fromX - meX, fromZ - meZ
	local dl, ll = math.sqrt(dx * dx + dz * dz), math.sqrt(lookX * lookX + lookZ * lookZ)
	if not (isFinite(dl) and isFinite(ll)) or dl < 1e-6 or ll < 1e-6 then
		return nil
	end
	dx, dz, lookX, lookZ = dx / dl, dz / dl, lookX / ll, lookZ / ll
	-- sens horaire vu de dessus (Roblox : X vers la droite, Z vers l'avant-arrière) : produit vectoriel / scalaire
	local cross = lookX * dz - lookZ * dx
	local dot = lookX * dx + lookZ * dz
	return math.deg(math.atan2(cross, dot))
end

return Model
