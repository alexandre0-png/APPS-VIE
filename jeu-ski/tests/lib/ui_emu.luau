--!nocheck
-- Banc d'interface : l'émulateur (tools/emu) démarré SANS construction du monde (terrain, pistes, remontées), pour mesurer et
-- toucher la vraie interface du jeu en quelques secondes. Vrais modules client et serveur, vraies remotes, temps virtuel,
-- DataStore factice. La mise en page de l'émulateur ne mesure pas les textes : voir textFits pour l'estimation.
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local Kit = require("../../tools/emu/kit")
local J = require("../../tools/emu/lib/joueur")
local E, I, P = Kit.E, Kit.I, Kit.P
local Vector2 = roblox.Vector2

local B = { Kit = Kit, J = J, E = E, I = I, P = P }

local SKIP = { MountainBootstrap = true, LiftService = true, VipLounge = true, FreestyleService = true }

-- Téléphones de référence, en paysage : encoche et barre d'accueil comprises.
B.PHONES = {
	{ name = "800x360", viewport = Vector2.new(800, 360), safeInset = { 44, 0, 44, 21 } },
	{ name = "844x390", viewport = Vector2.new(844, 390), safeInset = { 47, 0, 47, 21 } },
}

B.PORTRAIT = { name = "390x844", viewport = Vector2.new(390, 844), safeInset = { 0, 47, 0, 34 } }

function B.boot(opts)
	opts = opts or {}
	opts.skipServerScripts = opts.skipServerScripts or SKIP
	opts.clockSansCpu = true
	opts.root = opts.root or process.env.EMU_ROOT -- rejouer ces tests sur une autre révision du jeu (preuve qu'ils y échouent)
	opts.workspaceAttributes = opts.workspaceAttributes or { TerrainReady = true, WorldStages = "{}" }
	return Kit.new(opts)
end

-- Sol plat sous le joueur : la glisse a de quoi rouler, sauter et se recevoir.
function B.floor(ctx)
	local g = ctx.server.globals
	local part = g.Instance.new("Part")
	part.Name = "BancSol"
	part.Anchored = true
	part.Size = roblox.Vector3.new(2000, 4, 2000)
	part.CFrame = roblox.CFrame.new(3200, 20, 3650) -- sous le point d'apparition du village
	part.Parent = ctx.server.services.Workspace
	return part
end

function B.phone(ctx, userId: number, phone, extra)
	local copts = { touch = true, keyboard = false, viewport = phone.viewport, safeInset = phone.safeInset }
	for k, v in extra or {} do
		copts[k] = v
	end
	return ctx:join(userId, phone.name, copts)
end

-- Attend le profil et l'interface, puis passe le tutoriel.
function B.ready(ctx, pl): boolean
	local ok = ctx:waitFor(function()
		return I.GetAttribute(pl.peer.localPlayer, "Ski_ProfileLoaded") == true and ctx:findGui(pl, "OpenMenu") ~= nil
	end, 60)
	ctx:run(2)
	return ok
end

function B.controller(ctx, pl)
	return ctx:cmod(pl, "PlayerScripts", "UIController")
end

function B.open(ctx, pl, screen: string)
	local UIC = B.controller(ctx, pl)
	ctx:onClient(pl, function()
		UIC.openMenu(screen)
	end)
	ctx:run(1.2)
	return I.FindFirstChild(ctx:gui(pl), "SkiMenu")
end

function B.close(ctx, pl)
	local UIC = B.controller(ctx, pl)
	ctx:onClient(pl, function()
		UIC.closeMenu()
	end)
	ctx:run(0.6)
end

function B.rect(inst)
	local r = E.Layout.rectOf(inst)
	return { x = r[1], y = r[2], w = r[3], h = r[4] }
end

-- Rectangle réellement visible (découpes et écran compris).
function B.visible(inst)
	local x, y, w, h = E.Layout.clipped(inst)
	return { x = x, y = y, w = w, h = h }
end

function B.text(r): string
	return ("(%.0f,%.0f %.0fx%.0f)"):format(r.x, r.y, r.w, r.h)
end

function B.overlap(a, b): boolean
	return a.x < b.x + b.w - 0.5 and b.x < a.x + a.w - 0.5 and a.y < b.y + b.h - 0.5 and b.y < a.y + a.h - 0.5
end

function B.inside(a, b): boolean
	return a.x >= b.x - 0.5 and a.y >= b.y - 0.5 and a.x + a.w <= b.x + b.w + 0.5 and a.y + a.h <= b.y + b.h + 0.5
end

----------------------------------------------------------------------------------------------------------------------
-- Estimation prudente des textes : l'émulateur n'a pas de moteur de texte. Largeur moyenne par classe de caractères (gras), retour à la
-- ligne par mots, hauteur de ligne 1,15. Sert à trouver les textes qui ne tiennent PAS même à la taille minimale de leur étiquette.
----------------------------------------------------------------------------------------------------------------------
local function charWidth(cp: number): number
	local c = if cp < 128 then string.char(cp) else "e"
	if string.find("iljtfrI.,:;'|!() ", c, 1, true) then
		return 0.33
	elseif string.find("mwMW%", c, 1, true) then
		return 0.88
	elseif string.find(c, "%u") then
		return 0.66
	end
	return 0.55
end
function B.textWidth(text: string, size: number): number
	local w = 0
	for _, cp in utf8.codes(text) do
		w += charWidth(cp)
	end
	return w * size
end
-- Taille (px) à laquelle le texte tient dans w × h, entre lo et hi ; nil s'il ne tient pas même à lo.
function B.fitSize(text: string, w: number, h: number, lo: number, hi: number): number?
	for size = math.floor(hi), math.ceil(lo), -1 do
		local lines, ok = 0, true
		for _, para in string.split(text, "\n") do
			local x = 0
			lines += 1
			for word in string.gmatch(para, "%S+") do
				local ww = B.textWidth(word, size)
				if ww > w then
					ok = false
				end
				local space = if x > 0 then 0.33 * size else 0
				if x + space + ww > w and x > 0 then
					lines += 1
					x = ww
				else
					x += space + ww
				end
			end
		end
		-- une ligne unique s'affiche même dans une boîte à peine plus basse qu'elle ; plusieurs lignes : celles qui dépassent sont coupées
		if ok and (if lines == 1 then size * 0.9 <= h else lines * size * 1.15 <= h + 2) then
			return size
		end
	end
	return nil
end
-- Textes affichés sous `root` qui débordent même à leur taille minimale : { "nom : « texte » (l×h)" }.
function B.clippedTexts(root)
	local out = {}
	E.forDescendants(root, function(d)
		if rawget(d, "_c") ~= "TextLabel" or not E.Layout.shown(d) or P(d).Name == "Shadow" then
			return
		end
		local text = P(d).Text or ""
		if text == "" or not string.find(text, "%w") then
			return
		end
		local lo, hi = P(d).TextSize or 14, P(d).TextSize or 14
		if P(d).TextScaled then
			local lim = I.FindFirstChildOfClass(d, "UITextSizeConstraint")
			lo, hi = if lim then lim.MinTextSize else 1, if lim then lim.MaxTextSize else 100
		end
		local r = B.rect(d)
		if not B.fitSize(text, r.w, r.h, lo, hi) then
			table.insert(out, ("%s/%s : « %s » (%.0fx%.0f, min %d)"):format(P(rawget(d, "_par")).Name, P(d).Name, text, r.w, r.h, lo))
		end
	end)
	return out
end

return B
