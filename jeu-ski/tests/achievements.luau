-- Succès : cohérence de Config/Achievements (20, cosmétiques, événements et conditions valides) et AchievementsCore (pur).
local H = require("./lib/harness")
local Achievements = require("../src/ReplicatedStorage/Config/Achievements")
local Items = require("../src/ReplicatedStorage/Config/Items")
local MissionsConfig = require("../src/ReplicatedStorage/Config/Missions")
local MissionsCore = require("../src/ServerScriptService/Missions/MissionsCore")
local Core = require("../src/ServerScriptService/Achievements/AchievementsCore")
local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")

local function make(trackCounts)
	return Core.new({ List = Achievements.List, conditionsMatch = MissionsCore.conditionsMatch, trackCounts = trackCounts or { green = 6, blue = 4 } })
end

H.test("config : 20 succès, ids uniques, événements et conditions autorisés", function()
	H.eq(#Achievements.List, 20, "20 succès")
	local seen = {}
	for _, a in Achievements.List do
		H.ok(not seen[a.id] and string.match(a.id, "^[a-z0-9_]+$") ~= nil, "id " .. a.id)
		seen[a.id] = true
		H.ok(MissionsConfig.Events[a.event] ~= nil, a.id .. " : événement connu")
		for key, expected in a.conditions or {} do
			local kind = MissionsConfig.ConditionKeys[key]
			H.ok(kind ~= nil and type(expected) == kind, a.id .. " : condition " .. key)
		end
		local mode = a.mode or "count"
		H.ok(mode == "count" or mode == "sum" or mode == "distinct", a.id .. " : mode")
		if mode == "distinct" then
			H.ok(type(a.distinct) == "string", a.id .. " : champ distinct")
		end
		if mode == "sum" then
			H.eq(a.sumField, MissionsConfig.Events[a.event].sumField, a.id .. " : champ de somme de l'événement")
		end
		H.ok(a.tracksOf ~= nil or (type(a.target) == "number" and a.target >= 1), a.id .. " : cible")
	end
end)

H.test("récompense : un objet cosmétique existant de source reward par succès, jamais de pièces ni de statistique", function()
	local byId = {}
	for _, it in Items.List do
		byId[it.id] = it
	end
	for _, a in Achievements.List do
		H.eq(a.coins, nil, a.id .. " : pas de pièces")
		H.eq(a.reward, nil, a.id .. " : pas de montant")
		local it = byId[Achievements.itemId(a)]
		H.ok(it ~= nil, a.id .. " : objet " .. Achievements.itemId(a))
		if it then
			H.eq(it.source, "reward", a.id .. " : source reward")
			H.eq(it.reward, a.id, a.id .. " : clé reward = id du succès")
		end
	end
end)

H.test("remotes déclarées (lecture seule + toast)", function()
	local N = Defs.Names
	local r = Defs.Definitions[N.RequestAchievements]
	H.ok(r ~= nil and r.kind == "Function" and r.direction == "c2s" and #r.args == 0 and r.rate ~= nil, "RequestAchievements")
	local t = Defs.Definitions[N.AchievementUnlocked]
	H.ok(t ~= nil and t.direction == "s2c", "AchievementUnlocked")
end)

H.test("compte : première descente, idempotent, plus rien après obtention", function()
	local c = make()
	local st = c:normalize(c:newState())
	H.eq(#c:onEvent(st, "descent_finished", {}), 1, "first_descent")
	H.ok(st.done.first_descent and st.pending.first_descent, "obtenu + remise en attente")
	H.eq(#c:onEvent(st, "descent_finished", {}), 0, "pas deux fois")
	H.eq(st.progress.descents_50, 2, "progression du suivant")
end)

H.test("conditions : victoire, podium, score minimal, niveau", function()
	local c = make()
	local st = c:newState()
	H.eq(#c:onEvent(st, "race_finished", { win = false, place = 4 }), 0)
	H.eq(st.progress.podium_10 or 0, 0, "4e place : pas de podium")
	H.eq(#c:onEvent(st, "race_finished", { win = true, place = 1 }), 1, "victoire")
	H.eq(st.progress.podium_10, 1)
	H.eq(#c:onEvent(st, "freestyle_scored", { score = 1000 }), 0, "score trop bas")
	H.eq(#c:onEvent(st, "freestyle_scored", { score = 1500 }), 1, "combo")
	H.eq(#c:onEvent(st, "level_reached", { level = 9 }), 0)
	H.eq(#c:onEvent(st, "level_reached", { level = 10 }), 1, "niveau 10")
	H.ok(st.done.career_level_10 and not st.done.career_level_30)
end)

H.test("distinct : toutes les vertes = pistes distinctes ; doublons et valeurs hostiles ignorés", function()
	local c = make({ green = 3, blue = 2 })
	local st = c:newState()
	c:onEvent(st, "descent_finished", { difficulty = "green", trackId = "a" })
	c:onEvent(st, "descent_finished", { difficulty = "green", trackId = "a" })
	c:onEvent(st, "descent_finished", { difficulty = "blue", trackId = "z" })
	H.eq(st.progress.all_greens, 1, "doublon et autre couleur ignorés")
	for _, bad in { 5, "", string.rep("x", 200), {}, true } do
		c:onEvent(st, "descent_finished", { difficulty = "green", trackId = bad })
	end
	H.eq(st.progress.all_greens, 1, "hostiles ignorés")
	c:onEvent(st, "descent_finished", { difficulty = "green", trackId = "b" })
	local done = c:onEvent(st, "descent_finished", { difficulty = "green", trackId = "c" })
	H.ok(table.find(done, "all_greens") ~= nil, "toutes les vertes")
	H.eq(st.seen.all_greens, nil, "ensemble libéré")
end)

H.test("cible dérivée des pistes : aucune piste de cette couleur = succès ignoré", function()
	local c = make({ green = 6 }) -- aucune bleue
	H.eq(c.byId.all_blues, nil, "all_blues ignoré")
	H.ok(c.byId.all_greens ~= nil and c.byId.all_greens.target == 6)
	local st = c:newState()
	c:onEvent(st, "descent_finished", { difficulty = "blue", trackId = "x" })
	H.eq(st.done.all_blues, nil)
end)

H.test("somme : réputation, valeurs hostiles ignorées", function()
	local c = make()
	local st = c:newState()
	for _, bad in { -5, 0 / 0, math.huge, "10", 1e9 } do
		c:onEvent(st, "reputation_gained", { amount = bad })
	end
	H.eq(st.progress.reputation_1000 or 0, 0, "aucun montant hostile compté")
	c:onEvent(st, "reputation_gained", { amount = 600 })
	local done = c:onEvent(st, "reputation_gained", { amount = 500 })
	H.ok(table.find(done, "reputation_1000") ~= nil)
	H.eq(st.progress.reputation_1000, 1000, "plafonné à la cible")
end)

H.test("deux disciplines (distinct) et événement inconnu / payload invalide", function()
	local c = make()
	local st = c:newState()
	c:onEvent(st, "descent_finished", { discipline = "ski" })
	H.ok(not st.done.both_disciplines)
	local done = c:onEvent(st, "descent_finished", { discipline = "snowboard" })
	H.ok(table.find(done, "both_disciplines") ~= nil)
	H.eq(#c:onEvent(st, "evenement_inconnu", {}), 0)
	H.eq(#c:onEvent(c:newState(), "descent_finished", nil :: any), 1, "payload nil toléré (compte simple)")
end)

H.test("migration / profil altéré : normalisation sans erreur, valeurs bornées, done conservé", function()
	local c = make()
	local legacy = {} -- profil sans champ
	c:normalize(legacy)
	H.ok(type(legacy.progress) == "table" and type(legacy.done) == "table" and type(legacy.pending) == "table", "champs créés")
	local hostile = {
		progress = { first_descent = "x", descents_50 = 1e12, inconnu = 5, tricks_10 = -4, lifts_100 = 3.7 },
		seen = { all_greens = { a = true, [5] = true, b = "oui", c = true, d = true, e = true, f = true, g = true, h = true } },
		done = { first_descent = true, inconnu = true },
		pending = { first_descent = true, descents_50 = true, inconnu = true },
	}
	c:normalize(hostile)
	H.eq(hostile.progress.inconnu, nil)
	H.ok(hostile.progress.descents_50 <= c.byId.descents_50.target, "progression bornée")
	H.ok((hostile.progress.tricks_10 or 0) >= 0, "pas de négatif")
	H.eq(hostile.done.inconnu, nil)
	H.eq(hostile.done.first_descent, true, "obtenu conservé")
	H.eq(hostile.pending.descents_50, nil, "en attente seulement si obtenu")
	H.eq(hostile.pending.first_descent, true)
	local n = 0
	for _ in hostile.seen.all_greens or {} do
		n += 1
	end
	H.ok(n <= c.byId.all_greens.target, "ensemble borné par la cible")
end)

H.test("vue : une entrée par succès actif, progression bornée, ordre de la config", function()
	local c = make()
	local st = c:newState()
	c:onEvent(st, "trick_landed", {})
	local v = c:view(st, Achievements.itemId)
	H.eq(#v, 20)
	H.eq(v[1].id, "first_descent")
	local tricks
	for _, e in v do
		if e.id == "tricks_10" then
			tricks = e
		end
	end
	H.ok(tricks and tricks.progress == 1 and tricks.target == 10 and not tricks.done and tricks.item == "badge_ach_tricks_10")
end)

H.test("textes : titre et description dans les 6 langues pour chaque succès", function()
	local LocaleUI = require("../src/ReplicatedStorage/Config/LocaleUI")
	for _, a in Achievements.List do
		H.ok(LocaleUI[a.titleKey] ~= nil, "titre " .. a.id)
		H.ok(LocaleUI[a.descKey] ~= nil, "description " .. a.id)
	end
end)

----------------------------------------------------------------------------------------------------
-- Service Roblox réel (Achievements/init.luau) chargé sous Lune avec environnement simulé : remise idempotente et reprise.
----------------------------------------------------------------------------------------------------
local fs = require("@lune/fs")
local luau = require("@lune/luau")

local function loadService(failGrants)
	local function node(mod)
		return { __mod = mod }
	end
	local RS = {
		Config = {
			Achievements = node(Achievements),
			Items = node(Items),
			Tracks = node({
				list = function()
					return { { difficulty = "green" }, { difficulty = "green" }, { difficulty = "blue" } }
				end,
			}),
		},
		Remotes = { Definitions = node(Defs) },
	}
	local env = {
		game = {
			GetService = function()
				return RS
			end,
		},
		script = { AchievementsCore = node(Core), Parent = { Missions = { MissionsCore = node(MissionsCore) } } },
		require = function(n)
			return n.__mod
		end,
		warn = function() end,
	}
	local src = fs.readFile("src/ServerScriptService/Achievements/init.luau")
	local Service = luau.load(src, { debugName = "Achievements", environment = env })()
	local data = { progression = {} }
	local granted, fired = {}, {}
	local player = { UserId = 7, Parent = {} }
	local function copy(t)
		if type(t) ~= "table" then
			return t
		end
		local o = {}
		for k, v in t do
			o[k] = copy(v)
		end
		return o
	end
	Service.init({
		playerData = {
			isLoaded = function()
				return true
			end,
			get = function(_, name)
				return copy(data[name])
			end,
			update = function(_, name, fn)
				data[name] = data[name] or {}
				fn(data[name])
				return true
			end,
		},
		inventory = {
			grant = function(_, id)
				if failGrants and failGrants[1] > 0 then
					failGrants[1] -= 1
					return false, "boom"
				end
				granted[id] = (granted[id] or 0) + 1
				return true, "added"
			end,
		},
		router = {
			onInvoke = function() end,
			fire = function(name, _, payload)
				table.insert(fired, { name = name, payload = payload })
			end,
		},
	})
	return Service, data, granted, fired, player
end

H.test("service : succès obtenu -> objet remis une fois + toast ; événement répété sans effet", function()
	local Service, data, granted, fired, player = loadService(nil)
	local done = Service.report(player, "descent_finished", {})
	H.eq(done[1], "first_descent")
	H.eq(granted.badge_ach_first_descent, 1, "objet remis")
	H.eq(data.progression.ach.pending.first_descent, nil, "plus en attente")
	H.eq(#fired, 1, "un toast")
	H.eq(fired[1].payload.item, "badge_ach_first_descent")
	Service.report(player, "descent_finished", {})
	H.eq(granted.badge_ach_first_descent, 1, "pas de seconde remise")
	H.eq(#fired, 1, "pas de second toast")
end)

H.test("service : échec de remise -> en attente, repris à l'événement suivant, jamais deux fois", function()
	local Service, data, granted = loadService({ 1 })
	Service.report({ UserId = 7, Parent = {} }, "descent_finished", {})
	H.eq(data.progression.ach.pending.first_descent, true, "en attente après échec")
	H.eq(granted.badge_ach_first_descent, nil, "rien remis")
	Service.report({ UserId = 7, Parent = {} }, "trick_landed", {})
	H.eq(granted.badge_ach_first_descent, 1, "repris")
	H.eq(data.progression.ach.pending.first_descent, nil)
end)

H.test("service : déblocages enregistrés -> titres remis, rattrapage idempotent, clés inconnues ignorées", function()
	local Service, data, granted, _, player = loadService(nil)
	data.progression = { unlocks = { ["title.elite"] = true, ["emote.discipline_a"] = true, ["inconnu"] = true, ["title.master"] = false } }
	Service.deliverUnlocks(player)
	H.eq(granted.title_elite, 1)
	H.eq(granted.title_specialist, 1, "ancienne clé")
	H.eq(granted.title_master, nil)
end)

H.test("service : vue sans état (profil ancien) ; cibles de pistes tirées du registre", function()
	local Service, _, _, _, player = loadService(nil)
	local view = Service.view(player)
	H.eq(#view.list, 20)
	for _, e in view.list do
		if e.id == "all_greens" then
			H.eq(e.target, 2, "2 vertes dans le registre simulé")
		elseif e.id == "all_blues" then
			H.eq(e.target, 1)
		end
	end
end)

H.finish("achievements")
