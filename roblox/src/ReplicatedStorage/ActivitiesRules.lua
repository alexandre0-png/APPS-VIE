-- ModuleScript : ReplicatedStorage/Shared/ActivitiesRules
-- LOT 23 : règles PURES des activités secondaires (carte au trésor, boss collectif, couveuse de base). Aucun service Roblox,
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
-- R.incKey (repli lisible, à la minute, pour un client en retard). state : "free" (aucun joueur sur cette base), "locked" (propriétaire sous les
-- 20 min de jeu des activités), "empty" (couveuse vide), "egg" (œuf couvé, prêt dès now >= ends). nil si l'état est inconnu ou si ends / now
-- sont invalides pour un œuf. Refonte v3 : textes plus courts et sans ambiguïté (« Vide », plus « Libre » qui se confondait avec « Base libre »).
function R.incText(state, tierLabel, ends, now)
	if state == "free" then
		return "Base libre"
	elseif state == "locked" then
		return "Se débloque en jouant"
	elseif state == "empty" then
		return "Vide : mets un œuf"
	elseif state ~= "egg" or not isnum(ends) or not isnum(now) then
		return nil
	elseif now >= ends then
		return "Prêt ! Récupère ton œuf"
	end
	return "Œuf " .. tostring(tierLabel or "?") .. " · " .. R.countdown(ends - now)
end

-- Retour Studio (refonte v3, « Couveuse ? ») : vue complète d'une couveuse pour l'objet 3D (pur, testé) à partir des mêmes attributs + IncDur
-- (durée totale de la couvaison, pour la jauge). Retourne nil si invalide, sinon { phase, frac, badge, heat, action } :
--   phase  "free" | "locked" | "empty" | "busy" | "ready"
--   frac   avancement 0..1 de la jauge (nil : pas de jauge ; busy sans durée connue : nil)
--   badge  pastille « prêt » visible ; heat = lampe chauffante allumée (œuf dedans) ; action = texte de l'invite (D.INCUBATOR.act*)
function R.incView(D, state, ends, now, dur)
	local C = D and D.INCUBATOR or {}
	local put, take, wait = C.actPut or "Mettre un œuf", C.actTake or "Récupérer", C.actWait or "Voir le temps"
	if state == "free" then
		return { phase = "free", frac = nil, badge = false, heat = false, action = put }
	elseif state == "locked" then
		return { phase = "locked", frac = nil, badge = false, heat = false, action = put }
	elseif state == "empty" then
		return { phase = "empty", frac = 0, badge = false, heat = false, action = put }
	elseif state ~= "egg" or not isnum(ends) or not isnum(now) then
		return nil
	elseif now >= ends then
		return { phase = "ready", frac = 1, badge = true, heat = true, action = take }
	end
	local frac = nil
	if isnum(dur) and dur > 0 then
		frac = math.max(0, math.min(1, 1 - (ends - now) / dur))
	end
	return { phase = "busy", frac = frac, badge = false, heat = true, action = wait }
end

-- Clé d'état côté serveur : change au changement d'état, d'œuf (rareté, fin : la fin d'un œuf couvé ne bouge jamais), au passage « prêt » et à chaque
-- minute entière restante ; jamais d'une seconde à l'autre à l'intérieur d'une minute. nil si invalide (même domaine que R.incText).
function R.incKey(state, tier, ends, now)
	if state == "free" or state == "empty" or state == "locked" then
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
-- d.act = { day, mp (cartes au trésor reçues du jour), bo (boss récompensés du jour), cv (œufs couvés du jour), inc = nil | { t, ends, og, fx, nst, rv, rvAt, dur }, hlp (aide de la couveuse vue),
--   map = nil | { n, s, cx, cz, c, at } (carte active : numéro, emplacement, centre de la zone, pièces FIGÉES, heure de remise), mapAt (dernière remise), mapN }
-- Absent, corrompu ou d'une autre forme = valeurs neuves ; relire un profil déjà assaini ne change rien (idempotent). Aucun changement de version de Data.
-- Migration (coffres temporisés retirés) : l'ancien compteur `ch` est simplement oublié ; les coffres ne vivaient que sur le serveur (aucun solde de
-- coffre dans les profils), donc aucune pièce n'est perdue.
function R.sanitize(Config, D, saved, now)
	local a = { day = R.day(now), mp = 0, bo = 0, cv = 0, inc = nil, map = nil, mapAt = 0, mapN = 0 }
	if type(saved) ~= "table" then
		return a
	end
	local day = int(saved.day, 0, 1e7, -1) -- jour illisible = pas aujourd'hui (compteurs remis à zéro)
	if day == a.day then -- compteurs du jour seulement si le jour enregistré est aujourd'hui (sinon remis à zéro)
		a.mp = int(saved.mp, 0, D.MAP.perDay, 0)
		a.bo = int(saved.bo, 0, D.BOSS.perDay, 0)
		a.cv = int(saved.cv, 0, D.INCUBATOR.perDay, 0)
	end
	a.mapAt = isnum(saved.mapAt) and math.max(0, math.min(now, math.floor(saved.mapAt))) or 0
	a.hlp = saved.hlp == true or nil -- refonte v3 : aide de la couveuse déjà montrée (une seule fois par joueur)
	a.mapN = int(saved.mapN, 0, 1e9, 0)
	local m = saved.map
	if type(m) == "table" then
		local sIdx = int(m.s, 1, #D.MAP.spots, nil)
		if sIdx and m.s == sIdx and isnum(m.c) and m.c >= 0 and isnum(m.cx) and isnum(m.cz) and math.abs(m.cx) < 4000 and math.abs(m.cz) < 4000 then
			a.map = { n = int(m.n, 1, 1e9, 1), s = sIdx, cx = m.cx, cz = m.cz, c = math.min(D.MAP.cap, math.floor(m.c)), at = isnum(m.at) and math.max(0, math.min(now, m.at)) or now }
		end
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
			e.dur = int(inc.dur, 1, DAY, nil) -- refonte v3 : durée totale de la couvaison (jauge) ; absente sur un ancien profil = jauge masquée
			a.inc = e
		end
	end
	return a
end

-- Passage à un nouveau jour UTC : compteurs remis à zéro (l'œuf de la couveuse reste). Retourne true si le jour a changé.
function R.roll(a, now)
	local today = R.day(now)
	if a.day ~= today then
		a.day, a.mp, a.bo, a.cv = today, 0, 0, 0 -- la carte active (map) et l'heure de la dernière remise (mapAt) restent
		return true
	end
	return false
end

---------------------------------------------------------------- Carte au trésor
-- Emplacement (indice de D.MAP.spots) de la n-ième carte d'un joueur : ordre fixe, aucun tirage.
function R.mapSpot(D, n)
	local o = D.MAP.order
	return o[(int(n, 1, 1e9, 1) - 1) % #o + 1]
end

-- Centre de la zone dorée de la carte n (posée sur l'emplacement sIdx) : décalé de façon déterministe, au plus zoneOffset studs (le trésor reste
-- toujours dans la zone de rayon zoneR). Retour : cx, cz.
function R.mapZone(D, n, sIdx)
	local sp = D.MAP.spots[sIdx] or D.MAP.spots[1]
	local k = int(n, 1, 1e9, 1)
	local ang = math.rad((k * 137) % 360)
	local d = D.MAP.zoneOffset * (0.45 + 0.55 * ((k * 37) % 100) / 99)
	return sp.x + math.cos(ang) * d, sp.z + math.sin(ang) * d
end

-- Pièces d'une carte pour un revenu par seconde `inc` (serveur) : minutes de revenu, plancher et plafond dur. Calcul UNIQUE (remise de la carte).
function R.mapReward(D, inc)
	local M = D.MAP
	local income = isnum(inc) and math.max(0, inc) or 0
	return math.floor(math.max(M.floor, math.min(M.cap, income * 60 * M.minutes)))
end

-- Le joueur peut-il recevoir une carte maintenant ? (ok, raison) ; raisons : "active" (une carte en cours), "cap" (plafond du jour), "wait" (moins de
-- cooldown s depuis la dernière remise). Le verrou des 20 premières minutes (R.unlocked) est vérifié par l'appelant.
function R.canGetMap(D, a, now)
	if type(a) ~= "table" or not isnum(now) then
		return false, "active"
	end
	if a.map ~= nil then
		return false, "active"
	end
	if (a.mp or 0) >= D.MAP.perDay then
		return false, "cap"
	end
	if isnum(a.mapAt) and a.mapAt > 0 and now - a.mapAt < D.MAP.cooldown then
		return false, "wait"
	end
	return true, nil
end

-- Remet une nouvelle carte (appelant : R.canGetMap a dit oui). Met à jour a.map, a.mapAt, a.mapN, a.mp. Retour : la carte.
function R.newMap(D, a, now, inc)
	local n = int(a.mapN, 0, 1e9, 0) + 1
	local sIdx = R.mapSpot(D, n)
	local cx, cz = R.mapZone(D, n, sIdx)
	local m = { n = n, s = sIdx, cx = cx, cz = cz, c = R.mapReward(D, inc), at = now }
	a.map, a.mapAt, a.mapN, a.mp = m, now, n, (a.mp or 0) + 1
	return m
end

-- Indice court « chaud / froid » pour une distance (studs) mesurée par le serveur.
function R.mapHint(D, dist)
	local dd = isnum(dist) and dist or math.huge
	for _, h in ipairs(D.MAP.hints) do
		if dd <= h[1] then
			return h[2]
		end
	end
	return D.MAP.hints[#D.MAP.hints][2]
end

-- Peut-on creuser ? (ok, raison) ; raisons : "none" (aucune carte active), "far" (distance serveur > range).
function R.canDig(D, a, dist)
	if type(a) ~= "table" or type(a.map) ~= "table" then
		return false, "none"
	end
	if not isnum(dist) or dist > D.MAP.range then
		return false, "far"
	end
	return true, nil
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
-- Pièces maximales par jour UTC, en minutes de revenu : cartes au trésor (perDay x minutes) + boss (perDay x (baseMin + propMin)).
function R.maxCoinMinutesPerDay(D)
	return D.MAP.perDay * D.MAP.minutes + D.BOSS.perDay * (D.BOSS.baseMin + D.BOSS.propMin)
end

return R
