-- AssetLoader : charge les modeles approuves par identifiant (InsertService), avec cache et repli silencieux.
-- Retourne nil si le chargement echoue : l'appelant garde alors sa forme provisoire.
local InsertService = game:GetService("InsertService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PartColor = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("PartColor"))
local HubScene = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("HubScene"))
local AssetGauge = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("AssetGauge"))
local Launch = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("Launch"))
local VariantColor = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("VariantColor"))
local VariantPalette = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("VariantPalette"))

local AssetLoader = {}
local cache = {} -- [id] = modele (gabarit, jamais parente) ou false si echec
local pending = {} -- [id] = true pendant un chargement en cours (evite les LoadAsset paralleles du meme id)

-- Applique aux pieces la couleur lue dans leur nom (« Nom__RRGGBB » : Roblox ignore les couleurs du FBX sans texture).
-- Materiau mat (DA V2). Retourne le nombre de pieces colorees ; ne touche pas aux pieces sans suffixe.
function AssetLoader.colorize(model: Instance): number
	local n = 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local r, g, b = PartColor.parse(d.Name)
			if r and g and b then
				d.Color = Color3.fromRGB(r, g, b)
				d.Material = Enum.Material.Plastic
				n += 1
			end
		end
	end
	return n
end

-- Attributs de variante et eclat dore (Buffle dore, Legendaires) : modeles approuves ET formes procedurales.
function AssetLoader.markVariant(model: Instance, variant)
	if not variant then
		return
	end
	model:SetAttribute("VariantId", variant.Id)
	model:SetAttribute("VariantPalette", VariantColor.encode(variant))
	local glow = VariantColor.glows(variant)
	model:SetAttribute("VariantGlow", glow)
	if glow and not model:FindFirstChild("VariantGlow", true) then
		local host = model:IsA("Model") and model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
		if host then
			local light = Instance.new("PointLight")
			light.Name = "VariantGlow"
			light.Color = Color3.fromRGB(255, 210, 90)
			light.Brightness = 1.2
			light.Range = 10
			light.Parent = host
		end
	end
end

-- Recoloration PAR PIECE selon la variante (refonte B, R23) : VariantColor.colorFor sur les pieces nommees « __RRGGBB » ;
-- modele sans piece nommee => teinte de repli visible (VariantColor.fallback). Variante qui brille (Buffle dore,
-- Legendaires) : petite lumiere doree. Attributs repliques : VariantId, VariantPalette, VariantGlow. Renvoie le nombre de
-- pieces recolorees.
function AssetLoader.colorizeVariant(model: Instance, variant): number
	if not variant or VariantColor.isBase(variant) then
		return 0
	end
	local named, parts = 0, {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "WRShadow" and d.Transparency < 1 then
			table.insert(parts, d)
			if PartColor.parse(d.Name) then
				named += 1
			end
		end
	end
	local n = 0
	for _, d in ipairs(parts) do
		local c = d.Color
		local r, g, b = math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5)
		local nr, ng, nb
		if named > 0 then
			nr, ng, nb = VariantColor.colorFor(variant, PartColor.baseName(d.Name), r, g, b)
		else
			nr, ng, nb = VariantColor.fallback(variant, r, g, b)
		end
		if nr ~= r or ng ~= g or nb ~= b then
			d.Color = Color3.fromRGB(nr, ng, nb)
			n += 1
		end
	end
	AssetLoader.markVariant(model, variant)
	return n
end

-- VARIANTE VISIBLE (retour v95 R9) : point d'entree UNIQUE des montures, des animaux sauvages et des animaux du zoo.
-- VariantPalette.recolor (palette V5 par piece, sinon recoloration generique, sinon teinte de repli), puis attributs
-- repliques et eclat (markVariant). Une texture importee (TextureID, SurfaceAppearance) masquerait Part.Color : elle est
-- retiree des pieces d'une variante non Base. Attribut « VariantParts » = pieces recolorees (diagnostic Studio) ; une ligne
-- « [Variant] » par variante sous Launch DIAGNOSTICS. Renvoie le nombre de pieces recolorees et le mode.
local variantLogged = {}
function AssetLoader.applyVariant(model: Instance, species: string, variant)
	if not model or not variant then
		return 0, "base"
	end
	if not VariantColor.isBase(variant) then
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("SurfaceAppearance") then
				pcall(d.Destroy, d)
			elseif d:IsA("MeshPart") then
				pcall(function()
					if d.TextureID ~= "" then
						d.TextureID = ""
					end
				end)
			end
		end
	end
	local ok, n, mode = pcall(VariantPalette.recolor, model, species, variant, Color3.fromRGB)
	if not ok then
		n, mode = 0, "error"
	end
	pcall(AssetLoader.markVariant, model, variant)
	model:SetAttribute("VariantParts", n)
	if Launch.on("DIAGNOSTICS") and not variantLogged[variant.Id] then
		variantLogged[variant.Id] = true
		print(string.format("[Variant] %s pieces=%d mode=%s", tostring(variant.Id), n, tostring(mode)))
	end
	return n, mode
end

function AssetLoader.template(id: number)
	if cache[id] ~= nil then
		return cache[id] or nil
	end
	if pending[id] then
		while pending[id] do
			task.wait()
		end
		return cache[id] or nil
	end
	pending[id] = true
	local ok, result = pcall(function()
		local container = InsertService:LoadAsset(id)
		local model = container:FindFirstChildWhichIsA("Model") or container:FindFirstChildWhichIsA("BasePart")
		if model then
			-- Les modeles importes ne sont PAS ancres par defaut : sans cela le bateau, le canon et les animaux tombent dans
			-- le vide (et le joueur avec eux). Tout ce jeu les deplace par PivotTo : on les ancre une fois pour toutes.
			if model:IsA("BasePart") then
				model.Anchored = true
			end
			for _, d in ipairs(model:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = true
				end
			end
		end
		return model
	end)
	if ok and result then
		pcall(AssetLoader.colorize, result) -- le gabarit est colore une fois ; les clones heritent
		cache[id] = result
	else
		cache[id] = false
	end
	pending[id] = nil
	return cache[id] or nil
end

-- Copie prete a poser (ou nil).
function AssetLoader.clone(id: number)
	local template = AssetLoader.template(id)
	if not template then
		return nil
	end
	local ok, copy = pcall(function()
		return template:Clone()
	end)
	return ok and copy or nil
end

-- MISE A L'ECHELLE (retour v87) : les FBX de blender/make_structures.py arrivent ~100x trop grands (export en cm).
-- fitLongest ramene la plus grande dimension horizontale a targetStuds (logique pure et testee : HubScene.fitLongest).
-- Retour : ok (dans gauge si fourni), longueur finale, facteur.
function AssetLoader.fitLongest(model: Instance, targetStuds: number, gauge: { number }?)
	return HubScene.fitLongest(model, targetStuds, gauge)
end

-- Boite englobante monde du modele (HubScene.boundsOf) ou nil.
function AssetLoader.bounds(model: Instance)
	return HubScene.boundsOf(HubScene.partsOf(model))
end

-- Pose le modele pour que le CENTRE DU BAS de sa boite englobante soit en pos (translation seule).
function AssetLoader.placeBottomAt(model: Instance, pos: Vector3): boolean
	local b = AssetLoader.bounds(model)
	if not b then
		return false
	end
	local shift = pos - Vector3.new(b.cx, b[2], b.cz)
	model:PivotTo(model:GetPivot() + shift)
	return true
end

-- GARDE-FOU UNIQUE (audit final E, AssetGauge) : pivot centre-bas oriente -Z, echelle relative vers la cible de la
-- famille (Animal, Boss, Decor, Structure, Visitor, Icon), nouvelle mesure, physique par famille, streaming Atomic des
-- modeles articules, ligne [AssetGauge] sous Launch DIAGNOSTICS. Retour : le modele (conforme) ou nil ; hors gabarit,
-- le modele est DETRUIT (sauf opts.Keep) et un seul warn est emis par id : l'appelant garde sa forme procedurale.
function AssetLoader.guard(model: Instance?, family: string, opts: { [string]: any }?)
	if not model then
		return nil, { Reason = "absent" }
	end
	local ok, info = AssetGauge.guard(model, family, opts, {
		CFrame = CFrame,
		Enum = Enum,
		warn = not (opts and opts.Silent) and warn or nil,
		print = print,
		Diag = Launch.on("DIAGNOSTICS"),
	})
	if ok then
		return model, info
	end
	if not (opts and opts.Keep) then
		pcall(function()
			model:Destroy()
		end)
		return nil, info
	end
	return model, info
end

-- Decor : ancre, sans collision, ni requete (rayon de camera, lasso), ni contact. Les pieces dont le nom commence par
-- l'un des prefixes `hidden` deviennent invisibles (ex. : « Emplacement » = gabarits d'enclos du modele de bateau).
function AssetLoader.asDecor(model: Instance, hidden: { string }?)
	for _, d in ipairs(HubScene.partsOf(model)) do
		d.Anchored = true
		d.CanCollide = false
		d.CanQuery = false
		d.CanTouch = false
		for _, prefix in ipairs(hidden or {}) do
			if string.sub(d.Name, 1, #prefix) == prefix then
				d.Transparency = 1
			end
		end
	end
end

return AssetLoader
