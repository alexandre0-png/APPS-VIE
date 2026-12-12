-- Payout : calcul serveur d'une récompense d'activité (logique pure, config injectée, aucune API Roblox).
-- Applique : fourchette de Config.Rewards.Model, anti-répétition par contenu, plafond souple de pièces,
-- plafonds de jetons et de réputation, premières fois, exploration unique. Le plafond dur est appliqué ensuite par Economy.grant.
-- Aucune valeur n'est lue du client : la requête vient d'un service serveur (course, slalom, bataille...) qui a lui-même
-- mesuré durée, place et score.
--
-- req = { activity, difficulty [0,1], factor [0,1], result "finish"|"podium"|"win", content, durationSec }
-- state (persisté dans PlayerData.progression.af) = { recent = { {c, t} }, seenA = {}, seenC = {}, repDay = { day, n } }

local Payout = {}

local MAX_RECENT = 40
local MAX_SEEN_CONTENT = 400

function Payout.newState()
	return { recent = {}, seenA = {}, seenC = {}, repDay = { day = 0, n = 0 } }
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
	st.repDay = type(st.repDay) == "table" and st.repDay or { day = 0, n = 0 }
	return st
end

-- cfg = { Rewards, Economy } ; today = { coins, tokens } déjà versés aujourd'hui (UTC) ; now = secondes Unix.
-- Retour : nil, raison  |  { amounts = { coins, tokens, xp }, reputation, firstTime, repeatMultiplier, softCapped, hardCapped }
function Payout.compute(cfg, st, req, now: number, today)
	local Rewards, AF = cfg.Rewards, cfg.Economy.AntiFarm
	local model = type(req) == "table" and Rewards.Model[req.activity]
	if not model then
		return nil, "unknown_activity"
	end
	if type(req.content) ~= "string" or #req.content == 0 or #req.content > 64 then
		return nil, "invalid_content"
	end
	if
		type(req.durationSec) ~= "number"
		or req.durationSec ~= req.durationSec
		or req.durationSec < AF.minRunSeconds
	then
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
	local coins = base * repeatMult

	-- plafonds quotidiens de pièces d'activité
	local softCapped, hardCapped = false, false
	local coinsToday = today.coins or 0
	if coinsToday >= AF.dailyCoinHardCap then
		coins, hardCapped = 0, true
	elseif coinsToday >= AF.dailyCoinSoftCap then
		coins, softCapped = coins * AF.softCapMultiplier, true
	end
	coins = math.floor(coins + 0.5)

	-- premières fois : hors plafonds mais soumises aux plafonds techniques d'Economy
	local firstTime = 0
	if base > 0 then
		if not st.seenA[req.activity] then
			firstTime += model.firstTime
		end
		if not alreadySeen then
			firstTime += math.floor(model.min * model.firstOnContent)
		end
	end

	-- jetons et réputation selon le résultat
	local tokens = 0
	if base > 0 and model.tokens and model.tokens[result] then
		tokens = math.max(0, math.min(model.tokens[result], AF.dailyTokenCap - (today.tokens or 0)))
	end
	local day = math.floor(now / 86400)
	if st.repDay.day ~= day then
		st.repDay = { day = day, n = 0 }
	end
	local reputation = 0
	if base > 0 and model.reputation[result] then
		reputation = math.max(0, math.min(model.reputation[result], AF.dailyReputationCap - st.repDay.n))
	end

	-- mise à jour de l'état (après tous les calculs)
	st.repDay.n += reputation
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
		amounts = { coins = coins + firstTime, tokens = tokens, xp = math.floor(coins * Rewards.XPRatio + 0.5) },
		reputation = reputation,
		firstTime = firstTime,
		baseCoins = coins,
		repeatMultiplier = repeatMult,
		softCapped = softCapped,
		hardCapped = hardCapped,
	}
end

return Payout
