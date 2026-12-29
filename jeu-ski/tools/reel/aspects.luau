--!nocheck
-- Table JSON « modèle|pièce » → variante, couleur (règles du jeu : Shared/DecorMaterials), plus matériau → variante des pièces simples et du terrain.
local fs, serde = require("@lune/fs"), require("@lune/serde")
local D = require("../../src/ReplicatedStorage/Shared/DecorMaterials")
local L = require("../../src/ReplicatedStorage/Shared/DecorLoad")
local T = require("../../src/ReplicatedStorage/Config/Terrain")
local out = { pieces = {}, base = {} }
for name, raw in require("../emu/data/decor_reel") do
	for i, bit in string.split(raw, ";") do
		if i > 1 then
			local part = string.split(bit, ",")[1]
			local look = D.resolve(name, part)
			local r, g, b = L.parseColor(part)
			local c = look and look.color or { r, g, b }
			out.pieces[name .. "|" .. part] = { v = look and look.variant or "", c = c, t = look and look.transparency or 0, r = look and look.reflectance or 0 }
		end
	end
end
for k, v in T.Variants do
	out.base[k] = v
end
for k, v in T.PartVariants do
	out.base[k] = v
end
fs.writeFile(require("@lune/process").args[1] == "--" and require("@lune/process").args[2] or require("@lune/process").args[1], serde.encode("json", out))
