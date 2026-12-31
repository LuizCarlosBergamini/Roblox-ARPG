--!strict
-- Affixes (dados). Valores provisórios do MVP; balancear aqui.
-- Cada affix vira um Modifier (§9.6) com o seu `stat`/`kind`; valores Increased e as
-- porcentagens Flat (crítico, resistência, roubo de vida) são frações (0.1 = 10%).
-- Tiers: 5 tiers de drop liberados pelo nível do item (TIER_LEVELS). Os tiers 6–7 (§10) entram
-- depois como linhas com `dropOnly = true`.
local ItemTypes = require(script.Parent.Parent.ItemTypes)

-- Nível de item mínimo de cada tier de drop (o mesmo para todos os affixes, por ora).
local TIER_LEVELS = { 1, 4, 10, 20, 35 }
-- Peso no sorteio do drop entre os tiers já liberados: quanto mais alto, mais raro (T5 = 1 em 24).
local TIER_WEIGHTS = { 10, 7, 4, 2, 1 }

-- { {min, max}, ... } → tiers com o levelReq de TIER_LEVELS.
local function tiers(ranges: { { number } }): { ItemTypes.AffixTier }
	local result: { ItemTypes.AffixTier } = {}
	for index, range in ranges do
		table.insert(
			result,
			table.freeze({ min = range[1], max = range[2], levelReq = TIER_LEVELS[index], weight = TIER_WEIGHTS[index] })
		)
	end
	return table.freeze(result)
end

local WEAPON_GLOVES = table.freeze({ "Weapon", "Gloves" })
local ARMOR_PIECES = table.freeze({ "Helmet", "Chest", "Gloves", "Boots" })

local Affixes: { [string]: ItemTypes.AffixDef } = {
	-- Prefixos ---------------------------------------------------------------
	AddedDamage = {
		id = "AddedDamage",
		slotType = "Prefix",
		stat = "Damage",
		kind = "Flat",
		allowedSlots = WEAPON_GLOVES,
		weight = 100,
		step = 1,
		displayKey = "affix.AddedDamage",
		tiers = tiers({ { 1, 2 }, { 3, 4 }, { 5, 7 }, { 8, 11 }, { 12, 16 } }),
	},
	IncreasedDamage = {
		id = "IncreasedDamage",
		slotType = "Prefix",
		stat = "Damage",
		kind = "Increased",
		allowedSlots = { "Weapon" },
		weight = 100,
		step = 0.01,
		displayKey = "affix.IncreasedDamage",
		tiers = tiers({ { 0.05, 0.1 }, { 0.11, 0.18 }, { 0.19, 0.28 }, { 0.29, 0.4 }, { 0.41, 0.55 } }),
	},
	AddedFireDamage = {
		id = "AddedFireDamage",
		slotType = "Prefix",
		stat = "FireDamage",
		kind = "Flat",
		allowedSlots = WEAPON_GLOVES,
		weight = 80,
		step = 1,
		displayKey = "affix.AddedFireDamage",
		tiers = tiers({ { 1, 3 }, { 3, 5 }, { 5, 8 }, { 8, 12 }, { 12, 18 } }),
	},
	AddedLightningDamage = {
		id = "AddedLightningDamage",
		slotType = "Prefix",
		stat = "LightningDamage",
		kind = "Flat",
		allowedSlots = WEAPON_GLOVES,
		weight = 80,
		step = 1,
		displayKey = "affix.AddedLightningDamage",
		tiers = tiers({ { 1, 4 }, { 2, 6 }, { 4, 9 }, { 6, 13 }, { 9, 19 } }),
	},
	MaxHealth = {
		id = "MaxHealth",
		slotType = "Prefix",
		stat = "MaxHealth",
		kind = "Flat",
		allowedSlots = ARMOR_PIECES,
		weight = 100,
		step = 1,
		displayKey = "affix.MaxHealth",
		tiers = tiers({ { 5, 10 }, { 11, 20 }, { 21, 35 }, { 36, 55 }, { 56, 80 } }),
	},
	MaxEnergy = {
		id = "MaxEnergy",
		slotType = "Prefix",
		stat = "MaxEnergy",
		kind = "Flat",
		allowedSlots = { "Weapon", "Helmet", "Gloves" },
		weight = 80,
		step = 1,
		displayKey = "affix.MaxEnergy",
		tiers = tiers({ { 3, 6 }, { 7, 12 }, { 13, 20 }, { 21, 30 }, { 31, 45 } }),
	},
	Armor = {
		id = "Armor",
		slotType = "Prefix",
		stat = "Armor",
		kind = "Flat",
		allowedSlots = ARMOR_PIECES,
		weight = 100,
		step = 1,
		displayKey = "affix.Armor",
		tiers = tiers({ { 3, 8 }, { 9, 18 }, { 19, 35 }, { 36, 60 }, { 61, 100 } }),
	},
	IncreasedArmor = {
		id = "IncreasedArmor",
		slotType = "Prefix",
		stat = "Armor",
		kind = "Increased",
		allowedSlots = ARMOR_PIECES,
		weight = 80,
		step = 0.01,
		displayKey = "affix.IncreasedArmor",
		tiers = tiers({ { 0.08, 0.15 }, { 0.16, 0.25 }, { 0.26, 0.38 }, { 0.39, 0.52 }, { 0.53, 0.7 } }),
	},

	-- Sufixos ----------------------------------------------------------------
	CritChance = {
		id = "CritChance",
		slotType = "Suffix",
		stat = "CritChance",
		kind = "Flat",
		allowedSlots = WEAPON_GLOVES,
		weight = 70,
		step = 0.001,
		displayKey = "affix.CritChance",
		tiers = tiers({ { 0.01, 0.015 }, { 0.016, 0.025 }, { 0.026, 0.035 }, { 0.036, 0.05 }, { 0.051, 0.07 } }),
	},
	CritMultiplier = {
		id = "CritMultiplier",
		slotType = "Suffix",
		stat = "CritMultiplier",
		kind = "Flat",
		allowedSlots = WEAPON_GLOVES,
		weight = 70,
		step = 0.01,
		displayKey = "affix.CritMultiplier",
		tiers = tiers({ { 0.05, 0.1 }, { 0.11, 0.18 }, { 0.19, 0.27 }, { 0.28, 0.38 }, { 0.39, 0.5 } }),
	},
	AttackSpeed = {
		id = "AttackSpeed",
		slotType = "Suffix",
		stat = "AttackSpeed",
		kind = "Increased",
		allowedSlots = WEAPON_GLOVES,
		weight = 80,
		step = 0.01,
		displayKey = "affix.AttackSpeed",
		tiers = tiers({ { 0.03, 0.05 }, { 0.06, 0.08 }, { 0.09, 0.11 }, { 0.12, 0.15 }, { 0.16, 0.2 } }),
	},
	EnergyRegen = {
		id = "EnergyRegen",
		slotType = "Suffix",
		stat = "EnergyRegen",
		kind = "Increased",
		allowedSlots = { "Weapon", "Helmet" },
		weight = 80,
		step = 0.01,
		displayKey = "affix.EnergyRegen",
		tiers = tiers({ { 0.05, 0.1 }, { 0.11, 0.18 }, { 0.19, 0.28 }, { 0.29, 0.4 }, { 0.41, 0.55 } }),
	},
	MoveSpeed = {
		id = "MoveSpeed",
		slotType = "Suffix",
		stat = "MoveSpeed",
		kind = "Increased",
		allowedSlots = { "Boots" },
		weight = 100,
		step = 0.01,
		displayKey = "affix.MoveSpeed",
		tiers = tiers({ { 0.03, 0.05 }, { 0.06, 0.08 }, { 0.09, 0.12 }, { 0.13, 0.16 }, { 0.17, 0.2 } }),
	},
	FireResistance = {
		id = "FireResistance",
		slotType = "Suffix",
		stat = "FireResistance",
		kind = "Flat",
		allowedSlots = ARMOR_PIECES,
		weight = 100,
		step = 0.01,
		displayKey = "affix.FireResistance",
		tiers = tiers({ { 0.04, 0.08 }, { 0.09, 0.14 }, { 0.15, 0.2 }, { 0.21, 0.27 }, { 0.28, 0.35 } }),
	},
	IceResistance = {
		id = "IceResistance",
		slotType = "Suffix",
		stat = "IceResistance",
		kind = "Flat",
		allowedSlots = ARMOR_PIECES,
		weight = 100,
		step = 0.01,
		displayKey = "affix.IceResistance",
		tiers = tiers({ { 0.04, 0.08 }, { 0.09, 0.14 }, { 0.15, 0.2 }, { 0.21, 0.27 }, { 0.28, 0.35 } }),
	},
	LightningResistance = {
		id = "LightningResistance",
		slotType = "Suffix",
		stat = "LightningResistance",
		kind = "Flat",
		allowedSlots = ARMOR_PIECES,
		weight = 100,
		step = 0.01,
		displayKey = "affix.LightningResistance",
		tiers = tiers({ { 0.04, 0.08 }, { 0.09, 0.14 }, { 0.15, 0.2 }, { 0.21, 0.27 }, { 0.28, 0.35 } }),
	},
	ShadowResistance = {
		id = "ShadowResistance",
		slotType = "Suffix",
		stat = "ShadowResistance",
		kind = "Flat",
		allowedSlots = ARMOR_PIECES,
		weight = 100,
		step = 0.01,
		displayKey = "affix.ShadowResistance",
		tiers = tiers({ { 0.04, 0.08 }, { 0.09, 0.14 }, { 0.15, 0.2 }, { 0.21, 0.27 }, { 0.28, 0.35 } }),
	},
	HealthRegen = {
		id = "HealthRegen",
		slotType = "Suffix",
		stat = "HealthRegen",
		kind = "Flat",
		allowedSlots = { "Helmet", "Chest" },
		weight = 80,
		step = 0.1,
		displayKey = "affix.HealthRegen",
		tiers = tiers({ { 0.5, 1 }, { 1.1, 2 }, { 2.1, 3.5 }, { 3.6, 5.5 }, { 5.6, 8 } }),
	},
	LifeLeech = {
		id = "LifeLeech",
		slotType = "Suffix",
		stat = "LifeLeech",
		kind = "Flat",
		allowedSlots = WEAPON_GLOVES,
		weight = 50,
		step = 0.001,
		displayKey = "affix.LifeLeech",
		tiers = tiers({ { 0.005, 0.01 }, { 0.011, 0.016 }, { 0.017, 0.022 }, { 0.023, 0.03 }, { 0.031, 0.04 } }),
	},
}

for _, def in Affixes do
	if not table.isfrozen(def.allowedSlots) then
		table.freeze(def.allowedSlots)
	end
	table.freeze(def)
end

return table.freeze(Affixes)
