-- ModuleScript : ServerScriptService/Protections (LOT 22 : protections de base achetables, en pièces et en Robux, quantités limitées)
-- Règles pures : Shared/Defense ; données : Config.PROTECTIONS ; Main n'a qu'un bloc délimité « PROTECTIONS (lot 22) » (require, init, actions, livraison des reçus).
-- Ce module :
--   * valide CHAQUE achat (pièces : protBuy ; Robux : protRobux -> invite, puis livraison par ProcessReceipt via Protections.grant) et chaque entretien (protRepair) ;
--   * agit sur le vol à pied d'un œuf posé dans une base : temps de maintien allongé (le serveur décale l'horodatage `holds[player].t` posé par Main, le client
--     affiche la barre plus longue grâce à l'attribut ProtHold de l'invite) et probabilité de tentative repoussée (jamais deux fois de suite pour le même voleur) ;
--   * construit les protections visibles (clôture, portail renforcé, poste de garde sur le repère SlotMob de la maison, panneau récapitulatif) ;
--   * publie l'état en attributs du joueur (Defense.view) : l'interface ne fait que les afficher.
-- Jamais d'œuf ni de pet perdu à cause d'une protection ; le propriétaire n'est jamais concerné ; le corbeau chipeur n'est pas concerné.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ProximityPromptService = game:GetService("ProximityPromptService")
local CollectionService = game:GetService("CollectionService")

local Defense = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Defense"))

local Protections = {}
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

local function utcDay()
	return os.time() // 86400
end

-- deps = { Config, sessions, holds, notify(player, msg, sfx), sync(s), levelOf(s), income(s), secRefresh(s), prompt(s, productKey, def) }
function Protections.init(deps)
	local Config = deps.Config
	local C = Config.PROTECTIONS
	local M = { Defense = Defense }
	local rng = Random.new()
	local built = {} -- [Player] = { folder, sig, guard, mob, at }
	function M.roll() -- tirage de la tentative repoussée (remplaçable par les tests de bout en bout seulement)
		return rng:NextNumber()
	end

	local function house(s)
		return deps.levelOf(s)
	end
	local function prot(s)
		if type(s.data.prot) ~= "table" then
			s.data.prot = Defense.sanitize(Config, nil, s.data.sec)
		end
		return s.data.prot
	end

	-- Attributs du joueur (seulement ceux qui changent).
	function M.publish(s)
		if not (s and s.player and s.player.Parent) then
			return
		end
		for k, v in pairs(Defense.view(Config, prot(s), s.data.sec, house(s), utcDay())) do
			if s.player:GetAttribute(k) ~= v then
				s.player:SetAttribute(k, v)
			end
		end
	end

	local function keyOf(arg)
		local key = type(arg) == "table" and arg.key or arg
		if type(key) ~= "string" or #key > 16 or not C.kinds[key] then
			return nil
		end
		return key
	end
	local function gapOk(s)
		local now = os.clock()
		if now - (s.protLast or -10) < C.buyGap then
			return false
		end
		s.protLast = now
		return true
	end
	-- Niveau 1 d'une protection équivalente à un module legacy : le module est posé aussi (alerte, ralentissement, reconduite de Security.onEntry, appareil visible).
	local function syncLegacy(s, key)
		local k = C.kinds[key]
		if k.legacy and Defense.level(Config, prot(s), s.data.sec, key) >= 1 and type(s.data.sec) == "table" and s.data.sec[k.legacy] ~= true then
			s.data.sec[k.legacy] = true
			if deps.secRefresh then
				deps.secRefresh(s)
			end
		end
	end
	local function installed(s, key, n, how)
		local k = C.kinds[key]
		syncLegacy(s, key)
		M.refresh(s, true)
		deps.notify(s.player, "🛡️ " .. k.name .. " niveau " .. n .. " installé" .. how .. " : " .. Defense.effectText(Config, key, n) .. ".", "buy")
	end

	---------------------------------------------------------------- Achats et entretien
	function M.buy(s, arg)
		local key = keyOf(arg)
		if not key or not gapOk(s) then
			return
		end
		local p = prot(s)
		local ok, res = Defense.canBuy(Config, p, s.data.sec, key, "coins", { coins = s.data.coins, house = house(s), day = utcDay() })
		if not ok then
			return deps.notify(s.player, "🛡️ " .. Defense.refusal(Config, res, key, p, s.data.sec, house(s)), "refuse")
		end
		s.data.coins = s.data.coins - res.cost
		local n = Defense.apply(Config, p, s.data.sec, key, "coins", utcDay())
		installed(s, key, n, "")
		deps.sync(s)
	end

	function M.buyRobux(s, arg)
		local key = keyOf(arg)
		if not key or not gapOk(s) then
			return
		end
		local k = C.kinds[key]
		local def = Config.PROTECTION_PRODUCTS[k.product]
		local p = prot(s)
		local ok, res = Defense.canBuy(Config, p, s.data.sec, key, "robux", { house = house(s), day = utcDay(), purchasable = type(def) == "table" and Config.purchasable(def) })
		if not ok then
			return deps.notify(s.player, "🛡️ " .. Defense.refusal(Config, res, key, p, s.data.sec, house(s)), "refuse")
		end
		deps.prompt(s, k.product, def)
	end

	-- Livraison d'un reçu (appelée par Lot7.grant dans ProcessReceipt) : true = livré (ou compensé en pièces si on ne peut plus livrer : course entre deux invites,
	-- maison rétrogradée, limite du jour), nil = ce n'est pas un produit de protection. Jamais false : un reçu payé n'est jamais laissé en attente ici.
	function M.grant(s, name)
		local key = Defense.keyOfProduct(Config, name)
		if not key then
			return nil
		end
		local k = C.kinds[key]
		local p = prot(s)
		local ok, res = Defense.canBuy(Config, p, s.data.sec, key, "robux", { house = house(s), day = utcDay(), purchasable = true })
		if ok then
			local n = Defense.apply(Config, p, s.data.sec, key, "robux", utcDay())
			installed(s, key, n, " (Robux)")
			return true
		end
		local comp = Defense.compensation(Config, k.robux, deps.income and deps.income(s) or 0)
		s.data.coins = s.data.coins + comp
		deps.notify(s.player, "🛡️ " .. k.name .. " : " .. Defense.refusal(Config, res, key, p, s.data.sec, house(s)) .. " Ton achat est compensé : " .. Config.fmt(comp) .. " pièces.", "buy")
		M.publish(s)
		return true
	end

	function M.repair(s, arg)
		local key = keyOf(arg)
		if not key or not gapOk(s) then
			return
		end
		local p = prot(s)
		local cost = Defense.repairCost(Config, p, s.data.sec, key)
		if not cost then
			return deps.notify(s.player, "🛡️ " .. Defense.MSG.repairNone, "refuse")
		end
		if s.data.coins < cost then
			return deps.notify(s.player, "🛡️ " .. string.format(Defense.MSG.repairCoins, Config.fmt(cost)), "refuse")
		end
		s.data.coins = s.data.coins - cost
		Defense.repair(Config, p, s.data.sec, key)
		M.refresh(s, true)
		deps.notify(s.player, "🛡️ " .. C.kinds[key].name .. " entretenu(e) : efficacité complète.", "buy")
		deps.sync(s)
	end

	---------------------------------------------------------------- Effet sur le vol (œuf posé dans une base)
	-- Appelé juste APRÈS le gestionnaire de Main (task.defer) : `holds[player]` vient d'être posé par Main pour cette invite.
	function M.onHold(prompt, player)
		local s = deps.sessions[player]
		local owner = Players:GetPlayerByUserId(prompt:GetAttribute("Owner") or 0)
		local vs = owner and deps.sessions[owner]
		local i = prompt:GetAttribute("Slot")
		if not (s and vs) or vs == s or type(i) ~= "number" or type(vs.data) ~= "table" then
			return
		end
		local sl = vs.data.slots[i]
		if type(sl) ~= "table" or sl.k ~= "e" or (sl.shield or 0) > os.time() or (vs.lockUntil or 0) > os.clock() or (vs.graceUntil or 0) > os.time() then
			return -- Main refusera de toute façon : rien à faire, rien d'usé
		end
		if Config.isNewbie(s.data.played, s.baseLevel, s.data.newbieOff) or Config.isNewbie(vs.data.played, vs.baseLevel, vs.data.newbieOff) then
			return -- protection débutant (même règle que Main) : le vol sera refusé, aucune usure
		end
		local h = deps.holds[player]
		if not h or h.prompt ~= prompt then
			return
		end
		local p = prot(vs)
		local eff = Defense.effects(Config, p, vs.data.sec)
		if eff.hold <= 0 and eff.fail <= 0 then
			return
		end
		vs.protSt = vs.protSt or Defense.newState()
		local now = os.clock()
		if Defense.wearHit(Config, p, vs.data.sec, vs.protSt, player.UserId, now) then
			M.publish(vs)
		end
		local who = eff.named and player.DisplayName or "Quelqu'un"
		local alertOk = now - (vs.protSt.alertAt or -100) > 6
		if Defense.attempt(Config, vs.protSt, player.UserId, eff.fail, M.roll()) then
			deps.holds[player] = { prompt = false, t = now } -- Main ignorera ce déclenchement (invite différente) : la tentative échoue, sans rien prendre
			deps.notify(player, "🛡️ Les protections de " .. owner.DisplayName .. " ont repoussé ta tentative. Réessaie : la prochaine passera.", "refuse")
			if alertOk then
				vs.protSt.alertAt = now
				deps.notify(owner, "🛡️ Tes protections ont repoussé une tentative de vol (" .. who .. ").", "caught")
			end
			return
		end
		h.t = h.t + Defense.serverExtra(Config, eff.hold)
		if eff.alert and alertOk then
			vs.protSt.alertAt = now
			deps.notify(owner, "🛡️ Alarme : " .. who .. " tente de voler un œuf dans ta base !", "caught")
		end
	end
	ProximityPromptService.PromptButtonHoldBegan:Connect(function(prompt, player)
		if prompt:GetAttribute("Kind") ~= "Pad" then
			return
		end
		task.defer(function()
			local ok, err = pcall(M.onHold, prompt, player)
			if not ok then
				logWarn("Protections", tostring(err))
			end
		end)
	end)

	---------------------------------------------------------------- Apparence dans la base
	local function part(folder, props)
		local p = Instance.new("Part")
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		for k, v in pairs(props) do
			p[k] = v
		end
		p.Parent = folder
		return p
	end
	local WOOD, METAL, GOLD = Color3.fromRGB(139, 98, 60), Color3.fromRGB(96, 100, 112), Color3.fromRGB(240, 196, 70)

	local function findSlotMob(s)
		local model = s.plot and s.plot.model
		if not model then
			return nil
		end
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") and string.sub(d.Name, 1, 7) == "SlotMob" then
				return d
			end
		end
		return nil
	end

	local function buildFence(folder, cf, n, halfX, backZ)
		local gap = Config.SECURITY.fenceGap
		local segs = { { -halfX, -26, -gap, -26 }, { gap, -26, halfX, -26 }, { -halfX, -26, -halfX, backZ }, { halfX, -26, halfX, backZ }, { -halfX, backZ, halfX, backZ } }
		for r = 1, n do
			local y = 0.9 + r * 0.9
			for _, g in ipairs(segs) do
				local x1, z1, x2, z2 = g[1], g[2], g[3], g[4]
				local len = math.max(0.5, math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2))
				local along = math.abs(x2 - x1) > math.abs(z2 - z1)
				part(folder, { Name = "ProtFenceRail", Size = along and Vector3.new(len, 0.35, 0.3) or Vector3.new(0.3, 0.35, len), CFrame = cf * CFrame.new((x1 + x2) / 2, y, (z1 + z2) / 2), Color = WOOD, Material = Enum.Material.Wood })
			end
		end
		for _, q in ipairs({ { -halfX, -26 }, { halfX, -26 }, { -halfX, backZ }, { halfX, backZ }, { -gap, -26 }, { gap, -26 } }) do
			part(folder, { Name = "ProtFencePost", Size = Vector3.new(0.6, 1.2 + n * 0.9, 0.6), CFrame = cf * CFrame.new(q[1], (1.2 + n * 0.9) / 2 + 0.5, q[2]), Color = WOOD, Material = Enum.Material.Wood })
		end
	end

	local function buildDoor(folder, cf, n)
		local gx = Config.SECURITY.fenceGap + 0.8
		for _, sx in ipairs({ -1, 1 }) do
			part(folder, { Name = "ProtGatePillar", Size = Vector3.new(1.4, 7, 1.4), CFrame = cf * CFrame.new(sx * gx, 4, -27), Color = n >= 2 and METAL or WOOD, Material = n >= 2 and Enum.Material.Metal or Enum.Material.Wood })
		end
		part(folder, { Name = "ProtGateLintel", Size = Vector3.new(gx * 2 + 1.4, 1, 1.4), CFrame = cf * CFrame.new(0, 7.9, -27), Color = n >= 2 and METAL or WOOD, Material = n >= 2 and Enum.Material.Metal or Enum.Material.Wood })
		if n >= 2 then
			for _, y in ipairs({ 6.6, 7.2 }) do
				part(folder, { Name = "ProtGateBand", Size = Vector3.new(gx * 2 + 1.6, 0.2, 1.5), CFrame = cf * CFrame.new(0, y + 1.3, -27), Color = Color3.fromRGB(60, 62, 70), Material = Enum.Material.Metal })
			end
		end
		if n >= 3 then
			part(folder, { Name = "ProtGateCrest", Size = Vector3.new(3, 1.6, 0.4), CFrame = cf * CFrame.new(0, 9.2, -27.4), Color = GOLD, Material = Enum.Material.Metal })
		end
	end

	local function buildGuard(folder, s, cf, n)
		local mob = findSlotMob(s)
		local rel = mob and cf:PointToObjectSpace(mob.Position) or nil
		local base = rel and cf * CFrame.new(rel.X, rel.Y, rel.Z) or (cf * CFrame.new(-14, 0.5, -20)) -- repère de la base : garde tourné comme la maison
		local y0 = mob and (mob.Size.Y / 2) or 0.5
		part(folder, { Name = "ProtBoothFloor", Size = Vector3.new(4, 0.4, 4), CFrame = base * CFrame.new(0, y0 + 0.2, 0), Color = WOOD, Material = Enum.Material.WoodPlanks })
		for _, q in ipairs({ { -1.8, -1.8 }, { 1.8, -1.8 }, { -1.8, 1.8 }, { 1.8, 1.8 } }) do
			part(folder, { Name = "ProtBoothPost", Size = Vector3.new(0.4, 6, 0.4), CFrame = base * CFrame.new(q[1], y0 + 3.4, q[2]), Color = WOOD, Material = Enum.Material.Wood })
		end
		part(folder, { Name = "ProtBoothRoof", Size = Vector3.new(4.6, 0.5, 4.6), CFrame = base * CFrame.new(0, y0 + 6.6, 0), Color = n >= 2 and Color3.fromRGB(170, 50, 50) or WOOD, Material = Enum.Material.WoodPlanks })
		-- le garde (figure simple, sans collision) devant sa guérite
		part(folder, { Name = "ProtGuardLegs", Size = Vector3.new(1.6, 2, 0.9), CFrame = base * CFrame.new(0, y0 + 1.4, -2.8), Color = Color3.fromRGB(40, 50, 90), Material = Enum.Material.SmoothPlastic })
		part(folder, { Name = "ProtGuardBody", Size = Vector3.new(2.2, 2.4, 1.2), CFrame = base * CFrame.new(0, y0 + 3.6, -2.8), Color = Color3.fromRGB(60, 80, 160), Material = Enum.Material.SmoothPlastic })
		part(folder, { Name = "ProtGuardHead", Shape = Enum.PartType.Ball, Size = Vector3.new(1.5, 1.5, 1.5), CFrame = base * CFrame.new(0, y0 + 5.5, -2.8), Color = Color3.fromRGB(240, 200, 160), Material = Enum.Material.SmoothPlastic })
		part(folder, { Name = "ProtGuardHelmet", Size = Vector3.new(1.8, 0.6, 1.8), CFrame = base * CFrame.new(0, y0 + 6.4, -2.8), Color = n >= 3 and GOLD or Color3.fromRGB(190, 190, 205), Material = Enum.Material.Metal })
		if n >= 3 then
			part(folder, { Name = "ProtBoothLamp", Shape = Enum.PartType.Ball, Size = Vector3.new(0.9, 0.9, 0.9), CFrame = base * CFrame.new(0, y0 + 7.3, 0), Color = Color3.fromRGB(255, 220, 120), Material = Enum.Material.Neon })
		end
		return mob ~= nil
	end

	local function buildSign(folder, s, cf, lv, halfX)
		local post = part(folder, { Name = "ProtSign", Size = Vector3.new(2.6, 3, 0.4), CFrame = cf * CFrame.new(-halfX + 3, 2.2, -29.5), Color = WOOD, Material = Enum.Material.WoodPlanks })
		post:SetAttribute("Owner", s.player.UserId)
		CollectionService:AddTag(post, "ProtSign")
		local lines = {}
		for _, key in ipairs(Defense.ORDER) do
			if lv[key] > 0 then
				lines[#lines + 1] = C.kinds[key].name .. " " .. lv[key]
			end
		end
		local gui = Instance.new("BillboardGui")
		gui.Name = "ProtLabel"
		gui.Size = UDim2.fromOffset(220, 70)
		gui.StudsOffset = Vector3.new(0, 3.2, 0)
		gui.MaxDistance = 70
		gui.AlwaysOnTop = false
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 0.35
		t.BackgroundColor3 = Color3.fromRGB(15, 42, 27)
		t.TextColor3 = Color3.fromRGB(244, 255, 246)
		t.TextScaled = true
		t.Font = Enum.Font.GothamBold
		t.Text = "Protections (" .. Defense.points(lv) .. "/" .. Defense.maxPoints(Config, house(s)) .. ")\n" .. (#lines > 0 and table.concat(lines, " · ") or "aucune : comptoir du marché")
		t.Parent = gui
		local corner = Instance.new("UICorner") -- polish : fond arrondi, marge, taille bornée
		corner.CornerRadius = UDim.new(0, 10)
		corner.Parent = t
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom = UDim.new(0, 6), UDim.new(0, 6), UDim.new(0, 4), UDim.new(0, 4)
		pad.Parent = t
		local cap = Instance.new("UITextSizeConstraint") -- polish : TextScaled borné
		cap.MaxTextSize, cap.MinTextSize = 20, 9
		cap.Parent = t
		gui.Parent = post
	end

	-- Reconstruit l'apparence si les niveaux, la maison ou le modèle ont changé (`force` : toujours). Au plus ~45 Parts par base.
	function M.refresh(s, force)
		M.publish(s)
		if not (s.plot and s.plot.model and s.plot.cf) or s.leaving then
			return
		end
		local lv = Defense.levels(Config, prot(s), s.data.sec)
		local hl = house(s)
		local sig = table.concat({ lv.fence, lv.door, lv.guard, lv.alarm, lv.camera, lv.laser, lv.efence, hl }, ",")
		local b = built[s.player]
		local stale = b and b.guard and not b.mob and os.clock() - (b.at or 0) > 5 -- modèle de maison arrivé après coup : chercher le repère SlotMob
		if b and b.folder.Parent and b.sig == sig and not force and not stale then
			return
		end
		if b then
			pcall(function()
				b.folder:Destroy()
			end)
		end
		local folder = Instance.new("Folder")
		folder.Name = "Protections"
		local halfX, backZ = Config.baseExtent(hl)
		local cf = s.plot.cf
		if lv.fence > 0 then
			buildFence(folder, cf, lv.fence, halfX + 1.5, backZ + 1.5)
		end
		if lv.door > 0 then
			buildDoor(folder, cf, lv.door)
		end
		local mob = false
		if lv.guard > 0 then
			mob = buildGuard(folder, s, cf, lv.guard)
		end
		buildSign(folder, s, cf, lv, halfX)
		folder.Parent = s.plot.model
		built[s.player] = { folder = folder, sig = sig, guard = lv.guard > 0, mob = mob, at = os.clock() }
	end

	function M.clear(player)
		local b = built[player]
		built[player] = nil
		if b then
			pcall(function()
				b.folder:Destroy()
			end)
		end
	end
	Players.PlayerRemoving:Connect(M.clear)

	-- Temps de maintien affiché par le client sur les invites « Voler l'œuf » d'une base protégée (attribut ProtHold) ; le serveur exige déjà le temps ajouté.
	function M.tagPrompts()
		local extra = {}
		for _, s in pairs(deps.sessions) do
			if type(s.data) == "table" and s.player then
				extra[s.player.UserId] = Defense.effects(Config, prot(s), s.data.sec).hold
			end
		end
		for _, pr in ipairs(CollectionService:GetTagged("StealPrompt")) do
			if pr:GetAttribute("Kind") == "Pad" then
				local e = extra[pr:GetAttribute("Owner") or 0] or 0
				if pr:GetAttribute("ProtHold") ~= e then
					pr:SetAttribute("ProtHold", e) -- le client ajoute e à SON temps de base (HoldDuration non touché ici : jamais ajouté deux fois)
				end
			end
		end
	end

	-- invite recréée (éclosion, vol, accélération...) : attribut posé tout de suite, sans attendre la boucle d'une seconde
	pcall(function()
		CollectionService:GetInstanceAddedSignal("StealPrompt"):Connect(function(pr)
			if pr:GetAttribute("Kind") == "Pad" then
				local owner = Players:GetPlayerByUserId(pr:GetAttribute("Owner") or 0)
				local s = owner and deps.sessions[owner]
				pr:SetAttribute("ProtHold", (s and type(s.data) == "table") and Defense.effects(Config, prot(s), s.data.sec).hold or 0)
			end
		end)
	end)
	task.spawn(function()
		while true do
			task.wait(1)
			for _, s in pairs(deps.sessions) do
				if type(s.data) == "table" and s.player and s.player.Parent then
					local ok, err = pcall(M.refresh, s, false)
					if not ok then
						logWarn("Protections", tostring(err))
					end
				end
			end
			pcall(M.tagPrompts)
		end
	end)

	Protections.instance = M -- tests de bout en bout : accès à l'instance (jamais exposé aux clients)
	return M
end

return Protections
