--!strict
-- Balanceamento global e listas de runtime dos tipos de Types.luau.
local Types = require(script.Parent.Types)

local TAGS: { Types.Tag } = table.freeze({
	"Projectile",
	"Area",
	"Melee",
	"Energy",
	"Minion",
	"Duration",
	"Channelled",
	"Beam",
	"Movement",
	"Buff",
	"Defense",
	"Conversion",
	"Transformation",
	"Zone",
})

local DAMAGE_TYPES: { Types.DamageType } = table.freeze({
	"Physical",
	"Fire",
	"Ice",
	"Lightning",
	"Shadow",
})

local Constants = table.freeze({
	MAX_LEVEL = 100,

	BASE_CRIT_CHANCE = 0.05,
	BASE_CRIT_MULTIPLIER = 1.5,
	-- Teto de mitigação: nenhum defensor fica imune a dano.
	MITIGATION_CAP = 0.9,

	TAGS = TAGS,
	DAMAGE_TYPES = DAMAGE_TYPES,
})

return Constants
