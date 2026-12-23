-- Banc caméra : stabilité et placement de la caméra de glisse sur les 18 pistes simulées, avant / après.
-- Usage (depuis jeu-ski/) : lune run tools/banc_camera.luau   (≈ 1 min) ; puis python3 tools/plot_ressenti.py
-- Sorties : build/ressenti/camera.csv, camera_serie.csv (une descente rouge, série temporelle).
-- Tout est SIMULÉ (relief = champ de hauteur du massif, sans arbres ni bâtiments) : rien n'est vu dans Studio.
local fs = require("@lune/fs")
local FB = require("./lib/feel_bench")
local CB = require("./lib/camera_bench")

local cfg = FB.config("actuel")
local OUT = "build/ressenti"
if not fs.isDir("build") then
	fs.writeDir("build")
end
if not fs.isDir(OUT) then
	fs.writeDir(OUT)
end

local MODES = { { "origine", false }, { "origine", true }, { "actuel", false }, { "actuel", true } }
local PILOTS = { "expert", "tactile", "debutant" }
local lines =
	{ "camera,confort,piste,couleur,pilote,images,omega_max,omega_p99,alpha_max,alpha_p99,jerk_rms,garde_min,part_sous_1_stud,part_ecrasee,angle_sortie_deg,secousse_max,roulis_max_deg,fov_max" }
local agg: { [string]: any } = {}
local order = {}
for _, track in FB.openTracks() do
	for _, pilot in PILOTS do
		local frames = CB.record(cfg, track, "ski", pilot, 1)
		for _, mode in MODES do
			local m = CB.metrics(CB.replay(cfg, frames, mode[1], mode[2]))
			table.insert(
				lines,
				("%s,%s,%s,%s,%s,%d,%.3f,%.3f,%.2f,%.2f,%.1f,%.2f,%.4f,%.4f,%.2f,%.3f,%.2f,%.1f"):format(
					mode[1],
					tostring(mode[2]),
					track.id,
					track.difficulty,
					pilot,
					m.frames,
					m.omegaMax,
					m.omegaP99,
					m.alphaMax,
					m.alphaP99,
					m.jerkRms,
					m.minClearance,
					m.underShare,
					m.squeezedShare,
					m.exitAngleDeg,
					m.maxShake,
					m.maxRollDeg,
					m.maxFov
				)
			)
			local key = mode[1] .. (if mode[2] then " confort" else "")
			local a = agg[key]
			if not a then
				a = { n = 0, omegaMax = 0, omegaP99 = 0, alphaMax = 0, alphaP99 = 0, jerk = 0, minClear = math.huge, under = 0, squeezed = 0, exit = 0, frames = 0 }
				agg[key] = a
				table.insert(order, key)
			end
			a.n += 1
			a.omegaMax = math.max(a.omegaMax, m.omegaMax)
			a.omegaP99 += m.omegaP99
			a.alphaMax = math.max(a.alphaMax, m.alphaMax)
			a.alphaP99 += m.alphaP99
			a.jerk += m.jerkRms
			a.minClear = math.min(a.minClear, m.minClearance)
			a.under += m.underShare * m.frames
			a.squeezed += m.squeezedShare * m.frames
			a.exit += m.exitAngleDeg
			a.frames += m.frames
		end
	end
end
fs.writeFile(OUT .. "/camera.csv", table.concat(lines, "\n") .. "\n")

print("Caméra de glisse sur 18 pistes × 3 pilotes (ski), direction de visée dérivée à 60 Hz")
print("caméra            ω max  ω p99   α max   α p99   à-coup rms  garde mini  images < 1 stud du relief  caméra écrasée (< 6 studs)  angle de sortie")
print("                  rad/s  rad/s   rad/s²  rad/s²  rad/s³      studs")
for _, key in order do
	local a = agg[key]
	print(
		("%-16s  %5.2f  %5.2f  %6.1f  %6.1f  %9.0f  %9.2f  %23.2f %%  %24.2f %%  %12.1f°"):format(
			key,
			a.omegaMax,
			a.omegaP99 / a.n,
			a.alphaMax,
			a.alphaP99 / a.n,
			a.jerk / a.n,
			a.minClear,
			100 * a.under / a.frames,
			100 * a.squeezed / a.frames,
			a.exit / a.n
		)
	)
end

-- Série temporelle d'une descente (expert, rouge_chamois) pour les courbes
local track
for _, t in FB.openTracks() do
	if t.id == "rouge_chamois" then
		track = t
	end
end
local frames = CB.record(cfg, track, "ski", "expert", 1)
local rows = { "camera,t,cap_deg,tangage_deg,garde,distance,vitesse" }
for _, mode in { { "origine", false }, { "actuel", false }, { "actuel", true } } do
	local name = mode[1] .. (if mode[2] then "_confort" else "")
	local yawAcc, prev = 0, nil
	for _, q in CB.replay(cfg, frames, mode[1], mode[2]) do
		if prev then
			local d = q.yaw - prev
			d = (d + math.pi) % (2 * math.pi) - math.pi
			yawAcc += d
		end
		prev = q.yaw
		table.insert(rows, ("%s,%.4f,%.3f,%.3f,%.3f,%.3f,%.2f"):format(name, q.t, math.deg(yawAcc), math.deg(q.pitch), math.min(q.clearance, 99), q.dist, q.speed))
	end
end
fs.writeFile(OUT .. "/camera_serie.csv", table.concat(rows, "\n") .. "\n")
