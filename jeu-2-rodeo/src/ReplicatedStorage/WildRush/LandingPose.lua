-- LandingPose : animation d'ATTERRISSAGE en selle (PURE, sans service Roblox, testee sous Lune : tests/atterrissage.luau).
-- Quand le cavalier se pose (fin du tir du canon, atterrissage sur un animal apres un saut, retour en selle), la monture
-- s'ecrase un instant sous le poids (compression : elle descend et pique legerement du nez), le cavalier s'enfonce dans la
-- selle avec un leger retard (genoux plies, buste en avant) puis rebondit un peu (buste rejete en arriere) avant de
-- reprendre sa pose de course. Une petite poussiere part du sol au premier contact (le client la dessine).
-- Courbe : sinusoide amortie c(t) = exp(-Decay t) sin(2 pi Freq t), nulle a t = 0 (aucun a-coup au declenchement), pic de
-- compression a ~0,11 s, petit rebond (~15 % du pic) puis fondu exact a 0 en fin de Duration (aucun a-coup a la fin).
-- COSMETIQUE et LOCAL : n'agit que sur ce que RideFX dessine (pivot de la monture, racine et joints du cavalier) ; ni la
-- position serveur, ni les collisions, ni la capture, ni la camera (qui suit RideFX.Focus, calcule AVANT ces decalages).
local LandingPose = {}

-- Amp : amplitude relative ; Duration : s ; Dust : intensite de la poussiere (0 = aucune).
LandingPose.Kinds = {
	cannon = { Amp = 1.0, Duration = 0.7, Dust = 1.0 }, -- arrivee du tir du canon : la plus marquee
	mount = { Amp = 0.8, Duration = 0.6, Dust = 0.8 }, -- atterrissage sur un nouvel animal (rebond SwitchTime du serveur)
	remount = { Amp = 0.6, Duration = 0.55, Dust = 0.6 }, -- retour en selle (entrainement, reapparition)
}
LandingPose.Freq = 2.2 -- Hz de l'oscillation amortie
LandingPose.Decay = 6 -- 1/s
LandingPose.FadeTime = 0.15 -- s : fondu final vers 0
LandingPose.RiderLag = 0.05 -- s : le cavalier suit la monture avec un leger retard (inertie)
LandingPose.PendingMax = 1.0 -- s : un atterrissage demande sans monture visible expire (repli : rien n'est joue)
LandingPose.Dedupe = 0.2 -- s : deux demandes rapprochees (remote + detection) ne rejouent pas l'animation

-- Amplitudes a Amp = 1 (studs et radians), toutes petites : lisible sans jamais sortir le cavalier de sa selle.
LandingPose.MountDrop = 0.55 -- la monture descend (ecrasement)
LandingPose.MountPitch = -0.07 -- nez vers le bas (l'avant encaisse)
LandingPose.RiderDrop = 0.4 -- enfoncement supplementaire du cavalier dans la selle
LandingPose.Waist = -0.3 -- buste en avant a la compression (negatif = en avant, convention RideAnim)
LandingPose.Knee = -0.35 -- genoux plus plies
LandingPose.Hip = 0.25 -- cuisses serrees
LandingPose.Crouch = 1 -- poids de la flexion des pattes d'un rig (AnimalAnimator, attribut local WRLand)

local function finite(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

function LandingPose.new()
	return { T = nil, Kind = nil, Amp = 0, Duration = 0, Pending = nil, PendingAge = 0, Started = 0 }
end

function LandingPose.kind(name: any)
	return LandingPose.Kinds[name] or LandingPose.Kinds.mount
end

-- Courbe normalisee (pic ~1, rebond negatif, nulle hors [0, duration]).
function LandingPose.curve(t: number, duration: number): number
	t, duration = finite(t, -1), finite(duration, 0)
	if t <= 0 or t >= duration then
		return 0
	end
	local w = 2 * math.pi * LandingPose.Freq
	local c = math.exp(-LandingPose.Decay * t) * math.sin(w * t)
	local left = duration - t
	if left < LandingPose.FadeTime then
		local k = left / LandingPose.FadeTime
		c *= k * k * (3 - 2 * k)
	end
	-- normalisation : le pic theorique de exp(-a t) sin(w t) est atteint a t* = atan(w / a) / w
	local tp = math.atan(w / LandingPose.Decay) / w
	local peak = math.exp(-LandingPose.Decay * tp) * math.sin(w * tp)
	return c / peak
end

-- Demande d'atterrissage (remote Mounted / Remount / Cannon, ou detection de RideFX). L'animation demarre au prochain
-- step ou la monture est visible (ready). Retourne true si la demande est retenue.
function LandingPose.request(s, kindName: string?): boolean
	local k = LandingPose.kind(kindName)
	if s.T ~= nil and s.T < LandingPose.Dedupe and k.Amp <= s.Amp then
		return false -- deja en cours (meme atterrissage signale deux fois)
	end
	if s.Pending and LandingPose.kind(s.Pending).Amp > k.Amp then
		return false -- une demande plus forte attend deja
	end
	s.Pending, s.PendingAge = kindName or "mount", 0
	return true
end

function LandingPose.active(s): boolean
	return s.T ~= nil
end

local ZERO = {
	Active = false,
	Started = false,
	MountDrop = 0,
	MountPitch = 0,
	RiderDrop = 0,
	Waist = 0,
	Knee = 0,
	Hip = 0,
	Crouch = 0,
	Dust = 0,
}

-- Avance de dt. ready = la monture est visible et posee par RideFX. Retourne la table de decalages (Started = premier pas :
-- le client lance la poussiere une seule fois, Dust = intensite).
function LandingPose.step(s, dt: number, ready: boolean)
	dt = math.clamp(finite(dt, 0), 0, 0.1)
	local started = false
	if s.Pending then
		if ready then
			local k = LandingPose.kind(s.Pending)
			s.Kind, s.Amp, s.Duration, s.T = s.Pending, k.Amp, k.Duration, 0
			s.Pending = nil
			s.Started += 1
			started = true
		else
			s.PendingAge += dt
			if s.PendingAge > LandingPose.PendingMax then
				s.Pending = nil -- repli : aucune monture, rien n'est joue
			end
		end
	end
	if s.T == nil then
		return ZERO
	end
	if not started then
		s.T += dt
	end
	if s.T >= s.Duration then
		s.T, s.Kind, s.Amp = nil, nil, 0
		return ZERO
	end
	local a = s.Amp
	local cm = LandingPose.curve(s.T, s.Duration)
	local cr = LandingPose.curve(s.T - LandingPose.RiderLag, s.Duration)
	local out = s.Out or {}
	s.Out = out
	out.Active = true
	out.Started = started
	out.MountDrop = LandingPose.MountDrop * a * cm
	out.MountPitch = LandingPose.MountPitch * a * cm
	out.RiderDrop = LandingPose.RiderDrop * a * cr
	out.Waist = LandingPose.Waist * a * cr
	out.Knee = LandingPose.Knee * a * math.max(cr, 0)
	out.Hip = LandingPose.Hip * a * math.max(cr, 0)
	out.Crouch = LandingPose.Crouch * a * math.max(cm, 0)
	out.Dust = started and LandingPose.kind(s.Kind).Dust or 0
	return out
end

-- Flexion des pattes d'un rig pendant la compression (w = 0..1) : avant vers l'avant, arriere vers l'arriere (pattes
-- ecartees, le corps s'affaisse), tete basse. Angles AJOUTES a la pose d'AnimProfiles (radians, axe X des Motor6D J_*).
LandingPose.CrouchAngles = {
	LegFL = 0.32,
	LegFR = 0.32,
	ArmL = 0.32,
	ArmR = 0.32,
	LegBL = -0.28,
	LegBR = -0.28,
	LegL = -0.22,
	LegR = -0.22,
	Head = -0.18,
	Neck = -0.12,
}

function LandingPose.crouch(w: number): { [string]: number }
	w = math.clamp(finite(w, 0), 0, 1)
	local out = {}
	if w <= 0 then
		return out
	end
	for group, angle in pairs(LandingPose.CrouchAngles) do
		out[group] = angle * w
	end
	return out
end

return LandingPose
