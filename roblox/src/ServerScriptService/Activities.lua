-- ModuleScript : ServerScriptService/Activities
-- LOT 23 : ACTIVITÉS SECONDAIRES ET ÉVÉNEMENTS, partie serveur. Le serveur décide de TOUT : cartes au trésor (remise, zone, indice, fouille), PV du boss, dégâts, couveuse,
-- plafonds du jour, récompenses (contenu fixe, calculé ici et affiché tel quel par le client). Règles pures : Shared/ActivitiesRules ; données :
-- Shared/ActivitiesData. Branché dans Main.server.lua par UN bloc court (« -- >>> ACTIVITES (lot 23) ») qui passe les fonctions de Main dans `ctx`.
--   local api = Activities.start(ctx)
--     ctx = { Config, sessions, notify(player, msg, sfx, iconKey), income(s), freeSlot(s), cap(s), refreshPad(s, i), shieldTime(s), sync(s),
--             getRoot(player), alive(player), world (dossier World), plots (world.plots), remotes (dossier Remotes) }
--   api.action(s, arg)      -- action client « act » : { k = "hit" | "inc" | "dig" | "snap" } (tout est revalidé ici)
--   api.giveMap(s, why)     -- remet une carte au trésor si permis (Main : mission du jour réclamée, vente d'un pet / d'un œuf) ; silencieux sinon
--   api.state               -- état serveur (tests : boss, récompenses en attente)
--   api.step(now)           -- un pas de simulation (appelé chaque seconde par la tâche interne ; exposé pour les tests)
-- Remote « Act » (serveur -> client seulement) : instantané du panneau « Activités » (toutes les D.SNAPSHOT_EVERY s et après chaque action).
-- Profil : s.data.act (assaini par Data.lua via ActivitiesRules.sanitize ; sans changement de version). Style : pas de `+=`, pas de `continue`.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local ProximityPromptService = game:GetService("ProximityPromptService")

local Activities = {}
-- Avertissement court « [Module] message » sans spam (Shared/LogLine, fenêtre partagée par tout le serveur) ; non bloquant (FindFirstChild) ;
-- repli : warn brut au même format si le module est introuvable (tests hors Roblox).
local logLine = nil
local function logWarn(tag, msg)
	if not logLine then
		local ok, m = pcall(function()
			return require(game:GetService("ReplicatedStorage"):FindFirstChild("Shared"):FindFirstChild("LogLine"))
		end)
		logLine = (ok and type(m) == "table" and type(m.warn) == "function") and m or nil
	end
	if logLine then
		logLine.warn(tag, msg)
	else
		warn("[" .. tostring(tag) .. "] " .. tostring(msg))
	end
end


local function destroy(inst)
	if inst ~= nil then
		pcall(function()
			inst:Destroy()
		end)
	end
end

local function part(props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

-- Étiquette flottante : titre + ligne d'état (le client réécrit la ligne d'état localement : compte à rebours, « déjà ouvert »).
local function label(adornee, title, sub, dist)
	local g = Instance.new("BillboardGui")
	g.Name = "ActLabel"
	g.Size = UDim2.fromOffset(220, 58)
	g.StudsOffset = Vector3.new(0, 4.5, 0)
	g.AlwaysOnTop = false
	g.MaxDistance = dist or 110
	g.LightInfluence = 0
	local t = Instance.new("TextLabel")
	t.Name = "Title"
	t.BackgroundTransparency = 1
	t.Size = UDim2.new(1, 0, 0.55, 0)
	t.Font = Enum.Font.GothamBlack -- polish : même famille de polices (Gotham) que tout le jeu
	t.TextScaled = true
	t.TextColor3 = Color3.fromRGB(255, 226, 120)
	t.TextStrokeTransparency = 0.3
	t.Text = title
	t.Parent = g
	local tc = Instance.new("UITextSizeConstraint") -- polish : TextScaled borné
	tc.MaxTextSize, tc.MinTextSize = 26, 10
	tc.Parent = t
	local s = Instance.new("TextLabel")
	s.Name = "Sub"
	s.BackgroundTransparency = 1
	s.Position = UDim2.fromScale(0, 0.55)
	s.Size = UDim2.new(1, 0, 0.45, 0)
	s.Font = Enum.Font.GothamBold
	s.TextScaled = true
	s.TextColor3 = Color3.new(1, 1, 1)
	s.TextStrokeTransparency = 0.4
	s.Text = sub or ""
	s.Parent = g
	local sc = Instance.new("UITextSizeConstraint")
	sc.MaxTextSize, sc.MinTextSize = 18, 9
	sc.Parent = s
	g.Adornee = adornee
	g.Parent = adornee
	return g
end

local function prompt(parent, action, objectText, kind, hold, dist)
	local pp = Instance.new("ProximityPrompt")
	pp.Name = "ActPrompt"
	pp.ActionText = action
	pp.ObjectText = objectText
	pp.HoldDuration = hold or 0
	pp.MaxActivationDistance = dist or 10
	pp.RequiresLineOfSight = false
	pp.KeyboardKeyCode = Enum.KeyCode.E
	pp.GamepadKeyCode = Enum.KeyCode.ButtonX
	pp:SetAttribute("ActKind", kind)
	pp.Parent = parent
	CollectionService:AddTag(pp, "ActPrompt")
	return pp
end

function Activities.start(ctx)
	local Config = ctx.Config
	local D = ctx.D or require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ActivitiesData"))
	local R = ctx.R or require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ActivitiesRules"))
	local BR = ctx.BR or require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("BattleRewards")) -- retours 6 : effet « XP ×2 » (applyBoost)
	local G = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("MapGeo")).new(Config)
	local clock = ctx.clock or os.time -- secondes UNIX du serveur (UTC)
	local sessions = ctx.sessions

	local remote = Instance.new("RemoteEvent")
	remote.Name = "Act"
	remote.Parent = ctx.remotes

	local folder = Instance.new("Folder")
	folder.Name = "Activities"
	folder.Parent = ctx.world

	local st = {
		boss = nil, -- { id, phase, startsAt, endsAt, hp, maxHp, contrib = { [userId] = { dmg, hits, name } }, last = {}, finished, defeated, model, prompt }
		pendingBoss = {}, -- [userId] = { dmg, hits, defeated, id } : récompense d'un joueur absent à la fin du boss (versée à son retour sur ce serveur)
		snapAt = {}, -- [player] = os.clock du dernier instantané
		incModels = {}, -- [base] = { model, egg, label, prompt }
	}
	local api = { state = st }
	Activities.last = api -- tests (runtime factice) : dernière instance démarrée, pour lire l'état serveur

	local function tierName(t)
		local def = Config.TIERS[t]
		return def and def.name or tostring(t)
	end

	local function act(s)
		local now = clock()
		if type(s.data.act) ~= "table" or s.data.act.day == nil then
			s.data.act = R.sanitize(Config, D, s.data.act, now)
		end
		R.roll(s.data.act, now)
		return s.data.act
	end

	local function sessionOfUser(uid)
		for p, s in pairs(sessions) do
			if p.UserId == uid then
				return s
			end
		end
		return nil
	end

	local function flatDist(root, x, z)
		if not root then
			return math.huge
		end
		local p = root.Position
		return math.sqrt((p.X - x) ^ 2 + (p.Z - z) ^ 2)
	end

	local function onlineCount()
		local n = 0
		for p in pairs(sessions) do
			if p.Parent then
				n = n + 1
			end
		end
		return n
	end

	local function grant(s, r, why)
		local d = s.data
		if R.isnum(r.coins) and r.coins > 0 then
			d.coins = d.coins + r.coins
		end
		if R.isnum(r.xp2) and r.xp2 > 0 then -- retours 6 : effet « XP ×2 » (remplace le parchemin, monnaie sans usage) ; prolonge, plafonné à 30 min
			d.boosts = type(d.boosts) == "table" and d.boosts or {}
			BR.applyBoost(d.boosts, "xp2", r.xp2, os.time())
		end
		local eggNote = ""
		if R.isnum(r.egg) then
			local i = ctx.freeSlot(s)
			if i then
				d.slots[i] = { k = "e", t = r.egg, ends = os.time() + ctx.hatchTime(s, r.egg), shield = os.time() + ctx.shieldTime(s), og = "g" }
				ctx.refreshPad(s, i)
			else
				local v = math.floor(Config.eggCoinValue(r.egg) * 0.5)
				d.coins = d.coins + v
				eggNote = " (base pleine : " .. R.fmtInt(v) .. " pièces à la place de l'œuf)"
			end
		end
		ctx.notify(s.player, why .. " : " .. R.rewardText(r, tierName) .. eggNote, "claim", r.icon)
		ctx.sync(s)
	end

	-- Activités verrouillées pendant les UNLOCK.played premières secondes de jeu (message avec le temps restant).
	local function locked(s)
		local ok, rest = R.unlocked(D, s.data.played)
		if not ok then
			ctx.notify(s.player, "🔒 Activités débloquées après " .. math.floor(D.UNLOCK.played / 60) .. " min de jeu : encore " .. R.countdown(rest) .. ".", "refuse")
			return true
		end
		return false
	end

	---------------------------------------------------------------- Carte au trésor (remplace les coffres temporisés)
	-- Remise d'une carte : silencieuse si le joueur n'y a pas droit (verrou des 20 min, carte déjà active, délai d'une heure, plafond du jour).
	-- Montant calculé ICI une seule fois (R.newMap -> R.mapReward) et enregistré sur la carte : le panneau, la notification et le versement lisent ce nombre.
	function api.giveMap(s, why)
		if type(s) ~= "table" or type(s.data) ~= "table" or not s.player then
			return false
		end
		local ok = R.unlocked(D, s.data.played)
		if not ok then
			return false
		end
		local a = act(s)
		local now = clock()
		if not R.canGetMap(D, a, now) then
			return false
		end
		local m = R.newMap(D, a, now, ctx.income(s))
		local sp = D.MAP.spots[m.s]
		ctx.notify(s.player, "🗺️ Carte au trésor" .. (why == "quest" and " (mission)" or "") .. " ! Cherche la zone dorée vers " .. tostring(sp and sp.name) .. " : " .. R.rewardText({ coins = m.c }, tierName) .. ".", "claim", D.MAP.icon)
		api.push(s.player)
		return true
	end

	local function digMap(s)
		local root = ctx.getRoot(s.player)
		if not root or not ctx.alive(s.player) or s.castle or s.battle or s.hall or locked(s) then
			return
		end
		local a = act(s)
		local m = a.map
		local sp = m and D.MAP.spots[m.s]
		local ok, why = R.canDig(D, a, sp and flatDist(root, sp.x, sp.z) or math.huge)
		if not ok then
			if why == "far" then
				ctx.notify(s.player, "🗺️ Rien ici : " .. R.mapHint(D, flatDist(root, sp.x, sp.z)) .. ".", "refuse")
			end
			return
		end
		-- verrou AVANT le versement : la carte est retirée, un second appui (même instant) ne trouve plus rien
		a.map = nil
		grant(s, { coins = m.c, icon = D.MAP.icon }, "🗺️ Trésor déterré")
		api.push(s.player)
	end

	---------------------------------------------------------------- Boss collectif
	local function bossModel(b)
		local B = D.BOSS
		local y = G.groundY(B.x, B.z)
		local m = Instance.new("Model")
		m.Name = "ActivityBoss"
		local cf = CFrame.new(B.x, y, B.z)
		local stone, moss, eye = Color3.fromRGB(120, 112, 104), Color3.fromRGB(86, 140, 76), Color3.fromRGB(255, 120, 60)
		local body = part({ Name = "Body", Shape = Enum.PartType.Ball, Size = Vector3.new(10, 10, 10), CFrame = cf * CFrame.new(0, 7, 0), Color = stone, Material = Enum.Material.Slate }, m)
		part({ Name = "Belly", Shape = Enum.PartType.Ball, Size = Vector3.new(7, 7, 4), CFrame = cf * CFrame.new(0, 6, -3.6), Color = Color3.fromRGB(196, 186, 160), Material = Enum.Material.Sandstone }, m)
		part({ Name = "Head", Shape = Enum.PartType.Ball, Size = Vector3.new(6.5, 6, 6.5), CFrame = cf * CFrame.new(0, 13.2, -0.6), Color = stone, Material = Enum.Material.Slate }, m)
		for _, sx in ipairs({ -1, 1 }) do
			part({ Name = "Eye", Shape = Enum.PartType.Ball, Size = Vector3.new(1.3, 1.3, 1.3), CFrame = cf * CFrame.new(1.4 * sx, 13.8, -3.5), Color = eye, Material = Enum.Material.Neon }, m)
			part({ Name = "Arm", Size = Vector3.new(2.4, 7, 2.4), CFrame = cf * CFrame.new(5.8 * sx, 7, -0.5) * CFrame.Angles(math.rad(-15), 0, math.rad(12 * sx)), Color = stone, Material = Enum.Material.Slate }, m)
			part({ Name = "Leg", Size = Vector3.new(2.8, 3, 3.2), CFrame = cf * CFrame.new(2.6 * sx, 1.5, 0), Color = stone, Material = Enum.Material.Slate }, m)
			part({ Name = "Crest", Size = Vector3.new(0.8, 3.4, 1.6), CFrame = cf * CFrame.new(1.2 * sx, 17, 0) * CFrame.Angles(0, 0, math.rad(-18 * sx)), Color = moss, Material = Enum.Material.Grass }, m)
		end
		part({ Name = "Beak", Size = Vector3.new(1.6, 1.2, 2.2), CFrame = cf * CFrame.new(0, 12.6, -3.8), Color = Color3.fromRGB(240, 170, 60), Material = Enum.Material.SmoothPlastic }, m)
		part({ Name = "Ring", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, 2 * B.range, 2 * B.range), CFrame = cf * CFrame.new(0, 0.15, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(255, 120, 60), Material = Enum.Material.Neon, Transparency = 0.85 }, m)
		m.PrimaryPart = body
		local g = label(body, "⚔️ " .. B.name, "", 220)
		g.StudsOffset = Vector3.new(0, 11, 0)
		g.Size = UDim2.fromOffset(260, 70)
		local barBg = Instance.new("Frame")
		barBg.Name = "HpBg"
		barBg.BackgroundColor3 = Color3.fromRGB(30, 30, 36)
		barBg.BorderSizePixel = 0
		barBg.Position = UDim2.new(0.1, 0, 1, 2)
		barBg.Size = UDim2.new(0.8, 0, 0, 10)
		barBg.Parent = g
		local bar = Instance.new("Frame")
		bar.Name = "Hp"
		bar.BackgroundColor3 = Color3.fromRGB(240, 80, 70)
		bar.BorderSizePixel = 0
		bar.Size = UDim2.fromScale(1, 1)
		bar.Parent = barBg
		local pp = prompt(body, "Attaquer", B.name, "boss", 0, 22)
		pp.Enabled = false
		body:SetAttribute("ActBoss", b.id)
		m.Parent = folder
		b.model, b.prompt, b.bar, b.sub = m, pp, bar, g:FindFirstChild("Sub")
	end

	local function bossVisual(b)
		pcall(function()
			if b.bar then
				b.bar.Size = UDim2.fromScale(b.maxHp and b.maxHp > 0 and math.max(0, b.hp / b.maxHp) or 1, 1)
			end
			if b.sub then
				b.sub.Text = b.phase == "fight" and (R.fmtInt(math.max(0, b.hp)) .. " / " .. R.fmtInt(b.maxHp) .. " PV") or "Arrive bientôt…"
			end
			if b.prompt then
				b.prompt.Enabled = b.phase == "fight" and b.hp > 0
			end
			if b.model then
				for _, c in ipairs(b.model:GetChildren()) do
					if c:IsA("BasePart") and c.Name ~= "Ring" then
						c.Transparency = b.phase == "fight" and 0 or 0.6
					end
				end
			end
		end)
	end

	local function rewardBoss(s, entry)
		local a = act(s)
		if a.bo >= D.BOSS.perDay then
			ctx.notify(s.player, "⚔️ Gardien : plafond du jour atteint (" .. D.BOSS.perDay .. " récompenses). Merci pour ton aide !", "refuse")
			return
		end
		local r = R.bossReward(D, entry.dmg, entry.hits, entry.defeated, ctx.income(s))
		if not r.eligible then
			ctx.notify(s.player, "⚔️ Gardien : il faut au moins " .. D.BOSS.minHits .. " coups pour une récompense.", "refuse")
			return
		end
		a.bo = a.bo + 1
		r.icon = D.BOSS.icon
		grant(s, r, entry.defeated and "⚔️ Gardien vaincu (" .. a.bo .. "/" .. D.BOSS.perDay .. ")" or "⚔️ Gardien reparti (" .. a.bo .. "/" .. D.BOSS.perDay .. ")")
	end

	local function finishBoss(b, defeated)
		if b.finished then
			return
		end
		b.finished, b.defeated, b.phase = true, defeated, "done"
		for uid, c in pairs(b.contrib) do
			local entry = { dmg = c.dmg, hits = c.hits, defeated = defeated, id = b.id }
			local s = sessionOfUser(uid)
			if s then
				rewardBoss(s, entry)
			elseif c.hits >= D.BOSS.minHits then
				st.pendingBoss[uid] = entry -- absent à la fin : versée à son retour sur ce serveur (une seule fois)
			end
		end
		for p in pairs(sessions) do
			if not b.contrib[p.UserId] then
				ctx.notify(p, defeated and "⚔️ Le Gardien du Grand Nid a été vaincu !" or "⚔️ Le Gardien du Grand Nid est reparti.", "event")
			end
		end
		local model = b.model
		b.model = nil
		if model then
			pcall(function()
				local body = model.PrimaryPart
				if body and defeated then
					local pe = Instance.new("ParticleEmitter")
					pe.Rate = 0
					pe.Speed = NumberRange.new(8, 14)
					pe.Lifetime = NumberRange.new(0.6, 1.2)
					pe.Color = ColorSequence.new(Color3.fromRGB(255, 220, 110))
					pe.Parent = body
					pe:Emit(40)
				end
			end)
			task.delay(1.5, function()
				destroy(model)
			end)
		end
	end

	local function stepBoss(now)
		local w = R.bossWindow(D, now)
		local b = st.boss
		if b and b.id ~= w.id and not b.finished then
			finishBoss(b, false) -- fenêtre dépassée sans victoire
		end
		if w.phase == "idle" then
			return
		end
		if not b or b.id ~= w.id then
			b = { id = w.id, phase = "warn", startsAt = w.startsAt, endsAt = w.endsAt, hp = 0, maxHp = 0, contrib = {}, last = {} }
			st.boss = b
			pcall(bossModel, b) -- créé en phase « warn » : la transition vers « fight » (PV fixés) se fait juste en dessous, même en plein combat
			if w.phase == "warn" then
				for p in pairs(sessions) do
					ctx.notify(p, "⚔️ Le " .. D.BOSS.name .. " arrive dans " .. R.countdown(w.startsAt - now) .. " (clairière au sud de la place) !", "event", D.BOSS.icon)
				end
			end
		end
		if b.finished then
			return
		end
		if w.phase == "fight" and b.phase ~= "fight" then
			b.phase = "fight"
			b.maxHp = R.bossHp(D, onlineCount())
			b.hp = b.maxHp
			for p in pairs(sessions) do
				ctx.notify(p, "⚔️ Le " .. D.BOSS.name .. " est là ! Attaque-le ensemble (" .. R.countdown(b.endsAt - now) .. ").", "event", D.BOSS.icon)
			end
		end
		bossVisual(b)
	end

	local function hitBoss(s)
		local b = st.boss
		local root = ctx.getRoot(s.player)
		local uid = s.player.UserId
		local nowc = os.clock()
		local busy = s.castle or s.battle or s.hall or (type(s.stun) == "number" and s.stun > 0)
		if b and b.phase == "fight" and locked(s) then
			return false
		end
		local ok, why = R.canHit(D, b, flatDist(root, D.BOSS.x, D.BOSS.z), nowc, b and b.last[uid], { dead = not ctx.alive(s.player) or not root, busy = busy })
		if not ok then
			if why == "far" then
				ctx.notify(s.player, "Approche-toi du Gardien (clairière au sud de la place).", "refuse")
			end
			return false
		end
		b.last[uid] = nowc
		local c = b.contrib[uid]
		if not c then
			c = { dmg = 0, hits = 0, name = s.player.DisplayName }
			b.contrib[uid] = c
		end
		local dmg = math.min(D.BOSS.damage, b.hp)
		c.dmg = c.dmg + dmg
		c.hits = c.hits + 1
		b.hp = b.hp - dmg
		bossVisual(b)
		if b.hp <= 0 then
			finishBoss(b, true)
		end
		api.push(s.player)
		return true
	end

	---------------------------------------------------------------- Couveuse
	-- Base de la carte (MapGeo) d'un emplacement de base i (Builder : G.bases[(i - 1) % #G.bases + 1]).
	local function incPos(i)
		return R.incubatorPos(D, G, (i - 1) % #G.bases + 1)
	end

	-- Retour Studio (refonte v3, « Couveuse ? ») : objet lisible DEVANT la base, à droite de la route : socle, dôme de verre, anneau chauffant
	-- (orange et lumineux quand un œuf couve, gris sinon), planchette en bois « Couveuse » tournée vers la route, étiquette avec ligne d'état,
	-- jauge d'avancement et pastille verte « prêt » (le client les anime : ActivitiesUi). Invite en un appui (texte selon l'état : R.incView).
	local function incModel(i)
		local x, z = incPos(i)
		if not x then
			return
		end
		local b = G.bases[(i - 1) % #G.bases + 1]
		local y = G.groundY(x, z)
		local m = Instance.new("Model")
		m.Name = "Incubator" .. i
		local cf = CFrame.new(x, y, z)
		local tx, tz = b and b.fz or 0, b and -b.fx or 1 -- vers la route (= -droite du repère de la base tourné vers la place)
		local base = part({ Name = "Base", Shape = Enum.PartType.Cylinder, Size = Vector3.new(1.4, 6, 6), CFrame = cf * CFrame.new(0, 0.7, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(150, 120, 90), Material = Enum.Material.WoodPlanks, CanCollide = true }, m)
		local heat = part({ Name = "Heat", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.4, 5, 5), CFrame = cf * CFrame.new(0, 1.55, 0) * CFrame.Angles(0, 0, math.rad(90)), Color = Color3.fromRGB(120, 120, 128), Material = Enum.Material.SmoothPlastic }, m)
		local lamp = Instance.new("PointLight")
		lamp.Name = "Lamp"
		lamp.Color = Color3.fromRGB(255, 170, 90)
		lamp.Range, lamp.Brightness, lamp.Shadows, lamp.Enabled = 10, 1.2, false, false
		lamp.Parent = heat
		local egg = part({ Name = "Egg", Shape = Enum.PartType.Ball, Size = Vector3.new(2.2, 2.8, 2.2), CFrame = cf * CFrame.new(0, 3.1, 0), Color = Color3.fromRGB(240, 236, 220), Material = Enum.Material.SmoothPlastic, Transparency = 1 }, m)
		part({ Name = "Dome", Shape = Enum.PartType.Ball, Size = Vector3.new(4.8, 4.8, 4.8), CFrame = cf * CFrame.new(0, 2.9, 0), Color = Color3.fromRGB(200, 230, 255), Material = Enum.Material.Glass, Transparency = 0.6 }, m)
		-- planchette « Couveuse » derrière l'objet (côté opposé à la route), lisible des deux côtés
		local bx, bz = x - tx * 3.6, z - tz * 3.6
		part({ Name = "SignPost", Size = Vector3.new(0.4, 4.2, 0.4), Position = Vector3.new(bx, y + 2.1, bz), Color = Color3.fromRGB(96, 66, 40), Material = Enum.Material.Wood }, m)
		local plank = part({ Name = "SignPlank", Size = Vector3.new(4.4, 1.3, 0.3), CFrame = CFrame.lookAt(Vector3.new(bx, y + 4.4, bz), Vector3.new(bx + tx, y + 4.4, bz + tz)), Color = Color3.fromRGB(120, 84, 52), Material = Enum.Material.WoodPlanks }, m)
		for _, face in ipairs({ "Front", "Back" }) do
			local sg = Instance.new("SurfaceGui")
			sg.Name = "Plank" .. face
			sg.Face = Enum.NormalId[face]
			sg.LightInfluence = 0
			local t = Instance.new("TextLabel")
			t.BackgroundTransparency = 0
			t.BackgroundColor3 = Color3.fromRGB(96, 66, 40)
			t.BorderSizePixel = 0
			t.Size = UDim2.fromScale(1, 1)
			t.Font = Enum.Font.GothamBlack
			t.TextScaled = true
			t.TextColor3 = Color3.fromRGB(255, 228, 160)
			t.Text = D.INCUBATOR.name
			local tc = Instance.new("UITextSizeConstraint")
			tc.MinTextSize, tc.MaxTextSize = 14, 80
			tc.Parent = t
			t.Parent = sg
			sg.Parent = plank
		end
		m.PrimaryPart = base
		local g = label(base, D.INCUBATOR.emoji .. " " .. D.INCUBATOR.name, "", 60)
		g.StudsOffset = Vector3.new(0, 7, 0)
		g.Size = UDim2.fromOffset(220, 78)
		local title, sub = g:FindFirstChild("Title"), g:FindFirstChild("Sub")
		if title and sub then
			title.Size = UDim2.new(1, 0, 0.42, 0)
			sub.Position, sub.Size = UDim2.fromScale(0, 0.42), UDim2.new(1, 0, 0.34, 0)
		end
		-- jauge d'avancement (cachée quand la couveuse est vide ou sans durée connue) et pastille verte « prêt »
		local bar = Instance.new("Frame")
		bar.Name = "Bar"
		bar.AnchorPoint = Vector2.new(0.5, 0)
		bar.Position = UDim2.new(0.5, 0, 0.8, 0)
		bar.Size = UDim2.new(0.7, 0, 0.14, 0)
		bar.BackgroundColor3 = Color3.fromRGB(40, 34, 30)
		bar.BackgroundTransparency = 0.2
		bar.BorderSizePixel = 0
		bar.Visible = false
		local bc = Instance.new("UICorner")
		bc.CornerRadius = UDim.new(1, 0)
		bc.Parent = bar
		local fill = Instance.new("Frame")
		fill.Name = "Fill"
		fill.Size = UDim2.fromScale(0, 1)
		fill.BackgroundColor3 = Color3.fromRGB(255, 170, 70)
		fill.BorderSizePixel = 0
		local fc = Instance.new("UICorner")
		fc.CornerRadius = UDim.new(1, 0)
		fc.Parent = fill
		fill.Parent = bar
		bar.Parent = g
		local badge = Instance.new("TextLabel")
		badge.Name = "Badge"
		badge.AnchorPoint = Vector2.new(1, 0)
		badge.Position = UDim2.new(1, -4, 0, 0)
		badge.Size = UDim2.fromOffset(26, 26)
		badge.BackgroundColor3 = Color3.fromRGB(70, 200, 90)
		badge.BorderSizePixel = 0
		badge.Font = Enum.Font.GothamBlack
		badge.TextSize = 18
		badge.TextColor3 = Color3.new(1, 1, 1)
		badge.Text = "!"
		badge.Visible = false
		local kc = Instance.new("UICorner")
		kc.CornerRadius = UDim.new(1, 0)
		kc.Parent = badge
		badge.Parent = g
		local pp = prompt(base, D.INCUBATOR.actPut, D.INCUBATOR.name, "inc", 0, 9)
		pp:SetAttribute("ActBase", i)
		m.Parent = folder
		st.incModels[i] = { model = m, base = base, egg = egg, heat = heat, lamp = lamp, bar = bar, fill = fill, badge = badge, sub = sub, prompt = pp, key = nil } -- key : dernière R.incKey écrite
	end

	local function plotIndex(s)
		return s.plot and s.plot.index or nil
	end

	local function incVisual(i, now)
		local im = st.incModels[i]
		if not im then
			return
		end
		local owner
		for _, s in pairs(sessions) do
			if plotIndex(s) == i then
				owner = s
			end
		end
		pcall(function()
			local a = owner and owner.data.act
			local inc = type(a) == "table" and a.inc or nil
			local transp = inc and 0 or 1
			if im.egg.Transparency ~= transp then
				im.egg.Transparency = transp
			end
			local col = inc and Config.TIERS[inc.t] and Config.TIERS[inc.t].color
			if col and im.egg.Color ~= col then
				im.egg.Color = col
			end
			-- Audit perf (même principe que Shared/EggTimer) : le CLIENT (ActivitiesUi) calcule la ligne d'état à partir de ces attributs, à l'heure
			-- du serveur ; le serveur n'écrit les attributs qu'à leur changement et le Text qu'au changement de R.incKey (repli à la minute).
			local state = not owner and "free" or (inc and "egg" or "empty")
			if state == "empty" and not R.unlocked(D, owner.data.played) then
				state = "locked" -- refonte v3 : activités pas encore débloquées (20 min de jeu) : dit clairement pourquoi l'invite refuse
			end
			local tier, ends, dur = inc and inc.t or nil, inc and inc.ends or nil, inc and inc.dur or nil
			if im.base:GetAttribute("IncState") ~= state then
				im.base:SetAttribute("IncState", state)
			end
			if im.base:GetAttribute("IncTier") ~= tier then
				im.base:SetAttribute("IncTier", tier)
			end
			if im.base:GetAttribute("IncEnds") ~= ends then
				im.base:SetAttribute("IncEnds", ends)
			end
			if im.base:GetAttribute("IncDur") ~= dur then
				im.base:SetAttribute("IncDur", dur)
			end
			local key = R.incKey(state, tier, ends, now)
			if im.sub and key and im.key ~= key then
				local txt = R.incText(state, tier and tierName(tier) or nil, ends, now)
				if txt then
					im.key = key
					if im.sub.Text ~= txt then
						im.sub.Text = txt
					end
				end
			end
			-- vue de l'objet (R.incView, pur) : écrite seulement quand elle change (phase) ; la jauge est animée par le client (ActivitiesUi)
			local v = R.incView(D, state, ends, now, dur)
			if v and im.phase ~= v.phase then
				im.phase = v.phase
				im.prompt.ActionText = v.action
				im.heat.Color = v.heat and Color3.fromRGB(255, 140, 60) or Color3.fromRGB(120, 120, 128)
				im.heat.Material = v.heat and Enum.Material.Neon or Enum.Material.SmoothPlastic
				im.lamp.Enabled = v.heat
				im.badge.Visible = v.badge
				im.bar.Visible = v.frac ~= nil and v.phase ~= "empty"
				im.fill.BackgroundColor3 = v.phase == "ready" and Color3.fromRGB(70, 200, 90) or Color3.fromRGB(255, 170, 70)
				if v.frac then
					im.fill.Size = UDim2.fromScale(v.frac, 1)
				end
			end
		end)
	end

	local function useIncubator(s)
		local i = plotIndex(s)
		local root = ctx.getRoot(s.player)
		if not i or not root or not ctx.alive(s.player) or s.castle or s.battle or s.hall or locked(s) then
			return
		end
		local x, z = incPos(i)
		local dist = x and flatDist(root, x, z) or math.huge
		local a = act(s)
		local now = clock()
		local d = s.data
		if a.inc then
			local free = ctx.freeSlot(s)
			local ok, why = R.canCollect(a, now, free, dist, D.INCUBATOR.range)
			if not ok then
				local msg = ({ notyet = "🐣 Encore " .. R.countdown(a.inc.ends - now) .. " avant que l'œuf soit prêt.", full = "🐣 Base pleine : libère un emplacement pour récupérer l'œuf (il reste au chaud).", far = "🐣 Approche-toi de ta couveuse (devant ta base)." })[why]
				if msg then
					ctx.notify(s.player, msg, why == "notyet" and nil or "refuse")
				end
				return
			end
			local e = a.inc
			a.inc = nil -- verrou AVANT la remise en place
			d.slots[free] = { k = "e", t = e.t, ends = now, shield = now + ctx.shieldTime(s), og = e.og, fx = e.fx, nst = e.nst, rv = e.rv, rvAt = e.rvAt }
			ctx.refreshPad(s, free)
			grant(s, { xp2 = D.INCUBATOR.xp2, icon = D.INCUBATOR.icon }, "🐣 Œuf " .. tierName(e.t) .. " sorti de la couveuse, prêt à éclore")
		else
			local pick, left = R.incubatePick(d.slots, now, ctx.cap(s))
			local ok, why = R.canIncubate(D, a, pick, dist)
			if not ok then
				local msg = ({ cap = "🐣 Couveuse : plafond du jour atteint (" .. D.INCUBATOR.perDay .. " œufs). Reviens demain (minuit UTC) !", none = "🐣 Aucun œuf en train d'éclore dans ta base.", far = "🐣 Approche-toi de ta couveuse (devant ta base)." })[why]
				if msg then
					ctx.notify(s.player, msg, "refuse")
				end
				return
			end
			local sl = d.slots[pick]
			local newLeft = R.incubateLeft(D, left)
			a.inc = { t = sl.t, ends = now + newLeft, dur = math.max(1, newLeft), og = sl.og, fx = sl.fx, nst = sl.nst, rv = sl.rv, rvAt = sl.rvAt } -- dur : jauge de la couveuse
			a.cv = a.cv + 1
			d.slots[pick] = false
			ctx.refreshPad(s, pick)
			ctx.notify(s.player, "🐣 Œuf " .. tierName(sl.t) .. " placé dans la couveuse : prêt dans " .. R.countdown(newLeft) .. " au lieu de " .. R.countdown(left) .. " (" .. a.cv .. "/" .. D.INCUBATOR.perDay .. ").", "claim", "oeuf_r" .. sl.t)
			ctx.sync(s)
		end
		incVisual(i, now)
		api.push(s.player)
	end

	---------------------------------------------------------------- Instantané du panneau
	function api.snapshot(s)
		local now = clock()
		local a = act(s)
		local uid = s.player.UserId
		local inc = ctx.income(s)
		local mapS = { day = a.mp, cap = D.MAP.perDay, r = D.MAP.zoneR, nextAt = (a.mapAt or 0) > 0 and (a.mapAt + D.MAP.cooldown) or nil }
		if a.map then
			local m = a.map
			local sp = D.MAP.spots[m.s]
			local root = ctx.getRoot(s.player)
			local dist = sp and flatDist(root, sp.x, sp.z) or math.huge
			mapS.state, mapS.cx, mapS.cz, mapS.cy, mapS.coins = "active", m.cx, m.cz, G.groundY(m.cx, m.cz), m.c
			mapS.text, mapS.hint, mapS.name = R.rewardText({ coins = m.c }, tierName), R.mapHint(D, dist), sp and sp.name or ""
			if sp and dist <= D.MAP.revealR then -- monticule à creuser : position exacte envoyée seulement quand le joueur est tout près
				mapS.dig = { x = sp.x, y = G.groundY(sp.x, sp.z), z = sp.z, hold = D.MAP.hold }
			end
		else
			local okM, why = R.canGetMap(D, a, now)
			mapS.state = okM and "ready" or why
		end
		local w = R.bossWindow(D, now)
		local b = st.boss
		local live = b and b.id == w.id and not b.finished
		local mine = live and b.contrib[uid] or nil
		local prev = R.bossReward(D, D.BOSS.hpPerPlayer, D.BOSS.minHits, true, inc) -- meilleure récompense possible (part pleine, boss vaincu)
		local cur = mine and R.bossReward(D, mine.dmg, mine.hits, true, inc) or nil
		local boss = { phase = live and b.phase or (b and b.id == w.id and "done" or w.phase), startsAt = w.startsAt, endsAt = w.endsAt, hp = live and b.hp or 0, maxHp = live and b.maxHp or 0,
			my = mine and mine.dmg or 0, hits = mine and mine.hits or 0, minHits = D.BOSS.minHits, best = R.rewardText(prev, tierName), cur = cur and cur.eligible and R.rewardText(cur, tierName) or nil,
			day = a.bo, cap = D.BOSS.perDay, x = D.BOSS.x, z = D.BOSS.z, name = D.BOSS.name, defeated = b and b.id == w.id and b.defeated or nil }
		if live then
			local n = 0
			for _ in pairs(b.contrib) do
				n = n + 1
			end
			boss.n = n
		end
		local pick, left = R.incubatePick(s.data.slots, now, ctx.cap(s))
		local ix, iz = nil, nil
		if plotIndex(s) then
			ix, iz = incPos(plotIndex(s))
		end
		local incS = { day = a.cv, cap = D.INCUBATOR.perDay, x = ix, z = iz, reward = R.rewardText({ xp2 = D.INCUBATOR.xp2 }, tierName), factor = D.INCUBATOR.factor, maxSave = D.INCUBATOR.maxSave }
		if a.inc then
			incS.state, incS.t, incS.ends = (now >= a.inc.ends) and "ready" or "busy", a.inc.t, a.inc.ends
		else
			incS.state = "empty"
			if pick then
				incS.pick = { t = s.data.slots[pick].t, left = left, newLeft = R.incubateLeft(D, left) }
			end
		end
		local unl, rest = R.unlocked(D, s.data.played)
		return { now = now, locked = not unl and rest or nil, map = mapS, boss = boss, inc = incS }
	end

	function api.push(player)
		local s = sessions[player]
		if not s or not player.Parent then
			return
		end
		st.snapAt[player] = os.clock()
		local ok, snap = pcall(api.snapshot, s)
		if ok and snap then
			remote:FireClient(player, snap)
		end
	end

	---------------------------------------------------------------- Action client « act » (tout est revalidé)
	function api.action(s, arg)
		local k = type(arg) == "table" and arg.k or arg
		if k == "hit" then
			hitBoss(s)
		elseif k == "dig" then
			digMap(s)
		elseif k == "inc" then
			useIncubator(s)
		elseif k == "snap" then
			api.push(s.player)
		end
	end

	ProximityPromptService.PromptTriggered:Connect(function(pp, player)
		if not CollectionService:HasTag(pp, "ActPrompt") then
			return
		end
		local s = sessions[player]
		if not s then
			return
		end
		local kind = pp:GetAttribute("ActKind")
		local ok, err = pcall(function()
			if kind == "boss" then
				hitBoss(s)
			elseif kind == "inc" then
				if pp:GetAttribute("ActBase") ~= plotIndex(s) then
					ctx.notify(player, "🐣 Ce n'est pas ta couveuse : la tienne est devant ta base.", "refuse")
					return
				end
				useIncubator(s)
			end
		end)
		if not ok then
			logWarn("Activities", tostring(err))
		end
	end)

	---------------------------------------------------------------- Boucle (1 s)
	local seen = {} -- [player] = true : arrivée traitée (récompense de boss en attente)
	-- Refonte v3 (« Couveuse ? ») : aide COURTE la première fois que le propriétaire passe près de SA couveuse (mémorisée dans d.act.hlp : une
	-- seule fois par joueur, même après reconnexion).
	st.incHelp = function(s)
		local a = act(s)
		local i = plotIndex(s)
		if a.hlp or not i or not R.unlocked(D, s.data.played) then -- pas avant le déblocage des activités (rien à y faire avant)
			return
		end
		local x, z = incPos(i)
		local root = ctx.getRoot(s.player)
		if x and root and flatDist(root, x, z) <= D.INCUBATOR.helpRange then
			a.hlp = true
			ctx.notify(s.player, D.INCUBATOR.help, "claim", "oeuf_r1")
		end
	end
	function api.step(now)
		stepBoss(now)
		for i in pairs(st.incModels) do
			incVisual(i, now)
		end
		for p, s in pairs(sessions) do
			if p.Parent then
				pcall(st.incHelp, s)
				if not seen[p] then
					seen[p] = true
					act(s)
					local pend = st.pendingBoss[p.UserId]
					if pend then
						st.pendingBoss[p.UserId] = nil
						rewardBoss(s, pend)
					end
					api.push(p)
				elseif os.clock() - (st.snapAt[p] or 0) >= ((type(s.data.act) == "table" and s.data.act.map) and 0.95 or D.SNAPSHOT_EVERY - 0.05) then
					-- carte active : indice chaud / froid rafraîchi chaque seconde
					api.push(p)
				end
			end
		end
		for p in pairs(seen) do
			if not sessions[p] then
				seen[p] = nil
				st.snapAt[p] = nil
			end
		end
	end

	Players.PlayerRemoving:Connect(function(p)
		seen[p] = nil
		st.snapAt[p] = nil
	end)

	for i = 1, #(ctx.plots or {}) do
		pcall(incModel, i)
	end

	task.spawn(function()
		while true do
			local ok, err = pcall(api.step, clock())
			if not ok then
				logWarn("Activities", tostring(err))
			end
			task.wait(1)
		end
	end)

	return api
end

return Activities
