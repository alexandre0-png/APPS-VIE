--!strict
-- EmoteModel : logique PURE de la barre d'emotes (cases, états, placement). Testé sous Lune (tests/emotes.luau).
-- Placement : le bouton et la barre ouverte ne chevauchent ni les éléments de Glisse (GlisseHudLayout), ni la bande des
-- indices, ni la zone Menu / Quitter (Ski_TopRightInset), ni les cartes persistantes du HUD (estimées à l'échelle).
local Model = {}

local function rect(x: number, y: number, w: number, h: number): any
	return { x = math.floor(x + 0.5), y = math.floor(y + 0.5), w = math.floor(w + 0.5), h = math.floor(h + 0.5) }
end

function Model.overlaps(a: any, b: any, pad: number?): boolean
	local p = pad or 0
	return a.x < b.x + b.w + p and b.x < a.x + a.w + p and a.y < b.y + b.h + p and b.y < a.y + a.h + p
end

function Model.inside(a: any, w: number, h: number): boolean
	return a.x >= 0 and a.y >= 0 and a.x + a.w <= w and a.y + a.h <= h
end

-- Cartes persistantes de HudView (Haut gauche, Point de contrôle, Score, Vitesse), tailles de base à l'échelle `scale`.
function Model.hudCards(w: number, h: number, scale: number): { any }
	local s = scale
	local m = 10 * s
	return {
		rect(m, m, 210 * s, (28 * 3 + 40) * s),
		rect(w / 2 - 130 * s, m, 260 * s, (28 * 2 + 30) * s),
		rect(w - m - 190 * s, h / 2 - (28 * 3 + 36) * s / 2, 190 * s, (28 * 3 + 36) * s),
		rect(w / 2 - 100 * s, h - m - (28 + 52) * s, 200 * s, (28 + 52) * s),
	}
end

-- Groupe de verrouillage d'un motif : "event" (épreuve en cours) | "move" (état du personnage).
function Model.lockGroup(reason: string?): string
	if reason == "race" or reason == "match" or reason == "competition" then
		return "event"
	end
	return "move"
end

function Model.lockKey(reason: string?): string
	return "ui.emote." .. (if Model.lockGroup(reason) == "event" then "locked_event" else "locked_move") .. ".hint"
end

-- Quatre cases. block = motif d'état du joueur (Rules.stateBlock) ou nil ; cooldownLeft en secondes (>= 0).
-- état : "ready" | "cooldown" | "locked" | "empty" (rien d'équipé, ou objet non possédé / inconnu)
-- rules : module Shared/EmoteRules (injecté : ce modèle ne requiert aucun autre module).
function Model.slots(cfg: any, rules: any, equipped: any, inventory: any, block: string?, cooldownLeft: number): { any }
	local out = {}
	for slot = 1, #cfg.Slots do
		local id, why = rules.slotItem(cfg, slot, equipped, inventory)
		local state = "ready"
		if why ~= nil then
			state = "empty"
		elseif block ~= nil then
			state = "locked"
		elseif cooldownLeft > 0 then
			state = "cooldown"
		end
		table.insert(out, {
			slot = slot,
			key = cfg.Slots[slot],
			id = if why == nil then id else nil,
			state = state,
			reason = if state == "locked" then block else nil,
		})
	end
	return out
end

-- Case suivante / précédente pour la manette, en sautant les cases vides ; nil si aucune n'est jouable.
function Model.step(slots: { any }, from: number, dir: number): number?
	local n = #slots
	for i = 1, n do
		local idx = ((from - 1 + dir * i) % n) + 1
		if slots[idx].state ~= "empty" then
			return idx
		end
	end
	return nil
end

-- Placement : { button, slots = { rect × 4 }, bar = rect englobant, mode }. nil si aucun emplacement libre.
-- others : rectangles PERMANENTS (panneau d'actions, état, boutons tactiles, bande des indices, zone Menu, cartes du HUD) :
-- le bouton ET la barre ouverte les évitent. opts.transient : rectangles éphémères (message, chiffres de score) : seul le
-- bouton (toujours visible) les évite ; la barre, ouverte quelques secondes, passe par-dessus.
-- opts : { buttonSize, infoTop (haut de la ligne d'état de Glisse), bandBottom (bas de la bande des indices), transient }.
function Model.layout(cfg: any, w: number, h: number, others: { any }, opts: any?): any?
	local hud = cfg.Hud
	local o = opts or {}
	local bs = o.buttonSize or hud.button
	local sw, sh, gap, m = hud.slotW, hud.slotH, hud.gap, hud.margin
	local n = #cfg.Slots
	local anchors = {
		(o.infoTop or h - m - 34) - gap - bs,
		(h - bs) / 2,
		(o.bandBottom or 150) + gap,
	}
	local transient = o.transient or {}
	local function fits(list: { any }, withTransient: boolean?): boolean
		for _, r in list do
			if not Model.inside(r, w, h) then
				return false
			end
			for _, other in others do
				if Model.overlaps(r, other, 2) then
					return false
				end
			end
			if withTransient then
				for _, other in transient do
					if Model.overlaps(r, other, 2) then
						return false
					end
				end
			end
		end
		return true
	end
	for ai, y in anchors do
		local button = rect(m, y, bs, bs)
		local variants = {}
		-- ligne à droite du bouton
		do
			local list = {}
			for i = 0, n - 1 do
				table.insert(list, rect(m + bs + gap + i * (sw + gap), y + (bs - sh) / 2, sw, sh))
			end
			table.insert(variants, { "row", list })
		end
		-- grille 2 × 2 à droite (alignée en haut, puis en bas du bouton)
		for _, top in { y, y + bs - (2 * sh + gap) } do
			local list = {}
			for i = 0, n - 1 do
				table.insert(list, rect(m + bs + gap + (i % 2) * (sw + gap), top + (i // 2) * (sh + gap), sw, sh))
			end
			table.insert(variants, { "grid", list })
		end
		-- colonne au-dessus du bouton, puis en dessous
		do
			local up = {}
			for i = 0, n - 1 do
				table.insert(up, rect(m, y - gap - (n - i) * (sh + gap) + gap, sw, sh))
			end
			table.insert(variants, { "column_up", up })
			local down = {}
			for i = 0, n - 1 do
				table.insert(down, rect(m, y + bs + gap + i * (sh + gap), sw, sh))
			end
			table.insert(variants, { "column_down", down })
		end
		for _, v in variants do
			local list = v[2]
			local all = { button }
			for _, r in list do
				table.insert(all, r)
			end
			if fits({ button }, true) and fits(all) then
				local x0, y0, x1, y1 = math.huge, math.huge, -math.huge, -math.huge
				for _, r in list do
					x0, y0 = math.min(x0, r.x), math.min(y0, r.y)
					x1, y1 = math.max(x1, r.x + r.w), math.max(y1, r.y + r.h)
				end
				local bar = rect(x0, y0, x1 - x0, y1 - y0)
				if fits({ bar }) then
					return { button = button, slots = list, bar = bar, mode = v[1], anchor = ai }
				end
			end
		end
	end
	return nil
end

return Model
