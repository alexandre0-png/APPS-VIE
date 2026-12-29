--!strict
-- GlissePose : animation procédurale pure de la glisse (R15). Calcule, à partir de l'état physique, des angles par
-- articulation ; l'adaptateur Roblox (GlisseAnimator) les applique aux Motor6D.Transform.
-- Aucune animation de catalogue n'est utilisée (aucun asset tiers ; le module d'animation du dépôt concerne les
-- animaux du Jeu 2 et n'est pas réutilisable pour un humanoïde).
--
-- Conventions R15 (C0/C1 alignés sur les axes des pièces) : rotation X = flexion avant/arrière.
-- Signes regroupés dans SIGNS pour être corrigés en un seul endroit si le test Studio révèle une inversion.

local Pose = {}

local SIGNS = {
	hip = 1, -- X+ : cuisse vers l'avant
	knee = -1, -- X- : tibia vers l'arrière
	ankle = 1,
	waist = -1, -- corrigé : le personnage regarde -Z, donc une rotation X+ penche le buste vers l'ARRIÈRE ; X- vers l'avant (vérifié par tests/animkit.luau via AnimRig.fk)
	shoulder = 1,
}
Pose.SIGNS = SIGNS

local function clamp(x: number, a: number, b: number): number
	if x < a then
		return a
	elseif x > b then
		return b
	end
	return x
end

local function finiteOr0(x: any): number
	if type(x) ~= "number" or x ~= x or x == math.huge or x == -math.huge then
		return 0
	end
	return x
end

local function smooth(cur: number, target: number, rate: number, dt: number): number
	return cur + (target - cur) * (1 - math.exp(-rate * dt))
end

function Pose.new(): any
	return { crouch = 0.25, lean = 0, wobbleT = 0, impactCrouch = 0 }
end

-- Retourne { joints = { [nom] = { x, y, z } }, rootDrop = studs, crouch = 0..1 }.
function Pose.update(p: any, cfg: any, s: any, discipline: string, dt: number): any
	local pc = cfg.pose
	dt = clamp(finiteOr0(dt), 0, 0.1)
	local board = discipline == "snowboard"

	-- Flexion : base, recherche de vitesse, charge d'ollie, amortissement des impacts, bosses
	local target = pc.crouchBase + (pc.crouchTuck - pc.crouchBase) * clamp(finiteOr0(s.tuck), 0, 1)
	target = math.max(target, pc.crouchCharge * clamp(finiteOr0(s.jumpCharge), 0, 1))
	if s.skidding or s.plowing then
		target = math.max(target, 0.5)
	end
	if not s.grounded then
		target = math.max(0.35, target * 0.8)
		-- salto : position groupée (genoux à la poitrine) tant que la rotation est rapide
		local fr = math.abs(finiteOr0(s.flipRate))
		if fr > 1 then
			target = math.max(target, clamp(0.55 + fr * 0.06, 0, pc.crouchFlip))
		end
	end
	p.impactCrouch = math.max(p.impactCrouch - dt * 2.5, clamp(finiteOr0(s.lastImpact) * pc.crouchImpactGain, 0, 0.6))
	target = clamp(target + p.impactCrouch + finiteOr0(s.bumpOffset) * 0.25, 0, 1)
	p.crouch = smooth(p.crouch, target, pc.crouchRate, dt)

	p.lean = smooth(p.lean, clamp(finiteOr0(s.bank), -pc.leanMax, pc.leanMax), pc.leanRate, dt)
	p.wobbleT += dt
	local wobble = math.sin(p.wobbleT * 11) * pc.wobbleAmount * (1 - clamp(finiteOr0(s.stability), 0, 1))

	local c = p.crouch
	local hip = 0.9 * c * SIGNS.hip
	local knee = 1.6 * c * SIGNS.knee
	local ankle = 0.6 * c * SIGNS.ankle
	local waist = (0.25 + 0.35 * c) * SIGNS.waist
	local joints: { [string]: { number } } = {}

	if s.crashed then
		-- recroquevillé, bras protecteurs
		joints.LeftHip = { 1.2 * SIGNS.hip, 0, 0.2 }
		joints.RightHip = { 1.2 * SIGNS.hip, 0, -0.2 }
		joints.LeftKnee = { 1.8 * SIGNS.knee, 0, 0 }
		joints.RightKnee = { 1.8 * SIGNS.knee, 0, 0 }
		joints.Waist = { 0.6 * SIGNS.waist, 0, 0 }
		joints.LeftShoulder = { 2.2 * SIGNS.shoulder, 0, 0.3 }
		joints.RightShoulder = { 2.2 * SIGNS.shoulder, 0, -0.3 }
		return { joints = joints, rootDrop = 1.2, crouch = 1 }
	end

	if board then
		-- de profil : jambes écartées, buste tourné vers l'avant de la planche, bras d'équilibre
		local lead = cfg.disciplines.snowboard.stanceSide or 1
		if s.switch then
			lead = -lead -- l'autre bout mène : buste et regard se retournent, sans à-coup
		end
		p.side = smooth(p.side or lead, lead, 8, dt)
		local side = p.side
		joints.LeftHip = { hip, 0, 0.28 }
		joints.RightHip = { hip, 0, -0.28 }
		joints.LeftKnee = { knee, 0, 0 }
		joints.RightKnee = { knee, 0, 0 }
		joints.LeftAnkle = { ankle, 0, -0.28 }
		joints.RightAnkle = { ankle, 0, 0.28 }
		-- l'inclinaison planche (carre talons / orteils) passe par le buste : roulis ~ avant/arrière du corps
		joints.Waist = { waist + p.lean * side * 0.6, side * 0.5, wobble }
		joints.Neck = { 0, side * 0.9, 0 }
		joints.LeftShoulder = { 0.3, 0, 0.9 + p.lean * 0.4 }
		joints.RightShoulder = { 0.3, 0, -0.9 + p.lean * 0.4 }
		joints.LeftElbow = { 0.4, 0, 0 }
		joints.RightElbow = { 0.4, 0, 0 }
	else
		-- face à la pente : jambes parallèles, angulation (genoux dans le virage, buste droit), bras devant (bâtons)
		local ang = p.lean * 0.5
		joints.LeftHip = { hip, 0, ang }
		joints.RightHip = { hip, 0, ang }
		joints.LeftKnee = { knee, 0, 0 }
		joints.RightKnee = { knee, 0, 0 }
		joints.LeftAnkle = { ankle, 0, -ang }
		joints.RightAnkle = { ankle, 0, -ang }
		joints.Waist = { waist, 0, -p.lean * 0.4 + wobble }
		local tuckArms = clamp(finiteOr0(s.tuck), 0, 1)
		joints.LeftShoulder = { (0.5 + 0.6 * tuckArms) * SIGNS.shoulder, 0, 0.25 }
		joints.RightShoulder = { (0.5 + 0.6 * tuckArms) * SIGNS.shoulder, 0, -0.25 }
		joints.LeftElbow = { 0.7 + 0.5 * tuckArms, 0, 0 }
		joints.RightElbow = { 0.7 + 0.5 * tuckArms, 0, 0 }
	end
	return { joints = joints, rootDrop = 1.1 * c, crouch = c }
end

-- Avatar R6 (6 pièces, ni genou, ni coude, ni taille). Les angles R15 ne se transposent pas : une cuisse fléchie sans genou
-- lèverait les skis. Le buste se penche AUTOUR DES HANCHES (RootJoint) et les jambes compensent : elles restent d'aplomb, skis à
-- plat, à hauteur constante (rootDrop ignoré). Retour : { torso, legL, legR, armL, armR, neck } en { x, y, z } (rad), les jambes
-- étant données dans le repère du CORPS (l'adaptateur retire la rotation du buste).
function Pose.toR6(out: any, crashed: boolean?): any
	local j = out.joints
	local function get(name: string): { number }
		return j[name] or { 0, 0, 0 }
	end
	local waist = get("Waist")
	local spread = if crashed then 0 else math.max(0, get("LeftHip")[3]) * (if j.Neck then 0.5 else 0) -- planche : jambes écartées
	local fold = if crashed then 0.9 * SIGNS.hip else 0
	local armL, armR = get("LeftShoulder"), get("RightShoulder")
	return {
		torso = { waist[1], waist[2], waist[3] },
		legL = { fold, 0, spread },
		legR = { fold, 0, -spread },
		armL = { armL[1], armL[2], armL[3] },
		armR = { armR[1], armR[2], armR[3] },
		neck = get("Neck"),
	}
end

return Pose
