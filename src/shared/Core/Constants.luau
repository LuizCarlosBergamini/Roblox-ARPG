--!strict
-- Balanceamento global e listas de runtime dos tipos de Types.luau.
local Types = require(script.Parent.Types)

local TAGS = table.freeze({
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
} :: { Types.Tag })

local DAMAGE_TYPES = table.freeze({
	"Physical",
	"Fire",
	"Ice",
	"Lightning",
	"Shadow",
} :: { Types.DamageType })

local Constants = table.freeze({
	MAX_LEVEL = 100,

	BASE_CRIT_CHANCE = 0.05,
	BASE_CRIT_MULTIPLIER = 1.5,
	-- Teto de mitigação: nenhum defensor fica imune a dano.
	MITIGATION_CAP = 0.9,

	-- Eventos só visuais (dano, projéteis, avisos) vão só para jogadores a até esta distância
	-- (studs) de onde aconteceram. Bem maior que o que a câmera isométrica mostra.
	VFX_REPLICATION_RADIUS = 250,

	TAGS = TAGS,
	DAMAGE_TYPES = DAMAGE_TYPES,
})

return Constants
