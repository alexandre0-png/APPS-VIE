-- RunSummary : modele PUR de l'ecran de fin de course (aucun service Roblox, testable avec Lune).
-- Il ne decide de rien : il met en forme le message serveur « RunEnded » (Breakdown reel : Crates, CrateCoins, MissionCoins,
-- PerkCoins, Total, Mult, Zone) et compare deux vues « Progress » (avant la course / apres) pour montrer les points de saison
-- gagnes et les objectifs de niveau qui ont avance. Toute valeur absente est omise ou remplacee par 0 : jamais d'erreur.
local Strings = (function()
	if script and script.Parent then
		return require(script.Parent:WaitForChild("Strings"))
	end
	return require("./Strings")
end)()
local RunSummary = {}

-- Pas de raison « colere » : la colere pleine fait seulement se secouer la monture (la course continue).
RunSummary.Reasons = {
	Boss = "LE BOSS T’A ÉCRASÉ !", -- nom reel du boss ajoute par title() quand le serveur le donne
	Missed = "ANIMAL RATÉ : TU TOMBES !", -- cause (a) : retombee sans animal
	Obstacle = "CHOC CONTRE UN OBSTACLE !",
	Animal = "CHOC CONTRE UN ANIMAL !",
}
RunSummary.COUNT_TIME = 1.2 -- s : duree du compte a rebours des chiffres
RunSummary.MAX_OBJECTIVES = 4

local function int(v): number
	if type(v) ~= "number" or v ~= v then
		return 0
	end
	return math.max(0, math.floor(v))
end

function RunSummary.title(reason: string?, bossName: string?): string
	if reason == "Boss" and type(bossName) == "string" and bossName ~= "" then
		return Strings.upper(bossName) .. " T’A ÉCRASÉ !"
	end
	return RunSummary.Reasons[reason or ""] or "FIN DE COURSE"
end

-- « 1 500 » : milliers separes par une espace insecable (U+00A0, rendue par toutes les polices Roblox).
RunSummary.NBSP = "\u{00A0}"
function RunSummary.number(n: number): string
	local s = tostring(math.max(0, math.floor(n)))
	local out = s:reverse():gsub("(%d%d%d)", "%1" .. RunSummary.NBSP:reverse()):reverse()
	if out:sub(1, #RunSummary.NBSP) == RunSummary.NBSP then
		out = out:sub(#RunSummary.NBSP + 1)
	end
	return out
end
-- « 447 m » : format unique des distances (espace insecable avant l'unite).
function RunSummary.meters(n: number): string
	return RunSummary.number(n) .. RunSummary.NBSP .. "m"
end

-- Objectifs de niveau dont la progression a avance entre deux vues « Progress ». Retourne { {Kind, Gain, Stars, Done, Have, Target} }.
function RunSummary.objectiveGains(before: any, after: any): { any }
	local out = {}
	local newObjs = after and after.Level and after.Level.Objectives
	if type(newObjs) ~= "table" then
		return out
	end
	local oldByKind = {}
	local sameLevel = before and before.Level and after.Level and before.Level.Id == after.Level.Id
	if sameLevel and type(before.Level.Objectives) == "table" then
		for _, o in ipairs(before.Level.Objectives) do
			oldByKind[o.Kind] = o
		end
	end
	for _, o in ipairs(newObjs) do
		local old = oldByKind[o.Kind]
		local gain = int(o.Have) - (old and int(old.Have) or 0)
		local starGain = int(o.Stars) - (old and int(old.Stars) or 0)
		local newlyDone = o.Done == true and not (old and old.Done == true)
		if sameLevel and (gain > 0 or starGain > 0 or newlyDone) then
			table.insert(out, {
				Kind = o.Kind,
				Gain = math.max(gain, 0),
				Stars = int(o.Stars),
				Done = o.Done == true,
				Have = int(o.Have),
				Target = o.Target,
			})
		end
	end
	return out
end

-- Passage de niveau : l'identifiant du niveau courant a change.
function RunSummary.levelUp(before: any, after: any): boolean
	local a = before and before.Level and before.Level.Id
	local b = after and after.Level and after.Level.Id
	return a ~= nil and b ~= nil and a ~= b
end

-- data : message RunEnded ; before / after : vues Progress (peuvent etre nil) ; prevBest : record avant la course (nil = inconnu).
function RunSummary.build(data: any, before: any, after: any, prevBest: number?)
	data = data or {}
	local b = data.Breakdown or {}
	local distance = int(data.Distance)
	local best = int(data.Best)
	local summary = {
		Title = RunSummary.title(data.Reason, data.BossName),
		Distance = distance,
		Best = best,
		NewRecord = distance > 0
			and (prevBest ~= nil and distance > prevBest or (prevBest == nil and best == distance)),
		Crates = int(b.Crates),
		CrateCoins = int(b.CrateCoins ~= nil and b.CrateCoins or data.CoinsRun),
		MissionCoins = int(b.MissionCoins),
		PerkCoins = int(b.PerkCoins ~= nil and b.PerkCoins or data.PerkCoins),
		Mult = type(b.Mult) == "number" and b.Mult or 1,
		Captures = int(data.Captures),
		Wallet = int(data.Coins),
		SeasonGain = nil,
		Objectives = RunSummary.objectiveGains(before, after),
		LevelUp = RunSummary.levelUp(before, after),
	}
	summary.Total = int(b.Total ~= nil and b.Total or (summary.CrateCoins + summary.MissionCoins + summary.PerkCoins))
	if before and after and type(before.SeasonPoints) == "number" and type(after.SeasonPoints) == "number" then
		summary.SeasonGain = math.max(0, after.SeasonPoints - before.SeasonPoints)
		summary.Season = int(after.SeasonPoints)
	end
	return summary
end

-- Lignes d'affichage { {Label, Value, Color} } ; `t` (0..1) anime le compte a rebours des nombres (1 = valeurs finales).
-- opts.Season = false : pas de ligne « POINTS DE SAISON » (drapeau Launch SEASON_COUNTER du client).
function RunSummary.rows(summary, t: number?, opts: any?)
	local showSeason = not (type(opts) == "table" and opts.Season == false)
	local k = math.clamp(t or 1, 0, 1)
	local function count(n: number): number
		return math.floor(n * (1 - (1 - k) * (1 - k)) + 0.5) -- ralentit en fin de compte
	end
	local rows = {
		{ Label = "DISTANCE", Value = RunSummary.meters(count(summary.Distance)), Color = "White" },
		{
			Label = summary.NewRecord and "NOUVEAU RECORD !" or "RECORD",
			Value = RunSummary.meters(summary.NewRecord and count(summary.Distance) or summary.Best),
			Color = summary.NewRecord and "Gold" or "White",
		},
		{
			Label = "CAISSES DE PIÈCES",
			Value = string.format("%d · +%s", summary.Crates, RunSummary.number(count(summary.CrateCoins))),
			Color = "Gold",
		},
	}
	if summary.MissionCoins > 0 then
		table.insert(
			rows,
			{ Label = "MISSIONS", Value = string.format("+%d", count(summary.MissionCoins)), Color = "Gold" }
		)
	end
	if summary.PerkCoins > 0 then
		table.insert(
			rows,
			{ Label = "HABITATS", Value = string.format("+%d", count(summary.PerkCoins)), Color = "Gold" }
		)
	end
	table.insert(
		rows,
		{ Label = "TOTAL PIÈCES", Value = "+" .. RunSummary.number(count(summary.Total)), Color = "Gold" }
	)
	table.insert(rows, { Label = "CAPTURES", Value = tostring(summary.Captures), Color = "White" })
	if summary.SeasonGain ~= nil and showSeason then
		table.insert(
			rows,
			{ Label = "POINTS DE SAISON", Value = string.format("+%d", count(summary.SeasonGain)), Color = "Green" }
		)
	end
	return rows
end

-- Texte des objectifs avances (une ligne par objectif, plafonne). kindName(kind) -> libelle.
function RunSummary.objectiveLines(summary, kindName: ((string) -> string)?): { string }
	local lines = {}
	if summary.LevelUp then
		table.insert(lines, "NIVEAU SUIVANT DÉBLOQUÉ !")
	end
	for _, o in ipairs(summary.Objectives) do
		if #lines >= RunSummary.MAX_OBJECTIVES then
			break
		end
		local name = kindName and kindName(o.Kind) or o.Kind
		local prog = o.Target and string.format("%d/%d", o.Have, o.Target) or tostring(o.Have)
		local star = o.Done and "  (FAIT)" or ""
		table.insert(lines, string.format("%s +%d (%s)%s", name, o.Gain, prog, star))
	end
	return lines
end

return RunSummary
