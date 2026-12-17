-- Jury : notes détaillées d'une manche de freestyle (difficulté, exécution, amplitude, enchaînement), calculées SUR LE SERVEUR
-- à partir des figures validées par Glisse (FreestyleApi.trickLanded). Logique pure, sans Roblox.
-- Les notes EXPLIQUENT le score mesuré par Glisse (affichage détaillé, médailles) ; le classement du concours reste celui du
-- score mesuré (FreestyleContestCore) : aucune valeur du client n'entre ici, aucun montant.
--
-- trick = { points, spin 0|180..1080, grab?, airTime (s), switch, sketchy }   (forme de FreestyleApi.trickLanded)
-- Notes sur 10 ; `total` sur 100 = somme pondérée selon l'épreuve (slopestyle | bigair | halfpipe).

local Jury = {}
Jury.__index = Jury

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function round1(n: number): number
	return math.floor(n * 10 + 0.5) / 10
end

local function clamp10(n: number): number
	return math.clamp(n, 0, 10)
end

-- Valide et normalise une figure (non fiable) ; nil si invalide.
function Jury.cleanTrick(cfg, trick: any)
	if type(trick) ~= "table" or not finite(trick.spin) or not finite(trick.airTime) then
		return nil
	end
	if trick.spin < 0 or trick.spin > cfg.MaxSpin or trick.airTime < 0 or trick.airTime > cfg.MaxAirTime then
		return nil
	end
	local flips = if finite(trick.flips) and math.abs(trick.flips) <= cfg.MaxFlips then math.floor(trick.flips) else 0
	local grab = if type(trick.grab) == "string" and #trick.grab > 0 then string.sub(trick.grab, 1, 24) else nil
	return {
		spin = math.floor(trick.spin),
		flips = flips, -- signé : + salto arrière, − salto avant (Glisse)
		grab = grab,
		airTime = trick.airTime,
		switch = trick.switch == true,
		sketchy = trick.sketchy == true,
	}
end

local function difficultyOf(cfg, t): number
	local d = cfg.Difficulty
	local v = t.spin / d.SpinDivisor * d.SpinWeight
		+ (if t.grab then d.GrabBonus else 0)
		+ (if t.switch then d.SwitchBonus else 0)
		+ math.abs(t.flips) * d.FlipBonus
		+ math.min(1, t.airTime / 3) * d.AirBonus
	return clamp10(v)
end

local function topMean(list: { number }, n: number): number
	if #list == 0 then
		return 0
	end
	local sorted = table.clone(list)
	table.sort(sorted, function(a, b)
		return a > b
	end)
	local sum, count = 0, math.min(n, #sorted)
	for i = 1, count do
		sum += sorted[i]
	end
	return sum / count
end

-- Note d'une liste de figures pour une épreuve. Retour : { notes = { difficulty, execution, amplitude, chaining }, total,
-- tricks, best = { spin, grab, airTime }? }.
function Jury.score(cfg, tricks: { any }, event: string?)
	local ev = cfg.Events[event or cfg.DefaultEvent] or cfg.Events[cfg.DefaultEvent]
	local n = #tricks
	if n == 0 then
		return { notes = { difficulty = 0, execution = 0, amplitude = 0, chaining = 0 }, total = 0, tricks = 0 }
	end
	local diffs, airs, sketchy, signatures, distinct, combos = {}, {}, 0, {}, 0, 0
	local best
	for _, t in tricks do
		table.insert(diffs, difficultyOf(cfg, t))
		table.insert(airs, t.airTime)
		if t.sketchy then
			sketchy += 1
		end
		local sig = tostring(t.spin) .. ":" .. tostring(t.flips) .. ":" .. tostring(t.grab) .. ":" .. tostring(t.switch)
		-- combo : figure qui associe au moins deux éléments (vrille, salto, saisie)
		local elements = (if t.spin >= 180 then 1 else 0) + (if t.flips ~= 0 then 1 else 0) + (if t.grab then 1 else 0)
		if elements >= 2 then
			combos += 1
		end
		if not signatures[sig] then
			signatures[sig] = true
			distinct += 1
		end
		if not best or difficultyOf(cfg, t) > difficultyOf(cfg, best) then
			best = t
		end
	end
	local volume = math.min(1, n / ev.targetTricks)
	local variety = distinct / n
	local notes = {
		difficulty = round1(topMean(diffs, cfg.Difficulty.TopN)),
		execution = round1(clamp10(10 * (1 - sketchy / n * cfg.SketchyWeight))),
		amplitude = round1(clamp10(topMean(airs, 3) / ev.targetAir * 10)),
		chaining = round1(clamp10(10 * volume * (0.5 + 0.5 * variety) + cfg.ComboBonus * math.min(1, combos / n) * volume)),
	}
	local w = ev.weights
	local total = (notes.difficulty * w.difficulty + notes.execution * w.execution + notes.amplitude * w.amplitude + notes.chaining * w.chaining) * 10
	return {
		notes = notes,
		total = round1(math.clamp(total, 0, 100)),
		tricks = n,
		best = { spin = best.spin, flips = best.flips, grab = best.grab, airTime = round1(best.airTime) },
	}
end

-- Médaille selon le rang final ; aucune en peloton réduit (solo) ni sans rang.
function Jury.medal(rank: number?, solo: boolean?): string?
	if solo or not rank then
		return nil
	end
	return if rank == 1 then "gold" elseif rank == 2 then "silver" elseif rank == 3 then "bronze" else nil
end

----------------------------------------------------------------------------------------------------
-- Registre des figures d'un concours : clé joueur -> manche -> liste bornée
----------------------------------------------------------------------------------------------------

function Jury.new(cfg)
	return setmetatable({ cfg = cfg, tricks = {} }, Jury)
end

-- Enregistre une figure validée par Glisse pour la manche `round`. Retour : true si retenue.
function Jury:add(key: string, round: number, trick: any): boolean
	local t = Jury.cleanTrick(self.cfg, trick)
	if not t or type(round) ~= "number" then
		return false
	end
	local byRound = self.tricks[key]
	if not byRound then
		byRound = {}
		self.tricks[key] = byRound
	end
	local list = byRound[round]
	if not list then
		list = {}
		byRound[round] = list
	end
	if #list >= self.cfg.MaxTricksPerRound then
		return false
	end
	table.insert(list, t)
	return true
end

function Jury:round(key: string, round: number, event: string?)
	local list = self.tricks[key] and self.tricks[key][round] or {}
	return Jury.score(self.cfg, list, event)
end

-- Moyenne des notes sur les manches jouées (au moins une figure) ; total = moyenne des totaux de manche.
function Jury:summary(key: string, rounds: number, event: string?)
	local acc = { difficulty = 0, execution = 0, amplitude = 0, chaining = 0 }
	local total, played, tricks, best = 0, 0, 0, nil
	for r = 1, rounds do
		local s = self:round(key, r, event)
		if s.tricks > 0 then
			played += 1
			total += s.total
			tricks += s.tricks
			for k in acc do
				acc[k] += s.notes[k]
			end
			if s.best and (not best or s.total > best.total) then
				best = { spin = s.best.spin, flips = s.best.flips, grab = s.best.grab, airTime = s.best.airTime, total = s.total }
			end
		end
	end
	if played == 0 then
		return { notes = acc, total = 0, tricks = 0, rounds = 0 }
	end
	for k in acc do
		acc[k] = round1(acc[k] / played)
	end
	return { notes = acc, total = round1(total / played), tricks = tricks, rounds = played, best = best }
end

function Jury:forget(key: string)
	self.tricks[key] = nil
end

return Jury
