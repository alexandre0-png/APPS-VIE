-- ZooHerd : plan PUR des animaux d'un enclos du zoo (retours 2 zoo : « tous les animaux et variantes dans le meme enclos :
-- [enclos 1] Buffle, Buffle dore ; [enclos 2] Zebre savane, Zebre retro »). Un enclos par ESPECE, une instance de chaque
-- variante POSSEDEE (Variants.herdOrder : base, puis rarete croissante), au plus MaxPerPen. Aucun service Roblox (tests
-- Lune : tests/zoovariantes.luau) ; BoatFactory pose les modeles, HubZoo les promene (HubScene.wanderStep).
--
-- Geometrie : la zone du CORPS (rectangle { cx, cz, hx, hz }, repere de la parcelle, deja dans la cloture) est decoupee en
-- cellules (grille la plus carree possible) ; chaque animal reste dans SA cellule, rayon r * echelle compris, avec une
-- demi-marge MinGap / 2 au bord : deux animaux restent toujours a au moins MinGap l'un de l'autre, sans chevauchement.
-- Si les cellules sont trop petites, les animaux sont reduits (au plus jusqu'a MinScale) ; en dessous, moins d'animaux
-- sont montres (le panneau affiche « +k »). Une cellule trop petite pour marcher => animal immobile (HubScene.StillHalf).
local Strings = (function()
	if script and script.Parent then
		return require(script.Parent:WaitForChild("Strings"))
	end
	return require("./Strings")
end)()
local ZooHerd = {}

ZooHerd.MaxPerPen = 6 -- animaux affiches au plus par enclos (les autres variantes possedees : « +k » sur le panneau)
ZooHerd.MinScale = 0.7 -- reduction maximale d'un animal (T8 : jamais sous 70 %, avant 50 % ; enclos agrandis)
ZooHerd.MinGap = 0.5 -- studs : distance minimale entre deux animaux (et demi-marge au bord de la cellule)
-- Pieces d'animaux de toute la scene du zoo : 24 enclos x 80 (AssetGauge Animal.MaxParts) = le pire cas d'AVANT (un animal
-- par enclos) ; les animaux en plus ne le depassent jamais (repartition tour par tour, le premier animal d'abord).
ZooHerd.AnimalPartBudget = 1920
ZooHerd.RigMax = 12 -- animaux du zoo articules (AnimalRig) au plus, les plus proches de la camera ; AnimLod.MaxActive = 20
ZooHerd.LabelMaxDistance = 90 -- studs : etiquette de variante visible de pres seulement (discrete)

local function finite(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

-- Grille pour k animaux dans un rectangle w x d : colonnes et rangees maximisant le plus petit cote de cellule.
function ZooHerd.grid(k: number, w: number, d: number): (number, number)
	local n = math.max(math.floor(finite(k, 1)), 1)
	local W, D = math.max(finite(w, 0), 0), math.max(finite(d, 0), 0)
	local bestC, bestR, best = 1, n, -1
	for cols = 1, n do
		local rows = math.ceil(n / cols)
		local cell = math.min(W / cols, D / rows)
		if cell > best + 1e-9 then
			bestC, bestR, best = cols, rows, cell
		end
	end
	return bestC, bestR
end

-- Plan de k animaux de rayon `radius` (rayon au sol a l'echelle 1, pivot compris) dans la zone du corps `region`.
-- Retour : { K, Scale, Fits, Cells = { { x, z, hx, hz, w, d } } } ; x, z = centre de la cellule (repere de la parcelle),
-- hx, hz = demi-rectangle de promenade du CENTRE de l'animal (>= 0). La rangee 1 est du cote camera (+Z).
function ZooHerd.layout(k: number, radius: number, region: any, minScale: number?)
	local n = math.max(math.floor(finite(k, 1)), 1)
	local r = math.max(finite(radius, 0), 0)
	local reg = type(region) == "table" and region or {}
	local cx, cz = finite(reg.cx, 0), finite(reg.cz, 0)
	local W, D = 2 * math.max(finite(reg.hx, 0), 0), 2 * math.max(finite(reg.hz, 0), 0)
	local cols, rows = ZooHerd.grid(n, W, D)
	local cellMin = math.min(W / cols, D / rows)
	local scale = 1
	if r > 0 then
		scale = math.min(1, (cellMin - ZooHerd.MinGap) / (2 * r))
	end
	local floor = finite(minScale, ZooHerd.MinScale)
	local out = { K = n, Scale = math.max(scale, 0), Fits = scale >= floor - 1e-9, Cells = {} }
	local rr = r * out.Scale + ZooHerd.MinGap / 2
	local dRow = D / rows
	local placed = 0
	for row = 1, rows do
		local inRow = math.min(cols, n - placed)
		local wCell = W / inRow
		local z = cz + D / 2 - dRow * (row - 0.5)
		for c = 1, inRow do
			local x = cx - W / 2 + wCell * (c - 0.5)
			table.insert(out.Cells, {
				x = x,
				z = z,
				w = wCell,
				d = dRow,
				hx = math.max(wCell / 2 - rr, 0),
				hz = math.max(dRow / 2 - rr, 0),
			})
		end
		placed += inRow
	end
	return out
end

-- Plus grand nombre d'animaux (<= want) qui tient dans la zone a l'echelle minimale ; 1 au moins (le premier animal
-- garde toujours sa place, comme avant). Retour : k, layout.
function ZooHerd.fit(want: number, radius: number, region: any, minScale: number?)
	local n = math.clamp(math.floor(finite(want, 1)), 1, ZooHerd.MaxPerPen)
	for k = n, 2, -1 do
		local plan = ZooHerd.layout(k, radius, region, minScale)
		if plan.Fits then
			return k, plan
		end
	end
	return 1, ZooHerd.layout(1, radius, region, minScale)
end

-- Repartition du budget de pieces : pens = { { Want = animaux voulus (>= 1 si capture), Cost = pieces d'un animal } }.
-- Chaque enclos garde d'abord son premier animal, puis on ajoute un animal par enclos et par tour tant que le budget tient.
-- Retour : liste des nombres retenus (meme ordre), pieces utilisees.
function ZooHerd.allocate(pens: any, budget: number?)
	local cap = finite(budget, ZooHerd.AnimalPartBudget)
	local list = type(pens) == "table" and pens or {}
	local counts, used = {}, 0
	for i, p in ipairs(list) do
		local want = math.max(math.floor(finite(p.Want, 0)), 0)
		counts[i] = math.min(want, 1)
		used += counts[i] * math.max(finite(p.Cost, 0), 0)
	end
	local grew = true
	while grew do
		grew = false
		for i, p in ipairs(list) do
			local want = math.max(math.floor(finite(p.Want, 0)), 0)
			local cost = math.max(finite(p.Cost, 0), 0)
			if counts[i] < want and used + cost <= cap then
				counts[i] += 1
				used += cost
				grew = true
			end
		end
	end
	return counts, used
end

-- Animaux a articuler : indices des `max` points les plus proches (plan XZ) du point camera { x, z } ; egalite = ordre.
function ZooHerd.rigPick(points: any, cam: any, max: number?): { [number]: boolean }
	local list = type(points) == "table" and points or {}
	local c = type(cam) == "table" and cam or {}
	local camX, camZ = finite(c.x, 0), finite(c.z, 0)
	local order = {}
	for i, p in ipairs(list) do
		local dx, dz = finite(p.x, 0) - camX, finite(p.z, 0) - camZ
		table.insert(order, { i = i, d = dx * dx + dz * dz })
	end
	table.sort(order, function(a, b)
		if a.d == b.d then
			return a.i < b.i
		end
		return a.d < b.d
	end)
	local out = {}
	local m = math.max(math.floor(finite(max, ZooHerd.RigMax)), 0)
	for rank, e in ipairs(order) do
		if rank > m then
			break
		end
		out[e.i] = true
	end
	return out
end

-- Point camera du zoo (repere de la coque), recul ~ span : sert a choisir les animaux articules (les plus proches de la
-- camera). Angle du bateau (IMPL-ANGLE-BATEAU) : camera de trois-quarts du cote +X +Z, cap = HubCamera.Profile.Desktop.Yaw
-- (le serveur ne connait pas l'ecran du joueur : le cap paysage / PC, le plus courant ; verifie par tests/angleBateau).
ZooHerd.CameraYawDeg = 0 -- retour v122 : camera de base, de face (cote poupe +Z)
function ZooHerd.cameraPoint(frame: any)
	local f = type(frame) == "table" and frame or {}
	local a, span = math.rad(ZooHerd.CameraYawDeg), finite(f.span, 0)
	return { x = finite(f.cx, 0) + math.sin(a) * span, z = finite(f.cz, 0) + math.cos(a) * span }
end

-- Texte du panneau d'un enclos capture : nom de l'espece + niveau, puis « variantes n/m » et « +k » si des variantes
-- possedees ne sont pas montrees.
function ZooHerd.signText(speciesName: string, levelLabel: string, owned: number, total: number, hidden: number): string
	local line = Strings.upper(speciesName) .. " · " .. tostring(levelLabel)
	local n = math.max(math.floor(finite(owned, 0)), 0)
	local m = math.max(math.floor(finite(total, 0)), 0)
	if m <= 0 then
		return line
	end
	local second = "variantes " .. n .. "/" .. m
	local k = math.max(math.floor(finite(hidden, 0)), 0)
	if k > 0 then
		second ..= "  +" .. k
	end
	return line .. "\n" .. second
end

return ZooHerd
