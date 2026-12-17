-- ModuleScript : StarterPlayerScripts/BattleUi
-- Arène des pets (PvE) : écran d'équipe (3 pets de la collection, type affiché), choix de l'étage de la tour, écran de combat (barres de PV, icônes de type,
-- flèche d'avantage, journal court, minuteur de tour), écran de résultat avec récompenses. 100 % code. Le client N'ENVOIE QU'UNE INTENTION par tour
-- (« attack », « skill », « swapN ») : tout le résultat vient du serveur (événements rejoués ici). Aucune erreur ne sort d'ici.
local BattleUi = {}

local TweenService = game:GetService("TweenService")
local FONT = Enum.Font.GothamBold

local function make(class, props, parent)
	local o = Instance.new(class)
	for k, v in pairs(props) do
		o[k] = v
	end
	o.Parent = parent
	return o
end

local function label(parent, props)
	props.BackgroundTransparency = 1
	props.Font = props.Font or FONT
	props.TextColor3 = props.TextColor3 or Color3.new(1, 1, 1)
	props.TextSize = props.TextSize or 14
	return make("TextLabel", props, parent)
end

local function button(parent, props)
	props.Font = FONT
	props.TextSize = props.TextSize or 14
	props.TextColor3 = props.TextColor3 or Color3.fromRGB(10, 30, 15)
	props.BackgroundColor3 = props.BackgroundColor3 or Color3.fromRGB(91, 227, 125)
	props.AutoButtonColor = true
	local b = make("TextButton", props, parent)
	make("UICorner", { CornerRadius = UDim.new(0, 10) }, b)
	make("UIStroke", { Color = Color3.fromRGB(20, 80, 40), Thickness = 2 }, b)
	return b
end

-- Avantage de type de MON pet actif sur l'adversaire : « ⬆ » (x1,5), « ⬇ » (x0,67) ou « ➡ ».
function BattleUi.advantage(Battle, myType, foeType)
	local m = Battle.typeMul(myType, foeType)
	return m > 1 and "⬆ avantage" or (m < 1 and "⬇ désavantage" or "➡ neutre")
end

-- LOT 12 B : état du bouton Spécial et pastilles de charge. `u.charge` (0..max) vient du moteur du lot 12 (Battle.CHARGE_MAX, 5 par défaut) ; si le moteur est
-- encore celui du lot 8 (pas de `charge`), on retombe sur la recharge `cd` : l'écran reste correct dans les deux cas. Pur (testé).
function BattleUi.specialState(Config, Battle, u)
	local sk = Battle.SKILLS and Battle.SKILLS[u.skill] or { name = "Spécial" }
	local name = (Config.TYPE_SPECIAL_NAME and Config.TYPE_SPECIAL_NAME[u.type]) or (Battle.SPECIAL_NAME and Battle.SPECIAL_NAME[u.type]) or sk.name or "Spécial" -- FUSION 12A : nom du spécial par type (Battle.SPECIAL_NAME)
	if type(u.charge) == "number" then
		local max = Battle.CHARGE_MAX or 5
		local c = math.max(0, math.min(max, math.floor(u.charge)))
		local ready = c >= max and not (type(u.stun) == "number" and u.stun > 0)
		return { charge = c, max = max, ready = ready, text = (c >= max) and ("✨ " .. name) or ("Spécial " .. c .. "/" .. max) }
	end
	local cd = type(u.cd) == "number" and u.cd or 0
	return { charge = nil, max = 0, ready = cd == 0, text = cd > 0 and (name .. " (" .. cd .. ")") or ("✨ " .. name) }
end

-- Texte d'efficacité (B.6), repli local si le module TypeFx de données n'est pas fourni : texte, couleur RGB ; nil si neutre.
BattleUi.EFFICACY = {
	{ min = 1.5, text = "Super efficace !", rgb = { 70, 220, 90 } },
	{ min = 1.2, text = "Efficace", rgb = { 150, 230, 120 } },
	{ max = 0.7, text = "Pas très efficace…", rgb = { 230, 70, 70 } },
	{ max = 0.95, text = "Peu efficace", rgb = { 255, 160, 50 } },
}
function BattleUi.efficacy(mult)
	if type(mult) ~= "number" or mult ~= mult or mult <= 0 then
		return nil
	end
	for _, e in ipairs(BattleUi.EFFICACY) do
		if (e.min ~= nil and mult >= e.min - 1e-9) or (e.max ~= nil and mult <= e.max + 1e-9) then
			return e.text, e.rgb
		end
	end
	return nil
end

-- Retour Studio : MINI-TUTORIEL du premier combat (3 étapes, Onboarding.FIGHT_STEPS). Bandeau sous le panneau de l'arène (ne masque jamais la liste) : consigne,
-- « Suivant › » (étape 1, dès qu'un pet est choisi), « ✔ Valider mon équipe » (étape 2), « Passer » (toujours). Rien n'y bloque le combat.
function BattleUi.glow(btn, thickness)
	local okS, stroke = pcall(function()
		return btn:FindFirstChildOfClass("UIStroke") -- un seul contour par bouton : celui de button() est recoloré
	end)
	if okS and stroke then
		stroke.Color = Color3.fromRGB(255, 240, 120)
		stroke.Thickness = thickness
	end
end
function BattleUi.tutoEnd(tuto, fire)
	tuto.step = 4
	tuto.done = true
	if tuto.frame then
		tuto.frame.Visible = false
	end
	pcall(fire, "cineSeen", "fightTuto")
end
function BattleUi.tutoRender(ui, tuto, Onb, teamSize, onAction)
	if not tuto.frame then
		local f = make("Frame", { Name = "FightTuto", AnchorPoint = Vector2.new(0, 0), Position = UDim2.new(0, 0, 1, 8), Size = UDim2.new(1, 0, 0, 88), BackgroundColor3 = Color3.fromRGB(255, 230, 120), Visible = false, ZIndex = 40 }, ui.panel)
		make("UICorner", { CornerRadius = UDim.new(0, 12) }, f)
		make("UIStroke", { Color = Color3.fromRGB(120, 80, 0), Thickness = 2 }, f)
		local txt = label(f, { Name = "Text", Position = UDim2.fromOffset(10, 4), Size = UDim2.new(1, -20, 0, 36), TextSize = 14, TextWrapped = true, TextColor3 = Color3.fromRGB(40, 28, 0), Text = "", ZIndex = 41 })
		local a = button(f, { Name = "TutoAct", Position = UDim2.new(0, 10, 1, -48), Size = UDim2.new(0.6, -14, 0, 44), Text = "", ZIndex = 41 })
		local sk = button(f, { Name = "TutoSkip", Position = UDim2.new(0.6, 4, 1, -48), Size = UDim2.new(0.4, -14, 0, 44), Text = "Passer", BackgroundColor3 = Color3.fromRGB(200, 200, 210), ZIndex = 41 })
		tuto.frame, tuto.act, tuto.skipBtn, tuto.text = f, a, sk, txt
		a.Activated:Connect(function()
			if tuto.onAction then
				tuto.onAction(tuto.actKind)
			end
		end)
		sk.Activated:Connect(function()
			if tuto.onAction then
				tuto.onAction("skip")
			end
		end)
	end
	tuto.onAction = onAction
	local steps = Onb and Onb.FIGHT_STEPS
	local st = steps and steps[tuto.step]
	if not st or tuto.done then
		tuto.frame.Visible = false
		return
	end
	tuto.frame.Visible = true
	tuto.text.Text = st.text
	if tuto.step == 1 then
		tuto.actKind = "next"
		tuto.act.Text = "Suivant ›"
		tuto.act.Visible = teamSize >= 1
	elseif tuto.step == 2 then
		tuto.actKind = "validate"
		tuto.act.Text = "✔ Valider mon équipe"
		tuto.act.Visible = teamSize >= 1
	else
		tuto.actKind = nil
		tuto.act.Visible = false
	end
end

-- REFONTE DU COMBAT (vue face à face) : si `fx.BattleScene` et `fx.BattleLayout` sont fournis (et `Config.BATTLE_FX.scene ~= false`), le combat s'affiche dans une scène
-- plein écran (BattleScene : créatures sur socles lumineux, carte adverse en haut à droite, carte du joueur en bas à gauche, journal et boutons en bas) ; sinon, ou si la
-- construction échoue, l'ancien panneau compact (lot 8) est utilisé tel quel. Remotes, payloads et protocole inchangés : ce module n'envoie que les mêmes intentions.
-- Lot 10 : `fx` (optionnel) = { Odds, IntroPlan, BattleIntro, TypeFx (client), TypeFxData (données), sound = fn(clé), reduced = mobile, iconUrl = fn(clé) -> url|nil }.
-- Intro avant le premier tour (BattleIntro, passable), effet par type à chaque attaque (spécial pour une compétence ou tous les `specialEvery` coups), texte
-- d'efficacité flottant, sons battle_start / atk_<type> / special_hit / special_ready / battle_win / battle_lose. Sans `fx` : écran du lot 8 inchangé.
function BattleUi.start(Config, Battle, player, gui, getState, fire, RBattle, fx)
	local TW = Config.TOWER
	local ok, ui = pcall(function()
		-- lot 26 (P4-6) : colonne de droite à 44 px (cible tactile minimale) : arène (0.3, -48), évolution (0.3, -96)
		local open = button(gui, { Name = "ArenaButton", AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0.3, -48), Size = UDim2.fromOffset(44, 44), Text = "⚔️", TextSize = 22, BackgroundColor3 = Color3.fromRGB(255, 159, 28) })
		local panel = make("Frame", { Name = "ArenaPanel", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(1, -16, 1, -16), BackgroundColor3 = Color3.fromRGB(28, 26, 44), Visible = false, ZIndex = 30 }, gui)
		make("UISizeConstraint", { MaxSize = Vector2.new(520, 420) }, panel) -- v3 : 520 x 420 au plus (écran d'équipe lisible), jamais plus grand que l'écran moins 8 px de chaque côté
		make("UICorner", { CornerRadius = UDim.new(0, 16) }, panel)
		make("UIStroke", { Color = Color3.fromRGB(255, 210, 63), Thickness = 3 }, panel)
		pcall(function() -- refonte v5 : identité « arène » (crochets d'angle, ruban de danger, coins francs, boutons blocs), purement visuelle et facultative
			local Kit = require(script.Parent:WaitForChild("UiKit", 5))
			Kit.identity(panel, "combat", { headH = 34, ruleY = 32 })
			Kit.watch(panel, "combat")
		end)
		local title = label(panel, { Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -60, 0, 26), TextSize = 18, Text = "⚔️ Arène des pets", TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 31 })
		-- lot 26 (P4-6) : zone d'appui 44 x 44 (transparente), dessin d'origine 30 x 26 conservé dans l'enfant « Face »
		local close = button(panel, { Position = UDim2.new(1, -47, 0, -3), Size = UDim2.fromOffset(44, 44), Text = "", BackgroundTransparency = 1, ZIndex = 32 })
		local closeFace = make("TextLabel", { Name = "Face", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.fromOffset(30, 26), Text = "✕", Font = FONT, TextSize = 14, TextColor3 = Color3.fromRGB(10, 30, 15), BackgroundColor3 = Color3.fromRGB(255, 99, 99), Active = false, ZIndex = 33 }, close)
		make("UICorner", { CornerRadius = UDim.new(0, 10) }, closeFace)
		local info = label(panel, { Position = UDim2.fromOffset(10, 34), Size = UDim2.new(1, -20, 0, 36), TextSize = 14, TextWrapped = true, Text = "", TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 31 })
		-- UI adaptative 2 : corps à DÉFILEMENT interne (sur téléphone la fenêtre fait <= 70 % x 80 % : l'écran d'équipe, qui demande 228 px, défile au lieu de
		-- déborder). CanvasSize (0, 0, 1, 0) = hauteur de la vue : rien ne change tant que le contenu tient (bureau, tablette, autres écrans du combat).
		local body = make("ScrollingFrame", { Position = UDim2.fromOffset(10, 74), Size = UDim2.new(1, -20, 1, -84), BackgroundTransparency = 1, BorderSizePixel = 0, ScrollBarThickness = 5, CanvasSize = UDim2.new(0, 0, 1, 0), ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 31 }, panel)
		return { open = open, panel = panel, title = title, close = close, info = info, body = body }
	end)
	if not ok then
		return nil
	end
	-- UI adaptative 2 : taille de la fenêtre d'après l'appareil (UiStyle.teamFit : téléphone <= 70 % x 80 %, ailleurs comme avant : écran - 16 px, 520 x 420 au plus).
	-- Sans fx.UiStyle / fx.deviceClass (tests anciens) : disposition d'origine inchangée.
	local FIT = { UiS = type(fx) == "table" and fx.UiStyle or nil, cls = nil }
	function FIT.apply()
		if not (FIT.UiS and type(FIT.UiS.teamFit) == "function" and type(fx.deviceClass) == "function") then
			return false
		end
		local okF = pcall(function()
			local a = gui.AbsoluteSize
			if a.X < 50 or a.Y < 50 then
				return
			end
			local cls = fx.deviceClass(a.X, a.Y)
			local F = FIT.UiS.teamFit(a.X, a.Y, cls)
			FIT.cls = cls
			ui.panel.Size = UDim2.fromOffset(F.w, F.h)
			ui.title.Position, ui.title.Size = UDim2.fromOffset(F.title.x, F.title.y), UDim2.fromOffset(F.title.w, F.title.h)
			ui.info.Position, ui.info.Size = UDim2.fromOffset(F.info.x, F.info.y), UDim2.fromOffset(F.info.w, F.info.h)
			ui.info.TextSize = cls == "phone" and 13 or 14
			ui.body.Position, ui.body.Size = UDim2.fromOffset(F.body.x, F.body.y), UDim2.fromOffset(F.body.w, F.body.h)
		end)
		return okF
	end
	-- Hauteur du contenu du corps : nil = hauteur de la vue (pas de défilement) ; n = n px (l'écran d'équipe sur une petite fenêtre).
	function FIT.canvas(h)
		pcall(function()
			if type(h) == "number" and h > ui.body.AbsoluteSize.Y + 0.5 then
				ui.body.CanvasSize = UDim2.fromOffset(0, math.ceil(h))
			else
				ui.body.CanvasSize = UDim2.new(0, 0, 1, 0)
			end
		end)
	end
	FIT.apply()
	pcall(function()
		gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(FIT.apply)
	end)
	local floor, team, mode = 1, {}, "team"
	-- Retour Studio : combat proposé par un PNJ sans équipe -> le serveur envoie { k = "needTeam", id } et le sélecteur s'ouvre (NPC.id : offre à relancer).
	-- TUTO : mini-tutoriel du TOUT PREMIER combat (Onboarding.FIGHT_STEPS, 3 étapes, passable, jamais bloquant), vu une fois par profil (cine.fightTuto).
	local NPC = { id = nil, foe = nil }
	-- retours Studio 4 : menu « Choisis ton combat » (cartes BattleLayout.fightMenu) avant l'écran d'équipe. stage = "menu" | "team" ; choice = "tower" | "pvp".
	local MENU = { stage = "team", choice = "tower", rewards = nil }
	pcall(function()
		local mod = game:GetService("ReplicatedStorage"):FindFirstChild("BattleRewards")
		if mod then
			MENU.rewards = require(mod)
		end
	end)
	local TUTO = { step = 0, done = false, frame = nil }
	local OnbMod = type(fx) == "table" and fx.Onboarding or nil
	-- audit des animations : le compteur de coups s'appelait aussi FX.hits, comme la fonction des effets de type ; au premier « start » la table écrasait la
	-- fonction et `pcall(FX.hits, ...)` échouait sans bruit : AUCUN effet de type (ni son d'attaque en scène) ne jouait. Compteur renommé FX.count.
	local FX = { on = type(fx) == "table" and Config.BATTLE_FX ~= nil and Config.BATTLE_FX.Enabled == true, count = { 0, 0 } }
	-- réglage « effets réduits partout » (Config.REVEAL.forceReduced) : ni secousse, ni gonflement, ni voile plein écran pendant le combat
	FX.reduceMotion = type(Config.REVEAL) == "table" and Config.REVEAL.forceReduced == true
	function FX.sound(key)
		if type(fx) == "table" and type(fx.sound) == "function" and key then
			pcall(fx.sound, key)
		end
	end
	function FX.icon(parent, key, x, y, size)
		local url = type(fx) == "table" and type(fx.iconUrl) == "function" and fx.iconUrl(key) or nil
		if url then
			return make("ImageLabel", { BackgroundTransparency = 1, Image = url, Position = UDim2.fromOffset(x, y), Size = UDim2.fromOffset(size, size), ZIndex = 34 }, parent)
		end
		return nil
	end
	local view, seconds, deadline, foeName, lastFloor = nil, 0, 0, "", 1
	local pick, pickDeadline, pickSent, lastReady = nil, 0, false, false -- lot 12 B : écran de choix des 3 cartes (D.5)
	local logLines = {}
	local widgets = {}
	local DU = { on = false, cam = nil, ask = nil, watch = nil, watchAt = 0, chosen = false } -- lot 13 : duel local (caméra, demande reçue, bandeau des spectateurs)
	local LV = { queued = false, note = nil } -- lot 14 : classé en direct (file d'attente ; fermée = le serveur lance directement le classé enregistré)
	-- Réglages locaux du combat (durée de la session : vitesse 1x / 2x / 3x, nombre de combats déjà vus pour proposer « Passer l'animation » dès le 2e). `fx.prefs`
	-- (table facultative fournie par le client) les conserve entre deux écrans ; rien n'est envoyé au serveur.
	local PREFS = type(fx) == "table" and type(fx.prefs) == "table" and fx.prefs or {}
	PREFS.speed, PREFS.seen = PREFS.speed or 1, PREFS.seen or 0
	local SC = { scene = nil, delay = 0, events = nil } -- refonte : scène face à face (nil = ancien panneau compact)
	local END = { token = 0, run = nil, pick = nil } -- écran de fin différé jusqu'à la fin du dernier coup (audit des animations)
	local function clear()
		for _, w in ipairs(widgets) do
			pcall(function()
				w:Destroy()
			end)
		end
		widgets = {}
		FIT.canvas(nil) -- UI adaptative 2 : chaque écran repart d'un corps sans défilement (l'écran d'équipe remet sa hauteur)
	end
	local function add(w)
		widgets[#widgets + 1] = w
		return w
	end
	local render

	local function unitText(u)
		local def = Config.PETS[u.p]
		return (Battle.TYPE_EMOJI[u.type] or "") .. " " .. def.name
	end

	-- Lot 10 : intro de combat (plan pur IntroPlan, exécuté par BattleIntro) ; sans module : son de début seulement.
	function FX.stopIntro()
		local h = FX.introH
		FX.introH = nil
		if type(h) == "table" and type(h.stop) == "function" then
			pcall(h.stop)
		end
	end
	function FX.intro(p)
		FX.stopIntro()
		if not (FX.on and Config.BATTLE_FX.intro and fx.IntroPlan and fx.BattleIntro and type(p.view) == "table") then
			FX.sound("battle_start")
			return
		end
		local st = getState()
		local pv = (st and st.battle and st.battle.pvp) or {}
		local function pets(sd)
			local out = {}
			for _, u in ipairs(sd.units or {}) do
				local def = Config.PETS[u.p]
				out[#out + 1] = { type = u.type, odds = fx.Odds and fx.Odds.forPet(Config, u.p, u.s, u.m) or nil, tier = def and def.tier or nil }
			end
			return out
		end
		local me, foe = p.view.sides[1], p.view.sides[2]
		local mu, fu = me.units[me.active], foe.units[foe.active]
		local meInfo = { name = player.DisplayName, userId = player.UserId, wins = pv.wins, losses = pv.losses, trophies = pv.trophies, league = st and st.battle and st.battle.league or nil, pets = pets(me) }
		local foeInfo = { name = p.foe, pets = pets(foe) }
		if p.duel and type(p.intro) == "table" and type(p.intro.me) == "table" and type(p.intro.foe) == "table" then -- lot 13 (B.4) : ratios de duel, ligues et trophées envoyés par le serveur
			meInfo = { name = p.intro.me.name, userId = p.intro.me.userId, wins = p.intro.me.wins, losses = p.intro.me.losses, trophies = p.intro.me.trophies, league = p.intro.me.league, pets = pets(me) }
			foeInfo = { name = p.intro.foe.name, userId = p.intro.foe.userId, wins = p.intro.foe.wins, losses = p.intro.foe.losses, trophies = p.intro.foe.trophies, league = p.intro.foe.league, pets = pets(foe) }
		end
		local plan = fx.IntroPlan.plan({
			mode = p.duel and "duel" or (p.pvp and "pvp" or (p.npc and "npc" or "tower")), countdown = false, advantage = (mu and fu) and Battle.typeMul(mu.type, fu.type) or 1,
			me = meInfo, foe = foeInfo,
		}, { fmtOdds = fx.Odds and fx.Odds.label or nil })
		FX.introH = fx.BattleIntro.play(gui, plan, { -- poignée gardée : l'intro s'arrête si la scène se ferme ou si un autre combat commence
			thumbnail = function(uid)
				return "rbxthumb://type=AvatarHeadShot&id=" .. tostring(uid) .. "&w=150&h=150"
			end,
			sound = function()
				FX.sound("battle_start")
			end,
		})
	end

	-- Lot 10 : effets d'attaque par type pour les coups d'un tour (décalés de 0,6 s), texte d'efficacité sur la cible.
	-- audit des animations : les effets de type suivent la MÊME chronologie que la scène (BattleLayout.timeline : vitesse 1x / 2x / 3x, case plus longue après un
	-- spécial), sont annulés par « Passer » (FX.skip : effets en cours arrêtés, effets programmés oubliés) et par la fermeture de la scène ; en scène face à face ils
	-- sont dessinés SOUS les cartes de PV (plan 4 de la racine de la scène), voile plein écran plafonné (éteint en effets réduits), trace au sol écourtée à 1 s.
	FX.gen, FX.live = 0, {}
	function FX.skip()
		FX.gen = FX.gen + 1
		for _, h in ipairs(FX.live) do
			pcall(h.stop)
		end
		FX.live = {}
	end
	function FX.hits(events)
		if not (FX.on and Config.BATTLE_FX.typeFx and fx.TypeFx and fx.TypeFxData) then
			return
		end
		local BLm = fx.BattleLayout
		local times = {}
		if BLm and type(BLm.timeline) == "function" then
			for _, it in ipairs(BLm.timeline(events, PREFS.speed).items) do
				times[it.index] = it.at
			end
		end
		local gen, scene0 = FX.gen, SC.scene
		local live = {}
		for _, h in ipairs(FX.live) do -- on ne garde que les effets encore en cours (liste bornée)
			if not h.isDone() then
				live[#live + 1] = h
			end
		end
		FX.live = live
		local k = 0
		for i, ev in ipairs(events or {}) do
			if type(ev) == "table" and ev.t == "hit" and (ev.side == 1 or ev.side == 2) then
				FX.count[ev.side] = FX.count[ev.side] + 1
				local special = ev.special == true -- FUSION 12A : le spécial est porté par l'événement du moteur (charge 5/5), plus un coup sur 5
				local typ = Battle.SPECIES_TYPE[ev.p]
				local data = fx.TypeFxData.get(typ)
				local readySoon = ev.side == 1 and ev.charge == 4 -- FUSION 12A : prêt au prochain coup
				local mul = ev.mul
				task.delay(times[i] or (0.6 * k), function()
					if FX.gen ~= gen or SC.scene ~= scene0 then -- « Passer », ou scène fermée / remplacée entre-temps : rien ne s'affiche
						return
					end
					pcall(function()
						local mine, theirs, shakeFrame
						local parent, extra = gui, nil
						if SC.scene then -- scène face à face : positions projetées au-dessus des deux créatures
							local mx, my = SC.scene.anchor(1)
							local tx, ty = SC.scene.anchor(2)
							mine, theirs, shakeFrame = Vector2.new(mx, my), Vector2.new(tx, ty), nil -- v3 : la scène gère elle-même sa secousse (monde 3D seul, plafonnée)
							parent = SC.scene.root
							extra = { zIndex = 4, flashMax = 0.35, noFlash = FX.reduceMotion == true, maxLinger = 1, speed = PREFS.speed }
						else
							local ap, sz = ui.panel.AbsolutePosition, ui.panel.AbsoluteSize
							local bodyY = ap.Y + 74
							mine = Vector2.new(ap.X + sz.X * 0.25, bodyY + 50)
							theirs = Vector2.new(ap.X + sz.X * 0.75, bodyY + 10)
							shakeFrame = ui.panel
						end
						local from, to = mine, theirs
						if ev.side == 2 then
							from, to = theirs, mine
						end
						local po = {
							from = from, to = to, reduced = fx.reduced == true, shakeFrame = FX.reduceMotion ~= true and shakeFrame or nil,
							sound = function(key)
								FX.sound(key == "special" and "special_hit" or Config.ATK_SOUND[typ])
							end,
						}
						for kk, vv in pairs(extra or {}) do
							po[kk] = vv
						end
						local h = fx.TypeFx.play(parent, data, special, po)
						if type(h) == "table" and type(h.stop) == "function" and type(h.isDone) == "function" and #FX.live < 16 then
							FX.live[#FX.live + 1] = h
						end
						local text, rgb = fx.TypeFxData.efficacy(mul)
						if text and not SC.scene then -- en scène face à face, le message de type est affiché par la scène (avant le nombre)
							fx.TypeFx.floatText(gui, text, rgb, to.X, to.Y - 28)
						end
						if readySoon and not SC.scene then -- en scène face à face, le flash du bouton Spécial joue « special_ready » quand la charge est pleine
							FX.sound("special_ready")
						end
					end)
				end)
				k = k + 1
			end
		end
	end

	local function renderTeam()
		local st = getState()
		local b = st and st.battle or { team = {}, best = 0, fightsLeft = TW.dailyFights, repeatsLeft = TW.dailyRepeats }
		if #team == 0 then
			for _, v in ipairs(b.team or {}) do
				team[#team + 1] = v
			end
		end
		floor = math.min(math.max(1, floor), math.min(TW.floors, b.best + 1))
		ui.title.Text = NPC.id and ("⚔️ Combat : " .. tostring(NPC.foe or "")) or "⚔️ Tour des Dresseurs"
		ui.info.Text = "Meilleur étage : " .. b.best .. "/" .. TW.floors .. " · combats restants aujourd'hui : " .. b.fightsLeft .. "\nChoisis jusqu'à " .. TW.teamSize .. " pets (touche pour ajouter / retirer)."
		local y = 0
		local n = 0
		for i = 1, Config.SLOTS_MAX do
			local sl = st and st.slots and st.slots[i]
			if sl and sl.k == "p" then
				n = n + 1
				local col = (n - 1) % 2
				local row = (n - 1) // 2
				local selected = false
				for _, v in ipairs(team) do
					if v == i then
						selected = true
					end
				end
				local def = Config.PETS[sl.p]
				local btn = add(button(ui.body, { Position = UDim2.new(col * 0.5, col * 4, 0, row * 28), Size = UDim2.new(0.5, -4, 0, 26), Text = (selected and "✅ " or "") .. Battle.TYPE_EMOJI[Battle.SPECIES_TYPE[sl.p]] .. " " .. def.name, TextSize = 14, BackgroundColor3 = selected and Color3.fromRGB(255, 210, 63) or Color3.fromRGB(70, 74, 110), TextColor3 = selected and Color3.fromRGB(40, 30, 0) or Color3.new(1, 1, 1), ZIndex = 32 }))
				if TUTO.step == 1 then -- mini-tutoriel, étape 1 : la liste des pets est surlignée
					BattleUi.glow(btn, 3)
				end
				btn.Activated:Connect(function()
					local at
					for k, v in ipairs(team) do
						if v == i then
							at = k
						end
					end
					if at then
						table.remove(team, at)
					elseif #team < TW.teamSize then
						team[#team + 1] = i
					end
					fire("setTeam", team)
					if TUTO.step == 1 and OnbMod then
						TUTO.step = OnbMod.fightStep(1, #team, "pick")
					end
					render()
				end)
				y = math.max(y, row * 28 + 28)
			end
		end
		if n == 0 then
			add(label(ui.body, { Size = UDim2.new(1, 0, 0, 40), Text = "Fais d'abord éclore des pets !", ZIndex = 32 }))
		end
		if not NPC.id then -- combat de PNJ : ni étage ni classé (un seul choix : l'équipe, puis Combattre)
			local prev = add(button(ui.body, { Position = UDim2.new(0, 0, 1, -34), Size = UDim2.fromOffset(34, 30), Text = "‹", ZIndex = 32 }))
			local nxt = add(button(ui.body, { Position = UDim2.new(0, 130, 1, -34), Size = UDim2.fromOffset(34, 30), Text = "›", ZIndex = 32 }))
			add(label(ui.body, { Position = UDim2.new(0, 36, 1, -34), Size = UDim2.fromOffset(94, 30), Text = "Étage " .. floor .. (TW.bosses[floor] and " 👑" or ""), ZIndex = 32 }))
			prev.Activated:Connect(function()
				floor = math.max(1, floor - 1)
				render()
			end)
			nxt.Activated:Connect(function()
				floor = math.min(math.min(TW.floors, b.best + 1), floor + 1)
				render()
			end)
			local pv = b.pvp or { trophies = 0, wins = 0, losses = 0, fightsLeft = Config.PVP.dailyFights, hasDefense = false }
			add(label(ui.body, { Position = UDim2.new(0, 0, 1, -68), Size = UDim2.new(1, 0, 0, 14), TextSize = 12, Text = "🏆 " .. pv.trophies .. " trophées · " .. pv.wins .. " V / " .. pv.losses .. " D · classés restants : " .. pv.fightsLeft, ZIndex = 32 }))
			local def = add(button(ui.body, { Position = UDim2.new(0, 0, 1, -106), Size = UDim2.new(0.5, -3, 0, 28), Text = pv.hasDefense and "🛡 Défense ✔" or "🛡 Défense", BackgroundColor3 = Color3.fromRGB(74, 163, 255), ZIndex = 32 }))
			def.Activated:Connect(function()
				fire("setTeam", team)
				fire("pvpDefense")
			end)
			local rk = add(button(ui.body, { Position = UDim2.new(0.5, 3, 1, -106), Size = UDim2.new(0.5, -3, 0, 28), Text = LV.queued and "✖ Annuler la recherche" or "🏆 Combat classé", BackgroundColor3 = LV.queued and Color3.fromRGB(255, 99, 99) or Color3.fromRGB(184, 120, 255), ZIndex = 32 }))
			rk.Activated:Connect(function()
				if LV.queued then -- lot 14 : annulation pendant l'attente (refusée par le serveur une fois la téléportation lancée)
					fire("liveCancel")
					return
				end
				fire("setTeam", team)
				fire("liveQueue") -- lot 14 : file en direct si elle est ouverte, sinon le serveur lance le classé enregistré (pvpStart)
			end)
		end
		if LV.note then
			ui.info.Text = LV.note
		end
		local go = add(button(ui.body, { Name = "FightGo", Position = UDim2.new(1, -150, 1, -34), Size = UDim2.fromOffset(150, 30), Text = "⚔️ Combattre", ZIndex = 32 }))
		if TUTO.step == 3 then -- mini-tutoriel, étape 3 : le bouton Combattre est surligné
			BattleUi.glow(go, 4)
		end
		go.Activated:Connect(function()
			if #team == 0 then -- retour Studio : plus d'échec silencieux sans équipe
				ui.info.Text = n > 0 and ("👆 Choisis d'abord 1 à " .. TW.teamSize .. " pets dans la liste, puis « Combattre ».") or "Il te faut au moins un pet : fais éclore un œuf d'abord."
				FX.sound("click")
				return
			end
			if TUTO.step >= 1 and TUTO.step <= 3 then
				BattleUi.tutoEnd(TUTO, fire)
			end
			fire("setTeam", team)
			if NPC.id then
				local id = NPC.id
				NPC.id, NPC.foe = nil, nil
				lastFloor = 0
				fire("npcAnswer", { id = id, action = "accept", confirm2 = false }) -- le serveur relance l'offre du PNJ (tout est revalidé)
			else
				lastFloor = floor
				fire("towerStart", floor)
			end
		end)
		BattleUi.tutoRender(ui, TUTO, OnbMod, #team, function(action)
			if action == "validate" then
				fire("setTeam", team)
			end
			if action == "skip" then
				BattleUi.tutoEnd(TUTO, fire)
			elseif OnbMod then
				TUTO.step = OnbMod.fightStep(TUTO.step, #team, action)
			end
			render()
		end)
	end

	-- v3 : écran de choix d'équipe lisible (BattleLayout.teamCards / autoTeam / fightState / teamRects). Ancres stables pour le tutoriel : TeamPicker (cadre),
	-- TeamSlot1..3 (emplacements, toucher = retirer), TeamList (cartes des pets, toucher = ajouter / retirer), TeamAuto (meilleure équipe), TeamHelp (aide),
	-- TeamConfirm (rangée du bas : étage et Combattre), FightButton (« Combattre », inactif tant que l'équipe est vide : rien n'est envoyé).
	-- Mêmes intentions qu'avant : setTeam (liste d'emplacements, revalidée par le serveur), towerStart, pvpDefense, liveQueue / liveCancel.
	local BL = type(fx) == "table" and fx.BattleLayout or nil
	local function renderTeamV3()
		local st = getState()
		local b = st and st.battle or { team = {}, best = 0, fightsLeft = TW.dailyFights, repeatsLeft = TW.dailyRepeats }
		if #team == 0 then
			for _, v in ipairs(b.team or {}) do
				team[#team + 1] = v
			end
		end
		floor = math.min(math.max(1, floor), math.min(TW.floors, b.best + 1))
		local cards = BL.teamCards(st and st.slots, { Config = Config, Battle = Battle, team = team, max = Config.SLOTS_MAX })
		local valid = {}
		for _, c in ipairs(cards) do
			valid[c.slot] = c
		end
		local kept = {}
		for _, v in ipairs(team) do -- un emplacement vendu ou vidé sort de l'équipe affichée (le serveur revalide de toute façon)
			if valid[v] and #kept < TW.teamSize then
				kept[#kept + 1] = v
			end
		end
		team = kept
		for _, c in ipairs(cards) do
			c.selected = false
			c.pick = nil
		end
		for k, v in ipairs(team) do
			valid[v].selected = true
			valid[v].pick = k
		end
		local isPvp = MENU.choice == "pvp" and not NPC.id
		ui.title.Text = isPvp and "🏆 Classé · ton équipe" or "⚔️ Tour des Dresseurs"
		ui.info.Text = isPvp and "Choisis 3 pets puis « Combattre » : adversaire selon tes trophées." or ("Meilleur étage : " .. b.best .. "/" .. TW.floors .. " · combats restants : " .. b.fightsLeft)
		if BL and type(BL.fightMenu) == "function" and not NPC.id and not (TUTO.step >= 1 and TUTO.step <= 3) then -- retour au menu des combats
			ui.title.Size = UDim2.new(1, -160, 0, 26)
			local back = add(button(ui.panel, { Name = "MenuBack", Position = UDim2.new(1, -150, 0, 0), Size = UDim2.fromOffset(98, 44), Text = "‹ Combats", TextSize = 14, BackgroundColor3 = Color3.fromRGB(74, 163, 255), ZIndex = 33 }))
			back.Activated:Connect(function()
				FX.sound("click")
				MENU.stage = "menu"
				render()
			end)
		end
		local W, H = 340, 256
		pcall(function()
			local a = ui.body.AbsoluteSize
			if type(a.X) == "number" and a.X > 0 and type(a.Y) == "number" and a.Y > 0 then
				W, H = a.X, a.Y
			end
		end)
		if FIT.cls and H < 228 then
			W = W - 6 -- le corps va défiler : place pour la barre de défilement
		end
		local R = BL.teamRects(W, H)
		local function px(r)
			return UDim2.fromOffset(r.x, r.y), UDim2.fromOffset(r.w, r.h)
		end
		local root = add(make("Frame", { Name = "TeamPicker", Size = UDim2.fromOffset(R.list.w, math.max(H, R.prev.y + R.prev.h)), BackgroundTransparency = 1, ZIndex = 31 }, ui.body))
		FIT.canvas(math.max(H, R.prev.y + R.prev.h)) -- UI adaptative 2 : fenêtre basse (téléphone) -> le corps défile, rien ne déborde
		pcall(function()
			ui.body.CanvasPosition = FIT.keep or Vector2.new(0, 0) -- toucher un pet ne ramène pas la liste en haut
		end)
		local function setTeam(list)
			team = list
			fire("setTeam", team)
			render()
		end
		local function toggle(slot)
			local at
			for k, v in ipairs(team) do
				if v == slot then
					at = k
				end
			end
			local list = {}
			for _, v in ipairs(team) do
				list[#list + 1] = v
			end
			if at then
				table.remove(list, at)
			elseif #list < TW.teamSize then
				list[#list + 1] = slot
			else
				FX.sound("refuse")
				return
			end
			FX.sound("click")
			setTeam(list)
		end
		for i = 1, 3 do
			local c = team[i] and valid[team[i]] or nil
			local pos, size = px(R.slots[i])
			local sb = button(root, { Name = "TeamSlot" .. i, Position = pos, Size = size, Text = "", TextSize = 14, BackgroundColor3 = c and Color3.fromRGB(255, 210, 63) or Color3.fromRGB(52, 50, 76), ZIndex = 32 })
			label(sb, { Name = "SlotName", Position = UDim2.fromOffset(4, 4), Size = UDim2.new(1, -8, 0, 22), TextSize = 15, TextTruncate = Enum.TextTruncate.AtEnd, Text = c and (c.icon .. " " .. c.name) or ("➕ Place " .. i), TextColor3 = c and Color3.fromRGB(40, 30, 0) or Color3.fromRGB(200, 204, 222), ZIndex = 33 })
			label(sb, { Name = "SlotInfo", Position = UDim2.fromOffset(4, 28), Size = UDim2.new(1, -8, 0, 20), TextSize = 12, Text = c and ("Niv. " .. c.level .. " · ⚡ " .. Config.fmt(c.power)) or "vide", TextColor3 = c and Color3.fromRGB(60, 46, 0) or Color3.fromRGB(170, 174, 196), ZIndex = 33 })
			sb.Activated:Connect(function()
				if c then
					toggle(c.slot)
				end
			end)
		end
		local pos, size = px(R.auto)
		local auto = button(root, { Name = "TeamAuto", Position = pos, Size = size, Text = "⚡\nAuto", TextSize = 14, BackgroundColor3 = Color3.fromRGB(74, 163, 255), ZIndex = 32 })
		auto.Activated:Connect(function()
			if #cards == 0 then
				FX.sound("refuse")
				return
			end
			FX.sound("click")
			setTeam(BL.autoTeam(cards, TW.teamSize))
		end)
		pos, size = px(R.list)
		local list = make("ScrollingFrame", { Name = "TeamList", Position = pos, Size = size, BackgroundColor3 = Color3.fromRGB(20, 18, 34), BackgroundTransparency = 0.2, BorderSizePixel = 0, ScrollBarThickness = 6, CanvasSize = UDim2.fromOffset(0, 0), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y, ZIndex = 32 }, root)
		make("UICorner", { CornerRadius = UDim.new(0, 10) }, list)
		make("UIGridLayout", { CellSize = UDim2.fromOffset(R.cardW, R.cardH), CellPadding = UDim2.fromOffset(BL.GAP, BL.GAP), SortOrder = Enum.SortOrder.LayoutOrder }, list)
		for k, c in ipairs(cards) do
			local card = button(list, { Name = "TeamCard" .. c.slot, LayoutOrder = k, Text = "", BackgroundColor3 = c.selected and Color3.fromRGB(255, 210, 63) or Color3.fromRGB(70, 74, 110), ZIndex = 33 })
			label(card, { Name = "CardName", Position = UDim2.fromOffset(6, 3), Size = UDim2.new(1, -12, 0, 22), TextSize = 14, TextXAlignment = Enum.TextXAlignment.Left, TextTruncate = Enum.TextTruncate.AtEnd, Text = (c.selected and ("✓" .. c.pick .. " ") or "") .. c.icon .. " " .. c.name, TextColor3 = c.selected and Color3.fromRGB(40, 30, 0) or Color3.new(1, 1, 1), ZIndex = 34 })
			label(card, { Name = "CardInfo", Position = UDim2.fromOffset(6, 25), Size = UDim2.new(1, -12, 0, 18), TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, Text = "Niv. " .. c.level .. " · ⚡ " .. Config.fmt(c.power), TextColor3 = c.selected and Color3.fromRGB(60, 46, 0) or Color3.fromRGB(214, 218, 236), ZIndex = 34 })
			card.Activated:Connect(function()
				toggle(c.slot)
			end)
		end
		local fs = BL.fightState(team, #cards)
		pos, size = px(R.help)
		local help = label(root, { Name = "TeamHelp", Position = pos, Size = size, TextSize = 13, Text = LV.note or fs.help, TextTruncate = Enum.TextTruncate.AtEnd, TextColor3 = fs.enabled and Color3.fromRGB(200, 230, 210) or Color3.fromRGB(255, 210, 120), ZIndex = 32 })
		local pv = b.pvp or { trophies = 0, wins = 0, losses = 0, fightsLeft = Config.PVP.dailyFights, hasDefense = false }
		pos, size = px(R.defense)
		local def = button(root, { Name = "TeamDefense", Position = pos, Size = size, Text = pv.hasDefense and "🛡 Défense ✔" or "🛡 Défense", BackgroundColor3 = Color3.fromRGB(74, 163, 255), ZIndex = 32 })
		def.Activated:Connect(function()
			fire("setTeam", team)
			fire("pvpDefense")
		end)
		pos, size = px(R.ranked)
		local rk = button(root, { Name = "TeamRanked", Position = pos, Size = size, Text = LV.queued and "✖ Annuler" or ("🏆 Classé · " .. tostring(pv.trophies)), BackgroundColor3 = LV.queued and Color3.fromRGB(255, 99, 99) or Color3.fromRGB(184, 120, 255), ZIndex = 32 })
		rk.Activated:Connect(function()
			if LV.queued then -- lot 14 : annulation pendant l'attente (refusée par le serveur une fois la téléportation lancée)
				fire("liveCancel")
				return
			end
			fire("setTeam", team)
			fire("liveQueue") -- lot 14 : file en direct si elle est ouverte, sinon le serveur lance le classé enregistré (pvpStart)
		end)
		local row = make("Frame", { Name = "TeamConfirm", Position = UDim2.fromOffset(0, R.prev.y), Size = UDim2.fromOffset(R.list.w, R.prev.h), BackgroundTransparency = 1, ZIndex = 32 }, root)
		local function inRow(r)
			return UDim2.fromOffset(r.x, 0), UDim2.fromOffset(r.w, r.h)
		end
		pos, size = inRow(R.prev)
		local prev = button(row, { Name = "FloorPrev", Position = pos, Size = size, Text = "‹", TextSize = 20, ZIndex = 33 })
		pos, size = inRow(R.next)
		local nxt = button(row, { Name = "FloorNext", Position = pos, Size = size, Text = "›", TextSize = 20, ZIndex = 33 })
		pos, size = inRow(R.floor)
		label(row, { Name = "FloorLabel", Position = pos, Size = size, TextSize = 15, Text = "Étage " .. floor .. (TW.bosses[floor] and " 👑" or ""), ZIndex = 33 })
		if isPvp then -- le classé n'a pas d'étage : flèches et étiquette masquées
			prev.Visible, nxt.Visible = false, false
			for _, w in ipairs(row:GetChildren()) do
				if w.Name == "FloorLabel" then
					w.Text = "🏆 Classé"
				end
			end
		end
		prev.Activated:Connect(function()
			floor = math.max(1, floor - 1)
			render()
		end)
		nxt.Activated:Connect(function()
			floor = math.min(math.min(TW.floors, b.best + 1), floor + 1)
			render()
		end)
		pos, size = inRow(R.fight)
		local go = button(row, { Name = "FightButton", Position = pos, Size = size, Text = "⚔️ Combattre", TextSize = 18, BackgroundColor3 = fs.enabled and Color3.fromRGB(91, 227, 125) or Color3.fromRGB(96, 98, 112), TextColor3 = fs.enabled and Color3.fromRGB(10, 30, 15) or Color3.fromRGB(214, 216, 226), ZIndex = 33 })
		go.AutoButtonColor = fs.enabled
		pcall(function()
			go:SetAttribute("Enabled", fs.enabled) -- lisible par le tutoriel (équipe vide = false)
		end)
		go.Activated:Connect(function()
			if #team == 0 then -- équipe vide : rien n'est envoyé, l'aide passe en rouge
				FX.sound("refuse")
				help.Text = BL.fightState(team, #cards).help
				help.TextColor3 = Color3.fromRGB(255, 120, 120)
				return
			end
			if TUTO.step >= 1 and TUTO.step <= 3 then
				BattleUi.tutoEnd(TUTO, fire)
			end
			fire("setTeam", team)
			if NPC.id then -- combat proposé par un PNJ : le serveur relance l'offre (tout est revalidé)
				local id = NPC.id
				NPC.id, NPC.foe = nil, nil
				lastFloor = 0
				fire("npcAnswer", { id = id, action = "accept", confirm2 = false })
			elseif isPvp then -- combat choisi dans le menu : classé (file en direct si ouverte, sinon classé enregistré ; le serveur décide)
				lastFloor = 0
				fire("liveQueue")
			else
				lastFloor = floor
				fire("towerStart", floor)
			end
		end)
		BattleUi.tutoRender(ui, TUTO, OnbMod, #team, function(action)
			if action == "validate" then
				fire("setTeam", team)
			end
			if action == "skip" then
				BattleUi.tutoEnd(TUTO, fire)
			elseif OnbMod then
				TUTO.step = OnbMod.fightStep(TUTO.step, #team, action)
			end
			render()
		end)
	end

	-- Menu « Choisis ton combat » : une carte par combat (BattleLayout.fightMenu) ; « Choisir » ouvre l'écran d'équipe pour CE combat. Lisible sur téléphone :
	-- 1 colonne sous 460 px, textes >= 12 px avec contour sombre, boutons de 44 px.
	function MENU.render()
		local st = getState()
		local b = st and st.battle or { team = {}, best = 0, fightsLeft = TW.dailyFights, repeatsLeft = TW.dailyRepeats }
		local cardsT = BL.teamCards(st and st.slots, { Config = Config, Battle = Battle, team = team, max = Config.SLOTS_MAX })
		local chosen = {}
		local bySlot = {}
		for _, c in ipairs(cardsT) do
			bySlot[c.slot] = c
		end
		for _, v in ipairs(#team > 0 and team or (b.team or {})) do
			if bySlot[v] then
				chosen[#chosen + 1] = bySlot[v]
			end
		end
		if #chosen == 0 then
			for _, v in ipairs(BL.autoTeam(cardsT, TW.teamSize)) do
				if bySlot[v] then
					chosen[#chosen + 1] = bySlot[v]
				end
			end
		end
		local power = 0
		for _, c in ipairs(chosen) do
			power = power + (tonumber(c.power) or 0)
		end
		local incomeNow = 0
		pcall(function()
			incomeNow = tonumber(player:GetAttribute("Income")) or 0
		end)
		local top = math.min(TW.floors, (b.best or 0) + 1)
		floor = math.min(math.max(1, floor), top)
		local pv = b.pvp or {}
		local list = BL.fightMenu({
			Config = Config, Battle = Battle, Rewards = MENU.rewards, fmt = Config.fmt, best = b.best or 0, floor = floor, income = incomeNow, teamPower = power,
			fightsLeft = b.fightsLeft, repeatsLeft = b.repeatsLeft,
			pvp = { trophies = pv.trophies, fightsLeft = pv.fightsLeft, hasDefense = pv.hasDefense },
		})
		ui.title.Text = "⚔️ Choisis ton combat"
		ui.info.Text = "Ton équipe : ⚡ " .. Config.fmt(power) .. " · meilleur étage " .. (b.best or 0) .. "/" .. TW.floors
		local W, H = 340, 256
		pcall(function()
			local a = ui.body.AbsoluteSize
			if type(a.X) == "number" and a.X > 0 and type(a.Y) == "number" and a.Y > 0 then
				W, H = a.X, a.Y
			end
		end)
		local R = BL.menuRects(W - 6, H, #list)
		FIT.canvas(math.max(H, R.total))
		local root = add(make("Frame", { Name = "FightMenu", Size = UDim2.fromOffset(W - 6, math.max(H, R.total)), BackgroundTransparency = 1, ZIndex = 31 }, ui.body))
		local function txt(parent, name, y, h, size, text, col, wrap)
			return label(parent, { Name = name, Position = UDim2.fromOffset(10, y), Size = UDim2.new(1, -20, 0, h), TextSize = size, Text = text, TextColor3 = col or Color3.new(1, 1, 1),
				TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = wrap == true, TextTruncate = wrap and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd,
				TextStrokeTransparency = 0.55, TextStrokeColor3 = Color3.fromRGB(8, 8, 16), ZIndex = 34 })
		end
		for i, c in ipairs(list) do
			local r = R.cards[i]
			local dc = c.difficulty and c.difficulty.rgb or { 220, 220, 230 }
			local card = make("Frame", { Name = "FightCard_" .. c.id, Position = UDim2.fromOffset(r.x, r.y), Size = UDim2.fromOffset(r.w, r.h), BackgroundColor3 = Color3.fromRGB(40, 38, 64), ZIndex = 32 }, root)
			make("UICorner", { CornerRadius = UDim.new(0, 12) }, card)
			make("UIStroke", { Color = Color3.fromRGB(dc[1], dc[2], dc[3]), Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, card)
			local arrows = c.id == "tower" and 2 * 46 or 0
			local t = txt(card, "CardTitle", 6, 22, 16, c.icon .. " " .. c.title, Color3.fromRGB(255, 226, 140))
			t.Size = UDim2.new(1, -20 - arrows, 0, 22)
			if c.id == "tower" then -- ‹ › : changer d'étage sans quitter le menu (bornes : 1 .. meilleur + 1)
				local pb = button(card, { Name = "MenuPrev", Position = UDim2.new(1, -96, 0, 2), Size = UDim2.fromOffset(44, 44), Text = "‹", TextSize = 20, ZIndex = 35 })
				local nb = button(card, { Name = "MenuNext", Position = UDim2.new(1, -48, 0, 2), Size = UDim2.fromOffset(44, 44), Text = "›", TextSize = 20, ZIndex = 35 })
				pb.AutoButtonColor, nb.AutoButtonColor = c.canPrev, c.canNext
				pb.Activated:Connect(function()
					if c.canPrev then
						floor = math.max(1, floor - 1)
						render()
					end
				end)
				nb.Activated:Connect(function()
					if c.canNext then
						floor = math.min(top, floor + 1)
						render()
					end
				end)
			end
			txt(card, "CardFoe", 30, 18, 13, "Adversaire : " .. c.foe, Color3.fromRGB(230, 232, 245))
			txt(card, "CardDifficulty", 49, 18, 13, "● " .. (c.difficulty and c.difficulty.label or "?") .. " · " .. (c.ai or ""), Color3.fromRGB(dc[1], dc[2], dc[3]))
			txt(card, "CardRecommend", 68, 16, 12, c.recommend or "", Color3.fromRGB(200, 206, 226))
			txt(card, "CardReward", 85, 30, 12, "🎁 " .. (c.reward or ""), Color3.fromRGB(255, 236, 170), true)
			txt(card, "CardNote", r.h - 56, 16, 12, c.note or "", c.enabled and Color3.fromRGB(190, 230, 200) or Color3.fromRGB(255, 170, 120))
			local go = button(card, { Name = "MenuChoose_" .. c.id, Position = UDim2.new(1, -(R.button.w + 8), 1, -(R.button.h + 6)), Size = UDim2.fromOffset(R.button.w, R.button.h), Text = c.enabled and "Choisir ›" or "Indisponible",
				TextSize = 15, BackgroundColor3 = c.enabled and Color3.fromRGB(91, 227, 125) or Color3.fromRGB(96, 98, 112), ZIndex = 35 })
			go.AutoButtonColor = c.enabled
			go.Activated:Connect(function()
				if not c.enabled then
					FX.sound("refuse")
					return
				end
				FX.sound("click")
				MENU.choice = c.id
				if c.floor then
					floor = c.floor
				end
				MENU.stage = "team"
				render()
			end)
		end
	end

	local function renderBattle()
		if not view then
			return
		end
		ui.title.Text = "⚔️ " .. foeName .. ((lastFloor or 0) > 0 and (" · étage " .. lastFloor) or "")
		local me, foe = view.sides[1], view.sides[2]
		local mu, fu = me.units[me.active], foe.units[foe.active]
		ui.info.Text = BattleUi.advantage(Battle, mu.type, fu.type) .. " · tour " .. view.turn .. "/" .. Battle.MAX_TURNS .. (DU.on and (DU.chosen and " · ✅ choix envoyé, attente de l'adversaire" or " · duel : choisis ton action") or "")
		local function bar(y, u, left)
			add(label(ui.body, { Position = UDim2.fromOffset(0, y), Size = UDim2.new(1, 0, 0, 20), Text = unitText(u) .. "   " .. u.hp .. "/" .. u.maxHp .. (u.guard and " 🛡" or "") .. (u.stun > 0 and " 💫" or "") .. (u.focus > 0 and " ⚡" or ""), TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 32 }))
			local bg = add(make("Frame", { Position = UDim2.fromOffset(0, y + 22), Size = UDim2.new(1, 0, 0, 10), BackgroundColor3 = Color3.fromRGB(50, 30, 40), ZIndex = 32 }, ui.body))
			make("UICorner", { CornerRadius = UDim.new(0, 5) }, bg)
			local frac = u.maxHp > 0 and math.max(0, u.hp / u.maxHp) or 0
			make("Frame", { Size = UDim2.fromScale(frac, 1), BackgroundColor3 = frac > 0.5 and Color3.fromRGB(91, 227, 125) or (frac > 0.25 and Color3.fromRGB(255, 210, 63) or Color3.fromRGB(255, 99, 99)), ZIndex = 33 }, bg)
		end
		-- lot 12 B : 5 pastilles de charge sous la barre de vie (la dernière pulse quand le spécial est prêt)
		local function pips(y, u)
			local st = BattleUi.specialState(Config, Battle, u)
			if not st.charge then
				return st
			end
			for i = 1, st.max do
				local on = i <= st.charge
				local pip = add(make("Frame", { Position = UDim2.fromOffset((i - 1) * 14, y + 35), Size = UDim2.fromOffset(10, 10), BackgroundColor3 = on and Color3.fromRGB(255, 210, 63) or Color3.fromRGB(60, 56, 80), ZIndex = 33 }, ui.body))
				make("UICorner", { CornerRadius = UDim.new(1, 0) }, pip)
				make("UIStroke", { Color = Color3.fromRGB(20, 20, 30), Thickness = 1 }, pip)
				if on and st.ready and i == st.max then
					pcall(function()
						TweenService:Create(pip, TweenInfo.new(0.45, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Size = UDim2.fromOffset(14, 14) }):Play()
					end)
				end
			end
			return st
		end
		bar(0, fu, false)
		pips(0, fu)
		bar(48, mu, true)
		local myState = pips(48, mu)
		if myState.ready and not lastReady then
			FX.sound("special_ready")
		end
		lastReady = myState.ready
		for _, e in ipairs({ { fu, 0 }, { mu, 48 } }) do -- lot 10 : icône de type (Decal) à droite de la barre, si elle est chargée
			local w = FX.icon(ui.body, Config.TYPE_ICON[e[1].type], 0, e[2], 20)
			if w then
				w.AnchorPoint = Vector2.new(1, 0)
				w.Position = UDim2.new(1, 0, 0, e[2])
				add(w)
			end
		end
		local log = add(label(ui.body, { Position = UDim2.fromOffset(0, 96), Size = UDim2.new(1, 0, 0, 52), TextSize = 14, TextWrapped = true, TextXAlignment = Enum.TextXAlignment.Left, TextYAlignment = Enum.TextYAlignment.Top, Text = table.concat(logLines, "\n"), ZIndex = 32 }))
		local b1 = add(button(ui.body, { Position = UDim2.new(0, 0, 1, -66), Size = UDim2.new(0.5, -3, 0, 28), Text = "⚔ Attaque", ZIndex = 32 }))
		b1.Activated:Connect(function()
			fire("battleAct", "attack")
			DU.picked()
		end)
		local b2 = add(button(ui.body, { Position = UDim2.new(0.5, 3, 1, -66), Size = UDim2.new(0.5, -3, 0, 28), Text = myState.text, AutoButtonColor = myState.ready, BackgroundColor3 = myState.ready and Color3.fromRGB(74, 163, 255) or Color3.fromRGB(110, 110, 120), TextColor3 = myState.ready and Color3.fromRGB(10, 30, 15) or Color3.fromRGB(200, 200, 210), ZIndex = 32 }))
		b2.Activated:Connect(function()
			if myState.ready then -- le serveur revalide (« spécial pas prêt (x/5) ») : ce test n'est que du confort
				fire("battleAct", "skill")
				DU.picked()
			end
		end)
		local k = 0
		for i, u in ipairs(me.units) do
			if i ~= me.active then
				k = k + 1
				local alive = u.hp > 0
				local sb = add(button(ui.body, { Position = UDim2.new((k - 1) * 0.34, 0, 1, -34), Size = UDim2.new(0.33, -2, 0, 28), Text = alive and ("🔁 " .. u.hp) or "💀", BackgroundColor3 = alive and Color3.fromRGB(255, 159, 28) or Color3.fromRGB(70, 70, 80), ZIndex = 32 }))
				sb.Activated:Connect(function()
					if alive then
						fire("battleAct", "swap" .. i)
						DU.picked()
					end
				end)
			end
		end
		local quit = add(button(ui.body, { Position = UDim2.new(1, -60, 0, 96), Size = UDim2.fromOffset(60, 22), Text = "Abandon", TextSize = 12, BackgroundColor3 = Color3.fromRGB(255, 99, 99), ZIndex = 33 }))
		quit.Activated:Connect(function()
			fire("battleQuit")
		end)
		return log
	end

	-- Refonte : scène de combat face à face. Le serveur n'envoie rien de plus : tout vient de la vue (Battle.view) et du message « start ».
	local function sceneOn()
		return type(fx) == "table" and fx.BattleScene ~= nil and fx.BattleLayout ~= nil and not (Config.BATTLE_FX and Config.BATTLE_FX.scene == false)
	end
	function SC.close()
		pcall(FX.stopIntro) -- jamais une intro orpheline au-dessus d'un écran sans combat
		pcall(FX.skip) -- effets de type en cours ou programmés : arrêtés avec la scène
		if SC.scene then
			pcall(SC.scene.destroy)
			SC.scene = nil
		end
		pcall(function()
			ui.open.Visible = true
		end)
	end
	function SC.statusText()
		if not view then
			return ""
		end
		local me, foe = view.sides[1], view.sides[2]
		local mu, fu = me.units[me.active], foe.units[foe.active]
		local left = math.max(0, math.ceil(deadline - os.clock()))
		return (mu and fu and (BattleUi.advantage(Battle, mu.type, fu.type) .. " · ") or "") .. "tour " .. tostring(view.turn) .. "/" .. Battle.MAX_TURNS .. (view.over and "" or (" · ⏱ " .. left .. " s")) .. (DU.on and (DU.chosen and " · ✅ choix envoyé, attente de l'adversaire" or " · duel : choisis ton action") or "")
	end
	function SC.refresh()
		if not (SC.scene and view) then
			return
		end
		local d = SC.delay
		SC.delay = 0
		SC.scene.update(view, { delay = d, events = SC.events })
		SC.events = nil
		SC.scene.setContext(tostring(foeName or "") .. ((lastFloor or 0) > 0 and (" · étage " .. lastFloor) or ""))
		SC.scene.setLog(SC.fresh or { logLines[#logLines] }) -- v3 : les lignes du tour l'une après l'autre ; sinon la dernière (jamais rejouée)
		SC.fresh = nil
		SC.scene.setStatus(SC.statusText())
	end
	function SC.open(p)
		SC.close()
		if not sceneOn() then
			return false
		end
		local ok, sc = pcall(fx.BattleScene.create, {
			gui = gui, Config = Config, Battle = Battle, Layout = fx.BattleLayout, player = player, payload = p, view = view, foeName = foeName, floor = lastFloor,
			reduced = fx.reduced == true, iconUrl = fx.iconUrl, sound = FX.sound,
			attackSounds = not (FX.on and Config.BATTLE_FX.typeFx and fx.TypeFx and fx.TypeFxData), -- sinon les effets de type jouent déjà le son d'attaque (jamais deux fois)
			speed = PREFS.speed, canSkip = fx.BattleLayout.skipAvailable(PREFS.seen),
			-- retours de jeu (flash, gonflement, secousse légère) : Config.BATTLE_FX.punch / shake = false les coupent ; « effets réduits partout » les réduit
			punch = Config.BATTLE_FX == nil or Config.BATTLE_FX.punch ~= false, shake = Config.BATTLE_FX == nil or Config.BATTLE_FX.shake ~= false, reduceMotion = FX.reduceMotion,
			onSpeed = function(v)
				PREFS.speed = v
			end,
			onSkip = function() -- « Passer » : les effets de type s'arrêtent aussi, et un écran de fin en attente s'affiche aussitôt
				pcall(FX.skip)
				if END.run then
					pcall(END.run)
				end
			end,
			specialState = function(u)
				return BattleUi.specialState(Config, Battle, u)
			end,
			fire = fire,
			onChosen = function()
				DU.picked()
			end,
		})
		if ok and sc then
			SC.scene = sc
			ui.panel.Visible = false
			pcall(function()
				ui.open.Visible = false
			end)
			return true
		end
		return false
	end

	function render()
		pcall(function()
			ui.title.Size = UDim2.new(1, -60, 0, 26) -- l'écran d'équipe le rétrécit pour le bouton « ‹ Combats »
		end)
		FIT.keep = nil
		pcall(function()
			FIT.keep = ui.body.CanvasPosition
		end)
		clear()
		if mode == "battle" then
			if SC.scene then
				SC.refresh()
			else
				renderBattle()
			end
		elseif mode == "end" then
			-- l'écran de résultat est construit par `finish`
		elseif BL and type(BL.fightMenu) == "function" and MENU.stage == "menu" and not NPC.id and not (TUTO.step >= 1 and TUTO.step <= 3) then
			local okM = pcall(MENU.render)
			if not okM then -- jamais d'écran vide : repli direct sur l'écran d'équipe (tour)
				clear()
				MENU.stage, MENU.choice = "team", "tower"
				pcall(renderTeamV3)
			end
		elseif BL and type(BL.teamCards) == "function" then
			local okT = pcall(renderTeamV3)
			if not okT then -- jamais d'écran vide : repli sur l'écran d'équipe d'origine
				clear()
				renderTeam()
			end
		else
			renderTeam()
		end
	end

	local function pushLog(events)
		local fresh = {}
		SC.fresh = fresh
		for _, ev in ipairs(events or {}) do
			local t = Battle.describe(Config, ev)
			if t ~= "" and ev.t == "hit" then -- lot 12 B : texte d'efficacité aussi dans le journal (utile sans effets visuels), sans doublon
				local eff = BattleUi.efficacy(ev.mul)
				if eff and not string.find(t, eff, 1, true) then
					t = t .. " (" .. eff .. ")"
				end
			end
			if t ~= "" and ev.t ~= "turn" then
				logLines[#logLines + 1] = t
				fresh[#fresh + 1] = t
			end
		end
		while #logLines > 4 do
			table.remove(logLines, 1)
		end
	end

	local function showResult(msg, waitPick)
		mode = "end"
		clear()
		ui.panel.Visible = true
		ui.info.Text = ""
		if not FX.reduceMotion then -- ouverture du résultat : 0,95 -> 1 en 0,18 s (référence §1.5 : pas de rebond), une seule échelle réutilisée
			pcall(function()
				FX.panelScale = FX.panelScale or make("UIScale", { Name = "ResultScale", Scale = 1 }, ui.panel)
				local tw = TweenService:Create(FX.panelScale, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Scale = 1 })
				FX.panelScale.Scale = 0.95
				tw:Play()
			end)
		end
		add(label(ui.body, { Size = UDim2.new(1, 0, 1, -52), TextSize = 16, TextWrapped = true, Text = msg, ZIndex = 32 }))
		if waitPick then
			return -- le serveur envoie ensuite { k = "pick" } ; « Continuer » n'apparaît qu'après le choix
		end
		local ok2 = add(button(ui.body, { Position = UDim2.new(0.5, -70, 1, -46), Size = UDim2.fromOffset(140, 44), Text = "Continuer", ZIndex = 32 }))
		ok2.Activated:Connect(function()
			SC.close() -- refonte : la scène de combat est détruite (aucune instance ne reste)
			mode = "team"
			team = {}
			logLines = {}
			render()
		end)
	end

	-- LOT 12 B (D.5) : écran de choix. `p` = { id, cards = { { kind, icon, title, desc, boss } x3 }, seconds } reçu du serveur (BattleRewards.view). Le client n'envoie
	-- que { id, i } ; le serveur valide l'id et l'index, tire au sort rien, et donne la première carte si le délai est écoulé. Reconnexion : le serveur renvoie la même vue.
	local function showPick(p)
		mode = "pick"
		pick, pickSent = p, false
		pickDeadline = os.clock() + (tonumber(p.seconds) or 15)
		clear()
		ui.panel.Visible = true
		ui.title.Text = "🎁 Choisis ta récompense"
		ui.info.Text = "Une seule carte ! (sinon la première te sera donnée)"
		local n = #p.cards
		for i, c in ipairs(p.cards) do
			local w = 1 / n
			local btn = add(button(ui.body, { Position = UDim2.new((i - 1) * w, 3, 0, 0), Size = UDim2.new(w, -6, 1, -50), Text = "", BackgroundColor3 = c.boss and Color3.fromRGB(255, 210, 63) or Color3.fromRGB(70, 74, 110), ZIndex = 32 }))
			label(btn, { Position = UDim2.fromOffset(0, 8), Size = UDim2.new(1, 0, 0, 40), Text = tostring(c.icon or "?"), TextSize = 32, TextColor3 = Color3.new(1, 1, 1), ZIndex = 33 })
			label(btn, { Position = UDim2.fromOffset(0, 54), Size = UDim2.new(1, 0, 0, 20), Text = tostring(c.title or ""), TextSize = 15, TextColor3 = c.boss and Color3.fromRGB(40, 30, 0) or Color3.new(1, 1, 1), ZIndex = 33 })
			label(btn, { Position = UDim2.fromOffset(4, 78), Size = UDim2.new(1, -8, 1, -84), Text = tostring(c.desc or ""), TextSize = 12, TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, TextColor3 = c.boss and Color3.fromRGB(40, 30, 0) or Color3.fromRGB(220, 220, 235), ZIndex = 33 })
			btn.Activated:Connect(function()
				if pickSent or mode ~= "pick" then
					return
				end
				pickSent = true
				btn.Text = "✅"
				fire("battlePick", { id = p.id, i = i })
			end)
		end
		add(label(ui.body, { Name = "PickTimer", Position = UDim2.new(0, 0, 1, -44), Size = UDim2.new(1, 0, 0, 36), Text = "", TextSize = 14, ZIndex = 32 }))
	end

	local function showPicked(p)
		mode = "end"
		pick = nil
		local lines = { "🎁 Récompense reçue !" }
		if type(p.text) == "string" then
			lines[#lines + 1] = p.text
		end
		if p.auto then
			lines[#lines + 1] = "(choix automatique : première carte)"
		end
		showResult(table.concat(lines, "\n"))
	end

	-- LOT 13 : duel local. Demande reçue (Accepter / Refuser, 20 s), caméra de duel sur le sable, bandeau des spectateurs. Le serveur revalide tout.
	function DU.picked()
		if DU.on and not DU.chosen then
			DU.chosen = true
			if mode == "battle" then
				render()
			end
		end
	end
	function DU.camera(p)
		local cam = workspace.CurrentCamera
		if not cam or type(p.arena) ~= "table" or type(p.arena.x) ~= "number" or type(p.arena.z) ~= "number" then
			return
		end
		DU.cam = { type = cam.CameraType, subject = cam.CameraSubject }
		local dir = p.arena.side == 2 and -1 or 1
		local center = Vector3.new(p.arena.x, 4, p.arena.z)
		local eye = center + Vector3.new(-dir * 6, 16, 30)
		cam.CameraType = Enum.CameraType.Scriptable
		local goal = { CFrame = CFrame.lookAt(eye, center) }
		pcall(function()
			TweenService:Create(cam, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), goal):Play()
		end)
	end
	function DU.restore()
		local cam = workspace.CurrentCamera
		if DU.cam and cam then
			cam.CameraType = Enum.CameraType.Custom
			local ch = player.Character
			local hum = ch and ch:FindFirstChildOfClass("Humanoid")
			cam.CameraSubject = hum or DU.cam.subject
		end
		DU.cam, DU.on, DU.chosen = nil, false, false
	end
	function DU.closeAsk()
		if DU.ask then
			pcall(function()
				DU.ask.frame:Destroy()
			end)
			DU.ask = nil
		end
	end
	function DU.showAsk(p)
		if type(p.fromId) ~= "number" or type(p.from) ~= "string" then
			return
		end
		DU.closeAsk()
		local fr = make("Frame", { Name = "DuelAsk", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 90), Size = UDim2.fromOffset(300, 104), BackgroundColor3 = Color3.fromRGB(28, 26, 44), ZIndex = 40 }, gui)
		make("UICorner", { CornerRadius = UDim.new(0, 14) }, fr)
		make("UIStroke", { Color = Color3.fromRGB(255, 159, 28), Thickness = 3 }, fr)
		label(fr, { Position = UDim2.fromOffset(10, 6), Size = UDim2.new(1, -20, 0, 40), TextSize = 16, TextWrapped = true, Text = "⚔️ " .. p.from:sub(1, 20) .. " te défie en duel !\nAmical : aucun trophée en jeu.", ZIndex = 41 })
		local timer = label(fr, { Position = UDim2.fromOffset(10, 46), Size = UDim2.new(1, -20, 0, 16), TextSize = 12, TextColor3 = Color3.fromRGB(220, 220, 235), Text = "", ZIndex = 41 })
		local yes = button(fr, { Position = UDim2.new(0, 10, 1, -36), Size = UDim2.new(0.5, -15, 0, 28), Text = "✅ Accepter", ZIndex = 41 })
		local no = button(fr, { Position = UDim2.new(0.5, 5, 1, -36), Size = UDim2.new(0.5, -15, 0, 28), Text = "✖ Refuser", BackgroundColor3 = Color3.fromRGB(255, 99, 99), ZIndex = 41 })
		DU.ask = { frame = fr, fromId = p.fromId, deadline = os.clock() + (tonumber(p.seconds) or 20), timer = timer }
		yes.Activated:Connect(function()
			fire("duelAnswer", { from = p.fromId, accept = true })
			DU.closeAsk()
		end)
		no.Activated:Connect(function()
			fire("duelAnswer", { from = p.fromId, accept = false })
			DU.closeAsk()
		end)
		pcall(function()
			fr.Position = UDim2.new(0.5, 0, 0, 60)
			TweenService:Create(fr, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 0, 0, 90) }):Play()
		end)
		FX.sound("battle_start")
	end
	function DU.showWatch(p) -- bandeau des spectateurs : noms, PV restants des deux équipes, tour, vainqueur
		if type(p.view) ~= "table" or type(p.view.sides) ~= "table" then
			return
		end
		if not DU.watch then
			local fr = make("Frame", { Name = "DuelWatch", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 52), Size = UDim2.fromOffset(320, 50), BackgroundColor3 = Color3.fromRGB(28, 26, 44), BackgroundTransparency = 0.15, ZIndex = 25 }, gui)
			make("UICorner", { CornerRadius = UDim.new(0, 12) }, fr)
			make("UIStroke", { Color = Color3.fromRGB(255, 210, 63), Thickness = 2 }, fr)
			local title = label(fr, { Position = UDim2.fromOffset(8, 2), Size = UDim2.new(1, -16, 0, 20), TextSize = 14, Text = "", ZIndex = 26 })
			local bars = {}
			for i = 1, 2 do
				local bg = make("Frame", { Position = UDim2.new((i - 1) * 0.5, 8, 0, 28), Size = UDim2.new(0.5, -16, 0, 12), BackgroundColor3 = Color3.fromRGB(50, 30, 40), ZIndex = 26 }, fr)
				make("UICorner", { CornerRadius = UDim.new(0, 6) }, bg)
				bars[i] = make("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = i == 1 and Color3.fromRGB(74, 163, 255) or Color3.fromRGB(255, 99, 99), ZIndex = 27 }, bg)
			end
			DU.watch = { frame = fr, title = title, bars = bars }
		end
		local w = DU.watch
		for i = 1, 2 do
			local hp, max = 0, 0
			for _, u in ipairs(p.view.sides[i] and p.view.sides[i].units or {}) do
				hp, max = hp + math.max(0, tonumber(u.hp) or 0), max + math.max(0, tonumber(u.maxHp) or 0)
			end
			w.bars[i].Size = UDim2.fromScale(max > 0 and hp / max or 0, 1)
		end
		local a, b = tostring(p.a or "?"):sub(1, 16), tostring(p.b or "?"):sub(1, 16)
		w.title.Text = p.over and ("🏆 " .. (p.winner and tostring(p.winner):sub(1, 16) .. " gagne le duel !" or "Duel terminé")) or ("⚔️ Duel au colisée : " .. a .. " 🆚 " .. b .. " · tour " .. tostring(p.view.turn or 0))
		DU.watchAt = os.clock() + (p.over and 5 or 25)
	end

	RBattle.OnClientEvent:Connect(function(p)
		pcall(function()
			if type(p) ~= "table" then
				return
			end
			if p.k == "duelAsk" then
				DU.showAsk(p)
				return
			elseif p.k == "duelAskEnd" then
				if DU.ask and DU.ask.fromId == p.fromId then
					DU.closeAsk()
				end
				return
			elseif p.k == "duelWatch" then
				DU.showWatch(p)
				return
			elseif p.k == "liveQueued" then -- lot 14 : classé en direct
				LV.queued, LV.note = true, "🔎 Recherche d'un adversaire en ligne de ton niveau…" .. (tonumber(p.seconds) and (" (au plus " .. math.floor(p.seconds) .. " s)") or "")
				if mode == "team" then
					render()
				end
				return
			elseif p.k == "liveCancel" then
				LV.queued, LV.note = false, nil
				if mode == "team" then
					render()
				end
				return
			elseif p.k == "liveFound" then
				LV.queued, LV.note = false, "⚔️ Adversaire trouvé : " .. tostring(p.opp or "?"):sub(1, 20) .. " ! Téléportation vers l'arène…"
				ui.panel.Visible = true
				if mode == "team" then
					render()
				end
				FX.sound("battle_start")
				return
			elseif p.k == "liveFallback" then
				LV.queued, LV.note = false, nil
				mode = "end"
				clear()
				ui.panel.Visible = true
				ui.title.Text = "🏆 Combat classé"
				ui.info.Text = ""
				add(label(ui.body, { Size = UDim2.new(1, 0, 1, -52), TextSize = 16, TextWrapped = true, Text = "Aucun adversaire en ligne de ton niveau.\nCombattre une équipe enregistrée ?", ZIndex = 32 }))
				local yes = add(button(ui.body, { Position = UDim2.new(0, 0, 1, -46), Size = UDim2.new(0.5, -3, 0, 44), Text = "🏆 Oui", ZIndex = 32 }))
				local no = add(button(ui.body, { Position = UDim2.new(0.5, 3, 1, -46), Size = UDim2.new(0.5, -3, 0, 44), Text = "Non", BackgroundColor3 = Color3.fromRGB(255, 99, 99), ZIndex = 32 }))
				yes.Activated:Connect(function()
					fire("pvpStart")
				end)
				no.Activated:Connect(function()
					mode = "team"
					render()
				end)
				return
			elseif p.k == "liveArena" then
				LV.queued, LV.note = false, nil
				mode = "end"
				clear()
				ui.panel.Visible = true
				ui.title.Text = "🏆 Arène classée"
				ui.info.Text = ""
				add(label(ui.body, { Size = UDim2.new(1, 0, 1, 0), TextSize = 16, TextWrapped = true, Text = "En attente de ton adversaire…" .. (tonumber(p.seconds) and ("\n(au plus " .. math.floor(p.seconds) .. " s ; s'il n'arrive pas, aucun trophée ne bouge)") or ""), ZIndex = 32 }))
				return
			elseif p.k == "liveVoid" then
				LV.queued, LV.note = false, nil
				ui.panel.Visible = true
				showResult("⚔️ Combat annulé : aucun trophée gagné ni perdu.\nRetour à ta partie…")
				return
			end
			if p.k == "start" then
				END.token, END.run, END.pick = END.token + 1, nil, nil -- un nouveau combat annule un écran de fin encore en attente
				DU.on, DU.chosen = p.duel == true, false
				LV.queued, LV.note = false, nil
				if p.duel then
					DU.closeAsk()
					pcall(DU.camera, p)
				end
				mode, view, foeName, lastFloor, logLines, pick, lastReady = "battle", p.view, p.foe, p.floor, {}, nil, false
				deadline = os.clock() + (p.seconds or TW.turnSeconds)
				if SC.open(p) then -- refonte : scène face à face plein écran (le panneau compact reste caché)
					SC.refresh()
				else
					ui.panel.Visible = true
					render()
				end
				FX.count = { 0, 0 }
				pcall(FX.intro, p)
			elseif p.k == "turn" then
				DU.chosen = false
				view = p.view
				deadline = os.clock() + (p.seconds or TW.turnSeconds)
				pushLog(p.events)
				SC.events = p.events
				if SC.scene then -- animations de la scène (élan, recul, nombres flottants) ; le remplacement d'une créature attend la fin des coups
					local okc, d = pcall(SC.scene.cues, p.events)
					SC.delay = okc and tonumber(d) or 0
				end
				pcall(FX.hits, p.events)
				if mode == "battle" then
					render()
				end
			elseif p.k == "pick" then
				if type(p.cards) == "table" and #p.cards >= 1 and #p.cards <= 5 then
					if END.run then -- l'écran de fin attend encore la fin du dernier coup : le choix s'affiche juste après lui
						END.pick = p
					else
						showPick(p)
					end
				end
			elseif p.k == "picked" then
				showPicked(p)
			elseif p.k == "end" then
				PREFS.seen = PREFS.seen + 1 -- un combat de plus vu : « Passer l'animation » est proposé dès le suivant
				local r = p.rewards or {}
				local lines = { p.win and "🏆 Victoire !" or "💀 Défaite…" }
				if p.duel then -- lot 13 : texte du serveur (forfait, quotas, pièces), caméra rendue
					pcall(DU.restore)
					lines = { r.cancelled and "⚔️ Duel annulé" or (p.win and "🏆 Duel gagné !" or "💀 Duel perdu…"), type(r.duelText) == "string" and r.duelText or "" }
					r = {}
				end
				if p.win and r.coins then
					lines[#lines + 1] = "+" .. Config.fmt(r.coins) .. " 🪙" .. (r.first and " (première victoire de l'étage)" or "")
				end
				if p.pvp and r.trophies then
					lines[#lines + 1] = (r.trophies >= 0 and "+" or "") .. r.trophies .. " 🏆 trophées (total " .. r.total .. ")"
					if type(fx) == "table" and fx.BattleLayout and type(Config.LEAGUES) == "table" then -- récap : progression vers le palier suivant (calculée ici d'après le total envoyé)
						local pr = fx.BattleLayout.leagueProgress(r.total, Config.LEAGUES)
						if pr.name ~= "" then
							lines[#lines + 1] = "🏅 " .. pr.name .. (pr.next and (" · prochain palier : " .. tostring(pr.nextName) .. " à " .. pr.next .. " 🏆 (" .. pr.percent .. " %)") or " · palier maximal")
						end
					end
				end
				if p.live then -- lot 14 : classé en direct
					if r.forfeit then
						lines[#lines + 1] = p.win and "(forfait de l'adversaire)" or "(forfait)"
					end
					if r.capped then
						lines[#lines + 1] = "Plafond de trophées du jour atteint en direct."
					end
				end
				if type(fx) == "table" and fx.BattleLayout and not p.duel then -- XP des pets : seulement si le message « end » du serveur la contient (aucune estimation côté client)
					for _, l in ipairs(fx.BattleLayout.xpLines(p, Config, Battle.PetXp)) do
						lines[#lines + 1] = l
					end
				end
				if r.egg then
					lines[#lines + 1] = "🥚 Œuf " .. Config.TIERS[r.egg].name
				end
				if r.potion then
					lines[#lines + 1] = "🧪 Potion de chance"
				end
				if p.pick then
					lines[#lines + 1] = "🎁 Choisis ta récompense…"
				end
				if r.limited then
					lines[#lines + 1] = "Limite de récompenses de répétition atteinte aujourd'hui."
				end
				if type(fx) == "table" and fx.BattleLayout and type(fx.BattleLayout.endSummary) == "function" then -- v3 : fin sobre, récompenses en 3 lignes au plus
					lines = fx.BattleLayout.endSummary(lines)
				end
				local function show()
					if SC.scene then -- la scène reste en fond, assombrie, derrière l'écran de résultat et les cartes de récompense
						if type(p.view) == "table" and type(p.view.sides) == "table" then
							pcall(SC.scene.update, p.view, { delay = 0.8 })
						end
						pcall(SC.scene.setDim, true)
					end
					showResult(table.concat(lines, "\n"), p.pick == true)
					FX.sound(p.win and "battle_win" or "battle_lose")
					local trophy = FX.icon(ui.body, p.win and "ui_trophee" or "ui_victoire_defaite", 4, 4, 40)
					if trophy then
						add(trophy)
					end
				end
				-- audit des animations : l'écran de fin attend que le coup final (recul, nombre, chute K.O.) soit visible, au plus 3 s ; « Passer » l'affiche aussitôt.
				-- Avant, le résultat et l'assombrissement recouvraient l'animation du dernier coup. Un choix de récompense reçu pendant l'attente passe après.
				local wait = 0
				if SC.scene and type(fx) == "table" and fx.BattleLayout and type(fx.BattleLayout.endWait) == "function" and type(SC.scene.busyUntil) == "function" then
					wait = fx.BattleLayout.endWait(SC.scene.busyUntil(), os.clock())
				end
				END.token = END.token + 1
				END.pick = nil
				if wait > 0.05 then
					local token = END.token
					END.run = function()
						if END.token ~= token or END.run == nil then
							return
						end
						END.run = nil
						show()
						local pk = END.pick
						END.pick = nil
						if pk then
							showPick(pk)
						end
					end
					task.delay(wait, function()
						if END.run then
							pcall(END.run)
						end
					end)
				else
					END.run = nil
					show()
				end
			end
		end)
	end)
	-- polish : une seule fenêtre à la fois (attribut local « UiModal » du joueur, partagé par le menu, les protections, les échanges, l'évolution) :
	-- l'écran d'équipe se ferme quand une autre fenêtre s'ouvre ; un combat, un résultat ou un choix de récompense restent affichés.
	pcall(function()
		player:GetAttributeChangedSignal("UiModal"):Connect(function()
			local v = player:GetAttribute("UiModal")
			if type(v) == "string" and v ~= "battle" and mode == "team" and ui.panel.Visible then
				ui.panel.Visible = false
			end
		end)
	end)
	-- Mini-tutoriel du premier combat : démarre à l'ouverture du sélecteur d'équipe si le profil n'a jamais combattu et ne l'a jamais vu.
	local function maybeTuto()
		if TUTO.done or TUTO.step ~= 0 or not OnbMod then
			return
		end
		local st = getState()
		local b = st and st.battle
		local pv = b and b.pvp or {}
		local seen = st and type(st.cine) == "table" and st.cine.fightTuto == true
		if st and not seen and b and (b.best or 0) == 0 and ((pv.wins or 0) + (pv.losses or 0)) == 0 then
			TUTO.step = 1
		end
	end
	local function openTeamPanel()
		ui.panel.Visible = true
		pcall(function()
			player:SetAttribute("UiModal", "battle")
		end)
		mode = "team"
		maybeTuto()
		MENU.stage = (NPC.id or (TUTO.step >= 1 and TUTO.step <= 3)) and "team" or "menu" -- PNJ et tutoriel : écran d'équipe direct (combat déjà choisi)
		if MENU.stage == "team" then
			MENU.choice = "tower"
		end
		render()
	end
	-- Retour Studio : ouverture du sélecteur pour un combat de PNJ refusé faute d'équipe (Client : RNpc { k = "needTeam" }).
	function ui.openTeam(opts)
		if mode == "battle" or mode == "end" or mode == "pick" then
			return false
		end
		NPC.id = type(opts) == "table" and type(opts.id) == "string" and opts.id or nil
		NPC.foe = type(opts) == "table" and type(opts.foe) == "string" and opts.foe or nil
		openTeamPanel()
		return true
	end
	ui.open.Activated:Connect(function()
		if ui.panel.Visible then
			ui.panel.Visible = false
			NPC.id = nil
			return
		end
		if mode ~= "battle" and mode ~= "end" and mode ~= "pick" then
			NPC.id = nil
			openTeamPanel()
		else
			ui.panel.Visible = true
			pcall(function()
				player:SetAttribute("UiModal", "battle")
			end)
		end
	end)
	ui.close.Activated:Connect(function()
		NPC.id = nil
		if TUTO.frame then
			TUTO.frame.Visible = false
		end
		ui.panel.Visible = false
		if SC.scene and (mode == "end" or mode == "team") then -- refonte : fermer le résultat libère la scène (jamais d'écran de combat orphelin)
			SC.close()
			mode = "team"
		end
	end)
	task.spawn(function() -- minuteur du tour
		while true do
			task.wait(0.5)
			pcall(function()
				if mode == "pick" and pick and ui.panel.Visible then
					local left = math.max(0, math.ceil(pickDeadline - os.clock()))
					for _, w in ipairs(widgets) do
						if w.Name == "PickTimer" then
							w.Text = left > 0 and ("⏱ " .. left .. " s") or "Choix automatique…"
						end
					end
					if left <= 0 and os.clock() > pickDeadline + 20 then -- le serveur n'a rien renvoyé : on rend la main (la carte reste attribuée côté serveur)
						mode, pick = "team", nil
						render()
					end
				end
				if DU.ask then
					local left = math.ceil(DU.ask.deadline - os.clock())
					DU.ask.timer.Text = "⏱ " .. math.max(0, left) .. " s pour répondre"
					if left < -1 then
						DU.closeAsk()
					end
				end
				if DU.watch and os.clock() > DU.watchAt then
					DU.watch.frame:Destroy()
					DU.watch = nil
				end
				if DU.on and mode ~= "battle" then
					DU.restore()
				end
				if mode == "battle" and SC.scene and view then
					SC.scene.setStatus(SC.statusText())
				elseif SC.scene and mode ~= "battle" and mode ~= "end" and mode ~= "pick" then -- plus de combat : la scène ne reste jamais seule à l'écran
					SC.close()
				end
				if mode == "battle" and ui.panel.Visible and view and not view.over then
					local left = math.max(0, math.ceil(deadline - os.clock()))
					ui.title.Text = "⚔️ " .. foeName .. ((lastFloor or 0) > 0 and (" · étage " .. lastFloor) or "") .. " · ⏱ " .. left .. " s"
				end
			end)
		end
	end)
	return ui
end

return BattleUi
