-- Payout : calcul serveur d'une récompense d'activité (logique pure, config injectée, aucune API Roblox).
-- Applique : fourchette de Config.Rewards.Activities, anti-répétition par contenu, premières fois, exploration unique,
-- durée minimale. Les plafonds journaliers (souple, dur, jetons, réputation) sont appliqués ensuite par Economy.grant :
-- ce module ne les duplique pas.
-- Aucune valeur n'est lue du client : la requête vient d'un service serveur (course, slalom, bataille...) qui a lui-même
-- mesuré durée, place et score.
--
-- req = { activity, difficulty [0,1], factor [0,1], result "finish"|"podium"|"win", content, durationSec }
-- state (persisté dans PlayerData.progression.af) = { recent = { {c, t} }, seenA = {}, seenC = {}, }

local Payout = {}

local MAX_RECENT = 40
local MAX_SEEN_CONTENT = 400

function Payout.newState()
	return { recent = {}, seenA = {}, seenC = {} }
end

local function count(t)
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

-- Complète un état chargé depuis une sauvegarde ancienne ou altérée.
function Payout.normalize(st)
	st.recent = type(st.recent) == "table" and st.recent or {}
	st.seenA = type(st.seenA) == "table" and st.seenA or {}
	st.seenC = type(st.seenC) == "table" and st.seenC or {}
	return st
end

-- cfg = { Rewards, Economy } ; now = secondes Unix.
-- Retour : nil, raison  |  { amounts = { coins, tokens, xp, reputation }, reputation, firstTime, baseCoins, repeatMultiplier }
function Payout.compute(cfg, st, req, now: number)
	local Rewards, AF = cfg.Rewards, cfg.Economy.AntiFarm
	local model = type(req) == "table" and Rewards.Activities[req.activity]
	if not model then
		return nil, "unknown_activity"
	end
	if type(req.content) ~= "string" or #req.content == 0 or #req.content > 64 then
		return nil, "invalid_content"
	end
	if type(req.durationSec) ~= "number" or req.durationSec ~= req.durationSec or req.durationSec < AF.minRunSeconds then
		return nil, "too_short"
	end
	local difficulty = type(req.difficulty) == "number" and req.difficulty == req.difficulty and req.difficulty or 0
	local factor = type(req.factor) == "number" and req.factor == req.factor and req.factor or 0
	local result = req.result
	if result ~= "finish" and result ~= "podium" and result ~= "win" then
		result = "finish"
	end
	Payout.normalize(st)

	-- exploration : une seule récompense par point d'intérêt
	local oneTime = model.oneTimePerContent == true
	local alreadySeen = st.seenC[req.content] == true
	local base = 0
	if not (oneTime and alreadySeen) then
		base = Rewards.payout(req.activity, difficulty, factor)
	end

	-- anti-répétition sur le même contenu dans la fenêtre
	local recent, kept = 0, {}
	for _, e in st.recent do
		if now - e.t < AF.windowSeconds then
			table.insert(kept, e)
			if e.c == req.content then
				recent += 1
			end
		end
	end
	local mults = AF.repeatMultiplier
	local repeatMult = if oneTime then 1 else mults[math.min(recent + 1, #mults)]
	local coins = math.floor(base * repeatMult + 0.5)

	-- premières fois (comptées dans le versement ; plafond par versement d'Economy déjà prévu pour elles)
	local firstTime = 0
	if base > 0 then
		if not st.seenA[req.activity] then
			firstTime += model.firstTime
		end
		if not alreadySeen then
			firstTime += math.floor(model.min * model.firstOnContent)
		end
	end

	-- jetons et réputation selon le résultat (plafonds quotidiens : Economy)
	local tokens = if base > 0 and model.tokens and model.tokens[result] then model.tokens[result] else 0
	local reputation = if base > 0 and model.reputation[result] then model.reputation[result] else 0

	-- mise à jour de l'état (après tous les calculs)
	if base > 0 then
		table.insert(kept, { c = req.content, t = now })
		while #kept > MAX_RECENT do
			table.remove(kept, 1)
		end
		st.seenA[req.activity] = true
		if count(st.seenC) < MAX_SEEN_CONTENT then
			st.seenC[req.content] = true
		end
	end
	st.recent = kept

	return {
		amounts = { coins = coins + firstTime, tokens = tokens, xp = math.floor(coins * cfg.Economy.XPRatio + 0.5), reputation = reputation },
		reputation = reputation,
		firstTime = firstTime,
		baseCoins = coins,
		repeatMultiplier = repeatMult,
	}
end

-- Applique les multiplicateurs de passes (Boutique : GamePassService.multiplier(player, monnaie, activité)) aux montants.
-- multiplierFor(currency) -> nombre ; borné à [1, maxMultiplier] ici aussi (défense en profondeur). Réputation jamais multipliée.
function Payout.applyMultipliers(amounts, multiplierFor, maxMultiplier: number)
	local out = table.clone(amounts)
	for _, currency in { "coins", "tokens", "xp" } do
		local base = amounts[currency]
		if base and base > 0 then
			local m = multiplierFor(currency)
			if type(m) ~= "number" or m ~= m then
				m = 1
			end
			out[currency] = math.floor(base * math.clamp(m, 1, maxMultiplier) + 0.5)
		end
	end
	return out
end

return Payout
