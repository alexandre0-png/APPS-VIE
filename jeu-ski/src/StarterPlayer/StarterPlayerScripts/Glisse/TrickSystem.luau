--!strict
-- TrickSystem (client) : commandes de figures et retour visuel. Le score affiché ici est INDICATIF (même règles que le
-- serveur, GlisseTricks) ; le score qui compte est mesuré par le serveur (FreestyleService) et renvoyé par
-- FreestyleResult. Aucune valeur de score n'est envoyée au serveur : seulement l'annonce d'un grab (GlisseTrickGrab).
--
-- Commandes : maintenir Figure (Maj gauche / R1 / bouton tactile « Figure ») en l'air -> le virage devient rotation,
-- avant / arrière (Z-S, flèches, stick) deviennent salto (avant = frontflip, arrière = backflip).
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
		grabSent = false, -- saisie en cours déjà annoncée au serveur
		airGrab = nil :: string?,
		airGrabHold = 0,
		time = 0,
		remoteGrab = nil :: RemoteEvent?,
		Grind = nil :: any, -- GlisseGrind (points d'un grind, mêmes règles que le serveur)
		-- retours (HUD) : figure réussie, combo validé (encaissé), combo perdu (chute)
		onTrick = nil :: ((any, any) -> ())?,
		onComboBanked = nil :: ((number) -> ())?,
		onComboLost = nil :: ((number) -> ())?,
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
	inp.flip = 0
	if airborne and raw.trick then
		inp.spin = inp.steer -- le virage devient rotation de figure
		inp.steer = 0
		local y = raw.stickY or 0
		if raw.down or y < -0.5 then
			inp.flip = 1 -- arrière : backflip
		elseif raw.up or y > 0.5 then
			inp.flip = -1 -- avant : frontflip
		end
	end
	self.Runtime.setSpin(inp.spin or 0)
	-- grab : choisi à l'appui, tenu tant que la touche l'est, uniquement en l'air
	if raw.grab and airborne then
		if not self.grabWasHeld then
			self.grab = grabFromDirection(raw, inp.steer)
			self.grabHold = 0
			self.grabSent = false
		end
		self.grabHold += dt
		self.Runtime.setGrab(self.grab)
		-- Annonce au serveur dès que le maintien minimal est atteint, PENDANT le vol : le serveur n'accepte une saisie
		-- qu'en l'air et voit la réception avant le client (seuil de hauteur). Envoyée à la réception, l'annonce d'une
		-- saisie tenue jusqu'au sol arrivait trop tard et la saisie affichée n'était pas comptée dans le score.
		if not self.grabSent and self.grab and self.grabHold >= self.cfg.tricks.grabMinHold then
			self:_announceGrab()
		end
	elseif self.grab then
		self:_releaseGrab()
	end
	self.grabWasHeld = raw.grab == true
end

-- Une seule annonce par saisie (le serveur refuse la deuxième : « already_grabbed »).
function TrickSystem:_announceGrab()
	if self.grabSent or not self.grab then
		return
	end
	self.grabSent = true
	if self.remoteGrab then
		self.remoteGrab:FireServer(self.grab, math.clamp(self.grabHold, 0, self.cfg.freestyle.grabRemoteMaxHold))
	end
end

function TrickSystem:_releaseGrab()
	if self.grab and self.grabHold > 0 then
		if self.airGrab == nil then
			self.airGrab, self.airGrabHold = self.grab, self.grabHold
		end
		self:_announceGrab() -- relâchée avant le maintien minimal : annoncée ici (ne comptera pas, comme avant)
	end
	self.grab = nil
	self.grabHold = 0
	self.Runtime.setGrab(nil)
end

-- Nom de figure (vocabulaire international du freestyle : identique dans toutes les langues).
local function describe(trick: any): string
	local parts = {}
	if trick.switch then
		table.insert(parts, "Switch")
	end
	local f = trick.flips or 0
	if f ~= 0 then
		table.insert(parts, (if math.abs(f) >= 2 then "Double " else "") .. (if f > 0 then "Backflip" else "Frontflip"))
	end
	if trick.spin > 0 then
		table.insert(parts, tostring(trick.spin))
	end
	if trick.grab then
		table.insert(parts, string.upper(string.sub(trick.grab, 1, 1)) .. string.sub(trick.grab, 2))
	end
	if trick.grind then
		table.insert(parts, string.format("%s %.1f s", if trick.grindKind == "box" then "Boxslide" else "Railslide", trick.grind))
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
				airFlip = e.airFlip,
				switch = e.switch,
				quality = e.alignQuality,
				grab = self.airGrab,
				grabHold = self.airGrabHold,
			})
			if trick and self.onTrick then
				local n = #self.session.combo.tricks
				self.onTrick(trick, {
					name = describe(trick),
					count = n,
					mult = self.Tricks.comboMult(self.cfg.tricks, n),
					value = self.Tricks.comboValue(self.session),
				})
			end
		elseif e.type == "grind_end" and self.Grind then
			-- même délai par rail que le serveur (FreestyleValidator) : un rail repris trop tôt ne rapporte rien
			self.railLast = self.railLast or {}
			local last = self.railLast[e.railId]
			local pts = if last and self.time - last < self.cfg.grind.railCooldown then 0 else self.Grind.points(self.cfg, e.duration, e.kind)
			if e.duration >= self.cfg.grind.minDuration then
				self.railLast[e.railId] = self.time
			end
			local trick = self.Tricks.onGrind(self.session, self.time, e.duration, e.kind, pts)
			if trick and self.onTrick then
				local n = #self.session.combo.tricks
				self.onTrick(trick, {
					name = describe(trick),
					count = n,
					mult = self.Tricks.comboMult(self.cfg.tricks, n),
					value = self.Tricks.comboValue(self.session),
				})
			end
		elseif e.type == "crash" then
			local lost = self.Tricks.comboValue(self.session)
			if lost > 0 and self.onComboLost then
				self.onComboLost(lost)
			end
			self.Tricks.onCrash(self.session)
			self.grab = nil
			self.Runtime.setGrab(nil)
		end
	end
	local banked = self.Tricks.tick(self.session, self.time)
	if banked > 0 and self.onComboBanked then
		self.onComboBanked(banked)
	end
end

return TrickSystem
