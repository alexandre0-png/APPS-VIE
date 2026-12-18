--!nocheck
-- Tests Lune : ENCLOS CLIQUABLES (D1) et NOUVEAU sur les variantes (D2). Voir obsidian-studio/Jeux/
-- Jeu-2-Rodeo-IMPL-ENCLOS-CLIC.md. Logique pure (PenPickRules, VariantSeen, NewBadgeRules, ZooUIModel, AlbumModel) et
-- module client PenSelect sur de vrais Instances de @lune/roblox (sans moteur : le rayon et la camera sont factices).
-- L'ecran ZooUI ouvert par OpenPen est rejoue sur faux Instances dans tests/runtime.luau (« enclos-clic : ... »).
-- NON VERIFIE dans Studio : rayon physique reel, Highlight rendu, BillboardGui, selection native de la manette.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local W = "../src/ReplicatedStorage/WildRush/"
local Rules = require(W .. "PenPickRules")
local VariantSeen = require(W .. "VariantSeen")
local NewBadgeRules = require(W .. "NewBadgeRules")
local ZooUIModel = require(W .. "ZooUIModel")
local AlbumModel = require(W .. "AlbumModel")
local Variants = require(W .. "Variants")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- 1. GESTES ET INTERFACE ---------------------------------------------------------------------------------------------
check("toucher bref et immobile = clic", Rules.isTap(100, 100, 0, 104, 103, 0.2))
check("glisser (> 14 px) = pas un clic", not Rules.isTap(100, 100, 0, 130, 100, 0.2))
check("appui long = pas un clic", not Rules.isTap(100, 100, 0, 100, 100, 0.9))
check(
	"valeurs invalides = pas un clic",
	not Rules.isTap(0 / 0, 0, 0, 0, 0, 0.1) and not Rules.isTap(nil, 0, 0, 0, 0, 0)
)

local function guiObj(class, props)
	local o = { Visible = true, BackgroundTransparency = 1 }
	for k, v in pairs(props or {}) do
		o[k] = v
	end
	o.IsA = function(_, c)
		return c == class or (c == "GuiButton" and (class == "TextButton" or class == "ImageButton"))
	end
	return o
end
check("bouton sous le doigt : bloque la scene", Rules.guiBlocks({ guiObj("TextButton") }))
check("panneau opaque : bloque", Rules.guiBlocks({ guiObj("Frame", { BackgroundTransparency = 0.1 }) }))
check("zone de saisie : bloque", Rules.guiBlocks({ guiObj("TextBox") }))
check(
	"cadre transparent / objet cache : ne bloque pas",
	not Rules.guiBlocks({ guiObj("Frame"), guiObj("TextButton", { Visible = false }) })
)
check("rien sous le doigt : ne bloque pas", not Rules.guiBlocks({}) and not Rules.guiBlocks(nil))

-- 2. CONTENU D'UN ENCLOS -----------------------------------------------------------------------------------------------
do
	local a = Rules.info({ Kind = "animal", Species = "Zebra", Level = 3, Slot = 2 })
	check("enclos capture -> ecran d'habitat de l'espece", a.Kind == "animal" and a.Species == "Zebra" and a.Slot == 2)
	local l = Rules.info({ Kind = "locked", Species = "Giraffe", Slot = 5 })
	local text = l.Lines[1]
	check("enclos verrouille : titre « ??? »", l.Kind == "locked" and l.Title == "???" and l.Species == nil)
	check(
		"enclos verrouille : condition ile / niveau / distance",
		text:find("Débloque cette espèce", 1, true) == 1
			and text:find("Savane", 1, true) ~= nil
			-- volet ecritures : « niveau » (glossaire), milliers et unite a espace insecable
			and text:find("niveau 3", 1, true) ~= nil
			-- equilibrage v112 (T2) : la Girafe arrive a 1 300 m (avant 1 000 m) : SpawnProgression.Table.Giraffe.MinDist
			and text:find("1 300 m", 1, true) ~= nil
	)
	local leak = false
	for _, v in ipairs(Variants.List.Giraffe or {}) do
		if text:find(v.Name, 1, true) then
			leak = true
		end
	end
	check("enclos verrouille : ni le nom de l'espece ni une variante", not leak and not text:find("irafe", 1, true))
	check("espece inconnue : condition generique", Rules.unlockText("Inconnue"):find("Débloque", 1, true) == 1)
	local f = Rules.info({ Kind = "free", Slot = 9 })
	check("parcelle libre", f.Kind == "free" and f.Title == "Parcelle libre" and #f.Lines == 1)
	check("attributs absents -> parcelle libre", Rules.info(nil).Kind == "free")
	check("enclos animal sans espece -> libre", Rules.info({ Kind = "animal" }).Kind == "free")
	local sx, sy, sz = Rules.pickSize(20, 1, 18)
	check("piece de selection : hauteur minimale", sx == 20 and sy == Rules.MIN_HEIGHT and sz == 18)
end

-- 3. MANETTE ET SURBRILLANCE (regles) -----------------------------------------------------------------------------------
check(
	"cycle : depart sur le premier (R1) ou le dernier (L1)",
	Rules.cycle(4, nil, 1) == 1 and Rules.cycle(4, nil, -1) == 4
)
check("cycle : boucle", Rules.cycle(4, 4, 1) == 1 and Rules.cycle(4, 1, -1) == 4 and Rules.cycle(4, 2, 1) == 3)
check("cycle : aucun enclos", Rules.cycle(0, nil, 1) == nil)
do
	local st = { Armed = true }
	local steps = {}
	for _, x in ipairs({ 0.2, 0.7, 0.9, 0.8, 0.1, -0.75, -0.9, 0 }) do
		table.insert(steps, Rules.stickStep(st, x))
	end
	check("stick droit : un cran par poussee", table.concat(steps, ",") == "0,1,0,0,0,-1,0,0")
end
do
	local A, B, C = {}, {}, {}
	check(
		"surbrillance : enclos ouvert tant que son panneau l'est",
		Rules.highlightTarget({ PanelOpen = true, Opened = A, Pad = B, Hover = C, CanPick = false }) == A
	)
	check(
		"surbrillance : autre panneau ouvert -> rien",
		Rules.highlightTarget({ PanelOpen = true, Opened = nil, Hover = C, CanPick = true }) == nil
	)
	check("surbrillance : manette avant survol", Rules.highlightTarget({ CanPick = true, Pad = B, Hover = C }) == B)
	check("surbrillance : survol", Rules.highlightTarget({ CanPick = true, Hover = C }) == C)
	check("surbrillance : course / transition -> rien", Rules.highlightTarget({ CanPick = false, Hover = C }) == nil)
end

-- 4. VARIANTES VUES (D2b) ---------------------------------------------------------------------------------------------
do
	local st = VariantSeen.new()
	check("avant la premiere vue : jamais NOUVEAU", #VariantSeen.unseen(st, { "Buffalo_Dore" }, "Buffalo") == 0)
	VariantSeen.observe(st, { "Buffalo_Base", "Zebra_Base" })
	check(
		"reference : ce qui est possede au chargement est vu",
		#VariantSeen.unseen(st, { "Buffalo_Base" }, "Buffalo") == 0
	)
	local owned = { "Buffalo_Base", "Zebra_Base", "Buffalo_Dore", "Buffalo_Roux" }
	VariantSeen.observe(st, owned) -- deuxieme vue Progress : la reference ne bouge plus
	local u = VariantSeen.unseen(st, owned, "Buffalo")
	check(
		"variantes capturees ensuite = NOUVEAU (ordre de l'enclos)",
		#u == 2 and u[1] == "Buffalo_Roux" and u[2] == "Buffalo_Dore"
	)
	check("autre espece non touchee", #VariantSeen.unseen(st, owned, "Zebra") == 0)
	check(
		"variante non possedee : jamais NOUVEAU",
		not VariantSeen.isNew(st, VariantSeen.setOf(owned), "Buffalo_Soleil")
	)
	local fresh = VariantSeen.consume(st, owned, "Buffalo")
	check("ouverture : rend la liste qui etait nouvelle", #fresh == 2)
	check("ouverture : plus rien de nouveau ensuite", not VariantSeen.hasNew(st, owned, "Buffalo"))
end

-- 5. NOUVEAU EN COURSE (D2a) ------------------------------------------------------------------------------------------
do
	local owned = NewBadgeRules.ownedSet({ "Buffalo" })
	local vs = NewBadgeRules.variantSet({ "Buffalo_Base", "Buffalo_Roux" })
	local function t(sp, id, info)
		return NewBadgeRules.textFor(sp, id, owned, vs, true, info)
	end
	check("espece jamais capturee : NOUVEAU", t("Zebra", "Zebra_Base") == "NOUVEAU")
	check("espece capturee, variante nouvelle : NOUVELLE VARIANTE", t("Buffalo", "Buffalo_Dore") == "NOUVELLE VARIANTE")
	check(
		"variante deja possedee : aucune etiquette",
		t("Buffalo", "Buffalo_Roux") == nil and t("Buffalo", "Buffalo_Base") == nil
	)
	check(
		"monture / boss / fantome : aucune etiquette",
		t("Buffalo", "Buffalo_Dore", { Mount = true }) == nil and t("Zebra", "Zebra_Base", { Boss = true }) == nil
	)
	check("collection pas encore recue : rien", NewBadgeRules.textFor("Zebra", "Zebra_Base", {}, vs, false) == nil)
	check("id d'une autre espece : rien", t("Buffalo", "Zebra_Dore") == nil and t("Buffalo", nil) == nil)
	local old = NewBadgeRules.variantSet({})
	check(
		"ancienne sauvegarde (espece sans variante listee) : la base n'est pas nouvelle",
		NewBadgeRules.textFor("Buffalo", "Buffalo_Base", owned, old, true) == nil
			and NewBadgeRules.textFor("Buffalo", "Buffalo_Dore", owned, old, true) == "NOUVELLE VARIANTE"
	)
	NewBadgeRules.addVariant(vs, "Buffalo_Dore")
	check("capture en course : l'etiquette disparait aussitot", t("Buffalo", "Buffalo_Dore") == nil)
	check("texte court, meme rouge", #NewBadgeRules.VARIANT_TEXT <= 18 and NewBadgeRules.COLOR[1] == 230)
end

-- 6. HABITAT ET ALBUM (D2c, D2d) ----------------------------------------------------------------------------------------
do
	local chips = ZooUIModel.variantChips({ "Buffalo_Dore", "Buffalo_Base" }, "Buffalo", { "Buffalo_Dore" })
	check(
		"habitat : variantes possedees seulement, base d'abord, NOUVEAU sur la nouvelle",
		#chips == 2 and chips[1].Id == "Buffalo_Base" and not chips[1].New and chips[2].New
	)
	local legacy = ZooUIModel.variantChips({}, "Zebra", nil)
	check("habitat : espece sans variante listee -> la base", #legacy == 1 and legacy[1].Id == "Zebra_Base")
	check(
		"habitat : prochaine amelioration",
		ZooUIModel.nextPerkText({ Rows = { { State = "next", Level = 4, Text = "Abri" } } })
			== "Prochaine amélioration (niv. 4) : Abri" -- volet ecritures : « niv. » au lieu de « Lv »
	)
	check("habitat : niveau max", ZooUIModel.nextPerkText({ Rows = {} }):find("débloqués", 1, true) ~= nil)
	local entries = AlbumModel.entries({ Discovered = { "Buffalo" }, Variants = { "Buffalo_Base", "Buffalo_Dore" } })
	local buffalo, lion
	for _, e in ipairs(entries) do
		if e.Id == "Buffalo" then
			buffalo = e
		elseif e.Id == "Lion" then
			lion = e
		end
	end
	local rows = AlbumModel.variantRows(buffalo, { Buffalo_Dore = true, Buffalo_Soleil = true })
	local newCount, newOwned = 0, true
	for _, r in ipairs(rows) do
		if r.New then
			newCount += 1
			newOwned = newOwned and r.Owned
		end
	end
	check(
		"album : NOUVEAU sur la variante possedee pas encore vue, jamais sur une non possedee",
		newCount == 1 and newOwned
	)
	local revealed = false
	for _, r in ipairs(AlbumModel.variantRows(lion, nil)) do
		if r.Owned or r.Badge ~= nil or r.Name ~= AlbumModel.UNKNOWN_NAME then
			revealed = true
		end
	end
	check(
		"album : espece non capturee = silhouettes « ? » sans rarete",
		lion ~= nil and not lion.Captured and not revealed
	)
end

-- 7. MODULE CLIENT PenSelect (vrais Instances Lune, rayon factice) --------------------------------------------------
local function loadPenSelect()
	local src = fs.readFile("src/StarterPlayer/StarterPlayerScripts/PenSelect.lua")
	local env = setmetatable({
		Instance = roblox.Instance,
		Vector3 = roblox.Vector3,
		Vector2 = roblox.Vector2,
		UDim2 = roblox.UDim2,
		Color3 = roblox.Color3,
		CFrame = roblox.CFrame,
		Enum = roblox.Enum,
		require = function(path)
			return require(W .. path:match("[^/]+$"))
		end,
	}, { __index = _G })
	return luau.load(src, { debugName = "PenSelect", environment = env })()
end
local PenSelect = loadPenSelect()

local function newWorld()
	local w = { clock = 0, opened = {}, canPick = true, inHub = true, panel = false, gui = {}, synced = 0 }
	w.owned = { "Buffalo_Base" }
	local boat = roblox.Instance.new("Model")
	boat.Name = "Boat1"
	local function pen(slot, kind, species)
		local m = roblox.Instance.new("Model")
		m.Name = "Pen"
		m:SetAttribute("Kind", kind)
		m:SetAttribute("Slot", slot)
		m:SetAttribute("Level", kind == "animal" and 2 or 0)
		if species then
			m:SetAttribute("Species", species)
		end
		m.Parent = boat
		return m
	end
	w.pens = {
		pen(3, "free"),
		pen(1, "animal", "Buffalo"),
		pen(2, "locked", "Giraffe"),
	}
	local function animal(id, slot)
		local a = roblox.Instance.new("Model")
		a.Name = "Buffalo"
		a:SetAttribute("AnimalName", "Buffalo")
		a:SetAttribute("HubPen", roblox.Vector3.new(slot * 100, 0, 0))
		a:SetAttribute("VariantId", id)
		local p = roblox.Instance.new("Part")
		p.Parent = a
		a.Parent = boat
		return a
	end
	w.animals = { animal("Buffalo_Base", 1), animal("Buffalo_Dore", 1) }
	w.boat = boat
	w.holder = roblox.Instance.new("Folder")
	w.screen = roblox.Instance.new("ScreenGui")
	w.casts = 0
	local deps = {
		now = function()
			return w.clock
		end,
		canPick = function()
			return w.canPick and not w.panel
		end,
		inHub = function()
			return w.inHub
		end,
		isPanelOpen = function()
			return w.panel
		end,
		open = function(info)
			table.insert(w.opened, info)
			w.panel = true
		end,
		getVariants = function()
			return w.owned
		end,
		guiAt = function(x, y)
			return w.gui[x .. "," .. y] or {}
		end,
		boat = function()
			return w.boat
		end,
		folderParent = function()
			return w.holder
		end,
		boxOf = function(p)
			local slot = p:GetAttribute("Slot") or 0
			return roblox.CFrame.new(slot * 100, 2, 0), roblox.Vector3.new(20, 3, 20)
		end,
		camera = function()
			return {
				ScreenPointToRay = function(_, x, y)
					return { Origin = roblox.Vector3.new(x, y, 50), Direction = roblox.Vector3.new(0, 0, -1) }
				end,
				WorldToViewportPoint = function(_, p)
					return roblox.Vector3.new(p.X, 300, 0)
				end,
			}
		end,
		makeParams = function(folder)
			return { Folder = folder }
		end,
		raycast = function(origin, dir, params)
			w.casts += 1
			-- rayon factice : x = 100 x Slot vise ; ne voit que les pieces du dossier filtre (Include)
			for _, part in ipairs(params.Folder:GetChildren()) do
				local slot = part:GetAttribute("PenSlot")
				if slot and slot * 100 == origin.X then
					assert(dir.Magnitude >= Rules.RAY_LENGTH - 1)
					return { Instance = part }
				end
			end
			return nil
		end,
		sync = function()
			w.synced += 1
		end,
		gui = w.screen,
		Instance = {
			new = function(class)
				if class == "TextButton" then
					-- faux bouton : Lune n'a pas d'evenements (Activated) ; le reste est un vrai Instance
					local real = roblox.Instance.new("TextButton")
					local fake = { _real = real, Visible = false, Name = "", Fire = nil }
					fake.Activated = {
						Connect = function(_, fn)
							rawset(fake, "Fire", fn)
						end,
					}
					return setmetatable(fake, {
						__newindex = function(t, k, v)
							if k == "Visible" or k == "Position" or k == "Name" or k == "Parent" then
								rawset(t, k, v)
							else
								real[k] = v
							end
						end,
					})
				end
				return roblox.Instance.new(class)
			end,
		},
	}
	w.sel = PenSelect.new(deps)
	return w
end

local function tap(w, x, y, kind, dt, dx)
	local input = { UserInputType = kind or "MouseButton1", Position = roblox.Vector3.new(x, y, 0) }
	w.sel:OnInputBegan(input, false)
	w.clock += dt or 0.1
	local up = { UserInputType = input.UserInputType, Position = roblox.Vector3.new(x + (dx or 0), y, 0) }
	return w.sel:OnInputEnded(up, false)
end

local function highlights(w)
	local n, enabled = 0, 0
	for _, d in ipairs(w.holder:GetDescendants()) do
		if d.ClassName == "Highlight" then
			n += 1
			if d.Enabled then
				enabled += 1
			end
		end
	end
	return n, enabled
end

do
	local w = newWorld()
	VariantSeen.shared.Ready, VariantSeen.shared.Seen = false, {}
	VariantSeen.observe(VariantSeen.shared, { "Buffalo_Base" })
	w.owned = { "Buffalo_Base", "Buffalo_Dore" } -- Dore capturee pendant la session
	w.sel:Step(0.016)
	local folder = w.holder:FindFirstChild(PenSelect.FOLDER)
	local parts = folder and folder:GetChildren() or {}
	local okParts = #parts == 3
	for _, p in ipairs(parts) do
		okParts = okParts
			and p.Transparency == 1
			and p.CanCollide == false
			and p.CanTouch == false
			and p.CanQuery == true
			and p.Anchored == true
			and p.Size.Y >= Rules.MIN_HEIGHT
	end
	check("une piece de selection invisible par enclos (CanQuery seule, ni collision ni contact)", okParts)
	check(
		"pieces hors du bateau (aucune piece ajoutee au modele du serveur)",
		w.boat:FindFirstChild("PenPick", true) == nil
	)
	check("enclos tries par Slot (cycle stable)", w.sel.pens[1]:GetAttribute("Slot") == 1)

	-- T4 (retours v112) : plus AUCUNE etiquette « NOUVEAU » dans les enclos, meme sur une variante pas encore vue
	-- (avant D2b : etiquette rouge sur la nouvelle variante) ; le badge reste sur l'ecran d'habitat (info.Fresh) et l'album
	local dore, base = w.animals[2], w.animals[1]
	local function anyBillboard(m)
		for _, d in ipairs(m:GetDescendants()) do
			if d.ClassName == "BillboardGui" then
				return true
			end
		end
		return false
	end
	check(
		"T4 : aucune etiquette NOUVEAU sur la nouvelle variante dans l'enclos",
		dore:FindFirstChild(PenSelect.LABEL) == nil and not anyBillboard(dore)
	)
	check("T4 : rien non plus sur une variante deja vue", base:FindFirstChild(PenSelect.LABEL) == nil)

	-- interface touchee : rien n'est transmis (ni rayon, ni ouverture)
	w.gui["100,50"] = { guiObj("TextButton") }
	local casts = w.casts
	check("clic sur un bouton de l'interface : aucun enclos ouvert", tap(w, 100, 50) == nil and #w.opened == 0)
	check("clic sur l'interface : aucun rayon lance", w.casts == casts)
	w.sel:OnInputBegan({ UserInputType = "MouseButton1", Position = roblox.Vector3.new(100, 60, 0) }, true)
	check("clic deja traite par Roblox (processed) : ignore", w.sel.down == nil)
	check("glisser : pas d'ouverture", tap(w, 100, 60, "Touch", 0.1, 40) == nil and #w.opened == 0)
	check("clic dans le vide : rien", tap(w, 999, 60) == nil and #w.opened == 0)

	-- survol souris : une seule surbrillance
	w.sel:OnInputChanged({ UserInputType = "MouseMovement", Position = roblox.Vector3.new(200, 80, 0) })
	w.sel:Step(0.1)
	local n, on = highlights(w)
	check("survol : surbrillance sur l'enclos survole", w.sel.highlight.Adornee == w.pens[3] and n == 1 and on == 1)
	w.sel:OnInputChanged({ UserInputType = "MouseMovement", Position = roblox.Vector3.new(300, 80, 0) })
	w.sel:Step(0.1)
	n, on = highlights(w)
	check(
		"survol d'un autre enclos : toujours UN seul Highlight",
		n == 1 and on == 1 and w.sel.highlight.Adornee == w.pens[1]
	)
	w.sel:OnInputChanged({ UserInputType = "MouseMovement", Position = roblox.Vector3.new(999, 80, 0) })
	w.sel:Step(0.1)
	check("hors des enclos : surbrillance retiree (jamais permanente)", w.sel.highlight.Enabled == false)

	-- clic souris sur l'enclos du buffle : ecran d'habitat, NOUVEAU consomme
	local info = tap(w, 100, 70)
	check(
		"clic souris : ecran Habitat de l'espece",
		info ~= nil and info.Kind == "animal" and info.Species == "Buffalo"
	)
	check("clic : ZooUI ouvert une fois avec l'info", #w.opened == 1 and w.opened[1] == info)
	check(
		"clic : variantes nouvelles transmises a l'ecran (badge) puis vues",
		info.Fresh and #info.Fresh == 1 and info.Fresh[1] == "Buffalo_Dore"
	)
	check("clic : toujours aucune etiquette dans l'enclos (T4)", not anyBillboard(dore))
	w.sel:Step(0.1)
	n, on = highlights(w)
	check(
		"panneau ouvert : surbrillance de l'enclos ouvert seulement",
		n == 1 and on == 1 and w.sel.highlight.Adornee == w.pens[2]
	)
	check("panneau ouvert : un clic sur la scene ne fait rien", tap(w, 200, 70) == nil and #w.opened == 1)
	w.panel = false -- croix / Echap / B
	w.sel:Step(0.1)
	check("fermeture : plus de surbrillance", w.sel.highlight.Enabled == false and w.sel.opened == nil)
	w.sel.scanT = 0
	w.sel:Step(0.1)
	check(
		"variante vue : pas de NOUVEAU au rescan",
		dore:FindFirstChild(PenSelect.LABEL) == nil and not anyBillboard(dore)
	)

	-- toucher : enclos verrouille et parcelle libre
	local locked = tap(w, 200, 90, "Touch", 0.15)
	check(
		"toucher : enclos verrouille -> « ??? » + condition",
		locked ~= nil
			and locked.Kind == "locked"
			and locked.Title == "???"
			and locked.Lines[1]:find("Débloque", 1, true) == 1
	)
	w.panel = false
	local free = tap(w, 300, 90, "Touch", 0.15)
	check("toucher : parcelle libre", free ~= nil and free.Kind == "free" and free.Title == "Parcelle libre")
	w.panel = false
	w.sel:Step(0.1)

	-- manette : gachettes / stick + A
	w.sel:OnInputBegan({ KeyCode = "ButtonR1" }, false)
	check("R1 : premier enclos selectionne", w.sel:PadPen() == w.pens[2] and w.synced >= 1)
	check("PadNav : bouton de l'enclos selectionnable (A)", w.sel:PadTarget() ~= nil and w.sel.focus.Visible == true)
	w.sel:OnInputBegan({ KeyCode = "ButtonR2" }, false)
	check("R2 : enclos suivant (Slot 2)", w.sel:PadPen() == w.pens[3])
	w.sel:OnInputBegan({ KeyCode = "ButtonL1" }, false)
	check("L1 : enclos precedent", w.sel:PadPen() == w.pens[2])
	w.sel:OnInputChanged({ KeyCode = "Thumbstick2", Position = roblox.Vector3.new(0.9, 0, 0) })
	w.sel:OnInputChanged({ KeyCode = "Thumbstick2", Position = roblox.Vector3.new(0.95, 0, 0) })
	check("stick droit : un seul cran par poussee", w.sel:PadPen() == w.pens[3])
	w.sel:Step(0.1)
	n, on = highlights(w)
	check(
		"manette : un seul Highlight sur l'enclos choisi",
		n == 1 and on == 1 and w.sel.highlight.Adornee == w.pens[3]
	)
	w.sel.focus.Fire() -- A sur le bouton selectionne
	check("A : ouvre l'enclos choisi", #w.opened == 4 and w.opened[4].Kind == "locked")
	check("A : la selection manette rend la main", w.sel:PadPen() == nil)
	w.panel = false
	w.sel:OnInputBegan({ KeyCode = "ButtonR1" }, false)
	w.sel:ClearPad() -- B (contexte « pens » de PadNav)
	check("B : selection retiree, JOUER reprend", w.sel:PadTarget() == nil and w.sel.focus.Visible == false)
	w.sel:OnInputBegan({ KeyCode = "ButtonR1" }, false)
	w.clock += Rules.PAD_IDLE + 1
	w.sel:Step(0.1)
	check("manette inactive 10 s : selection retiree", w.sel:PadPen() == nil)

	-- bateau non selectionnable (panneau, tutoriel, ecran de fin) puis course
	w.canPick = false
	check("hub masque : la manette ne selectionne rien", w.sel:Cycle(1) == nil)
	check("hub masque : aucun clic", tap(w, 100, 70) == nil)
	w.canPick = true
	w.owned = { "Buffalo_Base", "Buffalo_Dore", "Buffalo_Roux" }
	local roux = roblox.Instance.new("Model")
	roux:SetAttribute("HubPen", roblox.Vector3.new(100, 0, 0))
	roux:SetAttribute("VariantId", "Buffalo_Roux")
	roblox.Instance.new("Part").Parent = roux
	roux.Parent = w.boat
	w.sel.scanT = 0
	w.sel:Step(0.1)
	check(
		"T4 : nouvelle capture : aucune etiquette NOUVEAU dans l'enclos",
		not anyBillboard(roux) and not anyBillboard(dore)
	)
	-- le badge reste a l'ecran d'habitat : la nouvelle variante est transmise a l'ouverture de l'enclos
	local info2 = w.sel:Open(w.pens[2])
	check(
		"T4 : nouvelle variante toujours signalee a l'ecran d'habitat (badge)",
		info2 and info2.Fresh and #info2.Fresh == 1 and info2.Fresh[1] == "Buffalo_Roux"
	)
	w.panel = false
	w.sel:Step(0.1)
	w.inHub = false
	w.sel:Step(0.1)
	check(
		"course : pieces et surbrillance retirees",
		#folder:GetChildren() == 1 -- reste le Highlight (desactive)
			and not anyBillboard(roux)
			and w.sel.highlight.Enabled == false
	)
end

-- 7b. audit v106 : bateau RECONSTRUIT avec les memes especes et niveaux (deplacer un enclos, reconstruction du serveur)
-- : les pieces de selection suivent les NOUVEAUX modeles (avant : tostring(Instance) = « Pen » pour tous, signature
-- identique, references vers des modeles detruits et pieces a l'ancienne place).
do
	local w = newWorld()
	w.sel:Step(0.016)
	local old = w.sel.pens[3]
	local boat2 = roblox.Instance.new("Model")
	boat2.Name = "Boat1"
	for _, p in ipairs(w.boat:GetChildren()) do
		local c = p:Clone()
		if c.Name == "Pen" and c:GetAttribute("Slot") == 3 then
			c:SetAttribute("Slot", 4) -- parcelle libre deplacee (ordre des enclos inchange)
		end
		c.Parent = boat2
	end
	w.boat:Destroy()
	w.boat = boat2
	w.sel.scanT = 0
	w.sel:Step(0.016)
	local fresh = true
	for part, pen in pairs(w.sel.parts) do
		fresh = fresh and pen.Parent == boat2 and part:GetAttribute("PenSlot") == pen:GetAttribute("Slot")
	end
	check(
		"bateau reconstruit (memes especes) : enclos relus, plus aucun modele detruit",
		fresh and w.sel.pens[3] ~= old
	)
	check(
		"bateau reconstruit : la piece suit l'enclos deplace (Slot 4)",
		tap(w, 400, 0) ~= nil and tap(w, 300, 0) == nil
	)
end

-- 8. BRANCHEMENTS (sources) -------------------------------------------------------------------------------------------
do
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
	local pen = fs.readFile("src/StarterPlayer/StarterPlayerScripts/PenSelect.lua")
	local zoo = fs.readFile("src/StarterPlayer/StarterPlayerScripts/ZooUI.lua")
	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	check("client : PenSelect demarre au hub", client:find('WaitForChild("PenSelect", 10)', 1, true) ~= nil)
	check("client : ouverture par ZooUI:OpenPen", client:find("zooUI:OpenPen(info)", 1, true) ~= nil)
	check(
		"client : PadNav contexte « pens » (A ouvre, B rend JOUER)",
		client:find('return "pens", hubState.pens:PadTarget()', 1, true) ~= nil
			and client:find('context == "pens"', 1, true) ~= nil
	)
	check(
		"client : bateau selectionnable seulement avec JOUER visible",
		client:find("hubMode and not inRun and playButton.Visible", 1, true) ~= nil
	)
	local net = false
	for _, src in ipairs({
		pen,
		fs.readFile(W:sub(4) .. "PenPickRules.lua"),
		fs.readFile(W:sub(4) .. "VariantSeen.lua"),
	}) do
		if src:find("FireServer", 1, true) or src:find("RemoteEvent", 1, true) or src:find("InvokeServer", 1, true) then
			net = true
		end
	end
	check("aucun echange reseau (PenSelect, PenPickRules, VariantSeen)", not net)
	check(
		"T4 : PenSelect ne cree plus aucune etiquette 3D (BillboardGui) ; NewBadge course intact",
		pen:find("BillboardGui", 1, true) == nil
			and fs.readFile("src/StarterPlayer/StarterPlayerScripts/NewBadge.lua"):find("BillboardGui", 1, true)
				~= nil
	)
	check(
		"rayon filtre Include sur le dossier des pieces de selection",
		pen:find("RaycastFilterType.Include", 1, true) ~= nil
	)
	check(
		"ni ClickDetector ni ProximityPrompt",
		not pen:find("ClickDetector", 1, true) and not pen:find("ProximityPrompt", 1, true)
	)
	check("ZooUI : OpenPen reutilise detail / detailMode", zoo:find("self.detail = info.Species", 1, true) ~= nil)
	check(
		"serveur : la capture donne l'id de variante au client",
		server:find("VariantId = variant.Id, -- enclos", 1, true) ~= nil
	)
	check(
		"Ameliorer : toujours l'intention upgrade validee par le serveur",
		zoo:find('action = "upgrade", species = d.Id', 1, true) ~= nil
	)
end

print(string.format("enclosclic : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
