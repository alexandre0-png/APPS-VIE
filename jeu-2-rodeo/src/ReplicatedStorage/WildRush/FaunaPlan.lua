-- FaunaPlan : plan PUR de la faune d'ambiance (troupeaux decoratifs hors du couloir de jeu, oiseaux perches). Aucun
-- gameplay : les bandes sont HORS des couloirs de course et des animaux sauvages (|x| > FieldHalf + 2). Budgets stricts.
local FaunaPlan = {}

FaunaPlan.MaxHerds = 3
FaunaPlan.HerdMin, FaunaPlan.HerdMax = 2, 4
FaunaPlan.MaxBuffalo = 9 -- au plus 9 buffles decoratifs vivants (<= 9 x 9 pieces)
FaunaPlan.MaxBirds = 2
FaunaPlan.BandMin, FaunaPlan.BandMax = 25.2, 27.6 -- |x| autour de l'origine de la piste : entre le jeu (23) et les falaises (29)
FaunaPlan.SpawnAhead = 110 -- studs devant le cavalier (-Z)
FaunaPlan.DespawnBehind = 45
FaunaPlan.Interval = 4 -- s entre deux apparitions de troupeau

local function hash(seed: number, k: number): number
	local v = math.sin(seed * 12.9898 + k * 78.233) * 43758.5453
	return v - math.floor(v)
end
FaunaPlan.hash = hash

-- Troupeau n° seed, devant le cavalier a riderZ : { Side, X (relatif a l'origine), Z, Count, Speed, Members = {{dx,dz}} }.
function FaunaPlan.herd(seed: number, riderZ: number, aliveBuffalo: number)
	local room = FaunaPlan.MaxBuffalo - aliveBuffalo
	if room < FaunaPlan.HerdMin then
		return nil
	end
	local side = hash(seed, 1) < 0.5 and -1 or 1
	local x = side * (FaunaPlan.BandMin + hash(seed, 2) * (FaunaPlan.BandMax - FaunaPlan.BandMin))
	local want = FaunaPlan.HerdMin + math.floor(hash(seed, 3) * (FaunaPlan.HerdMax - FaunaPlan.HerdMin + 1))
	local count = math.min(want, room, FaunaPlan.HerdMax)
	local members = {}
	for i = 1, count do
		members[i] = { dx = (hash(seed, 10 + i) - 0.5) * 1.6 * side * -1, dz = (i - 1) * 4.5 + hash(seed, 20 + i) * 2 }
	end
	return {
		Side = side,
		X = x,
		Z = riderZ - FaunaPlan.SpawnAhead - hash(seed, 4) * 30,
		Count = count,
		Speed = 22 + hash(seed, 5) * 10, -- vers -Z, plus lent que la monture : le troupeau est depasse
		Members = members,
	}
end

-- Vrai si le troupeau est trop loin derriere le cavalier (z > riderZ + DespawnBehind) : a retirer.
function FaunaPlan.expired(herdZ: number, riderZ: number): boolean
	return herdZ > riderZ + FaunaPlan.DespawnBehind
end

-- Un oiseau se pose sur une termitiere voxel : une sur deux (hachage de la position), dans la limite MaxBirds.
function FaunaPlan.birdWanted(x: number, z: number, aliveBirds: number): boolean
	if aliveBirds >= FaunaPlan.MaxBirds then
		return false
	end
	return hash(math.floor(x), math.floor(z)) < 0.5
end

return FaunaPlan
