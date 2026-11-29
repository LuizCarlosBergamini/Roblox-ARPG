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
	"Attack",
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
	-- Piso do multiplicador de velocidade de ataque: "less attack speed" nunca deixa uma
	-- recarga mais que 10× maior.
	MIN_ATTACK_SPEED_MULTIPLIER = 0.1,

	-- Eventos só visuais (dano, projéteis, avisos) vão só para jogadores a até esta distância
	-- (studs) de onde aconteceram. Bem maior que o que a câmera isométrica mostra.
	VFX_REPLICATION_RADIUS = 250,

	-- Save (ProfileStore). No Studio, por padrão, usa o store de teste (Mock): cada Play começa
	-- com perfil novo e nunca suja os saves reais. `true` = testar persistência de verdade
	-- (precisa de "Enable Studio Access to API Services").
	PROFILE_STORE_NAME = "PlayerData",
	USE_REAL_DATASTORE_IN_STUDIO = false,
	-- Realm do MVP (temporadas futuras usam outros ids; §3).
	DEFAULT_REALM = "permanent",

	TAGS = TAGS,
	DAMAGE_TYPES = DAMAGE_TYPES,
})

return Constants
