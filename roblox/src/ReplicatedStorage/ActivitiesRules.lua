-- ModuleScript : ReplicatedStorage/Shared/ActivitiesRules
-- LOT 23 : règles PURES des activités secondaires (coffres au trésor, boss collectif, couveuse de base, heure des trésors). Aucun service Roblox,
-- aucune horloge, aucun hasard : l'appelant passe `now` (secondes UNIX du serveur, UTC) et les données (ActivitiesData `D`, Config). Testé hors de Roblox
-- (tests/activities.luau). Le serveur (ServerScriptService/Activities) applique ces règles ; le client (ActivitiesUi) n'en utilise que le formatage.
-- Style : pas de `+=`, pas de `continue`, toute valeur d'origine incertaine est gardée par type avant une comparaison numérique.
local R = {}

local DAY = 86400
R.DAY = DAY

local function isnum(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
R.isnum = isnum

local function int(v, lo, hi, default)
	if not isnum(v) then
		return default
	end
	return math.max(lo, math.min(hi, math.floor(v)))
end
R.int = int

-- Jour UTC d'un instant UNIX.
function R.day(now)
	return math.floor(now / DAY)
end

---------------------------------------------------------------- Formatage (partagé avec le client)
-- Entier avec séparateur de milliers (espace fine insécable) : 12345 -> « 12 345 ». Montant EXACT (jamais abrégé).
function R.fmtInt(n)
	if not isnum(n) then
		return "0"
	end
	local s = tostring(math.floor(math.abs(n)))
	local out = s:reverse():gsub("(%d%d%d)", "%1 "):reverse()
	if out:sub(1, 1) == " " then
		out = out:sub(2)
	end
	return (n < 0 and "-" or "") .. out
end

-- Compte à rebours court : « 2 h 05 », « 4 min 07 s », « 12 s », « maintenant ».
function R.countdown(seconds)
	if not isnum(seconds) or seconds <= 0 then
		return "maintenant"
	end
	local s = math.ceil(seconds)
	local h, m, sec = math.floor(s / 3600), math.floor((s % 3600) / 60), s % 60
	if h >= 1 then
		return string.format("%d h %02d", h, m)
	elseif m >= 1 then
		return string.format("%d min %02d s", m, sec)
	end
	return sec .. " s"
end

-- Ligne d'état de l'étiquette d'une couveuse (même principe que Shared/EggTimer) : le CLIENT la calcule à partir des attributs de la Base de la
-- couveuse (IncState, IncTier, IncEnds) à l'heure du serveur (workspace:GetServerTimeNow) ; le serveur ne réécrit le Text qu'au changement de
-- R.incKey (repli lisible, à la minute, pour un client en retard). state : "free" (aucun joueur sur cette base), "empty" (couveuse vide),
-- "egg" (œuf couvé, prêt dès now >= ends). nil si l'état est inconnu ou si ends / now sont invalides pour un œuf.
function R.incText(state, tierLabel, ends, now)
	if state == "free" then
		return "Base libre"
	elseif state == "empty" then
		return "Libre : place un œuf"
	elseif state ~= "egg" or not isnum(ends) or not isnum(now) then
		return nil
	elseif now >= ends then
		return "Prêt ! Récupère ton œuf"
	end
	return "Œuf " .. tostring(tierLabel or "?") .. " · " .. R.countdown(ends - now)
end

-- Clé d'état côté serveur : change au changement d'état, d'œuf (rareté, fin : la fin d'un œuf couvé ne bouge jamais), au passage « prêt » et à chaque
-- minute entière restante ; jamais d'une seconde à l'autre à l'intérieur d'une minute. nil si invalide (même domaine que R.incText).
function R.incKey(state, tier, ends, now)
	if state == "free" or state == "empty" then
		return state
	elseif state ~= "egg" or not isnum(ends) or not isnum(now) then
		return nil
	end
	local head = "egg|" .. tostring(tier) .. "|" .. tostring(ends) .. "|"
	if now >= ends then
		return head .. "ready"
	end
	return head .. tostring(math.ceil(math.ceil(ends - now) / 60))
end

---------------------------------------------------------------- Profil (d.act) : assainissement et remise à zéro quotidienne
-- d.act = { day, ch (coffres du jour), bo (boss récompensés du jour), cv (œufs couvés du jour), inc = nil | { t, ends, og, fx, nst, rv, rvAt } }
-- Absent, corrompu ou d'une autre forme = valeurs neuves ; relire un profil déjà assaini ne change rien (idempotent). Aucun changement de version de Data.
function R.sanitize(Config, D, saved, now)
	local a = { day = R.day(now), ch = 0, bo = 0, cv = 0, inc = nil }
	if type(saved) ~= "table" then
		return a
	end
	local day = int(saved.day, 0, 1e7, -1) -- jour illisible = pas aujourd'hui (compteurs remis à zéro)
	if day == a.day then -- compteurs du jour seulement si le jour enregistré est aujourd'hui (sinon remis à zéro)
		a.ch = int(saved.ch, 0, D.CHEST.perDay, 0)
		a.bo = int(saved.bo, 0, D.BOSS.perDay, 0)
		a.cv = int(saved.cv, 0, D.INCUBATOR.perDay, 0)
	end
	local inc = saved.inc
	if type(inc) == "table" then
		local t = int(inc.t, 1, #Config.TIERS, nil)
		local ends = isnum(inc.ends) and math.max(0, math.min(now + DAY, math.floor(inc.ends))) or nil
		if t and ends and inc.t == t then
			local e = { t = t, ends = ends }
			local fx = inc.fx
			if isnum(fx) and fx == math.floor(fx) and Config.PETS[fx] and Config.PETS[fx].tier == t then
				e.fx = fx -- créature GARANTIE (achat lot 18) : conservée telle quelle
			end
			if type(inc.og) == "string" and #inc.og <= 4 then
				e.og = inc.og
			end
			e.nst = inc.nst == true or nil
			if inc.rv == true then -- œuf de départ gratuit (non indemnisable) : rv = true
				e.rv = true
			elseif isnum(inc.rv) then
				e.rv = math.floor(inc.rv)
			end
			if isnum(inc.rvAt) then
				e.rvAt = math.max(0, math.min(4e9, inc.rvAt))
			end
			a.inc = e
		end
	end
	return a
end

-- Passage à un nouveau jour UTC : compteurs remis à zéro (l'œuf de la couveuse reste). Retourne true si le jour a changé.
function R.roll(a, now)
	local today = R.day(now)
	if a.day ~= today then
		a.day, a.ch, a.bo, a.cv = today, 0, 0, 0
		return true
	end
	return false
end

---------------------------------------------------------------- Heure des trésors
-- (actif, début, fin) de la fenêtre en cours ou de la prochaine.
function R.treasureHour(D, now)
	local T = D.TREASURE_HOUR
	local today = R.day(now)
	local a, b = today * DAY + T.fromHour * 3600, today * DAY + T.toHour * 3600
	if now >= b then
		a, b = a + DAY, b + DAY
	end
	return now >= a and now < b, a, b
end

function R.chestRespawn(D, now)
	local on = R.treasureHour(D, now)
	return math.floor(D.CHEST.respawn * (on and D.TREASURE_HOUR.respawnMul or 1))
end

---------------------------------------------------------------- Coffres
-- Type du n-ième coffre du serveur (n >= 1) : cycle fixe, aucun tirage.
function R.chestKind(D, seq)
	local c = D.CHEST.cycle
	local n = int(seq, 1, 1e9, 1)
	return c[(n - 1) % #c + 1]
end

-- Rareté de l'œuf garanti d'un coffre : meilleure rareté découverte - 1, bornée à [eggMin, eggMax] (jamais au-dessus de Rare, jamais la meilleure).
function R.chestEggTier(D, dexTop)
	local K = D.CHEST.kinds.egg
	return math.max(K.eggMin, math.min(K.eggMax, int(dexTop, 0, 100, 0) - 1))
end

-- Contenu EXACT d'un coffre pour un joueur : { kind, name, coins, scrolls, egg, text }. inc = revenu par seconde actuel du joueur (serveur).
function R.chestReward(D, kind, inc, dexTop)
	local K = D.CHEST.kinds[kind]
	if not K then
		return nil
	end
	local r = { kind = kind, name = K.name, coins = 0, scrolls = 0, egg = nil }
	local income = isnum(inc) and math.max(0, inc) or 0
	if K.minutes then
		r.coins = math.floor(math.max(K.floor or 0, income * 60 * K.minutes))
	end
	if K.scrolls then
		r.scrolls = K.scrolls
	end
	if kind == "egg" then
		r.egg = R.chestEggTier(D, dexTop)
	end
	return r
end

-- Texte exact d'une récompense ({ coins, scrolls, egg }) ; tierName(t) donne le nom d'une rareté.
function R.rewardText(r, tierName)
	if type(r) ~= "table" then
		return ""
	end
	local bits = {}
	if isnum(r.coins) and r.coins > 0 then
		bits[#bits + 1] = R.fmtInt(r.coins) .. " pièces"
	end
	if isnum(r.egg) then
		bits[#bits + 1] = "1 œuf " .. tostring(tierName and tierName(r.egg) or r.egg) .. " garanti"
	end
	if isnum(r.scrolls) and r.scrolls > 0 then
		bits[#bits + 1] = r.scrolls .. " parchemin" .. (r.scrolls > 1 and "s" or "") .. " d'XP"
	end
	return table.concat(bits, " + ")
end

-- Emplacement du n-ième coffre : D.CHEST.order[n], ou le suivant libre dans l'ordre (busy[spotIndex] = true si occupé). nil si tout est occupé.
function R.chestSpot(D, seq, busy)
	local order = D.CHEST.order
	local n = #order
	local start = (int(seq, 1, 1e9, 1) - 1) % n
	for k = 0, n - 1 do
		local idx = order[(start + k) % n + 1]
		if not busy[idx] then
			return idx
		end
	end
	return nil
end

-- Un joueur peut-il ouvrir ce coffre ? (ok, raison). chest = { uid, ends, opened = { [userId] = true } } ; a = d.act ; dist = distance serveur.
-- Raisons : "gone" (coffre expiré ou absent), "opened" (déjà ouvert par ce joueur), "cap" (plafond du jour), "far", "wait" (délai entre deux ouvertures).
function R.canOpen(D, a, chest, userId, now, lastOpen, dist)
	if type(chest) ~= "table" or not isnum(chest.ends) or now >= chest.ends then
		return false, "gone"
	end
	if chest.opened and chest.opened[userId] then
		return false, "opened"
	end
	if a.ch >= D.CHEST.perDay then
		return false, "cap"
	end
	if not isnum(dist) or dist > D.CHEST.range then
		return false, "far"
	end
	if isnum(lastOpen) and now - lastOpen < D.CHEST.cooldown then
		return false, "wait"
	end
	return true, nil
end

---------------------------------------------------------------- Boss collectif
-- Fenêtre du boss à l'instant now : { phase = "fight" | "warn" | "idle", id (début du combat concerné), startsAt, endsAt, warnAt }.
-- "fight" : now dans [début, début + fight[ ; "warn" : dans les `warn` s qui précèdent le prochain début ; "idle" sinon (id = prochain combat).
function R.bossWindow(D, now)
	local B = D.BOSS
	local k = math.floor((now - B.offset) / B.period)
	local start = k * B.period + B.offset
	if now >= start and now < start + B.fight then
		return { phase = "fight", id = start, startsAt = start, endsAt = start + B.fight, warnAt = start - B.warn }
	end
	local nxt = start + B.period
	if now < start then -- (ne se produit pas avec floor, gardé par sûreté)
		nxt = start
	end
	return { phase = (now >= nxt - B.warn) and "warn" or "idle", id = nxt, startsAt = nxt, endsAt = nxt + B.fight, warnAt = nxt - B.warn }
end

-- PV partagés du boss pour n joueurs présents au début du combat (borné 1..maxPlayers).
function R.bossHp(D, n)
	return D.BOSS.hpPerPlayer * math.max(1, math.min(D.BOSS.maxPlayers, int(n, 1, 1000, 1)))
end

-- Un coup est-il accepté ? (ok, raison). boss = { phase, hp } ; last = instant du dernier coup accepté de ce joueur (os.clock du serveur) ; flags = état du joueur.
function R.canHit(D, boss, dist, clock, last, flags)
	if type(boss) ~= "table" or boss.phase ~= "fight" or not isnum(boss.hp) or boss.hp <= 0 then
		return false, "closed"
	end
	if type(flags) == "table" and (flags.dead or flags.busy) then
		return false, "busy"
	end
	if not isnum(dist) or dist > D.BOSS.range then
		return false, "far"
	end
	if isnum(last) and clock - last < D.BOSS.cooldown - 1e-6 then
		return false, "wait"
	end
	return true, nil
end

-- Récompense de fin de boss pour un joueur : { coins, scrolls, eligible, factor }. dmg = dégâts totaux du joueur sur CE boss, hits = coups acceptés.
-- Proportionnelle et FIXE : factor = min(1, dmg / hpPerPlayer) ; pièces = revenu x 60 x (baseMin + propMin x factor), x failMul si non vaincu.
function R.bossReward(D, dmg, hits, defeated, inc)
	local B = D.BOSS
	local h = int(hits, 0, 1e6, 0)
	if h < B.minHits then
		return { coins = 0, scrolls = 0, eligible = false, factor = 0 }
	end
	local factor = math.max(0, math.min(1, (isnum(dmg) and dmg or 0) / B.hpPerPlayer))
	local income = isnum(inc) and math.max(0, inc) or 0
	local mins = (B.baseMin + B.propMin * factor) * (defeated and 1 or B.failMul)
	return { coins = math.floor(income * 60 * mins), scrolls = defeated and B.scrolls or 0, eligible = true, factor = factor }
end

-- Part de chaque contributeur (somme = 1 quand total > 0) : { [userId] = part }.
function R.shares(contrib)
	local total = 0
	for _, c in pairs(contrib) do
		total = total + (isnum(c.dmg) and c.dmg or 0)
	end
	local out = {}
	for uid, c in pairs(contrib) do
		out[uid] = total > 0 and (isnum(c.dmg) and c.dmg or 0) / total or 0
	end
	return out, total
end

---------------------------------------------------------------- Couveuse
-- Œuf de la base à placer : celui qui a le PLUS de temps restant (emplacement i, restant). slots = d.slots (k = "e" : œuf ; ends = fin d'éclosion).
function R.incubatePick(slots, now, capN)
	local best, left = nil, -1
	for i = 1, int(capN, 0, 100, 0) do
		local sl = slots[i]
		if type(sl) == "table" and sl.k == "e" and isnum(sl.ends) then
			local l = sl.ends - now
			if l > left then
				best, left = i, l
			end
		end
	end
	if not best then
		return nil, 0
	end
	return best, math.max(0, left)
end

-- Durée restante dans la couveuse pour un œuf qui avait `left` s : factor x left, au plus maxSave s gagnées, jamais moins de minLeft s (ni plus que left).
function R.incubateLeft(D, left)
	local C = D.INCUBATOR
	local l = isnum(left) and math.max(0, left) or 0
	local save = math.min(C.maxSave, l * (1 - C.factor))
	return math.max(math.min(l, C.minLeft), math.floor(l - save + 0.5))
end

-- Peut-on placer un œuf ? (ok, raison) : "busy" (un œuf déjà couvé), "cap" (plafond du jour), "none" (aucun œuf dans la base), "far".
function R.canIncubate(D, a, pickSlot, dist)
	if a.inc then
		return false, "busy"
	end
	if a.cv >= D.INCUBATOR.perDay then
		return false, "cap"
	end
	if not pickSlot then
		return false, "none"
	end
	if not isnum(dist) or dist > D.INCUBATOR.range then
		return false, "far"
	end
	return true, nil
end

-- Peut-on récupérer l'œuf ? (ok, raison) : "empty", "notyet", "full" (aucun emplacement libre), "far".
function R.canCollect(a, now, freeSlot, dist, range)
	if not a.inc then
		return false, "empty"
	end
	if now < a.inc.ends then
		return false, "notyet"
	end
	if not freeSlot then
		return false, "full"
	end
	if not isnum(dist) or dist > range then
		return false, "far"
	end
	return true, nil
end

-- Position monde de la couveuse de la base i (G = MapGeo.new(Config)) : avant = vers la place, côté = à droite de l'entrée. Premier candidat libre
-- (G.blocked sur un rayon de 2,5 studs) parmi (side, forward) puis D.INCUBATOR.alt ; à défaut, le premier candidat.
function R.incubatorPos(D, G, i)
	local b = G.bases[i]
	if not b then
		return nil
	end
	local C = D.INCUBATOR
	local cands = { { C.side, C.forward } }
	for _, c in ipairs(C.alt or {}) do
		cands[#cands + 1] = c
	end
	local fx, fz
	for k, c in ipairs(cands) do
		-- droite (repère CFrame.lookAt vers la place) = (-fz, fx)
		local x, z = b.x + b.fx * c[2] - b.fz * c[1], b.z + b.fz * c[2] + b.fx * c[1]
		if k == 1 then
			fx, fz = x, z
		end
		if not G.blocked or G.blocked(x, z, 2.5) == nil then
			return x, z
		end
	end
	return fx, fz
end

-- Activités débloquées ? (ok, secondes de jeu restantes)
function R.unlocked(D, played)
	local p = isnum(played) and played or 0
	local need = D.UNLOCK and D.UNLOCK.played or 0
	return p >= need, math.max(0, need - p)
end

---------------------------------------------------------------- Rythme : plafond théorique des accélérateurs
-- Pièces maximales par jour UTC, en minutes de revenu : coffres (perDay x meilleur contenu en minutes) + boss (perDay x (baseMin + propMin)).
function R.maxCoinMinutesPerDay(D)
	local best = 0
	for _, k in ipairs(D.CHEST.cycle) do
		best = math.max(best, D.CHEST.kinds[k].minutes or 0)
	end
	return D.CHEST.perDay * best + D.BOSS.perDay * (D.BOSS.baseMin + D.BOSS.propMin)
end

return R
