-- FaunaPlan : plan PUR de la faune d'ambiance (troupeaux decoratifs hors du couloir de jeu, oiseaux perches). Aucun
-- gameplay : les bandes sont HORS des couloirs de course et des animaux sauvages (|x| > FieldHalf + 2). Budgets stricts.
local FaunaPlan = {}

FaunaPlan.MaxHerds = 3
FaunaPlan.HerdMin, FaunaPlan.HerdMax = 2, 4
FaunaPlan.MaxBuffalo = 9 -- au plus 9 buffles decoratifs vivants (<= 9 x 9 pieces)
FaunaPlan.MaxBirds = 2
FaunaPlan.BandMin, FaunaPlan.BandMax = 25.2, 27.6 -- |x| autour de l'origine de la piste : entre le jeu (23) et les falaises (29)
-- Audit v100 : camera de course v98 S5 (40 deg, FOV 38) : sol visible devant jusqu'a ~258 studs (portrait etroit, distance
-- plafonnee CameraRig.MaxDistance), derriere jusqu'a ~72. Apparition et retrait HORS champ (plus d'oiseau ni de troupeau
-- qui surgit ou disparait a l'ecran ; tests/auditv100.luau compare a CameraRig.rig sur plusieurs ecrans).
FaunaPlan.SpawnAhead = 280 -- studs devant le cavalier (-Z) (110 avant la camera v98 : dans le champ)
FaunaPlan.DespawnBehind = 90 -- (45 : dans le champ derriere le cavalier)
FaunaPlan.DespawnAhead = 420 -- troupeau trop loin DEVANT (monture plus lente que lui) : retire, une place se libere
FaunaPlan.BirdNear, FaunaPlan.BirdFar = 275, 360 -- oiseau pose sur une termitiere a cette distance devant (hors champ)
FaunaPlan.Interval = 4 -- s entre deux apparitions de troupeau

local function hash(seed: number, k: number): number
	local v = math.sin(seed * 12.9898 + k * 78.233) * 43758.5453
	return v - math.floor(v)
end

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

-- Vrai si le troupeau est trop loin derriere (z > riderZ + DespawnBehind) ou devant (DespawnAhead) : a retirer.
function FaunaPlan.expired(herdZ: number, riderZ: number): boolean
	return herdZ > riderZ + FaunaPlan.DespawnBehind or herdZ < riderZ - FaunaPlan.DespawnAhead
end

-- Une termitiere a obstacleZ peut-elle recevoir un oiseau (assez loin devant pour etre encore hors champ) ?
function FaunaPlan.birdWindow(obstacleZ: number, riderZ: number): boolean
	local ahead = riderZ - obstacleZ
	return ahead >= FaunaPlan.BirdNear and ahead <= FaunaPlan.BirdFar
end

-- Un oiseau se pose sur une termitiere voxel : une sur deux (hachage de la position), dans la limite MaxBirds.
function FaunaPlan.birdWanted(x: number, z: number, aliveBirds: number): boolean
	if aliveBirds >= FaunaPlan.MaxBirds then
		return false
	end
	return hash(math.floor(x), math.floor(z)) < 0.5
end

return FaunaPlan
