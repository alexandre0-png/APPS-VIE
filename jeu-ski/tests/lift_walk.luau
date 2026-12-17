-- Marche entre remontées et pistes : mesure (arrivée de remontée ouverte → départ, arrivée de piste → pied de remontée ouverte).
-- ÉTAT : plusieurs départs dépassent la cible de 120 studs (voir docs/PLAN-STATION.md « Accès et marche »). Ce test fige les valeurs
-- actuelles comme plafonds (cliquet) : une piste ne peut pas s'éloigner de sa remontée ; la cible reste à atteindre.
local H = require("./lib/harness")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local Registry = require("../tools/lib/track_registry")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")

local TARGET = 120
-- Plafonds actuels (studs, arrondis au supérieur à la dizaine) : { départ ← sommet de remontée, arrivée → pied de remontée }.
local CEILING = {
	verte_ecureuils = { 300, 410 },
	verte_prairie = { 190, 240 },
	verte_sousbois = { 80, 80 },
	verte_retour = { 120, 160 },
	verte_petitpas = { 100, 90 },
	verte_veillee = { 100, 70 },
	bleue_meleze = { 420, 380 },
	bleue_cime = { 290, 260 },
	bleue_combe = { 160, 160 },
	bleue_vallee = { 370, 220 },
	rouge_panorama = { 550, 270 },
	noire_couloir = { 760, 790 },
	rouge_chamois = { 140, 200 },
	noire_bosses = { 260, 310 },
	rouge_lac = { 390, 430 },
	freeride_combe = { 510, 550 },
	freeride_marmottes = { 640, 670 },
	snowpark_lepark = { 80, 120 },
}
local function dist(ax, az, bx, bz)
	return math.sqrt((ax - bx) ^ 2 + (az - bz) ^ 2)
end

H.test("marche plafonnée par piste, cible 120 studs listée", function()
	local over = {}
	for _, t in ipairs(Registry.all()) do
		if not t.devOnly then
			local p = TrackKit.prepare(t, 4)
			local a, f = TrackKit.pointAt(p, 0), TrackKit.pointAt(p, p.length)
			local ws, we = math.huge, math.huge
			for _, l in ipairs(Lifts.list(false)) do
				if l.enabled then
					ws = math.min(ws, dist(a.x, a.z, l.top.x, l.top.z))
					we = math.min(we, dist(f.x, f.z, l.bottom.x, l.bottom.z))
				end
			end
			local c = CEILING[t.id]
			H.ok(c ~= nil, t.id .. " : plafond manquant")
			if c then
				H.ok(ws <= c[1], ("%s : départ à %.0f studs (> %d)"):format(t.id, ws, c[1]))
				H.ok(we <= c[2], ("%s : arrivée à %.0f studs (> %d)"):format(t.id, we, c[2]))
			end
			if ws > TARGET then
				table.insert(over, ("%s %.0f"):format(t.id, ws))
			end
		end
	end
	print("  départs au-delà de 120 studs : " .. table.concat(over, ", "))
end)
H.finish("lift_walk")
