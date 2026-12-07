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

MissionsModel.TABS = {
	{ Id = "missions", Label = "Missions" },
	{ Id = "challenges", Label = "Défis quotidiens" },
}

local STATUS_BUTTON = { claimable = "RÉCLAMER", claimed = "FAIT", active = "EN COURS" }

-- « 100 pièces », « 250 pièces + 1 gemme » ; mult > 1 (Mule) : pieces doublees, plafonnees comme le serveur.
function MissionsModel.rewardText(reward, mult)
	local coins = (reward and reward.coins) or 0
	if mult and mult > 1 then
		coins = math.min(math.floor(coins * mult), MissionBoard.MAX_CLAIM_COINS)
	end
	local text = string.format("%d pièces", coins)
	local gems = (reward and reward.gems) or 0
	if gems > 0 then
		text ..= string.format(" + %d gemme%s", gems, gems > 1 and "s" or "")
	end
	return text
end

-- Lignes d'un onglet : { id, label, progressText, fraction, rewardText, status, buttonText, canClaim }.
function MissionsModel.rows(progress, tabId)
	local out = {}
	if type(progress) ~= "table" then
		return out
	end
	local source = tabId == "challenges" and progress.Challenges or progress.Missions
	local mult = progress.Board and progress.Board.Mult or 1
	for _, m in ipairs(source or {}) do
		local target = math.max(1, m.target or 1)
		table.insert(out, {
			id = m.id,
			label = m.label,
			progressText = string.format("%d/%d", math.min(m.progress or 0, target), target),
			fraction = math.clamp((m.progress or 0) / target, 0, 1),
			rewardText = MissionsModel.rewardText(m.reward, mult),
			status = m.status,
			buttonText = STATUS_BUTTON[m.status] or "",
			canClaim = m.status == "claimable",
		})
	end
	return out
end

-- Compte a rebours des nouvelles missions : `elapsed` = secondes ecoulees depuis la reception de la vue (horloge locale
-- de DUREE seulement, jamais de date). Renvoie nil quand il n'y a rien a attendre.
function MissionsModel.countdown(board, elapsed)
	if type(board) ~= "table" or board.MuleActive then
		return nil
	end
	local left = (board.RefreshIn or 0) - (elapsed or 0)
	if left <= 0 then
		return nil
	end
	return "Compte à rebours des nouvelles missions " .. MissionBoard.formatDuration(left), left
end

-- Compte a rebours des defis (renouvellement a minuit UTC).
function MissionsModel.dayCountdown(board, elapsed)
	local left = ((board and board.DayLeft) or 0) - (elapsed or 0)
	return "Nouveaux défis dans " .. MissionBoard.formatDuration(math.max(0, left))
end

local function priceText(product)
	return product.PriceHint and (tostring(product.PriceHint) .. " R$") or "—"
end

-- Bandeau « Mule de mission » : { Title, Subtitle, Badge, PriceText, ButtonText, CanBuy, ProductKey }.
function MissionsModel.muleBanner(board)
	local product = ShopCatalog.byKey("MissionMule")
	local active = board and board.MuleActive == true
	local out = {
		Title = "Mule de mission",
		Subtitle = "Missions illimitées. Complétions aléatoires x" .. MissionBoard.MULE_MULT,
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
