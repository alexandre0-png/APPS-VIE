-- LaunchSeq : sequence de DEPART au canon (refonte C1, regle R12 « le bateau/zoo -> canon -> tir, puis course »). PUR :
-- etats, minutage et poses (camera, cavalier, recul) en tables simples ; le client (LaunchCannon) ne fait qu'appliquer.
--
-- Deroule (~2,5 s, zoo toujours en vue) :
--   approach 0,55 s : la camera quitte la vue du zoo et passe derriere le canon de la proue ; le cavalier attend a cote ;
--   load     0,50 s : le cavalier saute dans le tube (arc) ;
--   fuse     0,50 s : meche, etincelles ;
--   fire     0,25 s : tir : recul du tube, fumee de cubes, secousse ;
--   flight   0,70 s : le cavalier file vers la plaine ; fondu discret ; la course demarre a l'atterrissage.
-- AUTORITE SERVEUR : le client ne demande le depart (remote Run, inchange) qu'a RequestAt ; le serveur decide et lance la
-- course comme avant (regles, monture, vitesse : rien ne change). Sans reponse en WaitTimeout s, la sequence s'annule et
-- la camera revient au zoo.
local LaunchSeq = {}

LaunchSeq.Phases = {
	{ Id = "approach", D = 0.55 },
	{ Id = "load", D = 0.5 },
	{ Id = "fuse", D = 0.5 },
	{ Id = "fire", D = 0.25 },
	{ Id = "flight", D = 0.7 },
}
local starts, total = {}, 0
for _, p in ipairs(LaunchSeq.Phases) do
	starts[p.Id] = total
	total += p.D
end
LaunchSeq.Total = total -- 2,5 s
LaunchSeq.Starts = starts
LaunchSeq.FireAt = starts.fire
LaunchSeq.RequestAt = starts.flight + 0.4 -- depart demande pendant le vol (le serveur repond pendant la fin du vol)
LaunchSeq.CoverAt = starts.flight + 0.45 -- voile discret si le depart n'est pas encore arrive
LaunchSeq.WaitTimeout = 4 -- s apres la demande : au-dela, annulation (retour au zoo)
LaunchSeq.MaxStep = 0.25 -- pas maximal integre (une image longue ne saute aucun evenement)

local function finite(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

-- ETATS ----------------------------------------------------------------------------------------------------------------
-- Status : "idle" -> "playing" -> "waiting" (sequence finie, depart pas encore recu) -> "done" | "aborted".

function LaunchSeq.new()
	return { Status = "idle", T = 0, Requested = false, Fired = false, Covered = false }
end

function LaunchSeq.active(st): boolean
	return type(st) == "table" and (st.Status == "playing" or st.Status == "waiting")
end

-- Demarre la sequence ; false si elle tourne deja (double clic sur JOUER : une seule demande).
function LaunchSeq.start(st): boolean
	if LaunchSeq.active(st) then
		return false
	end
	st.Status, st.T, st.Requested, st.Fired, st.Covered = "playing", 0, false, false, false
	return true
end

-- Avance de dt ; retour : liste d'evenements a jouer une seule fois ("fire", "request", "cover", "abort").
function LaunchSeq.step(st, dt: number): { string }
	local out = {}
	if not LaunchSeq.active(st) then
		return out
	end
	st.T += math.clamp(finite(dt, 0), 0, LaunchSeq.MaxStep)
	if not st.Fired and st.T >= LaunchSeq.FireAt then
		st.Fired = true
		table.insert(out, "fire")
	end
	if not st.Requested and st.T >= LaunchSeq.RequestAt then
		st.Requested = true
		table.insert(out, "request")
	end
	if not st.Covered and st.T >= LaunchSeq.CoverAt then
		st.Covered = true
		table.insert(out, "cover")
	end
	if st.Status == "playing" and st.T >= LaunchSeq.Total then
		st.Status = "waiting"
	end
	if st.T >= LaunchSeq.RequestAt + LaunchSeq.WaitTimeout then
		st.Status = "aborted"
		table.insert(out, "abort")
	end
	return out
end

-- Le serveur a lance la course (RunStarted) : fin de la sequence. true si une sequence etait en cours.
function LaunchSeq.serverStarted(st): boolean
	if LaunchSeq.active(st) then
		st.Status = "done"
		return true
	end
	return false
end

function LaunchSeq.cancel(st): boolean
	if LaunchSeq.active(st) then
		st.Status = "aborted"
		return true
	end
	return false
end

-- POSES ----------------------------------------------------------------------------------------------------------------

-- Phase au temps t et avancement 0..1 dans cette phase (apres la fin : "flight", 1).
function LaunchSeq.phaseAt(t: number): (string, number)
	local tt = math.max(finite(t, 0), 0)
	for _, p in ipairs(LaunchSeq.Phases) do
		if tt < starts[p.Id] + p.D then
			return p.Id, (tt - starts[p.Id]) / p.D
		end
	end
	return "flight", 1
end

local function v(x, y, z)
	return { x = x, y = y, z = z }
end
local function add(a, b, k)
	k = k or 1
	return v(a.x + b.x * k, a.y + b.y * k, a.z + b.z * k)
end
local function lerp(a, b, k)
	return v(a.x + (b.x - a.x) * k, a.y + (b.y - a.y) * k, a.z + (b.z - a.z) * k)
end
local function smooth(k)
	k = math.clamp(k, 0, 1)
	return k * k * (3 - 2 * k)
end
LaunchSeq.lerp = lerp

-- Canon : c = { Pivot = {x,y,z} (tourillon), Dir = {x,y,z} (axe du tube, unitaire), Muzzle = {x,y,z} }.
local function flatBack(c)
	local dx, dz = c.Dir.x, c.Dir.z
	local len = math.sqrt(dx * dx + dz * dz)
	if len < 1e-6 then
		return v(0, 0, 1)
	end
	return v(-dx / len, 0, -dz / len)
end

LaunchSeq.CamBack = 17 -- studs derriere le canon
LaunchSeq.CamUp = 8
LaunchSeq.LaunchSpeed = 75 -- studs/s a la sortie du tube (effet visuel seulement)
LaunchSeq.Gravity = 30

-- Pose de la camera derriere le canon (fixe) : position et point vise (dans l'axe du tir, vers la plaine).
function LaunchSeq.behindCannon(c)
	local back = flatBack(c)
	local pos = add(add(c.Pivot, back, LaunchSeq.CamBack), v(0, LaunchSeq.CamUp, 0))
	local look = add(add(c.Pivot, c.Dir, 22), v(0, 1, 0))
	return pos, look
end

-- Position du cavalier au temps t (nil = cache dans le tube).
function LaunchSeq.riderPos(t: number, c)
	local id, a = LaunchSeq.phaseAt(t)
	local back = flatBack(c)
	-- attente a cote du canon, sur le pont (le tourillon est 3 studs au-dessus du pont)
	local stand = add(add(c.Pivot, v(3.4, -3, 0)), back, 1.5)
	if id == "approach" then
		return stand
	elseif id == "load" then
		local p = lerp(stand, c.Muzzle, smooth(a))
		return add(p, v(0, 5 * 4 * a * (1 - a), 0))
	elseif id == "fuse" or id == "fire" then
		return nil
	end
	local tf = math.max(finite(t, 0) - starts.flight, 0)
	local p = add(c.Muzzle, c.Dir, LaunchSeq.LaunchSpeed * tf)
	return add(p, v(0, -0.5 * LaunchSeq.Gravity * tf * tf, 0))
end

-- Recul du tube (studs, vers l'arriere de l'axe) : pic rapide au tir puis retour doux.
function LaunchSeq.recoil(t: number): number
	local id, a = LaunchSeq.phaseAt(t)
	if id == "fire" then
		return a < 0.2 and 1.6 * (a / 0.2) or 1.6 * (1 - smooth((a - 0.2) / 0.8) * 0.6)
	elseif id == "flight" then
		local tf = math.max(finite(t, 0) - starts.flight, 0)
		return 0.64 * math.max(1 - tf / 0.3, 0)
	end
	return 0
end

-- Meche allumee (etincelles) ?
function LaunchSeq.sparks(t: number): boolean
	local id = LaunchSeq.phaseAt(t)
	return id == "fuse"
end

-- Secousse de la camera (decalage deterministe en studs) : au tir, decroissante.
function LaunchSeq.shake(t: number)
	local tt = finite(t, 0)
	local k = tt - starts.fire
	if k < 0 or k > 0.45 then
		return v(0, 0, 0)
	end
	local amp = 0.7 * (1 - k / 0.45)
	return v(math.sin(tt * 91) * amp, math.sin(tt * 73 + 1) * amp, 0)
end

-- Pose de la camera au temps t, depuis la pose du zoo `from` = { Position, Look } (tables x, y, z).
function LaunchSeq.cameraPose(t: number, c, from)
	local pos, look = LaunchSeq.behindCannon(c)
	local id, a = LaunchSeq.phaseAt(t)
	if id == "approach" and type(from) == "table" and from.Position and from.Look then
		local k = smooth(a)
		pos, look = lerp(from.Position, pos, k), lerp(from.Look, look, k)
	elseif id == "flight" then
		-- la camera suit le cavalier du regard puis recule un peu (on voit le zoo et la trajectoire)
		local rider = LaunchSeq.riderPos(t, c)
		if rider then
			look = lerp(look, rider, smooth(a) * 0.6)
		end
		pos = add(pos, v(0, 3 * smooth(a), 0))
	end
	return { Position = add(pos, LaunchSeq.shake(t)), Look = look }
end

-- Pieces du canon qui RECULENT au tir : canon procedural (Barrel, Muzzle, Breech, Fuse) et modele Blender du lot
-- bateau V5 (Tube*, Bague*, Meche* ; noms « Nom__RRGGBB » eventuellement suivis de « .001 »). L'affut et les roues restent.
LaunchSeq.RecoilPrefixes = { "Barrel", "Muzzle", "Breech", "Fuse", "Tube", "Bague", "Meche" }

function LaunchSeq.baseName(name: any): string
	local s = tostring(name)
	s = string.match(s, "^(.-)__%x%x%x%x%x%x") or s
	return (string.gsub(s, "%.%d+$", ""))
end

function LaunchSeq.recoils(name: any): boolean
	local base = LaunchSeq.baseName(name)
	for _, prefix in ipairs(LaunchSeq.RecoilPrefixes) do
		if string.sub(base, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

-- Rang de la piece qui porte les etincelles de la meche (plus petit = prefere) ; nil si ce n'est pas une meche.
function LaunchSeq.fuseRank(name: any): number?
	local base = LaunchSeq.baseName(name)
	if base == "Fuse" or string.sub(base, 1, 9) == "MecheBout" then
		return 1
	elseif string.sub(base, 1, 5) == "Meche" then
		return 2
	end
	return nil
end

return LaunchSeq
