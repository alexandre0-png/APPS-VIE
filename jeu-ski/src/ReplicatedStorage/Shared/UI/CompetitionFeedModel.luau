--!strict
-- Shared/UI/CompetitionFeedModel : présentation des retours de compétition (temps intermédiaires, arrivée, résultats de manche et de
-- concours de freestyle). PUR et testé sous Lune. Les valeurs viennent du serveur (non fiables : validées et bornées ici) ; le
-- client n'a aucune autorité et n'affiche aucun montant.

local Model = {}

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local MEDALS = { gold = true, silver = true, bronze = true }
local NOTE_KEYS = { "difficulty", "execution", "amplitude", "chaining" }
Model.NoteKeys = NOTE_KEYS

-- « 1:23.45 » ou « 23.45 » (temps de course, centièmes).
function Model.formatTime(seconds: any): string
	if not isFinite(seconds) or seconds < 0 then
		return "--"
	end
	local total = math.floor(seconds * 100 + 0.5)
	local cs, s, m = total % 100, math.floor(total / 100) % 60, math.floor(total / 6000)
	return if m > 0 then string.format("%d:%02d.%02d", m, s, cs) else string.format("%d.%02d", s, cs)
end

-- Écart signé « +0.42 » / « −0.42 » (secondes, centièmes).
function Model.formatDelta(delta: any): string
	if not isFinite(delta) then
		return ""
	end
	local v = math.floor(math.abs(delta) * 100 + 0.5) / 100
	if v == 0 then
		return "±0.00"
	end
	return string.format("%s%.2f", if delta < 0 then "−" else "+", v)
end

-- Événement `checkpoint` du serveur -> vue du temps intermédiaire. tone : "ahead" (vert) | "behind" (rouge) | "even" | "none"
-- (pas de référence : première course sur ce parcours).
function Model.splitView(ev: any)
	if type(ev) ~= "table" or not isFinite(ev.t) then
		return nil
	end
	local tone, delta = "none", nil
	if isFinite(ev.delta) then
		delta = ev.delta
		tone = if math.abs(ev.delta) < 0.005 then "even" elseif ev.delta < 0 then "ahead" else "behind"
	end
	return {
		time = Model.formatTime(ev.t),
		deltaText = if delta then Model.formatDelta(delta) else "",
		tone = tone,
		index = if isFinite(ev.index) then math.floor(ev.index) else nil,
	}
end

-- Événement `finish` -> { place, time, gapText, photo }.
function Model.finishView(ev: any)
	if type(ev) ~= "table" or not isFinite(ev.time) then
		return nil
	end
	return {
		place = if isFinite(ev.place) then math.max(1, math.floor(ev.place)) else nil,
		time = Model.formatTime(ev.time),
		gapText = if isFinite(ev.gap) and ev.gap > 0 then "+" .. Model.formatTime(ev.gap) else "",
		photo = ev.photo == true,
		penalty = if isFinite(ev.penalty) and ev.penalty > 0 then ev.penalty else nil,
	}
end

-- Porte manquée : { missed, penalty } ou nil.
function Model.gateMissedView(ev: any)
	if type(ev) ~= "table" or ev.type ~= "gate_missed" then
		return nil
	end
	return {
		missed = if isFinite(ev.missed) then math.floor(ev.missed) else 1,
		penalty = if isFinite(ev.penalty) then ev.penalty else 0,
	}
end

-- Podium d'une course (RaceResult.podium) : liste bornée { key, rank, time } triée par rang.
function Model.podiumView(list: any)
	local out = {}
	if type(list) ~= "table" then
		return out
	end
	for _, e in list do
		if type(e) == "table" and type(e.key) == "string" and isFinite(e.rank) and #out < 3 then
			table.insert(out, {
				key = e.key,
				rank = math.clamp(math.floor(e.rank), 1, 3),
				time = if isFinite(e.time) then Model.formatTime(e.time) else nil,
				total = if isFinite(e.total) then math.floor(e.total) else nil,
			})
		end
	end
	table.sort(out, function(a, b)
		return a.rank < b.rank
	end)
	return out
end

local function cleanNotes(notes: any)
	if type(notes) ~= "table" then
		return nil
	end
	local out = {}
	for _, k in NOTE_KEYS do
		out[k] = if isFinite(notes[k]) then math.clamp(notes[k], 0, 10) else 0
	end
	return out
end

local function cleanBest(best: any)
	if type(best) ~= "table" or not isFinite(best.spin) then
		return nil
	end
	return { spin = math.floor(best.spin), grab = if type(best.grab) == "string" then string.sub(best.grab, 1, 24) else nil, airTime = if isFinite(best.airTime) then best.airTime else 0 }
end

-- FreestyleState « round_result » -> vue ou nil.
function Model.roundResultView(state: any)
	if type(state) ~= "table" or state.phase ~= "round_result" or not isFinite(state.score) then
		return nil
	end
	return {
		round = if isFinite(state.round) then math.floor(state.round) else 1,
		rounds = if isFinite(state.rounds) then math.floor(state.rounds) else 1,
		score = math.max(0, math.floor(state.score)),
		total = if isFinite(state.total) then math.max(0, math.floor(state.total)) else 0,
		rank = if isFinite(state.rank) then math.max(1, math.floor(state.rank)) else nil,
		players = if isFinite(state.players) then math.max(1, math.floor(state.players)) else nil,
		notes = cleanNotes(state.notes),
		jury = if isFinite(state.jury) then math.clamp(state.jury, 0, 100) else nil,
		tricks = if isFinite(state.tricks) then math.max(0, math.floor(state.tricks)) else 0,
		best = cleanBest(state.best),
		missing = state.missing == true,
		nextAt = if isFinite(state.nextAt) then state.nextAt else nil,
	}
end

-- FreestyleState « ended » enrichi (notes du jury, médaille, record, manches) -> vue, ou nil si le message est l'ancien format
-- (sans détail : l'écran de résultat d'origine de l'interface s'en charge).
function Model.endedView(state: any)
	if type(state) ~= "table" or state.phase ~= "ended" or not isFinite(state.total) then
		return nil
	end
	local rounds = {}
	if type(state.rounds) == "table" then
		for i = 1, math.min(#state.rounds, 6) do
			rounds[i] = if isFinite(state.rounds[i]) then math.max(0, math.floor(state.rounds[i])) else 0
		end
	end
	return {
		rank = if isFinite(state.rank) then math.max(1, math.floor(state.rank)) else nil,
		status = if state.status == "ranked" or state.status == "incomplete" or state.status == "dq" then state.status else "incomplete",
		total = math.max(0, math.floor(state.total)),
		players = if isFinite(state.players) then math.max(1, math.floor(state.players)) else nil,
		medal = if type(state.medal) == "string" and MEDALS[state.medal] then state.medal else nil,
		record = state.record == true,
		previousBest = if isFinite(state.previousBest) then math.floor(state.previousBest) else nil,
		notes = cleanNotes(state.notes),
		jury = if isFinite(state.jury) then math.clamp(state.jury, 0, 100) else nil,
		tricks = if isFinite(state.tricks) then math.max(0, math.floor(state.tricks)) else 0,
		best = cleanBest(state.best),
		rounds = rounds,
		podium = Model.podiumView(state.podium),
		reward = state.reward == true,
		rewardReason = if type(state.rewardReason) == "string" then state.rewardReason else nil,
		detailed = state.notes ~= nil or state.medal ~= nil or state.rounds ~= nil,
	}
end

-- Valeur affichée d'un compteur qui monte : easing « ease-out » de `from` à `to` sur `duration` s ; entier.
function Model.countUp(from: number, to: number, elapsed: number, duration: number): number
	if duration <= 0 or elapsed >= duration then
		return to
	end
	if elapsed <= 0 then
		return from
	end
	local x = elapsed / duration
	local eased = 1 - (1 - x) ^ 3
	return math.floor(from + (to - from) * eased + 0.5)
end

-- Mise en page (pixels, écran en coordonnées d'IgnoreGuiInset) : toasts de course empilés sous la boussole et les indices de
-- l'interface (y >= ToastTop), 3 au maximum, largeur bornée ; carte freestyle centrée, bornée à 92 % de la largeur et 90 % de la hauteur.
Model.ToastTop = 160
Model.ToastSlots = 3
Model.ToastHeight = 34
Model.ToastGap = 4
function Model.toastRect(viewW: number, _viewH: number, slot: number, topInset: number?)
	local width = math.min(520, math.floor(viewW * 0.92))
	local top = math.max(Model.ToastTop, topInset or 0)
	local y = top + (math.clamp(slot, 1, Model.ToastSlots) - 1) * (Model.ToastHeight + Model.ToastGap)
	return { x = math.floor((viewW - width) / 2), y = y, w = width, h = Model.ToastHeight }
end

function Model.cardRect(viewW: number, viewH: number)
	local w = math.min(420, math.floor(viewW * 0.92))
	local h = math.floor(viewH * 0.9)
	return { x = math.floor((viewW - w) / 2), y = math.floor((viewH - h) / 2), w = w, h = h }
end

return Model
