-- Simulation d'économie (pure, sans Roblox) : un joueur-robot « raisonnable » joue `minutes` minutes de JEU ACTIF avec les règles réelles
-- (Config.EGG_PRICE, Config.HATCH, Config.UPGRADES, Rules.rollPet / income / hatchTime, Config.sellValue, Config.ODDS.STANDARD, Config.BASE_LEVELS).
-- Sert de garde-fou d'équilibrage : tests/run.luau vérifie le rythme (lot 9 : cibles du recalibrage, de 13 s à plusieurs semaines de jeu actif) et
-- tools/sim_economy.py affiche le détail et calcule Config.PRICING (temps de gain en pièces, 3 profils).
-- Ne simule NI le vol, NI les quêtes, NI l'histoire, NI les événements : c'est le rythme de base boutique + FLUX DE RÉFÉRENCE (ci-dessous), sans récompense.
-- FLUX DE RÉFÉRENCE (STREAM) : modèle de calibrage HÉRITÉ des lots 8A à 16 (ancien flux d'œufs du marché, retiré du jeu : décision utilisateur). Il est
-- gardé ICI SEULEMENT, comme référence des bandes de rythme de tests/run.luau ; le jeu n'a plus aucune vente aléatoire. Le rythme du jeu réel (sans flux)
-- se mesure avec opts.stream = false (plus lent : voir CHANGELOG, mission « retrait définitif »). Tirage : table Config.ODDS.STANDARD.
-- Lot 9 : pas de temps ADAPTATIF (1 s pendant les 2 premières heures, 10 s jusqu'à 48 h, 60 s au-delà : les jalons longs se mesurent à la minute
-- près), flux traité œuf par œuf à l'intérieur d'un pas (heure d'arrivée exacte), potion et pass Chance permanents (pire cas),
-- `projected` = espèces VIRTUELLES pour les raretés sans espèce publiée (3 par rareté, revenus dans Config.INCOME_RANGE) : projection du lot 11.
-- Hypothèses du joueur-robot face au flux (inchangées depuis le lot 8A) :
--   T1  il voit chaque œuf du flux ; d'autres joueurs en prennent : il n'obtient un œuf qu'il veut qu'avec la probabilité `beltShare` (0,5) ;
--   T2  il achète un œuf du flux si son prix <= 70 % de ses pièces, qu'un emplacement est libre et que sa rareté est >= celle qu'il achèterait en
--       boutique (même rareté 40 % moins chère, ou rareté supérieure, seule source des raretés > SHOP_MAX_TIER) ;
--   T3  porter l'œuf à sa base prend `carrySeconds` (15 s) pendant lesquels il n'achète rien au flux ; règles anti-monopole respectées
--       (1 achat / STREAM.buyCooldown, 1 œuf de rareté >= STREAM.gateTier / 60 s) ; l'œuf est posé à l'arrivée s'il reste une place, sinon perdu.
-- opts : seed, sellPets, stream (true par défaut), potion (potion permanente), lucky (pass Chance),
-- beltShare, carrySeconds, sellAvg, coinsAt = { [t] = pièces }, starter (pack de départ à 2 s), coinPackEvery (un sac de pièces toutes les N s),
-- projected, afford = { coûts } (premier instant où les pièces GAGNÉES depuis `affordFrom` s atteignent chaque coût), affordFrom.
local Economy = {}
-- Paramètres du flux de référence (valeurs historiques figées du calibrage : un œuf toutes les 5 s, prix x 0,6 de la boutique, 1 achat / 3 s, Légendaire+ 1 / min).
Economy.STREAM = { interval = 5, priceRatio = 0.6, buyCooldown = 3, gateTier = 5 }

-- Espèces virtuelles (projection du lot 11) : 3 par rareté sans espèce (1 pour l'Exclusif), revenus répartis dans Config.INCOME_RANGE.
function Economy.projectedPets(Config)
	local out = {}
	for _, p in ipairs(Config.PETS) do
		out[#out + 1] = p
	end
	for t = 1, #Config.TIERS do
		if not Config.tierLive(t) then
			local r = Config.INCOME_RANGE[t]
			local n = (t == 9) and 1 or 3
			for k = 1, n do
				local f = n == 1 and 0.5 or (k - 1) / (n - 1)
				out[#out + 1] = { tier = t, emoji = "?", name = "Projection " .. t .. "." .. k, inc = r[1] + (r[2] - r[1]) * f, projected = true }
			end
		end
	end
	return out
end

-- 2026-12-14 (économie et finalité) : JOUEUR DE RÉFÉRENCE des cibles du propriétaire (tests/economie_fin.luau, tools/sim_economy.py jeu / fin) :
-- jeu réel sans tapis, joueur qui épargne vers l'œuf suivant (saveRatio 6, saveUp), œufs offerts par le serveur au début : œuf de bienvenue
-- (Config.WELCOME : 20 s, rareté eggTier, éclosion FIRST_EGG_SECONDS ; en jeu il attend la fin du tutoriel) et œuf « premier pic » (Config.FIRST_EPIC,
-- à atPlayed s de jeu). Le bestiaire réel (Bestiary.PETS dans Config.PETS) est à charger par l'appelant, comme Config le fait en jeu.
function Economy.refOpts(Config, seed, extra)
	local o = { seed = seed, stream = false, saveRatio = 6, saveUp = true, gifts = {} }
	if Config.WELCOME and Config.WELCOME.eggTier then
		o.gifts[#o.gifts + 1] = { at = Config.WELCOME.delay, tier = Config.WELCOME.eggTier, hatch = Config.FIRST_EGG_SECONDS }
	end
	if Config.FIRST_EPIC then
		o.gifts[#o.gifts + 1] = { at = Config.FIRST_EPIC.atPlayed, tier = Config.FIRST_EPIC.tier }
	end
	for k, v in pairs(extra or {}) do
		o[k] = v
	end
	return o
end

function Economy.simulate(Config, Rules, minutes, opts)
	opts = opts or {}
	if opts.projected then
		local real = Config.PETS
		Config.PETS = Economy.projectedPets(Config)
		local ok, res = pcall(Economy.run, Config, Rules, minutes, opts)
		Config.PETS = real
		if not ok then
			error(res)
		end
		return res
	end
	return Economy.run(Config, Rules, minutes, opts)
end

function Economy.run(Config, Rules, minutes, opts)
	local seed = opts.seed or 12345
	local function rnd()
		seed = (seed * 16807) % 2147483647
		return seed / 2147483647
	end
	-- Lot 16 : second flux (Park-Miller 48271, produit < 2^47) pour la décision « T1 » (beltShare) des œufs Secret et plus. Avec le flux unique, un
	-- tirage Divin (rnd >= 1 - 5e-5) est TOUJOURS suivi d'un rnd > 0,16 (x 16807, sans repli modulo) : « 1 - 16807 d / M » ; sous 0,002 % de poids,
	-- le robot n'achetait JAMAIS un œuf Divin (artefact du générateur, pas de l'économie). Le flux principal est consommé comme avant : les raretés
	-- <= Ultra Rare gardent exactement les mêmes tirages (mesures du lot 9 inchangées sans projection).
	local seed2 = ((opts.seed or 12345) * 7919 + 13) % 2147483647
	if seed2 == 0 then
		seed2 = 1
	end
	local function rnd2()
		seed2 = (seed2 * 48271) % 2147483647
		return seed2 / 2147483647
	end
	-- Mission vol/gardiens : troisième flux, réservé au canal de vol (opts.theft). Sans canal, il n'est jamais consommé : mesures identiques au bit près.
	local seed3 = ((opts.seed or 12345) * 104729 + 7) % 2147483647
	if seed3 == 0 then
		seed3 = 1
	end
	local function rnd3()
		seed3 = (seed3 * 48271) % 2147483647
		return seed3 / 2147483647
	end
	-- Économie et finalité (2026-12-14) : quatrième flux, réservé à la couveuse de collection (opts.collect). Sans elle, jamais consommé.
	local seed4 = ((opts.seed or 12345) * 15485863 + 11) % 2147483647
	if seed4 == 0 then
		seed4 = 1
	end
	local function rnd4()
		seed4 = (seed4 * 48271) % 2147483647
		return seed4 / 2147483647
	end
	local up = {}
	for _, u in ipairs(Config.UPGRADES) do
		up[u.key] = 0
	end
	local coins, hatched, pity = Config.START_COINS or 50, 0, 0
	local earned = 0 -- pièces gagnées depuis le début (revenu + reventes), pour les temps de gain
	local slots = { { k = "e", t = 1, ends = Config.FIRST_EGG_SECONDS or 6 } } -- œuf de départ gratuit (Data.default)
	local log = { marks = {}, firstEggTier = {}, firstUp = {}, spent = {}, firstPetTier = {}, baseLevelAt = {}, afford = {}, earnedAt = {}, speciesAt = {}, tierTimes = {} }
	-- Économie et finalité (2026-12-14) : dépenses par poste (pièces), sans effet sur les décisions du robot (mesures identiques au bit près).
	log.spentUp, log.spentEgg, log.spentCollect = 0, 0, 0
	local baseScore = 0
	local dex, species = {}, 0
	local dexN = {}
	local collectEgg = nil -- couveuse de collection (opts.collect)
	local level = 1
	local function cap()
		return Rules.capacity(up, level)
	end
	local function income()
		local mult = Rules.multiplier(0, up.food, false, false, Config.collectionBonus(species)) * Rules.levelMul(level)
		return Rules.income(slots, cap(), mult)
	end
	local function freeSlot()
		for i = 1, cap() do
			if not slots[i] then
				return i
			end
		end
	end
	-- revenu d'un pet mémorisé par table d'emplacement (une table neuve à chaque éclosion ; seule la forme `f` change sur place, à l'évolution) :
	-- même valeur que Config.petIncome, calculée une fois au lieu de 20 fois par arrivée du flux
	local incV, incF = setmetatable({}, { __mode = "k" }), setmetatable({}, { __mode = "k" })
	local function slotIncome(sl)
		local v = incV[sl]
		if v == nil or incF[sl] ~= (sl.f or 0) then
			v = Config.petIncome(sl.p, sl.s, sl.m, sl.f)
			incV[sl], incF[sl] = v, sl.f or 0
		end
		return v
	end
	local function weakest()
		local wi, wv
		for i = 1, cap() do
			local sl = slots[i]
			if sl and sl.k == "p" then
				local v = slotIncome(sl) -- idée 2 : forme 2 (f absent sans opts.evolve : identique)
				if not wv or v < wv then
					wi, wv = i, v
				end
			end
		end
		return wi, wv
	end
	local sellPets = opts.sellPets ~= false
	local useBelt = opts.stream ~= false
	local BELT = Economy.STREAM
	local rawW = Config.ODDS.STANDARD
	local beltW = opts.projected and rawW or Config.foldWeights(rawW)
	local beltEvery = BELT.interval
	local beltShare = opts.beltShare or 0.5
	local carrySeconds = opts.carrySeconds or 15
	local shopMax = Config.SHOP_MAX_TIER or #Config.TIERS
	local gateLeg = BELT.gateTier
	local upPts = Rules.upPoints(0, false, opts.lucky == true, opts.potion == true, false)
	local beltBusy, lastLegBelt, carrying = 0, -1e9, nil
	log.beltBought, log.beltLost = 0, 0
	log.affordBelt = {}
	local RARE_BELT = { 8, 10 }
	local function pickTier(w)
		local tot = 0
		for _, x in ipairs(w) do
			tot = tot + x
		end
		local r = rnd() * tot
		local last = #w
		for i, x in ipairs(w) do
			if x > 0 then
				last = i
				r = r - x
				if r < 0 then
					return i
				end
			end
		end
		return last
	end
	-- Lot 16 : tirage du flux de référence. Le flux principal décide comme avant si l'œuf est d'une rareté >= Ultra Rare (même probabilité totale, mêmes
	-- tirages pour toutes les raretés inférieures) ; le partage entre Ultra Rare, Secret, Exclusif et Divin se fait sur le second flux. Avec le seul
	-- flux principal, un Secret / Divin exige rnd >= 1 - 1e-6 et la structure de Park-Miller (16807) faisait sortir ces valeurs bien plus souvent
	-- qu'attendu dans la suite de tirages du robot (4 graines sur 5 avaient un Divin vers 20 jours pour une attente moyenne de 58 jours).
	local RARE_SPLIT = 7
	local function pickBelt(w)
		local bt = pickTier(w)
		if bt < RARE_SPLIT then
			return bt
		end
		local tot = 0
		for i = RARE_SPLIT, #w do
			tot = tot + w[i]
		end
		local r = rnd2() * tot
		for i = RARE_SPLIT, #w do
			if w[i] > 0 then
				r = r - w[i]
				if r < 0 then
					return i
				end
			end
		end
		return bt
	end
	local SELL_AVG = opts.sellAvg or 2 -- lot 9 : 2 (le robot remplace un pet sous 2 fois la moyenne de la rareté visée ; 1 au lot 8A)
	local hatchHappy = opts.hatchHappy ~= false
	local avgInc, nInc = {}, {}
	for _, def in ipairs(Config.PETS) do
		avgInc[def.tier] = (avgInc[def.tier] or 0) + def.inc
		nInc[def.tier] = (nInc[def.tier] or 0) + 1
	end
	for t, v in pairs(avgInc) do
		avgInc[t] = v / nInc[t]
	end
	local sellBelowMemo = {} -- Config.PETS et avgInc sont fixes pendant une simulation : seuil calculé une fois par rareté (Config.tierRank parcourt tout le bestiaire)
	local function sellBelow(tier)
		local v = sellBelowMemo[tier]
		if v == nil then
			local rk = Config.tierRank(tier) -- rang parmi les raretés publiées (= ancien indice pour les 18 espèces historiques)
			v = math.max(Config.PETS[1].inc * 6 * (rk ^ 2), SELL_AVG * (avgInc[tier] or 0))
			sellBelowMemo[tier] = v
		end
		return v
	end
	-- Anti-boucle (jeu réel seulement, opts.stream = false) : quand la rareté publiée suivante coûte au plus SAVE_RATIO fois l'œuf visé et n'a encore
	-- jamais été achetée, le robot ne revend plus un pet de la MÊME rareté (ou plus haute) pour racheter un œuf de cette rareté : il épargne. Sans ça,
	-- en projection (Peu commun publié à 99 pièces, Rare à 132), il revendait et rachetait ses Peu communs en boucle et n'atteignait jamais 70 % de
	-- pièces pour le Rare (premier Rare instable : 11 à 28 min). Écarts de prix habituels (Commun 45 -> Rare 132, Rare -> Épique...) et raretés
	-- >= TIER_GATE.pillar (Ultra Rare 42,9 Md -> Secret 45 Md : premier Secret inchangé) : règle inactive, mesures identiques au bit près. Flux de référence (stream vrai) : comportement d'origine. opts.churn = true rétablit l'ancien robot (comparaison).
	-- Modèle du robot seulement : le jeu n'est pas touché.
	local noChurn = not useBelt and opts.churn ~= true
	local SAVE_RATIO = opts.saveRatio or 2 -- 2026-12-14 : réglable (tools/sim_economy.py jeu : robot qui épargne vers le Rare, écart Peu commun 3 500 -> Rare 20 000 = x5,7)
	local function saveFor(tier)
		if tier >= Config.TIER_GATE.pillar then
			return false -- dès Mythique, règle « joueur riche » ci-dessous : le robot continue d'éclore la même rareté (inchangé)
		end
		for u = tier + 1, shopMax do
			if Config.tierLive(u) and (Config.EGG_PRICE[u] or 0) > 0 then
				return log.firstEggTier[u] == nil and Config.EGG_PRICE[u] <= SAVE_RATIO * Config.EGG_PRICE[tier]
			end
		end
		return false
	end
	-- 2026-12-14 : avec opts.saveUp, le joueur riche ne rachète pas sa rareté (taille, mutation) tant qu'une rareté supérieure vendue en pièces
	-- n'a jamais été achetée : il épargne pour elle (sinon, Mythique moins cher que 0,5 % des pièces = rachat sans fin, Ultra Rare jamais atteint).
	local function aimAbove(tier)
		for u = tier + 1, shopMax do
			if Config.tierLive(u) and (Config.EGG_PRICE[u] or 0) > 0 and log.firstEggTier[u] == nil then
				return true
			end
		end
		return false
	end
	local function makeRoom(tier, doSell, price)
		local i = freeSlot()
		if not i and sellPets then
			local wi, wv = weakest()
			-- lot 9 : le robot continue d'éclore (comme un joueur réel qui fait grandir sa maison) : il revend son pet le plus faible si ce pet rapporte
			-- moins que le seuil, OU s'il est d'une rareté inférieure à celle de l'œuf, OU (dès Mythique) de la même rareté quand l'œuf coûte moins de 0,5 % de ses pièces
			-- (le joueur riche continue d'éclore pour une meilleure taille ou mutation ; opts.hatchHappy, vrai par défaut)
			if wi and ((wv < sellBelow(tier) and not (noChurn and Config.PETS[slots[wi].p].tier >= tier and saveFor(tier))) or (hatchHappy and (Config.PETS[slots[wi].p].tier < tier or (Config.PETS[slots[wi].p].tier == tier and tier >= Config.TIER_GATE.pillar and (price or math.huge) <= 0.005 * coins and not (opts.saveUp and aimAbove(tier)))))) then
				if doSell then
					local v = Config.sellValue(slots[wi].p, slots[wi].s, slots[wi].m)
					coins = coins + v
					earned = earned + v
					slots[wi] = false
				end
				i = wi
			end
		end
		return i
	end
	local function shopBest()
		for tier = shopMax, 1, -1 do
			if Config.tierLive(tier) and Config.EGG_PRICE[tier] > 0 and Config.EGG_PRICE[tier] <= coins * 0.7 then
				return tier
			end
		end
		return 0
	end
	local horizon = minutes * 60
	local t = 0
	local lastIncomeGain = 0
	local bestInc = 0
	local nextMark = 60
	local afford = opts.afford
	local affordFrom = opts.affordFrom or 0
	local earnedFrom = nil
	while t < horizon do
		local dt = (t < 7200 and 1) or (t < 172800 and 10) or 60
		local t0 = t
		t = t + dt
		local inc = income()
		coins = coins + inc * dt
		earned = earned + inc * dt
		if earnedFrom == nil and t >= affordFrom then
			earnedFrom = earned
		end
		if afford and earnedFrom then
			for k, c in ipairs(afford) do
				if log.afford[k] == nil and earned - earnedFrom >= c then
					log.afford[k] = t - affordFrom
				end
			end
		end
		if opts.coinsAt and opts.coinsAt[t] then
			coins = coins + opts.coinsAt[t]
		end
		if opts.starter and t == 2 then
			coins = coins + Config.STARTER_PACK.coins
			for _ = 1, Config.STARTER_PACK.eggs do
				local i = freeSlot()
				if i then
					slots[i] = { k = "e", t = Config.STARTER_PACK.eggTier, ends = t + Rules.hatchTime(Config.STARTER_PACK.eggTier, up.inc, false) }
				end
			end
		end
		if opts.coinPackEvery and math.floor(t / opts.coinPackEvery) > math.floor(t0 / opts.coinPackEvery) then
			local gift = math.max(Config.COIN_PACK_MIN, income() * 60 * Config.COIN_PACK_MINUTES)
			coins = coins + gift
			log.coinPacks = (log.coinPacks or 0) + 1
		end
		-- lot 23 : canal FACULTATIF des activités (tests/activities.luau) : opts.activityMinutesAt = { [t] = minutes de revenu } versées à l'instant t
		-- (coffres, boss : pire cas des plafonds du jour). Sans ce canal, rien ne change (mesures identiques au bit près).
		if opts.activityMinutesAt and opts.activityMinutesAt[t] then
			coins = coins + income() * 60 * opts.activityMinutesAt[t]
			log.activityGifts = (log.activityGifts or 0) + 1
		end
		-- flux de référence (T1 à T3) : chaque arrivée du pas, à son heure exacte
		if useBelt then
			local k0 = math.floor(t0 / beltEvery) + 1
			local k1 = math.floor(t / beltEvery)
			for k = k0, k1 do
				local ta = k * beltEvery
				if carrying and ta >= carrying.at then
					local i = makeRoom(carrying.t, true)
					if i then
						slots[i] = { k = "e", t = carrying.t, ends = carrying.at + Rules.hatchTime(carrying.t, up.inc, false) }
					else
						log.beltLost = log.beltLost + 1
					end
					carrying = nil
				end
				-- lot 16 : premier passage du flux où le robot POURRAIT acheter un œuf Secret / Divin (prix <= 70 % de ses pièces) ; sert à l'espérance
				-- du premier Secret / Divin (tests/run.luau : ce moment + attente moyenne d'une apparition achetée, beltEvery / (poids x beltShare))
				for _, rt in ipairs(RARE_BELT) do
					if log.affordBelt[rt] == nil and beltW[rt] > 0 and Config.EGG_PRICE[rt] > 0 and math.floor(Config.EGG_PRICE[rt] * BELT.priceRatio) <= coins * 0.7 then
						log.affordBelt[rt] = ta
					end
				end
				local bt = pickBelt(beltW)
				local price = math.floor(Config.EGG_PRICE[bt] * BELT.priceRatio)
				local isLeg = bt >= gateLeg
				local wants = price > 0 and not carrying and ta >= beltBusy and price <= coins * 0.7 and makeRoom(bt, false, price) ~= nil and bt >= shopBest() and (not isLeg or ta - lastLegBelt >= 60)
				local share = wants and rnd() or 1
				if wants and bt >= 8 then
					share = rnd2()
				end
				if wants and share < beltShare then
					coins = coins - price
					carrying = { t = bt, at = ta + carrySeconds }
					beltBusy = ta + math.max(carrySeconds, BELT.buyCooldown)
					if isLeg then
						lastLegBelt = ta
					end
					log.beltBought = log.beltBought + 1
					log.firstEggTier[bt] = log.firstEggTier[bt] or ta
					log.spentBelt = (log.spentBelt or 0) + price
				end
			end
			if carrying and t >= carrying.at then
				local i = makeRoom(carrying.t, true)
				if i then
					slots[i] = { k = "e", t = carrying.t, ends = carrying.at + Rules.hatchTime(carrying.t, up.inc, false) }
				else
					log.beltLost = log.beltLost + 1
				end
				carrying = nil
			end
		end
		-- Mission vol/gardiens (audit C, D.3) : canal de vol FACULTATIF. opts.theft = liste de canaux
		-- { terr, unlock = fn(t, log) -> bool, cycle (s entre deux tentatives, >= délai par joueur), p (réussite), weights (facultatif : Config.TERR[terr].weights),
		--   heist (module Heist : verrou de rareté selon la meilleure rareté de pet ; nil = aucun verrou), sell = fn(tier) -> bool (revendu au lieu d'éclore) }.
		-- Verrou : un œuf au-dessus de la rareté prenable est refusé ; le robot vise un autre œuf du territoire (tirage renormalisé sous le plafond).
		-- log.firstTheftTier[rareté] = premier œuf de cette rareté obtenu par le vol ; log.theftCount = vols réussis.
		if opts.theft then
			log.firstTheftTier = log.firstTheftTier or {}
			for _, TH in ipairs(opts.theft) do
				if not TH.w then
					TH.w = Config.foldWeights(TH.weights or Config.TERR[TH.terr].weights)
				end
				if TH.unlock(t, log) then
					TH.nextAt = TH.nextAt or (t + TH.cycle)
					while t >= TH.nextAt do
						local ta = TH.nextAt
						TH.nextAt = TH.nextAt + TH.cycle * (0.8 + 0.4 * rnd3())
						if rnd3() < TH.p then
							local capT = Config.TIER_COUNT
							if TH.heist then
								local best = 0
								for ti = 1, Config.TIER_COUNT do
									if log.firstPetTier[ti] then
										best = ti
									end
								end
								capT = TH.heist.capFor(Config, best, TH.terr)
							end
							local tot = 0
							for ti, x in ipairs(TH.w) do
								if ti <= capT then
									tot = tot + x
								end
							end
							local tier = nil
							if tot > 0 then
								local r = rnd3() * tot
								for ti, x in ipairs(TH.w) do
									if ti <= capT and x > 0 then
										tier = ti
										r = r - x
										if r < 0 then
											break
										end
									end
								end
							end
							if tier then
								log.theftCount = (log.theftCount or 0) + 1
								log.firstTheftTier[tier] = log.firstTheftTier[tier] or ta
								if TH.sell and TH.sell(tier) then
									local v = TH.heist and TH.heist.sellValue(Config, tier, income(), true) or Config.eggSellValue(tier)
									coins = coins + v
									earned = earned + v
									log.theftSold = (log.theftSold or 0) + v
								else
									local i = makeRoom(tier, true)
									if i then
										slots[i] = { k = "e", t = tier, ends = ta + Rules.hatchTime(tier, up.inc, false) }
										log.firstEggTier[tier] = log.firstEggTier[tier] or ta
									end
								end
							end
						end
					end
				end
			end
		end
		-- 2026-12-14 (économie et finalité) : œufs OFFERTS par le serveur (opts.gifts = { { at = s de jeu, tier, hatch = s facultatif } }, cf.
		-- Config.FIRST_GIFTS : œuf de bienvenue Peu commun, œuf « premier pic » Épique). Posé dans un emplacement libre, sinon à la place du pet le plus faible.
		if opts.gifts then
			log.giftAt = log.giftAt or {}
			for gi, g in ipairs(opts.gifts) do
				if not log.giftAt[gi] and t >= g.at then
					local i = freeSlot() or weakest()
					if i then
						slots[i] = { k = "e", t = g.tier, ends = t + (g.hatch or Rules.hatchTime(g.tier, up.inc, false)) }
						log.giftAt[gi] = t
					end
				end
			end
		end
		-- éclosions
		for i = 1, cap() do
			local sl = slots[i]
			if sl and sl.k == "e" and t >= sl.ends then
				hatched = hatched + 1
				pity = pity + 1
				log.firstHatch = log.firstHatch or t
				local guaranteed = Config.PITY_ENABLED and pity >= Config.PITY_EVERY and sl.t <= Config.UPGRADE.maxEggTier
				local r = Rules.rollPet(sl.t, Config.effectiveUp(sl.t, upPts + up.luck, Config.dexTopTier(dexN)), false, rnd, guaranteed)
				if r.tier > sl.t then
					pity = 0
				end
				slots[i] = { k = "p", p = r.p, s = r.s, m = r.m }
				log.firstPetTier[r.tier] = log.firstPetTier[r.tier] or t
				local tl = log.tierTimes[r.tier] or {} -- 2026-12-14 : 3 premières éclosions de chaque rareté (2e Épique, ...)
				if #tl < 3 then
					tl[#tl + 1] = t
				end
				log.tierTimes[r.tier] = tl
				baseScore = baseScore + Config.baseGain(r.tier)
				local key = tostring(r.p)
				dexN[key] = { n = (dexN[key] and dexN[key].n or 0) + 1 }
				local lv = Config.baseLevel(baseScore, dexN, nil)
				level = math.max(level, lv)
				for l = 2, lv do
					log.baseLevelAt[l] = log.baseLevelAt[l] or t
				end
				if not dex[r.p] then
					dex[r.p] = true
					species = species + 1
					log.speciesAt[species] = t
				end
			end
		end
		-- Économie et finalité (2026-12-14) : COUVEUSE DE COLLECTION facultative (opts.collect = { share = part des pièces au plus, 0,25 par défaut }).
		-- Modèle d'un joueur qui complète le Grand Index : une couveuse à part (n'occupe aucun emplacement), un œuf à la fois, de la rareté la plus BASSE
		-- qui a encore une espèce non découverte (hors événement : Config.speciesPool sans fenêtre ouverte), payé au prix de la boutique s'il tient dans
		-- `share` des pièces ; à l'éclosion, l'espèce entre au Grand Index (bonus de collection compris) et le pet est revendu (Config.sellValue).
		-- Flux aléatoire séparé (rnd4) : sans opts.collect, rien ne change.
		if opts.collect then
			local cl = opts.collect
			log.collectEggs = log.collectEggs or 0
			if collectEgg and t >= collectEgg.ends then
				local r = Rules.rollPet(collectEgg.t, Config.effectiveUp(collectEgg.t, upPts + up.luck, Config.dexTopTier(dexN)), false, rnd4, false)
				local key = tostring(r.p)
				dexN[key] = { n = (dexN[key] and dexN[key].n or 0) + 1 }
				log.firstPetTier[r.tier] = log.firstPetTier[r.tier] or t
				if not dex[r.p] then
					dex[r.p] = true
					species = species + 1
					log.speciesAt[species] = t
				end
				local v = Config.sellValue(r.p, r.s, r.m)
				coins = coins + v
				earned = earned + v
				collectEgg = nil
			end
			if not collectEgg then
				for ct = 1, shopMax do
					local price = Config.EGG_PRICE[ct] or 0
					if price > 0 and price <= coins * (cl.share or 0.25) then
						local missing = false
						for _, id in ipairs(Config.speciesPool(ct, nil)) do
							if not dex[id] then
								missing = true
								break
							end
						end
						if missing then
							coins = coins - price
							log.spentCollect = log.spentCollect + price
							log.collectEggs = log.collectEggs + 1
							collectEgg = { t = ct, ends = t + Rules.hatchTime(ct, up.inc, false) }
							break
						end
					end
				end
			end
		end
		-- 2026-12-14 : BLASON DU NID (opts.crest = part des pièces au plus) : prestige sans effet de jeu, acheté seulement quand toutes les raretés
		-- vendues en pièces ont été achetées (fin de partie) ; log.crestAt[niveau] = instant d'achat, log.spentCrest = pièces absorbées.
		if opts.crest and up.crest ~= nil and not aimAbove(0) then
			local u = Config.upgrade("crest")
			log.crestAt = log.crestAt or {}
			log.spentCrest = log.spentCrest or 0
			while up.crest < u.max and u.cost(up.crest) <= coins * opts.crest do
				local c = u.cost(up.crest)
				coins = coins - c
				log.spentCrest = log.spentCrest + c
				up.crest = up.crest + 1
				log.crestAt[up.crest] = t
			end
		end
		-- achats : améliorations d'abord si elles coûtent moins de 80 % des pièces, puis le meilleur œuf abordable
		local acted = true
		-- 2026-12-14 (économie et finalité) : opts.saveUp = joueur qui ÉPARGNE vers l'œuf suivant. Tant que la rareté publiée suivante n'a jamais été
		-- achetée et coûte au plus SAVE_RATIO fois l'œuf le plus cher déjà acheté, il ne paie une amélioration que si elle coûte au plus `upShare`
		-- (0,15) du prix de cet œuf cible. Absent : robot historique (toutes les mesures de tests/run.luau inchangées au bit près).
		local upLimit = math.huge
		if opts.saveUp then
			local top = 0
			for tt = 1, shopMax do
				if log.firstEggTier[tt] then
					top = tt
				end
			end
			for u2 = top + 1, shopMax do
				if Config.tierLive(u2) and (Config.EGG_PRICE[u2] or 0) > 0 then
					if top > 0 and Config.EGG_PRICE[u2] <= SAVE_RATIO * Config.EGG_PRICE[top] then
						upLimit = (opts.upShare or 0.15) * Config.EGG_PRICE[u2]
					end
					break
				end
			end
		end
		while acted do
			acted = false
			local bestU, bestUCost
			for _, key in ipairs({ "slots", "food", "inc", "luck" }) do
				local u = Config.upgrade(key)
				if up[key] < u.max then
					local c = u.cost(up[key])
					if c <= coins and c <= coins * 0.8 and c <= upLimit and (not bestUCost or c < bestUCost) then
						bestU, bestUCost = key, c
					end
				end
			end
			if bestU and (bestU ~= "luck" or coins > 3000) then
				coins = coins - bestUCost
				log.spentUp = log.spentUp + bestUCost
				up[bestU] = up[bestU] + 1
				log.firstUp[bestU .. up[bestU]] = log.firstUp[bestU .. up[bestU]] or t
				acted = true
			else
				local bestT = shopBest()
				-- 2026-12-14 (opts.saveUp, dès Mythique) : base pleine et rareté déjà achetée, alors que la rareté supérieure jamais achetée coûte au plus SAVE_RATIO
				-- fois plus : il épargne au lieu de racheter (sinon Ultra Rare 42,9 Md, Secret 45 Md : le Secret n'est jamais atteint).
				if bestT >= Config.TIER_GATE.pillar and opts.saveUp and log.firstEggTier[bestT] and not freeSlot() then
					for u = bestT + 1, shopMax do
						if Config.tierLive(u) and (Config.EGG_PRICE[u] or 0) > 0 then
							if log.firstEggTier[u] == nil and Config.EGG_PRICE[u] <= SAVE_RATIO * Config.EGG_PRICE[bestT] then
								bestT = 0
							end
							break
						end
					end
				end
				if bestT > 0 then
					local i = makeRoom(bestT, true, Config.EGG_PRICE[bestT])
					if i then
						coins = coins - Config.EGG_PRICE[bestT]
						log.spentEgg = log.spentEgg + Config.EGG_PRICE[bestT]
						slots[i] = { k = "e", t = bestT, ends = t + Rules.hatchTime(bestT, up.inc, false) }
						log.firstEggTier[bestT] = log.firstEggTier[bestT] or t
						acted = true
					end
				end
			end
		end
		-- Idée 2 (opts.evolve = { E = module Evolution, cfg = Config avec EVOLUTION.enabled, share = part des pièces au plus }) : le robot fait évoluer
		-- au plus un pet par pas, le plus rentable d'abord, dès que 3 doublons de sa rareté existent et que le coût (5 min de revenu) tient dans `share`
		-- de ses pièces. Absent (tous les tests du lot 9) : rien ne change, aucun tirage consommé.
		if opts.evolve then
			local ev = opts.evolve
			log.evolved = log.evolved or 0
			local n, byTier = cap(), {}
			for i = 1, n do
				local sl = slots[i]
				if sl and sl.k == "p" then
					local tr = Config.PETS[sl.p].tier
					byTier[tr] = (byTier[tr] or 0) + 1
				end
			end
			local order = {}
			for i = 1, n do
				local sl = slots[i]
				if sl and sl.k == "p" and sl.f ~= 2 and (byTier[Config.PETS[sl.p].tier] or 0) >= 4 then
					order[#order + 1] = { i = i, v = Config.petIncome(sl.p, sl.s, sl.m) }
				end
			end
			table.sort(order, function(a, b)
				if a.v ~= b.v then
					return a.v > b.v
				end
				return a.i < b.i
			end)
			local d = { coins = coins, slots = slots, equip = {}, evo = ev.counts or {}, battle = { team = {}, pvp = { defense = {} } } }
			ev.counts = d.evo
			local curInc = income()
			for _, o in ipairs(order) do
				local plan = ev.E.plan(ev.cfg, d, o.i, { capacity = n, income = curInc })
				if plan and plan.cost <= coins * (ev.share or 0.5) and ev.E.apply(d, plan) then
					coins = d.coins
					log.evolved = log.evolved + 1
					log.firstEvolve = log.firstEvolve or t
					break
				end
			end
		end
		inc = income()
		if inc > bestInc * 1.0001 then
			bestInc = inc
			lastIncomeGain = t
		end
		if t <= 7200 then
			log.maxStall = math.max(log.maxStall or 0, t - lastIncomeGain) -- blocage mesuré sur les 2 premières heures (au-delà, les paliers sont longs par conception)
		end
		if t >= nextMark then
			log.marks[nextMark] = { coins = coins, income = inc, hatched = hatched, score = baseScore, slots = cap(), food = up.food, inc = up.inc, species = species, level = level, earned = earned }
			nextMark = nextMark < 3600 and nextMark + 60 or (nextMark < 172800 and nextMark + 1800 or nextMark + 21600)
		end
		if not log.firstIncome10 and inc >= 10 then
			log.firstIncome10 = t
		end
		if not log.firstIncome100 and inc >= 100 then
			log.firstIncome100 = t
		end
		if not log.firstIncome1000 and inc >= 1000 then
			log.firstIncome1000 = t
		end
	end
	log.final = { coins = coins, dex = species, income = income(), hatched = hatched, up = up, species = species, level = level, score = baseScore, cap = cap(), earned = earned }
	return log
end

return Economy
