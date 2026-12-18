-- Tests Lune : tailles minimales et chevauchements du HUD de sortie (HudLayout, ReviveView) sur les 5 ecrans de l'audit.
-- Cibles tactiles >= 44 px, textes >= 14 px partout et >= 16 px sur telephone, aucun chevauchement entre les elements
-- visibles en course (distance, total de pieces, gain, pause, message, PASSER). Calcul pur : le rendu reel n'est pas vu ici.
local process = require("@lune/process")
local HudLayout = require("../src/ReplicatedStorage/WildRush/HudLayout")
local ReviveView = require("../src/ReplicatedStorage/WildRush/ReviveView")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local SCREENS = {
	{ 390, 844, "iPhone 390x844", true },
	{ 430, 932, "iPhone Max 430x932", true },
	{ 820, 1180, "iPad 820x1180", true },
	{ 1366, 768, "PC 1366x768", false },
	{ 1920, 1080, "PC 1920x1080", false },
}

for _, sc in ipairs(SCREENS) do
	local w, h, name, phone = sc[1], sc[2], sc[3], sc[4]
	local insets = { top = 58, left = 0, right = 0, bottom = phone and 20 or 0 }
	local L = HudLayout.compute(w, h, insets)
	local skip = HudLayout.skip(L)
	-- course : elements visibles par defaut (+ PASSER pendant le tutoriel)
	local race = {
		Distance = L.Distance,
		CoinsTop = L.CoinsTop,
		CoinsGain = L.CoinsGain,
		Pause = L.Pause,
		Message = L.Message,
		Skip = skip,
	}
	local clash = nil
	for a, ra in pairs(race) do
		for b, rb in pairs(race) do
			if a < b and HudLayout.overlaps(ra, rb) then
				clash = a .. "/" .. b
			end
		end
	end
	check(name .. " : aucun chevauchement en course (" .. tostring(clash) .. ")", clash == nil)
	local inside = true
	for _, r in pairs(race) do
		inside = inside and r.x >= 0 and r.y >= 58 and r.right <= w and r.bottom <= h
	end
	check(name .. " : tout le HUD de course dans l'ecran, sous la barre Roblox", inside)
	check(name .. " : pause >= 44 px", L.Pause.w >= 44 and L.Pause.h >= 44)
	check(
		name .. " : PASSER >= 44 px de haut et sous le total de pieces",
		skip.h >= 44 and skip.y >= L.CoinsGain.bottom
	)
	check(name .. " : bouton PHOTO >= 44 px (s'il est rallume)", L.Photo.h >= 44 and L.Photo.w >= 44)
	local minText = phone and 16 or 14
	check(name .. " : textes du HUD >= " .. minText .. " px", L.SmallSize >= minText and L.DistanceSize >= 26)
	-- bateau
	local H = HudLayout.hub(w, h, insets, { touch = false })
	local hubRects = {
		Coins = H.Coins,
		SavePill = H.SavePill,
		MountPicker = H.MountPicker,
		Play = H.Play,
		BossLine = H.BossLine,
	}
	if H.Message.h > 0 then
		hubRects.Message = H.Message
	end
	for id, r in pairs(H.Buttons) do
		hubRects["Btn" .. id] = r
		check(name .. " : bouton du bateau " .. id .. " >= 44 px", r.w >= 44 and r.h >= 44)
	end
	local hubClash = nil
	for a, ra in pairs(hubRects) do
		for b, rb in pairs(hubRects) do
			if a < b and HudLayout.overlaps(ra, rb) then
				hubClash = a .. "/" .. b
			end
		end
	end
	check(name .. " : bateau sans chevauchement (" .. tostring(hubClash) .. ")", hubClash == nil)
	check(name .. " : JOUER et monture >= 44 px", H.Play.h >= 44 and H.MountPicker.h >= 44)
	check(name .. " : message du bateau lisible (>= 28 px de haut)", H.Message.h >= 28)
	-- « Continuer ? »
	local v = ReviveView.layout(w, h)
	check(
		name .. " : Continuer ? dans l'ecran, boutons >= 48 px",
		v.Panel.w <= w and v.Panel.h <= h and v.ButtonH >= 48
	)
end

-- formats uniques : distance « 447 m » (espace insecable), jamais negative
check("distance : format unique « 447 m »", HudLayout.distanceText(447) == "447\u{00A0}m")
check(
	"distance : NaN / negatif -> 0 m",
	HudLayout.distanceText(0 / 0) == "0\u{00A0}m" and HudLayout.distanceText(-5) == "0\u{00A0}m"
)
check(
	"libelles du bateau sans emoji",
	(function()
		for _, def in ipairs(HudLayout.HubButtons) do
			if def.Icon ~= nil or def.Label:find("[\240-\244]") then
				return false
			end
		end
		return true
	end)()
)

print(string.format("hudsizes : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
