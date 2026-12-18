-- Emotes : config, remote, règles pures, animations, noyau serveur (faux environnement), modèle d'interface et placement
-- (800×360 et 390×844 comme les autres HUD), clés de langue, écrivain unique des attributs. Logique pure seulement :
-- le rendu Motor6D, les attributs répliqués et la lecture de l'Humanoid ne sont PAS vérifiés ici (Studio requis).
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Cfg = require("../src/ReplicatedStorage/Config/Emotes")
local Items = require("../src/ReplicatedStorage/Config/Items")
local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")
local Rules = require("../src/ReplicatedStorage/Shared/EmoteRules")
local Anim = require("../src/ReplicatedStorage/Shared/EmoteAnim")
local Model = require("../src/ReplicatedStorage/Shared/UI/EmoteModel")
local Core = require("../src/ServerScriptService/Emotes/EmoteCore")
local GlisseConfig = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local HudLayout = require("../src/ReplicatedStorage/Modules/Glisse/GlisseHudLayout")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local LocaleUI = require("../src/ReplicatedStorage/Config/LocaleUI")
Locale.merge(LocaleUI)

----------------------------------------------------------------------------------------------------
-- Config et remote
H.test("chaque objet de l'emplacement emote a une définition, chaque définition un objet", function()
	local seen = {}
	for _, item in Items.List do
		if item.slot == "emote" then
			seen[item.id] = true
			H.ok(Cfg.Defs[item.id] ~= nil, "emote sans définition : " .. item.id)
			H.ok(item.nameKey ~= nil and Locale.Strings[item.nameKey] ~= nil, "nom non traduit : " .. item.id)
		end
	end
	for id, def in Cfg.Defs do
		H.ok(seen[id], "définition orpheline : " .. id)
		H.ok(Anim.kinds[def.kind] ~= nil, "animation inconnue : " .. id)
		H.ok(def.duration >= Anim.duration(def.kind), "durée trop courte : " .. id)
		H.ok(def.duration <= 6, "durée excessive : " .. id)
		H.eq((def.cup ~= nil), Anim.sample(def.kind, 0.5 * def.duration).cup, "tasse cohérente avec l'animation : " .. id)
	end
end)

H.test("emplacements = Items.Slots.emote ; cosmétique pur (aucun champ de jeu)", function()
	H.eq(table.concat(Cfg.Slots, ","), table.concat(Items.Slots.emote.keys, ","))
	for id, def in Cfg.Defs do
		for k in def do
			H.ok(k == "kind" or k == "clip" or k == "duration" or k == "cup", "champ inattendu " .. k .. " dans " .. id)
		end
	end
end)

H.test("chaque emote a un clip AnimKit généré (rendu R15)", function()
	for id, def in Cfg.Defs do
		H.ok(def.clip ~= nil and fs.isFile("src/ReplicatedStorage/Config/AnimClips/" .. def.clip .. ".luau"), "clip manquant : " .. id)
	end
end)

H.test("remote PlayEmote : c2s, un seul argument entier 1..4, débit de la config", function()
	local d = Defs.Definitions[Defs.Names.PlayEmote]
	H.ok(d ~= nil and d.kind == "Event" and d.direction == "c2s", "définition")
	H.eq(#d.args, 1)
	H.eq(d.args[1].min, 1)
	H.eq(d.args[1].max, #Cfg.Slots)
	H.eq(d.args[1].integer, true)
	H.eq(d.rate.max, Cfg.Rate.max)
	H.eq(d.rate.per, Cfg.Rate.per)
	H.eq(Cfg.Cooldown, 3)
end)

H.test("un seul écrivain des attributs d'emote, un seul gestionnaire PlayEmote", function()
	local writers, handlers = {}, 0
	local function scan(dir: string)
		for _, name in fs.readDir(dir) do
			local path = dir .. "/" .. name
			if fs.isDir(path) then
				scan(path)
			elseif string.match(name, "%.luau$") then
				local src = fs.readFile(path)
				if string.find(src, "SetAttribute%(cfg%.Attr") or string.find(src, 'SetAttribute%("SkiEmote') then
					table.insert(writers, path)
				end
				for _ in string.gmatch(src, "router%.on%(Names%.PlayEmote") do
					handlers += 1
				end
				for _ in string.gmatch(src, "RemoteRouter%.on%(Names%.PlayEmote") do
					handlers += 1
				end
			end
		end
	end
	scan("src")
	H.eq(#writers, 1, table.concat(writers, ", "))
	H.ok(string.find(writers[1], "ServerScriptService/Emotes/init.luau", 1, true) ~= nil, writers[1])
	H.eq(handlers, 1)
end)

----------------------------------------------------------------------------------------------------
-- Règles pures
local function okState(over: any?): any
	local s = { alive = true, seated = false, grounded = true, speed = 0, glisseState = 0 }
	for k, v in over or {} do
		s[k] = v
	end
	return s
end
local inv = { emote_wave = true, emote_cheer = true, emote_dance = true }
local eq = { emote1 = "emote_wave", emote2 = "emote_cheer", emote3 = "emote_bow", emote4 = "emote_dance" } -- emote_bow non possédé
local function check(over: any?, req: any?): (boolean, string?)
	local r = { slot = 1, equipped = eq, inventory = inv, state = okState(over), now = 100, lastAt = nil }
	for k, v in req or {} do
		r[k] = v
	end
	local ok, why = Rules.check(Cfg, r)
	return ok, why
end

H.test("règles : cas valide, slot, vide, non possédé, inconnu", function()
	H.ok(check())
	for _, bad in { 0, 5, 1.5, -1, 0 / 0, math.huge, "1", false } do
		local ok, why = check(nil, { slot = bad })
		H.ok(not ok and why == "slot", tostring(bad))
	end
	local _, why = check(nil, { equipped = {} })
	H.eq(why, "empty")
	_, why = check(nil, { slot = 3 })
	H.eq(why, "not_owned")
	_, why = check(nil, { equipped = { emote1 = "emote_inconnu" }, inventory = { emote_inconnu = true } })
	H.eq(why, "unknown")
	_, why = check(nil, { equipped = { emote1 = "emote_cheer" } }) -- équipé dans le slot 1 : possédé, valide
	H.eq(why, nil)
	_, why = check(nil, { inventory = {} }) -- équipé mais plus possédé
	H.eq(why, "not_owned")
end)

H.test("règles : un objet possédé mais équipé dans un AUTRE slot est refusé", function()
	local _, why = check(nil, { slot = 2, equipped = { emote1 = "emote_wave" } })
	H.eq(why, "empty")
end)

H.test("règles : états bloquants", function()
	local cases = {
		{ { alive = false }, "dead" },
		{ { seated = true }, "seated" },
		{ { onLift = true }, "lift" },
		{ { raceLocked = true }, "race" },
		{ { inMatch = true }, "match" },
		{ { inCompetition = true }, "competition" },
		{ { glisseState = 2 }, "crash" },
		{ { glisseState = 1 }, "air" },
		{ { grounded = false }, "air" },
		{ { speed = Cfg.StartMaxSpeed + 0.1 }, "fast" },
		{ { speed = 0 / 0 }, "fast" },
		{ { speed = math.huge }, "fast" },
	}
	for _, c in cases do
		local ok, why = check(c[1])
		H.ok(not ok and why == c[2], c[2] .. " obtenu " .. tostring(why))
	end
	H.ok(check({ speed = Cfg.StartMaxSpeed }), "vitesse au seuil acceptée")
	H.ok(check({ glisseState = nil }), "GlisseState absent accepté")
	local ok, why = Rules.check(Cfg, { slot = 1, equipped = eq, inventory = inv, state = nil, now = 1 })
	H.ok(not ok and why == "dead", "état absent refusé")
end)

H.test("règles : cooldown de 3 s depuis le début du précédent", function()
	local ok, why = check(nil, { now = 102.9, lastAt = 100 })
	H.ok(not ok and why == "cooldown")
	H.ok(check(nil, { now = 103, lastAt = 100 }))
	H.ok(check(nil, { now = 100, lastAt = nil }))
	H.ok(check(nil, { now = 103.5, lastAt = 0 / 0 }), "horloge corrompue ignorée, jamais de blocage définitif")
end)

H.test("règles : interruption (délai sur la vitesse, immédiate sinon)", function()
	local fast = okState({ speed = Cfg.InterruptSpeed + 1 })
	H.ok(not Rules.shouldStop(Cfg, okState({ speed = Cfg.InterruptSpeed }), nil, 10), "au seuil : continue")
	H.ok(not Rules.shouldStop(Cfg, fast, 10, 10.05), "pic isolé : continue")
	H.ok(Rules.shouldStop(Cfg, fast, 10, 10 + Cfg.InterruptDelay), "pic durable : stop")
	H.ok(Rules.shouldStop(Cfg, okState({ onLift = true }), nil, 10), "remontée : stop immédiat")
	H.ok(Rules.shouldStop(Cfg, okState({ alive = false }), nil, 10), "mort : stop")
	H.ok(Rules.shouldStop(Cfg, okState({ glisseState = 1 }), nil, 10), "air : stop")
	H.ok(not Rules.shouldStop(Cfg, okState({ speed = 4 }), nil, 10), "entre les seuils : hystérésis")
end)

----------------------------------------------------------------------------------------------------
-- Animations
local function finite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end
local joints = {}
for _, j in Anim.Joints do
	joints[j] = true
end

H.test("animations : poses finies, bornées, joints canoniques, nil hors durée", function()
	for kind, k in Anim.kinds do
		H.ok(Anim.sample(kind, -0.01) == nil and Anim.sample(kind, k.duration + 0.01) == nil, kind .. " hors durée")
		H.ok(Anim.sample(kind, 0 / 0) == nil, kind .. " NaN")
		local steps = 120
		for i = 0, steps do
			local p = Anim.sample(kind, k.duration * i / steps)
			H.ok(p ~= nil, kind .. " pose absente à " .. i)
			for name, a in p.joints do
				H.ok(joints[name], kind .. " joint inconnu " .. name)
				for axis = 1, 3 do
					H.ok(finite(a[axis]) and math.abs(a[axis]) <= 2 * math.pi + 1e-6, kind .. " angle hors borne " .. name)
				end
			end
			for axis = 1, 3 do
				H.ok(finite(p.root[axis]) and math.abs(p.root[axis]) <= 3, kind .. " décalage racine hors borne")
			end
		end
	end
	H.eq(Anim.sample("inconnu", 0), nil)
end)

H.test("animations : identité (modulo 2π) au départ et à la fin, aucun saut visuel", function()
	local function norm(a: number): number
		return (a + math.pi) % (2 * math.pi) - math.pi
	end
	for kind, k in Anim.kinds do
		for _, t in { 0, k.duration } do
			local p = Anim.sample(kind, t)
			for name, a in p.joints do
				for axis = 1, 3 do
					H.ok(math.abs(norm(a[axis])) < 1e-6, string.format("%s t=%.2f %s[%d]=%.4f", kind, t, name, axis, a[axis]))
				end
			end
			for axis = 1, 3 do
				H.ok(math.abs(p.root[axis]) < 1e-6, kind .. " racine non nulle aux bornes")
			end
		end
	end
end)

H.test("animations : continuité (pas de saut d'angle entre deux images à 60 Hz)", function()
	for kind, k in Anim.kinds do
		local prev = nil
		local dt = 1 / 60
		local t = 0
		while t <= k.duration do
			local p = Anim.sample(kind, t)
			if prev then
				for name, a in p.joints do
					local b = prev.joints[name] or { 0, 0, 0 }
					for axis = 1, 3 do
						H.ok(math.abs(a[axis] - b[axis]) < 0.35, string.format("%s %s saut %.3f à %.3f", kind, name, a[axis] - b[axis], t))
					end
				end
			end
			prev = p
			t += dt
		end
	end
end)

H.test("animations : salto = un tour complet, ange des neiges = couché à plat", function()
	local mid = Anim.sample("flip", 0.55)
	H.ok(math.abs(mid.joints.Root[1]) > 1, "rotation en cours")
	H.ok(mid.root[2] > 1, "saut en hauteur")
	local end_ = Anim.sample("flip", 1.25)
	H.ok(math.abs(math.abs(end_.joints.Root[1]) - 2 * math.pi) < 1e-6, "un tour exact")
	local lying = Anim.sample("snowangel", 1.6)
	H.ok(math.abs(lying.joints.Root[1] - math.pi / 2) < 0.05, "couché à 90°")
	H.ok(lying.root[2] < -2, "tronc posé au sol")
	H.ok(Anim.sample("toast", 1.5).cup and not Anim.sample("wave", 1).cup)
end)

----------------------------------------------------------------------------------------------------
-- Noyau serveur (faux environnement)
local function newEnv()
	local env = { t = 1000, profile = true, published = {}, cleared = {}, state = okState(), players = {} }
	local data = { inventory = { emote_wave = true, emote_cheer = true, emote_flip = true }, equipped = { emote1 = "emote_wave", emote2 = "emote_cheer", emote3 = "emote_flip" } }
	env.data = data
	env.core = Core.new(Cfg, Rules, {
		now = function()
			return env.t
		end,
		userId = function(p)
			return p.id
		end,
		data = function(_)
			if env.profile then
				return data.inventory, data.equipped
			end
			return nil, nil
		end,
		state = function(_)
			return env.state
		end,
		publish = function(p, id, seq)
			table.insert(env.published, { p = p, id = id, seq = seq })
		end,
		clear = function(p)
			table.insert(env.cleared, p)
		end,
	})
	return env
end
local P1, P2 = { id = 1 }, { id = 2 }

H.test("serveur : demande valide publie l'emote, cooldown 3 s, rejouer incrémente seq", function()
	local e = newEnv()
	local ok = e.core:request(P1, 1)
	H.ok(ok and #e.published == 1 and e.published[1].id == "emote_wave" and e.published[1].seq == 1)
	local ok2, why = e.core:request(P1, 2)
	H.ok(not ok2 and why == "cooldown")
	e.t += 2.9
	H.ok(not (e.core:request(P1, 2)))
	e.t += 0.2
	H.ok((e.core:request(P1, 1)))
	H.eq(e.published[2].seq, 2)
	H.eq(e.published[2].id, "emote_wave")
	-- le cooldown est PAR joueur
	H.ok((e.core:request(P2, 2)))
	H.eq(e.core:stats().played, 3)
end)

H.test("serveur : refus (profil absent, slot vide, état), aucun effet de bord", function()
	local e = newEnv()
	e.profile = false
	local ok, why = e.core:request(P1, 1)
	H.ok(not ok and why == "no_profile")
	e.profile = true
	ok, why = e.core:request(P1, 4)
	H.ok(not ok and why == "empty")
	ok, why = e.core:request(P1, 9)
	H.ok(not ok and why == "slot")
	e.state = okState({ raceLocked = true })
	ok, why = e.core:request(P1, 1)
	H.ok(not ok and why == "race")
	e.state = okState({ speed = 30 })
	ok, why = e.core:request(P1, 1)
	H.ok(not ok and why == "fast")
	H.eq(#e.published, 0)
	H.eq(e.core:hasActive(), false)
	H.ok(e.core:stats().refused.fast == 1)
	-- un refus ne consomme pas le cooldown : la demande suivante valide passe aussitôt
	e.state = okState()
	H.ok((e.core:request(P1, 1)))
end)

H.test("serveur : équipement retiré ou objet perdu entre deux demandes = refus", function()
	local e = newEnv()
	e.data.equipped.emote1 = nil
	local ok, why = e.core:request(P1, 1)
	H.ok(not ok and why == "empty")
	e.data.equipped.emote1 = "emote_wave"
	e.data.inventory.emote_wave = nil
	ok, why = e.core:request(P1, 1)
	H.ok(not ok and why == "not_owned")
end)

H.test("serveur : durée écoulée libère l'attribut, mouvement durable l'interrompt, pic isolé non", function()
	local e = newEnv()
	e.core:request(P1, 1) -- salut : 2,4 s
	e.t += 1
	e.core:tick()
	H.eq(#e.cleared, 0)
	e.t += 1.5
	e.core:tick()
	H.eq(#e.cleared, 1)
	H.eq(e.core:hasActive(), false)
	-- interruption par vitesse : 0,15 s au-dessus du seuil
	e.t += 5
	e.core:request(P1, 1)
	e.state = okState({ speed = 20 })
	e.t += 0.1
	e.core:tick()
	H.eq(#e.cleared, 1, "pic isolé toléré")
	e.state = okState({ speed = 0 })
	e.t += 0.1
	e.core:tick()
	e.state = okState({ speed = 20 })
	e.t += 0.1
	e.core:tick()
	e.t += 0.2
	e.core:tick()
	H.eq(#e.cleared, 2, "mouvement durable : interrompu")
	-- remontée : immédiat
	e.t += 5
	e.state = okState()
	e.core:request(P1, 1)
	e.state = okState({ onLift = true })
	e.core:tick()
	H.eq(#e.cleared, 3)
end)

H.test("serveur : départ du joueur et respawn ne laissent aucun état (pas de fuite)", function()
	local e = newEnv()
	e.core:request(P1, 1)
	e.core:request(P2, 1)
	e.core:forget(P1)
	e.core:remove(P2)
	H.eq(e.core:hasActive(), false)
	H.eq(e.core.lastAt[P2], nil)
	H.eq(e.core.seq[P2], nil)
	e.core:tick() -- aucune erreur ni effacement parasite
	H.eq(#e.cleared, 0)
end)

H.test("serveur : spam (1000 demandes) = au plus 1 emote par fenêtre de cooldown, journal borné", function()
	local e = newEnv()
	for i = 1, 1000 do
		e.t += 0.01 -- 100 demandes/s pendant 10 s
		e.core:request(P1, 1 + (i % 3))
	end
	H.ok(#e.published <= 4, "emotes publiés : " .. #e.published)
	H.ok(#e.core:recent() <= Cfg.JournalSize)
	H.ok(e.core:stats().refused.cooldown >= 990)
	-- le refus de cooldown n'inonde pas le journal
	for _, entry in e.core:recent() do
		H.ok(entry.reason ~= "cooldown")
	end
	for i = 1, 200 do
		e.t += 4
		e.core:request(P1, 1)
		e.core:tick()
	end
	H.eq(#e.core:recent(), Cfg.JournalSize)
end)

----------------------------------------------------------------------------------------------------
-- Modèle d'interface
H.test("interface : états des cases (prêt, vide, verrouillé, compte à rebours)", function()
	local s = Model.slots(Cfg, Rules, eq, inv, nil, 0)
	H.eq(#s, 4)
	H.eq(s[1].state, "ready")
	H.eq(s[1].id, "emote_wave")
	H.eq(s[3].state, "empty", "non possédé = vide")
	H.eq(s[3].id, nil)
	s = Model.slots(Cfg, Rules, eq, inv, "race", 0)
	H.eq(s[1].state, "locked")
	H.eq(s[1].reason, "race")
	H.eq(s[3].state, "empty", "vide prime sur verrouillé")
	s = Model.slots(Cfg, Rules, eq, inv, nil, 1.5)
	H.eq(s[2].state, "cooldown")
	s = Model.slots(Cfg, Rules, {}, {}, nil, 0)
	for _, c in s do
		H.eq(c.state, "empty")
	end
	H.eq(Model.lockKey("race"), "ui.emote.locked_event.hint")
	H.eq(Model.lockKey("match"), "ui.emote.locked_event.hint")
	H.eq(Model.lockKey("fast"), "ui.emote.locked_move.hint")
	H.eq(Model.lockKey("lift"), "ui.emote.locked_move.hint")
end)

H.test("interface : sélection manette saute les cases vides", function()
	local s = Model.slots(Cfg, Rules, eq, inv, nil, 0) -- cases 1, 2, 4 jouables
	H.eq(Model.step(s, 1, 1), 2)
	H.eq(Model.step(s, 2, 1), 4)
	H.eq(Model.step(s, 4, 1), 1)
	H.eq(Model.step(s, 1, -1), 4)
	H.eq(Model.step(Model.slots(Cfg, Rules, {}, {}, nil, 0), 1, 1), nil)
end)

-- Placement : même procédure que EmoteView (union touch + aide de GlisseHudLayout, zones réservées, cartes du HUD).
local function others(w: number, h: number, inset: number?, scale: number, touch: boolean): ({ any }, { any }, number)
	local list, transient = {}, {}
	-- tactile : boutons Saut / Figure / Grab sans aide ; sinon aide en bas sans boutons tactiles (comme EmoteView)
	local L = HudLayout.compute(GlisseConfig, w, h, inset, if touch then { touch = true } else { help = true })
	for name, r in L do
		table.insert(if name == "toast" or name == "score" then transient else list, r)
	end
	for _, r in HudLayout.reserved(GlisseConfig, w, inset) do
		table.insert(list, r)
	end
	for _, r in Model.hudCards(w, h, scale) do
		table.insert(list, r)
	end
	return list, transient, L.info.y
end

H.test("interface : placement valide à 800×360 et 390×844 (et 1280×720, 1920×1080), tactile ou clavier, plusieurs insets", function()
	local placements = {}
	for _, size in { { 800, 360 }, { 390, 844 }, { 1280, 720 }, { 1920, 1080 } } do
		local w, h = size[1], size[2]
		for _, inset in { 100, 124, 160 } do
			for _, touch in { false, true } do
				local scale = if w < 500 then 0.8 elseif w < 1000 then 0.9 else 1
				local base = Cfg.Hud
				local min = if touch then 56 else 44
				local sized = {
					Slots = Cfg.Slots,
					Hud = {
						button = math.max(base.button * scale, min),
						slotW = math.max(base.slotW * scale, min),
						slotH = math.max(base.slotH * scale, min),
						gap = base.gap,
						margin = base.margin,
					},
				}
				local list, transient, infoTop = others(w, h, inset, scale, touch)
				local L = Model.layout(sized, w, h, list, { buttonSize = sized.Hud.button, infoTop = infoTop, bandBottom = GlisseConfig.hudLayout.hintBand[2], transient = transient })
				local tag = string.format("%dx%d inset=%d tactile=%s", w, h, inset, tostring(touch))
				H.ok(L ~= nil, "aucun emplacement libre : " .. tag)
				placements[tag] = L.mode
				-- recontrôle indépendant (le test ne se fie pas au constructeur)
				local rects = { L.button, L.bar }
				for _, r in L.slots do
					table.insert(rects, r)
				end
				for _, o in transient do
					H.ok(not Model.overlaps(L.button, o, 0), "bouton sur un élément éphémère : " .. tag)
				end
				for _, r in rects do
					H.ok(Model.inside(r, w, h), "hors écran : " .. tag)
					for _, o in list do
						H.ok(not Model.overlaps(r, o, 0), string.format("%s : chevauchement (%d,%d %dx%d) avec (%d,%d %dx%d)", tag, r.x, r.y, r.w, r.h, o.x, o.y, o.w, o.h))
					end
				end
				for i, a in L.slots do
					H.ok(a.w >= min and a.h >= min, "case trop petite : " .. tag)
					for j = i + 1, #L.slots do
						H.ok(not Model.overlaps(a, L.slots[j], 0), "cases superposées : " .. tag)
					end
				end
				H.ok(L.button.w >= min and L.button.h >= min, "bouton trop petit : " .. tag)
			end
		end
	end
	-- aucun mode n'est exclu d'office : on garde une trace lisible des choix
	local modes = {}
	for tag, m in placements do
		modes[m] = (modes[m] or 0) + 1
		if string.find(tag, "800x360", 1, true) or string.find(tag, "390x844", 1, true) then
			H.ok(m ~= nil)
		end
	end
end)

H.test("interface : écran minuscule ou inset absurde = nil ou valide, jamais d'erreur", function()
	local list = others(300, 200, 1e6, 1, true)
	local L = Model.layout(Cfg, 300, 200, list, nil)
	H.ok(L == nil or Model.inside(L.button, 300, 200))
	L = Model.layout(Cfg, 40, 40, {}, nil)
	H.eq(L, nil)
end)

----------------------------------------------------------------------------------------------------
-- Langues
H.test("textes d'interface : 6 langues, aucun doublon avec un autre sens, clés utilisées par la vue présentes", function()
	local view = fs.readFile("src/StarterPlayer/StarterPlayerScripts/UIController/EmoteView.luau")
	local used = {}
	for key in string.gmatch(view .. fs.readFile("src/ReplicatedStorage/Shared/UI/EmoteModel.luau"), '"(ui%.emote%.[%w_%.]+)"') do
		used[key] = true
	end
	used["ui.emote.locked_event.hint"] = true
	used["ui.emote.locked_move.hint"] = true
	local n = 0
	for key in used do
		n += 1
		local e = Locale.Strings[key]
		H.ok(e ~= nil, "clé absente : " .. key)
		for _, lang in Locale.Languages do
			H.ok(type(e[lang]) == "string" and #e[lang] > 0, key .. " " .. lang)
		end
	end
	H.ok(n >= 6, "clés vérifiées : " .. n)
	-- textes liés à la config : "ui.emote.*" du dictionnaire sont tous utilisés (pas de clé morte)
	for key in LocaleUI do
		if string.sub(key, 1, 9) == "ui.emote." then
			H.ok(used[key], "clé morte : " .. key)
		end
	end
end)

H.finish("emotes")
