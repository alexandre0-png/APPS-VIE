-- ModuleScript : ServerScriptService/HubShop (serveur seulement)
-- Lot « modèles texturés », ÉTAPE 3 : boutique d'œufs de la halle (egg_shop + présentoirs egg_display par rareté + panneaux price_sign + caisses
-- egg_crate) et 3 étals de la place (stall_E65050, stall_5AAAF0, stall_FFBE3C). Les modèles REMPLACENT la planche `EggCounter` et les étals
-- procéduraux de Scenery (détruits seulement quand le modèle est posé : sans modèle, le procédural reste). Le tapis central et la boule de cristal
-- ne sont pas touchés. Un ProximityPrompt sur la boutique ouvre l'onglet Œufs (même chemin que les vendeurs : SellerPrompt « eggs », validé par
-- Sellers.handle + distance mesurée par le serveur, HubShop.near).
-- Repères : Nord = -Z ; le « devant » d'un modèle = côté de sa pièce `Planche` (mesuré, quelle que soit l'orientation livrée).
local HubShop = {}

HubShop.GROUND_Y = 0.52 -- dessus du dallage de la place
HubShop.MODEL_SHOP = "EggShop"
HubShop.RANGE = 16 -- studs au centre de la boutique : portée de contrôle serveur du prompt
HubShop.STALL_LABELS = { "⬆️ Améliorations", "🐾 Pets / vente", "💎 Boutique" } -- mêmes libellés que les étals procéduraux (Scenery.plaza)
HubShop.STALL_KEYS = { "stall_E65050", "stall_5AAAF0", "stall_FFBE3C" } -- couleurs d'auvent des étals procéduraux, dans le même ordre
HubShop.DISPLAY_TIERS = { 1, 2, 3, 4, 5 } -- raretés exposées (achetables en pièces dans la boutique)
HubShop.MAX_PARTS = { egg_shop = 90, egg_display = 14, price_sign = 8, egg_crate = 12, stall = 70 } -- plafonds de Parts au chargement (BLENDER_REQUESTS B4/B5)

-- Taille attendue de chaque modèle (audit/A5_MODELES_MARCHE.md B4/B5) : `span` = plus grande arête horizontale, `height` = hauteur. Avant l'audit
-- « modèles mal dimensionnés », put() posait le FBX à sa taille NATIVE : livré en centimètres (100 fois trop grand, comme le kiosque et les étals
-- vendeurs du même envoi), la boutique devenait un mur géant (planche 30 x 5 -> 3000 x 500) et une dalle unie (texture étirée 100 fois : sans détail).
-- RETOURS STUDIO 4 (« enlève les trucs d'œufs gratuits, sans défenseur ») : les 2 caisses d'œufs posées aux côtés de la boutique sont du décor pur
-- (aucune invite, aucun gardien, rien à prendre) et se lisaient comme des œufs libres : retirées. Remettre true pour les reposer.
HubShop.EGG_CRATES = false
HubShop.SIZE = { egg_shop = { span = 12 }, egg_display = { height = 3.2 }, price_sign = { height = 3 }, egg_crate = { span = 2.5 }, stall = { span = 10 } }
HubShop.SIZE_TOLERANCE = 0.25 -- à +-25 % de la taille attendue : rendu livré conservé tel quel
HubShop.SIZE_RATIO = 200 -- au-delà de 200 fois (ou en deçà de 1/200) : dimensions absurdes, modèle refusé (le procédural reste)
HubShop.MAX_DIM_K = 3 -- après mise à l'échelle, aucune arête au-dessus de 3 fois la taille attendue (plan de sol oublié dans le FBX...)

-- Facteur d'échelle RELATIF d'un modèle mesuré (sx, sy, sz) pour la spécification `spec` ({ span } ou { height }) : 1 dans la tolérance, nil si
-- absurde (mesure illisible, rapport > SIZE_RATIO, ou arête > MAX_DIM_K x la taille attendue une fois remis à l'échelle). Pur, testé.
function HubShop.scaleFor(sx, sy, sz, spec)
	local function ok(v)
		return type(v) == "number" and v == v and v > -math.huge and v < math.huge
	end
	if type(spec) ~= "table" or not (ok(sx) and ok(sy) and ok(sz)) then
		return nil
	end
	local target = spec.span or spec.height
	local measured = spec.span and math.max(sx, sz) or sy
	if not ok(target) or target <= 0 or measured < 0.01 then
		return nil
	end
	local f = 1
	if math.abs(measured - target) > HubShop.SIZE_TOLERANCE * target then
		if measured > target * HubShop.SIZE_RATIO or measured < target / HubShop.SIZE_RATIO then
			return nil
		end
		f = target / measured
	end
	if math.max(sx, sy, sz) * f > HubShop.MAX_DIM_K * target then
		return nil
	end
	return f
end

-- Angle (radians) sans math.atan2 : même convention que KioskData.angle.
local function angle(x, z)
	if x == 0 then
		if z > 0 then
			return math.pi / 2
		elseif z < 0 then
			return -math.pi / 2
		end
		return 0
	end
	local a = math.atan(z / x)
	if x < 0 then
		if z >= 0 then
			return a + math.pi
		end
		return a - math.pi
	end
	return a
end

-- Rotation autour de Y (CFrame.Angles(0, theta, 0)) qui amène le vecteur local (lx, lz) sur (ux, uz). Pur (voir KioskData.yawFor).
function HubShop.yawFor(lx, lz, ux, uz)
	if type(lx) ~= "number" or type(lz) ~= "number" or type(ux) ~= "number" or type(uz) ~= "number" then
		return 0
	end
	if math.sqrt(lx * lx + lz * lz) < 1e-6 or math.sqrt(ux * ux + uz * uz) < 1e-6 then
		return 0
	end
	return angle(lx, lz) - angle(ux, uz)
end

-- Position monde d'un point local (lx, lz) d'un repère de centre (cx, cz) tourné de theta.
function HubShop.toWorld(cx, cz, theta, lx, lz)
	local c, s = math.cos(theta), math.sin(theta)
	return cx + lx * c + lz * s, cz - lx * s + lz * c
end

-- Face d'une pièce plate qui regarde la direction monde (ox, oz) : r = vecteur droit (RightVector) et l = regard (LookVector) en XZ.
-- Retourne "Front" (regard), "Back", "Right" ou "Left". Pur, testé.
function HubShop.faceToward(rx, rz, lx, lz, ox, oz)
	if type(rx) ~= "number" or type(lx) ~= "number" or type(ox) ~= "number" or type(oz) ~= "number" then
		return "Front"
	end
	local best, bestDot = "Front", -math.huge
	for _, c in ipairs({ { "Front", lx, lz }, { "Back", -lx, -lz }, { "Right", rx, rz }, { "Left", -rx, -rz } }) do
		local d = c[2] * ox + c[3] * oz
		if d > bestDot + 1e-9 then
			best, bestDot = c[1], d
		end
	end
	return best
end

-- Disposition PURE (testée) : boutique dans la halle, tournée vers le centre de la place ; présentoirs en arc devant elle ; panneaux de prix devant
-- chaque présentoir ; 2 caisses sur les côtés ; étals aux positions de Config.Map2.stalls, tournés vers le centre de la place.
function HubShop.layout(Config)
	local M2 = Config.Map2
	local hl, pl = M2.hall, M2.market or M2.plaza -- REFONTE V3 : la halle est au fond du marché, la boutique regarde le centre du marché
	local out = { displays = {}, signs = {}, crates = {}, stalls = {} }
	local dx, dz = pl.x - hl.x, pl.z - hl.z
	local len = math.sqrt(dx * dx + dz * dz)
	if len < 1e-6 then
		dx, dz, len = 1, 0, 1
	end
	local fx, fz = dx / len, dz / len -- direction « devant » de la boutique (vers la place)
	local sx, sz = -fz, fx -- direction latérale
	local back = math.max(0, math.min(6, hl.r - 7.5)) -- REFONTE V3 : halle réduite (rayon 13) : la boutique (rayon 6,5) recule moins pour rester sous la halle
	local cx, cz = hl.x - fx * back, hl.z - fz * back -- fond de la halle : le devant reste dégagé
	out.shop = { x = cx, z = cz, fx = fx, fz = fz }
	local tiers = HubShop.DISPLAY_TIERS
	local n = #tiers
	for i, t in ipairs(tiers) do
		local u = (i - (n + 1) / 2) * 3.2 -- 3,2 studs entre deux présentoirs
		local bow = 6.5 - math.abs(u) * 0.12 -- léger arc
		local x, z = cx + fx * bow + sx * u, cz + fz * bow + sz * u
		out.displays[i] = { tier = t, x = x, z = z }
		out.signs[i] = { tier = t, x = x + fx * 1.9, z = z + fz * 1.9 }
	end
	for i, side in ipairs(HubShop.EGG_CRATES and { -1, 1 } or {}) do
		local lat = math.min(8.2, hl.r * 0.8)
		out.crates[i] = { x = cx + fx * 2.5 + sx * side * lat, z = cz + fz * 2.5 + sz * side * lat }
	end
	for k, st in ipairs(M2.stalls or {}) do
		local ex, ez = pl.x - st.x, pl.z - st.z
		local el = math.sqrt(ex * ex + ez * ez)
		if el < 1e-6 then
			ex, ez, el = 0, -1, 1
		end
		out.stalls[k] = { key = HubShop.STALL_KEYS[k], label = HubShop.STALL_LABELS[k], x = st.x, z = st.z, fx = ex / el, fz = ez / el }
	end
	return out
end

-- Pire cas de Parts posées (plafonds) : comparé au budget Config.Assets.hubShopBudgetParts par les tests.
function HubShop.worstParts(Config)
	local L = HubShop.layout(Config)
	local M = HubShop.MAX_PARTS
	return M.egg_shop + #L.displays * (M.egg_display + M.price_sign) + #L.crates * M.egg_crate + #L.stalls * M.stall
end

-- Le joueur (position x, z) est-il à portée de la boutique posée ? (contrôle serveur du prompt)
function HubShop.near(info, x, z)
	if type(info) ~= "table" or type(info.shop) ~= "table" or type(x) ~= "number" or type(z) ~= "number" then
		return false
	end
	return math.sqrt((x - info.shop.x) ^ 2 + (z - info.shop.z) ^ 2) <= HubShop.RANGE
end

---------------------------------------------------------------- pose (Roblox)
local function baseName(name)
	if type(name) ~= "string" then
		return ""
	end
	local n = name:gsub("%.%d+$", "")
	n = n:gsub("__%x%x%x%x%x%x__[%a][%w_]*$", "")
	n = n:gsub("__%x%x%x%x%x%x$", "")
	return n
end

local function firstNamed(model, base)
	local found = nil
	pcall(function()
		for _, d in ipairs(model:GetDescendants()) do
			if found == nil and d:IsA("BasePart") and baseName(d.Name) == base then
				found = d
			end
		end
	end)
	return found
end

-- Pose un modèle : bas de la boîte au sol, centre en (x, z), pièce `front` (ou la boîte) tournée vers (fx, fz). Retourne (Parts posées) ou nil ;
-- un modèle trop lourd ou illisible est détruit. Ancré, collision seulement pour les pièces de comptoir/caisse (pas pour les détails).
local SOLID = { Comptoir = true, ComptoirDessus = true, Caisse = true, Etagere = true, Poteau = true, Support = true, Lambris = true }
local function put(model, x, z, fx, fz, maxParts, parent, name, front, spec)
	local count = 0
	local ok = pcall(function()
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				count = count + 1
			end
		end
		if count < 1 or count > maxParts then
			error("Parts hors plafond (" .. count .. ")")
		end
		-- taille vérifiée (audit modèles) : remise à l'échelle RELATIVE d'un FBX livré trop grand ou trop petit, puis remesure
		local e = model:GetExtentsSize()
		local f = HubShop.scaleFor(e.X, e.Y, e.Z, spec)
		if f == nil then
			error("dimensions absurdes")
		end
		if f ~= 1 then
			model:ScaleTo(model:GetScale() * f)
			local e2 = model:GetExtentsSize()
			if HubShop.scaleFor(e2.X, e2.Y, e2.Z, spec) ~= 1 then
				error("dimensions hors tolérance après mise à l'échelle")
			end
		end
		local pv = model:GetPivot()
		local lx, lz = 0, -1
		local fp = front and firstNamed(model, front)
		if fp then
			local rel = pv:PointToObjectSpace(fp.Position)
			if math.sqrt(rel.X * rel.X + rel.Z * rel.Z) > 0.05 then
				lx, lz = rel.X, rel.Z
			end
		end
		local theta = HubShop.yawFor(lx, lz, fx, fz)
		model:PivotTo(CFrame.new(x, HubShop.GROUND_Y, z) * CFrame.Angles(0, theta, 0))
		local bbox, size = model:GetBoundingBox()
		local lift = HubShop.GROUND_Y - (bbox.Position.Y - size.Y / 2) -- pivot hors du sol : le bas de la boîte est ramené au dallage
		if math.abs(lift) > 0.01 then
			model:PivotTo(model:GetPivot() + Vector3.new(0, lift, 0))
		end
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = SOLID[baseName(d.Name)] == true
				d.CanTouch = false
			end
		end
		model.Name = name
		model.Parent = parent
	end)
	if not ok then
		pcall(function()
			model:Destroy()
		end)
		return nil
	end
	return count
end

-- Texte sur la pièce `Planche` (SurfaceGui sur la face qui regarde (fx, fz)).
local function planche(model, text, fx, fz, color)
	local p = firstNamed(model, "Planche")
	if not p then
		return false
	end
	local ok = pcall(function()
		local cf = p.CFrame
		local face = HubShop.faceToward(cf.RightVector.X, cf.RightVector.Z, cf.LookVector.X, cf.LookVector.Z, fx, fz)
		local gui = Instance.new("SurfaceGui")
		gui.Name = "PlancheGui"
		gui.Face = Enum.NormalId[face]
		gui.LightInfluence = 0
		gui.PixelsPerStud = 40
		gui.Parent = p
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(1, 1)
		t.BackgroundTransparency = 1
		t.Text = text
		t.TextScaled = true
		t.Font = Enum.Font.GothamBold
		t.TextColor3 = color or Color3.fromRGB(255, 240, 200)
		t.TextStrokeTransparency = 0.4
		t.Parent = gui
		local pad = Instance.new("UIPadding") -- polish : marge et taille bornée (le texte touchait le bord de la planche)
		pad.PaddingLeft, pad.PaddingRight = UDim.new(0.05, 0), UDim.new(0.05, 0)
		pad.Parent = t
		local cap = Instance.new("UITextSizeConstraint") -- polish : TextScaled borné
		cap.MaxTextSize, cap.MinTextSize = 44, 10
		cap.Parent = t
	end)
	return ok
end

-- Construit la boutique et les étals dans `world` (dossier World). deps.clone(key) -> modèle cloné ou nil (Assets.cloneModel("hub", key)).
-- Retourne info = { shop = { x, z } | nil, parts, placed = { clé = n }, replaced = { EggCounter = bool, stalls = n }, prompt }. Ne lève jamais d'erreur.
function HubShop.build(world, Config, deps)
	local info = { parts = 0, placed = {}, replaced = { EggCounter = false, stalls = 0 } }
	if not world or type(deps) ~= "table" or type(deps.clone) ~= "function" then
		return info
	end
	pcall(function()
		local old = world:FindFirstChild("HubShop")
		if old then
			old:Destroy()
		end
	end)
	local folder = Instance.new("Folder")
	folder.Name = "HubShop"
	folder.Parent = world
	local L = HubShop.layout(Config)
	local budget = (Config.Assets and Config.Assets.hubShopBudgetParts) or HubShop.worstParts(Config)
	local function place(key, x, z, fx, fz, maxParts, name, front)
		local m = deps.clone(key)
		if not m then
			return nil
		end
		local c = put(m, x, z, fx, fz, maxParts, folder, name, front, HubShop.SIZE[key] or (key:sub(1, 6) == "stall_" and HubShop.SIZE.stall) or nil)
		if c and info.parts + c > budget then
			pcall(function()
				m:Destroy()
			end)
			return nil
		end
		if c then
			info.parts = info.parts + c
			info.placed[key] = (info.placed[key] or 0) + 1
			return m
		end
		return nil
	end
	-- boutique d'œufs : remplace la planche EggCounter (et son panneau) quand le modèle est posé
	local s = L.shop
	local shop = place("egg_shop", s.x, s.z, s.fx, s.fz, HubShop.MAX_PARTS.egg_shop, HubShop.MODEL_SHOP, "Planche")
	if shop then
		info.shop = { x = s.x, z = s.z }
		planche(shop, "🥚 Boutique d'œufs", s.fx, s.fz, Color3.fromRGB(255, 220, 140))
		pcall(function()
			local target = firstNamed(shop, "Planche") or firstNamed(shop, "Comptoir") or shop:FindFirstChildWhichIsA("BasePart", true)
			local pr = Instance.new("ProximityPrompt")
			pr.Name = "EggShopPrompt"
			pr.ActionText = "Acheter des œufs"
			pr.ObjectText = "Boutique d'œufs"
			pr.HoldDuration = 0.2
			pr.MaxActivationDistance = 12
			pr.RequiresLineOfSight = false
			pr:SetAttribute("SellerAction", "eggs")
			pr:SetAttribute("EggShop", true)
			pr.Parent = target
			game:GetService("CollectionService"):AddTag(pr, "SellerPrompt")
			info.prompt = pr
		end)
		for _, d in ipairs(world:GetDescendants()) do
			if d:IsA("BasePart") and d.Name == "EggCounter" then
				pcall(function()
					d:Destroy()
				end)
				info.replaced.EggCounter = true
			end
		end
		-- présentoirs par rareté (œuf teinté), panneaux de prix, caisses
		for i, dp in ipairs(L.displays) do
			local m = place("egg_display", dp.x, dp.z, s.fx, s.fz, HubShop.MAX_PARTS.egg_display, "EggDisplay" .. dp.tier, nil)
			if m then
				local tier = Config.TIERS[dp.tier]
				pcall(function()
					for _, d in ipairs(m:GetDescendants()) do
						if d:IsA("BasePart") and baseName(d.Name) == "Oeuf" and tier then
							d.Color = tier.color
							d.Material = Enum.Material.SmoothPlastic
						end
					end
					m:SetAttribute("Tier", dp.tier)
				end)
			end
			local sg = L.signs[i]
			local sm = place("price_sign", sg.x, sg.z, s.fx, s.fz, HubShop.MAX_PARTS.price_sign, "PriceSign" .. dp.tier, "Planche")
			if sm then
				local price = Config.EGG_PRICE and Config.EGG_PRICE[dp.tier]
				local fmt = type(Config.fmt) == "function" and Config.fmt or tostring
				local tier = Config.TIERS[dp.tier]
				planche(sm, (tier and tier.name or "?") .. "\n🪙 " .. (type(price) == "number" and fmt(price) or "?"), s.fx, s.fz, tier and tier.color or nil)
			end
		end
		for i, c in ipairs(L.crates) do
			place("egg_crate", c.x, c.z, s.fx, s.fz, HubShop.MAX_PARTS.egg_crate, "EggCrate" .. i, nil)
		end
	end
	-- étals : chaque modèle posé remplace l'étal procédural voisin (comptoir, poteaux, auvent et son panneau)
	for k, st in ipairs(L.stalls) do
		local m = st.key and place(st.key, st.x, st.z, st.fx, st.fz, HubShop.MAX_PARTS.stall, "Stall" .. k, "Planche")
		if m then
			planche(m, st.label or "", st.fx, st.fz, nil)
			for _, d in ipairs(world:GetDescendants()) do
				if d:IsA("BasePart") and (d.Name == "StallCounter" or d.Name == "StallPost" or d.Name == "StallAwning") and d.Parent ~= nil and not d:IsDescendantOf(folder) then
					local p = d.Position
					if math.sqrt((p.X - st.x) ^ 2 + (p.Z - st.z) ^ 2) < 7.5 then
						pcall(function()
							d:Destroy()
						end)
					end
				end
			end
			info.replaced.stalls = info.replaced.stalls + 1
		end
	end
	return info
end

return HubShop
