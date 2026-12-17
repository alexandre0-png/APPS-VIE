-- Tests des vues d'économie de l'interface : série de connexion, MissionClaimed/MissionReady, carnet de découvertes.
-- Charges utiles non fiables : formes invalides, bornes, aucune fuite de nom ou de position pour un point non découvert.
local H = require("./lib/harness")
local StreakModel = require("../src/ReplicatedStorage/Shared/UI/StreakModel")
local DiscoveriesModel = require("../src/ReplicatedStorage/Shared/UI/DiscoveriesModel")

local function streakPayload(over)
	local p = { count = 3, claimedToday = false, nextCount = 4, position = 4, nextReward = 100, rewards = { 50, 60, 80, 100, 120, 150, 250 }, resetAt = 1000 }
	for k, v in over or {} do
		p[k] = v
	end
	return p
end

H.test("série : charge utile valide conservée telle que le serveur l'envoie", function()
	local v = StreakModel.normalize(streakPayload())
	H.eq(v.count, 3)
	H.eq(v.position, 4)
	H.eq(v.nextReward, 100)
	H.eq(#v.rewards, 7)
	H.eq(v.rewards[7], 250)
	H.eq(v.resetAt, 1000)
	H.ok(StreakModel.canClaim(v))
end)

H.test("série : formes invalides = nil (état erreur), jamais de crash", function()
	H.eq(StreakModel.normalize(nil), nil)
	H.eq(StreakModel.normalize("x"), nil)
	H.eq(StreakModel.normalize({}), nil)
	H.eq(StreakModel.normalize({ rewards = {} }), nil)
	H.eq(StreakModel.normalize(streakPayload({ rewards = { 50, "a", 80 } })), nil)
	H.eq(StreakModel.normalize(streakPayload({ rewards = { 50, 0 / 0 } })), nil)
end)

H.test("série : bornes (position, montants, jours, 7 pastilles maximum)", function()
	local v = StreakModel.normalize(streakPayload({ position = 99, count = -5, nextReward = 1e300, rewards = { 1, 2, 3, 4, 5, 6, 7, 8, 9 }, resetAt = 0 / 0 }))
	H.eq(#v.rewards, 7)
	H.eq(v.position, 7)
	H.eq(v.count, 0)
	H.eq(v.nextReward, StreakModel.MaxShown)
	H.eq(v.resetAt, nil)
	local w = StreakModel.normalize(streakPayload({ position = -3, rewards = { -10, 1e300 } }))
	H.eq(w.position, 1)
	H.eq(w.rewards[1], 0)
	H.eq(w.rewards[2], StreakModel.MaxShown)
end)

H.test("série : pastilles done / today / upcoming selon la position serveur ; réclamé = bouton inactif", function()
	local slots = StreakModel.slots(StreakModel.normalize(streakPayload()))
	H.eq(#slots, 7)
	H.eq(slots[3].state, "done")
	H.eq(slots[4].state, "today")
	H.eq(slots[5].state, "upcoming")
	H.eq(slots[4].reward, 100)
	H.eq(#StreakModel.slots(nil), 0)
	H.ok(not StreakModel.canClaim(StreakModel.normalize(streakPayload({ claimedToday = true }))))
	H.ok(not StreakModel.canClaim(nil))
end)

H.test("série : expiration du compte à rebours", function()
	local v = StreakModel.normalize(streakPayload({ resetAt = 1000 }))
	H.ok(not StreakModel.expired(v, 999))
	H.ok(StreakModel.expired(v, 1000))
	H.ok(not StreakModel.expired(StreakModel.normalize(streakPayload({ resetAt = "x" })), 5000))
end)

H.test("ClaimStreak : succès = pièces bornées ; tout le reste = échec sans montant", function()
	local ok = StreakModel.normalizeClaim({ ok = true, granted = { coins = 80 } })
	H.ok(ok.ok)
	H.eq(ok.coins, 80)
	H.eq(StreakModel.normalizeClaim({ ok = true, granted = { coins = 1e300 } }).coins, StreakModel.MaxShown)
	H.eq(StreakModel.normalizeClaim({ ok = true }).coins, 0)
	local dup = StreakModel.normalizeClaim({ ok = false, reason = "already_claimed", granted = { coins = 500 } })
	H.ok(not dup.ok)
	H.eq(dup.reason, "already_claimed")
	H.eq(dup.coins, 0)
	H.eq(StreakModel.normalizeClaim({ ok = false, reason = "pirate" }).reason, "error")
	H.eq(StreakModel.normalizeClaim(nil).reason, "error")
	H.eq(StreakModel.normalizeClaim("ok").reason, "error")
	H.ok(not StreakModel.normalizeClaim({ ok = "true" }).ok)
end)

H.test("MissionClaimed : montants réels bornés, ordre fixe, échec sans montant", function()
	local e = StreakModel.normalizeClaimed({ id = "daily.descents_3", ok = true, granted = { coins = 120.7, xp = 40, tokens = -2, reputation = 1e300, junk = 5 } })
	H.eq(e.granted.coins, 120)
	H.eq(e.granted.tokens, 0)
	H.eq(e.granted.reputation, StreakModel.MaxShown)
	local parts = StreakModel.grantedParts(e.granted)
	H.eq(#parts, 3)
	H.eq(parts[1].key, "coins")
	H.eq(parts[2].key, "xp")
	H.eq(parts[3].key, "reputation")
	H.eq(StreakModel.grantedParts(e.granted, 0.5)[1].amount, 60)
	H.eq(StreakModel.grantedParts(e.granted, 7)[1].amount, 120)
	local bad = StreakModel.normalizeClaimed({ id = "x", ok = false, reason = "not_ready", granted = { coins = 999 } })
	H.ok(not bad.ok)
	H.eq(bad.granted.coins, 0)
	H.eq(StreakModel.normalizeClaimed({ ok = true }), nil)
	H.eq(StreakModel.normalizeClaimed({ id = string.rep("a", 65), ok = true }), nil)
	H.eq(StreakModel.normalizeClaimed(12), nil)
end)

H.test("MissionReady : id et titleKey courts requis", function()
	local r = StreakModel.normalizeReady({ id = "daily.a", kind = "daily", titleKey = "mission.daily.a.title", reward = { coins = 1 } })
	H.eq(r.titleKey, "mission.daily.a.title")
	H.eq(StreakModel.normalizeReady({ id = "a" }), nil)
	H.eq(StreakModel.normalizeReady({ id = "a", titleKey = 5 }), nil)
	H.eq(StreakModel.normalizeReady({ id = "a", titleKey = string.rep("k", 97) }), nil)
	H.eq(StreakModel.normalizeReady(nil), nil)
end)

local function book()
	return {
		entries = {
			{ id = "a", nameKey = "poi.a.name", sector = "debutant", category = "spot", discovered = true, reward = 130 },
			{ id = "b", nameKey = "poi.secret.name", sector = "debutant", category = "spot", discovered = false, reward = 150, pos = { X = 1, Y = 2, Z = 3 } },
			{ id = "c", nameKey = "poi.c.name", sector = "melezes", discovered = false, reward = 300 },
		},
		found = 1,
		total = 3,
	}
end

H.test("carnet : groupes par secteur dans l'ordre serveur, compteurs et fraction", function()
	local v = DiscoveriesModel.normalize(book())
	H.eq(#v.entries, 3)
	H.eq(#v.sectors, 2)
	H.eq(v.sectors[1].sector, "debutant")
	H.eq(v.sectors[1].found, 1)
	H.eq(v.sectors[1].total, 2)
	H.eq(v.sectors[2].sector, "melezes")
	H.eq(v.found, 1)
	H.eq(v.total, 3)
	H.ok(math.abs(DiscoveriesModel.fraction(v) - 1 / 3) < 1e-9)
end)

H.test("carnet : un point non découvert ne divulgue ni nom ni position", function()
	local v = DiscoveriesModel.normalize(book())
	for _, e in v.entries do
		if not e.discovered then
			H.eq(e.nameKey, nil, e.id)
			H.eq((e :: any).pos, nil, e.id)
		end
	end
	H.eq(v.entries[1].nameKey, "poi.a.name")
end)

H.test("carnet : entrées invalides ignorées, bornes, secteur manquant = other", function()
	local v = DiscoveriesModel.normalize({
		entries = { "x", { id = 5 }, { id = "ok", discovered = true, nameKey = "poi.ok.name", reward = -4 }, { id = string.rep("z", 65) } },
		found = 99,
		total = 1e300,
	})
	H.eq(#v.entries, 1)
	H.eq(v.entries[1].sector, DiscoveriesModel.OtherSector)
	H.eq(v.entries[1].reward, 0)
	H.eq(v.total, DiscoveriesModel.MaxShown)
	H.ok(v.found <= v.total)
	local many = {}
	for i = 1, 500 do
		many[i] = { id = "p" .. i, discovered = false }
	end
	H.eq(#DiscoveriesModel.normalize({ entries = many }).entries, DiscoveriesModel.MaxEntries)
	local w = DiscoveriesModel.normalize({ entries = { { id = "a", discovered = true } }, found = 5, total = 0 })
	H.ok(w.found <= w.total)
end)

H.test("carnet : formes invalides = nil ; vide accepté ; fraction sûre", function()
	H.eq(DiscoveriesModel.normalize(nil), nil)
	H.eq(DiscoveriesModel.normalize({}), nil)
	H.eq(DiscoveriesModel.normalize({ entries = 3 }), nil)
	local empty = DiscoveriesModel.normalize({ entries = {} })
	H.eq(#empty.entries, 0)
	H.eq(DiscoveriesModel.fraction(empty), 0)
	H.eq(DiscoveriesModel.fraction(nil), 0)
end)

H.test("carnet : clés de locale avec repli générique", function()
	local has = function(k)
		return k == "poi.a.name" or k == "ui.map.sector_debutant.label"
	end
	H.eq(DiscoveriesModel.nameKey({ discovered = true, nameKey = "poi.a.name" }, has), "poi.a.name")
	H.eq(DiscoveriesModel.nameKey({ discovered = true, nameKey = "poi.zzz.name" }, has), "ui.map.book_found.label")
	H.eq(DiscoveriesModel.nameKey({ discovered = false, nameKey = "poi.a.name" }, has), "ui.map.book_found.label")
	H.eq(DiscoveriesModel.sectorKey("debutant", has), "ui.map.sector_debutant.label")
	H.eq(DiscoveriesModel.sectorKey("inconnu", has), "ui.map.sector_other.label")
	H.eq(DiscoveriesModel.sectorKey("a.b", has), "ui.map.sector_other.label")
	H.eq(DiscoveriesModel.sectorKey(nil, has), "ui.map.sector_other.label")
end)

H.finish("ui_economy_views")
