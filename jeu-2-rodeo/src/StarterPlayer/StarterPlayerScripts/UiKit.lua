-- UiKit : briques d'interface communes du client (police, couleurs, contour, coins arrondis, etiquettes, boutons).
-- Habillage seul : aucune regle de jeu ici. Partage par WildRushClient et ses ecrans (ReviveUI, EndScreenUI, HubPanel...).
-- Images Blender (UIImages, lot art4) : UiKit.image / imageOr / icon / chevron / badge / closeImage les posent quand
-- l'id approuve existe ; sinon le dessin en Frame d'origine (repli) est garde a l'identique.
-- Regles de lisibilite (sortie) : cibles tactiles >= 44 px (MIN_TOUCH), texte mis a l'echelle jamais sous 14 px (MIN_TEXT).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Theme = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("Theme"))
local UIImageKit = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("UIImageKit"))
local DeviceProfile = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("DeviceProfile"))

local UiKit = {}

UiKit.MIN_TOUCH = 44
UiKit.MIN_TEXT = 16 -- refonte C2 : aucune police sous 16 px

-- Police minimale de l'appareil (menus interieur) : 16 px, 18 px sur console / televiseur (DeviceProfile).
function UiKit.minText()
	local ok, form = pcall(function()
		return DeviceProfile.fromServices(
			game:GetService("UserInputService"),
			game:GetService("GuiService"),
			workspace.CurrentCamera
		).Form
	end)
	return (ok and form == "TV") and math.max(18, UiKit.MIN_TEXT) or UiKit.MIN_TEXT
end

UiKit.FONT = (function()
	local ok, font = pcall(function()
		return Enum.Font[Theme.Font]
	end)
	return ok and font or Enum.Font.GothamBold
end)()

function UiKit.rgb(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end

UiKit.WHITE = UiKit.rgb(Theme.Palette.White)
UiKit.DARK = UiKit.rgb(Theme.Palette.Outline)

function UiKit.styleText(obj)
	obj.Font = UiKit.FONT
	obj.TextStrokeColor3 = UiKit.DARK
	obj.TextStrokeTransparency = Theme.TextStrokeTransparency
end

function UiKit.round(instance, radius)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = instance
	return corner
end

function UiKit.stroke(instance, thickness, color)
	local s = Instance.new("UIStroke")
	s.Color = color or UiKit.DARK
	s.Thickness = thickness or 2
	s.Parent = instance
	return s
end

-- Texte mis a l'echelle, borne : jamais sous MIN_TEXT (lisible sur telephone), jamais enorme.
function UiKit.limitText(obj, minSize, maxSize)
	local limit = Instance.new("UITextSizeConstraint")
	limit.MinTextSize = math.max(minSize or UiKit.MIN_TEXT, UiKit.minText())
	limit.MaxTextSize = math.max(maxSize or 40, limit.MinTextSize)
	limit.Parent = obj
	return limit
end

-- Etiquette sur fond sombre arrondi (texte blanc a contour).
function UiKit.label(parent, name, text, position, size)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Text = text
	label.Position = position
	label.Size = size
	label.BackgroundColor3 = UiKit.DARK
	label.BackgroundTransparency = 0.15
	label.TextColor3 = UiKit.WHITE
	label.TextScaled = true
	UiKit.styleText(label)
	UiKit.limitText(label)
	label.Parent = parent
	UiKit.round(label, 12)
	return label
end

-- Texte de HUD sans cadre : contour noir de 2 px, taille fixe (donnee par HudLayout).
function UiKit.hudText(parent, name, text, align)
	local label = Instance.new("TextLabel")
	label.Name = name
	label.Text = text
	label.BackgroundTransparency = 1
	label.TextColor3 = UiKit.WHITE
	label.TextScaled = false
	label.TextXAlignment = align or Enum.TextXAlignment.Left
	label.Font = UiKit.FONT
	label.TextStrokeTransparency = 1
	label.Active = false
	UiKit.stroke(label, 2)
	label.Parent = parent
	return label
end

function UiKit.button(parent, name, text, position, size, color)
	local button = Instance.new("TextButton")
	button.Name = name
	button.Text = text
	button.Position = position
	button.Size = size
	button.BackgroundColor3 = color or UiKit.rgb(Theme.Button.Green)
	button.TextColor3 = UiKit.WHITE
	button.TextScaled = true
	UiKit.styleText(button)
	UiKit.limitText(button)
	button.AutoButtonColor = true
	button.Parent = parent
	UiKit.round(button, 14)
	return button
end

-- ===== STYLE UNIQUE DES MENUS (Theme.UI, refonte C2) =====
-- Briques communes a tous les panneaux 2D : panneau bleu-gris arrondi a bord sombre avec ombre douce, bandeau de
-- titre en casse mixte, carte cyan clair, gros bouton a relief deux tons, pastille rouge, chevrons et segments
-- hexagonaux dessines avec des Frame (aucun emoji, aucun asset), icones simples des boutons du bateau.
local UI = Theme.UI
UiKit.UI = {}
for key, c in pairs(UI) do
	UiKit.UI[key] = UiKit.rgb(c)
end

-- Texte de menu a taille FIXE (jamais sous Theme.MinText) avec contour sombre.
function UiKit.text(parent, name, text, size, color, align)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.Text = text or ""
	l.TextScaled = false
	l.TextSize = math.max(Theme.MinText, size or Theme.MinText, UiKit.minText())
	l.TextWrapped = true
	l.TextColor3 = color or UiKit.UI.Text
	l.TextXAlignment = align or Enum.TextXAlignment.Left
	l.TextYAlignment = Enum.TextYAlignment.Center
	UiKit.styleText(l)
	l.Parent = parent
	return l
end

-- Ombre douce : cadre sombre transparent decale sous l'objet (meme arrondi), pose comme frere juste derriere lui.
function UiKit.shadow(obj, radius)
	local s = Instance.new("Frame")
	s.Name = (obj.Name or "Obj") .. "Shadow"
	s.BackgroundColor3 = UiKit.UI.Shadow
	s.BackgroundTransparency = Theme.ShadowTransparency
	s.BorderSizePixel = 0
	s.Active = false
	s.Position = obj.Position + UDim2.fromOffset(0, Theme.ShadowOffset)
	s.Size = obj.Size
	s.AnchorPoint = obj.AnchorPoint
	s.ZIndex = math.max(1, (obj.ZIndex or 1) - 1)
	s.Visible = obj.Visible
	s.Parent = obj.Parent
	UiKit.round(s, radius or Theme.Radius.Panel)
	return s
end

-- Panneau bleu-gris arrondi a bord sombre (toucher bloque : rien ne traverse vers JOUER).
function UiKit.panel(parent, name, color)
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = color or UiKit.UI.Panel
	f.BackgroundTransparency = 0
	f.BorderSizePixel = 0
	f.Active = true
	f.Parent = parent
	UiKit.round(f, Theme.Radius.Panel)
	UiKit.stroke(f, Theme.Stroke.Panel, UiKit.UI.PanelEdge)
	return f
end

-- Carte cyan clair a bord sombre (liste d'avantages, habitats, album, iles).
function UiKit.card(parent, name, color)
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = color or UiKit.UI.Card
	f.BorderSizePixel = 0
	f.Parent = parent
	UiKit.round(f, Theme.Radius.Card)
	UiKit.stroke(f, Theme.Stroke.Card, UiKit.UI.PanelEdge)
	return f
end

-- Bandeau de titre sombre arrondi avec texte cyan epais a contour (« Habitat des Buffle »).
function UiKit.titleBar(parent, name, text, size)
	local bar = Instance.new("Frame")
	bar.Name = name
	bar.BackgroundColor3 = UiKit.UI.PanelDeep
	bar.BorderSizePixel = 0
	bar.Parent = parent
	UiKit.round(bar, Theme.Radius.Card)
	UiKit.stroke(bar, Theme.Stroke.Title, UiKit.UI.PanelEdge)
	local label = UiKit.text(bar, "Text", text, size or 24, UiKit.UI.TitleText, Enum.TextXAlignment.Center)
	label.Size = UDim2.new(1, -16, 1, 0)
	label.Position = UDim2.fromOffset(8, 0)
	label.TextWrapped = false
	label.TextTruncate = Enum.TextTruncate.AtEnd
	return bar, label
end

-- Gros bouton a relief deux tons : levre sombre (Edge) dessous, face claire (Face) dessus. kind = cle de Theme.Buttons.
-- Retourne le TextButton (la levre est son enfant « Lip », derriere la face). Cible >= Theme.MinTouch.
function UiKit.bigButton(parent, name, text, kind, enabled, size)
	local colors = Theme.buttonColors(kind, enabled)
	local b = Instance.new("TextButton")
	b.Name = name
	b.Text = text or ""
	b.BackgroundColor3 = UiKit.rgb(colors.Face)
	b.BorderSizePixel = 0
	b.TextColor3 = UiKit.WHITE
	b.TextScaled = false
	b.TextSize = math.max(Theme.MinText, size or 22, UiKit.minText())
	b.TextWrapped = true
	b.AutoButtonColor = enabled ~= false
	b.Active = enabled ~= false
	UiKit.styleText(b)
	b.Parent = parent
	UiKit.round(b, Theme.Radius.Button)
	UiKit.stroke(b, 2, UiKit.rgb(colors.Edge))
	local lip = Instance.new("Frame")
	lip.Name = "Lip"
	lip.BackgroundColor3 = UiKit.rgb(colors.Edge)
	lip.BorderSizePixel = 0
	lip.Active = false
	lip.AnchorPoint = Vector2.new(0, 1)
	lip.Position = UDim2.new(0, 0, 1, 0)
	lip.Size = UDim2.new(1, 0, 0, 6)
	lip.ZIndex = b.ZIndex
	lip.Parent = b
	UiKit.round(lip, Theme.Radius.Button)
	return b
end

-- Recolore un bouton a relief (etat actif / desactive change sans recreer le bouton).
function UiKit.setButtonKind(b, kind, enabled)
	local colors = Theme.buttonColors(kind, enabled)
	b.BackgroundColor3 = UiKit.rgb(colors.Face)
	b.AutoButtonColor = enabled ~= false
	-- retour v103 : Active suit l'etat (un bouton desactive ne declenche pas Activated). Le bouton RECLAMER du calendrier
	-- reste cliquable parce que CalendarUI remet explicitement Active = true apres setButtonKind (explications au clic).
	b.Active = enabled ~= false
	local lip = b:FindFirstChild("Lip")
	if lip then
		lip.BackgroundColor3 = UiKit.rgb(colors.Edge)
	end
	local stroke = b:FindFirstChildOfClass("UIStroke")
	if stroke then
		stroke.Color = UiKit.rgb(colors.Edge)
	end
end

-- Pastille rouge de notification (coin haut droit du parent).
function UiKit.badge(parent, size)
	local s = size or 18
	local dot = Instance.new("Frame")
	dot.Name = "Badge"
	dot.AnchorPoint = Vector2.new(0.5, 0.5)
	dot.Position = UDim2.new(1, -4, 0, 4)
	dot.Size = UDim2.fromOffset(s, s)
	dot.BackgroundColor3 = UiKit.UI.Badge
	dot.BorderSizePixel = 0
	dot.Visible = false
	dot.Active = false
	dot.ZIndex = (parent.ZIndex or 1) + 3
	dot.Parent = parent
	if UiKit.image(dot, "BadgeImage", "notif_pastille") then
		dot.BackgroundTransparency = 1 -- image de pastille (sa visibilite suit toujours celle du cadre « Badge »)
		return dot
	end
	UiKit.round(dot, math.floor(s / 2))
	UiKit.stroke(dot, 2, UiKit.WHITE)
	return dot
end

-- Barre pleine (rectangle, losange, cercle) : brique des dessins ci-dessous. pos/size en UDim2, rot en degres.
local function shape(parent, name, color, pos, size, rot, radius)
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = color
	f.BorderSizePixel = 0
	f.Active = false
	f.AnchorPoint = Vector2.new(0.5, 0.5)
	f.Position = pos
	f.Size = size
	f.Rotation = rot or 0
	f.ZIndex = (parent.ZIndex or 1) + 1
	f.Parent = parent
	if radius then
		UiKit.round(f, radius)
	end
	return f
end
UiKit.shape = shape

UiKit.UIImages = UIImageKit.UIImages
-- Image Blender approuvee (UIImageKit.image) ou nil : l'appelant garde son dessin.
UiKit.image = UIImageKit.image
UiKit.closeImage = UIImageKit.closeImage

-- Image si elle existe, sinon forme pleine (shape) : meme nom, meme place. Retour : instance, true si c'est l'image.
function UiKit.imageOr(parent, name, imageName, color, pos, size, rot, radius)
	local img = UiKit.image(parent, name, imageName, pos, size)
	if img then
		return img, true
	end
	return shape(parent, name, color, pos, size, rot, radius), false
end

-- Chevron dessine (« < » ou « > ») : deux barres epaisses tournees, aucune police requise. dir = -1 (gauche) ou 1.
function UiKit.chevron(parent, dir, color)
	local holder = Instance.new("Frame")
	holder.Name = dir < 0 and "ChevronLeft" or "ChevronRight"
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromScale(0.5, 0.6)
	holder.ZIndex = (parent.ZIndex or 1) + 1
	holder.Parent = parent
	if UiKit.image(holder, "Arrow", dir < 0 and "fleche_gauche" or "fleche_droite") then
		return holder
	end
	local c = color or UiKit.WHITE
	local x = dir < 0 and 0.42 or 0.58
	shape(holder, "Top", c, UDim2.fromScale(x, 0.3), UDim2.fromScale(0.9, 0.2), dir < 0 and -45 or 45, 3)
	shape(holder, "Bottom", c, UDim2.fromScale(x, 0.7), UDim2.fromScale(0.9, 0.2), dir < 0 and 45 or -45, 3)
	return holder
end

-- Segment hexagonal (barre de niveau de l'habitat) : rectangle + deux losanges aux extremites (pointes).
function UiKit.hexSegment(parent, name, filled, pos, size)
	local color = filled and UiKit.UI.Segment or UiKit.UI.SegmentOff
	local seg = Instance.new("Frame")
	seg.Name = name
	seg.BackgroundColor3 = color
	seg.BorderSizePixel = 0
	seg.Active = false
	seg.Position = pos
	seg.Size = size
	seg.Parent = parent
	for i, x in ipairs({ 0, 1 }) do
		local tip = Instance.new("Frame")
		tip.Name = i == 1 and "TipL" or "TipR"
		tip.BackgroundColor3 = color
		tip.BorderSizePixel = 0
		tip.Active = false
		tip.AnchorPoint = Vector2.new(0.5, 0.5)
		tip.Position = UDim2.fromScale(x, 0.5)
		tip.Size = UDim2.fromScale(0.7071, 0.7071)
		tip.SizeConstraint = Enum.SizeConstraint.RelativeYY
		tip.Rotation = 45
		tip.ZIndex = seg.ZIndex
		tip.Parent = seg
	end
	return seg
end

-- Icones des boutons du bateau : image Blender (UiKit.IconImages) si approuvee, sinon dessin en Frame (formes simples,
-- aucun emoji) dans un carre parent.
local ICONS = {}
function ICONS.Zoo(p) -- maison d'enclos : toit (losange), murs, porte
	shape(p, "Roof", Color3.fromRGB(70, 60, 56), UDim2.fromScale(0.5, 0.36), UDim2.fromScale(0.5, 0.5), 45, 4)
	shape(p, "Wall", Color3.fromRGB(250, 236, 200), UDim2.fromScale(0.5, 0.64), UDim2.fromScale(0.62, 0.42), 0, 4)
	shape(p, "Door", Color3.fromRGB(150, 96, 56), UDim2.fromScale(0.5, 0.72), UDim2.fromScale(0.2, 0.26), 0, 3)
end
function ICONS.Missions(p) -- bloc-notes : planche, feuille, pince, coche verte
	shape(p, "Board", Color3.fromRGB(52, 104, 176), UDim2.fromScale(0.5, 0.54), UDim2.fromScale(0.62, 0.74), 0, 5)
	shape(p, "Sheet", Color3.fromRGB(246, 240, 222), UDim2.fromScale(0.5, 0.57), UDim2.fromScale(0.48, 0.58), 0, 3)
	shape(p, "Clip", Color3.fromRGB(170, 176, 188), UDim2.fromScale(0.5, 0.2), UDim2.fromScale(0.3, 0.12), 0, 3)
	shape(p, "CheckA", Color3.fromRGB(76, 184, 92), UDim2.fromScale(0.42, 0.6), UDim2.fromScale(0.18, 0.08), 45, 2)
	shape(p, "CheckB", Color3.fromRGB(76, 184, 92), UDim2.fromScale(0.56, 0.55), UDim2.fromScale(0.3, 0.08), -50, 2)
end
function ICONS.Collection(p) -- photo : cadre blanc, ciel, colline, soleil
	shape(p, "Frame", Color3.fromRGB(250, 250, 250), UDim2.fromScale(0.5, 0.52), UDim2.fromScale(0.72, 0.6), -6, 4)
	shape(p, "Sky", Color3.fromRGB(120, 200, 240), UDim2.fromScale(0.5, 0.48), UDim2.fromScale(0.58, 0.4), -6, 2)
	shape(p, "Hill", Color3.fromRGB(110, 180, 80), UDim2.fromScale(0.52, 0.6), UDim2.fromScale(0.58, 0.16), -6, 2)
	shape(p, "Sun", Color3.fromRGB(255, 214, 64), UDim2.fromScale(0.36, 0.4), UDim2.fromScale(0.14, 0.14), 0, 999)
end
function ICONS.Map(p) -- carte pliee : trois volets, chemin, epingle rouge
	shape(p, "PanelA", Color3.fromRGB(236, 214, 150), UDim2.fromScale(0.3, 0.52), UDim2.fromScale(0.24, 0.66), -4, 2)
	shape(p, "PanelB", Color3.fromRGB(206, 184, 124), UDim2.fromScale(0.5, 0.5), UDim2.fromScale(0.24, 0.66), 4, 2)
	shape(p, "PanelC", Color3.fromRGB(236, 214, 150), UDim2.fromScale(0.7, 0.52), UDim2.fromScale(0.24, 0.66), -4, 2)
	shape(p, "Path", Color3.fromRGB(110, 170, 80), UDim2.fromScale(0.5, 0.62), UDim2.fromScale(0.56, 0.07), -18, 2)
	shape(p, "Pin", Color3.fromRGB(226, 60, 50), UDim2.fromScale(0.64, 0.36), UDim2.fromScale(0.18, 0.18), 0, 999)
end
function ICONS.Shop(p) -- sac : corps dore, anse, piece
	shape(p, "Handle", Color3.fromRGB(150, 96, 56), UDim2.fromScale(0.5, 0.32), UDim2.fromScale(0.36, 0.3), 0, 999)
	shape(p, "Hole", Color3.fromRGB(78, 98, 120), UDim2.fromScale(0.5, 0.34), UDim2.fromScale(0.2, 0.18), 0, 999)
	shape(p, "Bag", Color3.fromRGB(240, 186, 52), UDim2.fromScale(0.5, 0.62), UDim2.fromScale(0.62, 0.48), 0, 6)
	shape(p, "Coin", Color3.fromRGB(255, 236, 140), UDim2.fromScale(0.5, 0.63), UDim2.fromScale(0.2, 0.2), 0, 999)
end
function ICONS.Calendar(p) -- calendrier : feuille blanche, bandeau rouge, anneaux, case du jour doree
	shape(p, "Sheet", Color3.fromRGB(250, 248, 240), UDim2.fromScale(0.5, 0.56), UDim2.fromScale(0.68, 0.62), 0, 5)
	shape(p, "Band", Color3.fromRGB(214, 70, 60), UDim2.fromScale(0.5, 0.32), UDim2.fromScale(0.68, 0.16), 0, 4)
	shape(p, "RingL", Color3.fromRGB(70, 60, 56), UDim2.fromScale(0.36, 0.22), UDim2.fromScale(0.07, 0.16), 0, 3)
	shape(p, "RingR", Color3.fromRGB(70, 60, 56), UDim2.fromScale(0.64, 0.22), UDim2.fromScale(0.07, 0.16), 0, 3)
	shape(p, "DayA", Color3.fromRGB(190, 196, 206), UDim2.fromScale(0.34, 0.54), UDim2.fromScale(0.12, 0.1), 0, 2)
	shape(p, "DayB", Color3.fromRGB(190, 196, 206), UDim2.fromScale(0.5, 0.54), UDim2.fromScale(0.12, 0.1), 0, 2)
	shape(p, "Today", Color3.fromRGB(255, 200, 50), UDim2.fromScale(0.66, 0.54), UDim2.fromScale(0.12, 0.1), 0, 2)
	shape(p, "DayC", Color3.fromRGB(190, 196, 206), UDim2.fromScale(0.34, 0.72), UDim2.fromScale(0.12, 0.1), 0, 2)
	shape(p, "DayD", Color3.fromRGB(190, 196, 206), UDim2.fromScale(0.5, 0.72), UDim2.fromScale(0.12, 0.1), 0, 2)
end
UiKit.IconKinds = { "Zoo", "Missions", "Collection", "Map", "Shop", "Calendar" }
-- Image Blender de chaque icone du bateau (UIImages.Icons) ; le dessin ICONS reste le repli.
-- (Calendar : aucune image Blender approuvee -> dessin ICONS.Calendar)
UiKit.IconImages = { Zoo = "zoo_maison", Missions = "missions", Collection = "album", Map = "carte", Shop = "boutique" }

-- Dessine l'icone `kind` dans parent (carre « Icon » centre). Retourne le cadre de l'icone.
function UiKit.icon(parent, kind)
	local holder = Instance.new("Frame")
	holder.Name = "Icon"
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.Size = UDim2.fromScale(1, 1)
	holder.SizeConstraint = Enum.SizeConstraint.RelativeXX
	holder.ZIndex = (parent.ZIndex or 1) + 1
	holder.Parent = parent
	local imageName = UiKit.IconImages[kind] or kind
	if UiKit.image(holder, "Image", imageName) then
		holder:SetAttribute("IconSource", "image")
		return holder
	end
	local draw = ICONS[kind]
	if draw then
		draw(holder)
	end
	holder:SetAttribute("IconSource", "drawn")
	return holder
end

-- Animation d'ouverture courte (Theme.OpenTime) : le panneau grossit de 92 % a 100 %. Sans TweenService : rien.
-- Retour v98 S3 : l'etat FINAL est toujours force (UiKit.settle a la fin du tween, annule ou non ; l'ecran de fin le
-- force aussi a chaque image apres Theme.OpenTime) : un panneau ne reste jamais a moitie ouvert ni semi-transparent.
function UiKit.popIn(frame)
	pcall(function()
		local scale = frame:FindFirstChild("OpenScale")
		if not scale then
			scale = Instance.new("UIScale")
			scale.Name = "OpenScale"
			scale.Parent = frame
		end
		scale.Scale = 0.92
		local tween = game:GetService("TweenService"):Create(
			scale,
			TweenInfo.new(Theme.OpenTime, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		)
		-- Completed part aussi quand le tween est annule (second appel) : l'etat final est alors force
		pcall(function()
			tween.Completed:Connect(function()
				UiKit.settle(frame)
			end)
		end)
		tween:Play()
	end)
end

-- Etat final d'un panneau ouvert : echelle 1 ; fond remis a sa transparence d'arret si le panneau la declare
-- (attribut « OpaqueBg », 0 = plein ; sans attribut, le fond n'est pas touche). Idempotent.
function UiKit.settle(frame)
	pcall(function()
		local scale = frame:FindFirstChild("OpenScale")
		if scale then
			scale.Scale = 1
		end
		local bg = frame:GetAttribute("OpaqueBg")
		if type(bg) == "number" then
			frame.BackgroundTransparency = bg
		end
	end)
end

-- Zone sure de l'ecran en pixels (ScreenGui IgnoreGuiInset = true) : { top, left, right, bottom }. top = barre Roblox
-- (GetGuiInset, zones sures, TopbarInset) ; 58 px par defaut si rien n'est lisible (banc d'essai, Studio sans barre).
UiKit.DEFAULT_TOP = 58
function UiKit.insets()
	local top, left, right, bottom = 0, 0, 0, 0
	local ok, gs = pcall(function()
		return game:GetService("GuiService")
	end)
	if ok and gs then
		pcall(function()
			local topLeft, bottomRight = gs:GetGuiInset()
			top, left, right = topLeft.Y, topLeft.X, bottomRight.X
			bottom = math.max(bottom, bottomRight.Y)
		end)
		pcall(function()
			local safe = gs:GetSafeZoneOffsets()
			if type(safe) == "table" then
				top = math.max(top, tonumber(safe.top) or 0)
				left = math.max(left, tonumber(safe.left) or 0)
				right = math.max(right, tonumber(safe.right) or 0)
			end
		end)
		pcall(function() -- barre Roblox (nouvelle interface) : hauteur reelle de la zone de ses boutons
			local bar = gs.TopbarInset
			if bar and bar.Max then
				top = math.max(top, bar.Max.Y)
			end
		end)
	end
	if top <= 0 then
		top = UiKit.DEFAULT_TOP
	end
	local insets = { top = top, left = left, right = right, bottom = bottom }
	-- console / TV (DeviceProfile, IsTenFootInterface) : marge de securite de 5 % par bord ajoutee (bords rognes par
	-- certains televiseurs) ; telephone, tablette et PC : insets Roblox seuls (aucun changement)
	local okP, safe = pcall(function()
		local camera = workspace.CurrentCamera
		local profile = DeviceProfile.fromServices(game:GetService("UserInputService"), gs, camera)
		if profile.SafeMargin <= 0 then
			return nil
		end
		return DeviceProfile.safeInsets(insets, profile.ViewW, profile.ViewH, profile)
	end)
	return okP and safe or insets
end

-- Pose un rectangle pixel { x, y, w, h } (HudLayout) sur un GuiObject.
function UiKit.place(obj, r)
	obj.Position = UDim2.fromOffset(r.x, r.y)
	obj.Size = UDim2.fromOffset(r.w, r.h)
end

return UiKit
