--!strict
-- GlisseClientRules : décisions PURES du client de glisse (testées sous Lune, aucune API Roblox).
--   settingsFrom    attributs joueur Ski_* (posés par Interface/SettingsApply) -> réglages effectifs de la glisse
--   ridingBlock     contexte où la physique de glisse doit se taire (remontée, siège, verrou de départ, zone, match)
--   blockKind       UN SEUL mécanisme de pause, trois façons : « release » (un autre système déplace le personnage),
--                   « hold » (glisse figée sur place, verrou de départ de course), « walk » (passage à pied)
--   externalMove    le serveur a déplacé le personnage (remontée, départ de course, apparition) : on s'y resynchronise
--   restart*        cycle d'une demande de retour au départ (accusé, refus motivé, délai, chute dans le vide)
--   tutorial*       détection des gestes du tutoriel (virer, freiner, sauter)

local Rules = {}

local function clamp(x: number, a: number, b: number): number
	return if x < a then a elseif x > b then b else x
end

local function finite(x: any): boolean
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

-- Réglages -----------------------------------------------------------------------------------------------------------
-- attrs : table des attributs lus (valeurs quelconques, venant du client). Champs absents ou invalides -> nil
-- (l'appelant garde alors sa valeur courante) ou valeur neutre.
function Rules.settingsFrom(cfg: any, attrs: any): any
	attrs = if type(attrs) == "table" then attrs else {}
	local cc = cfg.camera
	local disc = attrs.Ski_Discipline
	local assist = attrs.Ski_Assist
	local sens = attrs.Ski_CameraSensitivity
	local particles = attrs.Ski_ParticleScale
	local reduceEffects = attrs.Ski_ReduceEffects == true
	return {
		discipline = if type(disc) == "string" and cfg.disciplines[disc] ~= nil then disc else nil,
		assist = if type(assist) == "string" and cfg.assist.levels[assist] ~= nil then assist else nil,
		cameraSensitivity = if finite(sens) then clamp(sens, cc.sensitivityMin, cc.sensitivityMax) else 1,
		reduceCamera = attrs.Ski_ReduceCameraMotion == true,
		-- accessibilité : vibrations de caméra (bosses, réception, vitesse) coupées si Ski_CameraShake vaut false ;
		-- assistance de virage si Ski_TurnAssist vaut true (réglages posés par Interface/SettingsApply)
		cameraShake = attrs.Ski_CameraShake ~= false and attrs.Ski_ReduceCameraMotion ~= true,
		turnAssist = attrs.Ski_TurnAssist == true,
		reduceEffects = reduceEffects,
		-- Ski_ParticleScale inclut déjà la réduction d'effets (Settings.particleScale) ; la réduction coupe en plus
		-- les traces et les effets des autres skieurs
		particleScale = if finite(particles) then clamp(particles, 0, 1) else (if reduceEffects then 0.3 else 1),
	}
end

-- Contexte ---------------------------------------------------------------------------------------------------------
-- info = { onLift, seated, raceLocked, noGlide, inMatch } (booléens). Raison qui suspend la glisse, ou nil.
--   « lift » / « seated » : le serveur (ou un siège) déplace le personnage, la physique ne doit plus écrire la CFrame ;
--   « locked »            : compte à rebours d'une course (attribut RaceLocked) : immobile sur la ligne, glisse prête ;
--   « zone » / « match »  : passage automatique à pied (village, gares, arènes de bataille).
function Rules.ridingBlock(info: any): string?
	if info.onLift then
		return "lift"
	elseif info.seated then
		return "seated"
	elseif info.raceLocked then
		return "locked"
	elseif info.inMatch then
		return "match"
	elseif info.noGlide then
		return "zone"
	end
	return nil
end

local KIND = { lift = "release", seated = "release", locked = "hold", zone = "walk", match = "walk" }

-- Façon de suspendre : nil (aucune suspension), « release », « hold » ou « walk ».
function Rules.blockKind(reason: string?): string?
	return if reason then KIND[reason] or "release" else nil
end

-- Une suspension de zone remet le joueur à pied (contrôles Roblox).
function Rules.blockIsWalk(reason: string?): boolean
	return Rules.blockKind(reason) == "walk"
end

-- La glisse reste installée (figée) pendant une suspension « hold » ; sinon seulement sans suspension.
function Rules.keepsRide(reason: string?): boolean
	local k = Rules.blockKind(reason)
	return k == nil or k == "hold"
end

-- Sortie de suspension : immédiate, sauf en sortie de zone (2 contrôles consécutifs, pas de bascule en bord de zone).
function Rules.exitNeedsConfirm(previous: string?): boolean
	return previous == "zone"
end

-- Recalage PositionCorrected : la CFrame reçue est celle du CORPS (planche de profil) pour les corrections AntiExploit
-- et le retour au départ ; pour les autres déplacements serveur (départ de course, apparition, remontée) son LookVector
-- est la direction de la descente.
local BODY_REASONS = { speed = true, upward = true, teleport = true, glisse_restart = true }
function Rules.correctionIsBody(reason: any): boolean
	return reason == nil or BODY_REASONS[reason] == true
end

-- Déplacement imposé par le serveur entre deux images : la HumanoidRootPart n'est plus là où le contrôleur l'a posée.
-- gap : distance (studs) entre la CFrame écrite à l'image précédente et la CFrame lue ; speed : studs/s ; dt : s.
function Rules.externalMove(cfg: any, gap: number, speed: number, dt: number): boolean
	if not finite(gap) then
		return false
	end
	local n = cfg.net
	return gap > math.max(n.externalMoveMin, (if finite(speed) then speed else 0) * (if finite(dt) then dt else 0) * 3 + 2)
end

-- Retour au départ ---------------------------------------------------------------------------------------------------
function Rules.newRestart(): any
	return { pending = false, sentAt = 0, deniedUntil = -math.huge, voidAsked = false }
end

-- Retour : "send" (envoyer la demande), "local" (sans socle : replacement local), "busy" (réponse attendue),
-- "cooldown" + secondes restantes (refus récent du serveur : message sans renvoyer).
function Rules.requestRestart(f: any, now: number, net: any, hasRemote: boolean): (string, number?)
	if not hasRemote then
		return "local", nil
	end
	if f.pending and now - f.sentAt < net.restartAckTimeout then
		return "busy", nil
	end
	if now < f.deniedUntil then
		return "cooldown", math.max(1, math.ceil(f.deniedUntil - now))
	end
	f.pending = true
	f.sentAt = now
	return "send", nil
end

function Rules.restartAck(f: any)
	f.pending = false
	f.voidAsked = false
end

function Rules.cancelRestart(f: any)
	f.pending = false
	f.voidAsked = false
end

-- Clé de texte (LocaleUI) et paramètres du message d'un refus.
local DENIED = {
	cooldown = "ui.glisse.restart_wait.hint",
	pending = "ui.glisse.restart_wait.hint",
	on_lift = "ui.glisse.restart_lift.hint",
	seated = "ui.glisse.restart_lift.hint",
	in_match = "ui.glisse.restart_competition.hint",
	in_competition = "ui.glisse.restart_competition.hint",
	no_glide_zone = "ui.glisse.restart_zone.hint",
	off_track = "ui.glisse.restart_offtrack.hint",
	not_riding = "ui.glisse.restart_walk.hint",
}
function Rules.deniedMessage(reason: any, wait: any): (string, { [string]: any })
	local key = if type(reason) == "string" then DENIED[reason] else nil
	local s = if finite(wait) then math.max(1, math.ceil(wait :: number)) else 1
	return key or "ui.glisse.restart_denied.hint", { s = s }
end

-- Refus du serveur (GlisseRestartDenied) : plus d'attente ; un délai annoncé bloque les renvois jusqu'à son terme.
function Rules.restartDenied(f: any, now: number, reason: any, wait: any): (string, { [string]: any })
	f.pending = false
	if finite(wait) and (wait :: number) > 0 then
		f.deniedUntil = now + math.min(wait :: number, 60)
	end
	return Rules.deniedMessage(reason, wait)
end

-- Chute dans le vide : une seule demande au serveur (qui l'accepte hors piste et sans délai), et la physique continue
-- de tourner (jamais de personnage figé) ; sans réponse, la chute va jusqu'à la hauteur de destruction (réapparition).
-- Retour : true s'il faut envoyer la demande maintenant.
-- retryAfter : nouvel essai possible après ce délai si le premier a été refusé ou est resté sans réponse.
function Rules.voidRescue(f: any, now: number, retryAfter: number?): boolean
	if f.voidAsked and (retryAfter == nil or now - f.sentAt < retryAfter or (f.pending and now - f.sentAt < retryAfter)) then
		return false
	end
	f.voidAsked = true
	f.pending = true
	f.sentAt = now
	return true
end

-- Menu ouvert pendant la glisse (attribut Ski_MenuOpen) -------------------------------------------------------------
-- Pas de pause (multijoueur) : commandes neutralisées et freinage doux, progressif, jusqu'à l'arrêt ; relâché dès la
-- fermeture. m = { level } ; modifie inp en place et le renvoie.
function Rules.newMenuBrake(): any
	return { level = 0 }
end

function Rules.menuInput(m: any, cfg: any, inp: any, menuOpen: boolean, dt: number): any
	local mc = cfg.menuBrake
	dt = if finite(dt) then clamp(dt, 0, 0.1) else 0
	if not menuOpen then
		m.level = 0
		return inp
	end
	m.level = math.min(mc.max, m.level + mc.ramp * dt)
	inp.steer = 0
	inp.tuck = 0
	inp.spin = 0
	inp.jump = false
	inp.brake = math.max(inp.brake or 0, m.level)
	return inp
end

-- Tutoriel -----------------------------------------------------------------------------------------------------------
function Rules.newTutorial(): any
	return { turn = 0, brake = 0, last = {} :: { [string]: number }, clock = 0 }
end

-- inp : entrée de l'image (steer, brake) ; st : état physique (grounded, speed, crashed) ; events : événements physiques.
-- Retour : actions à notifier (« turn », « brake », « jump »), chacune au plus toutes les tc.renotify secondes.
function Rules.tutorialUpdate(t: any, cfg: any, inp: any, st: any, dt: number, events: { any }): { string }
	local tc = cfg.tutorial
	local out = {}
	dt = if finite(dt) then clamp(dt, 0, 0.1) else 0
	t.clock += dt
	local function emit(name: string)
		local prev = t.last[name]
		if prev == nil or t.clock - prev >= tc.renotify then
			t.last[name] = t.clock
			table.insert(out, name)
		end
	end
	local riding = st ~= nil and st.grounded and not st.crashed
	local speed = if st and finite(st.speed) then st.speed else 0
	if riding and math.abs(inp.steer or 0) >= tc.turnInput and speed >= tc.turnMinSpeed then
		t.turn += dt
	else
		t.turn = math.max(0, t.turn - dt)
	end
	if t.turn >= tc.turnHold then
		t.turn = 0
		emit("turn")
	end
	-- à la vitesse d'un débutant, le frein arrête les skis en 0,4 s : le geste commencé en glissant continue de compter à l'arrêt
	if riding and (inp.brake or 0) >= tc.brakeInput and (speed >= tc.brakeMinSpeed or t.brake > 0) then
		t.brake += dt
	else
		t.brake = math.max(0, t.brake - dt)
	end
	if t.brake >= tc.brakeHold then
		t.brake = 0
		emit("brake")
	end
	for _, e in events do
		if e.type == "jump" then
			emit("jump")
		end
	end
	return out
end

return Rules
