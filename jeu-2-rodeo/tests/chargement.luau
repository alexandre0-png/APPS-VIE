--!nocheck
-- Tests Lune : ECRAN DE CHARGEMENT (ReplicatedFirst/Loading.client.lua + ReplicatedStorage/WildRush/LoadingPlan.lua).
-- Doc : obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-CHARGEMENT.md.
-- A. LoadingPlan (pur) : etapes ponderees, progression monotone 0 -> 1 jamais bloquee, sortie forcee a 15 s, affichage
--    minimal, conseils (par appareil, <= 70 car., typographie, glossaire, rotation sans repetition), mise en page sur
--    360x640, 390x844, 844x390, 768x1024, 1920x1080 et console (zone sure TV).
-- B. Le VRAI script ReplicatedFirst execute sur de faux services (horloge virtuelle, vrais Instances Lune) : chargement
--    rapide, chargement bloque (sortie forcee), donnees lentes, modules absents, telephone (liste allegee) ; apres la
--    sortie, plus aucun Instance (donc rien d'Active) dans PlayerGui, connexions coupees, aucun fil bloque.
-- C. Cablage : mapping Rojo, RemoveDefaultLoadingScreen en tete, WaitForChild toujours avec delai, signal « pret ».
-- NON VERIFIE ici : le rendu reel (Studio), la duree reelle de PreloadAsync, le comportement de PreloadAsync sur des ids
-- de modeles.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local process = require("@lune/process")
local serde = require("@lune/serde")

local LoadingPlan = require("../src/ReplicatedStorage/WildRush/LoadingPlan")
local Strings = require("../src/ReplicatedStorage/WildRush/Strings")
local Theme = require("../src/ReplicatedStorage/WildRush/Theme")
local DeviceProfile = require("../src/ReplicatedStorage/WildRush/DeviceProfile")
local MenuStyle = require("../src/ReplicatedStorage/WildRush/MenuStyle")
local UIImages = require("../src/ReplicatedStorage/WildRush/UIImages")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local NBSP = "\u{00A0}"

-- ===== A. LOGIQUE PURE ==============================================================================================
-- A1. etapes
for _, q in ipairs({ "High", "Low" }) do
	local steps = LoadingPlan.build(q)
	local ids, total = {}, 0
	for i, s in ipairs(steps) do
		ids[i] = s.Id
		total += s.Weight
		check(q .. " " .. s.Id .. " : poids > 0", s.Weight > 0)
		check(q .. " " .. s.Id .. " : delai <= MAX_TIME", s.Timeout and s.Timeout <= LoadingPlan.MAX_TIME)
		check(q .. " " .. s.Id .. " : libelle", type(LoadingPlan.LABELS[s.Id]) == "string")
		if s.Kind == "preload" then
			check(q .. " " .. s.Id .. " : liste non vide", #s.Assets > 0)
			for _, a in ipairs(s.Assets) do
				check(q .. " " .. s.Id .. " : id d'asset", a:match("^rbxassetid://%d+$") ~= nil)
			end
		end
	end
	check(q .. " : ordre des etapes", table.concat(ids, ",") == "Logo,Fonts,Icons,Models,Game,Data")
	check(q .. " : somme des poids raisonnable", total >= 8 and total <= 14)
end
local high, low = LoadingPlan.models("High"), LoadingPlan.models("Low")
check("modeles : liste courte (<= 6)", #high <= 6)
check("qualite basse : moins de modeles", #low < #high)
local function has(list, v)
	for _, x in ipairs(list) do
		if x == "rbxassetid://" .. tostring(v) then
			return true
		end
	end
	return false
end
check("modeles : bateau", has(high, Assets.Boat[1].Id) and has(low, Assets.Boat[1].Id))
check("modeles : buffle et zebre (depart)", has(low, Assets.Animals.Buffalo) and has(low, Assets.Animals.Zebra))
check("modeles : enclos et canon en qualite haute", has(high, Assets.Pen[1]) and has(high, Assets.Cannon))
check("logo dans l'etape Logo", LoadingPlan.build("Low")[1].Assets[1] == UIImages.get("logo_wild_rush"))
check("polices : FredokaOne et GothamBold", table.concat(LoadingPlan.FONTS, ",") == "FredokaOne,GothamBold")
check(
	"vignettes : buffle et zebre d'abord",
	LoadingPlan.species("Low")[1] == "Buffalo" and LoadingPlan.species("Low")[2] == "Zebra"
)
check("vignettes allegees en qualite basse", #LoadingPlan.species("Low") < #LoadingPlan.species("High"))

-- A2. progression monotone 0 -> 1, partiels, idempotence
math.randomseed(7)
for trial = 1, 60 do
	local steps = LoadingPlan.build(trial % 2 == 0 and "Low" or "High")
	local st = LoadingPlan.newState(steps, 100)
	local prev = LoadingPlan.progress(st)
	local okMono, okRange = prev == 0, true
	local order = {}
	for i = 1, #steps do
		order[i] = steps[i].Id
	end
	for i = #order, 2, -1 do
		local j = math.random(i)
		order[i], order[j] = order[j], order[i]
	end
	local t = 100
	for k, id in ipairs(order) do
		for d = 1, 3 do
			LoadingPlan.partial(st, id, d, 4)
			LoadingPlan.partial(st, id, d - 1, 4) -- un partiel plus petit ne fait jamais reculer
			local p = LoadingPlan.progress(st)
			okMono = okMono and p >= prev
			okRange = okRange and p >= 0 and p < 1
			prev = p
		end
		t += 0.1
		local status = ({ "ok", "timeout", "fail" })[math.random(3)]
		check("diagnostic : une ligne par etape", LoadingPlan.mark(st, id, status, t) ~= nil)
		check("diagnostic : pas de doublon", LoadingPlan.mark(st, id, "ok", t) == nil)
		LoadingPlan.partial(st, id, 0, 4) -- apres la fin : ignore
		local p = LoadingPlan.progress(st)
		okMono = okMono and p >= prev
		okRange = okRange and (p < 1 or k == #order)
		prev = p
	end
	check("progression monotone (essai " .. trial .. ")", okMono)
	check("progression < 1 tant qu'une etape reste (essai " .. trial .. ")", okRange)
	check("progression = 1 a la fin (essai " .. trial .. ")", LoadingPlan.progress(st) == 1)
end
local st0 = LoadingPlan.newState(LoadingPlan.build("High"), 0)
check(
	"partiel NaN ignore",
	(function()
		LoadingPlan.partial(st0, "Icons", 0 / 0, 0 / 0)
		return LoadingPlan.progress(st0) == 0
	end)()
)
check("etape inconnue ignoree", LoadingPlan.mark(st0, "Nope", "ok", 1) == nil)
local line = LoadingPlan.mark(st0, "Logo", "ok", 0.42)
check("ligne de diagnostic [Loading] t=… step=… ok", line == "[Loading] t=0.42 step=Logo ok")

-- A3. jamais bloquee, sortie forcee, affichage minimal
do
	local st = LoadingPlan.newState(LoadingPlan.build("High"), 50)
	local prev, mono, lines = 0, true, 0
	local forcedAt
	for i = 0, 400 do
		local now = 50 + i * 0.05
		lines += #LoadingPlan.expire(st, now)
		local p = LoadingPlan.progress(st)
		mono = mono and p >= prev
		prev = p
		local d = LoadingPlan.decide(st, now)
		if d and not forcedAt then
			forcedAt = { now - 50, d }
		end
	end
	check("aucune etape ne finit : progression monotone", mono)
	check("aucune etape ne finit : toutes en timeout au plus tard a MAX_TIME", LoadingPlan.allDone(st))
	check("aucune etape ne finit : barre pleine a la fin (jamais bloquee)", LoadingPlan.progress(st) == 1)
	check("une ligne de timeout par etape", lines == #st.Steps)
	check("sortie forcee a 15 s", forcedAt and forcedAt[2] == "forced" and math.abs(forcedAt[1] - 15) < 0.051)
	local st2 = LoadingPlan.newState(LoadingPlan.build("High"), 0)
	check("rien de pret, 14,9 s : on attend", LoadingPlan.decide(st2, 14.9) == nil)
	check("rien de pret, 15 s : forcee", LoadingPlan.decide(st2, 15) == "forced")
	local st3 = LoadingPlan.newState(LoadingPlan.build("Low"), 0)
	for _, s in ipairs(st3.Steps) do
		LoadingPlan.mark(st3, s.Id, "ok", 0.2)
	end
	check("tout pret a 0,2 s : affichage minimal respecte", LoadingPlan.decide(st3, 0.5) == nil)
	check("tout pret : sortie a MIN_SHOW", LoadingPlan.decide(st3, LoadingPlan.MIN_SHOW) == "ready")
	check("MIN_SHOW ~1 s", LoadingPlan.MIN_SHOW >= 0.8 and LoadingPlan.MIN_SHOW <= 1.5)
	check("fondu 0,4-0,6 s", LoadingPlan.FADE_TIME >= 0.4 and LoadingPlan.FADE_TIME <= 0.6)
	check("MAX_TIME ~15 s", LoadingPlan.MAX_TIME >= 12 and LoadingPlan.MAX_TIME <= 15)
	check("rotation des conseils 3,5 s", LoadingPlan.TIP_PERIOD == 3.5)
	check("libelle final", LoadingPlan.label(st3) == LoadingPlan.LABELS.Done)
	check("libelle : premiere etape en cours", LoadingPlan.label(st2) == LoadingPlan.LABELS.Logo)
end
check("pourcentage 0", LoadingPlan.percentText(0) == "0" .. NBSP .. "%")
check("pourcentage 42", LoadingPlan.percentText(0.425) == "42" .. NBSP .. "%")
check("pourcentage 99,9 -> 99", LoadingPlan.percentText(0.999) == "99" .. NBSP .. "%")
check("pourcentage 100", LoadingPlan.percentText(1) == "100" .. NBSP .. "%")

-- A4. conseils
local function banned(text)
	local low = " " .. text:lower():gsub("’", "'") .. " "
	for _, g in ipairs(Strings.GLOSSARY) do
		for _, bad in ipairs(g.Banned) do
			local b = bad:lower():gsub("’", "'"):gsub("%p", "%%%0")
			if low:find("[%s%p%d]" .. b .. "[%s%p%d]") then
				return bad
			end
		end
	end
	return nil
end
local FORBID = {
	Pc = { "Glisse", "glisse", "touche l’écran", "Touche un", "manette", " A pour", "sur A ", " X " },
	Touch = { "Espace", "Clique", "clique", "clavier", "flèches", "sur A", "sur X", "Stick" },
	Pad = { "Espace", "Clique", "clique", "Glisse", "glisse", "touche l’écran", "flèches" },
}
for _, kind in ipairs(DeviceProfile.KINDS) do
	local tips = LoadingPlan.tipsFor(kind)
	check(kind .. " : 12 a 16 conseils", #tips >= 12 and #tips <= 16)
	local joined = table.concat(tips, " | ")
	for _, s in ipairs(tips) do
		check(kind .. " « " .. s .. " » : <= 70 car.", utf8.len(s) <= 70)
		check(kind .. " « " .. s .. " » : typographie francaise", Strings.typo(s) == s)
		check(kind .. " « " .. s .. " » : pas d'apostrophe droite", not s:find("'", 1, true))
		check(kind .. " « " .. s .. " » : glossaire (" .. tostring(banned(s)) .. ")", banned(s) == nil)
		check(kind .. " « " .. s .. " » : tutoiement", not s:lower():find("vous") and not s:lower():find("votre"))
		check(
			kind .. " « " .. s .. " » : phrase (majuscule, ponctuation)",
			s:find("^[%u\195]") ~= nil and s:find("[%.!]$") ~= nil
		)
		for _, bad in ipairs(FORBID[kind]) do
			check(kind .. " « " .. s .. " » : rien d'un autre appareil (" .. bad .. ")", not s:find(bad, 1, true))
		end
	end
	check(kind .. " : saute pour attraper", joined:find("Saute pour attraper", 1, true) ~= nil)
	check(kind .. " : reste en selle pour capturer", joined:find("Reste en selle", 1, true) ~= nil)
	check(
		kind .. " : une variante compte comme une espèce",
		joined:find("variante compte comme une espèce", 1, true) ~= nil
	)
	check(kind .. " : habitats", joined:find("habitat", 1, true) ~= nil)
end
check("PC : Espace", table.concat(LoadingPlan.tipsFor("Pc"), " "):find("Appuie sur Espace", 1, true) ~= nil)
check(
	"tactile : touche l’écran",
	table.concat(LoadingPlan.tipsFor("Touch"), " "):find("touche l’écran", 1, true) ~= nil
)
check(
	"tactile : glisse pour sauter (geste reel)",
	table.concat(LoadingPlan.tipsFor("Touch"), " "):find("Glisse vers le haut", 1, true) ~= nil
)
check("manette : appuie sur A", table.concat(LoadingPlan.tipsFor("Pad"), " "):find("Appuie sur A", 1, true) ~= nil)
check(
	"support inconnu -> PC",
	table.concat(LoadingPlan.tipsFor("??"), "|") == table.concat(LoadingPlan.tipsFor("Pc"), "|")
)
check("memes conseils, meme nombre par appareil", #LoadingPlan.tipsFor("Pc") == #LoadingPlan.tipsFor("Touch"))

-- rotation : aleatoire, jamais deux fois de suite, chaque conseil une fois par tour
do
	math.randomseed(3)
	local list = LoadingPlan.tipsFor("Pc")
	local t = LoadingPlan.newTips(list, math.random)
	local last, repeatOk, cycleOk = nil, true, true
	local seen = {}
	local firstOrder = {}
	for i = 1, #list * 60 do
		local s = LoadingPlan.nextTip(t)
		repeatOk = repeatOk and s ~= last
		last = s
		seen[s] = true
		if i <= #list then
			table.insert(firstOrder, s)
		end
		if i % #list == 0 then
			local n = 0
			for _ in pairs(seen) do
				n += 1
			end
			cycleOk = cycleOk and n == #list
			seen = {}
		end
	end
	check("conseils : jamais deux fois de suite (960 tirages)", repeatOk)
	check("conseils : chaque conseil une fois par tour", cycleOk)
	check(
		"conseils : ordre melange (pas l'ordre de la liste)",
		table.concat(firstOrder, "|") ~= table.concat(list, "|")
	)
	local one = LoadingPlan.newTips({ "Seul." }, math.random)
	check("un seul conseil : pas d'erreur", LoadingPlan.nextTip(one) == "Seul." and LoadingPlan.nextTip(one) == "Seul.")
	check("aucun conseil : nil", LoadingPlan.nextTip(LoadingPlan.newTips({}, math.random)) == nil)
end

-- A5. mise en page
local SCREENS = {
	{ "360x640 telephone", { Touch = true, ViewW = 360, ViewH = 640, Last = "Enum.UserInputType.Touch" } },
	{ "390x844 telephone", { Touch = true, ViewW = 390, ViewH = 844, Last = "Enum.UserInputType.Touch" } },
	{ "844x390 telephone couche", { Touch = true, ViewW = 844, ViewH = 390, Last = "Enum.UserInputType.Touch" } },
	{ "768x1024 tablette", { Touch = true, ViewW = 768, ViewH = 1024, Last = "Enum.UserInputType.Touch" } },
	{ "1920x1080 PC", { Keyboard = true, ViewW = 1920, ViewH = 1080, Last = "Enum.UserInputType.MouseButton1" } },
	{
		"1920x1080 console",
		{ Gamepad = true, TenFoot = true, ViewW = 1920, ViewH = 1080, Last = "Enum.UserInputType.Gamepad1" },
	},
	{ "1366x768 PC", { Keyboard = true, ViewW = 1366, ViewH = 768 } },
	{ "640x360 petit paysage", { Touch = true, ViewW = 640, ViewH = 360 } },
}
local function inside(r, S)
	return r.x >= S.x and r.y >= S.y and r.x + r.w <= S.x + S.w and r.y + r.h <= S.y + S.h and r.w > 0 and r.h > 0
end
for _, sc in ipairs(SCREENS) do
	local name, caps = sc[1], sc[2]
	local profile = DeviceProfile.classify(caps)
	local w, h = caps.ViewW, caps.ViewH
	local L = LoadingPlan.layout(w, h, profile, { top = 58, left = 0, right = 0, bottom = 0 })
	local S = L.Safe
	check(name .. " : zone sure dans l'ecran", S.x >= 0 and S.y >= 58 and S.x + S.w <= w and S.y + S.h <= h)
	if profile.Form == "TV" then
		check(name .. " : marge TV 5 %", S.x >= math.floor(w * 0.05) and S.y >= math.floor(h * 0.05))
		check(
			name .. " : marge TV a droite et en bas",
			w - (S.x + S.w) >= math.floor(w * 0.05) and h - (S.y + S.h) >= math.floor(h * 0.05)
		)
	end
	for _, key in ipairs({ "Logo", "Strip", "Board", "Status", "Bar", "Tip" }) do
		check(name .. " : " .. key .. " dans la zone sure", inside(L[key], S))
	end
	for _, key in ipairs({ "Status", "Bar", "Tip" }) do
		check(name .. " : " .. key .. " dans le panneau de bois", inside(L[key], L.Board))
	end
	local pairsToCheck = {
		{ "Logo", "Strip" },
		{ "Logo", "Board" },
		{ "Strip", "Board" },
		{ "Status", "Bar" },
		{ "Bar", "Tip" },
		{ "Status", "Tip" },
	}
	for _, p in ipairs(pairsToCheck) do
		check(name .. " : " .. p[1] .. " / " .. p[2] .. " sans chevauchement", not MenuStyle.overlaps(L[p[1]], L[p[2]]))
	end
	local min = profile.Form == "TV" and 18 or 16
	for k, v in pairs(L.Sizes) do
		check(name .. " : texte " .. k .. " >= " .. min .. " px", v >= min)
	end
	check(name .. " : logo assez grand", L.Logo.h >= 40 and L.Logo.w >= 80)
	check(name .. " : logo 2:1 ou plus etroit", L.Logo.w <= 2 * L.Logo.h + 2)
	check(name .. " : barre >= 18 px", L.Bar.h >= 18)
	-- textes : tous les conseils de tous les supports tiennent (coupure aux mots : WRAP)
	for _, kind in ipairs(DeviceProfile.KINDS) do
		for _, s in ipairs(LoadingPlan.tipsFor(kind)) do
			local lines = math.ceil(Theme.textWidth(s, L.Sizes.Tip, "Body") / (L.Tip.w * LoadingPlan.WRAP))
			check(name .. " : conseil tient « " .. s .. " »", lines * L.Sizes.Tip * LoadingPlan.LINE <= L.Tip.h)
		end
	end
	local pw = math.floor(L.Sizes.Status * 3) -- meme largeur que le client
	for id, text in pairs(LoadingPlan.LABELS) do
		check(
			name .. " : etat « " .. id .. " » tient",
			Theme.textWidth(text, L.Sizes.Status, "Small") <= L.Status.w - pw
		)
	end
	check(name .. " : « 100 % » tient", Theme.textWidth(LoadingPlan.percentText(1), L.Sizes.Status, "Number") <= pw)
	check(name .. " : etat sur une ligne", L.Sizes.Status * 1.1 <= L.Status.h)
	-- vignettes : N vignettes et leur rebond dans la bande
	check(name .. " : vignettes en largeur", L.Icons * L.IconSize * 1.0 <= L.Strip.w)
	check(name .. " : rebond dans la bande", L.IconSize * 1.18 <= L.Strip.h)
	check(name .. " : 3 vignettes au moins", L.Icons >= 3)
end
for i = 1, 8 do
	for _, t in ipairs({ 0, 0.3, 1.7, 12.5 }) do
		local x, y = LoadingPlan.iconMotion(i, 8, t, 60)
		check("mouvement : x dans [0, 1[", x >= 0 and x < 1)
		check("mouvement : rebond vers le haut borne", y <= 0 and y >= -60 * 0.18 - 1e-9)
	end
end
check(
	"couleurs du Theme",
	LoadingPlan.COLORS.BarFill == Theme.Buttons.Play.Face and LoadingPlan.COLORS.Logo == Theme.UI.Coin
)

-- ===== B. LE VRAI SCRIPT SUR DE FAUX SERVICES =========================================================================
local SCRIPT_PATH = "src/ReplicatedFirst/Loading.client.lua"
local SCRIPT_SRC = fs.readFile(SCRIPT_PATH)
local MODULES = {
	LoadingPlan = LoadingPlan,
	Theme = Theme,
	DeviceProfile = DeviceProfile,
	UIImages = UIImages,
}

local function newSignal(registry)
	local sig = { list = {} }
	function sig:Connect(fn)
		local c = { Connected = true }
		function c:Disconnect()
			self.Connected = false
		end
		table.insert(sig.list, { fn = fn, c = c })
		table.insert(registry, c)
		return c
	end
	function sig:Fire(...)
		for _, e in ipairs(sig.list) do
			if e.c.Connected then
				e.fn(...)
			end
		end
	end
	return sig
end

-- opts : preload = "fast" | "stuck" | "fail" ; readyAt (s) ; gameLoadedAt (s) ; caps ; missingModules ; diag
local function runScript(opts)
	local W = { now = 0, sleepers = {}, conns = {}, prints = {}, warns = {}, preloads = {}, tweens = {}, errors = {} }
	local function resume(co, ...)
		local ok, err = coroutine.resume(co, ...)
		if not ok then
			table.insert(W.errors, tostring(err))
		end
	end
	local task = {}
	function task.spawn(fn, ...)
		local co = coroutine.create(fn)
		resume(co, ...)
		return co
	end
	function task.delay(t, fn, ...)
		local args = table.pack(...)
		table.insert(W.sleepers, { wake = W.now + (t or 0), fn = fn, args = args })
	end
	function task.wait(t)
		local co = coroutine.running()
		table.insert(W.sleepers, { wake = W.now + math.max(t or 0, 0.001), co = co })
		coroutine.yield()
		return t
	end
	local attrs = {}
	local caps = opts.caps or { Keyboard = true, ViewW = 1280, ViewH = 720 }
	local playerGui = roblox.Instance.new("Folder")
	playerGui.Name = "PlayerGui"
	local player = {
		WaitForChild = function(_, name)
			return name == "PlayerGui" and playerGui or nil
		end,
		GetAttribute = function(_, k)
			return attrs[k]
		end,
	}
	local folder = {
		WaitForChild = function(_, name)
			return { __mod = name }
		end,
	}
	local heartbeat = newSignal(W.conns)
	local camSignal = newSignal(W.conns)
	local camera = {
		ViewportSize = roblox.Vector2.new(caps.ViewW, caps.ViewH),
		GetPropertyChangedSignal = function()
			return camSignal
		end,
	}
	local services = {
		ReplicatedFirst = {
			RemoveDefaultLoadingScreen = function()
				W.removedAt = W.now
			end,
		},
		Players = { LocalPlayer = player },
		ReplicatedStorage = {
			WaitForChild = function(_, _name, timeout)
				if opts.missingModules then
					task.wait(timeout or 1e9)
					return nil
				end
				return folder
			end,
		},
		ContentProvider = {
			PreloadAsync = function(_, list, cb)
				table.insert(W.preloads, list)
				if opts.preload == "stuck" then
					coroutine.yield() -- jamais repris : le delai de l'etape doit la terminer
				elseif opts.preload == "fail" then
					error("HTTP 403")
				end
				for _, item in ipairs(list) do
					local idv = type(item) == "string" and item or "font"
					if cb then
						cb(idv, roblox.Enum.AssetFetchStatus.Success)
					end
				end
			end,
		},
		RunService = { Heartbeat = heartbeat },
		TweenService = {
			Create = function(_, inst, _info, goal)
				return {
					Play = function()
						for k, v in pairs(goal) do
							inst[k] = v
						end
						if inst.Name == "Fill" and goal.Size then
							table.insert(W.tweens, goal.Size.X.Scale)
						end
					end,
				}
			end,
		},
		UserInputService = {
			TouchEnabled = caps.Touch == true,
			KeyboardEnabled = caps.Keyboard == true,
			GamepadEnabled = caps.Gamepad == true,
			GetLastInputType = function()
				return caps.Last
			end,
			LastInputTypeChanged = newSignal(W.conns),
		},
		GuiService = {
			IsTenFootInterface = function()
				return caps.TenFoot == true
			end,
			GetGuiInset = function()
				return roblox.Vector2.new(0, 58), roblox.Vector2.new(0, 0)
			end,
		},
	}
	local game = {
		GetService = function(_, n)
			return services[n]
		end,
		IsLoaded = function()
			return W.now >= (opts.gameLoadedAt or 0)
		end,
	}
	local fakeRequire = function(m)
		if type(m) == "table" and m.__mod then
			if m.__mod == "Launch" then
				return {
					on = function(n)
						return n == "DIAGNOSTICS" and opts.diag ~= false
					end,
				}
			end
			return assert(MODULES[m.__mod], m.__mod)
		end
		error("require inattendu")
	end
	local env = {
		game = game,
		workspace = { CurrentCamera = camera },
		Instance = roblox.Instance,
		Enum = roblox.Enum,
		UDim2 = roblox.UDim2,
		UDim = roblox.UDim,
		Color3 = roblox.Color3,
		ColorSequence = roblox.ColorSequence,
		Vector2 = roblox.Vector2,
		TweenInfo = {
			new = function(...)
				return { ... }
			end,
		},
		Random = {
			new = function()
				return {
					NextInteger = function(_, a, b)
						return math.random(a, b)
					end,
				}
			end,
		},
		task = task,
		os = setmetatable({
			clock = function()
				return W.now
			end,
		}, { __index = os }),
		print = function(...)
			local parts = {}
			for i = 1, select("#", ...) do
				parts[i] = tostring((select(i, ...)))
			end
			table.insert(W.prints, table.concat(parts, " "))
		end,
		warn = function(...)
			table.insert(W.warns, tostring((...)))
		end,
		require = fakeRequire,
		math = math,
		string = string,
		table = table,
		utf8 = utf8,
		coroutine = coroutine,
		ipairs = ipairs,
		pairs = pairs,
		next = next,
		pcall = pcall,
		error = error,
		assert = assert,
		type = type,
		tostring = tostring,
		tonumber = tonumber,
		select = select,
		setmetatable = setmetatable,
	}
	local fn = luau.load(SCRIPT_SRC, { debugName = SCRIPT_PATH, environment = env })
	W.main = coroutine.create(fn)
	resume(W.main)
	W.playerGui = playerGui
	W.gui = playerGui:FindFirstChild("WildRushLoading")
	if W.gui then
		W.guiProps = {
			IgnoreGuiInset = W.gui.IgnoreGuiInset,
			ResetOnSpawn = W.gui.ResetOnSpawn,
			DisplayOrder = W.gui.DisplayOrder,
			ZIndexBehavior = W.gui.ZIndexBehavior,
		}
	end
	-- avance l'horloge virtuelle jusqu'a `t` (pas de 1/60 s), en reveillant les fils et en jouant les images
	function W.advanceTo(t)
		while W.now < t - 1e-9 do
			W.now = math.min(t, W.now + 1 / 60)
			if opts.readyAt and W.now >= opts.readyAt then
				attrs[LoadingPlan.READY_ATTR] = true
			end
			local again = true
			while again do
				again = false
				for i, s in ipairs(W.sleepers) do
					if s.wake <= W.now then
						table.remove(W.sleepers, i)
						if s.co then
							resume(s.co)
						else
							task.spawn(s.fn, table.unpack(s.args, 1, s.args.n))
						end
						again = true
						break
					end
				end
			end
			heartbeat:Fire(1 / 60)
		end
	end
	function W.alive()
		return #playerGui:GetChildren() > 0
	end
	function W.activeCount()
		local n = 0
		for _, d in ipairs(playerGui:GetDescendants()) do
			if d:IsA("GuiObject") and d.Active then
				n += 1
			end
		end
		return n
	end
	function W.openConns()
		local n = 0
		for _, c in ipairs(W.conns) do
			if c.Connected then
				n += 1
			end
		end
		return n
	end
	function W.exitTime()
		for _, p in ipairs(W.prints) do
			local t = p:match("^%[Loading%] t=([%d%.]+) step=exit")
			if t then
				return tonumber(t), p
			end
		end
		return nil
	end
	return W
end

local function monotone(list)
	for i = 2, #list do
		if list[i] < list[i - 1] then
			return false
		end
	end
	return true
end

-- B1. chargement rapide : affichage minimal, fondu, destruction complete
do
	local W = runScript({ preload = "fast", readyAt = 0.3 })
	check("rapide : RemoveDefaultLoadingScreen appele a t=0", W.removedAt == 0)
	check("rapide : ScreenGui cree tout de suite", W.gui ~= nil)
	check("rapide : IgnoreGuiInset", W.guiProps and W.guiProps.IgnoreGuiInset == true)
	check("rapide : ResetOnSpawn = false", W.guiProps and W.guiProps.ResetOnSpawn == false)
	check("rapide : DisplayOrder eleve", W.guiProps and W.guiProps.DisplayOrder >= 100)
	check(
		"rapide : ZIndex par freres (pas de Global)",
		W.guiProps and W.guiProps.ZIndexBehavior == roblox.Enum.ZIndexBehavior.Sibling
	)
	W.advanceTo(0.5)
	check("rapide : ecran visible a 0,5 s (pas de clignotement)", W.alive())
	check(
		"rapide : logo image affichee (chargee)",
		(function()
			local img = W.gui:FindFirstChild("LogoImage", true)
			local txt = W.gui:FindFirstChild("LogoText", true)
			return img and img.ImageTransparency == 0 and txt and txt.Visible == false
		end)()
	)
	check(
		"rapide : conseil affiche",
		(function()
			local tip = W.gui:FindFirstChild("Tip", true)
			return tip and #tip.Text > 10
		end)()
	)
	check(
		"rapide : vignettes d'animaux",
		(function()
			local strip = W.gui:FindFirstChild("Animals", true)
			return strip and #strip:GetChildren() >= 4
		end)()
	)
	check(
		"rapide : police du jeu (FredokaOne)",
		(function()
			local tip = W.gui:FindFirstChild("Tip", true)
			return tip and tip.Font == roblox.Enum.Font.FredokaOne
		end)()
	)
	W.advanceTo(0.95)
	check("rapide : encore affiche avant MIN_SHOW", W.alive())
	W.advanceTo(1.1)
	local t = W.exitTime()
	check("rapide : sortie « ready » vers 1 s", t ~= nil and t >= LoadingPlan.MIN_SHOW and t <= 1.1)
	check("rapide : plus rien d'Active des la sortie", W.alive() and W.activeCount() == 0)
	W.advanceTo(1.1 + LoadingPlan.FADE_TIME + 0.1)
	check("rapide : ScreenGui detruit apres le fondu", not W.alive())
	check("rapide : aucun Instance restant dans PlayerGui", #W.playerGui:GetDescendants() == 0)
	check("rapide : connexions coupees", W.openConns() == 0)
	check("rapide : barre monotone", monotone(W.tweens) and W.tweens[#W.tweens] == 1)
	check("rapide : script termine (aucun yield infini)", coroutine.status(W.main) == "dead")
	check("rapide : aucune erreur", #W.errors == 0 and #W.warns == 0)
	local loadingLines = 0
	for _, p in ipairs(W.prints) do
		if p:find("^%[Loading%]") then
			loadingLines += 1
		end
	end
	check("rapide : diagnostic discret (une ligne par etape + sortie)", loadingLines == 7)
	check(
		"rapide : lignes [Loading] t=… step=… ok",
		W.prints[1] and W.prints[1]:match("^%[Loading%] t=[%d%.]+ step=%a+ ok$") ~= nil
	)
	W.advanceTo(25)
	check("rapide : le filet de securite ne casse rien", #W.errors == 0)
end

-- B2. tout bloque : sortie forcee a 15 s, destruction, aucun fil bloquant
do
	local W = runScript({ preload = "stuck", gameLoadedAt = 1e9 })
	W.advanceTo(14.9)
	check("bloque : encore affiche a 14,9 s", W.alive())
	W.advanceTo(15.2)
	local t, line = W.exitTime()
	check("bloque : sortie forcee a 15 s", t ~= nil and t >= 15 and t <= 15.1 and line:find("forced") ~= nil)
	W.advanceTo(15.2 + LoadingPlan.FADE_TIME + 0.1)
	check("bloque : ScreenGui detruit", not W.alive() and #W.playerGui:GetDescendants() == 0)
	check("bloque : connexions coupees", W.openConns() == 0)
	check("bloque : script principal termine", coroutine.status(W.main) == "dead")
	check("bloque : barre monotone et pleine (timeouts)", monotone(W.tweens) and W.tweens[#W.tweens] == 1)
	local timeouts = 0
	for _, p in ipairs(W.prints) do
		if p:find("timeout$") then
			timeouts += 1
		end
	end
	check("bloque : une ligne timeout par etape", timeouts == 6)
	check("bloque : pas de spam en sortie", #W.prints <= 8)
	check("bloque : aucune erreur", #W.errors == 0)
end

-- B3. PreloadAsync en erreur : etapes « fail », sortie aux donnees
do
	local W = runScript({ preload = "fail", readyAt = 2 })
	W.advanceTo(2.15)
	local t = W.exitTime()
	check("echec de prechargement : sortie aux donnees (~2 s)", t ~= nil and t >= 2 and t < 2.2)
	check(
		"echec de prechargement : logo en texte de repli",
		(function()
			local txt = W.gui:FindFirstChild("LogoText", true)
			return txt ~= nil and txt.Visible == true
		end)()
	)
	W.advanceTo(4)
	check("echec de prechargement : detruit", not W.alive())
	check("echec de prechargement : aucune erreur remontee", #W.errors == 0)
end

-- B4. donnees lentes : barre qui avance sans reculer, sortie a l'arrivee des donnees
do
	local W = runScript({ preload = "fast", readyAt = 5.2, gameLoadedAt = 2 })
	W.advanceTo(4)
	check("donnees lentes : affiche a 4 s", W.alive())
	local pct = W.gui:FindFirstChild("Percent", true)
	check(
		"donnees lentes : pourcentage reel < 100 %",
		pct and pct.Text ~= LoadingPlan.percentText(1) and pct.Text ~= ""
	)
	local status = W.gui:FindFirstChild("Status", true)
	check("donnees lentes : etat « ton zoo »", status and status.Text == LoadingPlan.LABELS.Data)
	W.advanceTo(5.6)
	local t = W.exitTime()
	check("donnees lentes : sortie a l'arrivee des donnees", t ~= nil and t >= 5.2 and t <= 5.3)
	check("donnees lentes : barre monotone", monotone(W.tweens))
	W.advanceTo(7)
	check("donnees lentes : detruit", not W.alive())
end

-- B5. rotation des conseils dans le script (toutes les 3,5 s, sans repetition)
do
	local W = runScript({ preload = "stuck", gameLoadedAt = 1e9 })
	local tips, last, okRep = {}, nil, true
	for k = 0, 3 do
		W.advanceTo(k * LoadingPlan.TIP_PERIOD + 0.1)
		local s = W.gui:FindFirstChild("Tip", true).Text
		okRep = okRep and s ~= last
		last = s
		table.insert(tips, s)
	end
	check("script : conseil change toutes les 3,5 s sans repetition", okRep)
	W.advanceTo(20)
end

-- B6. telephone : liste allegee, conseils tactiles ; console : textes >= 18 px
do
	local W = runScript({
		preload = "fast",
		readyAt = 0.2,
		caps = { Touch = true, ViewW = 390, ViewH = 844, Last = "Enum.UserInputType.Touch" },
	})
	W.advanceTo(0.3)
	local tip = W.gui:FindFirstChild("Tip", true).Text
	local touchTips = table.concat(LoadingPlan.tipsFor("Touch"), "|")
	check("telephone : conseil tactile", touchTips:find(tip, 1, true) ~= nil)
	local total = 0
	for _, l in ipairs(W.preloads) do
		total += #l
	end
	local Wd = runScript({ preload = "fast", readyAt = 0.2 })
	Wd.advanceTo(0.3)
	local totalPc = 0
	for _, l in ipairs(Wd.preloads) do
		totalPc += #l
	end
	check("telephone : moins d'assets precharges que le PC", total < totalPc)
	check("telephone : pas de cout reseau superflu (<= 30 assets)", total <= 30 and totalPc <= 40)
	W.advanceTo(3)
	Wd.advanceTo(3)
	check("telephone : detruit", not W.alive() and not Wd.alive())

	local Wc = runScript({
		preload = "fast",
		readyAt = 0.2,
		caps = { Gamepad = true, TenFoot = true, ViewW = 1920, ViewH = 1080, Last = "Enum.UserInputType.Gamepad1" },
	})
	Wc.advanceTo(0.3)
	local small = true
	for _, d in ipairs(Wc.gui:GetDescendants()) do
		if d:IsA("TextLabel") and d.TextTransparency < 1 and not d.TextScaled and d.TextSize < 18 then
			small = false
		end
	end
	check("console : textes >= 18 px", small)
	check(
		"console : conseil manette",
		table.concat(LoadingPlan.tipsFor("Pad"), "|"):find(Wc.gui:FindFirstChild("Tip", true).Text, 1, true) ~= nil
	)
	local bar = Wc.gui:FindFirstChild("Bar", true)
	check(
		"console : barre dans la zone sure",
		bar.Position.X.Offset >= 96 and bar.Position.Y.Offset + bar.Size.Y.Offset <= 1080 - 54
	)
	Wc.advanceTo(3)
	check("console : detruit", not Wc.alive())
end

-- B7. modules absents : repli, sortie au plus tard a 15 s, aucune erreur
do
	local W = runScript({ missingModules = true })
	W.advanceTo(9)
	check("modules absents : fond affiche pendant l'attente", W.alive())
	W.advanceTo(16)
	check("modules absents : detruit au plus tard vers 15,5 s", not W.alive())
	check("modules absents : aucune erreur", #W.errors == 0)
	local W2 = runScript({ missingModules = true, readyAt = 11 })
	W2.advanceTo(11.8)
	check("modules absents : sortie aux donnees", not W2.alive())
end

-- ===== C. CABLAGE ======================================================================================================
local project = serde.decode("json", fs.readFile("default.project.json"))
local rf = project.tree.ReplicatedFirst
check(
	"Rojo : ReplicatedFirst mappe",
	rf ~= nil and rf["$className"] == "ReplicatedFirst" and rf["$path"] == "src/ReplicatedFirst"
)
check("Rojo : script Loading present", fs.isFile("src/ReplicatedFirst/Loading.client.lua"))
check(
	"Rojo : autres mappings inchanges",
	project.tree.ReplicatedStorage.WildRush["$path"] == "src/ReplicatedStorage/WildRush"
		and project.tree.ServerScriptService["$path"] == "src/ServerScriptService"
		and project.tree.StarterPlayer.StarterPlayerScripts["$path"] == "src/StarterPlayer/StarterPlayerScripts"
)
local removeAt = SCRIPT_SRC:find("RemoveDefaultLoadingScreen", 1, true)
local firstWait = SCRIPT_SRC:find("WaitForChild(", 1, true)
check("RemoveDefaultLoadingScreen avant toute attente", removeAt and firstWait and removeAt < firstWait)
for call in SCRIPT_SRC:gmatch("WaitForChild(%b())") do
	check("WaitForChild avec delai : " .. call, call:find(",", 1, true) ~= nil)
end
check(
	"aucun RemoteEvent nouveau",
	not SCRIPT_SRC:find("FireServer") and not SCRIPT_SRC:find("RemoteEvent") and not SCRIPT_SRC:find("InvokeServer")
)
check(
	"PreloadAsync sous pcall dans un task.spawn",
	SCRIPT_SRC:find("task.spawn(function()", 1, true) ~= nil
		and SCRIPT_SRC:find("pcall(function()\n\t\t\t\t\t\tContentProvider:PreloadAsync", 1, true) ~= nil
)
check("pas de ZIndexBehavior Global", not SCRIPT_SRC:find("ZIndexBehavior.Global", 1, true))
check("repli : meme delai maximal", SCRIPT_SRC:find("local FALLBACK_MAX = " .. LoadingPlan.MAX_TIME, 1, true) ~= nil)
check(
	"repli : meme attribut pret",
	SCRIPT_SRC:find('local FALLBACK_READY = "' .. LoadingPlan.READY_ATTR .. '"', 1, true) ~= nil
)
check("pas de police litterale (Theme.Font)", not SCRIPT_SRC:find("Enum.Font.FredokaOne", 1, true))
local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
check(
	"WildRushClient pose l'attribut « pret » a la reception des donnees",
	client:find('player:SetAttribute("' .. LoadingPlan.READY_ATTR .. '", true)', 1, true) ~= nil
		and client:find('if action == "Loaded" or action == "Progress" then', 1, true) ~= nil
)

print(string.format("chargement : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
