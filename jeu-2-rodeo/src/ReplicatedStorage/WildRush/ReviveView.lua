-- ReviveView : modele PUR de l'ecran « Continuer ? » (panneau violet, compte a rebours en grand chiffre, deux boutons,
-- croix pour refuser). Il ne decide de rien : il met en forme le message serveur « ReviveOffer »
-- { ProductId, Price, CoinCost, CoinAvailable, Seconds, Max, Left }. Le serveur controle et debite seul.
local ReviveView = {}

ReviveView.Title = "Continuer ?"
ReviveView.Rewind = 40 -- metres de retour en arriere affiches (= Revive.BACK, regle R30 ; informatif)

-- Legende du bouton pieces quand la seconde chance n'est pas achetable (raison CoinReason du serveur, Revive.coinRefusal) :
-- le joueur sait AVANT de cliquer pourquoi le bouton est grise (retour v116 « le revive ne marche pas »).
ReviveView.CoinCaptions = {
	solde_insuffisant = "PAS ASSEZ",
	deja_utilisee = "1 PAR COURSE",
	limite_course = "LIMITE ATTEINTE",
	profil_absent = "INDISPONIBLE",
}
ReviveView.CoinCaption = "SECONDE CHANCE"
ReviveView.BuyingSub = "Achat en cours…" -- fenetre d'achat Roblox ouverte (offre prolongee par le serveur)

local function num(v: any, fallback: number): number
	if type(v) ~= "number" or v ~= v then
		return fallback
	end
	return v
end

function ReviveView.remaining(deadline: number, now: number): number
	return math.max(0, math.ceil(num(deadline, 0) - num(now, 0) - 1e-6)) -- epsilon : 7,0000000001 s affiche 7, pas 8
end

-- info = ReviveOffer ; left = secondes restantes (entier). Retourne le contenu de chaque element.
function ReviveView.model(info: any, left: number)
	info = type(info) == "table" and info or {}
	local count = math.max(0, math.floor(num(left, num(info.Seconds, 10))))
	local max = math.max(1, math.floor(num(info.Max, 3)))
	local used = math.clamp(max - math.floor(num(info.Left, 1)) + 1, 1, max)
	local price = num(info.Price, 0)
	local cost = info.CoinCost
	return {
		Title = ReviveView.Title,
		Count = count,
		CountText = tostring(count),
		Urgent = count <= 3,
		Sub = string.format("Reprise %d\u{00A0}m en arrière (%d/%d)", ReviveView.Rewind, used, max),
		Buy = {
			Visible = info.ProductId ~= nil,
			Caption = "REPRENDRE",
			Text = price > 0 and string.format("%d\u{00A0}R$", math.floor(price)) or "REPRENDRE",
		},
		Coins = {
			Visible = type(cost) == "number",
			Caption = (info.CoinAvailable ~= true and ReviveView.CoinCaptions[info.CoinReason])
				or ReviveView.CoinCaption,
			Reason = info.CoinAvailable ~= true and info.CoinReason or nil,
			Text = type(cost) == "number" and tostring(math.floor(cost)) or "",
			Enabled = info.CoinAvailable == true,
		},
	}
end

-- Taille du panneau en pixels : presque toute la largeur en portrait, bornee sur grand ecran ; boutons >= 48 px.
function ReviveView.layout(viewW: number, viewH: number)
	local vw, vh = num(viewW, 800), num(viewH, 600)
	local w = math.clamp(math.floor(vw * 0.94), 280, 460)
	local h = math.clamp(math.floor(w * 0.66), 200, 320)
	h = math.min(h, math.max(math.floor(vh * 0.6), 200))
	return {
		Panel = { w = w, h = h },
		ButtonH = math.max(48, math.floor(h * 0.3)),
		CountSize = math.max(40, math.floor(h * 0.26)),
		TitleSize = math.max(22, math.floor(h * 0.14)),
	}
end

return ReviveView
