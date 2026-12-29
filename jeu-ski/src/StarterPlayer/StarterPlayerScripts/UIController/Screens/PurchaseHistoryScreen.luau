-- Screens/PurchaseHistoryScreen : onglet « Historique » de la Boutique (lecture seule). Les achats Robux du joueur, du plus récent au
-- plus ancien (50 au plus) : nom du produit (Config/Products), date UTC « AAAA-MM-JJ », prix « R$ n » tel que renvoyé par le serveur
-- (jamais recalculé) ; « Prix de base » quand le montant payé n'est pas connu (passes : prix régionaux). Une clé inconnue donne un libellé générique. États : chargement, vide, erreur + Réessayer.
-- Retourne la fonction de nettoyage ; env : { toast(text, isError?) } (inutilisé : aucune action).
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Locale = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Locale"))
local Products = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Products"))
local HistoryModel = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("UI"):WaitForChild("HistoryModel"))
local Net = require(script.Parent.Parent.Net)
local W = require(script.Parent.Parent.Widgets)

local PurchaseHistoryScreen = {}

local LOAD_TIMEOUT = 8 -- secondes avant « Réessayer » si PurchaseHistory ne répond pas
local CACHE_TTL = 10 -- PurchaseHistory est limité côté serveur (3 appels / 10 s) : liste récente réutilisée

local cache: { list: { any }, at: number }? = nil

local function clear(parent: Instance)
	for _, child in parent:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

function PurchaseHistoryScreen.render(container: Instance, ctx, _env)
	local root = W.frame(container, { Size = UDim2.fromScale(1, 1), Name = "History" })
	local pad = ctx.px(10)
	local gap = ctx.px(6)
	W.padding(root, pad)
	W.list(root, true, gap)

	local hintH = ctx.px(34)
	W.label(ctx, root, { text = ctx.t("ui.history.hint.hint"), size = 15, sizeUDim = UDim2.new(1, 0, 0, hintH), order = 1, name = "Hint" })
	local listArea = W.frame(root, { Size = UDim2.new(1, 0, 1, -(hintH + gap + pad * 2)), LayoutOrder = 2, Name = "ListArea" })
	local list = W.scroll(listArea, { name = "Entries" })
	W.list(list, true, gap)
	local stateHost = W.frame(listArea, { Size = UDim2.fromScale(1, 1), Name = "StateHost", ZIndex = 5 })

	local alive = true
	local entries = if cache then cache.list else nil
	local status = if entries then "ready" else "loading"
	local requestId = 0
	local draw

	local function load()
		requestId += 1
		local mine = requestId
		status = "loading"
		draw()
		task.delay(LOAD_TIMEOUT, function()
			if alive and mine == requestId and status == "loading" then
				status = "error"
				draw()
			end
		end)
		task.spawn(function()
			local ok, raw = Net.invoke("PurchaseHistory")
			if not alive or mine ~= requestId then
				return
			end
			local normalized = if ok then HistoryModel.normalize(raw) else nil
			if normalized then
				entries = normalized
				cache = { list = normalized, at = os.clock() }
				status = "ready"
			else
				status = if entries then "ready" else "error" -- liste déjà connue : on la garde plutôt qu'un écran d'erreur
			end
			draw()
		end)
	end

	local function card(entry, index: number)
		local row = HistoryModel.row(entry, Products)
		local name = if row.nameKey and Locale.Strings[row.nameKey] then ctx.t(row.nameKey) else ctx.t("ui.history.unknown.label")
		local _, body = W.card(ctx, list, { sizeUDim = UDim2.new(1, 0, 0, ctx.size(64)), order = index, name = "Entry_" .. index })
		local estimated = row.priceKey == "ui.history.base_price.label"
		local priceW = ctx.px(if estimated then 170 else 110)
		W.label(ctx, body, {
			text = name,
			size = 20,
			title = true,
			dark = true,
			sizeUDim = UDim2.new(1, -(priceW + gap), 0.55, 0),
			name = "Name",
		})
		W.label(ctx, body, {
			text = row.date,
			size = 15,
			dark = true,
			sizeUDim = UDim2.new(1, -(priceW + gap), 0.45, 0),
			position = UDim2.fromScale(0, 0.55),
			name = "Date",
		})
		W.label(ctx, body, {
			text = ctx.t(row.priceKey, { n = ctx.number(row.robux) }),
			size = if estimated then 15 else 20,
			title = true,
			dark = true,
			alignX = Enum.TextXAlignment.Right,
			sizeUDim = UDim2.new(0, priceW, 1, 0),
			position = UDim2.new(1, -priceW, 0, 0),
			name = "Price",
		})
	end

	draw = function()
		if not alive then
			return
		end
		clear(stateHost)
		clear(list)
		if status ~= "ready" or not entries then
			list.Visible = false
			W.stateView(ctx, stateHost, {
				kind = if status == "error" then "error" else "loading",
				text = if status == "error" then ctx.t("ui.history.error.body") else ctx.t("ui.common.loading.body"),
				retryText = ctx.t("ui.common.retry.btn"),
				onRetry = load,
			})
			local retry = stateHost:FindFirstChild("Retry", true)
			if retry and retry:IsA("GuiButton") and ctx.profile.platform == "pad" then
				GuiService.SelectedObject = retry -- premier focus manette : « Réessayer »
			end
			return
		end
		if #entries == 0 then
			list.Visible = false
			W.stateView(ctx, stateHost, { kind = "empty", text = ctx.t("ui.history.empty.body") })
			return
		end
		list.Visible = true
		for i, entry in entries do
			card(entry, i)
		end
	end

	if cache and os.clock() - cache.at < CACHE_TTL then
		draw()
	else
		load()
	end
	return function()
		alive = false
		root:Destroy()
	end
end

return PurchaseHistoryScreen
