--!nocheck
-- LOT 23 : tests des ACTIVITÉS SECONDAIRES (carte au trésor, boss collectif, couveuse de base, panneau « Activités »).
-- 1) règles pures (ActivitiesRules / ActivitiesData) : positions sûres (MapGeo), formats, profil (assainissement, jour UTC), carte au trésor, boss, couveuse ;
-- 2) rythme : effet des accélérateurs plafonnés sur le rythme du lot 9/16 (Economy.lua, canal facultatif activityMinutesAt) ;
-- 3) bout en bout dans le VRAI Main.server.lua + Data.lua (runtime factice) : remise de carte, fouille, plafond du jour, plusieurs joueurs, boss (dégâts,
--    fin, récompenses, délai, distance), couveuse, reprise après reconnexion, migration du profil.
-- Forme : `return function(env) ... end`, env = { check, suite, luau, fs, newRuntime }. Style : pas de `+=`, pas de `continue`, état dans une table.
-- Ne remplace pas un playtest Roblox Studio (aucun rendu, aucune physique).
return function(env)
	local check, suite, fs, luau, newRuntime = env.check, env.suite, env.fs, env.luau, env.newRuntime
	local T = {}
	local function load(path, name, environment)
		return luau.load(fs.readFile(path), { debugName = name, environment = environment })()
	end
	local color = { fromRGB = function(r, g, b)
		return { R = r / 255, G = g / 255, B = b / 255 }
	end }
	local Config = load("roblox/src/ReplicatedStorage/Config.lua", "Config", { Color3 = color })
	local Bestiary = load("roblox/src/ReplicatedStorage/Bestiary.lua", "Bestiary", { Color3 = color })
	if #Bestiary.PETS >= #Config.PETS then
		Config.PETS = Bestiary.PETS
	end
	local D = load("roblox/src/ReplicatedStorage/ActivitiesData.lua", "ActivitiesData")
	local R = load("roblox/src/ReplicatedStorage/ActivitiesRules.lua", "ActivitiesRules")
	local MG = load("roblox/src/ReplicatedStorage/MapGeo.lua", "MapGeo")
	local G = MG.new(Config)
	local UI = load("roblox/src/StarterPlayerScripts/ActivitiesUi.lua", "ActivitiesUi")

	---------------------------------------------------------------- 1. Positions sûres
	suite("Lot 23 : positions fixes et sûres (cachettes des cartes au trésor, boss, couveuses)")
	T.bad, T.ids, T.minTerr = {}, {}, math.huge
	for i, sp in ipairs(D.MAP.spots) do
		local b = G.blocked(sp.x, sp.z, 3)
		local ok = G.reachable(sp.x, sp.z)
		if b ~= nil or not ok or G.enclosed(sp.x, sp.z) then
			T.bad[#T.bad + 1] = sp.id .. ":" .. tostring(b)
		end
		for _, t in ipairs(G.terrs) do
			T.minTerr = math.min(T.minTerr, MG.dist(sp.x, sp.z, t.x, t.z) - t.r)
		end
		T.ids[sp.id] = (T.ids[sp.id] or 0) + 1
		check("Cachette " .. sp.id .. " : nom lisible", type(sp.name) == "string" and #sp.name > 3 and i <= 12)
	end
	check("12 cachettes de trésor libres (eau, place, arène, château, domaines, chemins, bases, secrets, plumes), accessibles à pied" .. (#T.bad == 0 and "" or " : " .. table.concat(T.bad, ", ")), #D.MAP.spots == 12 and #T.bad == 0)
	check("Aucune cachette à moins de 18 studs d'un domaine gardé (min " .. math.floor(T.minTerr) .. ")", T.minTerr >= 18)
	T.perm = {}
	for _, k in ipairs(D.MAP.order) do
		T.perm[k] = (T.perm[k] or 0) + 1
	end
	T.permOk = #D.MAP.order == #D.MAP.spots
	for k = 1, #D.MAP.spots do
		T.permOk = T.permOk and T.perm[k] == 1
	end
	check("Ordre des cartes : permutation des 12 cachettes", T.permOk)
	T.minPair = math.huge
	for a = 1, #D.MAP.spots do
		for b = a + 1, #D.MAP.spots do
			T.minPair = math.min(T.minPair, MG.dist(D.MAP.spots[a].x, D.MAP.spots[a].z, D.MAP.spots[b].x, D.MAP.spots[b].z))
		end
	end
	check("Cachettes réparties : au moins 40 studs entre deux (min " .. math.floor(T.minPair) .. ")", T.minPair >= 40)
	check("Boss : clairière libre sur un rayon de 12 studs, accessible", G.blocked(D.BOSS.x, D.BOSS.z, 12) == nil and G.reachable(D.BOSS.x, D.BOSS.z))
	T.incBad = {}
	for i = 1, #G.bases do
		local x, z = R.incubatorPos(D, G, i)
		local b = G.blocked(x, z, 2)
		if b ~= nil or not G.reachable(x, z) then
			T.incBad[#T.incBad + 1] = i .. ":" .. tostring(b)
		end
		if G.distToBase(i, x, z) < 6 then
			T.incBad[#T.incBad + 1] = i .. ":dans la base"
		end
	end
	check("Couveuses : une par base, hors de l'emprise maximale (72 x 72), hors chemin et eau" .. (#T.incBad == 0 and "" or " : " .. table.concat(T.incBad, ", ")), #T.incBad == 0)

	---------------------------------------------------------------- 2. Formats et profil
	suite("Lot 23 : formats, profil d.act (assainissement, jour UTC)")
	check("fmtInt : montant exact avec séparateur (12 345, 1 000 000, 999, 0)", R.fmtInt(12345) == "12 345" and R.fmtInt(1000000) == "1 000 000" and R.fmtInt(999) == "999" and R.fmtInt(0) == "0" and R.fmtInt(0 / 0) == "0" and R.fmtInt(1234.9) == "1 234")
	check("countdown : h / min / s / maintenant", R.countdown(3725) == "1 h 02" and R.countdown(247) == "4 min 07 s" and R.countdown(12) == "12 s" and R.countdown(0) == "maintenant" and R.countdown(nil) == "maintenant")
	T.now = 1797010200 -- vendredi 11/12/2026 17:30 UTC
	T.a = R.sanitize(Config, D, nil, T.now)
	check("Profil absent = valeurs neuves (jour UTC, compteurs à 0, aucune carte, couveuse vide)", T.a.day == R.day(T.now) and T.a.mp == 0 and T.a.bo == 0 and T.a.cv == 0 and T.a.inc == nil and T.a.map == nil and T.a.mapN == 0)
	T.a = R.sanitize(Config, D, { day = R.day(T.now), mp = 99, bo = -3, cv = "x", inc = { t = 4, ends = T.now + 30, fx = 1, og = "g", nst = true, rv = true } }, T.now)
	check("Compteurs bornés (mp <= plafond, négatif -> 0, chaîne -> 0), œuf couvé gardé, fx d'une autre rareté retiré, rv = true conservé", T.a.mp == D.MAP.perDay and T.a.bo == 0 and T.a.cv == 0 and T.a.inc and T.a.inc.t == 4 and T.a.inc.fx == nil and T.a.inc.og == "g" and T.a.inc.nst == true and T.a.inc.rv == true)
	T.fx4 = nil
	for i, p in ipairs(Config.PETS) do
		if p.tier == 4 and not T.fx4 then
			T.fx4 = i
		end
	end
	T.b = R.sanitize(Config, D, { day = R.day(T.now) - 1, mp = 3, bo = 2, cv = 1, inc = { t = 4, ends = T.now + 30, fx = T.fx4 }, map = { n = 2, s = 7, cx = 10, cz = 20, c = 5000, at = T.now - 100 }, mapAt = T.now - 100, mapN = 2 }, T.now)
	check("Autre jour : compteurs remis à zéro, œuf couvé (créature garantie) et carte active conservés", T.b.mp == 0 and T.b.bo == 0 and T.b.cv == 0 and T.b.inc and T.b.inc.fx == T.fx4 and T.b.map and T.b.map.c == 5000 and T.b.map.s == 7 and T.b.mapN == 2)
	T.c = R.sanitize(Config, D, T.b, T.now)
	check("Idempotent : relire un profil assaini ne change rien", T.c.day == T.b.day and T.c.mp == T.b.mp and T.c.inc.t == T.b.inc.t and T.c.inc.ends == T.b.inc.ends and T.c.inc.fx == T.b.inc.fx and T.c.map.c == T.b.map.c and T.c.map.cx == T.b.map.cx and T.c.mapAt == T.b.mapAt)
	check("Corrompu : inc avec rareté hors bornes ou fin absente -> retiré ; inc.ends borné à +1 jour", R.sanitize(Config, D, { inc = { t = 99, ends = 5 } }, T.now).inc == nil and R.sanitize(Config, D, { inc = { t = 2 } }, T.now).inc == nil
		and R.sanitize(Config, D, { inc = { t = 2, ends = T.now + 1e9 } }, T.now).inc.ends == T.now + 86400 and R.sanitize(Config, D, "corrompu", T.now).mp == 0)
	check("Corrompu : carte à emplacement inconnu, montant non numérique ou position aberrante -> retirée ; montant borné au plafond ; mapAt futur ramené à maintenant",
		R.sanitize(Config, D, { map = { n = 1, s = 99, cx = 0, cz = 0, c = 10 } }, T.now).map == nil and R.sanitize(Config, D, { map = { n = 1, s = 1, cx = 0, cz = 0, c = "x" } }, T.now).map == nil
		and R.sanitize(Config, D, { map = { n = 1, s = 1, cx = 1e6, cz = 0, c = 10 } }, T.now).map == nil and R.sanitize(Config, D, { map = { n = 1, s = 1, cx = 0, cz = 0, c = 1e300 } }, T.now).map.c == D.MAP.cap
		and R.sanitize(Config, D, { mapAt = T.now + 1e6 }, T.now).mapAt == T.now)
	check("Ancien profil (compteur de coffres « ch ») : champ abandonné, rien d'autre perdu", R.sanitize(Config, D, { day = R.day(T.now), ch = 4, bo = 1 }, T.now).ch == nil and R.sanitize(Config, D, { day = R.day(T.now), ch = 4, bo = 1 }, T.now).bo == 1)
	T.r = { day = R.day(T.now), mp = 3, bo = 2, cv = 3, inc = { t = 1, ends = 1 }, map = { n = 1 } }
	check("roll : même jour = rien ; jour suivant = compteurs à 0, œuf et carte gardés", R.roll(T.r, T.now + 60) == false and T.r.mp == 3 and R.roll(T.r, T.now + 86400) == true and T.r.mp == 0 and T.r.bo == 0 and T.r.cv == 0 and T.r.inc ~= nil and T.r.map ~= nil)

	---------------------------------------------------------------- 3. Carte au trésor
	suite("Lot 23 : carte au trésor (montant fixe et exact, aucun tirage, 1 active, 1 par heure, plafond du jour)")
	check("Cachette de la n-ième carte : ordre fixe, cycle de 12", R.mapSpot(D, 1) == D.MAP.order[1] and R.mapSpot(D, 2) == D.MAP.order[2] and R.mapSpot(D, 13) == D.MAP.order[1] and R.mapSpot(D, 0) == D.MAP.order[1])
	T.zoneOk = true
	for n = 1, 40 do
		local sIdx = R.mapSpot(D, n)
		local cx, cz = R.mapZone(D, n, sIdx)
		local sp = D.MAP.spots[sIdx]
		local d = MG.dist(cx, cz, sp.x, sp.z)
		if d > D.MAP.zoneOffset + 0.01 or d + D.MAP.range > D.MAP.zoneR or d < 0.4 * D.MAP.zoneOffset then
			T.zoneOk = false
		end
	end
	check("Zone dorée : décalée de la cachette (pas de centre = trésor), mais trésor et rayon de fouille toujours dans la zone (40 cartes)", T.zoneOk and select(1, R.mapZone(D, 5, 3)) == select(1, R.mapZone(D, 5, 3)))
	check("Montant = " .. D.MAP.minutes .. " min de revenu (100/s -> 24 000), plancher " .. D.MAP.floor .. ", plafond dur ; revenu absent -> plancher",
		D.MAP.minutes == 4 and R.mapReward(D, 100) == 24000 and R.mapReward(D, 0.1) == D.MAP.floor and R.mapReward(D, nil) == D.MAP.floor and R.mapReward(D, 1e300) == D.MAP.cap and R.mapReward(D, 0 / 0) == D.MAP.floor)
	check("Récompense dans la cible 3 à 6 min de revenu", D.MAP.minutes >= 3 and D.MAP.minutes <= 6)
	T.a = R.sanitize(Config, D, nil, T.now)
	check("canGetMap : profil neuf -> oui", R.canGetMap(D, T.a, T.now) == true)
	T.m = R.newMap(D, T.a, T.now, 100)
	check("newMap : carte n°1 sur order[1], 24 000 pièces FIGÉES, compteur 1, heure de remise notée", T.m.n == 1 and T.m.s == D.MAP.order[1] and T.m.c == 24000 and T.a.map == T.m and T.a.mp == 1 and T.a.mapAt == T.now and T.a.mapN == 1)
	check("canGetMap : carte déjà active -> « active » (une seule à la fois)", select(2, R.canGetMap(D, T.a, T.now + 99999)) == "active")
	T.a.map = nil
	check("canGetMap : moins d'une heure après la remise -> « wait » ; après une heure -> oui", select(2, R.canGetMap(D, T.a, T.now + D.MAP.cooldown - 1)) == "wait" and R.canGetMap(D, T.a, T.now + D.MAP.cooldown) == true and D.MAP.cooldown == 3600)
	T.a.mp = D.MAP.perDay
	check("canGetMap : plafond du jour (" .. D.MAP.perDay .. ") -> « cap »", select(2, R.canGetMap(D, T.a, T.now + 99999)) == "cap")
	T.a = R.sanitize(Config, D, nil, T.now)
	R.newMap(D, T.a, T.now, 5)
	T.a.map = nil
	T.m2 = R.newMap(D, T.a, T.now + 3600, 5)
	check("2e carte : cachette suivante de l'ordre, montant recalculé à la remise (5/s -> 1 200)", T.m2.n == 2 and T.m2.s == D.MAP.order[2] and T.m2.c == 1200)
	check("Indice chaud / froid court (≤ 10 caractères)", R.mapHint(D, 5) == "Brûlant !" and R.mapHint(D, 30) == "Chaud" and R.mapHint(D, 60) == "Tiède" and R.mapHint(D, 100) == "Froid" and R.mapHint(D, 500) == "Glacé" and R.mapHint(D, nil) == "Glacé")
	check("canDig : aucune carte -> « none » ; trop loin -> « far » ; à portée -> oui", select(2, R.canDig(D, { map = nil }, 1)) == "none" and select(2, R.canDig(D, T.a, D.MAP.range + 0.5)) == "far" and R.canDig(D, T.a, D.MAP.range) == true and select(2, R.canDig(D, T.a, nil)) == "far")
	check("Texte exact : « 24 000 pièces »", R.rewardText({ coins = 24000 }) == "24 000 pièces" and R.rewardText({ egg = 3 }, function(t)
		return Config.TIERS[t].name
	end) == "1 œuf " .. Config.TIERS[3].name .. " garanti")
	check("Aucun reste des coffres temporisés (données et règles)", D.CHEST == nil and D.TREASURE_HOUR == nil and R.chestReward == nil and R.canOpen == nil and R.treasureHour == nil)

	---------------------------------------------------------------- 4. Boss
	suite("Lot 23 : boss collectif (planning UTC, PV partagés, coups, récompense proportionnelle fixe)")
	T.base = R.day(T.now) * 86400 + 17 * 3600 -- 17:00 UTC
	T.w1 = R.bossWindow(D, T.base + 15 * 60 + 10)
	T.w2 = R.bossWindow(D, T.base + 14 * 60 + 30)
	T.w3 = R.bossWindow(D, T.base + 5 * 60)
	T.w4 = R.bossWindow(D, T.base + 18 * 60)
	check("17:15:10 -> combat (début 17:15, fin 17:18) ; 17:14:30 -> annonce ; 17:05 -> attente ; 17:18 -> attente du suivant (17:45)",
		T.w1.phase == "fight" and T.w1.startsAt == T.base + 900 and T.w1.endsAt == T.base + 1080 and T.w2.phase == "warn" and T.w2.startsAt == T.base + 900
		and T.w3.phase == "idle" and T.w3.startsAt == T.base + 900 and T.w4.phase == "idle" and T.w4.startsAt == T.base + 2700)
	check("PV : 400 par joueur présent, bornés de 1 à 8 joueurs", R.bossHp(D, 1) == 400 and R.bossHp(D, 3) == 1200 and R.bossHp(D, 0) == 400 and R.bossHp(D, 20) == 3200)
	T.boss = { phase = "fight", hp = 100 }
	check("canHit : ok ; loin ; délai 2,5 s ; mort / occupé ; boss fini ou en annonce", R.canHit(D, T.boss, 10, 10, nil, {}) == true and select(2, R.canHit(D, T.boss, 40, 10, nil, {})) == "far"
		and select(2, R.canHit(D, T.boss, 10, 10, 9, {})) == "wait" and R.canHit(D, T.boss, 10, 12.5, 10, {}) == true and select(2, R.canHit(D, T.boss, 10, 10, nil, { dead = true })) == "busy"
		and select(2, R.canHit(D, { phase = "fight", hp = 0 }, 10, 10, nil, {})) == "closed" and select(2, R.canHit(D, { phase = "warn", hp = 100 }, 10, 10, nil, {})) == "closed")
	T.rw = R.bossReward(D, 400, 40, true, 100)
	T.rh = R.bossReward(D, 200, 20, true, 100)
	T.rf = R.bossReward(D, 400, 40, false, 100)
	T.rs = R.bossReward(D, 40, 4, true, 100)
	T.rx = R.bossReward(D, 4000, 400, true, 100)
	check("Récompense (revenu 100/s) : part pleine + victoire = (0,5 + 1,5) min = 12 000 (100/s) + XP ×2 (10 min) ; moitié = 7 500 ; échec = 6 000 sans XP ×2 ; < 5 coups = rien ; plafonnée",
		T.rw.coins == 12000 and T.rw.xp2 == D.BOSS.xp2 and T.rw.scrolls == nil and T.rh.coins == 7500 and T.rf.coins == 6000 and T.rf.xp2 == 0 and T.rs.eligible == false and T.rs.coins == 0 and T.rx.coins == 12000)
	T.sh, T.tot = R.shares({ [1] = { dmg = 30 }, [2] = { dmg = 10 }, [3] = { dmg = 60 } })
	check("Parts : somme = 1, proportionnelles aux dégâts", math.abs(T.sh[1] + T.sh[2] + T.sh[3] - 1) < 1e-9 and math.abs(T.sh[3] - 0.6) < 1e-9 and T.tot == 100)

	---------------------------------------------------------------- 5. Couveuse
	suite("Lot 23 : couveuse (œuf le plus long, temps réduit par un paramètre fixe, plafonds)")
	T.slots = { { k = "e", t = 3, ends = T.now + 30 }, { k = "p", p = 1 }, false, { k = "e", t = 5, ends = T.now + 450 } }
	T.pk, T.lf = R.incubatePick(T.slots, T.now, 4)
	check("Choix : l'œuf qui a le plus de temps restant (emplacement 4, 450 s) ; aucun œuf -> nil", T.pk == 4 and T.lf == 450 and R.incubatePick({ { k = "p" } }, T.now, 4) == nil)
	check("Temps : x 0,6 (100 -> 60), au plus 6 min gagnées (900 -> 540), jamais sous 5 s, jamais plus long", R.incubateLeft(D, 100) == 60 and R.incubateLeft(D, 900) == 540 and R.incubateLeft(D, 6) == 5 and R.incubateLeft(D, 3) == 3 and R.incubateLeft(D, 0) == 0)
	T.a = R.sanitize(Config, D, nil, T.now)
	check("canIncubate : ok ; déjà un œuf ; plafond ; aucun œuf ; loin", R.canIncubate(D, T.a, 4, 5) == true and select(2, R.canIncubate(D, { inc = {}, cv = 0 }, 4, 5)) == "busy"
		and select(2, R.canIncubate(D, { cv = D.INCUBATOR.perDay }, 4, 5)) == "cap" and select(2, R.canIncubate(D, T.a, nil, 5)) == "none" and select(2, R.canIncubate(D, T.a, 4, 50)) == "far")
	check("canCollect : vide ; pas prêt ; base pleine ; loin ; ok", select(2, R.canCollect({}, T.now, 1, 5, 12)) == "empty" and select(2, R.canCollect({ inc = { ends = T.now + 5 } }, T.now, 1, 5, 12)) == "notyet"
		and select(2, R.canCollect({ inc = { ends = T.now } }, T.now, nil, 5, 12)) == "full" and select(2, R.canCollect({ inc = { ends = T.now } }, T.now, 1, 50, 12)) == "far" and R.canCollect({ inc = { ends = T.now } }, T.now, 1, 5, 12) == true)
	-- Étiquette de la couveuse : texte calculé par le client (R.incText), le serveur n'écrit qu'au changement de R.incKey (même principe que EggTimer)
	check("incText : base libre, verrouillée (20 min de jeu), vide (« Vide : mets un œuf », refonte v3), compte à rebours, prêt ; entrées invalides -> nil, jamais d'erreur",
		R.incText("free", nil, nil, T.now) == "Base libre" and R.incText("locked", nil, nil, T.now) == "Se débloque en jouant" and R.incText("empty", nil, nil, T.now) == "Vide : mets un œuf" and R.incText("egg", "Rare", T.now + 247, T.now) == "Œuf Rare · 4 min 07 s"
		and R.incText("egg", "Rare", T.now, T.now) == "Prêt ! Récupère ton œuf" and R.incText("egg", "Rare", T.now - 5, T.now) == "Prêt ! Récupère ton œuf" and R.incText("egg", nil, T.now + 12, T.now) == "Œuf ? · 12 s"
		and R.incText("egg", "Rare", nil, T.now) == nil and R.incText("egg", "Rare", 0 / 0, T.now) == nil and R.incText("egg", "Rare", T.now + 5, "x") == nil and R.incText("autre", "Rare", T.now + 5, T.now) == nil and R.incText(nil) == nil
		and R.incKey("egg", 3, nil, T.now) == nil and R.incKey("egg", 3, T.now + 5, 0 / 0) == nil and R.incKey(nil) == nil and R.incKey("free") == "free" and R.incKey("empty") == "empty" and R.incKey("locked") == "locked")
	check("incText : heure du serveur fractionnaire (client) = texte de la seconde entière du serveur", R.incText("egg", "Rare", T.now + 100, T.now + 0.4) == R.incText("egg", "Rare", T.now + 100, T.now)
		and R.incText("egg", "Rare", T.now + 3725, T.now + 0.9) == "Œuf Rare · 1 h 02")
	T.iw, T.ik, T.iRun, T.iMax, T.iReady = 0, nil, 0, 0, false
	for t = 0, 3600 do -- œuf couvé 1 h (au-delà du maximum réel) : écritures serveur seconde par seconde
		local k = R.incKey("egg", 4, T.now + 3600, T.now + t)
		if k ~= T.ik then
			T.iw = T.iw + 1
			T.ik = k
			T.iMax = math.max(T.iMax, T.iRun)
			T.iRun = 0
			T.iReady = T.iReady or R.incText("egg", "Épique", T.now + 3600, T.now + t) == "Prêt ! Récupère ton œuf"
		else
			T.iRun = T.iRun + 1
		end
	end
	check("incKey : couvaison de 1 h = " .. T.iw .. " écritures serveur au plus 62 (au lieu de 3 600), dont le passage « prêt » ; jamais deux secondes de suite dans une minute",
		T.iw <= 62 and T.iw >= 60 and T.iReady and T.iMax >= 55)
	check("incKey : change avec l'état, la rareté et la fin de l'œuf (nouveau propriétaire de la base), pas avec l'heure dans la même minute",
		R.incKey("egg", 3, T.now + 130, T.now) == R.incKey("egg", 3, T.now + 130, T.now + 5) and R.incKey("egg", 3, T.now + 130, T.now) ~= R.incKey("egg", 4, T.now + 130, T.now)
		and R.incKey("egg", 3, T.now + 130, T.now) ~= R.incKey("egg", 3, T.now + 131, T.now) and R.incKey("egg", 3, T.now + 61, T.now) ~= R.incKey("egg", 3, T.now + 61, T.now + 1) and R.incKey("free") ~= R.incKey("empty"))
	check("incKey : à chaque changement de clé, le texte serveur écrit est celui que le client affiche à cette seconde (aucun saut visible)", (function()
		local pk = nil
		for t = 0, 700 do
			local k = R.incKey("egg", 2, T.now + 600, T.now + t)
			if k ~= pk then
				pk = k
				if R.incText("egg", "Rare", T.now + 600, T.now + t) ~= R.incText("egg", "Rare", T.now + 600, T.now + t + 0.5) then
					return false
				end
			end
		end
		return true
	end)())
	-- Refonte v3 (« Couveuse ? ») : vue de l'objet 3D (R.incView, pur) : état, jauge, pastille, lampe, texte de l'invite
	T.vE, T.vL, T.vF = R.incView(D, "empty", nil, T.now), R.incView(D, "locked", nil, T.now), R.incView(D, "free", nil, T.now)
	T.vB, T.vR = R.incView(D, "egg", T.now + 30, T.now, 120), R.incView(D, "egg", T.now, T.now, 120)
	check("incView : vide -> « " .. tostring(T.vE and T.vE.action) .. " », jauge à 0, sans pastille, lampe éteinte ; verrouillée / base libre : sans jauge",
		T.vE ~= nil and T.vE.phase == "empty" and T.vE.action == D.INCUBATOR.actPut and T.vE.action == "Mettre un œuf" and T.vE.frac == 0 and T.vE.badge == false and T.vE.heat == false
		and T.vL.phase == "locked" and T.vL.frac == nil and T.vL.badge == false and T.vF.phase == "free" and T.vF.frac == nil and T.vF.heat == false)
	check("incView : en cours (30 s restantes sur 120) -> jauge 0,75, lampe allumée, invite « " .. tostring(T.vB and T.vB.action) .. " » ; prête -> jauge pleine, pastille, « Récupérer »",
		T.vB ~= nil and T.vB.phase == "busy" and math.abs(T.vB.frac - 0.75) < 1e-9 and T.vB.heat == true and T.vB.badge == false and T.vB.action == D.INCUBATOR.actWait
		and T.vR ~= nil and T.vR.phase == "ready" and T.vR.frac == 1 and T.vR.badge == true and T.vR.action == "Récupérer")
	check("incView : jauge bornée [0, 1] (durée plus courte que le restant, heure fractionnaire), sans durée connue (ancien profil) -> pas de jauge ; entrées invalides -> nil",
		R.incView(D, "egg", T.now + 500, T.now, 100).frac == 0 and R.incView(D, "egg", T.now + 0.2, T.now, 100).frac <= 1 and R.incView(D, "egg", T.now + 50, T.now, nil).frac == nil
		and R.incView(D, "egg", T.now + 50, T.now, 0).frac == nil and R.incView(D, "egg", nil, T.now, 10) == nil and R.incView(D, "egg", 0 / 0, T.now, 10) == nil and R.incView(D, "autre", T.now, T.now, 10) == nil
		and R.incView(nil, "empty", nil, T.now).action == "Mettre un œuf")
	check("incView : la jauge ne recule jamais pendant une couvaison (pas de 1 s)", (function()
		local prev = -1
		for t = 0, 130 do
			local v = R.incView(D, "egg", T.now + 120, T.now + t, 120)
			local f = v.frac
			if f < prev - 1e-12 then
				return false
			end
			prev = f
		end
		return prev == 1
	end)())
	T.sa = R.sanitize(Config, D, { day = R.day(T.now), hlp = true, inc = { t = 2, ends = T.now + 40, dur = 90 } }, T.now)
	T.sb = R.sanitize(Config, D, { day = R.day(T.now), hlp = "oui", inc = { t = 2, ends = T.now + 40, dur = -5 } }, T.now)
	check("Profil : durée de couvaison (jauge) et aide déjà vue conservées ; valeurs corrompues -> absentes (aucune règle économique changée)",
		T.sa.hlp == true and T.sa.inc.dur == 90 and T.sb.hlp == nil and T.sb.inc.dur == 1 and D.INCUBATOR.factor == 0.6 and D.INCUBATOR.maxSave == 360 and D.INCUBATOR.perDay == 4)
	T.actSrv = fs.readFile("roblox/src/ServerScriptService/Activities.lua")
	T.actUi = fs.readFile("roblox/src/StarterPlayerScripts/ActivitiesUi.lua")
	check("Activities : plus de compte à rebours réécrit chaque seconde ; Text écrit seulement si R.incKey change ; ActivitiesUi le calcule (GetServerTimeNow)",
		not string.find(T.actSrv, "R.countdown(inc.ends - now)", 1, true) and string.find(T.actSrv, "if im.sub and key and im.key ~= key then", 1, true) ~= nil
		and string.find(T.actUi, "R.incText(state,", 1, true) ~= nil and string.find(T.actUi, "workspace:GetServerTimeNow()", 1, true) ~= nil)

	---------------------------------------------------------------- 6. Panneau (fonctions pures du client)
	suite("Lot 23 : panneau Activités (direction, clé de forme)")
	check("Direction : nord = -Z, est = +X, distance arrondie ; tout près sous 12 studs", UI.where(0, 0, 0, -100) == "à 100 pas au nord" and UI.where(0, 0, 50, 0) == "à 50 pas à l'est" and UI.where(0, 0, -30, 30) == "à 42 pas au sud-ouest" and UI.where(0, 0, 3, 3) == "tout près" and UI.where(nil, 0, 1, 1) == "")
	T.s1 = { map = { state = "ready", day = 0 }, boss = { phase = "idle", day = 0 }, inc = { state = "empty", day = 0 } }
	T.k1 = UI.shapeKey(T.s1)
	T.s1.map = { state = "active", day = 1, coins = 24000, hint = "Froid" }
	T.k2 = UI.shapeKey(T.s1)
	T.s1.map.hint = "Chaud"
	check("Clé de forme : change quand une carte est remise (reconstruction), stable quand seul l'indice chaud / froid bouge", T.k1 ~= T.k2 and UI.shapeKey(T.s1) == T.k2 and UI.shapeKey(nil) == "")

	---------------------------------------------------------------- 7. Rythme : accélérateurs plafonnés
	suite("Lot 23 : rythme (lot 9/16) avec les activités au pire cas des plafonds du jour")
	check("Plafond théorique (" .. R.maxCoinMinutesPerDay(D) .. " min) : au plus 22 min de revenu par jour en pièces (cartes 4 x 4 min + boss)", R.maxCoinMinutesPerDay(D) <= 22)
	T.Cfg = load("roblox/src/ReplicatedStorage/Config.lua", "Config", { Color3 = color })
	T.Rules = load("roblox/src/ServerScriptService/Rules.lua", "Rules").new(T.Cfg)
	T.Eco = load("roblox/tests/Economy.lua", "Economy")
	-- pire cas sur 6 h : dès le déblocage (20 min), une carte au trésor par heure (délai minimal, D.MAP.minutes de revenu chacune) et les 3 boss du jour
	-- toutes les 30 min avec la part pleine et la victoire (2 min) ; journée UTC supposée commencer avec le joueur. Config chargé comme dans tests/run.luau.
	T.gifts = {}
	T.u = D.UNLOCK.played -- rien avant le déblocage (20 min de jeu)
	for k = 0, D.MAP.perDay - 1 do
		local t = T.u + k * D.MAP.cooldown
		T.gifts[t] = (T.gifts[t] or 0) + D.MAP.minutes
	end
	for k = 0, D.BOSS.perDay - 1 do
		local t = 1500 + k * 1800 -- premier combat (:15 ou :45) après le déblocage, puis toutes les 30 min
		T.gifts[t] = (T.gifts[t] or 0) + D.BOSS.baseMin + D.BOSS.propMin
	end
	-- QUANTILES (comme les tests de rythme de tests/run.luau) : 20 graines au lieu du pire cas de 5. Rapport r = Légendaire avec activités / sans :
	-- MÉDIANE dans la bande stricte (avance < 25 %, jamais plus lente de 25 %), MIN et MAX dans la bande tolérée SERRE (x0,5 à x2) ; le Légendaire
	-- avec activités tient aussi la bande de rythme de run.luau (cible 2 h 30 à 3 h 30 depuis le début de partie ralenti du 2026-12-13 : médiane à ±25 %, extrêmes x0,5 à x2). Aucune valeur de Config.
	T.SEEDS = 20
	T.rows, T.ratios, T.boosted = {}, {}, {}
	for seed = 1, T.SEEDS do
		local base = T.Eco.simulate(T.Cfg, T.Rules, 360, { seed = seed, stream = false }) -- recalibrage sans tapis : jeu réel
		local boosted = T.Eco.simulate(T.Cfg, T.Rules, 360, { seed = seed, activityMinutesAt = T.gifts, stream = false })
		local lb, la = base.firstPetTier[5], boosted.firstPetTier[5]
		T.rows[#T.rows + 1] = string.format("%d : %s -> %s", seed, tostring(lb), tostring(la))
		T.ratios[seed] = (lb and la and lb > 0) and la / lb or nil -- jalon manquant (6 h) = nil, compté comme hors bande
		T.boosted[seed] = la
		T.gotGifts = boosted.activityGifts
	end
	local function quantiles(vals)
		local v, missing = {}, 0
		for k = 1, T.SEEDS do
			local x = vals[k]
			if x == nil then
				missing = missing + 1
				x = math.huge
			end
			v[k] = x
		end
		table.sort(v)
		local h = T.SEEDS // 2
		return { min = v[1], med = (T.SEEDS % 2 == 1) and v[h + 1] or (v[h] + v[h + 1]) / 2, max = v[T.SEEDS], missing = missing }
	end
	T.rq, T.bq = quantiles(T.ratios), quantiles(T.boosted)
	print("    rythme avec activités (Légendaire, s, sans -> avec) : " .. table.concat(T.rows, " ; "))
	check(string.format("Légendaire (%d graines) avec activités au pire cas des plafonds : rapport médian %.2f (avance < 25 %%), extrêmes %.2f à %.2f (bande x0,5 à x2)", T.SEEDS, T.rq.med, T.rq.min, T.rq.max == math.huge and -1 or T.rq.max),
		T.rq.missing == 0 and T.rq.med > 0.75 and T.rq.med <= 1.25 and T.rq.min >= 0.5 and T.rq.max <= 2)
	check(string.format("Légendaire avec activités (%d graines) dans la bande du Légendaire (45 min à 1 h 30, cible « vers 1 h » du 2026-12-14) : médiane %.0f s (±25 %%), extrêmes %.0f à %.0f s (x0,5 à x2)", T.SEEDS, T.bq.med, T.bq.min, T.bq.max == math.huge and -1 or T.bq.max),
		T.bq.missing == 0 and T.bq.med >= 0.75 * 2700 and T.bq.med <= 1.25 * 5400 and T.bq.min >= 0.5 * 2700 and T.bq.max <= 2 * 5400)

	---------------------------------------------------------------- 8. Bout en bout : vrai Main.server.lua + Data.lua
	suite("Lot 23 : bout en bout (vrai Main.server.lua + Data.lua) : carte au trésor, plafonds, plusieurs joueurs, boss, couveuse, reconnexion, migration")
	T.RT = newRuntime({ fs = fs, luau = luau, placeId = Config.Game.Places.game })
	if not T.RT then
		return
	end
	local RT = T.RT
	local main = RT.buildTree("roblox/src", false)
	RT.task.spawn(function()
		RT.runScript(main)
	end)
	RT.step(1)
	local Shared = RT.services.ReplicatedStorage:FindFirstChild("Shared")
	local cfg = RT.require(Shared:FindFirstChild("Config"))
	local AD = RT.require(Shared:FindFirstChild("ActivitiesData"))
	local AR = RT.require(Shared:FindFirstChild("ActivitiesRules"))
	local hooks = RT.require(RT.services.ServerScriptService:FindFirstChild("Builder")).lot7Hooks
	local ds = RT.dataStores["ChipeOeufs_v1"]
	local Remotes = RT.services.ReplicatedStorage:FindFirstChild("Remotes")
	local RAction = Remotes:FindFirstChild("Action")
	local PPS = RT.services.ProximityPromptService
	local function errs()
		return #RT.errors == 0 and "" or (" : " .. tostring(RT.errors[1]))
	end
	local function notified(p, frag, from)
		for i = #RT.fired, from or 1, -1 do
			local f = RT.fired[i]
			if f[1] == "Notify" and f[2] == p and type(f[3]) == "string" and f[3]:find(frag, 1, true) then
				return f[3]
			end
		end
		return nil
	end
	local function lastSnap(p)
		for i = #RT.fired, 1, -1 do
			local f = RT.fired[i]
			if f[1] == "Act" and f[2] == p and type(f[3]) == "table" then
				return f[3]
			end
		end
		return nil
	end
	local function place(p, x, z)
		local root = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if root then
			rawget(root, "__props").Position = RT.vec(x, 3, z)
			rawget(root, "__props").CFrame = RT.cf and RT.cf(x, 3, z) or rawget(root, "__props").CFrame
		end
	end
	local function prompts(kind) -- invites des modèles EN PLACE dans World/Activities (les modèles détruits sont ignorés)
		local out = {}
		local folder = RT.services.Workspace:FindFirstChild("World"):FindFirstChild("Activities")
		for _, m in ipairs(folder and folder:GetChildren() or {}) do
			for _, part in ipairs(m:GetChildren()) do
				local pp = part:FindFirstChild("ActPrompt")
				if pp and pp:GetAttribute("ActKind") == kind then
					out[#out + 1] = pp
				end
			end
		end
		return out
	end
	local function trigger(pp, p)
		RT.fire(PPS, "PromptTriggered", pp, p)
		RT.step(0.1)
	end
	local function hit(p)
		RT.fire(RAction, "OnServerEvent", p, "act", { k = "hit" })
		RT.step(0.05)
	end
	check("Démarrage sans erreur, remote « Act » créé, dossier World/Activities" .. errs(), #RT.errors == 0 and Remotes:FindFirstChild("Act") ~= nil and RT.services.Workspace:FindFirstChild("World"):FindFirstChild("Activities") ~= nil)
	check("Une couveuse par base (5 invites « " .. AD.INCUBATOR.actPut .. " », en un appui)", #prompts("inc") == cfg.PLOT_COUNT and (prompts("inc")[1] and prompts("inc")[1].HoldDuration == 0))
	T.p1 = RT.addPlayer("ActA", 23001, { from = "hub", partyId = "L23", size = 2, late = false })
	T.p2 = RT.addPlayer("ActB", 23002, { from = "hub", partyId = "L23", size = 2, late = false })
	RT.step(3)
	local s1, s2 = hooks.session(T.p1), hooks.session(T.p2)
	check("Deux joueurs chargés, profil avec d.act (neuf) et instantané reçu" .. errs(), s1 ~= nil and s2 ~= nil and type(s1.data.act) == "table" and s1.data.act.mp == 0 and lastSnap(T.p1) ~= nil)
	if not (s1 and s2) then
		return
	end
	local Act = RT.require(RT.services.ServerScriptService:FindFirstChild("Activities"))
	-- verrou des 20 premières minutes : refus avec le temps restant, puis déblocage
	s1.data.played, s2.data.played = 0, 5000
	T.n0 = #RT.fired + 1
	RT.fire(RAction, "OnServerEvent", T.p1, "act", { k = "inc" })
	RT.step(0.1)
	check("Verrou : avant 20 min de jeu, activité refusée avec le temps restant", notified(T.p1, "Activités débloquées après 20 min", T.n0) ~= nil and s1.data.act.cv == 0)
	s1.data.played = 5000
	check("Module Activities requis par Main (même instance)", type(Act) == "table" and type(Act.start) == "function")
	-- Carte au trésor : remise silencieuse pendant le verrou, puis remise (mission), montant figé et affiché exactement, fouille validée par le serveur
	local function dig(p)
		RT.fire(RAction, "OnServerEvent", p, "act", { k = "dig" })
		RT.step(0.1)
	end
	T.mainSrc = fs.readFile("roblox/src/ServerScriptService/Main.server.lua")
	check("Main : une carte peut être remise par la mission du jour réclamée et par une vente (pet ou œuf)", select(2, string.gsub(T.mainSrc, 'Lot7%.Act%.giveMap%(s, "sell"%)', "")) == 2 and string.find(T.mainSrc, 'Lot7.Act.giveMap(s, "quest")', 1, true) ~= nil)
	check("Aucun modèle de coffre dans le monde (anciens coffres retirés)", #prompts("chest") == 0)
	s1.data.played = 0
	check("Verrou des 20 min : aucune carte remise (silencieux)", Act.last.giveMap(s1, "quest") == false and s1.data.act.map == nil)
	s1.data.played = 5000
	T.n0 = #RT.fired + 1
	T.ok = Act.last.giveMap(s1, "quest")
	T.m = s1.data.act.map
	T.msg = notified(T.p1, "Carte au trésor", T.n0)
	check("Remise : carte n°1, montant figé = " .. AD.MAP.minutes .. " min de revenu (plancher " .. AD.MAP.floor .. "), notification avec le montant EXACT" .. errs(),
		T.ok == true and T.m ~= nil and T.m.c >= AD.MAP.floor and s1.data.act.mp == 1 and T.msg ~= nil and T.msg:find(AR.fmtInt(T.m.c) .. " pièces", 1, true) ~= nil)
	check("Une seule carte active : 2e remise refusée (même après une heure)", Act.last.giveMap(s1, "sell") == false and s1.data.act.map == T.m)
	if not T.m then
		return
	end
	T.sp = AD.MAP.spots[T.m.s]
	place(T.p1, T.sp.x + 80, T.sp.z)
	Act.last.push(T.p1)
	T.snap = lastSnap(T.p1)
	T.ms = T.snap and T.snap.map
	check("Instantané : carte active, zone (centre, rayon), montant et texte exacts, indice court, PAS de position exacte de loin",
		T.ms ~= nil and T.ms.state == "active" and T.ms.coins == T.m.c and T.ms.text == AR.fmtInt(T.m.c) .. " pièces" and T.ms.cx == T.m.cx and T.ms.r == AD.MAP.zoneR and T.ms.hint == "Froid" and T.ms.dig == nil)
	-- trop loin : refus avec indice, rien versé
	T.coins0 = s1.data.coins
	T.n0 = #RT.fired + 1
	dig(T.p1)
	check("Fouille refusée à 80 studs (distance mesurée par le serveur), indice « Froid », carte conservée", s1.data.coins == T.coins0 and s1.data.act.map == T.m and notified(T.p1, "Rien ici : Froid", T.n0) ~= nil)
	-- tout près : le monticule apparaît dans l'instantané, fouille acceptée, montant EXACT
	place(T.p1, T.sp.x + 3, T.sp.z)
	Act.last.push(T.p1)
	T.ms = lastSnap(T.p1).map
	check("Tout près : position du monticule envoyée (fouille maintenue " .. AD.MAP.hold .. " s), indice « Brûlant ! »", T.ms.dig ~= nil and T.ms.dig.x == T.sp.x and T.ms.dig.z == T.sp.z and T.ms.hint == "Brûlant !")
	T.coins0 = s1.data.coins
	T.n0 = #RT.fired + 1
	dig(T.p1)
	T.gain = s1.data.coins - T.coins0
	T.msg = notified(T.p1, "Trésor déterré", T.n0)
	check("Fouille : pièces versées une fois = montant annoncé (" .. AR.fmtInt(T.m.c) .. "), notification exacte, carte consommée" .. errs(),
		T.gain >= T.m.c and T.gain < T.m.c + 1000 and T.msg ~= nil and T.msg:find(AR.fmtInt(T.m.c) .. " pièces", 1, true) ~= nil and s1.data.act.map == nil)
	T.coins0 = s1.data.coins
	dig(T.p1)
	dig(T.p1)
	check("Pas de duplication : creuser encore ne verse rien (carte consommée)", s1.data.coins - T.coins0 < T.m.c)
	check("Délai : pas de nouvelle carte avant une heure (état « wait » affiché)", Act.last.giveMap(s1, "sell") == false and lastSnap(T.p1).map.state == "wait")
	-- multijoueur : la carte de B est la sienne (montant propre), A ne peut pas creuser le trésor de B
	T.okB = Act.last.giveMap(s2, "sell")
	T.mB = s2.data.act.map
	if T.mB then
		local spB = AD.MAP.spots[T.mB.s]
		place(T.p1, spB.x, spB.z)
		T.coins0 = s1.data.coins
		dig(T.p1)
		check("Multijoueur : A (sans carte) ne déterre pas le trésor de B ; la carte de B reste", s1.data.coins - T.coins0 < T.mB.c and s2.data.act.map == T.mB and T.okB == true)
	else
		check("Multijoueur : B reçoit sa propre carte", false)
	end
	-- plafond du jour
	s1.data.act.mapAt = s1.data.act.mapAt - AD.MAP.cooldown
	s1.data.act.mp = AD.MAP.perDay
	check("Plafond du jour (" .. AD.MAP.perDay .. ") : plus de carte, état « cap »", Act.last.giveMap(s1, "quest") == false and (Act.last.push(T.p1) or true) and lastSnap(T.p1).map.state == "cap")
	s1.data.act.mp = 1

	-- Boss : se placer 30 s avant le prochain combat
	T.now = 1700000000 + math.floor(RT.now)
	T.w = AR.bossWindow(AD, T.now)
	if T.w.phase == "fight" then
		T.w = AR.bossWindow(AD, T.w.endsAt + 1)
	end
	RT.now = T.w.startsAt - 30 - 1700000000
	RT.step(1.2)
	T.st = nil
	for _, c in ipairs(RT.services.Workspace:FindFirstChild("World"):FindFirstChild("Activities"):GetChildren()) do
		if c.Name == "ActivityBoss" then
			T.st = c
		end
	end
	check("Boss : annoncé 30 s avant (modèle posé, message à tous)", T.st ~= nil and notified(T.p1, "arrive dans", 1) ~= nil and notified(T.p2, "arrive dans", 1) ~= nil)
	place(T.p1, AD.BOSS.x + 5, AD.BOSS.z)
	place(T.p2, AD.BOSS.x - 5, AD.BOSS.z)
	hit(T.p1)
	T.snap = lastSnap(T.p1)
	check("Pendant l'annonce : coup refusé (phase)", T.snap == nil or T.snap.boss.phase ~= "fight" or T.snap.boss.my == 0)
	RT.now = T.w.startsAt + 1 - 1700000000
	RT.step(1.2)
	T.snap = lastSnap(T.p1)
	check("Combat : PV partagés = 400 x 2 joueurs présents", T.snap and T.snap.boss.phase == "fight" and T.snap.boss.maxHp == 800 and T.snap.boss.hp == 800)
	hit(T.p1)
	hit(T.p1) -- même instant : délai serveur
	T.snap = lastSnap(T.p1)
	check("Coup validé : 10 dégâts ; un second coup immédiat est ignoré (délai 2,5 s)", T.snap and T.snap.boss.my == 10 and T.snap.boss.hits == 1 and T.snap.boss.hp == 790)
	place(T.p2, AD.BOSS.x + 60, AD.BOSS.z)
	T.n0 = #RT.fired + 1
	hit(T.p2)
	check("Coup refusé à 60 studs (distance serveur)", notified(T.p2, "Approche-toi du Gardien", T.n0) ~= nil)
	place(T.p2, AD.BOSS.x - 5, AD.BOSS.z)
	for _ = 1, 7 do
		RT.now = RT.now + 2.6
		hit(T.p1)
		hit(T.p2)
	end
	T.bs = Act.last and Act.last.state.boss
	check("Contributions par joueur (état serveur) : 8 coups (80) pour A, 7 coups (70) pour B, PV 650", T.bs and T.bs.contrib[23001].hits == 8 and T.bs.contrib[23001].dmg == 80 and T.bs.contrib[23002].dmg == 70 and T.bs.hp == 650)
	-- B part avant la fin (reconnexion plus tard) ; A achève le boss
	RT.removePlayer(T.p2)
	RT.step(2)
	T.b = Act.state
	T.c1 = s1.data.coins
	T.sc1 = (type(s1.data.boosts) == "table" and s1.data.boosts.xp2) or 0 -- retours 6 : effet « XP ×2 » (fin) au lieu des parchemins
	T.n0 = #RT.fired + 1
	T.api = Act.last
	check("API serveur exposée aux tests (état du boss : contributions par joueur)", T.api and T.api.state.boss and T.api.state.boss.contrib[23002] and T.api.state.boss.contrib[23002].dmg == 70)
	if T.api and T.api.state.boss then
		T.api.state.boss.hp = 25 -- abrège le combat (le reste se joue par de vrais coups validés)
	end
	for _ = 1, 3 do
		RT.now = RT.now + 2.6
		hit(T.p1)
	end
	RT.step(0.2)
	T.msg = notified(T.p1, "Gardien vaincu", T.n0)
	T.gain = s1.data.coins - T.c1
	check("Boss vaincu par les coups validés : A récompensé une fois (pièces notifiées EXACTES + effet XP ×2), 1/4 aujourd'hui" .. errs(),
		T.msg ~= nil and T.gain > 0 and T.msg:find(AR.fmtInt(math.floor(T.gain + 0.5)) .. " pièces", 1, true) ~= nil and ((s1.data.boosts or {}).xp2 or 0) > T.sc1 and s1.data.scrolls == nil and s1.data.act.bo == 1)
	T.n0 = #RT.fired + 1
	hit(T.p1)
	check("Après la victoire : plus aucun coup accepté (aucune récompense de plus)", s1.data.act.bo == 1)
	-- reconnexion de B : sa récompense en attente lui est versée à son retour, une seule fois
	T.p2 = RT.addPlayer("ActB", 23002, { from = "hub", partyId = "L23", size = 2, late = false })
	RT.step(3)
	s2 = hooks.session(T.p2)
	check("Reconnexion : la carte au trésor de B et le compteur du jour sont restaurés (sauvegardés, même montant)", s2 ~= nil and s2.data.act.mp == 1 and type(s2.data.act.map) == "table" and T.mB ~= nil and s2.data.act.map.c == T.mB.c and s2.data.act.map.s == T.mB.s)
	check("Reconnexion : la récompense de boss de B (absent à la fin) est versée à son retour, une fois", s2 ~= nil and s2.data.act.bo == 1 and notified(T.p2, "Gardien vaincu", 1) ~= nil)
	RT.step(2)
	check("Reconnexion : pas de second versement", s2 ~= nil and s2.data.act.bo == 1)

	-- Boss suivant : peu de coups (pas de récompense) et fin du temps sans victoire (récompense réduite)
	T.w = AR.bossWindow(AD, T.w.endsAt + 1)
	RT.now = T.w.startsAt + 1 - 1700000000
	RT.step(1.2)
	place(T.p1, AD.BOSS.x + 4, AD.BOSS.z)
	place(T.p2, AD.BOSS.x - 4, AD.BOSS.z)
	for _ = 1, 6 do
		RT.now = RT.now + 2.6
		hit(T.p1)
	end
	for _ = 1, 3 do
		RT.now = RT.now + 2.6
		hit(T.p2)
	end
	T.c1, T.c2 = s1.data.coins, s2.data.coins
	T.sc1 = (type(s1.data.boosts) == "table" and s1.data.boosts.xp2) or 0 -- retours 6 : effet « XP ×2 » (fin) au lieu des parchemins
	T.n0 = #RT.fired + 1
	RT.now = T.w.endsAt + 2 - 1700000000
	RT.step(1.2)
	check("Fin du temps sans victoire : A (6 coups) reçoit la récompense réduite, sans effet XP ×2 ; B (3 coups < 5) rien",
		s1.data.coins > T.c1 and ((s1.data.boosts or {}).xp2 or 0) == T.sc1 and s1.data.act.bo == 2 and s2.data.coins == T.c2 and notified(T.p2, "au moins 5 coups", T.n0) ~= nil)

	-- Couveuse
	T.idx = s1.plot and s1.plot.index
	T.G = RT.require(Shared:FindFirstChild("MapGeo")).new(cfg)
	T.ix, T.iz = AR.incubatorPos(AD, T.G, (T.idx - 1) % #T.G.bases + 1)
	T.myInc, T.otherInc = nil, nil
	for _, pp in ipairs(prompts("inc")) do
		if pp:GetAttribute("ActBase") == T.idx then
			T.myInc = pp
		else
			T.otherInc = pp
		end
	end
	T.t0 = 1700000000 + math.floor(RT.now)
	for i = 1, cfg.SLOTS_MAX do
		local sl = s1.data.slots[i]
		if type(sl) == "table" and sl.k == "e" then
			sl.ends = T.t0 + 2 -- œufs déjà presque finis : l'œuf de test est le plus long
		end
	end
	s1.data.slots[2] = { k = "e", t = 4, ends = T.t0 + 100, shield = 0, og = "g" }
	place(T.p1, T.ix + 2, T.iz)
	T.n0 = #RT.fired + 1
	trigger(T.otherInc, T.p1)
	check("Couveuse d'une autre base : refus", s1.data.act.inc == nil and notified(T.p1, "pas ta couveuse", T.n0) ~= nil)
	trigger(T.myInc, T.p1)
	T.inc = s1.data.act.inc
	check("Couver : l'œuf le plus long (Épique, 100 s) quitte son emplacement, prêt dans 60 s (x 0,6), 1/4 aujourd'hui",
		T.inc ~= nil and T.inc.t == 4 and math.abs(T.inc.ends - (T.t0 + 60)) <= 1 and s1.data.slots[2] == false and s1.data.act.cv == 1)
	T.helpCount = function(p)
		local n = 0
		for _, f in ipairs(RT.fired) do
			if f[1] == "Notify" and f[2] == p and type(f[3]) == "string" and f[3]:find("Ta couveuse !", 1, true) then
				n = n + 1
			end
		end
		return n
	end
	RT.step(1.2)
	check("Aide courte de la couveuse montrée UNE fois quand le propriétaire passe à côté (d.act.hlp mémorisé)", T.helpCount(T.p1) == 1 and s1.data.act.hlp == true)
	T.incBase = T.myInc and T.myInc.Parent
	T.incSub = T.incBase and T.incBase:FindFirstChild("ActLabel") and T.incBase:FindFirstChild("ActLabel"):FindFirstChild("Sub")
	check("Couveuse : attributs IncState = egg, IncTier, IncEnds posés pour le client ; ligne d'état écrite tout de suite (« Œuf Épique · … »)",
		T.incBase ~= nil and T.incBase:GetAttribute("IncState") == "egg" and T.incBase:GetAttribute("IncTier") == 4 and T.incBase:GetAttribute("IncEnds") == (T.inc and T.inc.ends)
		and T.incSub ~= nil and string.find(T.incSub.Text, "Œuf " .. cfg.TIERS[4].name .. " · ", 1, true) == 1)
	T.incLbl = T.incBase and T.incBase:FindFirstChild("ActLabel")
	check("Couveuse en cours : IncDur = 60 (jauge), jauge visible, pas de pastille, lampe allumée, invite « Voir le temps » ; planchette « Couveuse » posée",
		T.incBase ~= nil and T.incBase:GetAttribute("IncDur") == 60 and T.incLbl:FindFirstChild("Bar").Visible == true and T.incLbl:FindFirstChild("Badge").Visible == false
		and T.incBase.Parent:FindFirstChild("Heat"):FindFirstChild("Lamp").Enabled == true and T.myInc.ActionText == AD.INCUBATOR.actWait and T.incBase.Parent:FindFirstChild("SignPlank") ~= nil)
	T.incTexts, T.incDistinct, T.incLast = {}, 0, T.incSub and T.incSub.Text
	for _ = 1, 4 do
		RT.step(1)
		local txt = T.incSub and T.incSub.Text or nil
		if txt ~= T.incLast then
			T.incDistinct = T.incDistinct + 1
			T.incLast = txt
		end
		T.incTexts[#T.incTexts + 1] = tostring(txt)
	end
	check("Couveuse : le serveur ne réécrit plus la ligne d'état chaque seconde (" .. T.incDistinct .. " changement(s) sur 4 s : " .. table.concat(T.incTexts, " | ") .. ")", T.incDistinct <= 1)
	T.n0 = #RT.fired + 1
	trigger(T.myInc, T.p1)
	check("Pas prêt : refus avec le temps restant (l'œuf reste dans la couveuse)", s1.data.act.inc ~= nil and notified(T.p1, "avant que l'œuf soit prêt", T.n0) ~= nil)
	-- reconnexion : l'œuf couvé est sauvegardé et restauré
	RT.removePlayer(T.p1)
	RT.step(3)
	T.saved = ds.data.P_23001 and ds.data.P_23001.v
	check("Sauvegarde : d.act écrit (œuf couvé, compteurs du jour)", T.saved ~= nil and type(T.saved.act) == "table" and T.saved.act.inc and T.saved.act.inc.t == 4 and T.saved.act.cv == 1 and T.saved.act.bo == 2)
	T.p1 = RT.addPlayer("ActA", 23001, { from = "hub", partyId = "L23", size = 2, late = false })
	RT.step(3)
	s1 = hooks.session(T.p1)
	if s1 then
		s1.data.played = math.max(s1.data.played or 0, 5000)
	end
	check("Reconnexion : œuf couvé restauré avec sa fin et sa durée (jauge), aide déjà vue mémorisée", s1 ~= nil and s1.data.act.inc ~= nil and s1.data.act.inc.ends == T.inc.ends and s1.data.act.inc.dur == 60 and s1.data.act.cv == 1 and s1.data.act.hlp == true)
	if s1 then
		T.idx = s1.plot.index
		T.ix, T.iz = AR.incubatorPos(AD, T.G, (T.idx - 1) % #T.G.bases + 1)
		for _, pp in ipairs(prompts("inc")) do
			if pp:GetAttribute("ActBase") == T.idx then
				T.myInc = pp
			end
		end
		RT.now = T.inc.ends + 1 - 1700000000
		place(T.p1, T.ix + 2, T.iz)
		T.sc1 = (type(s1.data.boosts) == "table" and s1.data.boosts.xp2) or 0 -- retours 6 : effet « XP ×2 » (fin) au lieu des parchemins
		trigger(T.myInc, T.p1)
		T.back = nil
		for i = 1, cfg.SLOTS_MAX do
			local sl = s1.data.slots[i]
			if type(sl) == "table" and sl.k == "e" and sl.t == 4 then
				T.back = sl
			end
			if type(sl) == "table" and sl.k == "p" then
				T.hatchedOne = true
			end
		end
		check("Récupérer : l'œuf revient prêt à éclore (ou a déjà éclos), récompense fixe (effet XP ×2 prolongé), couveuse vide" .. errs(),
			s1.data.act.inc == nil and ((s1.data.boosts or {}).xp2 or 0) > T.sc1 and s1.data.scrolls == nil and (T.back ~= nil or T.hatchedOne == true))
		T.incBase = T.myInc and T.myInc.Parent
		T.incSub = T.incBase and T.incBase:FindFirstChild("ActLabel") and T.incBase:FindFirstChild("ActLabel"):FindFirstChild("Sub")
		check("Couveuse vidée : IncState = empty, IncTier, IncEnds et IncDur retirés, ligne d'état « Vide : mets un œuf » écrite tout de suite, invite « Mettre un œuf », lampe éteinte",
			T.incBase ~= nil and T.incBase:GetAttribute("IncState") == "empty" and T.incBase:GetAttribute("IncTier") == nil and T.incBase:GetAttribute("IncEnds") == nil and T.incBase:GetAttribute("IncDur") == nil
			and T.incSub ~= nil and T.incSub.Text == "Vide : mets un œuf" and T.myInc.ActionText == "Mettre un œuf" and T.incBase.Parent:FindFirstChild("Heat"):FindFirstChild("Lamp").Enabled == false)
	end

	-- Migration : profil v14 sans champ act, puis act corrompu
	ds.data.P_23003 = { v = { ver = 14, coins = 777 } }
	ds.data.P_23004 = { v = { ver = 14, coins = 5, act = { day = "x", ch = 1e9, inc = { t = "Rare", ends = -1 } } } }
	T.p3 = RT.addPlayer("ActC", 23003, { from = "hub", partyId = "L23", size = 3, late = false })
	T.p4 = RT.addPlayer("ActD", 23004, { from = "hub", partyId = "L23", size = 3, late = false })
	RT.step(3)
	local s3, s4 = hooks.session(T.p3), hooks.session(T.p4)
	check("Migration : profil sans act -> act neuf, pièces conservées ; act corrompu -> assaini (aucune erreur)" .. errs(),
		s3 ~= nil and s3.data.coins == 777 and s3.data.act.mp == 0 and s3.data.act.map == nil and s4 ~= nil and s4.data.act.mp == 0 and s4.data.act.ch == nil and s4.data.act.inc == nil)
	for _, p in ipairs({ T.p1, T.p2, T.p3, T.p4 }) do
		RT.removePlayer(p)
	end
	RT.step(3)
	check("Lot 23 (bout en bout) : aucune erreur serveur" .. errs(), #RT.errors == 0)
end
