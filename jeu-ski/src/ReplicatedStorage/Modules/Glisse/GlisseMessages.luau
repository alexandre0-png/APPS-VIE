--!strict
-- GlisseMessages : file de messages éphémères du HUD de glisse, PURE (testée sous Lune).
-- Un message plus prioritaire (ou de même priorité) remplace celui affiché ; un message moins prioritaire attend son
-- tour (file bornée, les moins prioritaires et les plus anciens sont abandonnés). Même clé et mêmes paramètres :
-- le message affiché est prolongé au lieu d'être dupliqué. Fondu d'entrée et de sortie.
--   cfg.hudMessages = { priorities = { [clé courte] = n }, durations = { [clé courte] = s }, defaultDuration,
--                       fadeIn, fadeOut, maxQueue }

local Messages = {}

local function same(a: any, b: any): boolean
	if a.key ~= b.key then
		return false
	end
	local pa, pb = a.params or {}, b.params or {}
	for k, v in pa do
		if pb[k] ~= v then
			return false
		end
	end
	for k, v in pb do
		if pa[k] ~= v then
			return false
		end
	end
	return true
end

function Messages.new(cfg: any): any
	return { cfg = cfg.hudMessages, current = nil :: any, queue = {} :: { any } }
end

-- kind : clé courte de priorité/durée (« crash », « finish »…) ; key : clé LocaleUI ; params : paramètres {nom} ;
-- text : texte déjà formé (figures), prioritaire sur key.
function Messages.push(q: any, kind: string, now: number, key: string?, params: { [string]: any }?, text: string?)
	local c = q.cfg
	local msg = {
		kind = kind,
		key = key,
		params = params,
		text = text,
		priority = c.priorities[kind] or 1,
		duration = c.durations[kind] or c.defaultDuration,
		shownAt = nil :: number?,
	}
	local cur = q.current
	if cur and Messages.alive(q, now) and same(cur, msg) and cur.text == msg.text then
		cur.shownAt = now - c.fadeIn -- prolongé, sans nouveau fondu d'entrée
		cur.duration = msg.duration
		return
	end
	if cur == nil or not Messages.alive(q, now) or msg.priority >= cur.priority then
		msg.shownAt = now
		q.current = msg
		return
	end
	-- moins prioritaire : en attente (sans doublon), file bornée
	for _, m in q.queue do
		if same(m, msg) and m.text == msg.text then
			return
		end
	end
	table.insert(q.queue, msg)
	table.sort(q.queue, function(a, b)
		return a.priority > b.priority
	end)
	while #q.queue > c.maxQueue do
		table.remove(q.queue)
	end
end

function Messages.alive(q: any, now: number): boolean
	local cur = q.current
	return cur ~= nil and cur.shownAt ~= nil and now - cur.shownAt < cur.duration
end

-- Message à afficher et son opacité (0..1), ou nil. Fait avancer la file.
function Messages.update(q: any, now: number): (any?, number)
	local c = q.cfg
	if not Messages.alive(q, now) then
		q.current = nil
		local nextMsg = table.remove(q.queue, 1)
		if nextMsg then
			nextMsg.shownAt = now
			q.current = nextMsg
		end
	end
	local cur = q.current
	if cur == nil then
		return nil, 0
	end
	local age = now - cur.shownAt
	local left = cur.duration - age
	local alpha = 1
	if age < c.fadeIn then
		alpha = age / c.fadeIn
	elseif left < c.fadeOut then
		alpha = math.max(0, left / c.fadeOut)
	end
	return cur, alpha
end

function Messages.clear(q: any)
	q.current = nil
	table.clear(q.queue)
end

return Messages
