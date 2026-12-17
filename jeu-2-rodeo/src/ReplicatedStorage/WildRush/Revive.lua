-- Revive : regles pures de la resurrection. Un credit = un reçu confirme (jamais accorde par le client).
-- Limite par exploration (cahier de monetisation : le revive ne contourne pas la difficulte). Un credit = un recu Robux ; un credit consomme n'est jamais rendu.
-- Lot 8 (D4 validee) : en plus du revive Robux (45 R$), UNE seconde chance en PIECES par course, au cout eleve selon l'ile.
-- Elle compte dans la meme limite de 3 revives par course (credits Robux + seconde chance en pieces).
local Revive = {}

Revive.LIMIT_PER_RUN = 3
Revive.COIN_LIMIT_PER_RUN = 1

-- REAPPARITION (regle R30, refonte A) : au moins BACK m derriere ce qui a tue (obstacle, animal, point de chute), avec
-- CLEAR_RADIUS m degages autour (obstacles caches, animaux sauvages ecartes), puis PROTECT_SECONDS s d'invincibilite
-- totale (compte a rebours 3 2 1) pendant lesquelles la vitesse remonte de SPEED_START x la vitesse cible a 1.
Revive.BACK = 40
Revive.CLEAR_RADIUS = 60
Revive.PROTECT_SECONDS = 3
Revive.SPEED_START = 0.35
-- FIN DE PROTECTION (IMPL-REVIVE) : a grande vitesse (> 500 m), le cavalier parcourt 75 a 210 studs pendant les 3 s de
-- protection, bien au-dela des CLEAR_RADIUS m degages ; ce qu'il traverse s'efface, mais un obstacle (ou un animal) colle
-- devant lui A L'INSTANT ou la protection finit tuait a l'image suivante, sans aucun temps de reaction (« il reapparait
-- et meurt tout de suite »). A la fin de la protection, seul ce qui serait touche dans EXIT_SECONDS s dans SON couloir
-- est ecarte (jamais le reste de la piste : la course reste difficile).
Revive.EXIT_SECONDS = 0.6
-- ACHAT ROBUX PENDANT L'OFFRE (IMPL-REVIVE) : la fenetre d'achat Roblox (confirmation, mot de passe) prend souvent plus
-- que les 10 s de l'offre ; l'offre expirait pendant l'achat (course finie, credit range pour plus tard : « le revive ne
-- marche pas »). Le clic sur REPRENDRE prolonge l'offre de PROMPT_SECONDS s (une fois) ; une fenetre fermee sans achat
-- ramene l'offre a PROMPT_CANCEL_SECONDS s au plus.
Revive.PROMPT_SECONDS = 30
Revive.PROMPT_CANCEL_SECONDS = 5

local function finite(v: any): boolean
	return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

-- Z de reapparition (repere piste : le joueur court vers -Z ; derriere = Z plus grand). Jamais devant la ligne de depart.
function Revive.respawnZ(deathZ: number, killerZ: number?): number
	local z = finite(deathZ) and deathZ or 0
	if finite(killerZ) then
		z = math.max(z, killerZ :: number)
	end
	return math.min(0, z + Revive.BACK)
end

-- Objet (obstacle ou animal) dans la zone degagee autour du point de reapparition ?
function Revive.inClearZone(objZ: number, respawnZ: number): boolean
	return finite(objZ) and finite(respawnZ) and math.abs(objZ - respawnZ) < Revive.CLEAR_RADIUS
end

-- Fin de protection : l'objet en Z objZ est-il dans la fenetre de sortie (juste devant le cavalier en playerZ, a la
-- vitesse speed) ? Le controle de couloir (contact lateral) est fait par l'appelant.
function Revive.inExitWindow(objZ: number, playerZ: number, speed: number?): boolean
	if not (finite(objZ) and finite(playerZ)) then
		return false
	end
	local ahead = math.max(finite(speed) and (speed :: number) or 0, 0) * Revive.EXIT_SECONDS
	return objZ <= playerZ + 2 and objZ >= playerZ - ahead - 2
end

-- Chiffre du compte a rebours (3, 2, 1) pour le temps de protection restant ; nil = protection finie.
function Revive.countdown(left: number?): number?
	if not finite(left) or (left :: number) <= 0 then
		return nil
	end
	return math.clamp(math.ceil(left :: number), 1, Revive.PROTECT_SECONDS)
end

-- Facteur de vitesse pendant la protection : SPEED_START au debut, 1 a la fin (lissage), 1 hors protection.
function Revive.speedFactor(left: number?): number
	if not finite(left) or (left :: number) <= 0 then
		return 1
	end
	local u = 1 - math.clamp((left :: number) / Revive.PROTECT_SECONDS, 0, 1)
	local s = u * u * (3 - 2 * u)
	return Revive.SPEED_START + (1 - Revive.SPEED_START) * s
end

-- Cout en pieces de la seconde chance, par ile (zones de course, ids courants et ids cibles : meme rang que Economy.IslandMult).
-- Valeurs recalibrees avec tools/economy_sim.py --section secondchance : 6 a 11 courses du joueur du chemin principal,
-- 100 a 150 minutes de revenu du zoo. Zone inconnue = cout de la Savane.
Revive.COIN_COSTS = {
	Savanna = 1000,
	Jungle = 3000,
	Desert = 6000,
	Glacier = 6000,
	PurpleCanyon = 12000,
	Polar = 12000,
	Snow = 20000,
	Olympus = 20000,
	GreatWall = 20000,
}
Revive.COIN_COST_DEFAULT = 1000

function Revive.coinCost(zone: any): number
	return Revive.COIN_COSTS[zone] or Revive.COIN_COST_DEFAULT
end

-- Peut-on ressusciter dans cette exploration ? data.Revives = credits confirmes disponibles, usedThisRun = deja utilises.
function Revive.canUse(data, usedThisRun: number): boolean
	return (data.Revives or 0) > 0 and (usedThisRun or 0) < Revive.LIMIT_PER_RUN
end

-- Consomme un credit. Renvoie true si consomme.
function Revive.consume(data, usedThisRun: number): boolean
	if not Revive.canUse(data, usedThisRun) then
		return false
	end
	data.Revives = (data.Revives or 0) - 1
	return true
end

-- Achat Robux de revive confirme (au moment du recu, ou a sa reprise apres un gel du verrou de session) : que faire ?
-- Le credit (data.Revives + 1) est DEJA ecrit par Purchases.apply. offerOpen = une offre de seconde chance est en cours et
-- encore valable. Renvoie "revive" (reapparition immediate : l'appelant consomme le credit via reviveRun) ou "stored" (le
-- credit reste stocke dans data.Revives, utilisable plus tard : rien n'est perdu, rien n'est credite deux fois).
function Revive.settlePaid(data, offerOpen: boolean, usedThisRun: number): string
	if offerOpen and Revive.canUse(data, usedThisRun) then
		return "revive"
	end
	return "stored"
end

-- Seconde chance en pieces : controle seul (ne modifie rien). Renvoie (true, cout) ou (false, raison) avec raison dans
-- "limite_course" (3 revives deja utilises), "deja_utilisee" (la seconde chance en pieces de cette course l'est deja),
-- "solde_insuffisant".
function Revive.canBuyWithCoins(data, usedThisRun: number, coinUsedThisRun: number, zone: any): (boolean, any)
	if (usedThisRun or 0) >= Revive.LIMIT_PER_RUN then
		return false, "limite_course"
	end
	if (coinUsedThisRun or 0) >= Revive.COIN_LIMIT_PER_RUN then
		return false, "deja_utilisee"
	end
	local cost = Revive.coinCost(zone)
	if (tonumber(data.Coins) or 0) < cost then
		return false, "solde_insuffisant"
	end
	return true, cost
end

-- Raison pour laquelle la seconde chance en pieces n'est PAS achetable (nil = achetable) : affichee sur le bouton grise
-- avant tout clic (ReviveView), pour ne jamais laisser croire qu'un bouton « ne marche pas ».
function Revive.coinRefusal(data, usedThisRun: number, coinUsedThisRun: number, zone: any): string?
	if type(data) ~= "table" then
		return "profil_absent"
	end
	local ok, reason = Revive.canBuyWithCoins(data, usedThisRun, coinUsedThisRun, zone)
	if ok then
		return nil
	end
	return reason
end

-- Debit de la seconde chance : controle ET debit en un seul pas (rien n'est debite en cas de refus). Le DEBIT passe par
-- data.Coins, donc par le delta de SaveMerge (Coins depensables) : aucune ecriture absolue. L'appelant marque ensuite la
-- course (ReviveUsed + 1, CoinReviveUsed + 1) dans le meme pas, sans attente entre le debit et la reapparition.
function Revive.buyWithCoins(data, usedThisRun: number, coinUsedThisRun: number, zone: any): (boolean, any)
	local ok, costOrReason = Revive.canBuyWithCoins(data, usedThisRun, coinUsedThisRun, zone)
	if not ok then
		return false, costOrReason
	end
	data.Coins = (data.Coins or 0) - costOrReason
	return true, costOrReason
end

-- Debit PUIS reapparition : si la reapparition (reviveFn) leve une erreur, le debit est rembourse par le delta inverse
-- (data.Coins + cout, jamais une valeur absolue). Retourne ok, cout|raison. Aucune erreur ne remonte a l'appelant.
function Revive.buyAndRevive(
	data,
	usedThisRun: number,
	coinUsedThisRun: number,
	zone: any,
	reviveFn: () -> ()
): (boolean, any)
	local ok, cost = Revive.buyWithCoins(data, usedThisRun, coinUsedThisRun, zone)
	if not ok then
		return false, cost
	end
	local revived = pcall(reviveFn)
	if not revived then
		data.Coins = (data.Coins or 0) + cost -- remboursement : delta inverse du debit
		return false, "error"
	end
	return true, cost
end

return Revive
