-- Banc d'animation : skis / semelles contre le sol sur les 18 pistes, avant (clips seuls) et après (GlisseAnimLink).
-- Usage : lune run tools/banc_anim.luau [--rapide] [--csv] [--plan]
-- (--rapide : 6 pistes ; --csv : build/ressenti/anim_sol.csv ; --plan : budget bas, sol = plan de la physique, aucun rayon)
-- Tout est simulé (physique réelle, pilotes types, FK du R15 par défaut, champ de hauteur du massif) : rien n'est vu à l'écran.
local fs = require("@lune/fs")
local process = require("@lune/process")
local FB = require("./lib/feel_bench")
local AB = require("./lib/anim_bench")

local rapide, csv, plane = false, false, false
for _, a in process.args do
	if a == "--rapide" then
		rapide = true
	elseif a == "--csv" then
		csv = true
	elseif a == "--plan" then
		plane = true -- budget bas : pieds posés sur le plan du sol de la physique (aucun rayon)
	end
end

local cfg = FB.config("actuel")
local tracks = FB.openTracks()
local pilots = { "expert", "debutant" }
local lines = { "piste,discipline,pilote,images,pen_avant,pen_apres,part_pen_avant,part_pen_apres,flot_avant,flot_apres,part_flot_avant,part_flot_apres" }
local t0 = os.clock()
print(string.format("%-22s %-9s %-9s %7s | pénétration max (studs)  part > %.2f | flottement max      part > %.2f", "piste", "discipl.", "pilote", "images", AB.TOL_PEN, AB.TOL_FLOAT))
local totals = {}
local lipWarn, lipTake, lipStreaks = 0, 0, 0
local leads, errs = {}, {}
local steps = { bank = 0, bankGround = 0, edge = 0, comp = 0, weight = 0 }
local boardPen, boardFrames, boardBad = 0, 0, 0
for i, track in ipairs(tracks) do
	if not rapide or i % 3 == 1 then
		for _, disc in FB.DISCIPLINES do
			for _, pilot in pilots do
				local r = AB.run(cfg, track, disc, pilot, 1, { plane = plane })
				local a, b = r.before, r.after
				local n = math.max(a.frames, 1)
				print(
					string.format(
						"%-22s %-9s %-9s %7d | %6.2f -> %5.2f   %5.1f %% -> %5.1f %% | %5.2f -> %5.2f   %5.1f %% -> %5.1f %%",
						track.id,
						disc,
						pilot,
						a.frames,
						a.worstPen,
						b.worstPen,
						100 * a.penFrames / n,
						100 * b.penFrames / n,
						a.worstFloat,
						b.worstFloat,
						100 * a.floatFrames / n,
						100 * b.floatFrames / n
					)
				)
				table.insert(
					lines,
					string.format(
						"%s,%s,%s,%d,%.3f,%.3f,%.4f,%.4f,%.3f,%.3f,%.4f,%.4f",
						track.id,
						disc,
						pilot,
						a.frames,
						a.worstPen,
						b.worstPen,
						a.penFrames / n,
						b.penFrames / n,
						a.worstFloat,
						b.worstFloat,
						a.floatFrames / n,
						b.floatFrames / n
					)
				)
				totals[disc] = totals[disc] or { before = AB.newTotals(), after = AB.newTotals() }
				AB.merge(totals[disc].before, a)
				AB.merge(totals[disc].after, b)
				lipWarn += r.lip.warned
				lipTake += r.lip.takeoffs
				lipStreaks += r.lip.streaks
				for _, v in r.lip.lead do
					table.insert(leads, v)
				end
				for _, v in r.lip.err do
					table.insert(errs, math.abs(v))
				end
				for key, v in r.steps do
					steps[key] = math.max(steps[key], v)
				end
				boardPen = math.max(boardPen, r.board.worstPen)
				boardFrames += r.board.frames
				boardBad += r.board.penFrames
			end
		end
	end
end
print("")
for _, disc in FB.DISCIPLINES do
	local t = totals[disc]
	if t then
		local a, b = t.before, t.after
		local n = math.max(a.frames, 1)
		print(
			string.format(
				"TOTAL %-9s %7d images | pénétration max %.2f -> %.2f, part en défaut %.2f %% -> %.2f %%, moyenne %.3f -> %.3f | flottement max %.2f -> %.2f, part %.2f %% -> %.2f %% | pas d'articulation max %.1f° -> %.1f° par image | hors de portée %.2f / trop près %.2f",
				disc,
				a.frames,
				a.worstPen,
				b.worstPen,
				100 * a.penFrames / n,
				100 * b.penFrames / n,
				a.sumPen / n,
				b.sumPen / n,
				a.worstFloat,
				b.worstFloat,
				100 * a.floatFrames / n,
				100 * b.floatFrames / n,
				a.maxJointStep,
				b.maxJointStep,
				b.worstShort,
				b.worstOver
			)
		)
		print(
			string.format(
				"      %-9s pas d'articulation des jambes : images au-delà de 30° %d -> %d, au-delà de 45° %d -> %d (sur %d poses)",
				disc,
				a.over30,
				b.over30,
				a.over45,
				b.over45,
				b.poses
			)
		)
	end
end
table.sort(leads)
table.sort(errs)
local function pct(t, p)
	return if #t == 0 then 0 else t[math.clamp(math.ceil(#t * p), 1, #t)]
end
print(
	string.format(
		"Lèvres : %d décollages, %d annoncés (%d annonces en tout, %.0f %% sans décollage) ; avance médiane %.2f s (10e centile %.2f s) ; erreur de temps médiane %.2f s, 90e centile %.2f s",
		lipTake,
		lipWarn,
		lipStreaks,
		100 * math.max(0, lipStreaks - lipWarn) / math.max(lipStreaks, 1),
		pct(leads, 0.5),
		pct(leads, 0.1),
		pct(errs, 0.5),
		pct(errs, 0.9)
	)
)
print(
	string.format(
		"Vitesses max : inclinaison %.2f rad/s au sol (%.2f en l'air), carre %.2f rad/s, flexion %.2f studs/s, poids IK %.1f /s",
		steps.bankGround,
		steps.bank,
		steps.edge,
		steps.comp,
		steps.weight
	)
)
print(string.format("Planche contre le terrain (hors animation) : pénétration max %.2f, %.1f %% des images au-delà de %.2f", boardPen, 100 * boardBad / math.max(boardFrames, 1), AB.TOL_PEN))
print(string.format("Durée : %.0f s", os.clock() - t0))
if csv then
	fs.writeDir("build/ressenti")
	fs.writeFile("build/ressenti/anim_sol.csv", table.concat(lines, "\n") .. "\n")
	print("écrit : build/ressenti/anim_sol.csv")
end
