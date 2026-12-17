-- Tests CompetitionFeedModel : temps intermédiaires (vert/rouge), arrivée/photo-finish, résultats de manche et de concours (pur).
local H = require("./lib/harness")
local M = require("../src/ReplicatedStorage/Shared/UI/CompetitionFeedModel")

H.test("formats : temps de course et écarts signés", function()
	H.eq(M.formatTime(23.456), "23.46")
	H.eq(M.formatTime(83.5), "1:23.50")
	H.eq(M.formatTime(0), "0.00")
	H.eq(M.formatTime(-1), "--")
	H.eq(M.formatTime(0 / 0), "--")
	H.eq(M.formatDelta(-0.424), "−0.42")
	H.eq(M.formatDelta(1.2), "+1.20")
	H.eq(M.formatDelta(0.001), "±0.00")
	H.eq(M.formatDelta("x"), "")
end)

H.test("temps intermédiaire : vert en avance, rouge en retard, neutre sans référence", function()
	H.eq(M.splitView({ t = 12.3, delta = -0.5 }).tone, "ahead")
	H.eq(M.splitView({ t = 12.3, delta = 0.5 }).tone, "behind")
	H.eq(M.splitView({ t = 12.3, delta = 0.001 }).tone, "even")
	local first = M.splitView({ t = 12.3, index = 2 })
	H.eq(first.tone, "none")
	H.eq(first.deltaText, "")
	H.eq(first.index, 2)
	H.eq(M.splitView({ t = 12.3, delta = -0.5 }).deltaText, "−0.50")
	H.eq(M.splitView({ delta = 1 }), nil)
	H.eq(M.splitView("x"), nil)
end)

H.test("arrivée : place, écart, photo-finish, pénalité ; porte manquée ; podium borné", function()
	local f = M.finishView({ time = 31.2, place = 2, gap = 0.08, photo = true, penalty = 5 })
	H.eq(f.place, 2)
	H.eq(f.gapText, "+0.08")
	H.ok(f.photo)
	H.eq(f.penalty, 5)
	H.eq(M.finishView({ time = 31.2, place = 1, gap = 0 }).gapText, "")
	H.eq(M.finishView({ place = 1 }), nil)
	local g = M.gateMissedView({ type = "gate_missed", missed = 2, penalty = 5 })
	H.eq(g.missed, 2)
	H.eq(g.penalty, 5)
	H.eq(M.gateMissedView({ type = "gate_passed" }), nil)
	local pod = M.podiumView({ { key = "b", rank = 2, time = 30 }, { key = "a", rank = 1, time = 29.5 }, { key = "c", rank = 3 }, { key = "d", rank = 3 }, "x", { rank = 1 } })
	H.eq(#pod, 3)
	H.eq(pod[1].key, "a")
	H.eq(pod[1].time, "29.50")
	H.eq(M.podiumView(nil)[1], nil)
end)

H.test("résultat de manche : notes bornées 0..10, valeurs invalides neutralisées", function()
	local v = M.roundResultView({
		phase = "round_result",
		round = 1,
		rounds = 2,
		score = 4200.7,
		total = 4200,
		rank = 2,
		players = 5,
		notes = { difficulty = 99, execution = -3, amplitude = "x", chaining = 6.5 },
		jury = 140,
		tricks = 5,
		best = { spin = 720, grab = "indy", airTime = 2.1 },
	})
	H.eq(v.score, 4200)
	H.eq(v.notes.difficulty, 10)
	H.eq(v.notes.execution, 0)
	H.eq(v.notes.amplitude, 0)
	H.eq(v.notes.chaining, 6.5)
	H.eq(v.jury, 100)
	H.eq(v.best.spin, 720)
	H.eq(M.roundResultView({ phase = "ended", score = 1 }), nil)
	H.eq(M.roundResultView({ phase = "round_result", score = 0 / 0 }), nil)
	H.eq(M.roundResultView({ phase = "round_result", score = 10 }).notes, nil, "sans jury : pas de notes")
end)

H.test("fin de concours : médaille valide, record, manches ; ancien format = non détaillé", function()
	local e = M.endedView({
		phase = "ended",
		total = 18000,
		rank = 1,
		status = "ranked",
		players = 4,
		medal = "gold",
		record = true,
		previousBest = 15000,
		notes = { difficulty = 7, execution = 8, amplitude = 6, chaining = 5 },
		jury = 66,
		rounds = { 9000, 9000 },
		podium = { { key = "2", rank = 1, total = 18000 } },
		reward = true,
	})
	H.eq(e.medal, "gold")
	H.ok(e.record and e.reward and e.detailed)
	H.eq(e.previousBest, 15000)
	H.eq(#e.rounds, 2)
	H.eq(e.podium[1].total, 18000)
	H.eq(M.endedView({ phase = "ended", total = 100, medal = "platine" }).medal, nil, "médaille inconnue ignorée")
	local old = M.endedView({ phase = "ended", total = 100, rank = 2, status = "ranked", reward = false })
	H.ok(not old.detailed)
	H.eq(M.endedView({ phase = "live", total = 1 }), nil)
end)

H.test("compteur qui monte : borné, monotone, termine exactement sur la valeur", function()
	H.eq(M.countUp(0, 1000, 0, 1), 0)
	H.eq(M.countUp(0, 1000, 1, 1), 1000)
	H.eq(M.countUp(0, 1000, 5, 1), 1000)
	H.eq(M.countUp(0, 1000, 0.5, 0), 1000)
	local prev = -1
	for i = 0, 20 do
		local v = M.countUp(0, 1000, i / 20, 1)
		H.ok(v >= prev and v >= 0 and v <= 1000)
		prev = v
	end
end)

H.test("mise en page : toasts sous la boussole (y >= 160), 3 maximum sans chevauchement, dans l'écran en 800x360 et 390x844", function()
	for _, view in { { 800, 360 }, { 390, 844 }, { 1920, 1080 }, { 320, 568 } } do
		local w, h = view[1], view[2]
		local prev
		for slot = 1, 3 do
			local r = M.toastRect(w, h, slot)
			H.ok(r.y >= 160, "sous la boussole")
			H.ok(r.x >= 0 and r.x + r.w <= w, "dans la largeur " .. w)
			H.ok(r.w <= 520 and r.w <= w * 0.92 + 1, "largeur bornée")
			if h >= 360 then
				H.ok(r.y + r.h <= h, "dans la hauteur " .. h .. " slot " .. slot)
			end
			if prev then
				H.ok(r.y >= prev.y + prev.h, "pas de chevauchement")
			end
			prev = r
		end
		H.eq(M.toastRect(w, h, 9).y, M.toastRect(w, h, 3).y, "au plus 3 emplacements")
		local c = M.cardRect(w, h)
		H.ok(c.x >= 0 and c.y >= 0 and c.x + c.w <= w and c.y + c.h <= h, "carte dans l'écran")
		H.ok(c.h <= h * 0.9 + 1)
	end
	-- sous l'inset du coin supérieur droit de l'interface
	H.eq(M.toastRect(800, 360, 1, 200).y, 200)
	H.eq(M.toastRect(800, 360, 1, 50).y, 160)
end)

H.finish("competition_feed")
