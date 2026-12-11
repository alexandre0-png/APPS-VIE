-- AnimProfiles : poses procedurales des animaux (rotations en radians par groupe d'articulation), sans API Roblox.
-- Repere des rotations (articulation = pivot du groupe, cf. AnimPivots ; avant = -Z, haut = +Y, gauche = +X) :
--   rx > 0 : jambe vers l'avant / tete vers le haut / queue vers le bas ; ry : lacet (secouer la tete, balancer la queue) ;
--   rz > 0 : aile gauche vers le haut (aile droite : signe oppose, deja gere ici).
-- Etats : idle, walk, run, jump, windup, dash, recover, angry, buck, tame.
-- Les groupes absents du modele sont ignores par l'appelant. Module pur : deterministe pour (espece, etat, t, vitesse, graine).
local AnimProfiles = {}

local TAU = math.pi * 2

AnimProfiles.States = { "idle", "walk", "run", "jump", "windup", "dash", "recover", "angry", "buck", "tame" }

-- Archetypes : freq = cycles/s a vitesse max ; leg = amplitude des jambes (rad) ; offs = decalage de phase par jambe ;
-- head, tail, ear = amplitudes de repos ; spine = balancement de la tete en course.
AnimProfiles.Archetypes = {
	Quad = {
		freq = 2.4,
		leg = 0.7,
		offs = { LegFL = 0, LegFR = 0.1, LegBL = 0.5, LegBR = 0.6 },
		head = 0.08,
		tail = 0.35,
		ear = 0.2,
		spine = 0.06,
	},
	Heavy = {
		freq = 1.2,
		leg = 0.45,
		offs = { LegFL = 0, LegBR = 0.25, LegFR = 0.5, LegBL = 0.75 },
		head = 0.08,
		tail = 0.25,
		ear = 0.35,
		spine = 0.05,
	},
	Feline = {
		freq = 2.8,
		leg = 0.85,
		offs = { LegFL = 0, LegFR = 0.08, LegBL = 0.5, LegBR = 0.58 },
		head = 0.07,
		tail = 0.5,
		ear = 0.15,
		spine = 0.1,
	},
	Bird = { freq = 3.2, leg = 0.9, offs = { LegL = 0, LegR = 0.5 }, head = 0.05, tail = 0.2, ear = 0, spine = 0.22 },
	Flyer = { freq = 2.0, leg = 0.5, offs = { LegL = 0, LegR = 0.5 }, head = 0.1, tail = 0.15, ear = 0, spine = 0.1 },
	Reptile = {
		freq = 1.6,
		leg = 0.5,
		offs = { LegFL = 0, LegBR = 0, LegFR = 0.5, LegBL = 0.5 },
		head = 0.05,
		tail = 0.5,
		ear = 0,
		spine = 0.05,
	},
	Primate = {
		freq = 1.8,
		leg = 0.55,
		offs = { LegL = 0, LegR = 0.5, ArmL = 0.5, ArmR = 0 },
		head = 0.1,
		tail = 0,
		ear = 0,
		spine = 0.1,
	},
}

-- Profil par espece : archetype + reglages (freq/leg en multiplicateur, headBias = inclinaison de repos de la tete).
AnimProfiles.Species = {
	Buffalo = { Arch = "Quad", freq = 0.85, leg = 0.85, headBias = -0.2, tail = 1.2 },
	Zebra = { Arch = "Quad", freq = 1.25, leg = 1.0, headBias = 0.05 },
	Giraffe = { Arch = "Quad", freq = 0.7, leg = 0.7, headBias = 0.1, neckLag = 0.25, neck = 0.18 },
	Hyena = { Arch = "Quad", freq = 1.05, leg = 0.9, headBias = -0.22, tail = 0.6 },
	Elephant = { Arch = "Heavy", trunk = 0.45 },
	Rhino = { Arch = "Heavy", headBias = -0.18, freq = 1.2 },
	Lion = { Arch = "Feline", mane = 1 },
	Tiger = { Arch = "Feline" },
	Leopard = { Arch = "Feline", freq = 1.05, headBias = -0.08 },
	Cheetah = { Arch = "Feline", freq = 1.35, leg = 1.15, spine = 1.6 },
	Ostrich = { Arch = "Bird", neck = 0.28 },
	Vulture = { Arch = "Flyer", wing = 0.9 },
	Crocodile = { Arch = "Reptile", tail = 1.4 },
	Gorilla = { Arch = "Primate" },
	LionAncestral = { Arch = "Feline", freq = 0.8, leg = 1.1, headBias = -0.05 },
}

function AnimProfiles.hasProfile(species: string): boolean
	return AnimProfiles.Species[species] ~= nil
end

local function clamp01(x: number): number
	if x ~= x then
		return 0
	end
	return math.max(0, math.min(1, x))
end

local function add(out, group: string, rx: number?, ry: number?, rz: number?)
	local e = out[group]
	if not e then
		e = { rx = 0, ry = 0, rz = 0 }
		out[group] = e
	end
	e.rx += rx or 0
	e.ry += ry or 0
	e.rz += rz or 0
end

-- pose(espece, etat, t, vitesse01, graine) -> { [groupe] = { rx, ry, rz } }
function AnimProfiles.pose(species: string, state: string, t: number, speed01: number, seed: number?)
	local prof = AnimProfiles.Species[species] or AnimProfiles.Species.Buffalo
	local arch = AnimProfiles.Archetypes[prof.Arch]
	local s = clamp01(speed01)
	local ph = ((seed or 0) % 1000) / 1000
	local out = {}
	local fMul, lMul = prof.freq or 1, prof.leg or 1
	local gaitFreq = arch.freq * fMul * (0.55 + 0.75 * s)
	local moving = state == "walk" or state == "run" or state == "dash"
	local amp = 0
	if moving then
		amp = arch.leg * lMul * (0.4 + 0.6 * s)
		if state == "walk" then
			amp *= 0.55
			gaitFreq *= 0.6
		elseif state == "dash" then
			amp *= 1.25
			gaitFreq *= 1.3
		end
	end
	local g = t * gaitFreq + ph

	-- Jambes et bras : marche/galop
	if moving then
		for group, off in pairs(arch.offs) do
			local sign = 1
			add(out, group, sign * amp * math.sin((g + off) * TAU), 0, 0)
		end
	end

	-- Tete, cou, queue, oreilles : balancement de repos ou de course
	local headBias = prof.headBias or 0
	local sw = math.sin((g * 2) * TAU)
	local tailAmp = arch.tail * (prof.tail or 1)
	local spine = arch.spine * (prof.spine or 1)
	add(out, "Head", headBias + (moving and spine * sw or arch.head * math.sin(t * 0.7 * TAU + ph * TAU)), 0, 0)
	add(out, "Neck", (prof.neck or 0) * math.sin((g * 2 + (prof.neckLag or 0)) * TAU) * (moving and 1 or 0.3), 0, 0)
	add(out, "Tail", moving and -0.15 or 0, tailAmp * math.sin(t * (moving and 3.5 or 1.3) * TAU * 0.5 + ph * TAU), 0)
	if arch.ear > 0 then
		local flick = math.max(0, math.sin(t * 0.45 * TAU + ph * 7)) ^ 6 -- battement bref et rare
		add(out, "EarL", 0, 0, arch.ear * (flick + 0.15 * math.sin(g * TAU)))
		add(out, "EarR", 0, 0, -arch.ear * (flick + 0.15 * math.sin(g * TAU + 1)))
		if prof.Arch == "Heavy" then
			add(out, "EarL", 0, arch.ear * math.sin(t * 1.1 * TAU + ph * TAU), 0)
			add(out, "EarR", 0, -arch.ear * math.sin(t * 1.1 * TAU + ph * TAU), 0)
		end
	end
	if prof.trunk then
		add(
			out,
			"Trunk",
			prof.trunk * 0.4 * math.sin(t * 0.8 * TAU + ph * TAU) + (moving and 0.15 * math.sin(g * 2 * TAU) or 0),
			0.15 * math.sin(t * 0.5 * TAU),
			0
		)
	end
	if prof.wing then
		local flap = (moving or state == "jump" or state == "buck") and 1 or 0.12
		local w = prof.wing * flap * math.sin(t * 3.2 * TAU + ph * TAU)
		add(out, "WingL", 0, 0, w)
		add(out, "WingR", 0, 0, -w)
	end

	-- Etats ponctuels
	if state == "jump" then
		for _, grp in ipairs({ "LegFL", "LegFR", "ArmL", "ArmR" }) do
			add(out, grp, 0.85, 0, 0)
		end
		for _, grp in ipairs({ "LegBL", "LegBR", "LegL", "LegR" }) do
			add(out, grp, -0.7, 0, 0)
		end
		add(out, "Head", 0.25, 0, 0)
		add(out, "Neck", 0.2, 0, 0)
		add(out, "Tail", 0.3, 0, 0)
	elseif state == "windup" then
		-- gratte le sol (patte avant gauche), tete basse
		local paw = math.max(0, math.sin(t * 9 * TAU * 0.5 + ph * TAU))
		add(out, "LegFL", 0.2 + 0.7 * paw, 0, 0)
		add(out, "LegL", 0.2 + 0.7 * paw, 0, 0)
		add(out, "Head", -0.35, 0, 0)
		add(out, "Tail", 0, 0.5 * math.sin(t * 8 * TAU * 0.5), 0)
	elseif state == "dash" then
		add(out, "Head", 0.1, 0, 0)
		add(out, "Neck", 0.12, 0, 0)
		add(out, "Tail", 0.35, 0, 0)
	elseif state == "recover" then
		add(out, "Head", 0, 0.45 * math.sin(t * 14 * TAU * 0.5), 0)
		add(out, "Tail", 0, 0.4 * math.sin(t * 6 * TAU * 0.5), 0)
	elseif state == "angry" then
		add(out, "Head", -0.1, 0.35 * math.sin(t * 16 * TAU * 0.5), 0)
		add(out, "Tail", 0, 0.7 * math.sin(t * 10 * TAU * 0.5), 0)
		add(out, "LegFL", 0.4 * math.max(0, math.sin(t * 8 * TAU * 0.5)), 0, 0)
	elseif state == "buck" then
		-- se cabre : avant leve, arriere pousse en arriere
		for _, grp in ipairs({ "LegFL", "LegFR", "ArmL", "ArmR" }) do
			add(out, grp, 1.0, 0, 0)
		end
		for _, grp in ipairs({ "LegBL", "LegBR", "LegL", "LegR" }) do
			add(out, grp, -0.5, 0, 0)
		end
		add(out, "Neck", 0.5, 0, 0)
		add(out, "Head", 0.35, 0, 0)
		add(out, "Tail", 0.6, 0.3 * math.sin(t * 12 * TAU * 0.5), 0)
	elseif state == "tame" then
		add(out, "Head", 0, 0.5 * math.sin(t * 12 * TAU * 0.5), 0)
		for _, grp in ipairs({ "LegFL", "LegFR", "LegBL", "LegBR", "LegL", "LegR" }) do
			add(out, grp, 0.3 * math.sin(t * 10 * TAU * 0.5 + (grp == "LegFR" and 1 or 0)), 0, 0)
		end
	end
	return out
end

-- Etat d'animation d'un animal sauvage a partir de son comportement (mode de charge, vitesse laterale en studs/s).
function AnimProfiles.stateFromBehaviour(mode: string?, vx: number?): string
	if mode == "windup" or mode == "dash" or mode == "recover" then
		return mode
	end
	local v = math.abs(vx or 0)
	if v > 6 then
		return "run"
	elseif v > 0.5 then
		return "walk"
	end
	return "idle"
end

return AnimProfiles
