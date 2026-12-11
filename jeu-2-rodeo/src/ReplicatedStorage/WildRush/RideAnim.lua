-- RideAnim : animation PROCEDURALE (pure, sans service Roblox) de la monture du joueur et de son cavalier.
-- Entrees par image : etat de monture (attribut AnimState pose par le serveur : idle run jump angry buck...), vitesse 0..1,
-- colere 0..1. Sorties : inclinaison / roulis de la monture (balancement de course, cabrage au saut, ruade a l'atterrissage et
-- au changement de monture) et pose assise du cavalier (angles de joints R15, en radians, bornes).
-- Tout est local et cosmetique : le serveur reste seul maitre de la position et des collisions.
local RideAnim = {}

local K, C = 70, 9.5 -- ressort-amortisseur de l'inclinaison de la monture
local MAX_PITCH, MAX_ROLL = 0.85, 0.35
local MAX_DIP = 0.6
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

-- input = { State = string?, Speed01 = number?, Anger01 = number? } ; retourne la table de sortie (reutilisee).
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
	local sway = math.sin(s.Phase) * 0.06 * gallop + math.sin(s.Phase * 23) * 0.05 * anger * anger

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
