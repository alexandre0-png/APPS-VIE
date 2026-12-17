-- PenPickRules : enclos du bateau cliquables (D1 « cliquer sur les enclos pour voir ce que font les ameliorations » ;
-- logique PURE, Lune). Le client (PenSelect) lance un rayon depuis le curseur / le doigt sur une piece de selection
-- invisible par enclos ; ces regles decident : geste valide (toucher bref, clic sans glisser), interface touchee (aucun
-- clic transmis a la scene), surbrillance unique, cycle manette, et ce qu'affiche un enclos verrouille ou libre.
-- Aucune donnee reseau : tout vient des attributs du modele Pen (Kind, Species, Level, Slot) deja repliques.
local SpawnProgression, IslandProgress, Islands, Strings
if script and script.Parent then
	SpawnProgression = require(script.Parent:WaitForChild("SpawnProgression"))
	IslandProgress = require(script.Parent:WaitForChild("IslandProgress"))
	Islands = require(script.Parent:WaitForChild("Islands"))
	Strings = require(script.Parent:WaitForChild("Strings"))
else
	SpawnProgression = require("./SpawnProgression")
	IslandProgress = require("./IslandProgress")
	Islands = require("./Islands")
	Strings = require("./Strings")
end

local PenPickRules = {}

PenPickRules.TAP_PIXELS = 14 -- un doigt / une souris qui bouge plus : glissement (jamais un clic d'enclos)
PenPickRules.TAP_SECONDS = 0.5 -- appui plus long : pas un toucher
PenPickRules.HOVER_EVERY = 0.08 -- s entre deux rayons de survol (souris)
PenPickRules.SCAN_EVERY = 1 -- s entre deux relectures des enclos du bateau (reconstruit a chaque capture)
PenPickRules.PAD_IDLE = 10 -- s sans geste manette : la selection d'enclos rend la main a JOUER
PenPickRules.STICK = 0.6 -- stick droit : seuil d'un « cran » (retour sous STICK / 2 pour le suivant)
PenPickRules.MIN_HEIGHT = 6 -- hauteur minimale de la piece de selection (studs)
PenPickRules.RAY_LENGTH = 2000

PenPickRules.FREE_TITLE = "Parcelle libre"
PenPickRules.FREE_TEXT = "Capture une nouvelle espèce pour remplir cette parcelle."
PenPickRules.LOCKED_TITLE = "???"

-- Clic / toucher valide : peu de mouvement, appui bref.
function PenPickRules.isTap(x0, y0, t0, x1, y1, t1): boolean
	local values = { x0, y0, t0, x1, y1, t1 }
	for i = 1, 6 do
		local v = values[i]
		if type(v) ~= "number" or v ~= v then
			return false
		end
	end
	local d = math.sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2)
	return d <= PenPickRules.TAP_PIXELS and t1 - t0 >= 0 and t1 - t0 <= PenPickRules.TAP_SECONDS
end

-- Objets d'interface sous le point (GetGuiObjectsAtPosition) : un objet visible avec un fond ou un bouton cache la scene.
-- Meme regle que Controls:OverGui (course) : toucher l'interface ne declenche jamais rien dans la scene.
function PenPickRules.guiBlocks(list): boolean
	for _, obj in ipairs(type(list) == "table" and list or {}) do
		local ok, blocks = pcall(function()
			if obj.Visible == false then
				return false
			end
			return obj:IsA("GuiButton") or obj:IsA("TextBox") or (obj.BackgroundTransparency or 1) < 1
		end)
		if ok and blocks then
			return true
		end
	end
	return false
end

-- Condition de deblocage d'une espece « ??? » : ile, niveau d'exploration, distance. Jamais son nom ni ses variantes.
function PenPickRules.unlockText(species): string
	local island = type(species) == "string" and IslandProgress.islandOfSpecies(species) or nil
	if not island then
		return "Débloque cette espèce : capture-la en course."
	end
	local e = SpawnProgression.entry(species)
	local where = string.format("île %s, niveau %d", Islands.name(island), e.MinLevel or 1)
	local dist = (e.MinDist or 0) > 0 and string.format(", dès %s m", Strings.number(e.MinDist))
		or ", dès le départ"
	return "Débloque cette espèce : capture-la en course (" .. where .. dist .. ")."
end

-- Ce qu'ouvre un enclos d'apres les attributs de son modele Pen. Retour :
--   { Kind = "animal", Species, Slot }                     -> ecran « Habitat des X » de ZooUI
--   { Kind = "locked", Title = "???", Lines = { condition } } (aucun nom, aucune variante)
--   { Kind = "free", Title = "Parcelle libre", Lines = { ... } }
--   { Kind = "page", Next, Page, Pages }                     -> pont suivant (deps.page ; enclos manquants)
function PenPickRules.info(attrs)
	local a = type(attrs) == "table" and attrs or {}
	local slot = type(a.Slot) == "number" and a.Slot or nil
	if a.Kind == "animal" and type(a.Species) == "string" and a.Species ~= "" then
		return { Kind = "animal", Species = a.Species, Slot = slot }
	elseif a.Kind == "page" and type(a.PageNext) == "number" then
		-- parcelle « PONT p/n » (plus de 24 enclos, Hub.deckPage) : montre le pont suivant (aucun ecran ZooUI)
		return { Kind = "page", Slot = slot, Next = a.PageNext, Page = a.Page, Pages = a.Pages }
	elseif a.Kind == "locked" then
		return {
			Kind = "locked",
			Slot = slot,
			Title = PenPickRules.LOCKED_TITLE,
			Lines = { PenPickRules.unlockText(a.Species) },
		}
	end
	return { Kind = "free", Slot = slot, Title = PenPickRules.FREE_TITLE, Lines = { PenPickRules.FREE_TEXT } }
end

-- Piece de selection : boite de l'enclos, hauteur minimale (un clic sur l'animal ou le panneau compte).
function PenPickRules.pickSize(sx, sy, sz)
	local function f(v, lo)
		return (type(v) == "number" and v == v) and math.max(v, lo) or lo
	end
	return f(sx, 1), f(sy, PenPickRules.MIN_HEIGHT), f(sz, 1)
end

-- Cycle manette (gachettes, stick droit) : index suivant / precedent en boucle ; depart : premier (dir > 0) ou dernier.
function PenPickRules.cycle(n: number, current: number?, dir: number): number?
	if type(n) ~= "number" or n < 1 then
		return nil
	end
	if type(current) ~= "number" or current < 1 or current > n then
		return dir < 0 and n or 1
	end
	return (current - 1 + (dir < 0 and -1 or 1)) % n + 1
end

-- Stick droit : un cran par poussee (hysteresis). state = { Armed = bool } ; retourne -1, 0 ou 1.
function PenPickRules.stickStep(state, x: number): number
	if type(state) ~= "table" or type(x) ~= "number" or x ~= x then
		return 0
	end
	if state.Armed == false then
		if math.abs(x) < PenPickRules.STICK / 2 then
			state.Armed = true
		end
		return 0
	end
	if math.abs(x) >= PenPickRules.STICK then
		state.Armed = false
		return x > 0 and 1 or -1
	end
	return 0
end

-- UNE seule surbrillance : l'enclos ouvert (panneau du zoo ouvert depuis la scene), sinon la selection manette, sinon le
-- survol de la souris ; rien quand la scene n'est pas selectionnable (course, autre panneau, ecran de fin).
function PenPickRules.highlightTarget(s)
	if type(s) ~= "table" then
		return nil
	end
	if s.PanelOpen then
		return s.Opened -- panneau du zoo ouvert depuis un enclos : cet enclos ; ouvert autrement : rien
	end
	if not s.CanPick then
		return nil
	end
	return s.Pad or s.Hover
end

return PenPickRules
