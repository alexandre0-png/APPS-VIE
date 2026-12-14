-- Tests Lune de MissionBoard (lot 7) : succes reclames une fois, quotidiennes / hebdomadaires par cle de jour et de semaine,
-- Mule (x2 sur quotidiennes / hebdomadaires, plus de renouvellement), persistance, et modeles purs du client
-- (MissionsModel, MapModel). Le detail du cycle (changement de jour, anti-doublon, horloge) est dans missioncycle.luau.
local process = require("@lune/process")
local MissionBoard = require("../src/ReplicatedStorage/WildRush/MissionBoard")
local MissionCycle = require("../src/ReplicatedStorage/WildRush/MissionCycle")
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
local mule = T0 + 10 * DAY

-- succes : reclames une seule fois, pour toujours (plus de renouvellement horaire)
local b = MissionBoard.newBoard(T0, 1)
MissionBoard.applyEvent(b, { type = "habitat_upgrade" }, T0, 1)
local ok1, r1 = MissionBoard.claim(b, "p_habitat", T0, 0, 1)
check("succes reclame : +250 pieces +1 gemme", ok1 and r1.coins == 250 and r1.gems == 1 and r1.mult == 1)
check(
	"succes : deuxieme reclamation refusee",
	select(2, MissionBoard.claim(b, "p_habitat", T0 + 5, 0, 1)) == "deja_reclamee"
)
check(
	"succes : jamais renouvele, meme 60 jours plus tard",
	(function()
		MissionBoard.tick(b, T0 + 60 * DAY, 1)
		MissionBoard.applyEvent(b, { type = "habitat_upgrade" }, T0 + 60 * DAY, 1)
		return select(2, MissionBoard.claim(b, "p_habitat", T0 + 60 * DAY, 0, 1)) == "deja_reclamee"
	end)()
)
check(
	"succes : la Mule ne double pas un succes",
	(function()
		local c = MissionBoard.newBoard(T0, 1)
		MissionBoard.applyEvent(c, { type = "habitat_upgrade" }, T0, 1)
		local _, r = MissionBoard.claim(c, "p_habitat", T0, mule, 1)
		return r.coins == 250 and r.mult == 1
	end)()
)
check("succes : id inconnu refuse", select(2, MissionBoard.claim(b, "zzz", T0, 0, 1)) == "inconnue")

-- quotidiennes : evenements serveur, reclamation idempotente, Mule x2 plafonnee
-- v98 S4 : `rank` des appels = palier 1..25 ; missions « en une course » (evenement run a champs), filtres (fancy).
local function finishDaily(board, now, rank)
	for _, id in board.cycle.d.ids do
		for _, def in MissionCycle.DailyDefs do
			if def.id == id then
				local ev = { type = def.event, amount = 1000 }
				if def.field then
					ev[def.field] = 100000
				end
				for k, v in def.filter or {} do
					ev[k] = v
				end
				for _ = 1, 60 do
					MissionBoard.applyEvent(board, ev, now, rank)
				end
			end
		end
	end
end
local c = MissionBoard.newBoard(T0, 1)
finishDaily(c, T0, 1)
local view = MissionBoard.view(c, T0, 0, 1)
check("vue : 3 quotidiennes, 5 hebdomadaires, 3 bonus", #view.Daily == 3 and #view.Weekly == 5 and #view.Bonuses == 3)
local firstDaily = view.Daily[1]
check("quotidienne terminee : reclamable", firstDaily.status == "claimable")
local okD, rD = MissionBoard.claim(c, firstDaily.id, T0, 0, 1)
-- v98 S4 : la 1re quotidienne du jour est la facile (1 etoile) : 80 pieces en Savane (100 avant, cibles plus dures)
check("quotidienne facile reclamee : 80 pieces en Savane", okD and rD.coins == 80 and rD.gems == 0 and rD.mult == 1)
check(
	"quotidienne : une seule fois par jour",
	select(2, MissionBoard.claim(c, firstDaily.id, T0 + 5, 0, 1)) == "deja_reclamee"
)
check(
	"quotidienne moyenne : Mule = pieces x2 (120 x 2)",
	(function()
		local ok2, r2 = MissionBoard.claim(c, view.Daily[2].id, T0, mule, 1)
		return ok2 and r2.coins == 240 and r2.mult == 2
	end)()
)
check(
	"bonus 5/5 en Antique : 3 200 pieces, jamais doubles par la Mule, sous le plafond",
	(function()
		-- palier 21 = Antique niveau 1 (v98 S4 : palier = (rang - 1) x 5 + niveau)
		local x = MissionBoard.newBoard(T0, 21)
		for _, id in x.cycle.w.ids do
			x.cycle.w.claimed[id] = true
		end
		local ok2, r2 = MissionBoard.claim(x, "bonus_week5", T0, mule, 21)
		local _, r3 = MissionBoard.claim(MissionBoard.newBoard(T0, 21), "bonus_week5", T0, 0, 21) -- non eligible : refus
		return ok2
			and r2.coins == 3200
			and r2.mult == 1
			and r2.coins <= MissionBoard.MAX_CLAIM_COINS
			and r3 == "incomplete"
	end)()
)
check(
	"evenement invalide ignore (NaN, negatif, texte, table)",
	(function()
		local x = MissionBoard.newBoard(T0, 1)
		MissionBoard.applyEvent(x, { type = "distance", amount = 0 / 0 }, T0, 1)
		MissionBoard.applyEvent(x, { type = "distance", amount = -5 }, T0, 1)
		MissionBoard.applyEvent(x, { type = "distance", amount = "9" }, T0, 1)
		MissionBoard.applyEvent(x, 5, T0, 1)
		for _, v in MissionBoard.view(x, T0, 0, 1).Daily do
			if v.progress ~= 0 then
				return false
			end
		end
		return true
	end)()
)
check(
	"MuleActive : strictement futur",
	MissionBoard.muleActive(T0 + 1, T0) and not MissionBoard.muleActive(T0, T0) and not MissionBoard.muleActive(nil, T0)
)
check(
	"isCycle : d_ w_ bonus_ seulement",
	MissionBoard.isCycle("d_coins")
		and MissionBoard.isCycle("w_rare")
		and MissionBoard.isCycle("bonus_day")
		and not MissionBoard.isCycle("p_rare")
		and not MissionBoard.isCycle(5)
)
check(
	"DayLeft : secondes avant minuit UTC",
	MissionBoard.view(MissionBoard.newBoard(T0, 1), T0, 0, 1).DayLeft == DAY - 3600
)

-- persistance : toSaved -> sanitize -> fromSaved conserve l'etat (reclamation comprise)
local saved = MissionBoard.newBoard(T0, 1)
finishDaily(saved, T0, 1)
local dId = MissionCycle.dailyIds(MissionCycle.dayKey(T0), 1)[1]
MissionBoard.claim(saved, dId, T0, 0, 1)
MissionBoard.applyEvent(saved, { type = "habitat_upgrade" }, T0, 1)
MissionBoard.claim(saved, "p_habitat", T0, 0, 1)
local clean = Profile.sanitize({ Version = 2, Missions = MissionBoard.toSaved(saved) })
local back = MissionBoard.fromSaved(clean.Missions, T0 + 60, 1)
check(
	"persistance : reclamation du jour et succes retrouves apres sanitize",
	back.cycle.d.claimed[dId] == true and back.missions.claimed["p_habitat"] == true
)
check(
	"persistance : reclamer encore apres rechargement = refuse",
	select(2, MissionBoard.claim(back, dId, T0 + 60, 0, 1)) == "deja_reclamee"
)
check(
	"fromSaved : donnees corrompues = tableau neuf",
	(function()
		local x = MissionBoard.fromSaved("x", T0, 1)
		local y = MissionBoard.fromSaved({ cycle = { d = { day = "z" }, w = 5 } }, T0, 1)
		return x.cycle.d.day == MissionCycle.dayKey(T0) and y.cycle.d.day == MissionCycle.dayKey(T0)
	end)()
)
check(
	"ancienne sauvegarde (dayKey, daily, anciens ids) migree sans erreur",
	(function()
		local old = {
			version = 1,
			dayKey = 20000,
			daily = { "d_distance" },
			progress = { d_distance = 400, p_rare = 1 },
			claimed = { d_distance = true, p_rare = true },
		}
		local x = MissionBoard.fromSaved(old, T0, 1)
		return x.missions.claimed.p_rare == true
			and x.missions.progress.d_distance == nil
			and x.cycle.d.day == MissionCycle.dayKey(T0)
	end)()
)

-- v98 S4 : rattrapage des succes par paliers depuis le profil (Progress.attach)
check(
	"seedRecords : un ancien record de 5 300 m rend 2 000 et 5 000 m reclamables, sans rien verser",
	(function()
		local x = MissionBoard.newBoard(T0, 1)
		local done = MissionBoard.seedRecords(x, { distance = 5300 })
		local ok, r = MissionBoard.claim(x, "p_dist_5000", T0, mule, 1)
		return #done == 2 and ok and r.coins == 1500 and r.mult == 1
	end)()
)

-- durees lisibles
check(
	"formatDuration",
	MissionBoard.formatDuration(3600) == "1h 0m"
		and MissionBoard.formatDuration(3599) == "59m 59s"
		and MissionBoard.formatDuration(12) == "12s"
		and MissionBoard.formatDuration(90000) == "1j 1h"
		and MissionBoard.formatDuration(-4) == "0s"
)

-- MissionsModel : lignes par onglet, compte a rebours, bandeau Mule
local v0 = MissionBoard.view(MissionBoard.newBoard(T0, 1), T0, 0, 1)
local prog = {
	Missions = v0.Missions,
	Daily = v0.Daily,
	Weekly = v0.Weekly,
	Bonuses = v0.Bonuses,
	Board = { Mult = 2, DayLeft = 7200, WeekLeft = 90000 },
}
check(
	"onglets : quotidiennes, hebdomadaires, succes",
	#MissionsModel.TABS == 3
		and MissionsModel.TABS[1].Id == "daily"
		and MissionsModel.TABS[2].Id == "weekly"
		and MissionsModel.TABS[3].Id == "missions"
)
check(
	"lignes quotidiennes : 3 + bonus ; recompense doublee sous Mule (facile 80 x 2) ; etoiles transmises",
	#MissionsModel.rows(prog, "daily") == 4
		and MissionsModel.rows(prog, "daily")[1].rewardText == "160 pièces"
		and MissionsModel.rows(prog, "daily")[1].stars == 1
		and MissionsModel.rows(prog, "daily")[3].stars == 3
)
check("lignes : le bonus du jour n'est jamais double", MissionsModel.rows(prog, "daily")[4].rewardText == "150 pièces")
check(
	"lignes hebdomadaires : 5 + 2 bonus",
	#MissionsModel.rows(prog, "weekly") == 7 and MissionsModel.rows(prog, "weekly")[1].progressText:find("/") ~= nil
)
check(
	"lignes succes : toutes (4 historiques + 14 par paliers, v98 S4), jamais doubles",
	#MissionsModel.rows(prog, "missions") == #Missions.CONFIG.Defs
		and MissionsModel.rows(prog, "missions")[1].rewardText == "200 pièces"
		and MissionsModel.rows(prog, "missions")[1].canClaim == false
)
check(
	"compte a rebours : quotidiennes / hebdomadaires / aucun pour les succes",
	(function()
		local t1, l1 = MissionsModel.countdown(prog.Board, 0, "daily")
		local t2 = MissionsModel.countdown(prog.Board, 0, "weekly")
		local t3, l3 = MissionsModel.countdown(prog.Board, 7200, "daily")
		return t1 == "Nouvelles quotidiennes dans 2h 0m"
			and l1 == 7200
			and t2 == "Nouvelles hebdomadaires dans 1j 1h"
			and l3 == 0
			and t3 ~= nil
			and MissionsModel.countdown(prog.Board, 0, "missions") == nil
	end)()
)
local banner = MissionsModel.muleBanner({ MuleActive = false })
check(
	"bandeau Mule : produit cree (Id) = ACHETER, achetable, prix 799 R$",
	banner.ButtonText == "ACHETER" and banner.CanBuy == true and banner.PriceText == "799\u{00A0}R$"
)
check(
	"bandeau Mule active : duree restante / permanente",
	MissionsModel.muleBanner({ MuleActive = true, MuleLeft = 3600 }).Subtitle:find("1h 0m") ~= nil
		and MissionsModel.muleBanner({ MuleActive = true, MuleForever = true }).Subtitle:find("permanente") ~= nil
)
check(
	"offre Premier Rodeo : visible tant que eligible, masquee sinon",
	MissionsModel.firstRodeoOffer({ Packs = { FirstRodeoPack = { Eligible = true, Left = 3 * DAY } } }, 0) ~= nil
		and MissionsModel.firstRodeoOffer({ Packs = { FirstRodeoPack = { Eligible = false, Left = 0 } } }, 0) == nil
		and MissionsModel.firstRodeoOffer({ Packs = { FirstRodeoPack = { Eligible = true, Left = 10 } } }, 11)
			== nil
)

-- MapModel : trajet, prochain arret, recompense, checklist
local map = {
	{
		Id = 1,
		Name = "Découverte",
		State = "done",
		Objectives = {},
		Reward = { Coins = 50, XP = 20, PerMission = true },
	},
	{
		Id = 2,
		Name = "Exploration",
		State = "current",
		Objectives = { { Kind = "A", Done = true }, { Kind = "B", Done = false } },
		Reward = { Coins = 50, XP = 20, PerMission = true },
	},
	{ Id = 3, Name = "Expert", State = "locked", Objectives = {}, Reward = { Coins = 400, Trophy = "Lion ancestral" } },
}
check(
	"prochain arret : etape courante",
	MapModel.nextStopTitle(map) == "Prochain arrêt : Exploration 2"
		and MapModel.nextStopTitle({ { State = "done", Id = 1, Name = "x" } }) == "Île terminée"
)
check(
	"recompense d'exploration (pieces + points de saison par mission)",
	MapModel.rewardLine(map[2].Reward, { Season = true })
		== "Récompense d'exploration : +50 pièces · +20 points de saison par mission en partie"
)
check(
	"recompense de boss (pieces + animal)",
	MapModel.rewardLine(map[3].Reward) == "Récompense du boss : +400 pièces · Lion ancestral"
		and MapModel.rewardLine(nil) == nil
)
local list = MapModel.checklist(map[2].Objectives, function(o)
	return o.Kind
end)
check(
	"checklist : « (Terminé) » seulement pour les objectifs faits",
	list[1].text == "A (Terminé)" and list[1].done and list[2].text == "B" and not list[2].done
)
check(
	"trajet : positions normalisees, de bas en haut",
	(function()
		local pts = MapModel.stepPositions(5)
		if #pts ~= 5 or pts[1].y <= pts[5].y then
			return false
		end
		for _, p in ipairs(pts) do
			if p.x < 0 or p.x > 1 or p.y < 0 or p.y > 1 then
				return false
			end
		end
		return #MapModel.stepPositions(1) == 1
	end)()
)
check(
	"segment : longueur et angle",
	(function()
		local s = MapModel.segment(0, 0, 3, 4)
		return math.abs(s.length - 5) < 1e-9
			and s.cx == 1.5
			and s.cy == 2
			and math.abs(MapModel.segment(0, 0, 0, 10).angle - 90) < 1e-9
	end)()
)
check(
	"glyphes d'etape : coche, numero, cadenas dessine",
	MapModel.stepGlyph("done", 1) == "OK"
		and MapModel.stepGlyph("current", 2) == "2"
		and MapModel.stepGlyph("locked", 3) == ""
)

print(("missionboard : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
