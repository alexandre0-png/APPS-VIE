-- MissionsModel : logique PURE de l'ecran Missions (bloc-notes), testable sous Lune. Aucun service Roblox.
-- Le client ne decide de rien : il met en forme la vue du serveur (Progress.view : Missions, Challenges, Board).
local MissionBoard
local ShopCatalog
if script and script.Parent then
	-- Roblox : modules partages dans ReplicatedStorage.WildRush
	local rs = game:GetService("ReplicatedStorage"):WaitForChild("WildRush")
	MissionBoard = require(rs:WaitForChild("MissionBoard"))
	ShopCatalog = require(rs:WaitForChild("ShopCatalog"))
else
	MissionBoard = require("../../ReplicatedStorage/WildRush/MissionBoard")
	ShopCatalog = require("../../ReplicatedStorage/WildRush/ShopCatalog")
end

local MissionsModel = {}

-- Lot 7 : quotidiennes (3 + bonus), hebdomadaires (5 + bonus) et succes (reclames une seule fois). Le client n'affiche
-- que ce que le serveur envoie (Progress.view : Daily, Weekly, Bonuses, Missions).
MissionsModel.TABS = {
	{ Id = "daily", Label = "Quotidiennes" },
	{ Id = "weekly", Label = "Hebdomadaires" },
	{ Id = "missions", Label = "Succès" },
}

local STATUS_BUTTON = { claimable = "RÉCLAMER", claimed = "FAIT", active = "EN COURS" }

-- « 100 pièces » ; les anciennes gemmes sont converties en pièces (D5 : 1 gemme = 100 pièces) ; mult > 1 (Mule) : pieces doublees, plafonnees comme le serveur.
function MissionsModel.rewardText(reward, mult)
	local coins = (reward and reward.coins) or 0
	if mult and mult > 1 then
		coins = math.min(math.floor(coins * mult), MissionBoard.MAX_CLAIM_COINS)
	end
	local gems = (reward and reward.gems) or 0
	if gems > 0 then
		coins += math.floor(gems) * 100
	end
	return string.format("%d pièces", coins)
end

-- Pieces d'une recompense (meme calcul que rewardText) : nombre seul.
function MissionsModel.rewardCoins(reward, mult)
	local coins = (reward and reward.coins) or 0
	if mult and mult > 1 then
		coins = math.min(math.floor(coins * mult), MissionBoard.MAX_CLAIM_COINS)
	end
	local gems = (reward and reward.gems) or 0
	if gems > 0 then
		coins += math.floor(gems) * 100
	end
	return coins
end

-- Lignes d'un onglet : { id, label, progressText, fraction, have, target, rewardText, rewardCoins, status, buttonText,
-- canClaim, stars }.
function MissionsModel.rows(progress, tabId)
	local out = {}
	if type(progress) ~= "table" then
		return out
	end
	local source = progress.Missions
	local bonuses = progress.Bonuses or {}
	local function bonusOf(id)
		for _, b in ipairs(bonuses) do
			if b.id == id then
				return b
			end
		end
		return nil
	end
	if tabId == "daily" then
		source = { table.unpack(progress.Daily or {}) }
		table.insert(source, bonusOf("bonus_day"))
	elseif tabId == "weekly" then
		source = { table.unpack(progress.Weekly or {}) }
		table.insert(source, bonusOf("bonus_week4"))
		table.insert(source, bonusOf("bonus_week5"))
	end
	-- la Mule double les pieces des quotidiennes / hebdomadaires seulement (pas les succes ni les bonus)
	local mult = (tabId == "daily" or tabId == "weekly") and progress.Board and progress.Board.Mult or 1
	for _, m in ipairs(source or {}) do
		local rowMult = m.kind == "bonus" and 1 or mult
		local target = math.max(1, m.target or 1)
		table.insert(out, {
			id = m.id,
			label = m.label,
			progressText = string.format("%d/%d", math.min(m.progress or 0, target), target),
			fraction = math.clamp((m.progress or 0) / target, 0, 1),
			have = math.clamp(math.floor(m.progress or 0), 0, target),
			target = target,
			rewardText = MissionsModel.rewardText(m.reward, rowMult),
			rewardCoins = MissionsModel.rewardCoins(m.reward, rowMult),
			status = m.status,
			buttonText = STATUS_BUTTON[m.status] or "",
			canClaim = m.status == "claimable",
			stars = m.stars, -- difficulte d'une quotidienne (1 a 3, v98 S4) ; nil ailleurs
		})
	end
	return out
end

-- Compte a rebours : `elapsed` = secondes ecoulees depuis la reception de la vue (horloge locale de DUREE seulement, jamais
-- de date). Quotidiennes : minuit UTC ; hebdomadaires : lundi 00:00 UTC. Succes : rien a attendre (nil).
-- Renvoie (texte, secondes restantes) ; secondes <= 0 : la vue est a redemander au serveur.
function MissionsModel.countdown(board, elapsed, tabId)
	if type(board) ~= "table" or (tabId ~= "daily" and tabId ~= "weekly") then
		return nil
	end
	local base = tabId == "weekly" and board.WeekLeft or board.DayLeft
	local left = (base or 0) - (elapsed or 0)
	local label = tabId == "weekly" and "Nouvelles hebdomadaires dans " or "Nouvelles quotidiennes dans "
	return label .. MissionBoard.formatDuration(math.max(0, left)), left
end

local function priceText(product)
	return product.PriceHint and (tostring(product.PriceHint) .. "\u{00A0}R$") or "—"
end

-- Bandeau « Mule de mission » : { Title, Subtitle, Badge, PriceText, ButtonText, CanBuy, ProductKey }.
function MissionsModel.muleBanner(board)
	local product = ShopCatalog.byKey("MissionMule")
	local active = board and board.MuleActive == true
	local out = {
		Title = "Mule de mission",
		Subtitle = "Pièces des missions ×" .. MissionBoard.MULE_MULT,
		Badge = "x" .. MissionBoard.MULE_MULT,
		PriceText = product and priceText(product) or "—",
		ButtonText = "BIENTÔT",
		CanBuy = false,
		ProductKey = "MissionMule",
		Active = active,
	}
	if active then
		out.Subtitle = board.MuleForever and "Mule active : permanente"
			or ("Mule active : encore " .. MissionBoard.formatDuration(board.MuleLeft))
	end
	if product and product.Id ~= nil and ShopCatalog.ForSale and not (active and board.MuleForever) then
		out.ButtonText = active and "PROLONGER" or "ACHETER"
		out.CanBuy = true
	elseif active and board.MuleForever then
		out.ButtonText = "ACTIVE"
	end
	return out
end

-- Offre Pack Premier Rodeo (nil si le joueur n'y a plus droit : deja achete ou fenetre de 7 jours ecoulee).
function MissionsModel.firstRodeoOffer(board, elapsed)
	local product = ShopCatalog.byKey("FirstRodeoPack")
	local pack = product and board and board.Packs and board.Packs.FirstRodeoPack
	if not product or not pack or not pack.Eligible then
		return nil
	end
	local left = math.max(0, (pack.Left or 0) - (elapsed or 0))
	if left <= 0 then
		return nil
	end
	local days = product.Grant.MuleDays or 0
	local canBuy = product.Id ~= nil and ShopCatalog.ForSale
	return {
		Title = product.Name,
		Subtitle = string.format(
			"Mule %d jours + %d pièces · offre %s",
			days,
			product.Grant.Coins or 0,
			MissionBoard.formatDuration(left)
		),
		PriceText = priceText(product),
		ButtonText = canBuy and "ACHETER" or "BIENTÔT",
		CanBuy = canBuy,
		ProductKey = product.Key,
	}
end

return MissionsModel
