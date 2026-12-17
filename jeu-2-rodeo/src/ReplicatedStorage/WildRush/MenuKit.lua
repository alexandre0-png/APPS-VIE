-- MenuKit (client) : briques VISUELLES de l'interieur des panneaux (refonte « menus interieur », 2026-12-16). Meme style
-- que la carte refaite (MapUI) : cartes arrondies a relief (face + levre sombre + bord), icones Blender (UIImages) ou
-- pastilles colorees de repli, portraits d'especes, barres n/N en segments avec icone de recompense, etoiles, pastilles
-- d'etat (nouveau, pret, verrouille avec cadenas), ligne de condition, etats vides illustres, valeur en pieces.
-- Place dans ReplicatedStorage.WildRush (comme UIImageKit) : ZooUI, MissionsUI et ShopUI, charges seuls par certains
-- tests, n'ont besoin que de ce dossier. Regles pures (tailles, segments, rectangles) : MenuStyle.
-- Aucune regle de jeu ici, aucun texte de prix : l'appelant fournit tout. Aucune lecture d'AbsolutePosition.
local function dep(name)
	if script and script.Parent then
		return require(script.Parent:WaitForChild(name))
	end
	return require("./" .. name)
end
local Theme = dep("Theme")
local UIImageKit = dep("UIImageKit")
local MenuStyle = dep("MenuStyle")
local DeviceProfile = dep("DeviceProfile")
local MenuSkin = dep("MenuSkin")

local MenuKit = {}
MenuKit.Style = MenuStyle

local function rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end
MenuKit.rgb = rgb

-- Police d'un role (Theme.Font : Title, Body, Button, Number, Small, Label3D), repli GothamBold si le nom est inconnu.
function MenuKit.font(role)
	local ok, font = pcall(function()
		return Enum.Font[Theme.fontName(role)]
	end)
	return ok and font or Enum.Font.GothamBold
end
MenuKit.FONT = MenuKit.font("Body")
MenuKit.FONT_SMALL = MenuKit.font("Small")

MenuKit.C = {
	Panel = rgb(Theme.UI.Panel),
	Deep = rgb(Theme.UI.PanelDeep),
	Edge = rgb(Theme.UI.PanelEdge),
	Card = rgb(Theme.UI.Card),
	CardDull = rgb(Theme.UI.CardDull),
	Ink = rgb(Theme.UI.CardText),
	Title = rgb(Theme.UI.TitleText),
	Text = rgb(Theme.UI.Text),
	Muted = rgb(Theme.UI.TextMuted),
	Coin = rgb(Theme.UI.Coin),
	Badge = rgb(Theme.UI.Badge),
	Seg = rgb(Theme.UI.Segment),
	SegOff = rgb(Theme.UI.SegmentOff),
	Green = rgb(Theme.Palette.CheckGreen),
	Lock = rgb(Theme.Palette.LockGrey),
	White = rgb(Theme.Palette.White),
	Outline = rgb(Theme.Palette.Outline),
	Gold = rgb(Theme.Buttons.Gold.Face),
	GoldEdge = rgb(Theme.Buttons.Gold.Edge),
}

-- Profil de l'appareil (services Roblox, tout protege) : PC 1280x720 si rien n'est lisible.
function MenuKit.profile()
	local ok, p = pcall(function()
		return DeviceProfile.fromServices(
			game:GetService("UserInputService"),
			game:GetService("GuiService"),
			workspace.CurrentCamera
		)
	end)
	return ok and p or DeviceProfile.classify({})
end

-- Police minimale de l'appareil (16 px, 18 px sur console) et tailles par role (MenuStyle.sizes).
function MenuKit.minText()
	return MenuStyle.minText(MenuKit.profile())
end
function MenuKit.sizes(viewH)
	local p = MenuKit.profile()
	return MenuStyle.sizes(viewH or p.ViewH, p)
end
-- Consigne courte adaptee a l'appareil (MenuStyle.HINTS).
function MenuKit.hint(key)
	return MenuStyle.hint(key, MenuKit.profile().Input)
end

local function zOf(parent)
	local ok, z = pcall(function()
		return parent.ZIndex
	end)
	return (ok and type(z) == "number") and z or 1
end

-- Pose : r = { x, y, w, h } en pixels, ou UDim2 dans opts (pos / size). Sans rien : tout le parent.
local function place(obj, r, pos, size)
	if type(r) == "table" and r.x ~= nil then
		obj.Position = UDim2.fromOffset(r.x, r.y)
		obj.Size = UDim2.fromOffset(r.w, r.h)
	else
		obj.Position = pos or UDim2.new()
		obj.Size = size or UDim2.fromScale(1, 1)
	end
end
MenuKit.place = place

function MenuKit.round(obj, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = obj
	return c
end

function MenuKit.stroke(obj, thickness, color, transparency)
	local s = Instance.new("UIStroke")
	s.Thickness = thickness or 2
	s.Color = color or MenuKit.C.Edge
	s.Transparency = transparency or 0
	pcall(function()
		s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	end)
	s.Parent = obj
	return s
end

-- Texte a taille FIXE (jamais sous la police minimale de l'appareil), contour sombre sauf plain = true.
function MenuKit.text(parent, name, text, size, color, align, plain)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.Active = false
	l.Text = tostring(text or "")
	l.TextScaled = false
	l.TextSize = math.max(MenuKit.minText(), size or 0)
	l.TextWrapped = true
	l.TextColor3 = color or MenuKit.C.Text
	l.TextXAlignment = align or Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Center
	-- texte secondaire (couleur attenuee) : police ouverte Theme.Font.Small ; sinon Theme.Font.Body
	l.Font = (l.TextColor3 == MenuKit.C.Muted) and MenuKit.FONT_SMALL or MenuKit.FONT
	l.TextStrokeColor3 = MenuKit.C.Outline
	l.TextStrokeTransparency = plain and 1 or Theme.TextStrokeTransparency
	l.ZIndex = zOf(parent) + 1
	l.Parent = parent
	return l
end

-- Texte d'une ligne, tronque a la fin (titres courts, noms).
function MenuKit.line(parent, name, text, size, color, align, plain)
	local l = MenuKit.text(parent, name, text, size, color, align, plain)
	l.TextWrapped = false
	l.TextTruncate = Enum.TextTruncate.AtEnd
	return l
end

-- Carte a relief : face arrondie, bord sombre, levre sombre en bas (comme les boutons) ; color = face.
-- opts = { lip = 5, radius, stroke, edge }. La levre (« Lip ») est sous le contenu (premiere enfant, sans clic).
function MenuKit.card(parent, name, r, color, opts)
	opts = opts or {}
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = color or MenuKit.C.Card
	f.BackgroundTransparency = 0
	f.BorderSizePixel = 0
	f.ZIndex = zOf(parent) + 1
	place(f, r, opts.pos, opts.size)
	f.Parent = parent
	MenuKit.round(f, opts.radius or Theme.Radius.Card)
	MenuKit.stroke(f, opts.stroke or Theme.Stroke.Card, opts.edge or MenuKit.C.Edge)
	local lipH = opts.lip == nil and 5 or opts.lip
	if lipH > 0 then
		local lip = Instance.new("Frame")
		lip.Name = "Lip"
		lip.BackgroundColor3 = (color or MenuKit.C.Card):Lerp(MenuKit.C.Edge, 0.45)
		lip.BorderSizePixel = 0
		lip.Active = false
		lip.AnchorPoint = Vector2.new(0, 1)
		lip.Position = UDim2.new(0, 0, 1, 0)
		lip.Size = UDim2.new(1, 0, 0, lipH)
		lip.ZIndex = f.ZIndex
		lip.Parent = f
		MenuKit.round(lip, opts.radius or Theme.Radius.Card)
	end
	if opts.skin ~= false then
		MenuSkin.card(f) -- identite : billet de papier a coins en encoche (retire le contour et la levre dessines)
	end
	return f
end

-- Forme pleine (pastille, losange) sans clic.
function MenuKit.shape(parent, name, color, r, radius, rot)
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Active = false
	f.Rotation = rot or 0
	f.ZIndex = zOf(parent) + 1
	place(f, r)
	f.Parent = parent
	if radius then
		MenuKit.round(f, radius)
	end
	return f
end

-- Icone : image Blender approuvee (UIImages) si elle existe, sinon pastille ronde coloree avec une lettre.
-- Retour : le cadre « name » (fond transparent si image), true si c'est l'image.
function MenuKit.icon(parent, name, imageName, color, r, glyph)
	local holder = Instance.new("Frame")
	holder.Name = name
	holder.BackgroundTransparency = 1
	holder.BorderSizePixel = 0
	holder.Active = false
	holder.ZIndex = zOf(parent) + 1
	place(holder, r)
	holder.Parent = parent
	if imageName and UIImageKit.image(holder, "Image", imageName) then
		holder:SetAttribute("IconSource", "image")
		return holder, true
	end
	holder.BackgroundTransparency = 0
	holder.BackgroundColor3 = (type(color) == "table" and rgb(color)) or color or MenuKit.C.Coin
	MenuKit.round(holder, 999)
	MenuKit.stroke(holder, 2, MenuKit.C.Edge)
	if glyph then
		local g = MenuKit.text(holder, "Glyph", glyph, 16, MenuKit.C.White, Enum.TextXAlignment.Center)
		g.Size = UDim2.fromScale(1, 1)
		g.TextWrapped = false
	end
	holder:SetAttribute("IconSource", "drawn")
	return holder, false
end

-- Pictogramme (menus pictos, T9 / T11) : comme icon, marque « Picto » (tests) ; repli : pastille coloree avec une
-- lettre (jamais une pastille muette). Taille conseillee >= 28 px.
function MenuKit.picto(parent, name, imageName, color, r, glyph)
	local holder, isImage = MenuKit.icon(parent, name, imageName, color, r, glyph or "?")
	holder:SetAttribute("Picto", imageName or "")
	if not isImage then
		holder:SetAttribute("PictoFallback", true)
	end
	return holder, isImage
end

-- Gemme de rarete (rarete_* : rond gris, losange bleu, cristal violet, etoile doree) ; repli : pastille de la couleur
-- de la rarete avec son initiale.
function MenuKit.gem(parent, name, rarity, r)
	local info = MenuStyle.rarity(rarity)
	local g = MenuKit.picto(parent, name, info.Gem, info.Color, r, string.sub(tostring(rarity or "C"), 1, 1))
	g:SetAttribute("Rarity", rarity or "Common")
	return g
end

-- Cadre de rarete (cadre_* : centre transparent de 60 %) pose PAR-DESSUS un portrait de rectangle pr : 1,4 fois plus
-- grand, centre sur lui (le trou degage tout le portrait). Sans image : rien (le portrait garde son contour).
function MenuKit.rarityFrame(parent, name, rarity, pr)
	local info = MenuStyle.rarity(rarity)
	local side = math.floor(math.max(pr.w, pr.h) * MenuStyle.FRAME_SCALE)
	local r = {
		x = pr.x + math.floor((pr.w - side) / 2),
		y = pr.y + math.floor((pr.h - side) / 2),
		w = side,
		h = side,
	}
	local img = UIImageKit.image(parent, name, info.Frame)
	if not img then
		return nil
	end
	img.AnchorPoint = Vector2.new(0, 0)
	place(img, r)
	img:SetAttribute("Picto", info.Frame)
	img:SetAttribute("PictoBadge", true) -- cadre decoratif (le portrait au centre est l'information)
	img:SetAttribute("Rarity", rarity or "Common")
	return img
end

-- Cadenas : image « cadenas » ou cadenas dessine (anse + corps).
function MenuKit.lock(parent, name, r)
	local holder = Instance.new("Frame")
	holder.Name = name or "Lock"
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.ZIndex = zOf(parent) + 1
	place(holder, r)
	holder.Parent = parent
	if UIImageKit.image(holder, "Image", "cadenas") then
		return holder
	end
	local shackle = MenuKit.shape(holder, "Shackle", MenuKit.C.Muted, nil, 999)
	shackle.Position = UDim2.fromScale(0.25, 0.05)
	shackle.Size = UDim2.fromScale(0.5, 0.5)
	local hole = MenuKit.shape(holder, "Hole", MenuKit.C.Deep, nil, 999)
	hole.Position = UDim2.fromScale(0.36, 0.17)
	hole.Size = UDim2.fromScale(0.28, 0.28)
	local body = MenuKit.shape(holder, "Body", MenuKit.C.Gold, nil, 4)
	body.Position = UDim2.fromScale(0.12, 0.42)
	body.Size = UDim2.fromScale(0.76, 0.54)
	return holder
end

-- Portrait d'espece : medaillon rond (fond clair) avec l'image de l'espece (UIImages.Species) ou une pastille de sa
-- couleur de base et son initiale. locked = true : silhouette sombre « ? » (jamais d'image ni de couleur).
-- opts = { color = {r,g,b}, initial = "B", locked, ring = Color3 }
function MenuKit.portrait(parent, name, speciesId, r, opts)
	opts = opts or {}
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = opts.locked and Color3.fromRGB(40, 48, 60) or Color3.fromRGB(214, 240, 250)
	f.BorderSizePixel = 0
	f.Active = false
	f.ZIndex = zOf(parent) + 1
	place(f, r)
	f.Parent = parent
	MenuKit.round(f, 999)
	MenuKit.stroke(f, 3, opts.ring or MenuKit.C.Edge)
	if opts.locked then
		local q = MenuKit.text(f, "Unknown", "?", 22, MenuKit.C.Title, Enum.TextXAlignment.Center)
		q.Size = UDim2.fromScale(1, 1)
		f:SetAttribute("PortraitSource", "locked")
		return f
	end
	local id = UIImageKit.UIImages.Species and UIImageKit.UIImages.Species[speciesId]
	if type(id) == "string" then
		local img = Instance.new("ImageLabel")
		img.Name = "SpeciesImage"
		img.BackgroundTransparency = 1
		img.BorderSizePixel = 0
		img.Active = false
		img.Image = id
		img.ScaleType = Enum.ScaleType.Fit
		img.AnchorPoint = Vector2.new(0.5, 0.5)
		img.Position = UDim2.fromScale(0.5, 0.52)
		img.Size = UDim2.fromScale(0.86, 0.86)
		img.ZIndex = f.ZIndex + 1
		img.Parent = f
		f:SetAttribute("PortraitSource", "image")
		return f
	end
	local c = opts.color and rgb(opts.color) or MenuKit.C.Coin
	local dot = MenuKit.shape(f, "Body", c, nil, 999)
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.fromScale(0.5, 0.5)
	dot.Size = UDim2.fromScale(0.7, 0.7)
	MenuKit.stroke(dot, 2, c:Lerp(MenuKit.C.Edge, 0.5))
	local initial = opts.initial or (type(speciesId) == "string" and string.sub(speciesId, 1, 1)) or "?"
	local t = MenuKit.text(dot, "Initial", initial, 20, MenuKit.C.White, Enum.TextXAlignment.Center)
	t.Size = UDim2.fromScale(1, 1)
	t.TextWrapped = false
	f:SetAttribute("PortraitSource", "drawn")
	return f
end

-- Etoiles de difficulte (MenuStyle.stars) : image « etoile » ou losange dore ; eteintes en gris.
function MenuKit.stars(parent, name, count, max, r, size)
	local row = Instance.new("Frame")
	row.Name = name or "Stars"
	row.BackgroundTransparency = 1
	row.Active = false
	row.ZIndex = zOf(parent) + 1
	place(row, r)
	row.Parent = parent
	local s = size or 16
	for i, on in ipairs(MenuStyle.stars(count, max)) do
		local slot = { x = (i - 1) * (s + 2), y = 0, w = s, h = s }
		local img = UIImageKit.image(row, "Star" .. i, "etoile")
		if img then
			img.AnchorPoint = Vector2.new(0, 0)
			place(img, slot)
			img.ImageTransparency = on and 0 or 0.65
			img.ImageColor3 = on and MenuKit.C.White or Color3.fromRGB(90, 96, 110)
		else
			local d = MenuKit.shape(row, "Star" .. i, on and MenuKit.C.Gold or MenuKit.C.SegOff, slot, 3, 45)
			MenuKit.stroke(d, 1, MenuKit.C.Edge)
		end
	end
	row:SetAttribute("Stars", count or 0)
	return row
end

-- Pastille d'etat (MenuStyle.STATUS) : fond colore arrondi, texte blanc ; cadenas devant pour « locked ».
-- text remplace le texte par defaut (garde court).
function MenuKit.pill(parent, name, kind, r, text)
	local st = MenuStyle.status(kind) or MenuStyle.status("done")
	local p = Instance.new("Frame")
	p.Name = name
	p.BackgroundColor3 = rgb(st.Color)
	p.BorderSizePixel = 0
	p.Active = false
	p.ZIndex = zOf(parent) + 1
	place(p, r)
	p.Parent = parent
	MenuKit.round(p, 999)
	MenuKit.stroke(p, 2, MenuKit.C.Edge)
	MenuSkin.stamp(p) -- identite : tampon d'encre (filet double a l'usure) au lieu d'une capsule
	local h = type(r) == "table" and r.h or 24
	local w = type(r) == "table" and r.w or 120
	local x0 = 6
	local label = text or st.Text
	-- picto d'etat (etat_pret, etat_bloque, etat_termine, amelioration_possible, niveau_max...) devant le mot : 28 px au
	-- moins (il deborde de 2 a 3 px d'une pastille basse). Le mot reste s'il tient ; sinon le picto seul.
	local s = math.max(28, h + 4)
	local pic = st.Image
		and UIImageKit.UIImages.get(st.Image)
		and MenuKit.picto(p, "StatusIcon", st.Image, st.Color, {
			x = -2,
			y = math.floor((h - s) / 2),
			w = s,
			h = s,
		})
	if pic then
		x0 = s
		local need = MenuStyle.textWidth(label, MenuKit.minText()) + 6
		if w - x0 - 4 < need then
			-- place trop courte : picto seul, sur fond transparent (le sens est porte par la silhouette)
			p.BackgroundTransparency = 1
			local stroke = p:FindFirstChildOfClass("UIStroke")
			if stroke then
				stroke.Transparency = 1
			end
			p:SetAttribute("Status", kind)
			p:SetAttribute("IconOnly", true)
			return p
		end
	elseif st.Lock then
		MenuKit.lock(p, "Lock", { x = 4, y = 2, w = h - 4, h = h - 4 })
		x0 = h + 2
	end
	local l = MenuKit.line(p, "Text", label, 16, MenuKit.C.White, Enum.TextXAlignment.Center)
	l.Position = UDim2.fromOffset(x0, 0)
	l.Size = UDim2.new(1, -(x0 + 6), 1, 0)
	p:SetAttribute("Status", kind)
	return p
end

-- Ligne de condition d'un element verrouille : cadenas + phrase courte (une ligne).
function MenuKit.lockLine(parent, name, text, r, size, color)
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundTransparency = 1
	f.Active = false
	f.ZIndex = zOf(parent) + 1
	place(f, r)
	f.Parent = parent
	local h = type(r) == "table" and r.h or 24
	local s = math.min(h, 26)
	MenuKit.lock(f, "Lock", { x = 0, y = math.floor((h - s) / 2), w = s, h = s })
	local l = MenuKit.line(f, "Condition", text, size or 16, color or MenuKit.C.Muted)
	l.Position = UDim2.fromOffset(s + 6, 0)
	l.Size = UDim2.new(1, -(s + 6), 1, 0)
	return f
end

-- Barre n/N en segments (MenuStyle.progress) avec, a droite, l'icone de la recompense et le texte « n/N ».
-- opts = { reward = nom d'image (piece...), rewardColor, text = true, color = Color3 rempli, textSize }
function MenuKit.segBar(parent, name, have, target, r, opts)
	opts = opts or {}
	local info = MenuStyle.progress(have, target)
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundTransparency = 1
	f.Active = false
	f.ZIndex = zOf(parent) + 1
	place(f, r)
	f.Parent = parent
	local W = type(r) == "table" and r.w or 200
	local H = type(r) == "table" and r.h or 18
	local right = W
	if opts.reward then
		local s = H + 6
		MenuKit.icon(
			f,
			"RewardIcon",
			opts.reward,
			opts.rewardColor or Theme.UI.Coin,
			{ x = W - s, y = -3, w = s, h = s }
		)
		right = W - s - 4
	end
	if opts.text ~= false then
		local ts = math.max(MenuKit.minText(), opts.textSize or 16)
		local tw = MenuStyle.textWidth(info.Text, ts) + 4
		local t = MenuKit.line(f, "Count", info.Text, ts, MenuKit.C.Text, Enum.TextXAlignment.Right)
		t.Position = UDim2.fromOffset(right - tw, math.floor((H - ts - 4) / 2))
		t.Size = UDim2.fromOffset(tw, ts + 4)
		right = right - tw - 6
	end
	local track = Instance.new("Frame")
	track.Name = "Track"
	track.BackgroundColor3 = MenuKit.C.Edge
	track.BorderSizePixel = 0
	track.Active = false
	track.ZIndex = f.ZIndex + 1
	track.Position = UDim2.fromOffset(0, 0)
	track.Size = UDim2.fromOffset(math.max(20, right), H)
	track.Parent = f
	MenuKit.round(track, math.floor(H / 2))
	local n = #info.Segments
	local gap = n > 1 and 3 or 0
	local tw = math.max(20, right) - 4
	local segW = (tw - gap * (n - 1)) / n
	local fill = opts.color or (info.Done and MenuKit.C.Green or MenuKit.C.Seg)
	for i, s in ipairs(info.Segments) do
		local x = 2 + (i - 1) * (segW + gap)
		local seg = Instance.new("Frame")
		seg.Name = "Seg" .. i
		seg.BackgroundColor3 = MenuKit.C.SegOff
		seg.BorderSizePixel = 0
		seg.Active = false
		seg.ZIndex = track.ZIndex + 1
		seg.Position = UDim2.fromOffset(math.floor(x), 2)
		seg.Size = UDim2.fromOffset(math.max(2, math.floor(segW)), H - 4)
		seg.Parent = track
		MenuKit.round(seg, 4)
		if s.Fill > 0 then
			local on = Instance.new("Frame")
			on.Name = "Fill"
			on.BackgroundColor3 = fill
			on.BorderSizePixel = 0
			on.Active = false
			on.ZIndex = seg.ZIndex + 1
			on.Size = UDim2.new(s.Fill, 0, 1, 0)
			on.Parent = seg
			MenuKit.round(on, 4)
		end
	end
	f:SetAttribute("Have", info.Have)
	f:SetAttribute("Target", info.Target)
	return f, info
end

-- Valeur en pieces : icone « piece » (ou disque dore) + nombre (deja formate par l'appelant).
function MenuKit.coins(parent, name, text, r, size, color)
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundTransparency = 1
	f.Active = false
	f.ZIndex = zOf(parent) + 1
	place(f, r)
	f.Parent = parent
	local h = type(r) == "table" and r.h or 28
	local s = math.min(h, (size or 18) + 10)
	MenuKit.icon(f, "CoinIcon", "piece", Theme.UI.Coin, { x = 0, y = math.floor((h - s) / 2), w = s, h = s }, nil)
	local l = MenuKit.line(f, "Value", text, size or 18, color or MenuKit.C.Coin)
	l.Position = UDim2.fromOffset(s + 4, 0)
	l.Size = UDim2.new(1, -(s + 4), 1, 0)
	return f, l
end

-- Etat vide illustre : grand medaillon avec icone, « Rien pour le moment », une ligne. kind = cle de MenuStyle.EMPTY.
function MenuKit.empty(parent, name, kind, r, line)
	local e = MenuStyle.empty(kind)
	local f = Instance.new("Frame")
	f.Name = name or "EmptyState"
	f.BackgroundTransparency = 1
	f.Active = false
	f.ZIndex = zOf(parent) + 1
	place(f, r)
	f.Parent = parent
	local W = type(r) == "table" and r.w or 300
	local H = type(r) == "table" and r.h or 160
	local ts = MenuKit.minText()
	local s = math.clamp(H - 2 * (ts + 10) - 12, 36, 84)
	local disc = MenuKit.shape(f, "Disc", MenuKit.C.Deep, { x = math.floor((W - s) / 2), y = 0, w = s, h = s }, 999)
	MenuKit.stroke(disc, 3, MenuKit.C.Edge)
	local ir =
		{ x = math.floor(s * 0.18), y = math.floor(s * 0.18), w = math.floor(s * 0.64), h = math.floor(s * 0.64) }
	if MenuSkin.has("panel") then
		-- identite : medaillon fer a cheval (le disque de cuir est dans l'image) au lieu du disque uni
		disc.BackgroundTransparency = 1
		local st = disc:FindFirstChildOfClass("UIStroke")
		if st then
			st:Destroy()
		end
		MenuSkin.medal(disc, "Medal", { x = 0, y = 0, w = s, h = s })
		ir = MenuSkin.medalInner({ x = 0, y = 0, w = s, h = s })
	end
	MenuKit.icon(disc, "EmptyIcon", e.Image, Theme.UI.CardDull, ir)
	local t = MenuKit.line(f, "EmptyTitle", e.Title, ts + 4, MenuKit.C.Title, Enum.TextXAlignment.Center)
	t.Position = UDim2.fromOffset(0, s + 6)
	t.Size = UDim2.new(1, 0, 0, ts + 10)
	local l = MenuKit.text(f, "EmptyLine", line or e.Line, ts, MenuKit.C.Muted, Enum.TextXAlignment.Center)
	l.Position = UDim2.fromOffset(0, s + ts + 18)
	l.Size = UDim2.new(1, 0, 0, math.max(ts + 6, H - (s + ts + 18)))
	f:SetAttribute("Empty", kind)
	return f
end

-- En-tete de section : petite barre coloree + titre court.
function MenuKit.section(parent, name, text, r, size)
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundTransparency = 1
	f.Active = false
	f.ZIndex = zOf(parent) + 1
	place(f, r)
	f.Parent = parent
	local h = type(r) == "table" and r.h or 28
	local sz = math.min(h, 22)
	local star = MenuSkin.star(f, "Accent", { x = 0, y = math.floor((h - sz) / 2), w = sz, h = sz })
	local gap = 14
	if star then
		gap = sz + 6 -- identite : etoile de sherif en puce de section (repli : barre coloree)
	else
		MenuKit.shape(f, "Accent", MenuKit.C.Coin, { x = 0, y = 4, w = 6, h = math.max(8, h - 8) }, 3)
	end
	local l = MenuKit.line(f, "Text", text, size or 18, MenuKit.C.Title)
	l.Position = UDim2.fromOffset(gap, 0)
	l.Size = UDim2.new(1, -gap, 1, 0)
	return f
end

-- Gros bouton a relief (meme rendu que UiKit.bigButton) : face, levre sombre, bord ; enabled = false -> gris, inactif.
-- Le gestionnaire est branche par l'appelant (un seul par bouton).
function MenuKit.button(parent, name, text, kind, enabled, r, size)
	local colors = Theme.buttonColors(kind, enabled)
	local b = Instance.new("TextButton")
	b.Name = name
	b.Text = text or ""
	b.BackgroundColor3 = rgb(colors.Face)
	b.BorderSizePixel = 0
	b.TextColor3 = MenuKit.C.White
	b.TextScaled = false
	b.TextSize = math.max(MenuKit.minText(), size or 20)
	b.TextWrapped = true
	b.AutoButtonColor = enabled ~= false
	b.Active = enabled ~= false
	b.Font = MenuKit.font("Button")
	b.TextStrokeColor3 = MenuKit.C.Outline
	b.TextStrokeTransparency = Theme.TextStrokeTransparency
	b.ZIndex = zOf(parent) + 1
	place(b, r)
	b.Parent = parent
	MenuKit.round(b, Theme.Radius.Button)
	MenuKit.stroke(b, 2, rgb(colors.Edge))
	local lip = Instance.new("Frame")
	lip.Name = "Lip"
	lip.BackgroundColor3 = rgb(colors.Edge)
	lip.BorderSizePixel = 0
	lip.Active = false
	lip.AnchorPoint = Vector2.new(0, 1)
	lip.Position = UDim2.new(0, 0, 1, 0)
	lip.Size = UDim2.new(1, 0, 0, 5)
	lip.ZIndex = b.ZIndex
	lip.Parent = b
	MenuKit.round(lip, Theme.Radius.Button)
	MenuSkin.button(b) -- identite : bouton-planche
	return b
end

-- Taille de texte d'un bouton qui tient dans sa largeur (une ligne), bornee [min, max].
function MenuKit.fitText(text, width, maxSize)
	local n = math.max(1, utf8.len(tostring(text or "")) or 1)
	local fit = math.floor((width - 12) / (n * 0.62))
	return math.clamp(fit, MenuKit.minText(), math.max(MenuKit.minText(), maxSize or 24))
end

-- Animation d'ouverture courte : echelle 0,94 -> 1 (Theme.OpenTime) ; l'etat final est TOUJOURS force (fin du tween,
-- annule ou non, et filet apres OpenTime + 0,1 s). Sans TweenService : echelle 1 tout de suite.
function MenuKit.popIn(frame)
	local scale
	pcall(function()
		scale = frame:FindFirstChild("OpenScale")
		if not scale then
			scale = Instance.new("UIScale")
			scale.Name = "OpenScale"
			scale.Parent = frame
		end
		scale.Scale = 0.94
	end)
	local function settle()
		pcall(function()
			if scale then
				scale.Scale = 1
			end
		end)
	end
	local ok = pcall(function()
		local tween = game:GetService("TweenService"):Create(
			scale,
			TweenInfo.new(Theme.OpenTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		)
		pcall(function()
			tween.Completed:Connect(settle)
		end)
		tween:Play()
	end)
	if not ok then
		settle()
		return
	end
	pcall(function()
		task.delay(Theme.OpenTime + 0.1, settle)
	end)
end

return MenuKit
