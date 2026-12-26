-- Saison 1 (50 paliers) et fin de saison sans perte : récompenses atteintes mais non réclamées conservées, idempotence, migration.
local H = require("./lib/harness")
local Season = require("../src/ReplicatedStorage/Config/Season")
local Items = require("../src/ReplicatedStorage/Config/Items")
local SeasonCore = require("../src/ServerScriptService/Boutique/SeasonCore")

local function itemOf(id)
	for _, it in Items.List do
		if it.id == id then
			return it
		end
	end
	return nil
end

H.test("S1 : 50 paliers, récompenses valides, piste premium cosmétique uniquement", function()
	H.eq(Season.Current.tiers, 50, "50 paliers")
	local nPremium = 0
	for tier, r in Season.Premium do
		nPremium += 1
		H.ok(tier >= 1 and tier <= 50, "palier premium")
		H.ok(r.item ~= nil and r.coins == nil, "premium : objet cosmétique seulement, palier " .. tier)
		local it = itemOf(r.item)
		H.ok(it ~= nil and it.source == "season" and it.season == "S1", "objet de saison " .. r.item)
	end
	H.ok(nPremium >= 10, "piste premium fournie")
	local coins, items = 0, 0
	for tier, r in Season.Free do
		H.ok(tier >= 1 and tier <= 50, "palier gratuit")
		if r.coins then
			coins += r.coins
			H.ok(r.coins >= 100 and r.coins <= 300, "pièces plausibles")
		else
			items += 1
			H.ok(itemOf(r.item) ~= nil, "objet " .. r.item)
		end
	end
	H.ok(coins <= 5000, "pièces de la piste gratuite bornées (" .. coins .. ")")
	H.ok(items >= 6, "objets gratuits")
	H.ok(Season.Free[50] ~= nil and Season.Premium[50] ~= nil, "récompense finale sur les deux pistes")
end)

local function season2()
	-- S1 terminée : sa définition passe dans Archive ; la saison courante devient S2.
	local archive = { S1 = { tiers = Season.Current.tiers, pointsPerTier = Season.Current.pointsPerTier, Free = Season.Free, Premium = Season.Premium } }
	return SeasonCore.new({
		Current = { id = "S2", nameKey = "season.s1.name", endsAt = 0, tiers = 20, pointsPerTier = 100 },
		PointsByActivity = {},
		DailyPointsCap = 300,
		Free = { [1] = { coins = 50 } },
		Premium = {},
		Archive = archive,
	})
end

H.test("fin de saison : récompenses atteintes non réclamées conservées, premium seulement si acheté", function()
	local s1 = SeasonCore.new(Season)
	local st = s1:normalize({})
	s1:unlockPremium(st)
	st.points = 15 * Season.Current.pointsPerTier -- palier 15
	st.claimedFree["1"] = true
	local s2 = season2()
	s2:normalize(st)
	H.eq(st.id, "S2")
	H.eq(st.points, 0)
	H.eq(st.premium, false)
	H.eq(st.history.S1.tier, 15, "palier atteint conservé")
	H.eq(st.history.S1.premium, true)
	H.ok(st.pending["S1:free:3"] == true and st.pending["S1:free:1"] == nil, "gratuit non réclamé gardé, réclamé écarté")
	H.ok(st.pending["S1:premium:1"] == true and st.pending["S1:premium:14"] == true, "premium atteint gardé")
	H.ok(st.pending["S1:premium:18"] == nil and st.pending["S1:free:17"] == nil, "palier non atteint : rien")
end)

H.test("sans premium : pas de récompense premium en attente", function()
	local s1 = SeasonCore.new(Season)
	local st = s1:normalize({})
	st.points = Season.Current.tiers * Season.Current.pointsPerTier
	season2():normalize(st)
	for key in st.pending do
		H.ok(not string.find(key, ":premium:", 1, true), "premium absent " .. key)
	end
	H.ok(st.pending["S1:free:50"] == true, "dernière récompense gratuite")
end)

H.test("réclamation d'une saison passée : une seule fois, clés hostiles refusées", function()
	local s1 = SeasonCore.new(Season)
	local st = s1:normalize({})
	st.points = 5 * Season.Current.pointsPerTier
	local s2 = season2()
	s2:normalize(st)
	local ok, _, reward, season, track, tier = s2:canClaimPast(st, "S1:free:3")
	H.ok(ok and reward.coins == Season.Free[3].coins and season == "S1" and track == "free" and tier == 3, "récupérable")
	s2:markClaimedPast(st, "S1:free:3")
	H.eq(select(2, s2:canClaimPast(st, "S1:free:3")), "claimed", "pas deux fois")
	for _, bad in { "", "S1", "S1:vip:3", "S1:free:x", "S9:free:3", string.rep("a", 80), 12, "S1:free:3\n", "S1:free:99" } do
		local okBad = s2:canClaimPast(st, bad :: any)
		H.ok(not okBad, "refusé : " .. tostring(bad))
	end
	-- clé en attente mais saison inconnue de l'archive : refusée (pas d'invention de récompense)
	st.pending["S7:free:3"] = true
	H.eq(select(2, s2:canClaimPast(st, "S7:free:3")), "bad_key")
end)

H.test("migration : ancien profil (sans pending/history, sans id) normalisé sans erreur ; settle idempotent", function()
	local c = season2()
	local legacy = { points = 50, premium = true }
	c:normalize(legacy)
	H.ok(type(legacy.pending) == "table" and type(legacy.history) == "table", "champs créés")
	H.eq(next(legacy.pending), nil, "rien à conserver sans id")
	local st = SeasonCore.new(Season):normalize({})
	st.points = 3 * Season.Current.pointsPerTier
	c:normalize(st)
	local before = {}
	for k in st.pending do
		before[k] = true
	end
	c:normalize(st) -- déjà en S2 : rien ne change
	for k in before do
		H.ok(st.pending[k] == true, "stable " .. k)
	end
	-- données hostiles
	local hostile = { id = "S1", points = "x", claimedFree = 5, premium = true }
	c:normalize(hostile)
	H.eq(hostile.id, "S2")
end)

H.test("aperçu : récompenses passées listées triées, bornées", function()
	local st = SeasonCore.new(Season):normalize({})
	st.points = Season.Current.tiers * Season.Current.pointsPerTier
	local c = season2()
	c:normalize(st)
	local p = c:preview(st)
	H.ok(#p.past > 0 and #p.past <= 300, "past")
	for i = 2, #p.past do
		local a, b = p.past[i - 1], p.past[i]
		H.ok(a.season < b.season or (a.season == b.season and (a.track < b.track or (a.track == b.track and a.tier < b.tier))), "tri")
	end
end)

----------------------------------------------------------------------------------------------------
-- Service réel : marquer AVANT d'accorder (deux demandes concurrentes avec un yield dans l'octroi ne versent qu'une fois)
----------------------------------------------------------------------------------------------------
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")

local function loadService(failFirst)
	local function node(mod)
		return { __mod = mod }
	end
	local RS = { Config = { Season = node(Season) }, Remotes = { Definitions = node(Defs) } }
	local env = {
		game = {
			GetService = function()
				return RS
			end,
		},
		script = { Parent = { SeasonCore = node(SeasonCore) } },
		require = function(n)
			return n.__mod
		end,
	}
	local src = fs.readFile("src/ServerScriptService/Boutique/SeasonPassService.luau")
	local Service = luau.load(src, { debugName = "SeasonPassService", environment = env })()
	local profile = { progression = {} }
	local granted, coins = {}, {}
	local gate = { fail = failFirst, yield = false }
	Service.init({
		playerData = {
			get = function(_, name)
				return profile[name]
			end,
			update = function(_, name, fn)
				profile[name] = profile[name] or {}
				return true, fn(profile[name])
			end,
		},
		economy = {
			grant = function(_, _, amounts, o)
				if gate.fail then
					gate.fail = false
					return { ok = false, err = "boom" }
				end
				coins[o.txId] = (coins[o.txId] or 0) + amounts.coins
				return { ok = true }
			end,
		},
		inventory = {
			grant = function(_, id)
				if gate.yield then
					gate.yield = false
					coroutine.yield() -- l'octroi cède la main : une seconde demande peut s'exécuter ici
				end
				granted[id] = (granted[id] or 0) + 1
				return true, "added"
			end,
		},
	})
	return Service, profile, granted, coins, gate
end

H.test("service : réclamation marquée avant l'octroi, un échec d'octroi la rend réessayable", function()
	local Service, profile, _, coins = loadService(true)
	local p = { UserId = 5, Parent = {} }
	profile.progression.season = { id = "S1", points = 150, premium = false }
	local ok, err = Service.claim(p, "free", 1)
	H.ok(not ok and err == "boom", "octroi refusé : échec renvoyé")
	H.eq(profile.progression.season.claimedFree["1"], nil, "marque retirée après l'échec")
	H.ok(Service.claim(p, "free", 1), "réessai accepté")
	local _, n = next(coins)
	H.eq(n, Season.Free[1].coins, "pièces versées une fois")
	H.ok(not Service.claim(p, "free", 1), "pas deux fois")
end)

H.test("service : deux SeasonClaimPast concurrents (octroi qui yield) ne versent qu'une fois", function()
	local Service, profile, granted, _, gate = loadService(false)
	gate.yield = true
	local p = { UserId = 6, Parent = {} }
	-- ancienne saison S0 terminée : une récompense en attente (objet) ; la définition est dans Season.Archive du cœur du service
	profile.progression.season = { id = Season.Current.id, points = 0, pending = { ["S0:free:10"] = true }, claimedFree = {}, claimedPremium = {}, history = {} }
	Season.Archive.S0 = { tiers = 10, pointsPerTier = 100, Free = { [10] = { item = "emote_s1_toast" } }, Premium = {} }
	local results = {}
	local co1 = coroutine.wrap(function()
		results[1] = Service.claimPast(p, "S0:free:10")
	end)
	local co2 = coroutine.wrap(function()
		results[2] = Service.claimPast(p, "S0:free:10")
	end)
	co1() -- s'arrête dans Inventory.grant (yield), la récompense est déjà marquée
	co2() -- seconde demande pendant le yield : refusée
	co1() -- reprise de l'octroi
	Season.Archive.S0 = nil
	H.eq(granted.emote_s1_toast, 1, "objet remis une seule fois")
	H.ok((results[1] == true) ~= (results[2] == true), "une réussite, un refus")
end)

-- Après la bascule, des serveurs de l'ANCIENNE version (saison S1, sans Archive.S2) restent en ligne tant qu'ils ne sont pas
-- redémarrés. Un joueur passé en S2 qui y retourne ne doit perdre ni ses points S2 ni son Season Pass S2 payé.
H.test("ancien serveur après la bascule : la saison S2 (points, premium payé, paliers réclamés) survit à l'aller-retour", function()
	local s1 = SeasonCore.new(Season)
	local s2 = season2()
	local st = s1:normalize({})
	st.points = 5 * Season.Current.pointsPerTier
	st.claimedFree["1"] = true
	s2:normalize(st) -- nouveau serveur : S1 clôturée
	s2:unlockPremium(st) -- Season Pass S2 payé
	s2:addPoints(st, 250, 100)
	s2:markClaimed(st, "free", 1)
	H.eq(st.points, 250)
	s1:normalize(st) -- ancien serveur encore en S1
	H.eq(st.id, "S1", "l'ancien serveur travaille sur sa saison")
	H.eq(s1:addPoints(st, 200, 101), 0, "saison déjà clôturée pour ce profil : aucun point sur l'ancien serveur")
	local can = s1:canClaim(st, "free", 1)
	H.eq(can, false, "saison déjà clôturée : aucune réclamation S1 sur l'ancien serveur")
	s2:normalize(st) -- retour sur le nouveau serveur
	H.eq(st.id, "S2")
	H.eq(st.points, 250, "points S2 retrouvés")
	H.eq(st.premium, true, "Season Pass S2 payé retrouvé")
	H.eq(st.claimedFree["1"], true, "palier S2 déjà réclamé toujours marqué")
	H.eq(st.history.S1.tier, 5, "historique S1 non dégradé")
	H.ok(st.pending["S1:free:1"] == nil, "récompense S1 déjà réclamée pas redevenue due")
	H.ok(st.pending["S1:free:3"] == true, "récompense S1 due conservée")
	-- second aller-retour : stable
	s1:normalize(st)
	s2:normalize(st)
	H.eq(st.points, 250)
	H.eq(st.premium, true)
end)

H.test("saison inconnue mise de côté : bornée, et un profil ancien (S0) se normalise toujours sur la saison courante", function()
	local s1 = SeasonCore.new(Season)
	local st = { id = "S0", points = 120, premium = false }
	s1:normalize(st)
	H.eq(st.id, "S1")
	H.eq(st.points, 0, "une saison inconnue ne donne aucun point dans la saison courante")
	for i = 1, 10 do
		st.id = "X" .. i
		st.points = 10
		s1:normalize(st)
	end
	local n = 0
	for _ in st.parked do
		n += 1
	end
	H.ok(n <= 3, "au plus 3 saisons mises de côté (" .. n .. ")")
	H.eq(st.id, "S1")
end)

-- Un reçu de Season Pass peut être représenté par Roblox sur N'IMPORTE quel serveur, y compris un ancien encore en S1.
H.test("Season Pass : un serveur périmé pour ce profil n'active rien (l'achat attend un serveur à jour)", function()
	local s1, s2 = SeasonCore.new(Season), season2()
	-- a) profil dont la S1 est clôturée
	local st = s1:normalize({})
	st.points = 2 * Season.Current.pointsPerTier
	s2:normalize(st)
	H.eq(s1:isClosed(st), true, "S1 close pour lui")
	H.eq(s1:unlockPremium(st), false)
	H.eq(st.premium, false, "rien n'est posé sur la saison close")
	-- b) joueur arrivé directement en S2 (aucun historique S1)
	local st2 = s2:normalize({})
	H.eq(s1:isClosed(st2), true, "ancien serveur : une saison plus récente est mise de côté")
	H.eq(s1:unlockPremium(st2), false)
	-- de retour sur un serveur à jour, l'achat s'active
	H.eq(s2:isClosed(st2), false)
	H.eq(s2:unlockPremium(st2), true)
	H.eq(st2.premium, true)
	-- c) une vieille saison jamais archivée ne bloque pas la vente
	local st3 = s1:normalize({ id = "S0", points = 10 })
	H.eq(s1:isClosed(st3), false)
	H.eq(s1:unlockPremium(st3), true)
end)

H.test("version sautée : une saison mise de côté puis archivée est soldée, ses récompenses payées restent dues", function()
	local s1, s2 = SeasonCore.new(Season), season2()
	local st = s2:normalize({})
	s2:unlockPremium(st)
	st.points = 3 * s2.cfg.Current.pointsPerTier
	s1:normalize(st) -- dernière session sur un ancien serveur : S2 mise de côté
	H.ok(st.parked.S2 ~= nil)
	local cfg3 = table.clone(s2.cfg)
	cfg3.Archive = table.clone(s2.cfg.Archive or {})
	cfg3.Archive.S2 = { tiers = s2.cfg.Current.tiers, pointsPerTier = s2.cfg.Current.pointsPerTier, Free = s2.cfg.Free, Premium = s2.cfg.Premium }
	cfg3.Current = table.clone(s2.cfg.Current)
	cfg3.Current.id = "S3"
	local s3 = SeasonCore.new(cfg3)
	s3:normalize(st)
	H.eq(st.id, "S3")
	H.eq(st.parked.S2, nil, "plus rien de côté")
	H.eq(st.history.S2.tier, 3)
	H.eq(st.history.S2.premium, true)
	local due = 0
	for key in st.pending do
		if string.find(key, "^S2:") then
			due += 1
		end
	end
	local expected = 0
	for tier = 1, 3 do
		expected += (if s2.cfg.Free[tier] then 1 else 0) + (if s2.cfg.Premium[tier] then 1 else 0)
	end
	H.ok(expected >= 1)
	H.eq(due, expected, "toutes les récompenses S2 atteintes sont dues")
end)

H.test("saison déjà soldée puis rejouée sur un ancien serveur : aucune récompense ne redevient due", function()
	local s2 = season2()
	local st = { id = "S1", points = 4 * Season.Current.pointsPerTier, claimedFree = {}, claimedPremium = {}, history = { S1 = { tier = 5, premium = false } }, pending = {} }
	s2:normalize(st)
	H.eq(next(st.pending), nil)
	H.eq(st.history.S1.tier, 5)
end)

H.test("identifiants de saison au format S<numéro> (l'ordre des saisons en dépend : vente et reçus du Season Pass)", function()
	H.ok(string.match(Season.Current.id, "^S%d+$"), "Current.id = " .. tostring(Season.Current.id))
	for id in Season.Archive or {} do
		H.ok(string.match(id, "^S%d+$"), "Archive." .. tostring(id))
		H.ok(tonumber(string.sub(id, 2)) < tonumber(string.sub(Season.Current.id, 2)), "archive antérieure à la saison courante : " .. id)
	end
end)

H.finish("season_rollover")
