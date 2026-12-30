-- Shared/UI/ToastQueue : file des messages courts. Pur (l'horloge est passée en paramètre).
-- Au plus `MaxVisible` messages à l'écran ; les suivants attendent dans une file bornée. Un message qui a trop attendu est abandonné :
-- jamais d'annonce périmée. Une erreur (réponse à un geste du joueur) passe devant, et prend la place du plus ancien message affiché.
--
-- item = { text, isError?, key?, onShow?, onClick?, onDrop? } ; `key` : un message de même clé encore en file est remplacé sur place.

local ToastQueue = {}
ToastQueue.__index = ToastQueue

-- cfg = Config/UI.Toast { MaxVisible, MaxQueue, StaleSeconds, MinShownSeconds }
function ToastQueue.new(cfg)
	return setmetatable({ cfg = cfg, queue = {}, visible = {} }, ToastQueue)
end

local function drop(item: any)
	if item.onDrop then
		item.onDrop()
	end
end

-- Position d'insertion d'un message prioritaire : après les autres erreurs, avant le reste.
local function headIndex(self: any): number
	local i = 1
	while self.queue[i] and self.queue[i].isError do
		i += 1
	end
	return i
end

function ToastQueue.push(self: any, item: any, now: number)
	item.at = now
	for i, q in self.queue do
		if (item.key ~= nil and q.key == item.key) or (item.key == nil and q.key == nil and q.text == item.text) then
			item.at = q.at
			self.queue[i] = item -- même annonce, plus récente : une seule place
			return
		end
	end
	table.insert(self.queue, if item.isError then headIndex(self) else #self.queue + 1, item)
	if #self.queue > self.cfg.MaxQueue then
		-- file pleine : le plus ancien message ordinaire part (à défaut, la plus ancienne erreur)
		local i = headIndex(self)
		drop(table.remove(self.queue, if i <= #self.queue then i else 1))
	end
end

-- Prochain message à afficher maintenant, ou nil (rien en attente, ou écran plein).
function ToastQueue.take(self: any, now: number): any
	for i = #self.queue, 1, -1 do
		if now - self.queue[i].at > self.cfg.StaleSeconds then
			drop(table.remove(self.queue, i))
		end
	end
	if #self.visible >= self.cfg.MaxVisible or #self.queue == 0 then
		return nil
	end
	local item = table.remove(self.queue, 1)
	item.since = now
	table.insert(self.visible, item)
	return item
end

-- Écran plein et erreur en attente : retire et renvoie le plus ancien message ordinaire affiché (l'appelant l'efface). À peine
-- affiché, il retourne en file : il n'a pas pu être lu.
function ToastQueue.evict(self: any, now: number): any
	if #self.visible < self.cfg.MaxVisible or not (self.queue[1] and self.queue[1].isError) then
		return nil
	end
	for i, item in self.visible do
		if not item.isError then
			table.remove(self.visible, i)
			if now - item.since < self.cfg.MinShownSeconds then
				table.insert(self.queue, headIndex(self), item)
			end
			return item
		end
	end
	return nil
end

function ToastQueue.done(self: any, item: any)
	local i = table.find(self.visible, item)
	if i then
		table.remove(self.visible, i)
	end
end

-- Affichage impossible pour l'instant (écran de chargement) : l'attente ne périme pas les messages.
function ToastQueue.hold(self: any, now: number)
	for _, item in self.queue do
		item.at = now
	end
end

-- Interface reconstruite (rotation, langue) : plus rien d'affiché, la file continue.
function ToastQueue.resetVisible(self: any)
	self.visible = {}
end

return ToastQueue
