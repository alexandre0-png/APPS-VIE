-- Tests du module pur Shared/UI/SlotIconModel : tous les emplacements de Config/Items.Slots ont une icône existante dans
-- Config/SlotIcons.Images, variantes ski/board, entrées inconnues sans erreur, rangée d'icônes des tenues (4 au plus + reste).
local H = require("./lib/harness")
local Items = require("../src/ReplicatedStorage/Config/Items")
local SlotIcons = require("../src/ReplicatedStorage/Config/SlotIcons")
local SlotIconModel = require("../src/ReplicatedStorage/Shared/UI/SlotIconModel")

H.test("tous les emplacements de Items.Slots ont une icône, et elle existe dans SlotIcons.Images", function()
	for slot in Items.Slots do
		local id = SlotIconModel.slotIconId(slot)
		H.ok(id ~= nil, "icône manquante pour l'emplacement " .. slot)
		H.ok(id ~= nil and SlotIcons.Images[id] ~= nil, "id absent de SlotIcons.Images : " .. tostring(id))
	end
end)

H.test("toute icône de SlotIcons.Images correspond à un emplacement (pas d'icône orpheline)", function()
	for id in SlotIcons.Images do
		H.ok(Items.Slots[id] ~= nil, "icône sans emplacement : " .. id)
	end
end)

H.test("chaque objet du catalogue a une icône via son emplacement", function()
	for _, item in Items.List do
		local id = SlotIconModel.slotIconId(item.slot, item.id)
		H.ok(id ~= nil and SlotIcons.Images[id] ~= nil, "objet sans icône : " .. item.id)
	end
end)

H.test("variantes ski / board : ids génériques résolus par discipline ou préfixe d'objet", function()
	H.eq(SlotIconModel.slotIconId("bindings", nil, "ski"), "bindings_ski")
	H.eq(SlotIconModel.slotIconId("bindings", nil, "snowboard"), "bindings_board")
	H.eq(SlotIconModel.slotIconId("boots", nil, "ski"), "boots_ski")
	H.eq(SlotIconModel.slotIconId("boots", "bootboard_moss", nil), "boots_board")
	H.eq(SlotIconModel.slotIconId("bindings", "bindski_clasp", nil), "bindings_ski")
	H.eq(SlotIconModel.slotIconId("bindings_board", nil, "ski"), "bindings_board") -- l'id précis prime
	H.eq(SlotIconModel.slotIconId("boots", nil, nil), nil) -- ambigu : repli sur le nom
end)

H.test("entrées inconnues ou hostiles : nil, jamais d'erreur", function()
	for _, v in { "", "inconnu", "__index", "bindings_x" } do
		H.eq(SlotIconModel.slotIconId(v), nil)
	end
	H.eq(SlotIconModel.slotIconId(nil), nil)
	H.eq(SlotIconModel.slotIconId(12), nil)
	H.eq(SlotIconModel.slotIconId({}, {}, {}), nil)
	H.eq(SlotIconModel.slotIconId("boots", 5, 7), nil)
end)

H.test("rowIcons : 4 icônes au plus, reste compté, objets retirés ignorés", function()
	local ids = {}
	for _, item in Items.List do
		if #ids < 7 then
			table.insert(ids, item.id)
		end
	end
	local entries = {}
	for _, id in ids do
		table.insert(entries, { itemId = id })
	end
	local r = SlotIconModel.rowIcons(entries, Items, #entries)
	H.eq(#r.icons, 4)
	H.eq(r.more, 3)
	local r2 = SlotIconModel.rowIcons({ { itemId = "retire" }, { itemId = ids[1] } }, Items, 2)
	H.eq(#r2.icons, 1)
	H.eq(r2.more, 1)
	local r3 = SlotIconModel.rowIcons(nil, Items, nil)
	H.eq(#r3.icons, 0)
	H.eq(r3.more, 0)
	local r4 = SlotIconModel.rowIcons({ 5, "x", { itemId = 3 } }, Items, nil)
	H.eq(#r4.icons, 0)
	H.eq(r4.more, 3)
end)

H.finish("ui_slot_icons")
