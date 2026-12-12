-- AssetGauge : garde-fou UNIQUE des modeles importes (audit final E, §4). Logique PURE et testable sous Lune : les
-- instances sont lues par « duck typing » (GetDescendants, Size, CFrame:GetComponents, ScaleTo, GetScale, WorldPivot),
-- CFrame / Enum / warn / print sont injectes (deps). Utilise par AssetLoader.guard (serveur) et SceneryClient (client).
-- Etapes de guard : 1. pivot normalise au CENTRE-BAS de la boite englobante (WorldPivot), oriente pour que l'avant du
-- modele soit -Z (attribut FrontAxis, sinon table FrontAxis par id, sinon -Z) ; 2. mise a l'echelle RELATIVE
-- (ScaleTo(GetScale() * f)) vers la cible de la famille, plafonnee par la longueur max ; 3. nouvelle mesure (boite, plus
-- grande piece, nombre de pieces) et decision ; 4. physique par famille ; 5. streaming Atomic des modeles articules ;
-- 6. refus : UN seul warn par id, l'appelant garde sa forme procedurale ; 7. diagnostic : une ligne « [AssetGauge] »
-- (drapeau Launch DIAGNOSTICS) avec la taille, le facteur et le decalage du pivot d'origine (valeurs a relever en Studio).
-- NON VERIFIE en Studio : pivot et orientation reels des FBX (seulement des faux modeles dans les tests).
local HubScene
if script and script.Parent then
	HubScene = require(script.Parent:WaitForChild("HubScene"))
else
	HubScene = require("./HubScene")
end

local AssetGauge = {}

-- Measure : "Y" (hauteur), "XZ" (plus grande dimension horizontale), "Max" (plus grande dimension).
-- MinTarget : cible minimale (Animal : 2,8 studs, au-dessus des obstacles sautables de 2,5).
-- MaxLen : plus grande dimension horizontale apres mise a l'echelle (le facteur est reduit pour la respecter).
-- Physics : "creature" (fantome, une seule piece requetable pour le ciblage) ou "ghost" (aucune collision/requete/contact).
AssetGauge.Families = {
	Animal = {
		Measure = "Y",
		MinTarget = 2.8,
		MinY = 1.5,
		MaxY = 10,
		MaxLen = 11.5,
		MaxParts = 80,
		Physics = "creature",
		Atomic = true,
	},
	Boss = { Measure = "Y", MinY = 4, MaxY = 14, MaxLen = 16, MaxParts = 120, Physics = "creature", Atomic = true },
	Decor = { Measure = "Y", MinY = 0.2, MaxY = 40, MaxLen = 40, MaxParts = 8, Physics = "ghost" },
	Structure = { Measure = "XZ", MinY = 0.2, MaxY = 200, MaxParts = 2000, Physics = "ghost" }, -- canon, enclos, bateau
	Visitor = { Measure = "Y", Target = 5, MinY = 3, MaxY = 8, MaxLen = 7, MaxParts = 40, Physics = "ghost" },
	Icon = { Measure = "Max", Target = 4, MinY = 0.1, MaxY = 8, MaxLen = 8, MaxParts = 60, Physics = "ghost" },
}
AssetGauge.GiantK = 1.5 -- une seule piece plus grande que GiantK x l'emprise autorisee => refus (« Plateforme » du canon)
AssetGauge.BossMaxHeight = 14
-- Lacet du boss : les modeles regardent -Z (sens de course) ; le boss se tient DEVANT le cavalier (z plus petit) et doit
-- le regarder, donc vers +Z : demi-tour (audit final E4 : il chargeait a reculons).
AssetGauge.FACE_PLAYER_YAW = math.pi

-- Hauteur visee d'un boss : config.Height bornee a [6, BossMaxHeight].
function AssetGauge.bossTarget(height: any): number
	local h = (type(height) == "number" and height == height) and height or 9
	return math.clamp(h, 6, AssetGauge.BossMaxHeight)
end

-- Axe AVANT connu des modeles (repere du modele importe). Vide par defaut : convention du jeu = -Z (AnimPivots,
-- ModelFactory). A remplir par id d'asset ([id] = "+Z") quand les lignes [AssetGauge] relevees en Studio le montrent.
AssetGauge.FrontAxis = {}
local YAW = { ["-Z"] = 0, ["+Z"] = math.pi, ["+X"] = -math.pi / 2, ["-X"] = math.pi / 2 }

local function finite(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function AssetGauge.family(name: string)
	return AssetGauge.Families[name]
end

-- Lacet a appliquer au pivot pour que l'avant du modele soit -Z. axis : "-Z" | "+Z" | "+X" | "-X" (inconnu => 0).
function AssetGauge.frontYaw(axis: any): number
	return YAW[axis] or 0
end

function AssetGauge.axisFor(id: any, attribute: any): string
	if YAW[attribute] then
		return attribute
	end
	local known = id ~= nil and AssetGauge.FrontAxis[id]
	return YAW[known] and known or "-Z"
end

-- Plus grande dimension mesuree selon la famille.
function AssetGauge.measure(fam, size): number
	if fam.Measure == "XZ" then
		return math.max(size.X, size.Z)
	elseif fam.Measure == "Max" then
		return math.max(size.X, size.Y, size.Z)
	end
	return size.Y
end

-- Facteur RELATIF (a multiplier par GetScale()) pour amener le modele a la cible. opts : Target, MaxLen, Factor.
-- Retour : facteur, plafonne (true si la longueur max a reduit le facteur). 1 si les tailles sont invalides.
function AssetGauge.fitFactor(familyName: string, size, opts)
	local fam = AssetGauge.Families[familyName]
	opts = opts or {}
	if not fam or not size or not (finite(size.X) and finite(size.Y) and finite(size.Z)) then
		return 1, false
	end
	local f = opts.Factor
	if not finite(f) then
		local target = opts.Target or fam.Target
		if not finite(target) or target <= 0 then
			return 1, false
		end
		target = math.max(target, fam.MinTarget or 0)
		local m = AssetGauge.measure(fam, size)
		if m <= 1e-6 then
			return 1, false
		end
		f = target / m
	end
	local maxLen = opts.MaxLen or fam.MaxLen
	local longest = math.max(size.X, size.Z)
	if fam.Measure ~= "XZ" and finite(maxLen) and longest * f > maxLen then
		return maxLen / longest, true
	end
	return f, false
end

-- Decision APRES mise a l'echelle. size : { X, Y, Z } ; opts : Target, MaxLen, Gauge = { min, max } (familles XZ),
-- Largest (plus grande dimension d'une piece), Parts (nombre de pieces). Retour : ok, raison.
function AssetGauge.check(familyName: string, size, opts)
	local fam = AssetGauge.Families[familyName]
	opts = opts or {}
	if not fam then
		return false, "famille_inconnue"
	end
	if not size or not (finite(size.X) and finite(size.Y) and finite(size.Z)) then
		return false, "taille_invalide"
	end
	if size.X < 0 or size.Y < 0 or size.Z < 0 then
		return false, "taille_invalide"
	end
	local longest = math.max(size.X, size.Z)
	local maxLen = opts.MaxLen or fam.MaxLen
	if fam.Measure == "XZ" then
		local gauge = opts.Gauge
		if gauge then
			if longest < gauge[1] or longest > gauge[2] then
				return false, "longueur_hors_gabarit"
			end
		elseif finite(opts.Target) and (longest < opts.Target * 0.5 or longest > opts.Target * 1.3) then
			return false, "longueur_hors_gabarit"
		end
		maxLen = gauge and gauge[2] or (finite(opts.Target) and opts.Target * 1.3) or nil
	else
		if finite(opts.Target) and size.Y > math.max(opts.Target, fam.MinTarget or 0) * 1.5 + 1 then
			return false, "trop_haut"
		end
		if finite(maxLen) and longest > maxLen + 0.05 then
			return false, "emprise"
		end
	end
	if size.Y < fam.MinY then
		return false, "trop_bas"
	end
	if size.Y > fam.MaxY then
		return false, "trop_haut"
	end
	if finite(opts.Largest) then
		local allowed = math.max(finite(maxLen) and maxLen or longest, size.Y)
		if opts.Largest > AssetGauge.GiantK * allowed + 0.05 then
			return false, "piece_geante"
		end
	end
	if finite(opts.Parts) and (opts.Parts < 1 or opts.Parts > fam.MaxParts) then
		return false, opts.Parts < 1 and "aucune_piece" or "trop_de_pieces"
	end
	return true, "ok"
end

-- Point du pivot normalise : centre-bas de la boite englobante (b = HubScene.boundsOf).
function AssetGauge.pivotPoint(b): (number, number, number)
	return b.cx, b[2], b.cz
end

-- Avertissements : UN seul par id (une espece absente ne doit pas inonder la console).
local warned = {}
function AssetGauge.warnOnce(id: any, msg: string, warnFn): boolean
	local key = tostring(id)
	if warned[key] then
		return false
	end
	warned[key] = true
	if warnFn then
		pcall(warnFn, msg)
	end
	return true
end
local logged = {}
function AssetGauge.resetWarnings()
	warned = {}
	logged = {}
end

-- Diagnostic : une ligne par id (les modeles de decor recycles ne repetent pas la leur).
local function logOnce(id: any, line: string, deps)
	local key = tostring(id)
	if deps.Diag and deps.print and not logged[key] then
		logged[key] = true
		pcall(deps.print, line)
	end
end

function AssetGauge.logLine(id: any, familyName: string, size, factor: number, pivot, front: string, verdict: string)
	return string.format(
		"[AssetGauge] id=%s family=%s size=%.2fx%.2fx%.2f fit=x%.4f pivot=%.2f,%.2f,%.2f front=%s %s",
		tostring(id),
		familyName,
		size and size.X or 0,
		size and size.Y or 0,
		size and size.Z or 0,
		factor or 1,
		pivot and pivot[1] or 0,
		pivot and pivot[2] or 0,
		pivot and pivot[3] or 0,
		front or "?",
		verdict or ""
	)
end

local function volume(p): number
	local s = p.Size
	return s.X * s.Y * s.Z
end

-- Physique par famille. creature : ancre, ni collision ni contact (aucune collision de monture), une seule piece
-- requetable (la plus grosse : piece de ciblage, attribut WRTarget) ; ghost : ni collision, ni requete, ni contact.
function AssetGauge.applyPhysics(model, familyName: string, parts)
	local fam = AssetGauge.Families[familyName]
	parts = parts or HubScene.partsOf(model)
	local target = nil
	if fam and fam.Physics == "creature" then
		for _, p in ipairs(parts) do
			if target == nil or volume(p) > volume(target) then
				target = p
			end
		end
	end
	for _, p in ipairs(parts) do
		pcall(function()
			p.Anchored = true
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = (p == target)
			if p == target and p.SetAttribute then
				p:SetAttribute("WRTarget", true)
			end
		end)
	end
	return target
end

local function headSign(parts, b): string
	for _, p in ipairs(parts) do
		local n = string.lower(tostring(p.Name))
		if string.sub(n, 1, 4) == "tete" or string.sub(n, 1, 4) == "head" then
			local ok, z = pcall(function()
				local _, _, cz = p.CFrame:GetComponents()
				return cz
			end)
			if ok and type(z) == "number" then
				return z < b.cz and "-Z" or "+Z"
			end
		end
	end
	return "?"
end

-- guard(model, famille, opts, deps) -> ok, info
-- opts : Id, Target, MaxLen, Gauge, Factor (facteur impose, ex. ellipse du bateau), FrontAxis, Pivot (false = garder le
-- pivot), Physics (false = ne pas toucher).
-- deps : CFrame, Enum, warn, print, Diag (bool). info : { Size, Factor, Reason, Pivot (decalage du pivot d'origine par
-- rapport au centre-bas), Head }. En cas de refus, un warn par id ; le modele n'est PAS detruit (l'appelant decide).
function AssetGauge.guard(model, familyName: string, opts, deps)
	opts = opts or {}
	deps = deps or {}
	local fam = AssetGauge.Families[familyName]
	local id = opts.Id or "?"
	local info = { Factor = 1, Reason = "ok" }
	local function refuse(reason)
		info.Reason = reason
		AssetGauge.warnOnce(
			id,
			string.format(
				"[AssetGauge] id=%s famille=%s refuse (%s) -> forme procedurale",
				tostring(id),
				familyName,
				reason
			),
			deps.warn
		)
		logOnce(id, AssetGauge.logLine(id, familyName, info.Size, info.Factor, info.Pivot, info.Front, reason), deps)
		pcall(function()
			model:SetAttribute("AssetGauge", "fallback:" .. reason)
		end)
		return false, info
	end
	if not fam then
		return refuse("famille_inconnue")
	end
	local parts = HubScene.partsOf(model)
	local b = HubScene.boundsOf(parts)
	if not b then
		return refuse("aucune_piece")
	end
	-- 1. pivot au centre-bas, avant = -Z
	local axis = AssetGauge.axisFor(opts.Id, opts.FrontAxis or (function()
		local ok, v = pcall(function()
			return model:GetAttribute("FrontAxis")
		end)
		return ok and v or nil
	end)())
	info.Front = axis
	info.Head = headSign(parts, b)
	local px, py, pz = AssetGauge.pivotPoint(b)
	pcall(function()
		local p = model:GetPivot().Position
		info.Pivot = { p.X - px, p.Y - py, p.Z - pz }
	end)
	local CF = deps.CFrame
	if opts.Pivot ~= false and CF then
		pcall(function()
			if model:IsA("Model") then
				model.WorldPivot = CF.new(px, py, pz) * CF.Angles(0, AssetGauge.frontYaw(axis), 0)
			end
		end)
	end
	-- 2. echelle relative
	local f = AssetGauge.fitFactor(familyName, { X = b.sx, Y = b.sy, Z = b.sz }, opts)
	info.Factor = f
	local scaled = pcall(function()
		if math.abs(f - 1) > 1e-4 then
			model:ScaleTo(model:GetScale() * f)
		end
	end)
	if not scaled then
		return refuse("echelle_impossible")
	end
	-- 3. nouvelle mesure
	parts = HubScene.partsOf(model)
	b = HubScene.boundsOf(parts)
	if not b then
		return refuse("aucune_piece")
	end
	local largest = 0
	for _, p in ipairs(parts) do
		local s = p.Size
		largest = math.max(largest, s.X, s.Y, s.Z)
	end
	info.Size = { X = b.sx, Y = b.sy, Z = b.sz }
	local target = opts.Target or fam.Target
	local checkTarget = target
	if opts.Factor ~= nil and fam.Measure ~= "XZ" then
		checkTarget = nil -- facteur impose : la cible de hauteur ne s'applique pas
	end
	local ok, reason = AssetGauge.check(familyName, info.Size, {
		Target = checkTarget,
		MaxLen = opts.MaxLen,
		Gauge = opts.Gauge,
		Largest = largest,
		Parts = #parts,
	})
	if not ok then
		return refuse(reason)
	end
	-- 4. physique, 5. streaming
	if opts.Physics ~= false then
		AssetGauge.applyPhysics(model, familyName, parts)
	end
	if fam.Atomic and deps.Enum then
		pcall(function()
			model.ModelStreamingMode = deps.Enum.ModelStreamingMode.Atomic
		end)
	end
	-- 6. diagnostic
	pcall(function()
		model:SetAttribute("AssetGauge", string.format("ok x%.4f", f))
	end)
	logOnce(id, AssetGauge.logLine(id, familyName, info.Size, f, info.Pivot, axis .. " head=" .. info.Head, "ok"), deps)
	return true, info
end

-- Forme procedurale de repli par archetype (ModelFactory : 8 especes + oiseau generique). Une espece sans forme propre ne
-- devient plus un tigre : quadrupede -> zebre, lourd -> buffle, felin -> tigre, reptile -> crocodile, primate -> gorille,
-- oiseau / rapace -> oiseau generique. hasShape(nom) dit si ModelFactory sait construire ce nom.
AssetGauge.ArchetypeShape = {
	Quad = "Zebra",
	Heavy = "Buffalo",
	Feline = "Tiger",
	Reptile = "Crocodile",
	Primate = "Gorilla",
	Bird = "Bird",
	Flyer = "Bird",
}
function AssetGauge.shapeFor(species: string, archetype: string?, hasShape): string
	if hasShape and hasShape(species) then
		return species
	end
	local shape = archetype and AssetGauge.ArchetypeShape[archetype]
	if shape and (not hasShape or hasShape(shape)) then
		return shape
	end
	return "Tiger"
end

return AssetGauge
