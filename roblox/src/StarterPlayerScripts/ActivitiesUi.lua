-- ModuleScript : StarterPlayerScripts/ActivitiesUi   (LOT 23 : panneau « Activités », barre du boss, carte au trésor)
-- AFFICHAGE SEULEMENT : le serveur (ServerScriptService/Activities) envoie un instantané par le remote « Act » ; ici on le montre et on n'envoie que
-- l'action « act » ({ k = "hit" | "inc" | "dig" | "snap" }), que le serveur revalide entièrement (phase, distance, délai, plafonds).
-- Carte au trésor : UNE ligne d'objectif (haut de l'écran) + un marqueur doré LOCAL sur la zone ; quand le serveur envoie `dig` (joueur tout près),
-- un monticule LOCAL avec l'invite « Creuser » apparaît ; l'appui envoie { k = "dig" } (distance et carte revalidées par le serveur). Comptes à rebours : heure du
-- SERVEUR de l'instantané + temps écoulé depuis sa réception (jamais l'horloge locale du joueur). Montants : texte exact calculé par le serveur.
-- Mobile / manette : lignes et boutons du panneau commun (>= 44 px, sélection manette du panneau) ; barre du boss avec un bouton « Attaquer » de 52 px ;
-- touche J / croix haut de la manette : ouvre l'onglet. Icônes : PNG publiées (Config.ICONS : r_coffre, r_coins_m, r_parchemin_xp, ui_epee, oeuf_r*, ...).
-- Aucune erreur ne sort d'ici (pcall). Pas de += ni de continue (lanceur lupa).
--   local ui = ActivitiesUi.start(o)
--     o = { Config, R (ActivitiesRules), player, gui, make, corner, text, COL, FONT, RAction, RAct, playSound, isOpen = fn() -> bool, rerender = fn(),
--           openTab = fn(), events = fn() -> { { icon, title, desc, active } } }
--   ui.render({ addRow, addNote })   -- contenu de l'onglet Bonus > Activités (appelé par le rendu du panneau)
local ActivitiesUi = {}

local DIRS = { "à l'est", "au sud-est", "au sud", "au sud-ouest", "à l'ouest", "au nord-ouest", "au nord", "au nord-est" }

-- Direction (8 secteurs, nord = -Z) et distance d'un point vu depuis (px, pz) : « à 85 pas au nord-est ». Pur (testé).
function ActivitiesUi.where(px, pz, x, z)
	if type(px) ~= "number" or type(x) ~= "number" then
		return ""
	end
	local dx, dz = x - px, z - pz
	local d = math.sqrt(dx * dx + dz * dz)
	if d < 12 then
		return "tout près"
	end
	local ang -- 0 = est, 90 = sud (+Z) ; sans math.atan2 (absent de Lua 5.4) ni math.atan à deux arguments (absent de Luau)
	if dx == 0 then
		ang = dz >= 0 and 90 or 270
	else
		ang = math.deg(math.atan(dz / dx))
		if dx < 0 then
			ang = ang + 180
		end
	end
	local k = math.floor(((ang + 22.5) % 360) / 45) + 1
	return "à " .. math.floor(d + 0.5) .. " pas " .. DIRS[k]
end

-- Clé de forme : tant qu'elle ne change pas, le panneau n'est pas reconstruit (seules les lignes de texte sont mises à jour chaque seconde).
function ActivitiesUi.shapeKey(snap)
	if type(snap) ~= "table" then
		return ""
	end
	local bits = {}
	local m = type(snap.map) == "table" and snap.map or {}
	bits[#bits + 1] = tostring(m.state) .. ":" .. tostring(m.coins) .. ":" .. tostring(m.day)
	local b = type(snap.boss) == "table" and snap.boss or {}
	local i = type(snap.inc) == "table" and snap.inc or {}
	bits[#bits + 1] = tostring(b.phase) .. ":" .. tostring(b.cur ~= nil) .. ":" .. tostring(b.day)
	bits[#bits + 1] = tostring(i.state) .. ":" .. tostring(i.day) .. ":" .. tostring(i.pick ~= nil)
	return table.concat(bits, "|")
end

function ActivitiesUi.start(o)
	if type(o) ~= "table" or o.RAct == nil or o.RAction == nil or type(o.R) ~= "table" then
		return nil
	end
	local Config, R, COL, FONT = o.Config, o.R, o.COL, o.FONT or Enum.Font.GothamBold
	local S = { snap = nil, at = 0, live = {}, shape = "", conns = {} }
	local ui = { state = S }

	local function serverNow()
		if not S.snap then
			return os.time()
		end
		return S.snap.now + (os.clock() - S.at)
	end
	local function left(t)
		return R.countdown((type(t) == "number" and t or 0) - serverNow())
	end
	local function tierName(t)
		local def = Config.TIERS[t]
		return def and def.name or "?"
	end
	local function myPos()
		local c = o.player.Character
		local r = c and c:FindFirstChild("HumanoidRootPart")
		if r then
			return r.Position.X, r.Position.Z
		end
		return nil
	end
	local function where(x, z)
		local px, pz = myPos()
		if not px then
			return ""
		end
		return ActivitiesUi.where(px, pz, x, z)
	end

	-- Texte vivant d'une ligne (mis à jour chaque seconde sans reconstruire le panneau) : desc = fonction -> texte.
	local function liveRow(row, descFn, titleFn)
		local f = o.addRowFn(row)
		if f then
			local labels = {}
			for _, ch in ipairs(f:GetChildren()) do
				if ch:IsA("TextLabel") and ch.Position.X.Offset == 62 then
					labels[#labels + 1] = ch
				end
			end
			table.sort(labels, function(a, b)
				return a.Position.Y.Offset < b.Position.Y.Offset
			end)
			S.live[#S.live + 1] = { title = labels[1], desc = labels[2], descFn = descFn, titleFn = titleFn }
		end
		return f
	end
	local function refreshLive()
		for _, l in ipairs(S.live) do
			pcall(function()
				if l.desc and l.descFn and l.desc.Parent then
					l.desc.Text = l.descFn()
				end
				if l.title and l.titleFn and l.title.Parent then
					l.title.Text = l.titleFn()
				end
			end)
		end
	end

	---------------------------------------------------------------- Onglet « Activités »
	function ui.render(api)
		S.live = {}
		o.addRowFn = api.addRow
		local snap = S.snap
		S.shape = ActivitiesUi.shapeKey(snap)
		if not snap then
			api.addNote("🗺️ Activités : chargement…")
			pcall(function()
				o.RAction:FireServer("act", { k = "snap" })
			end)
			return
		end
		api.addNote("🕒 Heure du serveur (UTC) : les horaires sont les mêmes pour tous. Récompenses gratuites, contenu exact affiché avant de jouer, plafonnées par jour.")
		if type(snap.locked) == "number" then
			api.addNote("🔒 Activités débloquées après 20 min de jeu : encore " .. R.countdown(snap.locked) .. ". Tu peux déjà repérer le Gardien.")
		end
		-- Carte au trésor
		local mp = type(snap.map) == "table" and snap.map or {}
		liveRow({ iconKey = "r_coffre", icon = "🗺️", title = "Carte au trésor" .. (mp.state == "active" and " · en cours" or ""), titleColor = mp.state == "active" and COL.yellow or nil },
			function()
				local tail = " · " .. tostring(mp.day) .. " / " .. tostring(mp.cap) .. " aujourd'hui"
				if mp.state == "active" then
					return "Zone dorée vers " .. tostring(mp.name) .. " (" .. where(mp.cx, mp.cz) .. ") : " .. tostring(mp.hint) .. ". Trésor : " .. tostring(mp.text) .. tail
				elseif mp.state == "wait" then
					return "Prochaine carte possible dans " .. left(mp.nextAt) .. " (réclame une mission ou vends un pet)." .. tail
				elseif mp.state == "cap" then
					return "Plus de carte aujourd'hui (retour à minuit UTC)." .. tail
				end
				return "Réclame une mission ou vends un pet / un œuf pour recevoir une carte (une par heure)." .. tail
			end)
		-- Boss collectif
		local b = snap.boss or {}
		local fight = b.phase == "fight"
		liveRow({ iconKey = "ui_epee", icon = "⚔️", title = tostring(b.name) .. (fight and " · combat en cours" or (b.phase == "warn" and " · arrive !" or "")), titleColor = fight and COL.green or (b.phase == "warn" and COL.yellow or nil),
			btn = fight and "Attaquer" or nil, btnColor = COL.yellow, onClick = function()
				o.RAction:FireServer("act", { k = "hit" })
			end },
			function()
				if fight then
					return "PV " .. R.fmtInt(b.hp) .. " / " .. R.fmtInt(b.maxHp) .. " · tes dégâts " .. R.fmtInt(b.my) .. " (" .. b.hits .. " coups) · fin dans " .. left(b.endsAt) .. " · " .. where(b.x, b.z)
				elseif b.phase == "warn" then
					return "Arrive dans " .. left(b.startsAt) .. " dans la clairière au sud de la place · " .. where(b.x, b.z)
				elseif b.phase == "done" then
					return (b.defeated and "Vaincu ! " or "Reparti. ") .. "Prochain combat dans " .. left(b.startsAt) .. "."
				end
				return "Prochain combat dans " .. left(b.startsAt) .. " (toutes les 30 min, aux minutes :15 et :45 UTC), 3 min pour le vaincre ensemble."
			end)
		api.addNote("🎁 Gardien : au moins " .. tostring(b.minHits) .. " coups pour être récompensé. Part pleine et victoire : " .. tostring(b.best) .. "."
			.. (b.cur and (" Ta récompense actuelle : " .. b.cur .. ".") or "") .. " " .. tostring(b.day) .. " / " .. tostring(b.cap) .. " récompenses aujourd'hui.")
		-- Couveuse
		local inc = snap.inc or {}
		local btn, desc = nil, nil
		if inc.state == "ready" then
			btn = "Récupérer"
		elseif inc.state == "empty" and inc.pick and inc.day < inc.cap then
			btn = "Couver"
		end
		desc = function()
			local tail = " · " .. tostring(inc.day) .. " / " .. tostring(inc.cap) .. " aujourd'hui" .. (inc.x and (" · " .. where(inc.x, inc.z)) or "")
			if inc.state == "ready" then
				return "Œuf " .. tierName(inc.t) .. " prêt à éclore ! Bonus à la sortie : " .. tostring(inc.reward) .. tail
			elseif inc.state == "busy" then
				return "Œuf " .. tierName(inc.t) .. " au chaud : prêt dans " .. left(inc.ends) .. ". Bonus à la sortie : " .. tostring(inc.reward) .. tail
			elseif inc.pick then
				return "Place ton œuf le plus long (" .. tierName(inc.pick.t) .. ") : " .. R.countdown(inc.pick.left) .. " -> " .. R.countdown(inc.pick.newLeft) .. ". Bonus : " .. tostring(inc.reward) .. tail
			end
			return "Aucun œuf en train d'éclore dans ta base. La couveuse réduit le temps restant de " .. math.floor((1 - (inc.factor or 0.6)) * 100 + 0.5) .. " % (au plus " .. math.floor((inc.maxSave or 0) / 60) .. " min)" .. tail
		end
		liveRow({ iconKey = inc.t and ("oeuf_r" .. inc.t) or "oeuf_r1", icon = "🐣", title = "Couveuse de ta base" .. (inc.state == "ready" and " · prête !" or ""), titleColor = inc.state == "ready" and COL.green or nil,
			btn = btn, btnColor = COL.green, onClick = function()
				o.RAction:FireServer("act", { k = "inc" })
			end }, desc)
		-- Événements du jeu (agenda : heure du serveur, UTC)
		local okE, evs = pcall(o.events)
		if okE and type(evs) == "table" and #evs > 0 then
			api.addNote("📆 Événements et saison")
			for k, e in ipairs(evs) do
				if k <= 6 then
					api.addRow({ icon = e.icon, iconKey = e.iconKey, title = e.title, desc = e.desc, titleColor = e.active and COL.green or nil })
				end
			end
		end
		refreshLive()
	end

	---------------------------------------------------------------- Barre du boss (haut de l'écran, hors zone centrale)
	pcall(function()
		local bar = o.make("Frame", { Name = "BossBar", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 58), Size = UDim2.fromOffset(300, 58), BackgroundColor3 = COL.panel, BackgroundTransparency = 0.1, Visible = false, ZIndex = 8 }, o.gui)
		o.corner(bar, 12)
		local title = o.make("TextLabel", { Name = "Title", BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 4), Size = UDim2.new(1, -78, 0, 20), Font = FONT, TextSize = 15, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = COL.yellow, Text = "", ZIndex = 9 }, bar)
		o.make("UITextSizeConstraint", { MaxTextSize = 15, MinTextSize = 10 }, title) -- polish : nom du boss borné
		title.TextScaled = true
		local bg = o.make("Frame", { Name = "HpBg", Position = UDim2.fromOffset(10, 28), Size = UDim2.new(1, -78, 0, 12), BackgroundColor3 = COL.bg, ZIndex = 9 }, bar)
		o.corner(bg, 6)
		local hp = o.make("Frame", { Name = "Hp", Size = UDim2.fromScale(1, 1), BackgroundColor3 = COL.red, ZIndex = 10 }, bg)
		o.corner(hp, 6)
		local sub = o.make("TextLabel", { Name = "Sub", BackgroundTransparency = 1, Position = UDim2.fromOffset(10, 41), Size = UDim2.new(1, -78, 0, 14), Font = Enum.Font.Gotham, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = COL.text, Text = "", ZIndex = 9 }, bar)
		o.make("UITextSizeConstraint", { MaxTextSize = 12, MinTextSize = 9 }, sub)
		sub.TextScaled = true
		local hit = o.make("TextButton", { Name = "Hit", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.fromOffset(56, 52), BackgroundColor3 = COL.yellow, Text = "⚔️", TextSize = 26, Font = FONT, AutoButtonColor = true, Selectable = true, ZIndex = 10 }, bar)
		o.corner(hit, 12)
		hit.Activated:Connect(function()
			o.RAction:FireServer("act", { k = "hit" })
		end)
		S.bar = { frame = bar, title = title, hp = hp, sub = sub, hit = hit }
	end)
	local function refreshBar()
		local B = S.bar
		local b = S.snap and S.snap.boss
		if not B or type(b) ~= "table" then
			return
		end
		local px, pz = myPos()
		local near = px and math.sqrt((px - b.x) ^ 2 + (pz - b.z) ^ 2) <= 140 or false
		local show = (b.phase == "fight" and (near or (b.hits or 0) > 0)) or (b.phase == "warn" and near)
		B.frame.Visible = show
		if not show then
			return
		end
		B.title.Text = "⚔️ " .. tostring(b.name)
		B.hit.Visible = b.phase == "fight"
		B.hp.Size = UDim2.fromScale((b.maxHp or 0) > 0 and math.max(0, b.hp / b.maxHp) or 1, 1)
		B.sub.Text = b.phase == "fight" and ("Tes coups : " .. tostring(b.hits) .. (b.hits < b.minHits and (" (" .. b.minHits .. " pour une récompense)") or " ✓") .. " · " .. left(b.endsAt)) or ("Arrive dans " .. left(b.startsAt))
	end

	---------------------------------------------------------------- Carte au trésor : ligne d'objectif, marqueur doré et monticule (tout est LOCAL)
	pcall(function()
		local line = o.make("TextLabel", { Name = "TreasureLine", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 122), Size = UDim2.fromOffset(300, 26), BackgroundColor3 = COL.panel,
			BackgroundTransparency = 0.25, Font = FONT, TextSize = 15, TextColor3 = COL.yellow, Text = "", Visible = false, ZIndex = 8 }, o.gui)
		o.corner(line, 10)
		S.line = line
	end)
	local function clearMarker()
		if S.marker then
			pcall(function()
				S.marker:Destroy()
			end)
		end
		S.marker, S.markerKey = nil, nil
	end
	local function clearMound()
		if S.mound then
			pcall(function()
				S.mound:Destroy()
			end)
		end
		S.mound, S.moundKey = nil, nil
	end
	local function newPart(name, props)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored, p.CanCollide, p.CanTouch, p.CastShadow = true, false, false, false
		for k, v in pairs(props) do
			p[k] = v
		end
		return p
	end
	local function buildMarker(mp)
		local y = type(mp.cy) == "number" and mp.cy or 0
		local beam = newPart("TreasureMarker", { Material = Enum.Material.Neon, Color = Color3.fromRGB(255, 205, 70), Transparency = 0.55, Size = Vector3.new(1.2, 40, 1.2), CFrame = CFrame.new(mp.cx, y + 20, mp.cz) })
		local bb = Instance.new("BillboardGui")
		bb.Name = "Zone"
		bb.Size = UDim2.fromOffset(150, 30)
		bb.StudsOffset = Vector3.new(0, 22, 0)
		bb.AlwaysOnTop = true
		bb.LightInfluence = 0
		bb.MaxDistance = 1200
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Size = UDim2.fromScale(1, 1)
		t.Font = FONT
		t.TextSize = 16
		t.TextColor3 = Color3.fromRGB(255, 220, 100)
		t.TextStrokeTransparency = 0.3
		t.Text = "🗺️ Zone du trésor"
		t.Parent = bb
		bb.Adornee = beam
		bb.Parent = beam
		beam.Parent = workspace
		return beam
	end
	local function buildMound(dig)
		local p = newPart("TreasureMound", { Shape = Enum.PartType.Ball, Material = Enum.Material.Ground, Color = Color3.fromRGB(120, 86, 52), Size = Vector3.new(4, 4, 4),
			CFrame = CFrame.new(dig.x, (type(dig.y) == "number" and dig.y or 0) - 1, dig.z) })
		local pp = Instance.new("ProximityPrompt")
		pp.Name = "Creuser"
		pp.ActionText = "Creuser"
		pp.ObjectText = "Trésor"
		pp.HoldDuration = type(dig.hold) == "number" and dig.hold or 1
		pp.MaxActivationDistance = 9
		pp.RequiresLineOfSight = false
		pp.KeyboardKeyCode = Enum.KeyCode.E
		pp.GamepadKeyCode = Enum.KeyCode.ButtonX
		pp.Triggered:Connect(function()
			pcall(function()
				o.RAction:FireServer("act", { k = "dig" })
			end)
		end)
		pp.Parent = p
		p.Parent = workspace
		return p
	end
	local function refreshWorld()
		local mp = S.snap and S.snap.map
		local active = type(mp) == "table" and mp.state == "active" and type(mp.cx) == "number" and type(mp.cz) == "number"
		if S.line then
			S.line.Visible = active
			if active then
				S.line.Text = "🗺️ Trésor : " .. tostring(mp.hint) .. " · " .. tostring(mp.text)
			end
		end
		if not active then
			clearMarker()
			clearMound()
			return
		end
		local key = tostring(mp.cx) .. ":" .. tostring(mp.cz)
		if S.markerKey ~= key then
			clearMarker()
			S.marker, S.markerKey = buildMarker(mp), key
		end
		local dig = mp.dig
		local dkey = type(dig) == "table" and type(dig.x) == "number" and type(dig.z) == "number" and (tostring(dig.x) .. ":" .. tostring(dig.z)) or nil
		if dkey ~= S.moundKey then
			clearMound()
			if dkey then
				S.mound, S.moundKey = buildMound(dig), dkey
			end
		end
	end

	-- Couveuses : ligne d'état calculée ICI (R.incText, pur et testé) à partir des attributs IncState / IncTier / IncEnds de la Base, à l'heure du
	-- SERVEUR (workspace:GetServerTimeNow) ; le serveur ne réécrit le Text qu'au changement de R.incKey (minute entière, état). Indépendant de
	-- l'instantané : fonctionne même avant le premier « Act ». Modification LOCALE seulement.
	local function refreshIncubators()
		local folder = workspace:FindFirstChild("World")
		folder = folder and folder:FindFirstChild("Activities")
		if not folder then
			return
		end
		local nowRaw = workspace:GetServerTimeNow()
		local now = type(nowRaw) == "number" and nowRaw or os.time()
		for _, m in ipairs(folder:GetChildren()) do
			local base = m:FindFirstChild("Base")
			local state = base and base:GetAttribute("IncState")
			if state ~= nil then
				local lbl = base:FindFirstChild("ActLabel")
				local sub = lbl and lbl:FindFirstChild("Sub")
				local tier = base:GetAttribute("IncTier")
				local ends = base:GetAttribute("IncEnds")
				local txt = sub and R.incText(state, tier ~= nil and tierName(tier) or nil, ends, now)
				if txt and sub.Text ~= txt then
					sub.Text = txt
				end
				-- refonte v3 (« Couveuse ? ») : jauge d'avancement et pastille « prêt » animées ici (R.incView, pur) ; modification LOCALE seulement
				local v = R.incView and R.incView(nil, state, ends, now, base:GetAttribute("IncDur"))
				local bar = lbl and lbl:FindFirstChild("Bar")
				local fill = bar and bar:FindFirstChild("Fill")
				local badge = lbl and lbl:FindFirstChild("Badge")
				if v and bar and fill then
					local show = v.frac ~= nil and v.phase ~= "empty"
					if bar.Visible ~= show then
						bar.Visible = show
					end
					if show then
						fill.Size = UDim2.fromScale(v.frac, 1)
					end
				end
				if v and badge and badge.Visible ~= v.badge then
					badge.Visible = v.badge
				end
			end
		end
	end

	S.conns[#S.conns + 1] = o.RAct.OnClientEvent:Connect(function(snap)
		if type(snap) ~= "table" or type(snap.now) ~= "number" then
			return
		end
		S.snap, S.at = snap, os.clock()
		pcall(refreshWorld)
		pcall(refreshBar)
		local ok, open = pcall(o.isOpen)
		if ok and open and ActivitiesUi.shapeKey(snap) ~= S.shape then
			pcall(o.rerender)
		end
	end)

	-- Touche J / croix haut : ouvrir l'onglet Activités
	pcall(function()
		game:GetService("ContextActionService"):BindAction("ChipeActivities", function(_, st)
			if st == Enum.UserInputState.Begin then
				pcall(o.openTab)
			end
			return Enum.ContextActionResult.Pass
		end, false, Enum.KeyCode.J, Enum.KeyCode.DPadUp)
	end)

	task.spawn(function()
		while true do
			task.wait(1)
			pcall(refreshLive)
			pcall(refreshBar)
			pcall(refreshWorld)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.25) -- 4 fois par seconde : la seconde affichée suit celle du serveur sans saut visible (au plus 8 couveuses)
			pcall(refreshIncubators)
		end
	end)

	return ui
end

return ActivitiesUi
