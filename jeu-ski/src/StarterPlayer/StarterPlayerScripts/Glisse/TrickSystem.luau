--!strict
-- TrickSystem (client) : commandes de figures et retour visuel. Le score affiché ici est INDICATIF (même règles que le
-- serveur, GlisseTricks) ; le score qui compte est mesuré par le serveur (FreestyleService) et renvoyé par
-- FreestyleResult. Aucune valeur de score n'est envoyée au serveur : seulement l'annonce d'un grab (GlisseTrickGrab).
--
-- Commandes : maintenir Figure (Maj gauche / R1 / bouton tactile « Figure ») en l'air -> le virage devient rotation.
-- Grab (F / B / bouton tactile « Grab ») maintenu en l'air ; le grab dépend de la direction : avant = nose,
-- arrière = tail, gauche = mute, droite = indy, neutre = method.

local TrickSystem = {}
TrickSystem.__index = TrickSystem

function TrickSystem.new(cfg: any, Tricks: any, Runtime: any): any
	return setmetatable({
		cfg = cfg,
		Tricks = Tricks,
		Runtime = Runtime,
		session = Tricks.newSession(cfg.tricks),
		grab = nil :: string?,
		grabHold = 0,
		grabWasHeld = false,
		airGrab = nil :: string?,
		airGrabHold = 0,
		time = 0,
		remoteGrab = nil :: RemoteEvent?,
		onText = nil :: ((string) -> ())?,
	}, TrickSystem)
end

local function grabFromDirection(raw: any, steer: number): string
	if raw.up or (raw.stickY or 0) > 0.5 then
		return "nose"
	elseif raw.down or (raw.stickY or 0) < -0.5 then
		return "tail"
	elseif steer < -0.5 then
		return "mute"
	elseif steer > 0.5 then
		return "indy"
	end
	return "method"
end

-- À appeler avant GlissePhysics.step. Modifie `inp` (rotation de figure) et met à jour le grab. raw : Controls:read().
function TrickSystem:update(raw: any, inp: any, state: any, dt: number)
	self.time += dt
	local airborne = not state.grounded and not state.crashed
	if airborne and raw.trick then
		inp.spin = inp.steer -- le virage devient rotation de figure
		inp.steer = 0
	end
	self.Runtime.setSpin(inp.spin or 0)
	-- grab : choisi à l'appui, tenu tant que la touche l'est, uniquement en l'air
	if raw.grab and airborne then
		if not self.grabWasHeld then
			self.grab = grabFromDirection(raw, inp.steer)
			self.grabHold = 0
		end
		self.grabHold += dt
		self.Runtime.setGrab(self.grab)
	elseif self.grab then
		self:_releaseGrab()
	end
	self.grabWasHeld = raw.grab == true
end

function TrickSystem:_releaseGrab()
	if self.grab and self.grabHold > 0 then
		if self.airGrab == nil then
			self.airGrab, self.airGrabHold = self.grab, self.grabHold
		end
		if self.remoteGrab then
			self.remoteGrab:FireServer(self.grab, math.clamp(self.grabHold, 0, self.cfg.freestyle.grabRemoteMaxHold))
		end
	end
	self.grab = nil
	self.grabHold = 0
	self.Runtime.setGrab(nil)
end

local function describe(trick: any): string
	local parts = {}
	if trick.switch then
		table.insert(parts, "Switch")
	end
	if trick.spin > 0 then
		table.insert(parts, tostring(trick.spin))
	end
	if trick.grab then
		table.insert(parts, string.upper(string.sub(trick.grab, 1, 1)) .. string.sub(trick.grab, 2))
	end
	if #parts == 0 then
		table.insert(parts, "Big air")
	end
	return table.concat(parts, " ")
end
TrickSystem.describe = describe

-- Événements physiques de l'image (après GlissePhysics.step).
function TrickSystem:onEvents(events: { any }, _state: any)
	for _, e in events do
		if e.type == "takeoff" then
			self.Tricks.onTakeoff(self.session, self.time)
			self.airGrab, self.airGrabHold = nil, 0
		elseif e.type == "land" then
			if self.grab then
				self:_releaseGrab() -- grab tenu jusqu'à la réception
			end
			if e.misalignIgnored then
				continue -- réception trop lente pour juger : pas de figure (même règle que le serveur)
			end
			local trick = self.Tricks.onLand(self.session, self.time, {
				airTime = e.airTime,
				airYaw = e.airYaw,
				switch = e.switch,
				quality = e.alignQuality,
				grab = self.airGrab,
				grabHold = self.airGrabHold,
			})
			if trick and self.onText then
				local n = #self.session.combo.tricks
				local txt = string.format("%s  +%d", describe(trick), trick.points)
				if n > 1 then
					txt ..= string.format("  (combo ×%.2f)", self.Tricks.comboMult(self.cfg.tricks, n))
				end
				self.onText(txt)
			end
		elseif e.type == "crash" then
			if self.Tricks.comboValue(self.session) > 0 and self.onText then
				self.onText("Combo perdu")
			end
			self.Tricks.onCrash(self.session)
			self.grab = nil
		end
	end
	local banked = self.Tricks.tick(self.session, self.time)
	if banked > 0 and self.onText then
		self.onText(string.format("Combo : %d pts (indicatif)", banked))
	end
end

return TrickSystem
