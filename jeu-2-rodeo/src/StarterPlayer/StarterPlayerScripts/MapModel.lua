-- MapModel : logique PURE de l'ecran Carte (trajet entre les etapes, panneau du bas, checklist). Testable sous Lune.
-- Le client met en forme la vue du serveur (Progress.view.Map : { Id, Name, State, Objectives, Reward }).
local MapModel = {}
-- textes de refus : table unique du jeu (ErrorText), jamais de code brut
local ErrorText, Launch
if script and script.Parent then
	ErrorText = require(game:GetService("ReplicatedStorage"):WaitForChild("WildRush"):WaitForChild("ErrorText"))
	Launch = require(game:GetService("ReplicatedStorage"):WaitForChild("WildRush"):WaitForChild("Launch"))
else
	ErrorText = require("../../ReplicatedStorage/WildRush/ErrorText")
	Launch = require("../../ReplicatedStorage/WildRush/Launch")
end

-- Majuscules francaises (string.upper de Luau ne touche pas aux lettres accentuees).
local ACCENTS = {
	["é"] = "É",
	["è"] = "È",
	["ê"] = "Ê",
	["à"] = "À",
	["â"] = "Â",
	["ô"] = "Ô",
	["î"] = "Î",
	["û"] = "Û",
	["ç"] = "Ç",
	["œ"] = "Œ",
}
function MapModel.upper(text)
	return (string.upper(text):gsub("[\195-\197][\128-\191]", function(ch)
		return ACCENTS[ch] or ch
	end))
end

-- Positions normalisees (0 a 1, x vers la droite, y vers le bas) de n etapes le long d'un trajet sinueux, de bas en
-- haut : l'etape 1 est en bas, la derniere en haut. n >= 1.
function MapModel.stepPositions(n)
	local out = {}
	local count = math.max(1, math.floor(n or 1))
	for i = 1, count do
		local t = count == 1 and 0.5 or (i - 1) / (count - 1)
		local y = 0.86 - 0.72 * t
		local x = 0.5 + 0.26 * math.sin(t * math.pi * 2.2 + 0.6)
		table.insert(out, { x = math.clamp(x, 0.14, 0.86), y = y })
	end
	return out
end

-- Segment du trajet entre deux points d'ecran (pixels) : milieu, longueur, angle en degres.
function MapModel.segment(ax, ay, bx, by)
	local dx, dy = bx - ax, by - ay
	return {
		cx = (ax + bx) / 2,
		cy = (ay + by) / 2,
		length = math.sqrt(dx * dx + dy * dy),
		angle = math.deg(math.atan2(dy, dx)),
	}
end

-- Etape courante (premier niveau « current »), nil si l'ile est terminee.
function MapModel.currentStep(map)
	for _, node in ipairs(map or {}) do
		if node.State == "current" then
			return node
		end
	end
	return nil
end

-- « Prochain arrêt : EXPLORATION 2 » ; ile terminee : « Île terminée ».
function MapModel.nextStopTitle(map)
	local node = MapModel.currentStep(map)
	if not node then
		return "Île terminée"
	end
	return string.format("Prochain arrêt : %s %d", node.Name, node.Id)
end

-- « Récompense d'exploration : +50 pièces · +20 points de saison par mission en partie » ou, pour un niveau de boss,
-- « Récompense du boss : +400 pièces · Lion ancestral ».
-- opts.Season : afficher les points de saison (defaut : drapeau Launch SEASON_COUNTER ; masques en sortie basique).
function MapModel.rewardLine(reward, opts)
	local season = (opts and opts.Season ~= nil) and opts.Season == true or Launch.on("SEASON_COUNTER")
	if type(reward) ~= "table" then
		return nil
	end
	local parts = {}
	if reward.Level then -- recompense de niveau (lot 4) : pieces + caisse (lot 6, a ouvrir) (+ boss final)
		local line = string.format("Récompense du niveau : +%d pièces", reward.Coins or 0)
		if reward.Crate then
			line ..= string.format(" + caisse %s (à ouvrir)", tostring(reward.Crate))
		end
		if reward.Trophy then
			line ..= " · " .. tostring(reward.Trophy)
		end
		return line
	end
	if (reward.Coins or 0) > 0 then
		table.insert(parts, string.format("+%d pièces", reward.Coins))
	end
	if season and (reward.XP or 0) > 0 then
		table.insert(parts, string.format("+%d points de saison", reward.XP))
	end
	local text = table.concat(parts, " · ")
	if reward.Trophy then
		text ..= (text ~= "" and " · " or "") .. tostring(reward.Trophy)
		return "Récompense du boss : " .. text
	end
	if reward.PerMission then
		text ..= " par mission en partie"
	end
	return "Récompense d'exploration : " .. text
end

-- Checklist : { { text, done } } ; objectif termine : « … (Terminé) ». format(o) donne le texte d'un objectif.
function MapModel.checklist(objectives, format)
	local out = {}
	for _, o in ipairs(objectives or {}) do
		local text = format(o)
		table.insert(out, { text = o.Done and (text .. " (Terminé)") or text, done = o.Done == true })
	end
	return out
end

-- Texte d'une etape : coche pour une etape faite, numero sinon (le cadenas des etapes verrouillees est dessine par
-- MapUI, sans caractere special que la police pourrait ne pas avoir).
function MapModel.stepGlyph(state, id)
	if state == "done" then
		return "OK" -- texte simple : aucun symbole que la police pourrait afficher en carre
	elseif state == "locked" then
		return ""
	end
	return tostring(id)
end

-- CARTE DES ILES (retour v76 « la carte, on voit rien ») : une liste lisible des 5 iles dans l'ordre, chacune avec son
-- etat (verrouillee / ouverte / terminee), son niveau n/5 et son boss final. Donnees : vue Progress (UnlockedIslands,
-- Island, Map = niveaux de l'ile active, LevelHistory = niveaux valides de toutes les iles). opts = { order, names,
-- bosses = { [ile] = nom du boss final }, levels = 5 }.
MapModel.StateText = { locked = "VERROUILLÉE", open = "OUVERTE", done = "TERMINÉE" }
MapModel.StateColor = { locked = { 95, 95, 105 }, open = { 235, 175, 30 }, done = { 50, 160, 80 } }

function MapModel.islandRows(progress, opts)
	opts = opts or {}
	local p = type(progress) == "table" and progress or {}
	local order = opts.order or { "Savanna", "Jungle", "Glacier", "Polar", "Antique" }
	local names = opts.names or {}
	local bosses = opts.bosses or {}
	local levels = opts.levels or 5
	local unlocked = {}
	for _, id in ipairs(type(p.UnlockedIslands) == "table" and p.UnlockedIslands or {}) do
		unlocked[id] = true
	end
	unlocked[order[1]] = true -- la premiere ile est toujours ouverte
	local claimed = {}
	for _, e in ipairs(type(p.LevelHistory) == "table" and p.LevelHistory or {}) do
		if type(e) == "table" and e.Island and type(e.Level) == "number" then
			claimed[e.Island] = claimed[e.Island] or {}
			claimed[e.Island][e.Level] = true
		end
	end
	-- ile active : celle de la vue ; a defaut la premiere ile ouverte et non terminee (sinon la premiere)
	local activeId = nil
	for _, id in ipairs(order) do
		if p.Island == id then
			activeId = id
		end
	end
	if activeId == nil then
		for _, id in ipairs(order) do
			local n = 0
			for level = 1, levels do
				if claimed[id] and claimed[id][level] then
					n += 1
				end
			end
			if activeId == nil and unlocked[id] and n < levels then
				activeId = id
			end
		end
		activeId = activeId or order[1]
	end
	local out = {}
	for i, id in ipairs(order) do
		local done = 0
		for level = 1, levels do
			if claimed[id] and claimed[id][level] then
				done += 1
			end
		end
		local active = activeId == id
		if active and type(p.Map) == "table" and #p.Map > 0 then
			local mapDone = 0
			for _, node in ipairs(p.Map) do
				if node.State == "done" then
					mapDone += 1
				end
			end
			done = math.max(done, mapDone)
		end
		local state
		if done >= levels then
			state = "done"
		elseif unlocked[id] or active then
			state = "open"
		else
			state = "locked"
		end
		local level = state == "done" and levels or (state == "open" and math.min(done + 1, levels) or 0)
		table.insert(out, {
			Index = i,
			Id = id,
			Name = names[id] or id,
			State = state,
			StateText = MapModel.StateText[state],
			Active = active,
			Done = done,
			Level = level,
			LevelText = state == "locked" and "Niveau –" or string.format("Niveau %d/%d", level, levels),
			BossText = "Boss : " .. tostring(bosses[id] or "?"),
		})
	end
	return out
end

-- ILLUSTRATION DES ILES (refonte C2, R43 « carte visuelle et lisible ») : chaque ile est une grande carte dessinee avec
-- des Frame (aucun asset) : ciel, sol, puis des formes propres au biome (herbe et acacias, arbres ronds, montagnes
-- enneigees, banquise, colonnes de marbre). Coordonnees normalisees (0 a 1) dans la carte ; Rot en degres ;
-- Round = arrondi en px (999 = cercle). Kind = nom de la forme (Frame « Art_<Kind><n> »).
local function s(kind, color, x, y, w, h, rot, round)
	return { Kind = kind, Color = color, X = x, Y = y, W = w, H = h, Rot = rot or 0, Round = round or 0 }
end
MapModel.Biomes = {
	Savanna = {
		Sky = { 250, 206, 120 },
		Ground = { 214, 186, 92 },
		Shapes = {
			s("Sun", { 255, 236, 140 }, 0.86, 0.2, 0.12, 0.22, 0, 999),
			s("Grass", { 186, 160, 70 }, 0.25, 0.8, 0.4, 0.1, 0, 12),
			s("Grass", { 190, 170, 80 }, 0.72, 0.86, 0.36, 0.08, 0, 12),
			s("Trunk", { 120, 82, 50 }, 0.22, 0.6, 0.03, 0.26),
			s("Crown", { 112, 150, 60 }, 0.22, 0.46, 0.22, 0.1, 0, 10),
			s("Trunk", { 120, 82, 50 }, 0.62, 0.62, 0.025, 0.2),
			s("Crown", { 120, 160, 64 }, 0.62, 0.5, 0.17, 0.08, 0, 10),
			s("Rock", { 190, 96, 60 }, 0.45, 0.72, 0.08, 0.12, 0, 4),
		},
	},
	Jungle = {
		Sky = { 120, 196, 150 },
		Ground = { 52, 120, 60 },
		Shapes = {
			s("River", { 70, 160, 210 }, 0.55, 0.85, 0.9, 0.08, -8, 10),
			s("Tree", { 40, 100, 48 }, 0.15, 0.45, 0.24, 0.5, 0, 999),
			s("Tree", { 60, 140, 60 }, 0.38, 0.38, 0.26, 0.56, 0, 999),
			s("Tree", { 34, 92, 44 }, 0.66, 0.42, 0.22, 0.46, 0, 999),
			s("Tree", { 72, 150, 70 }, 0.88, 0.36, 0.22, 0.5, 0, 999),
			s("Leaf", { 150, 210, 90 }, 0.3, 0.7, 0.12, 0.06, 30, 8),
			s("Flower", { 236, 80, 120 }, 0.52, 0.66, 0.05, 0.08, 0, 999),
		},
	},
	Glacier = {
		Sky = { 170, 210, 240 },
		Ground = { 126, 150, 176 },
		Shapes = {
			s("Mountain", { 96, 118, 150 }, 0.25, 0.7, 0.44, 0.8, 45),
			s("Snowcap", { 248, 252, 255 }, 0.25, 0.34, 0.16, 0.28, 45),
			s("Mountain", { 110, 134, 166 }, 0.62, 0.74, 0.4, 0.72, 45),
			s("Snowcap", { 240, 248, 255 }, 0.62, 0.42, 0.14, 0.24, 45),
			s("Mountain", { 84, 104, 136 }, 0.92, 0.78, 0.3, 0.56, 45),
			s("Ice", { 190, 230, 250 }, 0.5, 0.9, 0.9, 0.08, 0, 10),
		},
	},
	Polar = {
		Sky = { 196, 226, 248 },
		Ground = { 240, 248, 255 },
		Shapes = {
			s("Sea", { 80, 150, 210 }, 0.5, 0.92, 1, 0.16),
			s("Floe", { 255, 255, 255 }, 0.22, 0.86, 0.26, 0.08, 0, 10),
			s("Floe", { 236, 246, 255 }, 0.7, 0.9, 0.2, 0.06, 0, 10),
			s("Berg", { 214, 236, 252 }, 0.36, 0.56, 0.2, 0.36, 45),
			s("Berg", { 230, 244, 255 }, 0.76, 0.6, 0.14, 0.26, 45),
			s("Snow", { 255, 255, 255 }, 0.12, 0.2, 0.05, 0.08, 0, 999),
			s("Snow", { 255, 255, 255 }, 0.55, 0.14, 0.04, 0.07, 0, 999),
		},
	},
	Antique = {
		Sky = { 160, 200, 236 },
		Ground = { 232, 214, 170 },
		Shapes = {
			s("Roof", { 244, 240, 230 }, 0.5, 0.26, 0.5, 0.1, 0, 6),
			s("Column", { 250, 248, 240 }, 0.31, 0.5, 0.06, 0.4, 0, 3),
			s("Column", { 250, 248, 240 }, 0.44, 0.5, 0.06, 0.4, 0, 3),
			s("Column", { 250, 248, 240 }, 0.56, 0.5, 0.06, 0.4, 0, 3),
			s("Column", { 250, 248, 240 }, 0.69, 0.5, 0.06, 0.4, 0, 3),
			s("Step", { 214, 206, 190 }, 0.5, 0.72, 0.56, 0.06, 0, 3),
			s("Wall", { 180, 140, 100 }, 0.9, 0.7, 0.14, 0.3, 0, 2),
			s("Olive", { 120, 150, 70 }, 0.1, 0.62, 0.12, 0.2, 0, 999),
		},
	},
}

-- Barre « niveau n/5 » d'une ile : 5 segments, les `done` premiers remplis.
function MapModel.levelSegments(done, levels)
	local out = {}
	local n = math.max(1, math.floor(tonumber(levels) or 5))
	local d = math.clamp(math.floor(tonumber(done) or 0), 0, n)
	for i = 1, n do
		table.insert(out, { Index = i, Filled = i <= d })
	end
	return out
end

-- Pastille de recompense de l'ile active : « +250 » (pieces du niveau courant), nil sinon.
function MapModel.rewardBadge(map)
	local node = MapModel.currentStep(map)
	local r = node and node.Reward
	if type(r) == "table" and (tonumber(r.Coins) or 0) > 0 then
		return string.format("+%d", r.Coins)
	end
	return nil
end

-- Mise en page de l'ecran Carte (pixels) : une seule colonne scrollable, police >= 18 px, bouton fermer >= 48 px.
-- insetTop (facultatif, retour v98 S2) : hauteur reelle de la barre Roblox ; le haut du panneau reste dessous.
function MapModel.layout(viewW, viewH, insetTop)
	local w = (type(viewW) == "number" and viewW == viewW and viewW >= 100) and viewW or 800
	local h = (type(viewH) == "number" and viewH == viewH and viewH >= 100) and viewH or 600
	local portrait = w < h
	local margin = math.clamp(math.floor(math.min(w, h) * 0.03), 8, 20)
	local panelW = portrait and (w - 2 * margin) or math.min(math.floor(w * 0.62), 680)
	local bar = math.max(portrait and 50 or 40, (type(insetTop) == "number" and insetTop == insetTop) and insetTop or 0)
	local panelH = h - 2 * margin - bar -- laisse la barre Roblox libre
	local close = math.clamp(math.floor(math.min(w, h) * 0.12), 48, 64)
	local title = math.clamp(math.floor(h * 0.04), 24, 34)
	local body = math.clamp(math.floor(h * 0.026), 18, 24)
	local cardH = math.floor(body * 4.6)
	return {
		Portrait = portrait,
		Columns = 1,
		Margin = margin,
		PanelW = panelW,
		PanelH = panelH,
		PanelX = math.floor((w - panelW) / 2),
		PanelY = h - margin - panelH,
		Close = close,
		HeaderH = close + 8,
		TitleSize = title,
		BodySize = body,
		CardH = cardH,
		CardW = panelW - 2 * margin - 10,
	}
end

-- CAISSES DE NIVEAU (lot 6) : textes et animation, purs. Les donnees viennent de Progress.view (Crates, LevelHistory) ; le
-- serveur reste seul juge du contenu (pieces fixes, aucun hasard).

-- Total de caisses a ouvrir.
function MapModel.crateTotal(crates)
	local n = 0
	for _, c in ipairs(crates or {}) do
		n += math.max(0, tonumber(c.Count) or 0)
	end
	return n
end

-- Libelle du bouton d'acces : « RÉCOMPENSES » ou « RÉCOMPENSES (3) » quand des caisses attendent.
function MapModel.rewardsButtonText(crates)
	local n = MapModel.crateTotal(crates)
	return n > 0 and string.format("RÉCOMPENSES (%d)", n) or "RÉCOMPENSES"
end

-- Ligne d'une caisse : « Caisse Rare · Jungle · x2 : 300 pièces ». Le contenu est annonce avant l'ouverture.
function MapModel.crateRow(crate)
	return string.format(
		"Caisse %s · %s · x%d : %d pièces",
		tostring(crate.Name or crate.Tier),
		tostring(crate.IslandName or crate.Island),
		crate.Count or 0,
		crate.Coins or 0
	)
end

-- Ligne de la liste persistante : « Jungle · Niveau 2 : +250 pièces + caisse Améliorée ».
function MapModel.historyLine(entry, crateNames)
	if entry.Migrated then
		-- niveau marque par la migration d'une ancienne sauvegarde : validé, mais aucune pièce ni caisse n'est promise
		return string.format(
			"%s · Niveau %d : validé (ancienne sauvegarde)",
			tostring(entry.IslandName or entry.Island),
			entry.Level or 0
		)
	end
	local line = string.format(
		"%s · Niveau %d : +%d pièces",
		tostring(entry.IslandName or entry.Island),
		entry.Level or 0,
		entry.Coins or 0
	)
	if entry.Crate then
		line ..= " + caisse " .. tostring((crateNames or {})[entry.Crate] or entry.Crate)
	end
	return line
end

-- Resultat du serveur (CrateResult) -> texte affiche et conserve : « Caisse Rare ouverte : +300 pièces ».
function MapModel.openResultText(result, crateNames)
	if type(result) ~= "table" then
		return nil
	end
	if result.Ok then
		return string.format(
			"Caisse %s ouverte : +%d pièces",
			tostring((crateNames or {})[result.Tier] or result.Tier),
			result.Coins or 0
		)
	end
	return ErrorText.text(result.Reason, "Ouverture impossible.")
end

-- Animation d'ouverture : suite d'images fixes { t (secondes depuis le debut), angle (degres), scale, lid (0 a 1 : ouverture
-- du couvercle), glow (0 a 1) }. Determinee par le palier seulement (aucune valeur aleatoire) ; une caisse plus haute secoue
-- plus longtemps. Le dernier cadre montre la caisse ouverte.
function MapModel.openingFrames(tier)
	local shakes = tier == "Legendaire" and 8 or (tier == "Rare" and 6 or 4)
	local frames = {}
	for i = 1, shakes do
		table.insert(
			frames,
			{ t = (i - 1) * 0.1, angle = (i % 2 == 0) and 8 or -8, scale = 1 + i * 0.02, lid = 0, glow = 0 }
		)
	end
	local t = shakes * 0.1
	table.insert(frames, { t = t, angle = 0, scale = 1.2, lid = 0.4, glow = 0.5 })
	table.insert(frames, { t = t + 0.15, angle = 0, scale = 1.3, lid = 1, glow = 1 })
	table.insert(frames, { t = t + 0.4, angle = 0, scale = 1.15, lid = 1, glow = 0.6 })
	return frames
end

return MapModel
