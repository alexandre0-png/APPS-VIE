-- MenuSkin : IDENTITE DES MENUS « affiche de rodeo / billet de fete foraine ». Habille des Frame EXISTANTS avec les images
-- du lot identite (tools/blender/v9_identite.py, ids dans UIImages) : planches de bois + cadre a equerres de laiton
-- (panneaux), billets de papier a coins en encoche (cartes), ruban a queues d'aronde (titres), boutons-planche, tampons
-- d'etat, medaillon fer a cheval (icones), corde, couture, etoile de sherif. Doc : Jeu-2-Rodeo-IDENTITE-MENUS.md.
-- PRINCIPE : l'image est un CALQUE (ImageLabel sans clic) pose au-dessus du fond du Frame ; le Frame garde sa classe, son
-- fond opaque, son nom et ses enfants (les tests et la logique des menus ne changent pas). SANS image (id absent ou non
-- approuve) : on ne pose rien, le Frame garde son fond colore et son contour (repli 100 % code, aux couleurs du theme).
-- Module sans etat ; aucune regle de jeu.
local function dep(name)
	if script and script.Parent then
		return require(script.Parent:WaitForChild(name))
	end
	return require("./" .. name)
end
local UIImages = dep("UIImages")

local MenuSkin = {}

-- Donnees de chaque element (taille de l'image, coupure 9-slice en px d'image, echelle d'affichage 0,5 : images en 2x).
MenuSkin.ELEMENTS = {
	panel = { image = "id_cadre_planche", w = 192, h = 192, sx = 56, sy = 56, scale = 0.5 },
	card = { image = "id_papier_carte", w = 96, h = 96, sx = 24, sy = 24, scale = 0.5 },
	ribbon = { image = "id_ruban_titre", w = 320, h = 96, sx = 90, sy = 36, scale = 0.5 },
	button = { image = "id_bouton_planche", w = 128, h = 96, sx = 30, sy = 30, scale = 0.5 },
	stamp = { image = "id_tampon_etat", w = 96, h = 64, sx = 22, sy = 22, scale = 0.5 },
	well = { image = "id_ombre_creux", w = 96, h = 96, sx = 30, sy = 30, scale = 0.5 },
}
-- Tuiles (sans couture) : taille affichee en px.
MenuSkin.TILES = {
	planks = { image = "id_planches_fond", tile = 128 },
	bandana = { image = "id_motif_bandana", tile = 64 },
	rope_h = { image = "id_corde_h", tw = 32, th = 8 },
	rope_v = { image = "id_corde_v", tw = 8, th = 32 },
	stitch_h = { image = "id_couture_h", tw = 16, th = 4 },
	stitch_v = { image = "id_couture_v", tw = 4, th = 16 },
}
MenuSkin.ALL_IMAGES = {
	"id_cadre_planche",
	"id_papier_carte",
	"id_ruban_titre",
	"id_bouton_planche",
	"id_tampon_etat",
	"id_ombre_creux",
	"id_planches_fond",
	"id_motif_bandana",
	"id_corde_h",
	"id_corde_v",
	"id_couture_h",
	"id_couture_v",
	"id_medaillon_fer",
	"id_etoile_sherif",
	"id_rivet",
}

local function zOf(obj): number
	local ok, z = pcall(function()
		return obj.ZIndex
	end)
	return (ok and type(z) == "number") and z or 1
end

-- true si toutes les images de l'element existent (approuvees).
function MenuSkin.has(kind: string): boolean
	local e = MenuSkin.ELEMENTS[kind]
	return e ~= nil and UIImages.get(e.image) ~= nil
end

local function layer(parent, name: string, imageName: string, zBoost: number?)
	local id = UIImages.get(imageName)
	if id == nil or parent == nil then
		return nil
	end
	local img = Instance.new("ImageLabel")
	img.Name = name
	img.BackgroundTransparency = 1
	img.BorderSizePixel = 0
	img.Active = false
	img.Image = id
	img.Position = UDim2.new()
	img.Size = UDim2.fromScale(1, 1)
	img.ZIndex = zOf(parent) + (zBoost or 0)
	img.Parent = parent
	img:SetAttribute("Skin", imageName)
	return img
end

-- Calque 9-slice d'un element (panel, card, ribbon, button, stamp, well) sur `frame` ; nil sans image.
function MenuSkin.slice(frame, kind: string, name: string?)
	local e = MenuSkin.ELEMENTS[kind]
	if e == nil or frame == nil then
		return nil
	end
	local img = layer(frame, name or "Skin", e.image)
	if img == nil then
		return nil
	end
	pcall(function()
		img.ScaleType = Enum.ScaleType.Slice
		img.SliceCenter = Rect.new(e.sx, e.sy, e.w - e.sx, e.h - e.sy)
		img.SliceScale = e.scale
	end)
	img:SetAttribute("SkinKind", kind)
	return img
end

-- Calque en tuiles (planches, motif) : inset en px, taille d'une tuile affichee.
function MenuSkin.tile(frame, kind: string, name: string, inset: number?, transparency: number?)
	local t = MenuSkin.TILES[kind]
	if t == nil or frame == nil then
		return nil
	end
	local img = layer(frame, name, t.image)
	if img == nil then
		return nil
	end
	local i = inset or 0
	img.Position = UDim2.fromOffset(i, i)
	img.Size = UDim2.new(1, -2 * i, 1, -2 * i)
	pcall(function()
		img.ScaleType = Enum.ScaleType.Tile
		img.TileSize = UDim2.fromOffset(t.tw or t.tile, t.th or t.tile)
	end)
	if transparency then
		img.ImageTransparency = transparency
	end
	img:SetAttribute("SkinKind", kind)
	return img
end

local function dropChild(frame, className: string, name: string?)
	for _, c in ipairs(frame:GetChildren()) do
		if c:IsA(className) and (name == nil or c.Name == name) then
			c:Destroy()
		end
	end
end

local function setCorner(frame, radius: number)
	local c = frame:FindFirstChildOfClass("UICorner")
	if c then
		c.CornerRadius = UDim.new(0, radius)
	end
end

-- PANNEAU : fond de planches (verticales) + motif bandana discret + cadre de bois a equerres de laiton et rivets.
-- Le Frame garde son fond opaque (couleur de bois) et son contour. Retour : le cadre (ImageLabel) ou nil.
function MenuSkin.panel(frame)
	if frame == nil or not MenuSkin.has("panel") then
		return nil
	end
	if frame:FindFirstChild("SkinFrame") then
		return frame:FindFirstChild("SkinFrame")
	end
	setCorner(frame, 10)
	MenuSkin.tile(frame, "planks", "SkinPlanks", 5)
	MenuSkin.tile(frame, "bandana", "SkinBandana", 5)
	local f = MenuSkin.slice(frame, "panel", "SkinFrame")
	frame:SetAttribute("Identity", "panel")
	return f
end

-- CARTE-BILLET : papier a coins en encoche, filet d'encre, grain. Le fond du Frame (couleur du papier) reste visible.
-- Le coin du Frame est presque droit ; le contour (UIStroke) reste : il porte les etats (rarete, achetable).
function MenuSkin.card(frame)
	if frame == nil or not MenuSkin.has("card") then
		return nil
	end
	local existing = frame:FindFirstChild("SkinCard")
	if existing then
		return existing
	end
	setCorner(frame, 3)
	-- le UIStroke de la carte est GARDE : les ecrans le recolorent (cadre de rarete de l'album, contour or d'un article
	-- achetable) ; seule la levre dessinee est retiree (l'image a la sienne).
	dropChild(frame, "Frame", "Lip")
	local img = MenuSkin.slice(frame, "card", "SkinCard")
	frame:SetAttribute("Identity", "card")
	return img
end

-- RUBAN DE TITRE : queues d'aronde, liseres, rivets ; le fond du Frame devient transparent (la forme est l'image).
function MenuSkin.ribbon(bar)
	if bar == nil or not MenuSkin.has("ribbon") then
		return nil
	end
	local existing = bar:FindFirstChild("SkinRibbon")
	if existing then
		return existing
	end
	bar.BackgroundTransparency = 1
	dropChild(bar, "UIStroke")
	local img = MenuSkin.slice(bar, "ribbon", "SkinRibbon")
	bar:SetAttribute("Identity", "ribbon")
	return img
end

-- RUBAN SOUS UN TITRE existant (TextLabel pose a la main) : cree un cadre-ruban frere, de la taille du libelle, derriere
-- lui ; le libelle est recentre et rentre de 26 px de chaque cote (queues d'aronde et rivets). nil sans image.
function MenuSkin.titleRibbon(label)
	if label == nil or label.Parent == nil or not MenuSkin.has("ribbon") then
		return nil
	end
	local parent = label.Parent
	local existing = parent:FindFirstChild(label.Name .. "Ribbon")
	if existing then
		return existing
	end
	local bar = Instance.new("Frame")
	bar.Name = label.Name .. "Ribbon"
	bar.BorderSizePixel = 0
	bar.BackgroundColor3 = Color3.fromRGB(178, 52, 40)
	bar.Active = false
	bar.Position = label.Position
	bar.Size = label.Size
	bar.ZIndex = zOf(label)
	bar.Parent = parent
	MenuSkin.ribbon(bar)
	local pos, size = label.Position, label.Size
	label.Position = UDim2.new(pos.X.Scale, pos.X.Offset + 26, pos.Y.Scale, pos.Y.Offset)
	label.Size = UDim2.new(size.X.Scale, size.X.Offset - 52, size.Y.Scale, size.Y.Offset)
	pcall(function()
		label.TextXAlignment = Enum.TextXAlignment.Center
	end)
	-- le libelle repasse AU-DESSUS du ruban (dernier frere + ZIndex plus haut)
	label.Parent = nil
	label.Parent = parent
	label.ZIndex = math.max(zOf(label), zOf(bar) + 1)
	return bar
end

-- BOUTON-PLANCHE : relief, reflet, levre ; la couleur d'etat vient du fond du bouton (setButtonKind recolore toujours).
function MenuSkin.button(btn)
	if btn == nil or not MenuSkin.has("button") then
		return nil
	end
	local existing = btn:FindFirstChild("SkinButton")
	if existing then
		return existing
	end
	setCorner(btn, 8)
	dropChild(btn, "Frame", "Lip")
	local img = MenuSkin.slice(btn, "button", "SkinButton")
	btn:SetAttribute("Identity", "button")
	return img
end

-- TAMPON d'etat (NOUVEAU, MAX, POSSEDE, FAIT...) : filet double d'encre a l'usure, sur le fond colore de la pastille.
function MenuSkin.stamp(pill)
	if pill == nil or not MenuSkin.has("stamp") then
		return nil
	end
	local existing = pill:FindFirstChild("SkinStamp")
	if existing then
		return existing
	end
	setCorner(pill, 8)
	dropChild(pill, "UIStroke")
	local img = MenuSkin.slice(pill, "stamp", "SkinStamp")
	pill:SetAttribute("Identity", "stamp")
	return img
end

-- CREUX en cuir : ombre interieure + couture (zones creusees : detail, bandeaux, puits de liste).
function MenuSkin.well(frame)
	if frame == nil or not MenuSkin.has("well") then
		return nil
	end
	local existing = frame:FindFirstChild("SkinWell")
	if existing then
		return existing
	end
	dropChild(frame, "UIStroke")
	local img = MenuSkin.slice(frame, "well", "SkinWell")
	MenuSkin.stitch(frame, 6)
	frame:SetAttribute("Identity", "well")
	return img
end

-- Couture (4 bandes de points) a `inset` px du bord.
function MenuSkin.stitch(frame, inset: number?)
	if frame == nil or UIImages.get("id_couture_h") == nil then
		return nil
	end
	local i = inset or 6
	local made = {}
	local function strip(name, kind, pos, size)
		local img = MenuSkin.tile(frame, kind, name, 0)
		if img then
			img.Position = pos
			img.Size = size
			table.insert(made, img)
		end
	end
	strip("StitchTop", "stitch_h", UDim2.fromOffset(i + 8, i), UDim2.new(1, -2 * (i + 8), 0, 4))
	strip("StitchBottom", "stitch_h", UDim2.new(0, i + 8, 1, -(i + 4)), UDim2.new(1, -2 * (i + 8), 0, 4))
	strip("StitchLeft", "stitch_v", UDim2.fromOffset(i, i + 8), UDim2.new(0, 4, 1, -2 * (i + 8)))
	strip("StitchRight", "stitch_v", UDim2.new(1, -(i + 4), 0, i + 8), UDim2.new(0, 4, 1, -2 * (i + 8)))
	return made
end

-- Corde : bande horizontale (separateur sous un titre, bordure) de hauteur 8 px a la position / taille donnees.
function MenuSkin.rope(parent, name: string, pos, width: UDim)
	local img = MenuSkin.tile(parent, "rope_h", name, 0)
	if img then
		img.Position = pos
		img.Size = UDim2.new(width, UDim.new(0, 8))
	end
	return img
end

-- MEDAILLON FER A CHEVAL : disque de cuir dans un fer de laiton, ouvert en haut (porte-bonheur). Pose un cadre
-- « name » aux coordonnees r = { x, y, w, h } ; l'icone se place PAR-DESSUS dans MenuSkin.medalInner(r).
-- Sans image : disque de cuir avec contour (repli dessine).
function MenuSkin.medal(parent, name: string, r)
	local holder = Instance.new("Frame")
	holder.Name = name
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.Active = false
	holder.ZIndex = zOf(parent) + 1
	holder.Position = UDim2.fromOffset(r.x, r.y)
	holder.Size = UDim2.fromOffset(r.w, r.h)
	holder.Parent = parent
	local img = layer(holder, "Medal", "id_medaillon_fer")
	if img then
		img.ScaleType = Enum.ScaleType.Fit
		holder:SetAttribute("MedalSource", "image")
	else
		holder.BackgroundTransparency = 0
		holder.BackgroundColor3 = Color3.fromRGB(84, 56, 36)
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(1, 0)
		c.Parent = holder
		local s = Instance.new("UIStroke")
		s.Thickness = 3
		s.Color = Color3.fromRGB(214, 164, 64)
		s.Parent = holder
		holder:SetAttribute("MedalSource", "drawn")
	end
	return holder
end

-- Rectangle de l'icone a l'interieur du medaillon (le disque de cuir fait ~78 % du medaillon, centre, un peu bas).
function MenuSkin.medalInner(r)
	local w = math.floor(r.w * 0.56)
	local h = math.floor(r.h * 0.56)
	return { x = r.x + math.floor((r.w - w) / 2), y = r.y + math.floor(r.h * 0.26), w = w, h = h }
end

-- Etoile de sherif (puce, accent de section, decor) : image ou nil.
function MenuSkin.star(parent, name: string, r)
	local img = layer(parent, name, "id_etoile_sherif")
	if img == nil then
		return nil
	end
	img.ScaleType = Enum.ScaleType.Fit
	img.Position = UDim2.fromOffset(r.x, r.y)
	img.Size = UDim2.fromOffset(r.w, r.h)
	img.ZIndex = zOf(parent) + 1
	return img
end

-- Rivet decoratif (laiton) : image ou nil.
function MenuSkin.rivet(parent, name: string, r)
	local img = layer(parent, name, "id_rivet")
	if img == nil then
		return nil
	end
	img.ScaleType = Enum.ScaleType.Fit
	img.Position = UDim2.fromOffset(r.x, r.y)
	img.Size = UDim2.fromOffset(r.w, r.h)
	return img
end

return MenuSkin
