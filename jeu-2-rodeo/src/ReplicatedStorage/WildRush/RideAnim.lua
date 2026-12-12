-- RideAnim : animation PROCEDURALE (pure, sans service Roblox) de la monture du joueur et de son cavalier.
-- Entrees par image : etat de monture (attribut AnimState pose par le serveur : idle run jump angry buck...), vitesse 0..1,
-- colere 0..1. Sorties : inclinaison / roulis de la monture (balancement de course, cabrage au saut, ruade a l'atterrissage et
-- au changement de monture) et pose assise du cavalier (angles de joints R15, en radians, bornes).
-- Tout est local et cosmetique : le serveur reste seul maitre de la position et des collisions.
-- SECOUSSE (colere pleine, attribut de monture « Tantrum ») : cabrage puis ruades et tremblement du corps pendant
-- TANTRUM_TIME s, enveloppe douce (montee/descente), frequences basses (<= 8 Hz) : jamais de repliement a 60 images/s.
-- Agitation (Anger01) : leger tremblement a 6 Hz (l'ancien sin(Phase * 23) montait a ~50 Hz et se repliait image par image).
local RideAnim = {}

local K, C = 70, 9.5 -- ressort-amortisseur de l'inclinaison de la monture
local MAX_PITCH, MAX_ROLL = 0.85, 0.35
local MAX_DIP = 0.6
RideAnim.TANTRUM_TIME = 1.2 -- s (meme valeur que Rules.TANTRUM_TIME, cote serveur)
RideAnim.TANTRUM_SHAKE_HZ = 7 -- tremblement du corps pendant la secousse
RideAnim.TANTRUM_ROLL = 0.16 -- rad : amplitude du tremblement (roulis)
RideAnim.AGITATED_HZ = 6 -- tremblement d'agitation (jauge de colere haute)
RideAnim.SEAT_DROP = 1.0 -- studs : le bassin s'enfonce dans la selle (pieds vers les flancs)

function RideAnim.new()
	return {
		Phase = 0,
		A = 0,
		W = 0, -- inclinaison (rad) et vitesse angulaire de la monture
		Dip = 0,
		DipW = 0, -- ecrasement du cavalier a l'atterrissage (studs)
		Prev = "idle",
		BuckT = 0,
		BuckNext = 0,
		Tremor = 0, -- phase du tremblement d'agitation
		TantrumT = nil, -- temps ecoule dans la secousse (nil = aucune)
		TantrumKicks = 0,
		Out = nil,
	}
end

local function num(v, d)
	if type(v) ~= "number" or v ~= v then
		return d
	end
	return v
end

-- Impulsion : cabrage (positif = nez en l'air) ou ruade (negatif).
function RideAnim.kick(s, impulse: number)
	s.W += impulse
end

-- Changement de monture : la nouvelle monture se cabre.
function RideAnim.swap(s)
	RideAnim.kick(s, 5.5)
	s.DipW -= 2
end

-- Enveloppe 0..1 de la secousse a l'instant t (montee 0,15 s, plateau, descente sur les 0,45 dernieres secondes).
function RideAnim.tantrumEnvelope(t: number?): number
	if type(t) ~= "number" or t ~= t or t < 0 or t >= RideAnim.TANTRUM_TIME then
		return 0
	end
	local up = math.min(t / 0.15, 1)
	local down = math.min((RideAnim.TANTRUM_TIME - t) / 0.45, 1)
	return math.min(up, down)
end

-- input = { State = string?, Speed01 = number?, Anger01 = number?, Tantrum = boolean? } ; retourne la table de sortie.
function RideAnim.step(s, dt: number, input)
	dt = math.clamp(num(dt, 0), 0, 0.1)
	input = input or {}
	local state = type(input.State) == "string" and input.State or "run"
	local speed = math.clamp(num(input.Speed01, 0), 0, 1)
	local anger = math.clamp(num(input.Anger01, 0), 0, 1)

	-- transitions : saut = cabrage, atterrissage = ruade + ecrasement du cavalier
	if state == "jump" and s.Prev ~= "jump" then
		RideAnim.kick(s, 4.5)
		s.DipW += 1.5
	elseif s.Prev == "jump" and state ~= "jump" then
		RideAnim.kick(s, -4.0)
		s.DipW -= 3.2
	end
	s.Prev = state

	-- secousse de colere pleine : front montant = cabrage fort, puis ruades alternees toutes les 0,3 s ; duree bornee
	local tantrumOn = input.Tantrum == true
	if tantrumOn and s.TantrumT == nil and not s.TantrumHeld then
		s.TantrumT, s.TantrumKicks = 0, 0
		RideAnim.kick(s, 6)
		s.DipW -= 2.5
	end
	s.TantrumHeld = tantrumOn -- un attribut reste vrai toute la secousse : un seul declenchement par front montant
	local tremble = 0
	if s.TantrumT ~= nil then
		s.TantrumT += dt
		local t = s.TantrumT
		if t >= RideAnim.TANTRUM_TIME then
			s.TantrumT = nil
		else
			local nextKick = 0.3 * (s.TantrumKicks + 1)
			if t >= nextKick and nextKick < RideAnim.TANTRUM_TIME - 0.3 then
				s.TantrumKicks += 1
				RideAnim.kick(s, s.TantrumKicks % 2 == 1 and -4.5 or 4) -- ruade (croupe en l'air) puis cabrage
				s.DipW -= 1.2
			end
			tremble = RideAnim.tantrumEnvelope(t)
				* RideAnim.TANTRUM_ROLL
				* math.sin(t * 2 * math.pi * RideAnim.TANTRUM_SHAKE_HZ)
		end
	end

	-- ruade en continu (changement de monture ou etat « buck ») : impulsions regulieres
	if state == "buck" then
		s.BuckT += dt
		if s.BuckT >= s.BuckNext then
			s.BuckNext = s.BuckT + 0.42
			s.BuckUp = not s.BuckUp
			RideAnim.kick(s, s.BuckUp and 4.5 or -3.5) -- cabrage puis ruade, en alternance
		end
	else
		s.BuckT, s.BuckNext = 0, 0
	end

	-- ressort-amortisseur (integration semi-implicite, bornee)
	s.W += (-K * s.A - C * s.W) * dt
	s.A = math.clamp(s.A + s.W * dt, -MAX_PITCH, MAX_PITCH)
	s.DipW += (-90 * s.Dip - 11 * s.DipW) * dt
	s.Dip = math.clamp(s.Dip + s.DipW * dt, -MAX_DIP, MAX_DIP)

	-- balancement de course : cadence et amplitude croissent avec la vitesse ; colere = tremblement
	local running = state ~= "idle" and state ~= "jump"
	s.Phase += dt * (5 + 9 * speed) * (running and 1 or 0.2)
	local gallop = running and speed or speed * 0.3
	local rock = math.sin(s.Phase * 2) * 0.05 * gallop
	s.Tremor = (s.Tremor + dt * 2 * math.pi * RideAnim.AGITATED_HZ) % (2 * math.pi)
	local sway = math.sin(s.Phase) * 0.06 * gallop + math.sin(s.Tremor) * 0.035 * anger * anger + tremble

	local pitch = math.clamp(s.A + rock, -MAX_PITCH, MAX_PITCH)
	local roll = math.clamp(sway, -MAX_ROLL, MAX_ROLL)

	-- cavalier : buste en avant a vitesse elevee, rejete en arriere au cabrage, bras tendus vers les renes
	local lean = -0.1 - 0.28 * speed - 0.55 * s.A - 0.25 * math.sin(s.Phase * 2) * gallop
	local out = s.Out or { Joints = {} }
	s.Out = out
	out.Pitch = pitch
	out.Roll = roll
	out.RiderDip = s.Dip
	out.SeatDrop = RideAnim.SEAT_DROP
	out.Tantrum = s.TantrumT ~= nil
	local j = out.Joints
	local bounce = math.sin(s.Phase * 2) * 0.1 * gallop
	j.Waist = { math.clamp(lean, -0.7, 0.7), 0, -roll * 0.6 }
	j.Neck = { -lean * 0.5, 0, 0 }
	j.RightHip = { 1.05 + bounce, 0, 0.32 }
	j.LeftHip = { 1.05 - bounce, 0, -0.32 }
	j.RightKnee = { -0.95, 0, 0 }
	j.LeftKnee = { -0.95, 0, 0 }
	j.RightShoulder = { 0.85 + s.A * 0.4, 0, 0.12 }
	j.LeftShoulder = { 0.85 + s.A * 0.4, 0, -0.12 }
	j.RightElbow = { 0.55, 0, 0 }
	j.LeftElbow = { 0.55, 0, 0 }
	return out
end

-- Noms des articulations R15 (Motor6D) : { cle de pose = { nom du Motor6D, nom de la piece qui le contient } }.
RideAnim.R15Joints = {
	Waist = { "Waist", "UpperTorso" },
	Neck = { "Neck", "Head" },
	RightHip = { "RightHip", "RightUpperLeg" },
	LeftHip = { "LeftHip", "LeftUpperLeg" },
	RightKnee = { "RightKnee", "RightLowerLeg" },
	LeftKnee = { "LeftKnee", "LeftLowerLeg" },
	RightShoulder = { "RightShoulder", "RightUpperArm" },
	LeftShoulder = { "LeftShoulder", "LeftUpperArm" },
	RightElbow = { "RightElbow", "RightLowerArm" },
	LeftElbow = { "LeftElbow", "LeftLowerArm" },
}

return RideAnim
