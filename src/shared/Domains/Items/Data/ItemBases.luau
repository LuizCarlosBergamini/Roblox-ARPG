--!strict
-- Bases de item (dados): 2 por slot, cada uma com 1 implicit fixo. Valores provisórios do MVP.
-- `levelReq` é o requisito para equipar (o único) e o nível de item mínimo para dropar.
-- Os `displayKey` dos implicits reaproveitam as strings dos affixes do mesmo stat/tipo.
local ItemTypes = require(script.Parent.Parent.ItemTypes)

local ItemBases: { [string]: ItemTypes.ItemBaseDef } = {
	ShortBlade = {
		id = "ShortBlade",
		slot = "Weapon",
		displayNameKey = "item.base.ShortBlade",
		levelReq = 1,
		implicits = { { stat = "Damage", kind = "Flat", value = 3, displayKey = "affix.AddedDamage" } },
	},
	FocusStaff = {
		id = "FocusStaff",
		slot = "Weapon",
		displayNameKey = "item.base.FocusStaff",
		levelReq = 3,
		implicits = { { stat = "MaxEnergy", kind = "Flat", value = 15, displayKey = "affix.MaxEnergy" } },
	},

	Bandana = {
		id = "Bandana",
		slot = "Helmet",
		displayNameKey = "item.base.Bandana",
		levelReq = 1,
		implicits = { { stat = "MaxHealth", kind = "Flat", value = 10, displayKey = "affix.MaxHealth" } },
	},
	PlateHelm = {
		id = "PlateHelm",
		slot = "Helmet",
		displayNameKey = "item.base.PlateHelm",
		levelReq = 3,
		implicits = { { stat = "Armor", kind = "Flat", value = 10, displayKey = "affix.Armor" } },
	},

	Tunic = {
		id = "Tunic",
		slot = "Chest",
		displayNameKey = "item.base.Tunic",
		levelReq = 1,
		implicits = { { stat = "MaxHealth", kind = "Flat", value = 15, displayKey = "affix.MaxHealth" } },
	},
	Cuirass = {
		id = "Cuirass",
		slot = "Chest",
		displayNameKey = "item.base.Cuirass",
		levelReq = 3,
		implicits = { { stat = "Armor", kind = "Flat", value = 20, displayKey = "affix.Armor" } },
	},

	HandWraps = {
		id = "HandWraps",
		slot = "Gloves",
		displayNameKey = "item.base.HandWraps",
		levelReq = 1,
		implicits = { { stat = "AttackSpeed", kind = "Increased", value = 0.05, displayKey = "affix.AttackSpeed" } },
	},
	Gauntlets = {
		id = "Gauntlets",
		slot = "Gloves",
		displayNameKey = "item.base.Gauntlets",
		levelReq = 3,
		implicits = { { stat = "Armor", kind = "Flat", value = 8, displayKey = "affix.Armor" } },
	},

	Sandals = {
		id = "Sandals",
		slot = "Boots",
		displayNameKey = "item.base.Sandals",
		levelReq = 1,
		implicits = { { stat = "MoveSpeed", kind = "Increased", value = 0.05, displayKey = "affix.MoveSpeed" } },
	},
	IronBoots = {
		id = "IronBoots",
		slot = "Boots",
		displayNameKey = "item.base.IronBoots",
		levelReq = 3,
		implicits = { { stat = "Armor", kind = "Flat", value = 8, displayKey = "affix.Armor" } },
	},
}

for _, def in ItemBases do
	for _, implicit in def.implicits do
		table.freeze(implicit)
	end
	table.freeze(def.implicits)
	table.freeze(def)
end

return table.freeze(ItemBases)
