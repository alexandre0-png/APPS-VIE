-- HighlightBudget : borne les surbrillances (Highlight) affichees par un client a la limite Roblox de 31 (audit final E8).
-- Au-dela, Roblox en ignore sans erreur, peut-etre celle de la cible du LASSO (retour de jeu essentiel). Les montures
-- (VariantTint, SkinTint) et les boss (BossSkin) de TOUS les joueurs sont repliques a chaque client : on garde la cible du
-- lasso, puis les siennes, puis les plus proches des autres joueurs, dans la limite Cap. plan() est PUR (tests Lune) ;
-- start() (client) suit les Highlight par DescendantAdded (aucun parcours complet du monde) et applique le plan 2 fois par s.
-- NON VERIFIE en Studio : nombre reel de surbrillances rendues a 12 joueurs.
local HighlightBudget = {}

HighlightBudget.Cap = 31 -- limite Roblox
HighlightBudget.Reserve = 1 -- place gardee pour la cible du lasso (FlightFX), meme si elle n'existe pas encore
HighlightBudget.LassoName = "Highlight" -- nom du Highlight unique de FlightFX

-- entries : { { Lasso = bool, Own = bool, Dist = number } } ; retour : { [i] = true si active } (meme ordre).
-- Priorite : lasso, puis les siens, puis les autres par distance croissante ; au plus Cap au total, et au plus
-- Cap - Reserve hors lasso.
function HighlightBudget.plan(entries: { any }, cap: number?)
	local limit = cap or HighlightBudget.Cap
	local order = {}
	for i, e in ipairs(entries) do
		local d = (type(e.Dist) == "number" and e.Dist == e.Dist) and e.Dist or math.huge
		local tier = e.Lasso and 0 or (e.Own and 1 or 2)
		table.insert(order, { i = i, tier = tier, d = d })
	end
	table.sort(order, function(a, b)
		if a.tier ~= b.tier then
			return a.tier < b.tier
		end
		if a.d ~= b.d then
			return a.d < b.d
		end
		return a.i < b.i
	end)
	local out, used, others = {}, 0, 0
	for _, e in ipairs(order) do
		local ok
		if e.tier == 0 then
			ok = used < limit
		else
			ok = used < limit and others < limit - HighlightBudget.Reserve
		end
		out[e.i] = ok
		if ok then
			used += 1
			if e.tier ~= 0 then
				others += 1
			end
		end
	end
	return out
end

-- Client : suit les Highlight et applique le plan. Sans effet hors Roblox.
function HighlightBudget.start()
	local Players = game:GetService("Players")
	local player = Players.LocalPlayer
	local tracked = {}
	local function track(d)
		if d:IsA("Highlight") then
			tracked[d] = true
		end
	end
	for _, d in ipairs(workspace:GetDescendants()) do
		track(d)
	end
	workspace.DescendantAdded:Connect(track)
	local function ownerOf(h): string?
		local node = h.Parent
		while node and node ~= workspace do
			local parent = node.Parent
			if parent and parent.Name == "Tracks" then
				return node.Name
			end
			node = parent
		end
		return nil
	end
	task.spawn(function()
		while true do
			task.wait(0.5)
			pcall(function()
				local character = player and player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				local me = root and root.Position
				local list, entries = {}, {}
				for h in pairs(tracked) do
					if h.Parent == nil then
						tracked[h] = nil
					else
						local owner = ownerOf(h)
						local target = h.Adornee or h.Parent
						local dist = math.huge
						if me and target then
							local ok, pos = pcall(function()
								return target:IsA("Model") and target:GetPivot().Position or target.Position
							end)
							if ok and pos then
								dist = (pos - me).Magnitude
							end
						end
						table.insert(list, h)
						table.insert(entries, {
							Lasso = h.Name == HighlightBudget.LassoName,
							Own = owner == nil or owner == tostring(player and player.UserId),
							Dist = dist,
						})
					end
				end
				local plan = HighlightBudget.plan(entries)
				for i, h in ipairs(list) do
					if h.Enabled ~= plan[i] then
						h.Enabled = plan[i]
					end
				end
			end)
		end
	end)
end

return HighlightBudget
