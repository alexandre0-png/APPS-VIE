-- Mise en page du HUD de glisse : aucun chevauchement entre éléments de Glisse, ni avec les zones d'Interface (bande des
-- indices, boutons Menu / Quitter sous Ski_TopRightInset), tout reste à l'écran. Tailles : 800×360 (mobile paysage),
-- 390×844 (mobile portrait), 1280×720, 1920×1080 ; tactile ou non, aide ou non, plusieurs insets.
local Config = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Layout = require("../src/ReplicatedStorage/Modules/Glisse/GlisseHudLayout")

local passed, failed = 0, 0
local function check(name: string, cond: boolean, detail: any?)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name .. (if detail ~= nil then " -> " .. tostring(detail) else ""))
	end
end
local function str(r)
	return string.format("(%d,%d %dx%d)", r.x, r.y, r.w, r.h)
end

for _, size in { { 800, 360 }, { 390, 844 }, { 712, 281 }, { 667, 317 }, { 844, 332 }, { 1280, 720 }, { 1920, 1080 } } do
	local w, h = size[1], size[2]
	for _, inset in { nil, 100, 124, 160 } do
		for _, touch in { false, true } do
			for _, help in { false, true } do
				if not (touch and help) and (touch or h >= 360) and (h >= 317 or (inset or 0) <= 124) then -- l'aide est masquée en tactile
					local L = Layout.compute(Config, w, h, inset, { touch = touch, help = help })
					local tag = string.format("%dx%d inset=%s tactile=%s aide=%s", w, h, tostring(inset), tostring(touch), tostring(help))
					local names = {}
					for name in L do
						table.insert(names, name)
					end
					table.sort(names)
					for i, a in names do
						check(tag .. " : " .. a .. " à l'écran", Layout.inside(L[a], w, h), str(L[a]))
						for j = i + 1, #names do
							local b = names[j]
							check(tag .. " : " .. a .. " / " .. b .. " disjoints", not Layout.overlaps(L[a], L[b]), str(L[a]) .. " " .. str(L[b]))
						end
						for k, z in Layout.reserved(Config, w, inset) do
							check(tag .. " : " .. a .. " hors zone d'Interface " .. k, not Layout.overlaps(L[a], z), str(L[a]) .. " " .. str(z))
						end
					end
					if touch then
						local b = L.panel.button
						check(tag .. " : boutons d'action ≥ 44 px au doigt", b.h >= 44 and b.w >= 44, b.w .. "x" .. b.h)
					end
					check(tag .. " : message sous y 150", L.toast.y >= 150, L.toast.y)
					check(tag .. " : zone de score utilisable", L.score.h >= 60 and L.score.w >= 160, str(L.score))
				end
			end
		end
	end
end
-- inset absurde (NaN, énorme) : borné, pas d'erreur
local L = Layout.compute(Config, 800, 360, 0 / 0, { touch = true })
check("inset NaN : valeur par défaut", L.panel.y >= 150)
local L2 = Layout.compute(Config, 800, 360, 1e6, { touch = true })
check("inset énorme : borné à mi-hauteur", L2.panel.y <= 360)

print(string.format("glisse_hud_layout : %d réussis, %d échecs", passed, failed))
if failed > 0 then
	error("tests en échec")
end
