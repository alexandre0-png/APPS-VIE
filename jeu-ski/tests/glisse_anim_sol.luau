-- Vérification FK des pieds et des skis sur les 18 pistes (lot 3 du ressenti) : rejoue chaque piste avec l'expert et le débutant,
-- à ski et en snowboard (physique réelle, clips réels), reconstruit le squelette par AnimRig.fk à chaque image de glisse au sol
-- et mesure la distance des skis (5 points par ski) ou des semelles (dessus de la planche) au sol, avant et après GlisseAnimLink.
-- Simulé : champ de hauteur du massif (pas le terrain voxélisé de Roblox), R15 par défaut. Rien n'est vu à l'écran.
local H = require("./lib/harness")
local FB = require("../tools/lib/feel_bench")
local AB = require("../tools/lib/anim_bench")
local LinkCfg = require("../src/ReplicatedStorage/Config/GlisseLink")

local cfg = FB.config("actuel")
local tracks = FB.openTracks()
local totals = { ski = { before = AB.newTotals(), after = AB.newTotals() }, snowboard = { before = AB.newTotals(), after = AB.newTotals() } }
local steps = { bank = 0, bankGround = 0, edge = 0, comp = 0, weight = 0 }
local worstRun = { pen = 0, id = "" }
local runs, finished = 0, 0
local lipTake, lipWarn = 0, 0
local lipStreaks, over30, over45, maxStep = 0, 0, 0, 0

for _, track in ipairs(tracks) do
	for _, disc in FB.DISCIPLINES do
		for _, pilot in { "expert", "debutant" } do
			local r = AB.run(cfg, track, disc, pilot, 1)
			runs += 1
			if r.run.finished then
				finished += 1
			end
			AB.merge(totals[disc].before, r.before)
			AB.merge(totals[disc].after, r.after)
			for key, v in r.steps do
				steps[key] = math.max(steps[key], v)
			end
			if r.after.worstPen > worstRun.pen then
				worstRun.pen, worstRun.id = r.after.worstPen, track.id .. "/" .. disc .. "/" .. pilot
			end
			lipTake += r.lip.takeoffs
			lipWarn += r.lip.warned
			lipStreaks += r.lip.streaks
			over30 += r.after.over30
			over45 += r.after.over45
			maxStep = math.max(maxStep, r.after.maxJointStep)
		end
	end
end

local ski, board = totals.ski, totals.snowboard
print(
	string.format(
		"  ski : %d images ; pénétration max %.2f -> %.2f ; part > %.2f : %.2f %% -> %.2f %% ; flottement max %.2f -> %.2f",
		ski.before.frames,
		ski.before.worstPen,
		ski.after.worstPen,
		AB.TOL_PEN,
		100 * ski.before.penFrames / ski.before.frames,
		100 * ski.after.penFrames / ski.after.frames,
		ski.before.worstFloat,
		ski.after.worstFloat
	)
)
print(
	string.format(
		"  snowboard : %d images ; semelle dans la planche max %.2f -> %.2f ; part > %.2f : %.2f %% -> %.2f %%",
		board.before.frames,
		board.before.worstPen,
		board.after.worstPen,
		AB.TOL_PEN,
		100 * board.before.penFrames / board.before.frames,
		100 * board.after.penFrames / board.after.frames
	)
)

H.test("les 18 pistes sont rejouées (2 pilotes, 2 disciplines) et terminées", function()
	H.eq(#tracks, 18, "pistes ouvertes")
	H.eq(runs, 72, "descentes")
	H.eq(finished, 72, "descentes terminées")
	H.ok(ski.after.frames > 40000 and board.after.frames > 40000, "assez d'images mesurées")
end)

-- Tolérances : 0,12 stud = épaisseur du ski (enfoncé de moins que son épaisseur, sa face supérieure reste visible) ;
-- 0,25 stud = pire cas admis aux quarts du ski, que le solveur ne lit pas (ski rigide de 6,2 studs posé sur des bosses de 7).
H.test("ski : aucun ski ne traverse la neige au-delà de la tolérance", function()
	H.ok(ski.after.worstPen <= 0.25, "pire pénétration " .. ski.after.worstPen .. " (" .. worstRun.id .. ")")
	H.ok(ski.after.penFrames / ski.after.frames <= 0.005, "part d'images au-delà de 0,12 : " .. ski.after.penFrames / ski.after.frames)
end)

H.test("ski : aucun ski ne flotte au-dessus de la neige au-delà de 0,3 stud", function()
	H.ok(ski.after.worstFloat <= AB.TOL_FLOAT, "pire flottement " .. ski.after.worstFloat)
	H.eq(ski.after.floatFrames, 0, "images en défaut")
end)

H.test("ski : la mesure d'avant est bien pire (le test voit le défaut qu'il garde)", function()
	H.ok(ski.before.worstPen > 1, "pénétration d'avant " .. ski.before.worstPen)
	H.ok(ski.before.penFrames / ski.before.frames > 0.9, "part d'avant")
	H.ok(ski.after.sumPen < ski.before.sumPen * 0.05, "pénétration moyenne divisée par 20 au moins")
end)

H.test("snowboard : les semelles restent sur la planche (ni dedans, ni au-dessus)", function()
	H.ok(board.before.worstPen > 0.15, "avant : semelles dans la planche " .. board.before.worstPen)
	H.ok(board.after.worstPen <= 0.02, "pire pénétration " .. board.after.worstPen)
	H.ok(board.after.worstFloat <= 0.02, "pire flottement " .. board.after.worstFloat)
end)

H.test("les jambes restent dans les longueurs du rig (jamais étirées, genou jamais au-delà de la butée)", function()
	for _, t in { ski, board } do
		H.ok(t.after.worstShort <= 0.02, "cible hors de portée de " .. t.after.worstShort)
		H.ok(t.after.worstOver <= 0.05, "cible trop proche de " .. t.after.worstOver)
	end
end)

H.test("inclinaison, carre, flexion et poids restent continus sur toutes les descentes", function()
	H.ok(steps.bankGround <= LinkCfg.body.bankSlew + 1e-6, "inclinaison au sol " .. steps.bankGround .. " rad/s")
	H.ok(steps.bank <= LinkCfg.body.airSlew + 1e-6, "inclinaison en l'air " .. steps.bank .. " rad/s")
	H.ok(steps.edge <= LinkCfg.skis.slew + 1e-6, "carre " .. steps.edge .. " rad/s")
	-- ressort critique : vitesse maximale = amplitude × fréquence / e
	local vmax = (LinkCfg.jump.landMax + LinkCfg.jump.lipDrop) * LinkCfg.jump.freq / math.exp(1)
	H.ok(steps.comp <= vmax, "flexion " .. steps.comp .. " studs/s pour " .. vmax)
	H.ok(steps.weight <= 1 / LinkCfg.ik.weightIn + 1e-6, "poids " .. steps.weight .. " /s")
end)

H.test("la lèvre est annoncée avant une part notable des décollages", function()
	H.ok(lipTake >= 50, "décollages observés : " .. lipTake)
	H.ok(lipWarn / lipTake >= 0.35, "part annoncée : " .. lipWarn / lipTake)
end)

H.test("lèvre : au plus 35 % des annonces ne sont suivies d'aucun décollage (deux recherches concordantes exigées)", function()
	H.ok(lipStreaks >= 30, "annonces observées : " .. lipStreaks)
	local falseShare = (lipStreaks - lipWarn) / lipStreaks
	H.ok(falseShare <= 0.35, string.format("part d'annonces sans décollage : %.0f %% (%d annonces, %d suivies)", 100 * falseShare, lipStreaks, lipWarn))
end)

H.test("pose : aucune articulation de jambe ne tourne de plus de 45° en une image (réception, décollage, bosses)", function()
	H.eq(over45, 0, string.format("images au-delà de 45° (pas max %.1f°)", maxStep))
	H.ok(over30 <= 20, "images au-delà de 30° : " .. over30)
end)

H.finish("glisse_anim_sol")
