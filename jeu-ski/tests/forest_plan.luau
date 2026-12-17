-- Tests Lune de la planification de forêt : déterminisme, limite des arbres, pente, obstacles, espacement, bosquets/clairières, bandes d'espèces, LOD, chunks.
local process = require("@lune/process")
local ForestPlan = require("../src/ReplicatedStorage/Shared/ForestPlan")
local Forest = require("../src/ReplicatedStorage/Config/Forest")
local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
-- Monde de test : pente régulière vers le nord (z décroissant), bosse et piste droite, village carré.
local function heightAt(x: number, z: number): number
	return 100 + math.max(0, 2400 - z) * 0.3 + 12 * math.sin(x / 90)
end
local function clearance(x: number, z: number): number?
	local d = math.huge
	d = math.min(d, math.abs(x - 300)) -- piste verticale en x = 300
	local vx = math.max(math.abs(x - 3200 % 1000) - 120, 0)
	local vz = math.max(math.abs(z - 2200) - 120, 0)
	d = math.min(d, math.sqrt(vx * vx + vz * vz))
	return d
end
local env = { heightAt = heightAt, clearance = clearance, rect = { x0 = -800, z0 = 0, x1 = 1600, z1 = 2400 } }
local a = ForestPlan.generate(Forest, env)
local b = ForestPlan.generate(Forest, env)
check("génère des arbres", #a > 300)
check("déterministe (même nombre)", #a == #b)
local same = true
for i = 1, math.min(#a, 200) do
	if a[i].x ~= b[i].x or a[i].model ~= b[i].model or a[i].yaw ~= b[i].yaw then
		same = false
	end
end
check("déterministe (mêmes positions et modèles)", same)
local maxY, minD, bad, steep = 0, math.huge, 0, 0
local trees = {}
for _, it in a do
	if it.kind == "tree" then
		table.insert(trees, it)
	end
	maxY = math.max(maxY, it.y)
	if (clearance(it.x, it.z) or math.huge) <= Forest.edge.margin then
		bad += 1
	end
	if ForestPlan.slope(env, it.x, it.z) > Forest.slope.none then
		steep += 1
	end
end
check("aucun élément dans la zone interdite (piste, village)", bad == 0)
check("aucun arbre sur une pente > limite", steep == 0)
check("aucun arbre au-dessus de la limite des arbres (+ bruit)", maxY <= Forest.treeLine.y + Forest.treeLine.noise + 5)
-- espacement mini entre arbres (échantillon)
local close = 0
for i = 1, math.min(#trees, 400) do
	for j = i + 1, math.min(#trees, 400) do
		local dx, dz = trees[i].x - trees[j].x, trees[i].z - trees[j].z
		if dx * dx + dz * dz < (Forest.spacing.min * 0.95) ^ 2 then
			close += 1
		end
	end
end
check("espacement minimal respecté", close == 0)
-- bosquets et clairières : la densité varie (écart-type des comptes par bloc 200 × 200)
local counts: { [string]: number } = {}
for _, it in trees do
	local k = math.floor(it.x / 200) .. ":" .. math.floor(it.z / 200)
	counts[k] = (counts[k] or 0) + 1
end
local n, sum, sq = 0, 0, 0
for _, c in counts do
	n += 1
	sum += c
	sq += c * c
end
local mean = sum / math.max(n, 1)
local sd = math.sqrt(math.max(0, sq / math.max(n, 1) - mean * mean))
check("densité hétérogène (bosquets/clairières, pas un semis uniforme)", sd > 0.35 * mean)
-- espèces par bande d'altitude
local lowPine, highSpruceD = 0, 0
for _, it in trees do
	if it.y > 560 and it.model == "Tree_Spruce_D" then
		highSpruceD += 1
	end
	if it.y <= 330 and (it.model == "Tree_Pine_A" or it.model == "Tree_Birch_A") then
		lowPine += 1
	end
end
check("bouleaux/pins en bas, pas d'épicéas hauts en altitude", lowPine > 0 and highSpruceD == 0)
-- plafond et échelle qualité
local small = ForestPlan.generate(Forest, { heightAt = heightAt, clearance = clearance, rect = env.rect, qualityScale = 0.2 })
check("la qualité réduit le nombre d'éléments", #small <= #a * 0.35 + 5)
-- LOD
check("LOD proche", ForestPlan.modelFor(Forest, "Tree_Spruce_D", 50) == "Tree_Spruce_D")
check("LOD1", ForestPlan.modelFor(Forest, "Tree_Spruce_D", 300) == "Tree_Spruce_D_LOD1")
check("LOD2", ForestPlan.modelFor(Forest, "Tree_Spruce_D", 800) == "Tree_Spruce_D_LOD2")
check("LOD1 seul quand pas de LOD2", ForestPlan.modelFor(Forest, "Tree_Larch_A", 800) == "Tree_Larch_A_LOD1")
check("cull lointain", ForestPlan.modelFor(Forest, "Tree_Spruce_D", 5000) == nil)
check("modèle sans LOD inchangé", ForestPlan.modelFor(Forest, "Souche", 900) == "Souche")
-- chunks
local chunks = ForestPlan.chunk(a, 256)
local total = 0
for _, list in chunks do
	total += #list
end
check("chunks couvrent tout", total == #a)
print(("forest_plan : %d OK, %d échec(s), %d éléments"):format(passed, failed, #a))
if failed > 0 then
	process.exit(1)
end
