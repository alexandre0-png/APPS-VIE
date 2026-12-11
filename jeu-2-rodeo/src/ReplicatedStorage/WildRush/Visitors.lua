-- Visitors : visiteurs du zoo (logique PURE, hasard et horloge injectes par l'appelant, jamais d'horloge client).
-- Cycle d'un visiteur : arrivee -> billet -> parcours des allees -> arrets devant les habitats atteignables (duree
-- variable selon l'attractivite, budget, preferences) -> boutiques -> depart avec une satisfaction.
-- Les revenus sont calcules automatiquement : billets + arrets (habitats visites) + boutiques.
local ZooData, ZooState, Habitats, Layout, Satisfaction, ZooStats, ZooIncome
if script and script.Parent then
	ZooData = require(script.Parent:WaitForChild("ZooData"))
	ZooState = require(script.Parent:WaitForChild("ZooState"))
	Habitats = require(script.Parent:WaitForChild("Habitats"))
	Layout = require(script.Parent:WaitForChild("ZooLayout"))
	Satisfaction = require(script.Parent:WaitForChild("Satisfaction"))
	ZooStats = require(script.Parent:WaitForChild("ZooStats"))
	ZooIncome = require(script.Parent:WaitForChild("ZooIncome"))
else
	ZooData = require("./ZooData")
	ZooState = require("./ZooState")
	Habitats = require("./Habitats")
	Layout = require("./ZooLayout")
	Satisfaction = require("./Satisfaction")
	ZooStats = require("./ZooStats")
	ZooIncome = require("./ZooIncome")
end

local Visitors = {}

Visitors.MAX_RATE = 8 -- visiteurs par minute au maximum
Visitors.MAX_CATCHUP_MINUTES = 10 -- rattrapage maximal d'un raté du serveur (JAMAIS d'une absence : D10, aucun gain hors ligne)
Visitors.STOP_MINUTES = 1.5 -- duree moyenne d'un arret
-- Le prix d'un arret cesse de croitre au-dela de ce niveau (B3) : au-dela, il depasserait le budget des visiteurs et le
-- revenu REEL baisserait. Les niveaux suivants augmentent l'attractivite (arrivees, duree de visite), pas le prix.
Visitors.STOP_FEE_MAX_LEVEL = 5
-- Plafond absolu du prix d'un arret : sous le plus petit budget de visiteur (30) divise par ~3, pour que chacun puisse
-- payer plusieurs arrets ; sinon les especes rares ruinent les visiteurs et le revenu baisse quand le niveau monte (B3).
Visitors.STOP_FEE_CAP = 10
Visitors.STOP_FEE_SHARE = 0.5 -- part du revenu/min de l'habitat payee a chaque arret
Visitors.STAFF_COST_PER_VISITOR = 0.3
Visitors.DECOR_UPKEEP_PER_ITEM = 0.02 -- par minute
Visitors.DIRT_PER_VISITOR = 0.002
Visitors.CLEAN_REGEN_PER_POINT = 0.0005 -- par minute et par point de proprete (poubelles, toilettes)
Visitors.SAMPLE_VISITS = 12 -- parcours renvoyes au client pour l'animation

-- Attractivite du zoo : habitats ATTEIGNABLES + objets de zoo (entree, fontaines, ...).
function Visitors.attractiveness(state, reachable)
	reachable = reachable or Layout.reachablePens(state)
	local total = 0
	for id in pairs(reachable) do
		local h = state.habitats[id]
		if h then
			total += Habitats.attractiveness(id, h)
		end
	end
	return total + Layout.summary(state).decorAttract
end

-- Visiteurs par minute : attractivite, prix du billet (elasticite), reputation.
function Visitors.arrivalRate(state, attract)
	local ticketFactor = ZooState.clamp(1.3 - state.ticket / (10 + attract / 10), 0.1, 1.2)
	local repFactor = 0.6 + 0.8 * ZooState.clamp(state.reputation, 0, 100) / 100
	return ZooState.clamp((0.25 + attract / 80) * ticketFactor * repFactor, 0, Visitors.MAX_RATE)
end

-- Duree de visite en minutes : plus le zoo est attractif, plus on reste (bornee).
function Visitors.baseDuration(attract)
	return ZooState.clamp(4 + 0.9 * math.sqrt(math.max(attract, 0)), 4, 45)
end

local function pickType(rng)
	local total = 0
	for _, t in ipairs(ZooData.VisitorTypes) do
		total += t.Weight
	end
	local roll = rng() * total
	for _, t in ipairs(ZooData.VisitorTypes) do
		roll -= t.Weight
		if roll <= 0 then
			return t
		end
	end
	return ZooData.VisitorTypes[#ZooData.VisitorTypes]
end

-- Cree un visiteur : { type, budget, duration (min) }.
function Visitors.spawn(state, attract, rng)
	local t = pickType(rng)
	local budget = math.floor(t.Budget[1] + rng() * (t.Budget[2] - t.Budget[1]))
	return { type = t.Id, budget = budget, duration = Visitors.baseDuration(attract) * (0.8 + 0.4 * rng()) }
end

local function typeOf(id)
	for _, t in ipairs(ZooData.VisitorTypes) do
		if t.Id == id then
			return t
		end
	end
	return ZooData.VisitorTypes[1]
end

-- Visite complete d'un visiteur.
-- ctx : { reachable, load = { [species] = arrets ce pas }, satisfaction (0..100), shops = summary.shops, shopCount }
-- Retourne { paid, ticket, stops = { {species, fee, at} }, shop, satisfaction, minutes, ranOut, blocked, path, enteredZoo }.
function Visitors.visit(state, visitor, ctx, rng)
	local rec = { ticket = 0, stopRevenue = 0, shopRevenue = 0, stops = {}, path = {}, blocked = 0, ranOut = false }
	rec.type = visitor.type
	local budget = visitor.budget
	if budget < state.ticket then
		rec.enteredZoo = false -- billet trop cher pour ce visiteur : il repart sans payer
		rec.satisfaction = 0
		rec.minutes = 0
		return rec
	end
	rec.enteredZoo = true
	budget -= state.ticket
	rec.ticket = state.ticket

	local vt = typeOf(visitor.type)
	local candidates = {}
	for id in pairs(ctx.reachable) do
		local h = state.habitats[id]
		local sp = ZooData.SpeciesById[id]
		if h and sp then
			local w = Habitats.attractiveness(id, h) * (vt.Likes[sp.Group] or 1)
			table.insert(candidates, { id = id, w = math.max(w, 0.01) })
		end
	end
	table.sort(candidates, function(a, b)
		return a.id < b.id -- ordre stable : le tirage ne depend pas de l'ordre de pairs()
	end)
	local planned = math.min(#candidates, math.floor(visitor.duration / Visitors.STOP_MINUTES))
	local clock = 0
	for _ = 1, planned do
		local total = 0
		for _, c in ipairs(candidates) do
			total += c.w
		end
		local roll, idx = rng() * total, #candidates
		for i, c in ipairs(candidates) do
			roll -= c.w
			if roll <= 0 then
				idx = i
				break
			end
		end
		local c = table.remove(candidates, idx)
		local h = state.habitats[c.id]
		local fee = math.min(
			Visitors.STOP_FEE_CAP,
			math.floor(
				Habitats.incomeWithPerks(c.id, math.min(h.level, Visitors.STOP_FEE_MAX_LEVEL)) * Visitors.STOP_FEE_SHARE
					+ 0.5
			)
		)
		local cap = Habitats.capacity(h.level)
		table.insert(rec.path, c.id)
		if (ctx.load[c.id] or 0) >= cap then
			rec.blocked += 1 -- enclos plein : le visiteur passe son tour
		elseif budget < fee then
			rec.ranOut = true
			break
		else
			budget -= fee
			ctx.load[c.id] = (ctx.load[c.id] or 0) + 1
			rec.stopRevenue += fee
			clock += Visitors.STOP_MINUTES
			-- reaction aux animaux rares (Rare et plus) ; les photographes prennent une photo (revenu de studio non requis)
			local rare = ZooData.ClassIndex[ZooData.SpeciesById[c.id].Class] >= 3
			local photo = vt.Id == "photographer" and (rare or rng() < 0.3)
			table.insert(
				rec.stops,
				{ species = c.id, fee = fee, at = clock, reaction = rare and "wow" or nil, photo = photo or nil }
			)
			if rare then
				rec.wow = (rec.wow or 0) + 1
			end
		end
	end
	-- boutiques
	-- cles triees : l'ordre de consommation du RNG ne depend pas de l'ordre de pairs()
	local shopIds = {}
	for shopId in pairs(ctx.shops) do
		table.insert(shopIds, shopId)
	end
	table.sort(shopIds)
	for _, shopId in ipairs(shopIds) do
		local count = ctx.shops[shopId]
		local shop = ZooData.Shops[shopId]
		if shop and count > 0 and budget >= shop.Spend then
			local p = ZooState.clamp(shop.Rate * vt.ShopAffinity * (1 + 0.1 * (count - 1)), 0, 0.95)
			if rng() < p then
				budget -= shop.Spend
				rec.shopRevenue += shop.Spend
			end
		end
	end
	rec.minutes = math.max(clock, 1)
	-- satisfaction du visiteur : note du zoo +- bruit, malus (budget epuise, enclos pleins)
	local sat = ctx.satisfaction + (rng() - 0.5) * 20
	sat += math.min(8, 2 * (rec.wow or 0)) -- les animaux rares font plaisir (plafonne)
	if rec.ranOut then
		sat -= 8
	end
	sat -= 3 * rec.blocked
	if #rec.stops == 0 then
		sat -= 15
	end
	rec.satisfaction = ZooState.clamp(sat, 0, 100)
	rec.paid = rec.ticket + rec.stopRevenue + rec.shopRevenue
	return rec
end

-- Depenses par minute : entretien des habitats + decorations. (Personnel : par visiteur, compte a part.)
function Visitors.upkeepPerMinute(state)
	return Habitats.upkeepPerMinute(state) + Visitors.DECOR_UPKEEP_PER_ITEM * #state.layout.items
end

-- HORS LIGNE (D12) : 50 % du rythme en ligne, plafond 4 h (5 h / 6 h avec le coffre du zoo, achete en pieces).
Visitors.OFFLINE_RATE = 0.5
Visitors.OFFLINE_CAP_MINUTES = { 240, 300, 360 } -- indexe par niveau de coffre + 1
Visitors.CHEST_COSTS = { 6000, 20000 } -- cout (pieces) du coffre niveau 1 puis 2

-- Verrou par ile (doc V2 : coffre 1 = Montagne, coffre 2 = Neige) : il faut posseder au moins un habitat de l'ile
-- (donc l'avoir atteinte et y avoir decouvert une espece). Calcule cote serveur depuis l'etat du zoo.
Visitors.CHEST_ISLANDS = { "Glacier", "Polar" }
Visitors.CHEST_ISLAND_NAMES = { Glacier = "Montagnes glacées", Polar = "Terrains polaires" }

-- true si le niveau de coffre `nextLevel` (1 ou 2) peut etre achete.
function Visitors.chestUnlocked(state, nextLevel)
	local island = Visitors.CHEST_ISLANDS[nextLevel]
	if island == nil then
		return false
	end
	for id in pairs(state.habitats) do
		local sp = ZooData.SpeciesById[id]
		if sp and sp.Island == island then
			return true
		end
	end
	return false
end

function Visitors.offlineCapMinutes(state)
	local level = ZooState.clamp(math.floor(state.chest or 0), 0, #Visitors.OFFLINE_CAP_MINUTES - 1)
	return Visitors.OFFLINE_CAP_MINUTES[level + 1]
end

-- Gain hors ligne a la connexion : lastTick est AVANCE avant le credit (anti-rejeu : une reconnexion immediate = 0,
-- une horloge qui recule recale sans rien creer). Le gain va dans state.cash, jamais dans le solde.
-- Retourne { absentMinutes, minutes, earned, capped, capMinutes, perHour } ou nil si rien.
function Visitors.offline(state, now, opts)
	if not ZooState.isNumber(now) then
		return nil
	end
	if now <= state.lastTick then
		state.lastTick = math.min(state.lastTick, now) -- horloge qui recule : recalage, rien de cree
		return nil
	end
	local absent = (now - state.lastTick) / 60
	state.lastTick = now -- avance AVANT le credit
	local cap = Visitors.offlineCapMinutes(state)
	local minutes = math.floor(math.min(absent, cap))
	if minutes < 1 then
		return nil
	end
	opts = opts or {}
	local reachable = Layout.reachablePens(state)
	local installed = { habitats = {} }
	local decorPoints = 0
	for id, h in pairs(state.habitats) do
		if reachable[id] then
			installed.habitats[id] = h
			decorPoints += Habitats.decorAttract(h.decor)
		end
	end
	local perHour =
		ZooIncome.zooPerHour(installed, Layout.summary(state), opts.variantBonus, Habitats.perkIncomeMult, decorPoints)
	local earned = perHour / 60 * minutes * Visitors.OFFLINE_RATE
	state.cash = math.min(state.cash + earned, ZooState.MAX_CASH)
	return {
		absentMinutes = math.floor(absent),
		minutes = minutes,
		earned = math.floor(earned),
		capped = absent > cap,
		capMinutes = cap,
		perHour = perHour,
	}
end

-- Fait avancer le zoo jusqu'a `now` (horloge serveur) : minutes ENTIERES, au plus MAX_CATCHUP_MINUTES (rattrapage d'un
-- raté du serveur, jamais d'une absence : decision D10, aucun gain hors ligne ; ZooService remet lastTick a la connexion).
-- Le MONTANT vient de la formule unique ZooIncome (somme sur les habitats installes) ; les visiteurs sont un affichage
-- (1 par tranche de 60 pieces/h, 40 au plus) qui nourrit la satisfaction, l'historique et les parcours d'animation.
-- opts : { variantBonus = { [espece] = bonus } } (variantes possedees, calcule par le serveur).
-- Retourne { minutes, visitors, revenue, expenses, perHour, samples, active }.
function Visitors.advance(state, now, rng, opts)
	local summary = { minutes = 0, visitors = 0, revenue = 0, expenses = 0, perHour = 0, samples = {}, active = 0 }
	if not ZooState.isNumber(now) then
		return summary
	end
	if now < state.lastTick then
		state.lastTick = now -- horloge qui recule : on recale sans rien creer
		return summary
	end
	local minutes = math.min(math.floor((now - state.lastTick) / 60), Visitors.MAX_CATCHUP_MINUTES)
	if (now - state.lastTick) / 60 > Visitors.MAX_CATCHUP_MINUTES then
		state.lastTick = now - Visitors.MAX_CATCHUP_MINUTES * 60 -- le surplus ne rapporte rien
	end
	if minutes < 1 then
		return summary
	end
	opts = opts or {}
	local reachable = Layout.reachablePens(state)
	local layoutSummary = Layout.summary(state)
	local activeAt = {}
	local sat = Satisfaction.compute(state)
	-- revenu horaire : seuls les habitats INSTALLES (enclos pose et relie a l'entree) comptent
	local installed = { habitats = {} }
	local decorPoints = 0
	for id, h in pairs(state.habitats) do
		if reachable[id] then
			installed.habitats[id] = h
			decorPoints += Habitats.decorAttract(h.decor)
		end
	end
	local perHour =
		ZooIncome.zooPerHour(installed, layoutSummary, opts.variantBonus, Habitats.perkIncomeMult, decorPoints)
	summary.perHour = perHour
	local visible = ZooIncome.visibleVisitors(perHour)
	local attract = Visitors.attractiveness(state, reachable)
	for step = 1, minutes do
		local t = state.lastTick + step * 60
		local rate = visible / math.max(Visitors.baseDuration(attract), 4) -- visiteurs presents / duree moyenne = arrivees par minute
		local arrivals = math.floor(rate)
		if rng() < rate - arrivals then
			arrivals += 1
		end
		local load = {}
		local revenue = perHour / 60
		local delta = {
			visitors = 0,
			revenue = revenue,
			tickets = 0,
			stops = revenue,
			shops = 0,
			satSum = 0,
			satN = 0,
			visits = {},
		}
		for _ = 1, arrivals do
			local v = Visitors.spawn(state, attract, rng)
			local rec = Visitors.visit(
				state,
				v,
				{ reachable = reachable, load = load, satisfaction = sat.score, shops = layoutSummary.shops },
				rng
			)
			if rec.enteredZoo then
				delta.visitors += 1
				delta.satSum += rec.satisfaction
				delta.satN += 1
				for _, stop in ipairs(rec.stops) do
					delta.visits[stop.species] = (delta.visits[stop.species] or 0) + 1
				end
				table.insert(activeAt, t + rec.minutes * 60)
				if #summary.samples < Visitors.SAMPLE_VISITS then
					table.insert(summary.samples, {
						type = rec.type,
						arrive = t,
						path = rec.path,
						stops = rec.stops,
						satisfaction = rec.satisfaction,
					})
				end
				state.clean = ZooState.clamp(state.clean - Visitors.DIRT_PER_VISITOR, 0, 1) -- salissure par visiteur
			end
		end
		state.clean = ZooState.clamp(state.clean + Visitors.CLEAN_REGEN_PER_POINT * layoutSummary.clean, 0, 1)
		state.cash = ZooState.clamp(state.cash + revenue, 0, ZooState.MAX_CASH)
		if delta.satN > 0 then
			state.reputation =
				ZooState.clamp(state.reputation + (delta.satSum / delta.satN - state.reputation) * 0.05, 0, 100)
		end
		ZooStats.record(state, ZooState.dayKey(t), delta)
		summary.visitors += delta.visitors
		summary.revenue += revenue
	end
	summary.minutes = minutes
	state.lastTick += minutes * 60
	-- visiteurs presents : ceux dont le depart est apres `now`
	local present = 0
	for _, leave in ipairs(activeAt) do
		if leave > now then
			present += 1
		end
	end
	summary.active = present
	return summary
end

-- Encaisse la caisse du zoo : retourne le nombre de pieces entieres gagnees (reste fractionnaire conserve).
function Visitors.collect(state, room)
	local whole = math.floor(state.cash)
	if room ~= nil then
		whole = math.min(whole, math.max(0, math.floor(room))) -- jamais plus que la place restante dans le portefeuille
	end
	state.cash -= whole
	return whole
end

return Visitors
