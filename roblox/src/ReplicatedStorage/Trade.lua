-- ModuleScript : ReplicatedStorage/Trade   (lot 21 : échanges entre joueurs, Jeu 3 / Chipe-Œufs)
-- MODULE PUR : aucun service Roblox, aucun hasard, jamais d'erreur sur une entrée invalide. Utilisé par le serveur (ServerScriptService/TradeSys, qui décide de
-- tout) et par le client (TradeUi : textes et états d'affichage seulement). Lua 5.x compatible (pas de +=, pas de continue) pour le lanceur lupa.
-- Règles :
--   * un échange = deux côtés ; chaque côté propose de 0 à CONFIG.maxItems emplacements de SA base (pets ou œufs) et, en option, des pièces (plafonnées) ;
--     au moins un objet au total (jamais de simple virement de pièces) ;
--   * interdits : rareté >= 9 (Exclusif, Divin), pet en forme 2 (évolution), pet de l'équipe de combat ou qui suit le joueur, œuf payé sans créature garantie
--     (contenu aléatoire acheté), œuf qui éclot dans moins de CONFIG.minEggSeconds secondes ;
--   * toute modification d'une offre (d'un côté ou de l'autre) incrémente la version et annule les DEUX confirmations ; on ne peut confirmer qu'une version
--     précise, CONFIG.confirmDelay secondes au moins après la dernière modification (anti « bait and switch ») ;
--   * au moment de l'échange : chaque emplacement offert doit contenir EXACTEMENT la même table (référence) et la même empreinte qu'à l'offre, être encore
--     autorisé, et chaque base doit pouvoir recevoir ; les placements sont calculés AVANT toute écriture, puis appliqués sans aucun appel qui puisse échouer ;
--   * les objets déplacés sont des COPIES neuves (champs en liste blanche) : aucune référence partagée entre deux profils (un corbeau qui visait l'ancien
--     œuf voit « œuf parti »).
local Trade = {}

Trade.CONFIG = {
	enabled = true,
	range = 24, -- studs entre les deux joueurs (demande, acceptation, échange)
	farRange = 40, -- au-delà, un échange ouvert est annulé (le joueur s'est éloigné)
	maxItems = 4, -- objets au plus par côté
	maxCoins = 25000, -- pièces au plus par côté (facultatives)
	maxTier = 8, -- rareté maximale échangeable : jamais Exclusif (9) ni Divin (10)
	confirmDelay = 4, -- secondes après la dernière modification avant de pouvoir confirmer
	inviteTtl = 30, -- une demande expire après 30 s
	idleTtl = 180, -- un échange sans action pendant 3 min est annulé
	dailyMax = 10, -- échanges conclus par jour UTC et par joueur
	cooldown = 30, -- secondes entre deux échanges conclus (par joueur)
	requestCooldown = 6, -- secondes entre deux demandes envoyées
	targetCooldown = 20, -- secondes avant de redemander au même joueur après un refus ou une expiration
	minAccountAgeDays = 7, -- âge minimal du compte Roblox
	minPlayMinutes = 15, -- temps de jeu cumulé minimal
	minEggSeconds = 10, -- un œuf qui éclot dans moins de 10 s ne s'échange pas
	bucket = { cap = 12, rate = 3 }, -- anti-rafale : 12 messages d'avance, 3 par seconde ensuite
	logMax = 500, -- entrées au plus par clé journalière du journal d'audit
}

-- Messages (français) des refus et des fins d'échange. Aucun emoji de créature.
Trade.MSG = {
	disabled = "Les échanges sont fermés pour l'instant.",
	self = "Tu ne peux pas échanger avec toi-même.",
	gone = "Ce joueur n'est plus là.",
	far = "Approche-toi de ce joueur pour échanger (moins de %d studs).",
	busy = "Termine d'abord ce que tu fais (combat, vol, Château, éclosion).",
	otherBusy = "Ce joueur est occupé (combat, vol, Château, éclosion).",
	policy = "Les échanges ne sont pas disponibles pour ton compte.",
	otherPolicy = "Les échanges ne sont pas disponibles pour ce joueur.",
	pending = "Vérification du compte en cours : réessaie dans un instant.",
	age = "Les échanges demandent un compte Roblox de %d jours au moins.",
	otherAge = "Ce joueur ne peut pas encore échanger (compte trop récent).",
	play = "Joue encore un peu avant d'échanger (%d min de jeu au total).",
	otherPlay = "Ce joueur ne peut pas encore échanger (pas assez de temps de jeu).",
	daily = "Limite atteinte : %d échanges par jour. Reviens demain !",
	otherDaily = "Ce joueur a atteint sa limite d'échanges du jour.",
	cooldown = "Patiente encore %d s avant un nouvel échange.",
	otherCooldown = "Ce joueur vient d'échanger : réessaie dans quelques secondes.",
	trading = "Tu as déjà un échange en cours.",
	otherTrading = "Ce joueur est déjà en train d'échanger.",
	requestCd = "Patiente un peu avant une nouvelle demande.",
	targetCd = "Ce joueur a déjà reçu ta demande : patiente un moment.",
	save = "Échange impossible ici : la sauvegarde de l'un de vous est désactivée.",
	noInvite = "Cette demande a expiré.",
	sent = "Demande d'échange envoyée à %s.",
	declined = "%s a refusé l'échange.",
	expired = "Ta demande d'échange à %s a expiré.",
	-- fin d'un échange ouvert
	cancel = "Échange annulé.",
	left = "L'autre joueur est parti : échange annulé, rien n'a bougé.",
	movedAway = "Vous vous êtes éloignés : échange annulé, rien n'a bougé.",
	idle = "Échange annulé (trop longtemps sans action).",
	busyStop = "Échange annulé : l'un de vous a commencé une autre activité (combat, vol, Château, éclosion).",
	invalid = "Offre refusée : un de ces objets ne peut pas être échangé.",
	changed = "Une offre a changé : vérifie puis confirme de nouveau.",
	space = "Pas assez de place dans une des deux bases.",
	coins = "Pas assez de pièces pour cette offre.",
	empty = "Ajoute au moins un pet ou un œuf.",
	wait = "Vérifie l'offre : confirmation possible dans %d s.",
	stale = "L'offre a changé : vérifie avant de confirmer.",
	done = "Échange réussi ! Reçu : %s.",
	doneNothing = "Échange réussi.",
}

-- Raisons pour lesquelles un emplacement ne peut pas être proposé (texte court, affiché en grisé dans l'inventaire).
Trade.WHY = {
	empty = "Vide",
	tier = "Trop rare pour l'échange",
	evolved = "Forme 2 : non échangeable",
	team = "Dans ton équipe de combat",
	follow = "Te suit : range-le d'abord",
	paidRandom = "Œuf payé au contenu aléatoire",
	hatching = "Éclot dans un instant",
	invalid = "Indisponible",
	policy = "Achat Robux : non échangeable",
	raven = "Un corbeau l'emporte : chasse-le d'abord",
}

local function isNum(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end
local function isInt(v)
	return isNum(v) and v % 1 == 0
end
Trade.isInt = isInt

---------------------------------------------------------------- Objets
-- Rareté d'un contenu d'emplacement (pet : rareté de l'espèce ; œuf : sa rareté) ; nil si inconnu.
function Trade.tierOf(Config, sl)
	if type(sl) ~= "table" then
		return nil
	end
	if sl.k == "p" then
		local def = Config.PETS and Config.PETS[sl.p]
		return def and def.tier or nil
	elseif sl.k == "e" then
		return isInt(sl.t) and sl.t or nil
	end
	return nil
end

-- Empreinte stable d'un contenu d'emplacement (tout champ qui compte) : une modification en place se voit.
function Trade.fingerprint(sl)
	if type(sl) ~= "table" then
		return "-"
	end
	if sl.k == "p" then
		return table.concat({ "p", tostring(sl.p), tostring(sl.s), tostring(sl.m), tostring(sl.x or 0), tostring(sl.f or 1), tostring(sl.o or "") }, ":")
	elseif sl.k == "e" then
		return table.concat({ "e", tostring(sl.t), tostring(sl.ends), tostring(sl.fx or ""), tostring(sl.og or ""), tostring(sl.nst or ""), tostring(sl.rv or "") }, ":")
	end
	return "?"
end

-- Copie NEUVE d'un contenu (champs en liste blanche) : c'est elle qui arrive chez l'autre joueur.
function Trade.copyItem(sl)
	if type(sl) ~= "table" then
		return nil
	end
	if sl.k == "p" then
		return { k = "p", p = sl.p, s = sl.s, m = sl.m, x = sl.x, o = sl.o, ov = sl.ov }
	elseif sl.k == "e" then
		return { k = "e", t = sl.t, ends = sl.ends, shield = sl.shield, rv = sl.rv, rvAt = sl.rvAt, og = sl.og, nst = sl.nst, fx = sl.fx }
	end
	return nil
end

-- Ensembles des emplacements de l'équipe de combat et des suiveurs d'un profil.
function Trade.locks(d)
	local team, equip = {}, {}
	if type(d) == "table" then
		if type(d.battle) == "table" and type(d.battle.team) == "table" then
			for _, i in ipairs(d.battle.team) do
				team[i] = true
			end
		end
		if type(d.equip) == "table" then
			for _, i in ipairs(d.equip) do
				equip[i] = true
			end
		end
	end
	return team, equip
end

-- L'emplacement i (contenu sl) peut-il être proposé ? ctx = { team, equip, raven, now = os.time(), paidOk = true|false }. Retourne ok, code (Trade.WHY).
-- Audit 2 (B3) : ctx.raven = { [emplacement] = vol } des corbeaux en vol vers cet œuf (bySlot de Main) : refusé, sinon la victime l'échangeait
-- pendant le vol (le vol réussi ou annulé lirait alors un emplacement qui a changé de main).
function Trade.eligible(Config, sl, i, ctx)
	local C = Trade.CONFIG
	ctx = type(ctx) == "table" and ctx or {}
	if type(sl) ~= "table" then
		return false, "empty"
	end
	local tier = Trade.tierOf(Config, sl)
	if not tier then
		return false, "invalid"
	end
	if tier > C.maxTier then
		return false, "tier"
	end
	if type(ctx.raven) == "table" and ctx.raven[i] ~= nil then
		return false, "raven"
	end
	if sl.k == "p" then
		if sl.f == 2 then
			return false, "evolved"
		end
		if ctx.team and ctx.team[i] then
			return false, "team"
		end
		if ctx.equip and ctx.equip[i] then
			return false, "follow"
		end
		return true, nil
	end
	-- œuf
	if sl.og == "r" and not isInt(sl.fx) then
		return false, "paidRandom" -- acheté en Robux sans créature garantie : contenu aléatoire payé, jamais échangé
	end
	if sl.og == "r" and ctx.paidOk == false then
		return false, "policy"
	end
	if not isNum(sl.ends) or (isNum(ctx.now) and sl.ends - ctx.now < C.minEggSeconds) then
		return false, "hatching"
	end
	return true, nil
end

-- Description affichable d'un contenu (envoyée au client) : { k, p, s, m, x, tier } ou { k, t, fx, left, tier }.
function Trade.describe(Config, sl, now)
	if type(sl) ~= "table" then
		return nil
	end
	local tier = Trade.tierOf(Config, sl)
	if sl.k == "p" then
		return { k = "p", p = sl.p, s = sl.s, m = sl.m, x = sl.x or 0, tier = tier }
	elseif sl.k == "e" then
		return { k = "e", t = sl.t, fx = isInt(sl.fx) and sl.fx or nil, left = isNum(sl.ends) and isNum(now) and math.max(0, math.floor(sl.ends - now)) or 0, tier = tier }
	end
	return nil
end

-- Titre lisible d'une description (client) : « Lion Doré Géant » ou « Œuf Rare (Lion garanti) ».
function Trade.itemTitle(Config, it)
	if type(it) ~= "table" then
		return "?"
	end
	if it.k == "p" and Config.PETS and Config.PETS[it.p] then
		local ok, name = pcall(Config.petName, it.p, it.s, it.m)
		return ok and name or Config.PETS[it.p].name
	elseif it.k == "e" then
		local tn = Config.TIERS and Config.TIERS[it.t] and Config.TIERS[it.t].name or "?"
		local fx = it.fx and Config.PETS and Config.PETS[it.fx]
		return "Œuf " .. tn .. (fx and (" (" .. fx.name .. " garanti)") or "")
	end
	return "?"
end

---------------------------------------------------------------- Compteurs du profil (d.trade)
-- { day = jour UTC, n = échanges conclus ce jour, last = os.time() du dernier échange conclu }. Absent ou corrompu = neuf. Idempotent.
function Trade.sanitize(v)
	local out = { day = 0, n = 0, last = 0 }
	if type(v) == "table" then
		if isNum(v.day) and v.day >= 0 then
			out.day = math.min(1e6, math.floor(v.day))
		end
		if isNum(v.n) and v.n >= 0 then
			out.n = math.min(1000, math.floor(v.n))
		end
		if isNum(v.last) and v.last >= 0 then
			out.last = math.min(4e9, math.floor(v.last))
		end
	end
	return out
end

-- Échanges conclus aujourd'hui (sans modifier l'état).
function Trade.todayCount(st, now)
	if type(st) ~= "table" or not isNum(now) then
		return 0
	end
	if st.day ~= math.floor(now / 86400) then
		return 0
	end
	return st.n or 0
end

-- Enregistre un échange conclu (jour UTC, compteur, horodatage).
function Trade.markDone(st, now)
	local day = math.floor(now / 86400)
	if st.day ~= day then
		st.day, st.n = day, 0
	end
	st.n = st.n + 1
	st.last = math.floor(now)
end

---------------------------------------------------------------- Conditions de départ
-- who = { accountAge, playMinutes, policy = true|false|nil, busy = code|nil, st = d.trade, noSave, trading } ; renvoie nil (permis) ou un code et un nombre éventuel.
function Trade.personCheck(who, now)
	local C = Trade.CONFIG
	if C.enabled ~= true then
		return "disabled"
	end
	if type(who) ~= "table" then
		return "gone"
	end
	if who.busy then
		return "busy"
	end
	if who.policy == nil then
		return "pending"
	end
	if who.policy ~= true then
		return "policy"
	end
	if not isNum(who.accountAge) or who.accountAge < C.minAccountAgeDays then
		return "age", C.minAccountAgeDays
	end
	if not isNum(who.playMinutes) or who.playMinutes < C.minPlayMinutes then
		return "play", C.minPlayMinutes
	end
	if Trade.todayCount(who.st, now) >= C.dailyMax then
		return "daily", C.dailyMax
	end
	local last = type(who.st) == "table" and who.st.last or 0
	if isNum(last) and now - last < C.cooldown then
		return "cooldown", math.ceil(C.cooldown - (now - last))
	end
	return nil
end

-- Les deux côtés : contrôle de chacun, puis de la paire (distance, sauvegarde). Retourne nil ou (code, nombre) ; les codes de l'autre côté sont préfixés « other ».
function Trade.pairCheck(a, b, dist, now)
	local C = Trade.CONFIG
	if type(a) ~= "table" or type(b) ~= "table" then
		return "gone"
	end
	if a.uid ~= nil and a.uid == b.uid then
		return "self"
	end
	local code, n = Trade.personCheck(a, now)
	if code then
		return code, n
	end
	local codeB = Trade.personCheck(b, now)
	if codeB then
		if codeB == "disabled" or codeB == "gone" or codeB == "pending" then
			return codeB
		end
		return "other" .. string.upper(string.sub(codeB, 1, 1)) .. string.sub(codeB, 2)
	end
	if (a.noSave == true) ~= (b.noSave == true) then
		return "save"
	end
	if not isNum(dist) or dist > C.range then
		return "far", C.range
	end
	return nil
end

-- Texte d'un code (avec son nombre éventuel ou un nom).
function Trade.message(code, n)
	local m = Trade.MSG[code] or Trade.MSG.cancel
	if n ~= nil and string.find(m, "%%") then
		local ok, s = pcall(string.format, m, n)
		if ok then
			return s
		end
	end
	return (string.gsub(m, " ?%(?%%[ds]%)?", ""))
end

---------------------------------------------------------------- Anti-rafale (seau à jetons)
function Trade.take(b, now)
	local cfg = Trade.CONFIG.bucket
	if type(b) ~= "table" or not isNum(now) then
		return false
	end
	if not isNum(b.tokens) then
		b.tokens, b.at = cfg.cap, now
	end
	b.tokens = math.min(cfg.cap, b.tokens + math.max(0, now - (b.at or now)) * cfg.rate)
	b.at = now
	if b.tokens < 1 then
		return false
	end
	b.tokens = b.tokens - 1
	return true
end

---------------------------------------------------------------- Échange (machine à états)
local function newSide(uid)
	return { uid = uid, items = {}, refs = {}, fps = {}, coins = 0, ok = false }
end
function Trade.new(id, uidA, uidB, now)
	return { id = id, ver = 1, state = "open", changedAt = now, lastAct = now, side = { newSide(uidA), newSide(uidB) } }
end
function Trade.sideOf(t, uid)
	if type(t) ~= "table" then
		return nil
	end
	if t.side[1].uid == uid then
		return 1
	elseif t.side[2].uid == uid then
		return 2
	end
	return nil
end

local function bump(t, now)
	t.ver = t.ver + 1
	t.changedAt = now
	t.side[1].ok, t.side[2].ok = false, false
end

-- Nouvelle offre COMPLÈTE du côté k (liste d'emplacements + pièces) contre le profil d du joueur. ctx = contexte d'éligibilité (Trade.eligible).
-- Retourne ok, code ; « same » = rien n'a changé (les confirmations restent).
function Trade.setOffer(Config, t, k, d, list, coins, ctx, cap, now)
	local C = Trade.CONFIG
	if type(t) ~= "table" or t.state ~= "open" or (k ~= 1 and k ~= 2) or type(d) ~= "table" or type(d.slots) ~= "table" then
		return false, "cancel"
	end
	if type(list) ~= "table" then
		return false, "invalid"
	end
	coins = coins == nil and 0 or coins
	if not isInt(coins) or coins < 0 or coins > C.maxCoins then
		return false, "coins"
	end
	if coins > (isNum(d.coins) and d.coins or 0) then
		return false, "coins"
	end
	local items, seen, n = {}, {}, 0
	for key, i in pairs(list) do
		n = n + 1
		if not isInt(key) or n > C.maxItems or not isInt(i) or i < 1 or i > (cap or 20) or seen[i] then
			return false, "invalid"
		end
		seen[i] = true
		local ok = Trade.eligible(Config, d.slots[i], i, ctx)
		if not ok then
			return false, "invalid"
		end
		items[#items + 1] = i
	end
	table.sort(items)
	local sd = t.side[k]
	local same = sd.coins == coins and #sd.items == #items
	if same then
		for j, i in ipairs(items) do
			if sd.items[j] ~= i or sd.refs[i] ~= d.slots[i] or sd.fps[i] ~= Trade.fingerprint(d.slots[i]) then
				same = false
			end
		end
	end
	t.lastAct = now
	if same then
		return true, "same"
	end
	sd.items, sd.refs, sd.fps, sd.coins = items, {}, {}, coins
	for _, i in ipairs(items) do
		sd.refs[i] = d.slots[i]
		sd.fps[i] = Trade.fingerprint(d.slots[i])
	end
	bump(t, now)
	return true, nil
end

-- Retire de chaque offre les emplacements dont le contenu a changé (vendu, volé, éclos, évolué...) ou n'est plus autorisé, et les pièces devenues
-- insuffisantes. Un retrait = nouvelle version (confirmations annulées). Retourne true si quelque chose a changé.
function Trade.revalidate(Config, t, dA, dB, ctxA, ctxB, now)
	if type(t) ~= "table" or t.state ~= "open" then
		return false
	end
	local D, X = { dA, dB }, { ctxA, ctxB }
	local changed = false
	for k = 1, 2 do
		local sd, d = t.side[k], D[k]
		local keep = {}
		for _, i in ipairs(sd.items) do
			local sl = d and d.slots and d.slots[i]
			if sl ~= nil and sl == sd.refs[i] and Trade.fingerprint(sl) == sd.fps[i] and Trade.eligible(Config, sl, i, X[k]) then
				keep[#keep + 1] = i
			else
				sd.refs[i], sd.fps[i] = nil, nil
				changed = true
			end
		end
		sd.items = keep
		if sd.coins > 0 and (not d or not isNum(d.coins) or d.coins < sd.coins) then
			sd.coins = 0
			changed = true
		end
	end
	if changed then
		bump(t, now)
	end
	return changed
end

-- Confirmation du côté k pour la version ver. Retourne ok, code, lesDeux.
function Trade.confirm(t, k, ver, now)
	local C = Trade.CONFIG
	if type(t) ~= "table" or t.state ~= "open" or (k ~= 1 and k ~= 2) then
		return false, "cancel"
	end
	t.lastAct = now
	if ver ~= t.ver then
		return false, "stale"
	end
	if #t.side[1].items + #t.side[2].items < 1 then
		return false, "empty"
	end
	local left = C.confirmDelay - (now - t.changedAt)
	if left > 0 then
		return false, "wait", math.ceil(left)
	end
	t.side[k].ok = true
	return true, nil, t.side[1].ok and t.side[2].ok
end

function Trade.unconfirm(t, k, now)
	if type(t) ~= "table" or t.state ~= "open" or (k ~= 1 and k ~= 2) then
		return false
	end
	t.lastAct = now
	t.side[k].ok = false
	return true
end

-- Emplacements libres d'une base de capacité cap une fois les emplacements `leaving` vidés (ordre croissant).
local function freeAfter(d, cap, leaving)
	local out, gone = {}, {}
	for _, i in ipairs(leaving) do
		gone[i] = true
	end
	for i = 1, cap do
		if not d.slots[i] or gone[i] then
			out[#out + 1] = i
		end
	end
	return out
end

-- Plan de l'échange (AUCUNE écriture) : revérifie tout contre les deux profils vivants. Retourne plan ou nil, code.
-- plan = { give = { {i...}, {i...} }, put = { {j...}, {j...} } (emplacements d'arrivée chez chacun), coins = { cA, cB } }
function Trade.plan(Config, t, dA, dB, capA, capB, ctxA, ctxB)
	if type(t) ~= "table" or t.state ~= "open" then
		return nil, "cancel"
	end
	local D, X, CAP = { dA, dB }, { ctxA, ctxB }, { capA, capB }
	if not t.side[1].ok or not t.side[2].ok then
		return nil, "changed"
	end
	if #t.side[1].items + #t.side[2].items < 1 then
		return nil, "empty"
	end
	for k = 1, 2 do
		local sd, d = t.side[k], D[k]
		if type(d) ~= "table" or type(d.slots) ~= "table" or not isInt(CAP[k]) then
			return nil, "cancel"
		end
		for _, i in ipairs(sd.items) do
			local sl = d.slots[i]
			if sl == nil or sl == false or sl ~= sd.refs[i] or Trade.fingerprint(sl) ~= sd.fps[i] or i > CAP[k] or not Trade.eligible(Config, sl, i, X[k]) then
				return nil, "changed"
			end
		end
		if not isInt(sd.coins) or sd.coins < 0 or sd.coins > Trade.CONFIG.maxCoins or not isNum(d.coins) or d.coins < sd.coins then
			return nil, "coins"
		end
	end
	local plan = { give = { t.side[1].items, t.side[2].items }, put = { {}, {} }, coins = { t.side[1].coins, t.side[2].coins } }
	for k = 1, 2 do
		local free = freeAfter(D[k], CAP[k], plan.give[k])
		local incoming = #plan.give[3 - k]
		if #free < incoming then
			return nil, "space"
		end
		for j = 1, incoming do
			plan.put[k][j] = free[j]
		end
	end
	return plan, nil
end

-- Applique un plan (opérations de table uniquement : rien ne peut échouer à mi-chemin). Retire d'abord TOUT ce qui part des deux côtés, puis pose les copies.
-- Retourne { got = { {descriptions reçues par A}, {par B} }, changed = { {indices touchés chez A}, {chez B} } }.
function Trade.apply(Config, plan, dA, dB, now)
	local D = { dA, dB }
	local moving = { {}, {} }
	local changed = { {}, {} }
	for k = 1, 2 do
		for _, i in ipairs(plan.give[k]) do
			moving[k][#moving[k] + 1] = Trade.copyItem(D[k].slots[i])
			D[k].slots[i] = false
			changed[k][#changed[k] + 1] = i
		end
	end
	local got = { {}, {} }
	for k = 1, 2 do
		local from = moving[3 - k]
		for j, item in ipairs(from) do
			local dst = plan.put[k][j]
			D[k].slots[dst] = item
			changed[k][#changed[k] + 1] = dst
			got[k][#got[k] + 1] = Trade.describe(Config, item, now)
		end
	end
	local cA, cB = plan.coins[1], plan.coins[2]
	dA.coins = dA.coins - cA + cB
	dB.coins = dB.coins - cB + cA
	return { got = got, changed = changed }
end

-- Résumé texte d'une liste de descriptions (« Lion Doré, Œuf Rare »), pièces comprises.
function Trade.summary(Config, list, coins)
	local parts = {}
	for _, it in ipairs(list or {}) do
		parts[#parts + 1] = Trade.itemTitle(Config, it)
	end
	if isNum(coins) and coins > 0 then
		parts[#parts + 1] = tostring(math.floor(coins)) .. " pièces"
	end
	return table.concat(parts, ", ")
end

---------------------------------------------------------------- Vues pour le client
-- Vue du côté k : { id, ver, me = { items, coins, ok }, them = { items, coins, ok, name }, wait, inv = { { i, item, ok, why, offered } } }.
function Trade.view(Config, t, k, dSelf, dOther, ctxSelf, cap, now, otherName)
	local C = Trade.CONFIG
	local function sideView(sd, d)
		local items = {}
		for _, i in ipairs(sd.items) do
			items[#items + 1] = Trade.describe(Config, d and d.slots and d.slots[i], now)
		end
		return { items = items, coins = sd.coins, ok = sd.ok == true }
	end
	local me, them = t.side[k], t.side[3 - k]
	local v = { id = t.id, ver = t.ver, me = sideView(me, dSelf), them = sideView(them, dOther), wait = math.max(0, math.ceil(C.confirmDelay - (now - t.changedAt))), inv = {}, maxItems = C.maxItems, maxCoins = math.min(C.maxCoins, math.floor(isNum(dSelf and dSelf.coins) and dSelf.coins or 0)) }
	v.them.name = otherName
	local offered = {}
	for _, i in ipairs(me.items) do
		offered[i] = true
	end
	for i = 1, cap or 0 do
		local sl = dSelf and dSelf.slots and dSelf.slots[i]
		if sl then
			local ok, why = Trade.eligible(Config, sl, i, ctxSelf)
			v.inv[#v.inv + 1] = { i = i, item = Trade.describe(Config, sl, now), ok = ok, why = why, offered = offered[i] == true }
		end
	end
	return v
end

-- Bouton principal du client : libellé et activité selon la vue reçue et le temps écoulé depuis sa réception.
function Trade.confirmLabel(v, elapsed)
	if type(v) ~= "table" then
		return "Confirmer", false
	end
	if v.me and v.me.ok then
		return v.them and v.them.ok and "Échange en cours..." or "En attente de l'autre", false
	end
	if #(v.me and v.me.items or {}) + #(v.them and v.them.items or {}) < 1 then
		return "Ajoute un objet", false
	end
	local left = math.ceil((v.wait or 0) - (isNum(elapsed) and elapsed or 0))
	if left > 0 then
		return "Vérifie l'offre (" .. left .. " s)", false
	end
	return "Confirmer", true
end

return Trade
