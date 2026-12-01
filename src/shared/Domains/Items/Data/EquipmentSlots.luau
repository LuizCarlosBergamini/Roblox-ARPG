--!strict
-- Slots de equipamento (dados), em ordem de exibição. UI e stats iteram esta lista (§3: slots
-- novos — offhand, cinto, amuleto, anéis — entram só aqui).
local ItemTypes = require(script.Parent.Parent.ItemTypes)

local EquipmentSlots: { ItemTypes.EquipmentSlotDef } = {
	{ id = "Weapon", displayNameKey = "item.slot.Weapon", iconKey = "Weapon" },
	{ id = "Helmet", displayNameKey = "item.slot.Helmet", iconKey = "Helmet" },
	{ id = "Chest", displayNameKey = "item.slot.Chest", iconKey = "Chest" },
	{ id = "Gloves", displayNameKey = "item.slot.Gloves", iconKey = "Gloves" },
	{ id = "Boots", displayNameKey = "item.slot.Boots", iconKey = "Boots" },
}

for _, def in EquipmentSlots do
	table.freeze(def)
end

return table.freeze(EquipmentSlots)
