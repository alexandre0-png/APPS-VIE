-- Shared/UI/ColorQueue : choix de couleurs en attente d'envoi (pur, testé sous Lune). Le serveur limite SetColor : un clic trop rapproché du
-- précédent n'est plus perdu, le DERNIER choix de chaque emplacement est gardé et part au créneau suivant.

local ColorQueue = {}
ColorQueue.__index = ColorQueue

-- gap : secondes minimum entre deux envois.
function ColorQueue.new(gap: number)
	return setmetatable({ gap = gap, wanted = {}, order = {}, lastSent = -math.huge }, ColorQueue)
end

-- Nouveau choix pour un emplacement : remplace celui qui attendait (sans perdre son tour).
function ColorQueue:want(slot: string, id: string)
	if self.wanted[slot] == nil then
		table.insert(self.order, slot)
	end
	self.wanted[slot] = id
end

-- Prochain envoi possible : (slot, id) et le retire de la file, sinon (nil, nil, secondes à attendre) ; file vide : (nil, nil, nil).
function ColorQueue:take(now: number): (string?, string?, number?)
	local slot = self.order[1]
	if slot == nil then
		return nil, nil, nil
	end
	local wait = self.lastSent + self.gap - now
	if wait > 0 then
		return nil, nil, wait
	end
	table.remove(self.order, 1)
	local id = self.wanted[slot]
	self.wanted[slot] = nil
	self.lastSent = now
	return slot, id, nil
end

function ColorQueue:clear()
	table.clear(self.wanted)
	table.clear(self.order)
end

-- Couleurs à montrer : celles du serveur, puis l'envoi en cours, puis les choix en attente (le clic se voit tout de suite).
function ColorQueue:overlay(colors: { [string]: string }, sending: { slot: string, id: string }?, none: string): { [string]: string }
	local out = table.clone(colors)
	local function put(slot: string, id: string)
		out[slot] = if id == none then nil else id
	end
	if sending then
		put(sending.slot, sending.id)
	end
	for slot, id in self.wanted do
		put(slot, id)
	end
	return out
end

return ColorQueue
