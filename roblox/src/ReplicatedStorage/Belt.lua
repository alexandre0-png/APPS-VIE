-- ModuleScript : ReplicatedStorage/Shared/Belt
-- Tapis roulant central du marché : logique PURE (aucun service Roblox), testée. Le serveur appelle step() à 10 Hz et tryBuy() à chaque demande d'achat ;
-- le client ne fait qu'afficher. La rareté d'un œuf est tirée à son apparition et reste VISIBLE avant l'achat. Un œuf n'a qu'un acheteur (réservation atomique).
local Belt = {}

local function nextRnd(state)
	state = (state * 16807) % 2147483647
	return state / 2147483647, state
end

-- Tire une rareté (1..#weights) d'après des poids ; r dans [0, 1).
function Belt.pick(weights, r)
	local total = 0
	for _, w in ipairs(weights) do
		total = total + math.max(w, 0)
	end
	local x = r * total
	local last = #weights
	for i, w in ipairs(weights) do
		if w > 0 then
			last = i
			x = x - w
			if x < 0 then
				return i
			end
		end
	end
	return last -- jamais une rareté de poids nul (lot 9)
end

-- Prix en pièces d'un œuf de rareté `tier` au tapis : `priceRatio` du prix de la boutique (arrondi inférieur).
function Belt.price(Config, tier)
	return math.floor(Config.EGG_PRICE[tier] * Config.BELT.priceRatio)
end

function Belt.new(seed, startAt)
	return { eggs = {}, nextId = 1, rnd = (math.floor(seed) % 2147483646) + 1, nextSpawn = startAt or 0, lastBuy = {}, legendaryAt = {}, goldenUntil = 0, sold = 0, welcomed = {} }
end

-- Le tapis doré est-il actif à l'instant `now` ? Retourne les secondes restantes (0 si inactif).
function Belt.goldenLeft(st, now)
	return math.max(0, st.goldenUntil - now)
end

-- Ajoute `seconds` de tapis doré (cumulable, plafonné à `maxSeconds` restantes). `by` (optionnel) : nom du donateur, affiché sur le panneau.
function Belt.addGolden(Config, st, now, seconds, by)
	local G = Config.BELT.golden
	if type(seconds) ~= "number" or seconds ~= seconds or seconds <= 0 then
		return Belt.goldenLeft(st, now)
	end
	local left = Belt.goldenLeft(st, now)
	st.goldenUntil = now + math.min(G.maxSeconds, left + seconds)
	if by then
		st.goldenBy = by
	end
	return Belt.goldenLeft(st, now)
end

-- « 9:05 » pour 545 secondes.
function Belt.clock(seconds)
	local n = math.max(0, math.floor((seconds or 0) + 0.999))
	return string.format("%d:%02d", n // 60, n % 60)
end

-- Contenu du panneau du tapis : les deux tables de rareté (textes de Config.beltOddsText, donc identiques à la config), celle en vigueur, le compte à rebours du tapis doré.
function Belt.panel(Config, st, now)
	local left = Belt.goldenLeft(st, now)
	local golden = left > 0
	local status = "Tapis standard : un œuf toutes les " .. Config.BELT.interval .. " s"
	if golden then
		status = "✨ TAPIS DORÉ : " .. Belt.clock(left) .. (st.goldenBy and (" · Offert par " .. st.goldenBy) or "")
	end
	return { normal = Config.beltOddsText("normal"), golden = Config.beltOddsText("normal"), active = golden and "golden" or "normal", left = left, status = status } -- lot 18 : même table (le doré ne change que la cadence)
end

-- Vitesse d'un œuf (studs/s) : la sienne (œuf de bienvenue, plus lent) ou celle du tapis.
function Belt.speedOf(Config, egg)
	local v = egg and egg.speed
	if type(v) == "number" and v == v and v > 0 then
		return v
	end
	return Config.BELT.speed
end

-- Abscisse de l'œuf sur le tapis (de belt.x0 vers belt.x1 à sa vitesse) ; nil s'il est tombé dans le bac.
function Belt.positionX(Config, egg, now)
	local B = Config.Map2.belt
	local x = B.x0 + Belt.speedOf(Config, egg) * (now - egg.born)
	if x > B.x1 then
		return nil
	end
	return x
end

-- Vague 1 (A2-A1) : position AFFICHÉE d'un œuf du tapis côté client, calculée à chaque image depuis les attributs posés par le serveur
-- (x0, x1, vitesse, heure de naissance en temps serveur). Jamais avant x0 ni après x1 ; valeurs invalides = x0. Même formule que positionX.
function Belt.visualX(x0, x1, speed, born, now)
	if type(x0) ~= "number" or type(x1) ~= "number" or x0 ~= x0 or x1 ~= x1 then
		return 0
	end
	if type(speed) ~= "number" or type(born) ~= "number" or type(now) ~= "number" or speed ~= speed or born ~= born or now ~= now then
		return x0
	end
	local x = x0 + speed * (now - born)
	if x < x0 then
		return x0
	end
	if x > x1 then
		return x1
	end
	return x
end

-- Fait vivre le tapis : retire les œufs arrivés au bac, en fait apparaître un nouveau toutes les `interval` secondes (3 en doré) tant qu'il y en a moins de maxEggs.
-- `welcome` : si non nil, { userId = n } -> un œuf de bienvenue Commun gratuit est posé en tête (une fois par joueur, voir Belt.welcome). Retourne (apparus, retirés).
function Belt.step(Config, st, now)
	local C = Config.BELT
	local removed, spawned = {}, {}
	local keep = {}
	for _, e in ipairs(st.eggs) do
		if Belt.positionX(Config, e, now) then
			keep[#keep + 1] = e
		else
			removed[#removed + 1] = e
		end
	end
	st.eggs = keep
	local golden = Belt.goldenLeft(st, now) > 0
	local interval = golden and C.golden.interval or C.interval
	local weights = Config.foldWeights(C.weights.normal) -- lot 9 : raretés sans espèce reportées vers le bas ; lot 18 : le tapis doré (payant) ne change plus les raretés, seulement la cadence
	if now - st.nextSpawn > 60 then
		st.nextSpawn = now -- serveur en pause : pas de rattrapage massif (vague 1, A2-A2 : garde AVANT la boucle, sinon jamais vraie)
	end
	local guard = 0
	while now >= st.nextSpawn and guard < 50 do
		guard = guard + 1
		if #st.eggs < C.maxEggs and Belt.positionX(Config, { born = st.nextSpawn }, now) then -- vague 1 : jamais un œuf déjà sorti du tapis (ni visuel, ni annonce)
			local r
			r, st.rnd = nextRnd(st.rnd)
			local egg = { id = st.nextId, tier = Belt.pick(weights, r), born = st.nextSpawn, claimedBy = nil, price = nil }
			egg.price = Belt.price(Config, egg.tier)
			st.nextId = st.nextId + 1
			st.eggs[#st.eggs + 1] = egg
			spawned[#spawned + 1] = egg
		end
		st.nextSpawn = st.nextSpawn + interval
	end
	return spawned, removed
end

-- Œuf de bienvenue : gratuit, posé sur le tapis au nom du joueur, une seule fois par joueur (et seulement si hatched < welcome.maxHatched). Retourne l'œuf ou nil.
function Belt.welcome(Config, st, userId, hatched, now)
	local W = Config.BELT.welcome
	if st.welcomed[userId] or hatched >= W.maxHatched or #st.eggs >= Config.BELT.maxEggs then
		return nil
	end
	st.welcomed[userId] = true
	local egg = { id = st.nextId, tier = 1, born = now, claimedBy = nil, price = 0, forUser = userId, speed = W.speed }
	st.nextId = st.nextId + 1
	st.eggs[#st.eggs + 1] = egg
	return egg
end

-- Vague 1 (A2-A5) : l'œuf de bienvenue est tombé dans le bac sans être pris : il pourra être reposé (Belt.welcome) pour ce joueur.
-- Rien ne change s'il a été pris (claimedBy) : un seul œuf de bienvenue pris par joueur et par serveur.
function Belt.welcomeMissed(st, egg)
	if type(egg) == "table" and egg.forUser and not egg.claimedBy then
		st.welcomed[egg.forUser] = nil
		return true
	end
	return false
end

-- Tapis privé (pass PrivateBelt) : état { acc, pending = { raretés } }. Un œuf gratuit toutes les `interval` secondes d'ACTIVITÉ (`active` : le joueur a agi ou bougé dans
-- Config.IDLE.seconds), `pending` œufs en attente au plus (plein : le compteur est suspendu), table STANDARD (Config.BELT.weights.normal), AUCUNE production hors ligne
-- (ce module n'est appelé que pour un joueur présent). `r` dans [0, 1) tire la rareté. Retourne la rareté créée, ou nil.
function Belt.privateStep(Config, st, dt, active, r, fixedTier)
	local P = Config.BELT.private
	if not active or type(dt) ~= "number" or dt ~= dt or dt <= 0 or #st.pending >= P.pending then
		return nil
	end
	st.acc = st.acc + math.min(dt, 5) -- un grand dt (serveur en pause) ne rattrape pas plusieurs œufs
	if st.acc < P.interval then
		return nil
	end
	st.acc = 0
	local tier = (type(fixedTier) == "number" and fixedTier >= 1 and fixedTier % 1 == 0) and fixedTier or Belt.pick(Config.foldWeights(Config.BELT.weights.normal), r) -- lot 18 : rareté FIXE du passe payant
	st.pending[#st.pending + 1] = tier
	return tier
end

-- Tente l'achat de l'œuf `eggId` par `userId` ; `coins` = pièces du joueur. Retourne (true, œuf) ou (false, raison).
-- Règles : 1 achat par joueur toutes les `buyCooldown` s ; œuf Légendaire+ : prompt actif seulement `legendaryDelay` s après son apparition et 1 par joueur
-- et par minute ; œuf de bienvenue réservé à son destinataire ; réservation atomique (le premier valide l'emporte).
function Belt.tryBuy(Config, st, userId, eggId, coins, now)
	local C = Config.BELT
	local egg
	for _, e in ipairs(st.eggs) do
		if e.id == eggId then
			egg = e
		end
	end
	if not egg or not Belt.positionX(Config, egg, now) then
		return false, "gone"
	end
	if egg.claimedBy then
		return false, "late" -- « Trop tard ! »
	end
	if egg.forUser and egg.forUser ~= userId then
		return false, "reserved"
	end
	if not egg.forUser and now - (st.lastBuy[userId] or -1e9) < C.buyCooldown then
		return false, "cooldown"
	end
	if Config.tierAtLeast(egg.tier, "belt2s") then
		if now - egg.born < C.legendaryDelay then
			return false, "wait"
		end
		if now - (st.legendaryAt[userId] or -1e9) < 60 / C.legendaryPerMinute then
			return false, "legendaryLimit"
		end
	end
	if type(coins) ~= "number" or coins ~= coins or coins < egg.price then
		return false, "poor"
	end
	egg.claimedBy = userId -- atomique : la deuxième demande reçoit « late »
	if not egg.forUser then
		st.lastBuy[userId] = now
	end
	if Config.tierAtLeast(egg.tier, "belt2s") then
		st.legendaryAt[userId] = now
	end
	st.sold = st.sold + 1
	-- l'œuf quitte le tapis
	local keep = {}
	for _, e in ipairs(st.eggs) do
		if e ~= egg then
			keep[#keep + 1] = e
		end
	end
	st.eggs = keep
	return true, egg
end

return Belt
