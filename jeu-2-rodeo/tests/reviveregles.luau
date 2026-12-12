-- Tests Lune du REVIVE (regle R30) : reapparition a >= 40 m en arriere de l'obstacle / animal mortel, 60 m degages autour,
-- 3 s de protection totale (compte a rebours 3 2 1) pendant lesquelles la vitesse remonte progressivement. Limite de 3 par
-- course et deux boutons (Robux 45 R$, seconde chance en pieces) inchanges. Logique PURE (Revive, ReviveView).
local fs = require("@lune/fs")
local process = require("@lune/process")
local Revive = require("../src/ReplicatedStorage/WildRush/Revive")
local ReviveView = require("../src/ReplicatedStorage/WildRush/ReviveView")
local Rules = require("../src/ReplicatedStorage/WildRush/Rules")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- 1. Point de reapparition : au moins 40 m derriere ce qui a tue (le joueur court vers -Z : derriere = Z plus grand)
check("recul : 40 m", Revive.BACK == 40)
check("degagement : 60 m", Revive.CLEAR_RADIUS == 60)
check("protection : 3 s", Revive.PROTECT_SECONDS == 3)
check("derriere l'obstacle mortel", Revive.respawnZ(-1000, -1003) == -1000 + 40)
check("derriere le point de mort si l'obstacle est deja depasse", Revive.respawnZ(-1000, -990) == -990 + 40)
check("chute (animal rate) : 40 m derriere le point de chute", Revive.respawnZ(-500, nil) == -460)
check("entrees invalides : point de mort + 40", Revive.respawnZ(-500, 0 / 0) == -460)
check("jamais devant le depart (Z <= 0)", Revive.respawnZ(-10, -12) == 0)
check("obstacle a 40 m : degage", Revive.inClearZone(-960, -1000))
check("obstacle a 59 m : degage", Revive.inClearZone(-960 + 59, -960))
check("obstacle a 61 m : garde", not Revive.inClearZone(-960 - 61, -960))

-- 2. Protection : compte a rebours visible, vitesse qui remonte progressivement
check("compte a rebours 3 au debut", Revive.countdown(3) == 3)
check("compte a rebours 2", Revive.countdown(1.6) == 2)
check("compte a rebours 1", Revive.countdown(0.2) == 1)
check("fin de la protection : plus de chiffre", Revive.countdown(0) == nil and Revive.countdown(nil) == nil)
local prev, mono = -1, true
for i = 30, 0, -1 do
	local f = Revive.speedFactor(i / 10)
	mono = mono and f >= prev
	prev = f
end
check("vitesse : remonte progressivement (monotone)", mono)
check("vitesse : repart lentement", Revive.speedFactor(3) == Revive.SPEED_START and Revive.SPEED_START <= 0.5)
check("vitesse : pleine a la fin de la protection", Revive.speedFactor(0) == 1 and Revive.speedFactor(nil) == 1)
check("pendant la protection, aucun animal ne tue", Rules.animalContact({ Protected = true }) == nil)

-- 3. Limites et boutons inchanges
check("limite de 3 revives par course", Revive.LIMIT_PER_RUN == 3)
check("une seconde chance en pieces par course", Revive.COIN_LIMIT_PER_RUN == 1)
check("deux revives enchaines : le 2e reste permis", Revive.canUse({ Revives = 2 }, 1))
check("au 3e utilise : plus de revive", not Revive.canUse({ Revives = 5 }, 3))
local catalog = fs.readFile("src/ReplicatedStorage/WildRush/ShopCatalog.lua")
check("bouton Robux : 45 R$ inchange", catalog:find("PriceHint = 45", 1, true) ~= nil)
check("panneau : recul affiche = 40 m", ReviveView.Rewind == Revive.BACK)

-- 4. Serveur (source) : point de reapparition, degagement et protection
do
	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	check("serveur : Revive.respawnZ", server:find("Revive.respawnZ(", 1, true) ~= nil)
	check("serveur : degagement des animaux et obstacles", server:find("Revive.inClearZone(", 1, true) ~= nil)
	check("serveur : protection de 3 s apres revive", server:find("Revive.PROTECT_SECONDS", 1, true) ~= nil)
	check("serveur : obstacles sans effet pendant la protection", server:find("if run.Protect then", 1, true) ~= nil)
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/ReviveUI.lua")
	check("client : compte a rebours de protection", client:find("Revive.countdown", 1, true) ~= nil)
end

print(string.format("reviveregles : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
