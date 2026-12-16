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

-- Complète et assainit un état chargé depuis une sauvegarde ancienne ou altérée (entrées invalides supprimées).
function Payout.normalize(st)
	local recent = {}
	if type(st.recent) == "table" then
		for _, e in st.recent do
			if type(e) == "table" and type(e.c) == "string" and type(e.t) == "number" and e.t == e.t then
				table.insert(recent, { c = e.c, t = e.t })
			end
		end
	end
	st.recent = recent
	local function flags(src)
		local out = {}
		if type(src) == "table" then
			for k, v in src do
				if type(k) == "string" and v == true then
					out[k] = true
				end
			end
		end
		return out
	end
	st.seenA = flags(st.seenA)
	-- Anciennes sauvegardes : les ids de match de bataille ("match:<id>") n'ont pas à être mémorisés ; on les purge
	-- et on borne la liste pour que la prime de piste reste versable.
	local seenC, n = {}, 0
	for k in flags(st.seenC) do
		if string.sub(k, 1, 6) ~= "match:" and n < MAX_SEEN_CONTENT then
			seenC[k] = true
			n += 1
		end
	end
	st.seenC = seenC
	return st
end

-- cfg = { Rewards, Economy } ; now = secondes Unix.
-- req.result : finish | podium | win | pb (record personnel, descente). req.goldSeconds (optionnel, fourni par le
-- serveur : temps d'or de la piste) abaisse le seuil de durée minimale des pistes courtes (Economy.minRunSecondsFor).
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
	if type(req.durationSec) ~= "number" or req.durationSec ~= req.durationSec or req.durationSec < cfg.Economy.minRunSecondsFor(req.goldSeconds) then
		return nil, "too_short"
	end
	local difficulty = type(req.difficulty) == "number" and req.difficulty == req.difficulty and req.difficulty or 0
	local factor = type(req.factor) == "number" and req.factor == req.factor and req.factor or 0
	local result = req.result
	-- « pb » (record personnel) n'existe que pour la descente ; tout résultat inconnu vaut « finish »
	local valid = result == "finish" or result == "podium" or result == "win" or (result == "pb" and req.activity == "descent")
	if not valid then
		result = "finish"
	end
	Payout.normalize(st)

	-- exploration : une seule récompense par point d'intérêt
	local oneTime = model.oneTimePerContent == true
	local alreadySeen = st.seenC[req.content] == true
	local trackContent = oneTime or model.firstOnContent > 0 -- ids de match (bataille) : jamais mémorisés
	local contentFull = count(st.seenC) >= MAX_SEEN_CONTENT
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
		if not alreadySeen and not contentFull then
			firstTime += math.floor(model.min * model.firstOnContent)
		end
	end

	-- jetons et réputation selon le résultat (plafonds quotidiens : Economy)
	-- La répétition réduit aussi les jetons et la réputation (arrondi inférieur) : farmer une piste ne rapporte pas plus.
	local tokens = if base > 0 and model.tokens and model.tokens[result] then math.floor(model.tokens[result] * repeatMult) else 0
	local reputation = if base > 0 and model.reputation[result] then math.floor(model.reputation[result] * repeatMult) else 0

	-- mise à jour de l'état (après tous les calculs)
	if base > 0 then
		table.insert(kept, { c = req.content, t = now })
		while #kept > MAX_RECENT do
			table.remove(kept, 1)
		end
		st.seenA[req.activity] = true
		if oneTime or (trackContent and not contentFull) then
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

-- Sépare le versement en grants : l'activité (soumise aux plafonds journaliers) et les premières fois (raison
-- "first_time", hors plafonds). `amounts` = montants après multiplicateurs ; paid = résultat de compute.
-- Retour : liste { reason, amounts, txId } sans montant nul ; vide si rien à verser.
function Payout.splitGrants(paid, amounts, activity: string, txId: string?)
	local main = table.clone(amounts)
	local ft = 0
	local base = paid.amounts.coins
	if paid.firstTime > 0 and base > 0 and (main.coins or 0) > 0 then
		ft = math.min(main.coins, math.floor(paid.firstTime * main.coins / base + 0.5))
		main.coins -= ft
	end
	local out = {}
	local function nonZero(t)
		local r, any = {}, false
		for k, v in t do
			if v > 0 then
				r[k] = v
				any = true
			end
		end
		return any and r or nil
	end
	local m = nonZero(main)
	if m then
		table.insert(out, { reason = activity, amounts = m, txId = txId })
	end
	if ft > 0 then
		table.insert(out, { reason = "first_time", amounts = { coins = ft }, txId = if txId then string.sub(txId, 1, 61) .. ":ft" else nil })
	end
	return out
end

return Payout
