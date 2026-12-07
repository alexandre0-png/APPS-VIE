-- Tests Lune de MissionBoard : renouvellement, compte a rebours, Mule (x2, plafonds, sans delai), defis quotidiens,
-- reclamation idempotente, et des modeles purs du client (MissionsModel, MapModel).
local process = require("@lune/process")
local MissionBoard = require("../src/ReplicatedStorage/WildRush/MissionBoard")
local Missions = require("../src/ReplicatedStorage/WildRush/Missions")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local MissionsModel = require("../src/StarterPlayer/StarterPlayerScripts/MissionsModel")
local MapModel = require("../src/StarterPlayer/StarterPlayerScripts/MapModel")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local DAY = 86400
local T0 = 1800000000 - (1800000000 % DAY) + 3600 -- 01:00 UTC d'un jour donne
local function done(board, now, mule)
	-- complete d_distance (500 m) en deux evenements
	MissionBoard.applyEvent(board, { type = "distance", amount = 400 }, now, mule)
	MissionBoard.applyEvent(board, { type = "distance", amount = 100 }, now, mule)
end
local function status(board, id, now, mule)
	for _, m in ipairs(MissionBoard.view(board, now, mule).Missions) do
		if m.id == id then
			return m.status
		end
	end
	return nil
end

-- tirage des defis : un par famille, deterministe par jour, change d'un jour a l'autre
local ids = MissionBoard.challengeIds(20000)
check("3 defis du jour, un par famille", #ids == 3 and ids[1]:find("c_dist") ~= nil and ids[2]:find("c_cap") ~= nil and ids[3]:find("c_exp") ~= nil)
check("tirage deterministe : meme jour = memes defis", table.concat(MissionBoard.challengeIds(20000), ",") == table.concat(ids, ","))
check("tirage : change sur 10 jours", (function()
	for d = 20001, 20010 do
		if table.concat(MissionBoard.challengeIds(d), ",") ~= table.concat(ids, ",") then
			return true
		end
	end
	return false
end)())
check("recompenses de defi plafonnees", (function()
	for _, def in ipairs(MissionBoard.ChallengeDefs) do
		if def.coins > MissionBoard.MAX_CHALLENGE_COINS or def.coins <= 0 then
			return false
		end
	end
	return true
end)())

-- compte a rebours : reclamer demarre le delai, le renouvellement arrive apres REFRESH_DELAY
local b = MissionBoard.newBoard(T0)
done(b, T0, 0)
check("mission terminee = reclamable", status(b, "d_distance", T0, 0) == "claimable")
local ok, reward = MissionBoard.claim(b, "d_distance", T0, 0)
check("reclamation : recompense de base (100 pieces), pas de Mule", ok and reward.coins == 100 and reward.mult == 1)
check("reclamation : compte a rebours demarre (1 h par defaut)", b.refreshAt == T0 + MissionBoard.REFRESH_DELAY and MissionBoard.REFRESH_DELAY == 3600)
check("reclamer deux fois = une seule recompense", select(1, MissionBoard.claim(b, "d_distance", T0 + 1, 0)) == false and select(2, MissionBoard.claim(b, "d_distance", T0 + 1, 0)) == "deja_reclamee")
check("vue : RefreshIn = temps restant", MissionBoard.view(b, T0 + 600, 0).RefreshIn == 3000)
check("avant la fin du delai : toujours reclamee", status(b, "d_distance", T0 + 3599, 0) == "claimed")
check("apres le delai : mission renouvelee (progression a zero)", status(b, "d_distance", T0 + 3600, 0) == "active" and b.missions.progress["d_distance"] == nil and b.refreshAt == 0)
check("le delai n'est pas relance par une 2e reclamation (compte unique)", (function()
	local c = MissionBoard.newBoard(T0)
	done(c, T0, 0)
	MissionBoard.claim(c, "d_distance", T0, 0)
	MissionBoard.applyEvent(c, { type = "capture", animal = "Zebra" }, T0 + 10, 0)
	MissionBoard.applyEvent(c, { type = "capture", animal = "Zebra" }, T0 + 10, 0)
	MissionBoard.applyEvent(c, { type = "capture", animal = "Zebra" }, T0 + 10, 0)
	MissionBoard.claim(c, "d_capture", T0 + 1200, 0)
	return c.refreshAt == T0 + 3600
end)())
check("horodatage incoherent (trop lointain) ramene au delai maximal", (function()
	local c = MissionBoard.fromSaved(nil, T0 + 99999999, nil, T0)
	c.missions.claimed["p_boss"] = true
	MissionBoard.tick(c, T0, 0)
	return c.refreshAt == T0 + 3600
end)())
check("sans mission reclamee : pas de compte a rebours", (function()
	local c = MissionBoard.fromSaved(nil, T0 + 100, nil, T0)
	MissionBoard.tick(c, T0, 0)
	return c.refreshAt == 0
end)())

-- Mule : sans delai, x2 plafonne, gemmes non doublees, expiree = comportement normal
local m = MissionBoard.newBoard(T0)
local mule = T0 + 7 * DAY
done(m, T0, mule)
local okM, rewM = MissionBoard.claim(m, "d_distance", T0, mule)
check("Mule : pieces x2", okM and rewM.coins == 200 and rewM.mult == 2)
check("Mule : missions illimitees (renouvelee tout de suite, aucun compte a rebours)", status(m, "d_distance", T0, mule) == "active" and m.refreshAt == 0 and MissionBoard.view(m, T0, mule).RefreshIn == 0)
done(m, T0, mule)
check("Mule : peut etre completee et reclamee a nouveau aussitot", select(1, MissionBoard.claim(m, "d_distance", T0, mule)) == true)
check("Mule : gemmes non doublees", (function()
	local c = MissionBoard.newBoard(T0)
	MissionBoard.applyEvent(c, { type = "habitat_upgrade" }, T0, mule)
	local _, r = MissionBoard.claim(c, "p_habitat", T0, mule)
	return r.coins == 500 and r.gems == 1
end)())
check("Mule : gain d'une reclamation plafonne a MAX_CLAIM_COINS", (function()
	local c = MissionBoard.newBoard(T0)
	local saved = Missions.CONFIG.Defs[1].reward.coins
	Missions.CONFIG.Defs[1].reward.coins = 4000
	done(c, T0, mule)
	local _, r = MissionBoard.claim(c, "d_distance", T0, mule)
	Missions.CONFIG.Defs[1].reward.coins = saved
	return r.coins == MissionBoard.MAX_CLAIM_COINS
end)())
check("Mule expiree : retour au delai normal", (function()
	local c = MissionBoard.newBoard(T0)
	done(c, mule + 10, mule)
	local _, r = MissionBoard.claim(c, "d_distance", mule + 10, mule) -- mule == maintenant - 10 : expiree
	return r.coins == 100 and c.refreshAt == mule + 10 + 3600
end)())
check("Mule qui expire avec des missions reclamees : le compte a rebours demarre", (function()
	local c = MissionBoard.newBoard(T0)
	MissionBoard.tick(c, T0, mule)
	c.missions.claimed["p_boss"] = true -- reclamee pendant la Mule (rare : ecrite hors du flux normal)
	MissionBoard.tick(c, mule + 5, mule)
	return c.refreshAt == mule + 5 + 3600
end)())
check("MuleActive : strictement futur", MissionBoard.muleActive(T0 + 1, T0) and not MissionBoard.muleActive(T0, T0) and not MissionBoard.muleActive(nil, T0))

-- defis : progression par evenements serveur, plafonds, reclamation idempotente par jour
local c = MissionBoard.newBoard(T0)
local today = MissionBoard.challengeIds(MissionBoard.dayKey(T0))
local view = MissionBoard.view(c, T0, 0)
check("vue : 3 defis, aucun reclamable au depart", #view.Challenges == 3 and view.Challenges[1].status == "active")
local distDef = view.Challenges[1]
MissionBoard.applyEvent(c, { type = "distance", amount = 999999 }, T0, 0)
check("distance : un evenement est plafonne a 1000", c.challenges.progress[today[1]] == math.min(1000, distDef.target))
check("evenement invalide ignore (NaN, negatif, texte)", (function()
	local before = c.challenges.progress[today[1]]
	MissionBoard.applyEvent(c, { type = "distance", amount = 0 / 0 }, T0, 0)
	MissionBoard.applyEvent(c, { type = "distance", amount = -5 }, T0, 0)
	MissionBoard.applyEvent(c, { type = "distance", amount = "9" }, T0, 0)
	MissionBoard.applyEvent(c, 5, T0, 0)
	return c.challenges.progress[today[1]] == before
end)())
for _ = 1, 12 do
	MissionBoard.applyEvent(c, { type = "distance", amount = 1000 }, T0, 0)
	MissionBoard.applyEvent(c, { type = "capture", animal = "Zebra" }, T0, 0)
	MissionBoard.applyEvent(c, { type = "finish_run", animal = "Zebra" }, T0, 0)
end
check("defis termines : 3 reclamables", (function()
	for _, ch in ipairs(MissionBoard.view(c, T0, 0).Challenges) do
		if ch.status ~= "claimable" then
			return false
		end
	end
	return true
end)())
local okC, rC = MissionBoard.claim(c, today[1], T0, 0)
check("defi reclame : pieces plafonnees", okC and rC.coins > 0 and rC.coins <= MissionBoard.MAX_CHALLENGE_COINS and rC.gems == 0)
check("defi : reclamation idempotente (deux fois = une)", select(2, MissionBoard.claim(c, today[1], T0 + 5, 0)) == "deja_reclamee")
check("defi : Mule = pieces x2 (plafonnees)", (function()
	local ok2, r2 = MissionBoard.claim(c, today[2], T0, mule)
	local def = nil
	for _, d in ipairs(MissionBoard.ChallengeDefs) do
		if d.id == today[2] then def = d end
	end
	return ok2 and r2.coins == math.min(def.coins * 2, MissionBoard.MAX_CLAIM_COINS)
end)())
check("defi : un defi d'un autre jour est refuse", select(2, MissionBoard.claim(c, "c_dist_zzz", T0, 0)) == "inconnue" and (function()
	local other = nil
	for _, d in ipairs(MissionBoard.ChallengeDefs) do
		if not table.find(today, d.id) then other = d.id break end
	end
	return select(2, MissionBoard.claim(c, other, T0, 0)) == "inconnue"
end)())
check("defi incomplet non reclamable", (function()
	local fresh = MissionBoard.newBoard(T0)
	return select(2, MissionBoard.claim(fresh, today[1], T0, 0)) == "incomplete"
end)())
check("nouveau jour : defis tires de nouveau, progression et reclamations remises a zero", (function()
	local nextDay = T0 + DAY
	local v = MissionBoard.view(c, nextDay, 0)
	return c.challenges.day == MissionBoard.dayKey(nextDay) and v.Challenges[1].progress == 0 and v.Challenges[1].status == "active" and next(c.challenges.claimed) == nil
end)())
check("jour precedent : jamais de retour en arriere", (function()
	local before = c.challenges.day
	MissionBoard.tick(c, T0 - 5 * DAY, 0)
	return c.challenges.day == before
end)())
check("DayLeft : secondes avant minuit UTC", MissionBoard.view(MissionBoard.newBoard(T0), T0, 0).DayLeft == DAY - 3600)

-- persistance : toSaved -> sanitize -> fromSaved conserve l'etat
local saved = MissionBoard.newBoard(T0)
done(saved, T0, 0)
MissionBoard.claim(saved, "d_distance", T0, 0)
MissionBoard.applyEvent(saved, { type = "capture", animal = "Zebra" }, T0, 0)
local sm, sr, sc = MissionBoard.toSaved(saved)
local clean = Profile.sanitize({ Version = 2, Missions = sm, MissionsRefreshAt = sr, Challenges = sc })
local back = MissionBoard.fromSaved(clean.Missions, clean.MissionsRefreshAt, clean.Challenges, T0 + 60)
check("persistance : reclamation, compte a rebours et defis retrouves apres sanitize", back.missions.claimed["d_distance"] == true and back.refreshAt == T0 + 3600 and back.challenges.progress[today[2]] == 1)
check("fromSaved : donnees corrompues = tableau neuf", (function()
	local x = MissionBoard.fromSaved("x", "y", { Day = "z", Progress = 3 }, T0)
	return x.refreshAt == 0 and x.challenges.day == MissionBoard.dayKey(T0)
end)())
check("sanitize : defis bornes (ids, compteurs)", (function()
	local sc2 = Profile.cleanChallenges({ Day = 20000, Progress = { c_dist_a = 1e12, [5] = 1, ["x"] = -3 }, Claimed = { c_dist_a = true, y = "oui" } })
	return sc2.Day == 20000 and sc2.Progress.c_dist_a == 1000000 and sc2.Progress.x == 0 and sc2.Claimed.c_dist_a == true and sc2.Claimed.y == nil
end)())

-- durees lisibles
check("formatDuration", MissionBoard.formatDuration(3600) == "1h 0m" and MissionBoard.formatDuration(3599) == "59m 59s" and MissionBoard.formatDuration(12) == "12s" and MissionBoard.formatDuration(90000) == "1j 1h" and MissionBoard.formatDuration(-4) == "0s")

-- MissionsModel : lignes, compte a rebours, bandeau Mule (produit non branche = BIENTOT)
local prog = { Missions = MissionBoard.view(MissionBoard.newBoard(T0), T0, 0).Missions, Challenges = MissionBoard.view(MissionBoard.newBoard(T0), T0, 0).Challenges, Board = { Mult = 2 } }
check("lignes : recompense doublee affichee sous Mule", MissionsModel.rows(prog, "missions")[1].rewardText == "200 pièces")
check("lignes : onglet defis", #MissionsModel.rows(prog, "challenges") == 3 and MissionsModel.rows(prog, "challenges")[1].progressText:find("/") ~= nil)
check("compte a rebours : texte et decompte local", MissionsModel.countdown({ RefreshIn = 3600 }, 0) == "Compte à rebours des nouvelles missions 1h 0m" and MissionsModel.countdown({ RefreshIn = 3600 }, 3600) == nil and MissionsModel.countdown({ RefreshIn = 3600, MuleActive = true }, 0) == nil)
local banner = MissionsModel.muleBanner({ MuleActive = false })
check("bandeau Mule : produit sans Id = BIENTOT, non achetable, prix 799 R$", banner.ButtonText == "BIENTÔT" and banner.CanBuy == false and banner.PriceText == "799 R$")
check("bandeau Mule active : duree restante / permanente", MissionsModel.muleBanner({ MuleActive = true, MuleLeft = 3600 }).Subtitle:find("1h 0m") ~= nil and MissionsModel.muleBanner({ MuleActive = true, MuleForever = true }).Subtitle:find("permanente") ~= nil)
check("offre Premier Rodeo : visible tant que eligible, masquee sinon", MissionsModel.firstRodeoOffer({ Packs = { FirstRodeoPack = { Eligible = true, Left = 3 * DAY } } }, 0) ~= nil and MissionsModel.firstRodeoOffer({ Packs = { FirstRodeoPack = { Eligible = false, Left = 0 } } }, 0) == nil and MissionsModel.firstRodeoOffer({ Packs = { FirstRodeoPack = { Eligible = true, Left = 10 } } }, 11) == nil)

-- MapModel : trajet, prochain arret, recompense, checklist
local map = {
	{ Id = 1, Name = "Découverte", State = "done", Objectives = {}, Reward = { Coins = 50, XP = 20, PerMission = true } },
	{ Id = 2, Name = "Exploration", State = "current", Objectives = { { Kind = "A", Done = true }, { Kind = "B", Done = false } }, Reward = { Coins = 50, XP = 20, PerMission = true } },
	{ Id = 3, Name = "Expert", State = "locked", Objectives = {}, Reward = { Coins = 400, Trophy = "Lion ancestral" } },
}
check("prochain arret : etape courante", MapModel.nextStopTitle(map) == "Prochain arrêt : Exploration 2" and MapModel.nextStopTitle({ { State = "done", Id = 1, Name = "x" } }) == "Île terminée")
check("recompense d'exploration (pieces + XP par mission)", MapModel.rewardLine(map[2].Reward) == "Récompense d'exploration : +50 pièces · +20 XP par mission en partie")
check("recompense de boss (pieces + animal)", MapModel.rewardLine(map[3].Reward) == "Récompense du boss : +400 pièces · Lion ancestral" and MapModel.rewardLine(nil) == nil)
local list = MapModel.checklist(map[2].Objectives, function(o) return o.Kind end)
check("checklist : « (Terminé) » seulement pour les objectifs faits", list[1].text == "A (Terminé)" and list[1].done and list[2].text == "B" and not list[2].done)
check("trajet : positions normalisees, de bas en haut", (function()
	local pts = MapModel.stepPositions(5)
	if #pts ~= 5 or pts[1].y <= pts[5].y then return false end
	for _, p in ipairs(pts) do
		if p.x < 0 or p.x > 1 or p.y < 0 or p.y > 1 then return false end
	end
	return #MapModel.stepPositions(1) == 1
end)())
check("segment : longueur et angle", (function()
	local s = MapModel.segment(0, 0, 3, 4)
	return math.abs(s.length - 5) < 1e-9 and s.cx == 1.5 and s.cy == 2 and math.abs(MapModel.segment(0, 0, 0, 10).angle - 90) < 1e-9
end)())
check("glyphes d'etape : coche, numero, cadenas dessine", MapModel.stepGlyph("done", 1) == "✔" and MapModel.stepGlyph("current", 2) == "2" and MapModel.stepGlyph("locked", 3) == "")

print(("missionboard : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
