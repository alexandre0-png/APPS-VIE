-- Tests des modèles purs Succès / Saisons passées / Événements en direct (Interface).
-- Charges utiles non fiables : formes invalides, bornes, clés hostiles, noms de joueurs ; aucun calcul de récompense côté client.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local LocaleUI = require("../src/ReplicatedStorage/Config/LocaleUI")
local Achievements = require("../src/ReplicatedStorage/Config/Achievements")
local AchievementsModel = require("../src/ReplicatedStorage/Shared/UI/AchievementsModel")
local PastRewardsModel = require("../src/ReplicatedStorage/Shared/UI/PastRewardsModel")
local LiveModel = require("../src/ReplicatedStorage/Shared/UI/LiveModel")
local ShopModel = require("../src/ReplicatedStorage/Shared/UI/ShopModel")
local Items = require("../src/ReplicatedStorage/Config/Items")
local LiveEvents = require("../src/ReplicatedStorage/Config/LiveEvents")
local Text = require("../src/ReplicatedStorage/Shared/UI/Text")

Locale.merge(LocaleUI)

local function ach(over)
	local e = { id = "first_descent", titleKey = "ach.first_descent.title", descKey = "ach.first_descent.desc", progress = 0, target = 1, done = false, item = "board_x" }
	for k, v in over or {} do
		e[k] = v
	end
	return e
end

-- Succès ------------------------------------------------------------------------------------------------------------
H.test("succès : liste valide conservée dans l'ordre serveur, compte des terminés", function()
	local v =
		AchievementsModel.normalize({ list = { ach(), ach({ id = "descents_50", titleKey = "ach.descents_50.title", descKey = "ach.descents_50.desc", progress = 50, target = 50, done = true }) } })
	H.eq(v.total, 2)
	H.eq(v.doneCount, 1)
	H.eq(v.list[1].id, "first_descent")
	H.eq(v.list[2].done, true)
	H.eq(AchievementsModel.fraction(v.list[2]), 1)
	H.eq(AchievementsModel.fraction({ done = false, progress = 1, target = 4 }), 0.25)
end)

H.test("succès : formes invalides = nil ; liste vide = total 0 (état vide)", function()
	H.eq(AchievementsModel.normalize(nil), nil)
	H.eq(AchievementsModel.normalize("x"), nil)
	H.eq(AchievementsModel.normalize({}), nil)
	H.eq(AchievementsModel.normalize({ list = "x" }), nil)
	H.eq(AchievementsModel.normalize({ list = {} }).total, 0)
end)

H.test("succès : entrées hostiles ignorées (clé hors motif, id, cible, doublon, type)", function()
	local v = AchievementsModel.normalize({
		list = {
			ach({ titleKey = "mission.x.title" }),
			ach({ descKey = "ach.x.title" }),
			ach({ titleKey = "ach..title" }),
			ach({ titleKey = "ach.a b.title" }),
			ach({ id = "bad id!" }),
			ach({ id = string.rep("a", 60) }),
			ach({ target = 0 }),
			ach({ target = 0 / 0 }),
			ach({ target = "5" }),
			"x",
			42,
			ach({ id = "ok_one" }),
			ach({ id = "ok_one" }),
		},
	})
	H.eq(v.total, 1)
	H.eq(v.list[1].id, "ok_one")
end)

H.test("succès : bornes (progression > cible, négative, NaN, item invalide, 60 entrées maximum)", function()
	local v = AchievementsModel.normalize({
		list = {
			ach({ progress = 99, target = 5 }),
			ach({ id = "b", progress = -4, target = 5 }),
			ach({ id = "c", progress = 0 / 0, target = 5, item = 12 }),
			ach({ id = "d", target = 1e300, item = string.rep("x", 90) }),
		},
	})
	H.eq(v.list[1].progress, 5)
	H.eq(v.list[2].progress, 0)
	H.eq(v.list[3].progress, 0)
	H.eq(v.list[3].item, nil)
	H.eq(v.list[4].target, AchievementsModel.MaxValue)
	H.eq(v.list[4].item, nil)
	local many = {}
	for i = 1, 100 do
		table.insert(many, ach({ id = "a" .. i }))
	end
	H.eq(AchievementsModel.normalize({ list = many }).total, AchievementsModel.MaxEntries)
	-- terminé : la barre est pleine même si le serveur n'a pas poussé la progression jusqu'à la cible
	local done = AchievementsModel.normalize({ list = { ach({ progress = 0, target = 3, done = true }) } })
	H.eq(done.list[1].progress, 3)
end)

H.test("succès : AchievementUnlocked validé (motifs, delivered booléen strict)", function()
	local u = AchievementsModel.normalizeUnlocked({ id = "first_descent", titleKey = "ach.first_descent.title", descKey = "ach.first_descent.desc", item = "board_x", delivered = true })
	H.eq(u.id, "first_descent")
	H.eq(u.delivered, true)
	H.eq(u.item, "board_x")
	H.eq(AchievementsModel.normalizeUnlocked({ id = "a", titleKey = "ach.a.title", delivered = "yes" }).delivered, false)
	H.eq(AchievementsModel.normalizeUnlocked({ id = "a", titleKey = "ach.a.title", descKey = "x" }).descKey, nil)
	H.eq(AchievementsModel.normalizeUnlocked({ id = "a", titleKey = "mission.a.title" }), nil)
	H.eq(AchievementsModel.normalizeUnlocked({ id = "a", titleKey = "ach.a.desc" }), nil)
	H.eq(AchievementsModel.normalizeUnlocked({ id = "", titleKey = "ach.a.title" }), nil)
	H.eq(AchievementsModel.normalizeUnlocked(nil), nil)
	H.eq(AchievementsModel.normalizeUnlocked("x"), nil)
end)

H.test("succès : chaque succès de la config a titre et description traduits (6 langues) et passe le motif", function()
	local n = 0
	for _, def in Achievements.List or Achievements do
		if type(def) == "table" and type(def.id) == "string" then
			n += 1
			local t, d = "ach." .. def.id .. ".title", "ach." .. def.id .. ".desc"
			H.ok(AchievementsModel.validTitleKey(t) and AchievementsModel.validDescKey(d), def.id)
			H.ok(Locale.Strings[t] ~= nil and Locale.Strings[d] ~= nil, "texte manquant : " .. def.id)
		end
	end
	H.ok(n >= 20, "succès de la config introuvables : " .. n)
end)

-- Saisons passées ---------------------------------------------------------------------------------------------------
local function past(over)
	local e = { key = "1:free:3", season = 1, track = "free", tier = 3, reward = { coins = 100 } }
	for k, v in over or {} do
		e[k] = v
	end
	return e
end

H.test("saisons passées : entrées valides, triées (saison, piste, palier), récompense pièces ou objet", function()
	local list = PastRewardsModel.normalize({
		past({ key = "2:premium:1", season = 2, track = "premium", tier = 1, reward = { item = "board_x" } }),
		past(),
		past({ key = "1:free:2", tier = 2, reward = { coins = 50.7 } }),
	})
	H.eq(#list, 3)
	H.eq(list[1].key, "1:free:2")
	H.eq(list[1].reward.coins, 50)
	H.eq(list[2].key, "1:free:3")
	H.eq(list[3].key, "2:premium:1")
	H.eq(list[3].reward.item, "board_x")
end)

H.test("saisons passées : entrées hostiles ou incohérentes ignorées, jamais d'erreur", function()
	H.eq(#PastRewardsModel.normalize(nil), 0)
	H.eq(#PastRewardsModel.normalize("x"), 0)
	H.eq(#PastRewardsModel.normalize({ 1, "a", true }), 0)
	local list = PastRewardsModel.normalize({
		past({ key = "1:gold:3", track = "gold" }), -- piste inconnue
		past({ key = "x:free:3" }),
		past({ key = "1:free:" }),
		past({ key = "0:free:3", season = 0 }),
		past({ key = "1:free:0", tier = 0 }),
		past({ key = "1:free:9999", tier = 9999 }),
		past({ key = "1:free:3;DROP" }),
		past({ key = string.rep("1", 30) .. ":free:3" }),
		past({ key = 12 }),
		past({ season = 2 }), -- clé et champs incohérents
		past({ tier = 4 }),
		past({ track = "premium" }),
		past({ reward = {} }),
		past({ reward = { coins = -5 } }),
		past({ reward = { coins = 0 / 0 } }),
		past({ reward = { item = 12 } }),
		past({ season = 0 / 0 }),
		past(), -- seule entrée valide
		past(), -- doublon
	})
	H.eq(#list, 1)
	H.eq(list[1].key, "1:free:3")
end)

H.test("saisons passées : bornes (100 entrées), montants plafonnés, clé <= 24 caractères", function()
	local many = {}
	for t = 1, 150 do
		table.insert(many, past({ key = "1:free:" .. t, tier = t }))
	end
	H.eq(#PastRewardsModel.normalize(many), PastRewardsModel.MaxEntries - 0)
	H.eq(PastRewardsModel.normalize({ past({ reward = { coins = 1e300 } }) })[1].reward.coins, 1e9)
	H.eq(PastRewardsModel.parseKey("12:premium:50"), 12)
	H.eq(PastRewardsModel.parseKey(string.rep("9", 25) .. ":free:1"), nil)
end)

H.test("saisons passées : clé d'erreur season.err.*, repli générique ; retrait local après succès", function()
	local function known(key)
		return Locale.Strings[key] ~= nil
	end
	H.eq(PastRewardsModel.errorKey("bad_key", known), "season.err.bad_key")
	H.eq(PastRewardsModel.errorKey("claimed", known), "season.err.claimed")
	H.eq(PastRewardsModel.errorKey("season.err.locked", known), "season.err.locked")
	H.eq(PastRewardsModel.errorKey("nope_xyz", known), "ui.common.error.body")
	H.eq(PastRewardsModel.errorKey(nil, known), "ui.common.error.body")
	H.eq(PastRewardsModel.errorKey("a b", known), "ui.common.error.body")
	local list = PastRewardsModel.normalize({ past(), past({ key = "1:free:4", tier = 4 }) })
	local rest = PastRewardsModel.without(list, "1:free:3")
	H.eq(#rest, 1)
	H.eq(rest[1].key, "1:free:4")
	H.eq(#list, 2) -- liste d'origine intacte
end)

-- Événements en direct ----------------------------------------------------------------------------------------------
local NOW = 1_800_000_000

local function livePayload(over)
	local p = {
		now = NOW,
		xpWeekend = { active = true, startAt = NOW - 3600, endAt = NOW + 7200, multiplier = 2, nameKey = "live.xp_weekend.name" },
		daily = { nameKey = "live.daily_challenge.name", trackId = "verte_ecureuils", endsAt = NOW + 3600, done = false, claimed = false, reward = { coins = 80, xp = 80 } },
		weekly = {
			nameKey = "live.weekly_race.name",
			trackId = "verte_ecureuils",
			week = 12,
			startsAt = NOW - 86400,
			endsAt = NOW + 86400,
			best = 83.456,
			claimed = false,
			rank = 7,
			board = {
				{ rank = 1, userId = 11, name = "Alice", seconds = 60.1 },
				{ rank = 2, userId = 12, name = "Bob", seconds = 61.2 },
				{ rank = 3, userId = 13, name = "Chloé", seconds = 62.3 },
				{ rank = 4, userId = 14, name = "Dan", seconds = 63.4 },
				{ rank = 5, userId = 15, name = "Eve", seconds = 64.5 },
				{ rank = 6, userId = 16, name = "Fay", seconds = 65.6 },
				{ rank = 7, userId = 99, name = "Moi", seconds = 83.456 },
			},
			reward = { coins = 200, xp = 150 },
		},
	}
	for k, v in over or {} do
		p[k] = v
	end
	return p
end

H.test("direct : charge utile valide conservée telle que le serveur l'envoie", function()
	local v = LiveModel.normalize(livePayload())
	H.eq(v.xpWeekend.multiplier, 2)
	H.eq(v.xpWeekend.endAt, NOW + 7200)
	H.eq(v.daily.trackId, "verte_ecureuils")
	H.eq(v.daily.reward.coins, 80)
	H.eq(v.weekly.best, 83.456)
	H.eq(v.weekly.rank, 7)
	H.eq(#v.weekly.board, 7)
	H.ok(not LiveModel.isEmpty(v))
end)

H.test("direct : formes invalides = nil ; événement absent ou illisible = clé absente, jamais de date inventée", function()
	H.eq(LiveModel.normalize(nil), nil)
	H.eq(LiveModel.normalize("x"), nil)
	local v = LiveModel.normalize({ now = NOW })
	H.eq(v.xpWeekend, nil)
	H.eq(v.daily, nil)
	H.eq(v.weekly, nil)
	H.ok(LiveModel.isEmpty(v))
	H.ok(LiveModel.isEmpty(nil))
	-- hors fenêtre sans prochaine date : carte absente (pas de compte à rebours ni de date inventés)
	H.eq(LiveModel.normalize(livePayload({ xpWeekend = { active = false, multiplier = 2, nameKey = "live.xp_weekend.name" } })).xpWeekend, nil)
	-- actif sans date de fin : actif mais sans fin connue
	local open = LiveModel.normalize(livePayload({ xpWeekend = { active = true, multiplier = 2, nameKey = "live.xp_weekend.name" } })).xpWeekend
	H.eq(open.endAt, nil)
	H.eq(LiveModel.xpState(open, NOW), "active")
	-- multiplicateur <= 1, NaN, clé hors motif, fenêtre inversée
	for _, bad in
		{
			{ active = true, endAt = NOW + 5, multiplier = 1, nameKey = "live.xp_weekend.name" },
			{ active = true, endAt = NOW + 5, multiplier = 0 / 0, nameKey = "live.xp_weekend.name" },
			{ active = true, endAt = NOW + 5, multiplier = 2, nameKey = "ui.common.error.body" },
			{ active = true, startAt = NOW, endAt = NOW - 5, multiplier = 2, nameKey = "live.xp_weekend.name" },
		}
	do
		H.eq(LiveModel.normalize(livePayload({ xpWeekend = bad })).xpWeekend, nil)
	end
	H.eq(LiveModel.normalize(livePayload({ daily = { nameKey = "x" } })).daily, nil)
	H.eq(LiveModel.normalize(livePayload({ weekly = 5 })).weekly, nil)
end)

H.test("direct : bornes (multiplicateur plafonné, montants, temps, piste hostile, 20 places)", function()
	local v = LiveModel.normalize(livePayload({ xpWeekend = { active = true, endAt = NOW + 5, multiplier = 1e9, nameKey = "live.xp_weekend.name" } }))
	H.eq(v.xpWeekend.multiplier, LiveModel.MaxMultiplier)
	local d =
		LiveModel.normalize(livePayload({ daily = { nameKey = "live.daily_challenge.name", trackId = "a/b c", endsAt = 0 / 0, done = "yes", claimed = 1, reward = { coins = -3, xp = 1e300 } } })).daily
	H.eq(d.trackId, nil)
	H.eq(d.endsAt, nil)
	H.eq(d.done, false)
	H.eq(d.claimed, false)
	H.eq(d.reward.coins, 0)
	H.eq(d.reward.xp, LiveModel.MaxAmount)
	local board = {}
	for i = 1, 50 do
		table.insert(board, { rank = i, userId = i, name = "P" .. i, seconds = 60 + i })
	end
	H.eq(#LiveModel.normalize(livePayload({ weekly = { nameKey = "live.weekly_race.name", board = board } })).weekly.board, LiveModel.BoardMax)
	local w = LiveModel.normalize(livePayload({
		weekly = {
			nameKey = "live.weekly_race.name",
			best = 99999,
			rank = -3,
			board = {
				{ rank = 1, userId = 1, name = "A", seconds = 0 },
				{ rank = 1, userId = 2, name = "B", seconds = 5 },
				{ rank = 1, userId = 3, name = "C", seconds = 6 },
				{ rank = 2, userId = -1, name = "D", seconds = 7 },
				"x",
			},
		},
	})).weekly
	H.eq(w.best, nil)
	H.eq(w.rank, nil)
	H.eq(#w.board, 1) -- doublon de rang, temps nul, id négatif, type invalide ignorés
	H.eq(w.board[1].name, "B")
end)

H.test("direct : défi terminé non réclamé = seul cas réclamable ; réclamé implique terminé", function()
	local function daily(done, claimed)
		return LiveModel.normalize(livePayload({ daily = { nameKey = "live.daily_challenge.name", done = done, claimed = claimed, reward = {} } })).daily
	end
	H.eq(LiveModel.dailyState(daily(false, false)), "progress")
	H.eq(LiveModel.dailyState(daily(true, false)), "done")
	H.eq(LiveModel.dailyState(daily(true, true)), "claimed")
	H.eq(LiveModel.dailyState(daily(false, true)), "claimed")
	H.ok(not LiveModel.canClaimDaily(daily(false, false)))
	H.ok(LiveModel.canClaimDaily(daily(true, false)))
	H.ok(not LiveModel.canClaimDaily(daily(true, true)))
	local v = LiveModel.normalize(livePayload())
	H.ok(LiveModel.canClaimWeekly(v.weekly)) -- un temps existe, rien réclamé
	v.weekly.claimed = true
	H.ok(not LiveModel.canClaimWeekly(v.weekly))
	local none = LiveModel.normalize(livePayload({ weekly = { nameKey = "live.weekly_race.name" } })).weekly
	H.ok(not LiveModel.canClaimWeekly(none))
end)

H.test("direct : état du week-end (actif / prochain / terminé) selon l'horloge, jamais de décompte sans date", function()
	local active = LiveModel.normalize(livePayload()).xpWeekend
	H.eq(LiveModel.xpState(active, NOW), "active")
	H.eq(LiveModel.xpState(active, NOW + 7200), "over") -- fin atteinte : plus actif
	local soon = LiveModel.normalize(livePayload({ xpWeekend = { active = false, startAt = NOW + 1000, endAt = NOW + 5000, multiplier = 2, nameKey = "live.xp_weekend.name" } })).xpWeekend
	H.eq(LiveModel.xpState(soon, NOW), "soon")
	H.eq(LiveModel.xpState(soon, NOW + 1000), "over")
end)

H.test("direct : classement top 5 + ligne du joueur détachée, ligne surlignée par isSelf", function()
	local w = LiveModel.normalize(livePayload()).weekly
	local rows = LiveModel.boardRows(w, 99)
	H.eq(#rows, 6)
	H.eq(rows[5].rank, 5)
	H.ok(not rows[5].isSelf)
	H.eq(rows[6].rank, 7)
	H.ok(rows[6].isSelf and rows[6].gap)
	local top = LiveModel.boardRows(w, 11)
	H.eq(#top, 5)
	H.ok(top[1].isSelf and not top[1].gap)
	H.eq(#LiveModel.boardRows(w, nil), 5)
	H.eq(#LiveModel.boardRows({ board = {} }, 1), 0)
end)

H.test("direct : noms de joueurs nettoyés et tronqués par caractères (UTF-8 entier), jamais interprétés", function()
	H.eq(LiveModel.cleanName("Alice"), "Alice")
	H.eq(LiveModel.cleanName(nil), "?")
	H.eq(LiveModel.cleanName(42), "?")
	H.eq(LiveModel.cleanName(""), "?")
	H.eq(LiveModel.cleanName("  \n\t "), "?")
	H.eq(LiveModel.cleanName("a\nb\tc\0d"), "a b c d")
	H.eq(LiveModel.cleanName("<b>Gras</b>"), "<b>Gras</b>") -- texte simple : le widget n'active jamais RichText
	local long = LiveModel.cleanName(string.rep("é", 40))
	H.eq(utf8.len(long), LiveModel.NameMax)
	H.eq(string.sub(long, -3), "…")
	H.ok(utf8.len(long) ~= nil, "UTF-8 valide")
	local emoji = LiveModel.cleanName(string.rep("😀", 30))
	H.ok(utf8.len(emoji) == LiveModel.NameMax, "emoji non coupés")
	H.eq(LiveModel.cleanName(string.rep("a", 16)), string.rep("a", 16))
	H.eq(utf8.len(LiveModel.cleanName(string.rep("a", 17))), 16)
	-- octets invalides : retirés, jamais d'erreur
	H.ok(utf8.len(LiveModel.cleanName("ab\255\254cd")) ~= nil)
	-- coupe à 80 octets au milieu d'un caractère : le nom reste du UTF-8 valide
	H.ok(utf8.len(LiveModel.cleanName(string.rep("x", 79) .. "é" .. "zzz")) ~= nil)
end)

H.test("direct : réponse de ClaimLive (une table), raisons connues, montants bornés", function()
	local ok = LiveModel.normalizeClaim({ ok = true, granted = { coins = 80, xp = 80 } })
	H.ok(ok.ok)
	H.eq(ok.granted.coins, 80)
	H.eq(LiveModel.normalizeClaim({ ok = true }).granted.xp, 0)
	for _, r in LiveModel.Reasons do
		H.eq(LiveModel.normalizeClaim({ ok = false, reason = r }).reason, r)
	end
	H.eq(LiveModel.normalizeClaim({ ok = false, reason = "boom" }).reason, nil)
	H.eq(LiveModel.normalizeClaim({ ok = "true" }).ok, false)
	H.eq(LiveModel.normalizeClaim(nil).ok, false)
	H.eq(LiveModel.normalizeClaim(true).ok, false)
	H.eq(LiveModel.normalizeClaim({ ok = true, granted = { coins = 1e300, xp = -4 } }).granted.coins, LiveModel.MaxAmount)
	local function known(key)
		return Locale.Strings[key] ~= nil
	end
	for _, r in { "not_done", "claimed", "grant_failed", "unavailable", "not_loaded" } do
		H.eq(LiveModel.reasonKey(r, known), "ui.live.err." .. r .. ".body")
	end
	H.eq(LiveModel.reasonKey("bad_kind", known), "ui.common.error.body")
	H.eq(LiveModel.reasonKey(nil, known), "ui.common.error.body")
end)

H.test("direct : LiveReady validé", function()
	H.eq(LiveModel.normalizeReady(nil), nil)
	H.eq(LiveModel.normalizeReady("x"), nil)
	H.eq(LiveModel.normalizeReady({}), nil)
	H.eq(LiveModel.normalizeReady({ daily = false }), nil)
	H.ok(LiveModel.normalizeReady({ daily = true }).daily)
	H.ok(not LiveModel.normalizeReady({ daily = true }).weekly)
	H.ok(LiveModel.normalizeReady({ weekly = { best = 61.2 } }).weekly)
end)

H.test("direct : formats (temps de course, multiplicateur, date UTC)", function()
	H.eq(LiveModel.formatSeconds(83.456), "1:23.46")
	H.eq(LiveModel.formatSeconds(45.12), "0:45.12")
	H.eq(LiveModel.formatSeconds(5), "0:05.00")
	H.eq(LiveModel.formatSeconds(3600), "60:00.00")
	H.eq(LiveModel.formatSeconds(-1), "–")
	H.eq(LiveModel.formatSeconds(0 / 0), "–")
	H.eq(LiveModel.formatMultiplier(2, "fr"), "2")
	H.eq(LiveModel.formatMultiplier(1.5, "fr"), "1,5")
	H.eq(LiveModel.formatMultiplier(1.5, "en"), "1.5")
	H.eq(LiveModel.formatMultiplier(1.25, "de"), "1,25")
	H.eq(LiveModel.formatMultiplier(0 / 0, "en"), "1")
	H.eq(LiveModel.formatDate(0), nil)
	H.eq(LiveModel.formatDate(nil), nil)
	H.eq(LiveModel.formatDate("x"), nil)
	H.eq(LiveModel.formatDate(86400), "1970-01-02 00:00 UTC")
end)

-- Textes ------------------------------------------------------------------------------------------------------------
H.test("textes : clés ui.ach / ui.live / saisons passées présentes dans les 6 langues, mêmes marqueurs", function()
	local keys = {
		"ui.profile.tab_info.btn",
		"ui.profile.tab_ach.btn",
		"ui.ach.count.label",
		"ui.ach.done.tag",
		"ui.ach.progress.tag",
		"ui.ach.reward.label",
		"ui.ach.unlocked.label",
		"ui.ach.empty.body",
		"ui.ach.error.body",
		"ui.season.past.label",
		"ui.season.past_row.label",
		"ui.live.section.label",
		"ui.live.mult.label",
		"ui.live.active.tag",
		"ui.live.progress.tag",
		"ui.live.done.tag",
		"ui.live.ends.label",
		"ui.live.starts.label",
		"ui.live.reward.label",
		"ui.live.granted.label",
		"ui.live.claim.btn",
		"ui.live.track.label",
		"ui.live.best.label",
		"ui.live.nobest.label",
		"ui.live.rank.label",
		"ui.live.board.label",
		"ui.live.board_empty.label",
		"ui.live.you.tag",
		"ui.live.empty.body",
		"ui.live.error.body",
		"ui.live.daily_ready.label",
		"ui.live.weekly_ready.label",
		"ui.live.lastweek.label",
		"ui.live.lastweek_old.label",
		"ui.live.lastweek_empty.body",
		"ui.live.lastweek_settling.body",
		"ui.live.lastweek_unavailable.body",
		"ui.live.lastweek_outside.hint",
		"ui.live.lastweek_reward.label",
		"ui.live.lastweek_items.label",
		"ui.live.lastweek_more.label",
		"ui.live.lastweek_granted.hint",
		"ui.live.lastweek_granted_items.hint",
		"title.weekly_champion",
		"live.xp_weekend.name",
		"live.daily_challenge.name",
		"live.weekly_race.name",
		"season.err.bad_key",
		"ui.events.soon.tag",
		"ui.events.ended.tag",
		"ui.season.claimed.tag",
		"ui.season.claim.btn",
	}
	for _, r in LiveModel.Reasons do
		if r ~= "bad_kind" then
			table.insert(keys, "ui.live.err." .. r .. ".body")
		end
	end
	for _, key in keys do
		local e = Locale.Strings[key]
		H.ok(e ~= nil, "clé absente : " .. key)
		local markers = nil
		for _, lang in Locale.Languages do
			H.ok(type(e[lang]) == "string" and #e[lang] > 0, key .. " " .. lang)
			local found = {}
			for m in string.gmatch(e[lang], "{(%w+)}") do
				table.insert(found, m)
			end
			table.sort(found)
			local joined = table.concat(found, ",")
			markers = markers or joined
			H.eq(joined, markers, key .. " " .. lang .. " marqueurs")
		end
	end
end)

H.test("écrans : noms de joueurs jamais en RichText, aucune récompense calculée côté client", function()
	for _, path in
		{
			"src/StarterPlayer/StarterPlayerScripts/UIController/Screens/EventsScreen.luau",
			"src/StarterPlayer/StarterPlayerScripts/UIController/Screens/ProfileScreen.luau",
			"src/StarterPlayer/StarterPlayerScripts/UIController/Screens/SeasonScreen.luau",
		}
	do
		local code = string.gsub(fs.readFile(path), "%-%-[^\n]*", "")
		H.ok(string.find(code, "rich%s*=%s*true") == nil, path .. " : RichText activé")
		H.ok(string.find(code, "FireServer") == nil, path .. " : envoi direct (le client n'envoie que via Net.invoke)")
	end
	local events = fs.readFile("src/StarterPlayer/StarterPlayerScripts/UIController/Screens/EventsScreen.luau")
	H.ok(string.find(events, 'Net.invoke("ClaimLive", kind)', 1, true) ~= nil)
	H.ok(string.find(events, '"daily"', 1, true) ~= nil and string.find(events, '"weekly"', 1, true) ~= nil)
	local season = fs.readFile("src/StarterPlayer/StarterPlayerScripts/UIController/Screens/SeasonScreen.luau")
	H.ok(string.find(season, 'Net.invoke("SeasonClaimPast", key)', 1, true) ~= nil)
end)

-- Récompense de rang de la semaine écoulée (carte « Votre rang de la semaine dernière ») -------------------------------
local function lastWeekPayload(over)
	local lw = {
		status = "ready",
		week = 2900,
		trackId = "verte_ecureuils",
		best = 83.456,
		startsAt = NOW - 8 * 86400,
		endsAt = NOW - 86400,
		availableAt = NOW - 82800,
		rank = 2,
		tier = "top3",
		reward = { coins = 100, items = { "badge_weekly_podium" } },
		more = 0,
	}
	for k, v in over or {} do
		lw[k] = v
	end
	return lw
end

H.test("rang : carte lue telle que le serveur l'envoie, absente = état vide, aucun calcul côté client", function()
	local v = LiveModel.normalize(livePayload({ lastWeek = lastWeekPayload() }))
	local lw = v.lastWeek
	H.ok(lw.status == "ready" and lw.rank == 2 and lw.tier == "top3" and lw.reward.coins == 100 and lw.reward.items[1] == "badge_weekly_podium" and lw.best == 83.456, "valeurs du serveur")
	H.ok(LiveModel.canClaimRank(lw), "prête : réclamable")
	H.ok(not LiveModel.canClaimRank(LiveModel.normalize(livePayload({ lastWeek = lastWeekPayload({ status = "settling" }) })).lastWeek), "rangs pas définitifs : pas de bouton")
	H.ok(not LiveModel.canClaimRank(LiveModel.normalize(livePayload({ lastWeek = lastWeekPayload({ status = "unavailable" }) })).lastWeek), "classement illisible : pas de bouton")
	H.eq(LiveModel.canClaimRank(nil), false)
	H.eq(LiveModel.normalize(livePayload()).lastWeek, nil, "absente = nil (état vide)")
	local only = LiveModel.normalize({ now = NOW, lastWeek = lastWeekPayload() })
	H.ok(not LiveModel.isEmpty(only), "une carte de rang seule suffit à afficher la section")
end)

H.test("rang : charge utile hostile ignorée ou ramenée à un état sûr, jamais d'erreur", function()
	local function norm(over)
		return LiveModel.normalize(livePayload({ lastWeek = over })).lastWeek
	end
	for _, bad in
		{
			"x",
			12,
			true,
			{},
			lastWeekPayload({ status = "boom" }),
			lastWeekPayload({ status = 5 }),
			lastWeekPayload({ best = 0 }),
			lastWeekPayload({ best = 1e9 }),
			lastWeekPayload({ best = 0 / 0 }),
			lastWeekPayload({ week = "a" }),
		}
	do
		H.eq(norm(bad :: any), nil, "refusée : " .. tostring(bad))
	end
	local noTier = lastWeekPayload()
	noTier.tier = nil
	H.eq(norm(noTier).status, "unavailable", "prête sans palier : pas de bouton")
	H.eq(norm(lastWeekPayload({ tier = "../../x" })).status, "unavailable", "palier hors motif")
	H.eq(norm(lastWeekPayload({ rank = -3 })).rank, nil)
	H.eq(norm(lastWeekPayload({ rank = 0 / 0 })).rank, nil)
	H.eq(norm(lastWeekPayload({ rank = 2.9 })).rank, 2)
	H.eq(norm(lastWeekPayload({ trackId = "a b" })).trackId, nil)
	H.eq(norm(lastWeekPayload({ reward = { coins = 1e300, items = {} } })).reward.coins, LiveModel.MaxAmount)
	H.eq(norm(lastWeekPayload({ reward = "x" })).reward.coins, 0)
	H.eq(norm(lastWeekPayload({ more = 1e9 })).more, 99)
	H.eq(norm(lastWeekPayload({ more = -1 })).more, 0)
	local items = norm(lastWeekPayload({ reward = { coins = 5, items = { "a", "a", "b c", 5, "x/y", "c", "d", "e", "f" } } })).reward.items
	H.eq(#items, LiveModel.MaxItems, "objets bornés")
	H.eq(table.concat(items, ","), "a,c,d,e", "doublons, ids hors motif et types invalides retirés")
	H.eq(#norm(lastWeekPayload({ reward = { coins = 5, items = "x" } })).reward.items, 0)
end)

H.test("rang : réponse de ClaimLive('rank') : objets et rang validés, raisons de rang connues", function()
	local r = LiveModel.normalizeClaim({ ok = true, granted = { coins = 150, xp = 0, items = { "badge_weekly_podium", "title_weekly_champion", 7, "a b" }, tier = "top1", rank = 1 } })
	H.ok(r.ok and r.granted.coins == 150 and #r.granted.items == 2 and r.granted.rank == 1, "versé")
	H.eq(LiveModel.normalizeClaim({ ok = true, granted = { coins = 20 } }).granted.rank, nil)
	H.eq(#LiveModel.normalizeClaim({ ok = true, granted = { coins = 20 } }).granted.items, 0)
	for _, reason in { "no_rank", "settling", "rank_unavailable", "busy" } do
		H.eq(LiveModel.normalizeClaim({ ok = false, reason = reason }).reason, reason)
		H.ok(Locale.Strings["ui.live.err." .. reason .. ".body"] ~= nil, "texte de la raison " .. reason)
	end
end)

local function txFor(lang: string)
	local function t(key: string, params: { [string]: any }?): string
		return Text.interpolate(Locale.get(key, lang), params)
	end
	return {
		t = t,
		trackName = function(id)
			return if id then "Écureuils" else nil
		end,
		day = LiveModel.formatDay,
		number = function(n)
			return tostring(n)
		end,
		items = function(ids)
			local names = {}
			for _, id in ids do
				table.insert(
					names,
					ShopModel.displayName(Items.byId(id), function(k)
						return Locale.get(k, lang)
					end)
				)
			end
			return table.concat(names, ", ")
		end,
		outsideN = LiveEvents.WeeklyRace.boardSize,
	},
		t
end

local function rowIds(rows)
	local ids = {}
	for _, r in rows do
		table.insert(ids, r.id)
	end
	return table.concat(ids, ",")
end

H.test("rang : lignes de la carte selon l'état (vide, rangs pas définitifs, illisible, prête avec ou sans objets)", function()
	local tx = txFor("fr")
	H.eq(rowIds(LiveModel.rankRows(nil, tx, nil)), "Title,Empty", "état vide : titre et explication, aucun bouton")
	H.eq(LiveModel.rankRows(nil, tx, nil)[1].text, "Votre rang de la semaine dernière")
	local function rows(over, msg)
		return LiveModel.normalize(livePayload({ lastWeek = lastWeekPayload(over) })).lastWeek, msg
	end
	local lw = rows({ status = "settling", rank = nil, tier = nil, reward = nil })
	local r = LiveModel.rankRows(lw, tx, nil)
	H.eq(rowIds(r), "Title,Week,Track,Best,Settling", "rangs pas définitifs : date réelle, aucun bouton")
	H.ok(string.find(r[5].text, LiveModel.formatDay(NOW - 82800), 1, true) ~= nil, "date de disponibilité affichée")
	lw = rows({ status = "unavailable", rank = nil, tier = nil, reward = nil })
	r = LiveModel.rankRows(lw, tx, nil)
	H.eq(rowIds(r), "Title,Week,Track,Best,Unavailable,Retry", "classement illisible : Réessayer, pas de Réclamer")
	lw = rows({})
	r = LiveModel.rankRows(lw, tx, nil)
	H.eq(rowIds(r), "Title,Week,Track,Best,Rank,Reward,Items,Claim", "prête avec objet")
	H.eq(r[#r].kind, "button")
	lw = rows({ rank = false, tier = "participation", reward = { coins = 20, items = {} } })
	r = LiveModel.rankRows(lw, tx, nil)
	H.eq(rowIds(r), "Title,Week,Track,Best,Rank,Reward,Claim", "participation : sans ligne d'objet")
	H.ok(string.find(r[5].text, tostring(LiveEvents.WeeklyRace.boardSize), 1, true) ~= nil, "hors du top : nombre de places réel")
	lw = rows({ more = 2 })
	r = LiveModel.rankRows(lw, tx, { text = "Reçu", isError = false })
	H.eq(rowIds(r), "Title,Week,Track,Best,Rank,Reward,Items,More,Message,Claim", "autres semaines et message de résultat")
	-- après une réclamation, plus rien à réclamer : l'état vide affiche aussi le message de résultat
	H.eq(rowIds(LiveModel.rankRows(nil, tx, { text = "Reçu", isError = false })), "Title,Empty,Message")
end)

H.test("rang : rectangles de la carte, 6 langues x tous les états x 5 largeurs x 2 échelles de texte : empilés, sans chevauchement, dans la carte", function()
	local widths = { 280, 360, 520, 800, 1200 }
	local states = {
		function()
			return nil, nil
		end,
		function()
			return LiveModel.normalize(livePayload({ lastWeek = lastWeekPayload({ status = "settling" }) })).lastWeek, nil
		end,
		function()
			return LiveModel.normalize(livePayload({ lastWeek = lastWeekPayload({ status = "unavailable" }) })).lastWeek, nil
		end,
		function()
			return LiveModel.normalize(
				livePayload({ lastWeek = lastWeekPayload({ rank = 1, tier = "top1", reward = { coins = 150, items = { "badge_weekly_podium", "title_weekly_champion" } }, more = 12 }) })
			).lastWeek,
				{ text = "Message", isError = true }
		end,
		function()
			return LiveModel.normalize(livePayload({ lastWeek = lastWeekPayload({ rank = false, tier = "participation", reward = { coins = 20, items = {} } }) })).lastWeek, nil
		end,
	}
	local checked, maxLines = 0, 0
	for _, lang in Locale.Languages do
		local tx = txFor(lang)
		for _, state in states do
			local lw, msg = state()
			local rows = LiveModel.rankRows(lw, tx, msg)
			for _, width in widths do
				for _, scale in { 1, 1.25 } do
					local m = {
						width = width,
						pad = 26,
						gap = 4,
						buttonH = 48,
						font = function(size)
							return size * scale
						end,
					}
					local layout = LiveModel.layoutRows(rows, m)
					local y = 0
					for i, rect in layout.rects do
						local tag = string.format("%s/%s/%d/%.2f/%s", lang, rowIds(rows), width, scale, rect.id)
						H.eq(rect.id, rows[i].id, tag .. " : ordre")
						H.ok(rect.x >= 0 and rect.x + rect.w <= width, tag .. " : dans la largeur de la carte")
						H.eq(rect.y, y, tag .. " : contigu (aucun chevauchement, aucun trou)")
						H.ok(rect.h > 0, tag .. " : hauteur positive")
						if rows[i].kind == "button" then
							H.ok(rect.h >= 44, tag .. " : bouton assez haut pour le toucher")
						else
							H.ok(rect.lines <= 6, tag .. " : texte tenant en 6 lignes au plus (" .. rect.lines .. ")")
							H.ok(rect.h >= rect.lines * rows[i].size * scale, tag .. " : la hauteur contient les lignes")
							maxLines = math.max(maxLines, rect.lines)
						end
						y = rect.y + rect.h + m.gap
						checked += 1
					end
					H.eq(layout.height, y + m.pad, lang .. " : hauteur de carte = lignes + marges")
				end
			end
		end
	end
	H.ok(checked > 1000 and maxLines >= 1, "couverture : " .. checked .. " rectangles vérifiés, plus long texte : " .. maxLines .. " lignes")
end)

H.test("rang : texte de la carte avec la longueur de la catégorie de clé (btn/tag/title/label/hint/body) respectée dans les 6 langues", function()
	local UI = require("../src/ReplicatedStorage/Config/UI")
	local keys = {
		"ui.live.lastweek.label",
		"ui.live.lastweek_old.label",
		"ui.live.lastweek_empty.body",
		"ui.live.lastweek_settling.body",
		"ui.live.lastweek_unavailable.body",
		"ui.live.lastweek_outside.hint",
		"ui.live.lastweek_reward.label",
		"ui.live.lastweek_items.label",
		"ui.live.lastweek_more.label",
		"ui.live.lastweek_granted.hint",
		"ui.live.lastweek_granted_items.hint",
		"ui.live.err.no_rank.body",
		"ui.live.err.settling.body",
		"ui.live.err.rank_unavailable.body",
		"ui.live.err.busy.body",
	}
	for _, key in keys do
		local limit = UI.LengthLimits[Text.category(key)]
		H.ok(limit ~= nil, key .. " : catégorie")
		for _, lang in Locale.Languages do
			local text = Text.interpolate(Locale.get(key, lang), { date = "2026-12-14", n = "20", coins = "150", items = "", time = "" })
			H.ok((utf8.len(text) or #text) <= limit + 12, key .. " " .. lang .. " : longueur " .. (utf8.len(text) or #text) .. " (limite " .. limit .. " sans marqueurs)")
		end
	end
end)

H.finish("ui_achievements_live")
