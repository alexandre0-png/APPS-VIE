--!strict
-- VipLoungeKit : règles PURES du salon Station VIP (testées sous Lune). Cosmétique et confort uniquement : aucun avantage de puissance.
--   · accès : décidé par le SERVEUR (adaptateur Boutique.hasVip / GamePasses.cachedOwns), jamais par le client ; échec fermé (erreur, nil,
--     valeur non booléenne = pas d'accès) ;
--   · géométrie : volume intérieur, porte et point de sortie dérivés du bâtiment `lounge = true` de Config/Village ;
--   · surveillance : un non-possesseur trouvé dans le volume (marche, téléportation forcée par le client) est reconduit à la porte.
local VipLoungeKit = {}

VipLoungeKit.PASS_KEY = "station_vip"
VipLoungeKit.WALL = 2 -- épaisseur des murs (studs)
VipLoungeKit.DOOR_WIDTH = 8
VipLoungeKit.NOTIFY_COOLDOWN = 3 -- s entre deux messages au même joueur
VipLoungeKit.STRIKE_WINDOW = 30 -- s
VipLoungeKit.STRIKE_FLAG = 5 -- reconductions dans la fenêtre avant signalement

-- Accès : `adapter` = { hasVip = (Player) -> boolean? } ; true uniquement si le résultat est strictement `true`.
function VipLoungeKit.hasAccess(adapter: any, player: any): boolean
	if type(adapter) ~= "table" or type(adapter.hasVip) ~= "function" then
		return false
	end
	local ok, res = pcall(adapter.hasVip, player)
	return ok and res == true
end

-- Adaptateur à partir du module Boutique : hasVip si exposée, sinon possession en cache de la passe (jamais d'appel qui cède).
function VipLoungeKit.adapterFrom(boutique: any): any
	return {
		hasVip = function(player: any): boolean?
			if type(boutique) ~= "table" then
				return false
			end
			if type(boutique.hasVip) == "function" then
				return boutique.hasVip(player)
			end
			local passes = boutique.GamePasses
			if type(passes) == "table" and type(passes.cachedOwns) == "function" then
				return passes.cachedOwns(player, VipLoungeKit.PASS_KEY)
			end
			return false
		end,
		prompt = function(player: any)
			local passes = if type(boutique) == "table" then boutique.GamePasses else nil
			if type(passes) == "table" and type(passes.prompt) == "function" then
				passes.prompt(player, VipLoungeKit.PASS_KEY)
			end
		end,
	}
end

-- Géométrie monde du salon à partir de Config/Village (bâtiment `lounge = true`) et de VillageKit.layout.
-- Retourne { interior = { cx, cy, cz, hx, hy, hz }, door = { x, z, fx, fz }, exit = { x, y, z } } ou nil.
function VipLoungeKit.geometry(village: any, layout: { any }): any?
	local c = village.center
	for _, b in ipairs(layout) do
		if b.lounge then
			local q = math.floor(((b.yaw or 0) % 360) / 90 + 0.5) % 4
			local sx, sz = b.size[1], b.size[3]
			if q % 2 == 1 then
				sx, sz = sz, sx
			end
			local r = math.rad(b.yaw or 0)
			local fx, fz = math.round(math.sin(r)), math.round(math.cos(r))
			local depth = b.size[3]
			local w = VipLoungeKit.WALL
			return {
				interior = { cx = c.x + b.dx, cy = c.y + 1 + (b.size[2] - 1) / 2, cz = c.z + b.dz, hx = (sx - 2 * w) / 2, hy = (b.size[2] - 1) / 2, hz = (sz - 2 * w) / 2 },
				door = { x = c.x + b.dx + fx * depth / 2, z = c.z + b.dz + fz * depth / 2, fx = fx, fz = fz },
				exit = { x = c.x + b.dx + fx * (depth / 2 + 9), y = c.y + 3, z = c.z + b.dz + fz * (depth / 2 + 9) },
			}
		end
	end
	return nil
end

-- Position (x, y, z) dans le volume intérieur (marge en studs, > 0 = volume agrandi).
function VipLoungeKit.inside(g: any, x: number, y: number, z: number, margin: number?): boolean
	local i = g.interior
	local m = margin or 0
	return math.abs(x - i.cx) <= i.hx + m and math.abs(y - i.cy) <= i.hy + m and math.abs(z - i.cz) <= i.hz + m
end

function VipLoungeKit.newState(): any
	return { lastNotify = {}, strikes = {} }
end

-- Un contrôle d'un joueur à l'instant `now` (s). Retourne { eject = bool, notify = bool, flag = bool }.
function VipLoungeKit.step(state: any, userId: number, now: number, isInside: boolean, access: boolean): any
	if not isInside or access then
		return { eject = false, notify = false, flag = false }
	end
	local list = state.strikes[userId] or {}
	local kept = {}
	for _, t in ipairs(list) do
		if now - t <= VipLoungeKit.STRIKE_WINDOW then
			table.insert(kept, t)
		end
	end
	table.insert(kept, now)
	state.strikes[userId] = kept
	local last = state.lastNotify[userId]
	local notify = last == nil or now - last >= VipLoungeKit.NOTIFY_COOLDOWN
	if notify then
		state.lastNotify[userId] = now
	end
	return { eject = true, notify = notify, flag = #kept >= VipLoungeKit.STRIKE_FLAG }
end

function VipLoungeKit.forget(state: any, userId: number)
	state.lastNotify[userId] = nil
	state.strikes[userId] = nil
end

return VipLoungeKit
