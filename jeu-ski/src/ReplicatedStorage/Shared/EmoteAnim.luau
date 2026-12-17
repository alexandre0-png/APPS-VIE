--!strict
-- EmoteAnim : poses procédurales des emotes (PURES : aucune dépendance Roblox, testées sous Lune par tests/emotes.luau).
-- sample(kind, t) -> pose | nil (nil hors de [0, durée]).
--   pose.joints[nom] = { rx, ry, rz } angles en radians, convention du personnage R15 (axes du torse : +X droite, +Y haut,
--         +Z arrière ; le personnage regarde vers -Z). Le rendu (EmoteRig) convertit vers le repère de chaque Motor6D, donc
--         le même jeu de poses sert R15 et R6 (R6 n'a ni coudes, ni genoux, ni taille : ces joints sont ignorés).
--   pose.root = { x, y, z } décalage VISUEL du tronc (studs, repère de la HumanoidRootPart) ; pose.cup = tasse visible.
-- Joints canoniques : Root, Waist, Neck, LS, RS (épaules gauche / droite), LE, RE (coudes), LH, RH (hanches), LK, RK (genoux).
-- Signes (à valider dans Studio, comme GlisseAnimator) : épaule droite +Z = bras levé côté droit, gauche -Z ; +X = bras
-- vers l'avant ; coude +X = avant-bras vers l'avant ; genou -X = mollet vers l'arrière ; taille / cou -X = penché en avant.
-- Chaque pose vaut l'identité à t = 0 et à t = durée (fondus d'entrée et de sortie) : aucun saut visuel au départ ni à l'arrêt.

local Anim = {}

local PI = math.pi

local function smooth(a: number, b: number, t: number): number
	if b <= a then
		return if t >= b then 1 else 0
	end
	local u = math.clamp((t - a) / (b - a), 0, 1)
	return u * u * (3 - 2 * u)
end

-- Enveloppe : monte en fadeIn, tient, redescend sur fadeOut avant la fin.
local function env(t: number, d: number, fadeIn: number, fadeOut: number): number
	return smooth(0, fadeIn, t) * (1 - smooth(d - fadeOut, d, t))
end

local function pose(joints: any, root: any?, cup: boolean?): any
	return { joints = joints, root = root or { 0, 0, 0 }, cup = cup == true }
end

local kinds: { [string]: { duration: number, fn: (number) -> any } } = {}

kinds.wave = {
	duration = 2.4,
	fn = function(t)
		local e = env(t, 2.4, 0.3, 0.35)
		local swing = math.sin(t * 11) * 0.5 * e
		return pose({
			RS = { 0.25 * e, 0, 2.35 * e },
			RE = { 0.55 * e, 0, swing },
			Waist = { 0, 0, -0.05 * e },
			Neck = { 0, 0, 0.08 * e },
		})
	end,
}

kinds.cheer = {
	duration = 2.6,
	fn = function(t)
		local e = env(t, 2.6, 0.3, 0.4)
		local hop = math.abs(math.sin(t * 5.5))
		local crouch = (1 - hop) * e
		return pose({
			RS = { 0.1 * e, 0, 2.8 * e },
			LS = { 0.1 * e, 0, -2.8 * e },
			RE = { 0.25 * e, 0, 0 },
			LE = { 0.25 * e, 0, 0 },
			RK = { -0.45 * crouch, 0, 0 },
			LK = { -0.45 * crouch, 0, 0 },
			RH = { 0.2 * crouch, 0, 0 },
			LH = { 0.2 * crouch, 0, 0 },
			Neck = { 0.2 * e, 0, 0 },
		}, { 0, 0.55 * e * hop, 0 })
	end,
}

kinds.bow = {
	duration = 2.2,
	fn = function(t)
		local p = smooth(0, 0.7, t) * (1 - smooth(1.4, 2.2, t))
		return pose({
			Waist = { -0.95 * p, 0, 0 },
			Neck = { -0.25 * p, 0, 0 },
			RS = { 0.2 * p, 0, 0.1 * p },
			LS = { 0.2 * p, 0, -0.1 * p },
			RE = { 0.15 * p, 0, 0 },
			LE = { 0.15 * p, 0, 0 },
		})
	end,
}

kinds.snowangel = {
	duration = 4.0,
	fn = function(t)
		-- couché sur le dos (rotation +π/2 autour de X : la tête part vers l'arrière), puis bras et jambes balayent la neige
		local lie = smooth(0, 0.6, t) * (1 - smooth(3.3, 4.0, t))
		local sweep = math.sin((t - 0.6) * 4.2) * lie
		local k = 0.5 + 0.5 * sweep
		return pose({
			Root = { PI / 2 * lie, 0, 0 },
			RS = { 0, 0, (0.2 + 1.5 * k) * lie },
			LS = { 0, 0, -(0.2 + 1.5 * k) * lie },
			RH = { 0, 0, (0.05 + 0.5 * k) * lie },
			LH = { 0, 0, -(0.05 + 0.5 * k) * lie },
			Neck = { 0.2 * lie, 0, 0 },
		}, { 0, -2.2 * lie, 0 })
	end,
}

kinds.dance = {
	duration = 4.2,
	fn = function(t)
		local e = env(t, 4.2, 0.4, 0.5)
		local beat = t * 6.5
		local s, c = math.sin(beat), math.cos(beat)
		local bounce = 0.5 + 0.5 * c
		return pose({
			Root = { 0, 0.3 * e * s, 0.1 * e * s },
			RS = { 0.3 * e, 0, e * (1.5 + 0.8 * s) },
			LS = { 0.3 * e, 0, -e * (1.5 - 0.8 * s) },
			RE = { 0.6 * e, 0, 0 },
			LE = { 0.6 * e, 0, 0 },
			RK = { -0.5 * e * bounce, 0, 0 },
			LK = { -0.5 * e * (1 - bounce), 0, 0 },
			RH = { 0.2 * e * bounce, 0, 0.12 * e * s },
			LH = { 0.2 * e * (1 - bounce), 0, 0.12 * e * s },
			Neck = { 0, 0, -0.15 * e * s },
		}, { 0, 0.18 * e * math.abs(c), 0 })
	end,
}

kinds.flip = {
	duration = 1.25,
	fn = function(t)
		local u = math.clamp(t / 1.1, 0, 1)
		local spin = u * u * (3 - 2 * u)
		local tuck = smooth(0.1, 0.35, u) * (1 - smooth(0.65, 0.9, u))
		return pose({
			Root = { -2 * PI * spin, 0, 0 },
			RH = { 1.4 * tuck, 0, 0 },
			LH = { 1.4 * tuck, 0, 0 },
			RK = { -1.5 * tuck, 0, 0 },
			LK = { -1.5 * tuck, 0, 0 },
			RS = { 1.5 * tuck, 0, 0.1 * tuck },
			LS = { 1.5 * tuck, 0, -0.1 * tuck },
		}, { 0, 2.8 * 4 * u * (1 - u), 0 })
	end,
}

kinds.toast = {
	duration = 3.0,
	fn = function(t)
		local e = env(t, 3.0, 0.45, 0.5)
		-- trinquer : deux petits coups vers le haut entre 0,9 s et 1,6 s
		local clink = if t > 0.9 and t < 1.6 then math.sin((t - 0.9) * 2 * PI / 0.35) * 0.22 * e else 0
		return pose({
			RS = { 1.45 * e, 0, 0.3 * e },
			RE = { 1.1 * e + clink, 0, 0 },
			Neck = { 0.08 * e, 0, 0 },
			Waist = { 0.04 * e, 0, 0 },
		}, nil, true)
	end,
}

Anim.kinds = kinds

function Anim.duration(kind: string): number?
	local k = kinds[kind]
	return k and k.duration
end

function Anim.sample(kind: string, t: number): any?
	local k = kinds[kind]
	if k == nil or type(t) ~= "number" or t ~= t or t < 0 or t > k.duration then
		return nil
	end
	return k.fn(t)
end

-- Joints canoniques (liste fermée : le rendu ignore tout autre nom).
Anim.Joints = { "Root", "Waist", "Neck", "LS", "RS", "LE", "RE", "LH", "RH", "LK", "RK" }

return Anim
