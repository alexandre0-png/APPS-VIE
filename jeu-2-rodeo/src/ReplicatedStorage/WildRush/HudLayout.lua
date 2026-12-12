-- HudLayout : mise en page PURE du HUD de course (aucune API Roblox, testable sous Lune). Tout est en PIXELS.
-- Principe (reference mobile portrait) : la distance en gros texte blanc en haut a gauche SOUS la barre Roblox,
-- le bouton pause « II » en haut a droite, pieces et saison discretes sous la distance, sans gros cadres.
-- insets = { top, left, right } en pixels (GuiService:GetGuiInset + zones sures) ; le client les relit et rappelle compute.
-- NON VERIFIE hors Studio : la valeur reelle des insets sur telephone (encoche, barre Roblox).
local HudLayout = {}

local function finite(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return fallback
	end
	return v
end

local function rect(x: number, y: number, w: number, h: number)
	return { x = x, y = y, w = w, h = h, bottom = y + h, right = x + w }
end

function HudLayout.compute(viewW: number, viewH: number, insets: any)
	local w, h = finite(viewW, 800), finite(viewH, 600)
	if w < 100 or h < 100 then
		w, h = 800, 600
	end
	insets = type(insets) == "table" and insets or {}
	local insetTop = math.max(finite(insets.top, 0), 0)
	local insetLeft = math.max(finite(insets.left, 0), 0)
	local insetRight = math.max(finite(insets.right, 0), 0)
	local m = math.clamp(math.floor(math.min(w, h) * 0.03), 8, 20)
	local top = insetTop + math.floor(m * 0.5)
	local left = insetLeft + m

	local out: any = { Margin = m, Top = top }
	-- distance : gros texte blanc (contour fait par le client)
	local big = math.clamp(math.floor(h * 0.05), 26, 54)
	out.DistanceSize = big
	out.Distance = rect(left, top, math.floor(big * 4.0), math.floor(big * 1.15))
	-- compteurs discrets : texte seul, petite taille
	local small = math.clamp(math.floor(h * 0.026), 14, 22)
	out.SmallSize = small
	out.Coins = rect(left, out.Distance.bottom, math.floor(small * 9), math.floor(small * 1.3))
	out.Season = rect(left, out.Coins.bottom, math.floor(small * 9), math.floor(small * 1.3))
	out.HudBottom = out.Season.bottom
	-- pause en haut a droite, aide « ? » juste a gauche
	local pz = math.clamp(math.floor(math.min(w, h) * 0.085), 38, 56)
	out.Pause = rect(w - insetRight - m - pz, top, pz, pz)
	local hz = math.floor(pz * 0.8)
	out.Help = rect(out.Pause.x - hz - 8, top + math.floor((pz - hz) / 2), hz, hz)
	-- colere : sous la pause, alignee a droite
	local aw = math.clamp(math.floor(w * 0.34), 110, 260)
	out.Anger = rect(w - insetRight - m - aw, out.Pause.bottom + 6, aw, math.floor(small * 1.2))
	-- photo : sous la colere, a droite (jamais au centre, la ou passent messages et bulle du tutoriel)
	out.Photo = rect(w - insetRight - m - pz, out.Anger.bottom + 6, pz, math.floor(pz * 0.7))
	-- message : centre, sous les compteurs, en dessous de la colere et de la photo si elles descendent plus bas
	local msgTop = math.max(out.HudBottom, out.Photo.bottom) + 6
	local mw = math.min(w - 2 * m, 560)
	out.Message = rect(math.floor((w - mw) / 2), msgTop, mw, math.clamp(math.floor(small * 2.4), 34, 54))
	local aw2 = math.min(math.floor(w * 0.6), 320)
	out.Animal = rect(math.floor((w - aw2) / 2), out.Message.bottom + 4, aw2, math.floor(small * 1.4))
	out.Boss = rect(math.floor((w - mw) / 2), out.Animal.bottom + 4, mw, math.floor(small * 1.4))
	out.Lanes = rect(math.floor((w - mw) / 2), out.Boss.bottom + 4, mw, math.clamp(math.floor(h * 0.06), 28, 50))
	-- bulle du tutoriel en course : sous tout le HUD haut
	out.TutorialTop = math.max(out.HudBottom, out.Photo.bottom) + 6
	-- rangee de boutons du bateau : jamais sous les compteurs
	out.HubRowY = math.max(math.floor(h * 0.18), out.HudBottom + 10)
	out.View = { w = w, h = h }
	return out
end

-- Libelle de distance (« 447m ») : entier >= 0.
function HudLayout.distanceText(distance: any): string
	local n = finite(distance, 0)
	return string.format("%dm", math.max(0, math.floor(n)))
end

-- Dimensions de la bulle du tutoriel : texte plus petit si necessaire pour que la consigne ne soit JAMAIS coupee.
-- availW = largeur disponible (px), hasButton = bouton SUITE / PASSER a droite. Retourne { w, h, textSize, lines }.
function HudLayout.bubble(viewH: number, availW: number, textLen: number, hasButton: boolean)
	local h = finite(viewH, 600)
	local w = math.max(math.floor(finite(availW, 400)), 200)
	local maxH = math.floor(h * 0.3)
	local len = math.max(math.floor(finite(textLen, 0)), 1)
	local textSize = math.clamp(math.floor(h * 0.028), 13, 20)
	local textW = (hasButton and 0.68 or 0.94) * w
	while true do
		local perLine = math.max(math.floor(textW / (textSize * 0.56)), 4)
		local lines = math.ceil(len / perLine)
		local need = 20 + math.floor(textSize * 1.25) * lines + 12 -- ligne d'etape + texte + marges
		if need <= maxH or textSize <= 11 then
			return { w = w, h = math.max(need, 56), textSize = textSize, lines = lines }
		end
		textSize -= 1
	end
end

return HudLayout
