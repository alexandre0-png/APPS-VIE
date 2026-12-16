-- Tests Lune des données de pistes : schéma, cohérence départ/arrivée/points de contrôle, limites, terrain déterministe.
-- Lancer : lune run jeu-ski/tests/tracks.luau  (ou scripts/check-game.sh jeu-ski)
local process = require("@lune/process")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local PisteTest = require("../src/ReplicatedStorage/Config/Tracks/PisteTest")
local Registry = require("../tools/lib/track_registry")
local Rewards = require("../src/ReplicatedStorage/Config/Rewards")
local Progression = require("../src/ReplicatedStorage/Config/Progression")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local function deepCopy(t: any): any
	if type(t) ~= "table" then
		return t
	end
	local c = {}
	for k, v in pairs(t) do
		c[k] = deepCopy(v)
	end
	return c
end

-- 1. La piste d'essai est valide.
local errs = TrackKit.validate(PisteTest)
for _, e in ipairs(errs) do
	print("  erreur : " .. e)
end
check("piste_test valide", #errs == 0)

local prep = TrackKit.prepare(PisteTest, 2)
check("départ à s=0", math.abs(prep.samples[1].s) > 0 and prep.samples[1].s < 0) -- l'apron est avant le départ
local p0 = TrackKit.pointAt(prep, 0)
check("ligne de départ = point de contrôle 2", math.abs(p0.x - PisteTest.trace[2].x) < 0.5 and math.abs(p0.z - PisteTest.trace[2].z) < 0.5)
local pf = TrackKit.pointAt(prep, prep.length)
local tf = PisteTest.trace[PisteTest.finish.pointIndex]
check("ligne d'arrivée = point de contrôle 14", math.abs(pf.x - tf.x) < 0.5 and math.abs(pf.z - tf.z) < 0.5)
check("longueur mesurée ≈ déclarée (2 %)", math.abs(prep.length - PisteTest.length) <= PisteTest.length * 0.02)
check("dénivelé mesuré ≈ déclaré (2 %)", math.abs(prep.drop - PisteTest.drop) <= PisteTest.drop * 0.02)

-- 1b. Toutes les pistes du registre : valides, clé de récompense existante, section race dérivée cohérente.
local ids: { [string]: boolean } = {}
for _, t in ipairs(Registry.all()) do
	local e = TrackKit.validate(t)
	for _, m in ipairs(e) do
		print("  erreur : " .. m)
	end
	check(t.id .. " valide", #e == 0)
	check(t.id .. " : id unique", not ids[t.id])
	ids[t.id] = true
	check(t.id .. " : récompense = activité de Config/Rewards", Rewards.Activities[t.reward.key] ~= nil)
	local lic = TrackKit.requiredLicense(t)
	check(t.id .. " : licence " .. lic .. " existe dans Config/Progression", Progression.Licenses[lic] ~= nil)
	check(t.id .. " : licence nocturne ssi night", (lic == "night") == (t.night == true))
	local pp = TrackKit.prepare(t, 2)
	local race = TrackKit.race(pp)
	check(t.id .. " : race.start valide", type(race.start.X) == "number" and type(race.start.Y) == "number" and type(race.start.Z) == "number")
	check(t.id .. " : race.checkpoints = checkpoints", #race.checkpoints == #t.checkpoints and race.checkpoints[1].radius == t.checkpoints[1].halfWidth)
	check(t.id .. " : race.finish.pos sur l'arrivée", math.abs(race.finish.pos.X - t.trace[t.finish.pointIndex].x) < 0.5 and math.abs(race.finish.pos.Z - t.trace[t.finish.pointIndex].z) < 0.5)
	check(t.id .. " : race.parTime fast<slow", race.parTime.fast < race.parTime.slow and race.laps == 1)
	if t.difficulty == "green" then
		check(t.id .. " : secteur débutant", t.sector == "debutant")
	end
end

-- 1c. Licences des remontées : valides, et la remontée d'une piste nocturne exige la licence nocturne.
for _, l in ipairs(Lifts.list(true)) do
	if l.license then
		check(l.id .. " : licence " .. l.license .. " existe dans Config/Progression", Progression.Licenses[l.license] ~= nil)
	end
end
check(
	"tapis_flocon (dessert la nocturne) exige la licence de verte_veillee",
	(Lifts.get("tapis_flocon") :: any).license == TrackKit.requiredLicense(require("../src/ReplicatedStorage/Config/Tracks/VerteVeillee"))
)
check("remontées du secteur de départ (verte) sans licence payante ni cachée", (Lifts.get("teleski_ecureuils") :: any).license == nil)

-- 2. Points de contrôle : sur l'axe, dans les limites, ordre croissant.
local prev = 0
for _, cp in ipairs(PisteTest.checkpoints) do
	check(cp.id .. " croissant", cp.s > prev)
	prev = cp.s
	local w = TrackKit.worldPoint(prep, cp.s, 0)
	check(cp.id .. " jouable", TrackKit.isInside(prep, w.x, w.z))
	local pr = TrackKit.project(prep, w.x, w.z)
	check(cp.id .. " s reprojeté ≈ s déclaré", math.abs(pr.s - cp.s) < 3)
end

-- 3. Limites : bord de piste jouable, au-delà de la limite c'est hors-limites, la crête est infranchissable.
local b = PisteTest.bounds
local mid = 400
local onPiste = TrackKit.worldPoint(prep, mid, b.pisteHalfWidth - 1)
local atLimit = TrackKit.worldPoint(prep, mid, b.playableHalfWidth - 1)
local beyond = TrackKit.worldPoint(prep, mid, b.playableHalfWidth + 3)
check("bord de piste jouable", TrackKit.isInside(prep, onPiste.x, onPiste.z))
check("limite−1 jouable", TrackKit.isInside(prep, atLimit.x, atLimit.z))
check("limite+3 hors limites", not TrackKit.isInside(prep, beyond.x, beyond.z))
local axis = TrackKit.pointAt(prep, mid)
local hRidge = TrackKit.heightAt(prep, TrackKit.worldPoint(prep, mid, b.playableHalfWidth + b.ridgeRamp + 2).x, TrackKit.worldPoint(prep, mid, b.playableHalfWidth + b.ridgeRamp + 2).z)
check("crête >= ridgeHeight au-dessus de l'axe", hRidge - axis.y >= b.ridgeHeight - 3)
for _, side in ipairs({ -1, 1 }) do
	local q = TrackKit.worldPoint(prep, mid, side * (b.playableHalfWidth + 40))
	check("zone très hors limites inatteignable (côté " .. side .. ")", not TrackKit.isInside(prep, q.x, q.z))
end

-- 4. Terrain : déterminisme et sanité (pas de NaN, hauteurs bornées autour de l'axe).
local ok = true
local det = true
local seen: { number } = {}
for i = 0, 60 do
	local s = -40 + i * 20
	for _, lat in ipairs({ -50, -30, -10, 0, 10, 30, 50 }) do
		local w = TrackKit.worldPoint(prep, s, lat)
		local h1, m1 = TrackKit.heightAt(prep, w.x, w.z)
		local h2, m2 = TrackKit.heightAt(prep, w.x, w.z)
		if h1 ~= h1 or math.abs(h1 - w.y) > 120 then
			ok = false
		end
		if h1 ~= h2 or m1 ~= m2 then
			det = false
		end
		table.insert(seen, h1)
	end
end
check("heightAt sans NaN, bornée", ok)
check("heightAt déterministe", det)

-- 5. Pente au centre : jamais montante entre départ et arrivée, et pente moyenne cohérente avec le dénivelé.
local up = false
for s = 0, prep.length - 2, 2 do
	if TrackKit.pointAt(prep, s + 2).y > TrackKit.pointAt(prep, s).y + 0.05 then
		up = true
	end
end
check("axe jamais montant", not up)

-- 6. Reliefs visibles : la bosse et le saut surélèvent l'axe, la neige profonde est rugueuse, la ligne de contournement est plane.
local function axisHeightDelta(s: number, lateral: number): number
	local w = TrackKit.worldPoint(prep, s, lateral)
	local h = TrackKit.heightAt(prep, w.x, w.z)
	return h - TrackKit.pointAt(prep, s).y
end
check("bosse au centre", axisHeightDelta(160, 0) > 2.0)
check("bosse contournable (bord de piste plat)", math.abs(axisHeightDelta(160, 20)) < 4)
local jump = PisteTest.features[2]
check("saut : plateau à hauteur nominale", math.abs(axisHeightDelta(jump.s + jump.rampLength + 4, 0) - jump.height) < 0.3)
check("saut contournable", axisHeightDelta(jump.s + jump.rampLength + 4, 20) < 1.5)
check("zone de neige profonde reconnue", TrackKit.zoneAt(PisteTest, 1000, 10) ~= nil)
check("hors zone de neige profonde (ligne libre à gauche)", TrackKit.zoneAt(PisteTest, 1000, -10) == nil)

-- 7. Le validateur détecte les défauts (le test des tests).
local function mutate(f: (any) -> ()): { string }
	local t = deepCopy(PisteTest)
	f(t)
	return TrackKit.validate(t)
end
check("rejette longueur fausse", #mutate(function(t)
	t.length = 1500
end) > 0)
check("rejette dénivelé faux", #mutate(function(t)
	t.drop = 50
end) > 0)
check("rejette difficulté inconnue", #mutate(function(t)
	t.difficulty = "violette"
end) > 0)
check("rejette checkpoint non croissant", #mutate(function(t)
	t.checkpoints[2].s = 100
end) > 0)
check("rejette checkpoint hors piste (s>longueur)", #mutate(function(t)
	t.checkpoints[4].s = 2000
end) > 0)
check("rejette checkpoint trop proche de l'arrivée", #mutate(function(t)
	t.checkpoints[4].s = t.length - 20
end) > 0)
check("rejette checkpoint plus large que la zone", #mutate(function(t)
	t.checkpoints[1].halfWidth = 99
end) > 0)
check("rejette limites incohérentes", #mutate(function(t)
	t.bounds.playableHalfWidth = 10
end) > 0)
check("rejette médailles désordonnées", #mutate(function(t)
	t.medals.gold = 90
end) > 0)
check("rejette feature sans ligne de contournement", #mutate(function(t)
	t.features[1].halfWidth = 30
end) > 0)
check("rejette zone sur toute la piste", #mutate(function(t)
	t.zones[1].lat0 = -22
	t.zones[1].lat1 = 22
end) > 0)
check("rejette zone sur une feature", #mutate(function(t)
	t.zones[1].s0 = 500
end) > 0)
check("rejette id dupliqué", #mutate(function(t)
	t.zones[1].id = "cp1"
end) > 0)
check("rejette récompense absente", #mutate(function(t)
	t.reward = {}
end) > 0)
check("rejette axe montant", #mutate(function(t)
	t.trace[6].y = t.trace[5].y + 20
end) > 0)
check("rejette pente trop forte pour une verte", #mutate(function(t)
	t.difficulty = "green"
end) > 0)
check("rejette portes de slalom invalides", #mutate(function(t)
	t.gates = { { id = "g1", s = 5000, halfWidth = 5 } }
end) > 0)
check("rejette départ après arrivée", #mutate(function(t)
	t.start.pointIndex = 14
end) > 0)

print(("tracks : %d OK, %d échec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
