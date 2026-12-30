-- Shared/UI/GoalModel : la chose la plus utile à faire maintenant, en une phrase (ligne d'objectif du HUD), et la piste à essayer proposée
-- quand le joueur répète la même. Pur, config injectée, AFFICHAGE seulement. Pièces du jeu uniquement : jamais un produit Robux.
-- Ordre : récompense à récupérer ; deuxième piste (sortir du Petit Pas) ; objet abordable pour un emplacement encore au matériel de
-- départ ; autres pistes ouvertes jamais faites ; prochaine licence.

local GoalModel = {}

-- Pistes déjà faites d'après le profil du serveur : records de descente libre et pistes courues (`raced`, liste d'ids du serveur).
function GoalModel.doneTracks(progression: any, raced: any): { [string]: boolean }
	local done = {}
	local bests = type(progression) == "table" and progression.bests
	if type(bests) == "table" then
		for key in bests do
			local id = type(key) == "string" and string.match(key, "^descent:([%w_]+)$")
			if id then
				done[id] = true
			end
		end
	end
	if type(raced) == "table" then
		for _, id in raced do
			if type(id) == "string" then
				done[id] = true
			end
		end
	end
	return done
end

-- Première piste ouverte jamais faite. sorted : AccessModel.sortTracks (niveau croissant) ; celles de `first` passent devant ; exclude :
-- piste que l'on vient de faire.
function GoalModel.nextTrack(sorted, done: { [string]: boolean }, first: { string }?, exclude: string?)
	local best, bestRank = nil, math.huge
	for i, entry in sorted do
		local id = entry.track.id
		if not entry.locked and not entry.track.devOnly and not done[id] and id ~= exclude then
			local pinned = if first then table.find(first, id) else nil
			local rank = if pinned then pinned - 1000 else i
			if rank < bestRank then
				best, bestRank = entry.track, rank
			end
		end
	end
	return best
end

-- Objet en pièces le moins cher à la portée du joueur, pour un emplacement de sa discipline qui porte encore le matériel de départ et dont
-- il ne possède rien d'autre (sinon il a déjà choisi, ou n'a qu'à équiper). rows : ShopModel.equipment ; entries : ShopModel.entries.
function GoalModel.affordable(rows, entries, coins: number)
	local open = {}
	for _, row in rows do
		local onlyStarter = #row.keys == 1 -- emotes : plusieurs clés, rien à remplacer
		for _, item in row.owned do
			onlyStarter = onlyStarter and item.source == "starter"
		end
		open[row.slot] = onlyStarter
	end
	local best = nil
	for _, e in entries do
		if open[e.slot] and not e.owned and e.price <= coins and (best == nil or e.price < best.price) then
			best = e
		end
	end
	return best
end

-- c : { claim (récompense à récupérer), done, track? (nextTrack), buy? (affordable), unlock? (AccessModel.nextUnlock) }.
-- Retour : { kind = "claim" | "track" | "item" | "license", key, nameKey?, item?, n? } ou nil (rien d'utile à dire).
function GoalModel.pick(c)
	if c.claim then
		return { kind = "claim", key = "ui.goal.claim.label" }
	end
	local ridden = 0
	for _ in c.done do
		ridden += 1
	end
	local track = if c.track then { kind = "track", key = "ui.goal.track.hint", nameKey = c.track.nameKey } else nil
	if track and ridden < 2 then
		return track
	elseif c.buy then
		return { kind = "item", key = "ui.goal.item.hint", item = c.buy.item }
	elseif track then
		return track
	elseif c.unlock then
		return { kind = "license", key = "ui.goal.next.label", nameKey = c.unlock.nameKey, n = c.unlock.xp }
	end
	return nil
end

return GoalModel
