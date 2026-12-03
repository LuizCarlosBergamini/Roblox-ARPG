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
	-- XP do nível L para o L+1 (Progression/XpCurve):
	--   base + linear·(L−1) + quadratic·(L−1)²  → 30, 50, 80, 120, 170, 230...
	XP_CURVE = table.freeze({ base = 30, linear = 15, quadratic = 5 }),
	-- Pontos de desbloqueio (técnicas/suportes) ganhos por nível acima do 1.
	POINTS_PER_LEVEL = 1,

	BASE_CRIT_CHANCE = 0.05,
	BASE_CRIT_MULTIPLIER = 1.5,
	-- Teto de mitigação: nenhum defensor fica imune a dano.
	MITIGATION_CAP = 0.9,
	-- Piso do multiplicador de velocidade de ataque: "less attack speed" nunca deixa uma
	-- recarga mais que 10× maior.
	MIN_ATTACK_SPEED_MULTIPLIER = 0.1,

	-- Defesa (Combat/DefenseRules). Armadura reduz só dano Physical:
	--   redução = armadura / (armadura + ARMOR_K)  → 200 de armadura = 50%.
	ARMOR_K = 200,
	-- Teto de cada resistência elemental (Fire/Ice/Lightning/Shadow). Negativas são permitidas.
	RESISTANCE_CAP = 0.75,

	-- Sustento (Combat/SustainRules). Roubo de vida cura no máximo esta fração da vida máxima
	-- a cada janela de LEECH_WINDOW segundos (a janela começa na primeira cura).
	LEECH_CAP_PER_SEC = 0.1,
	LEECH_WINDOW = 1,
	-- De quanto em quanto tempo (s) o servidor aplica a regeneração de vida dos jogadores.
	HEALTH_REGEN_INTERVAL = 0.25,

	-- Raio (studs) com que o corpo de um jogador é acertado (servidor e previsão do cliente).
	PLAYER_HIT_RADIUS = 1.5,

	-- Teto do multiplicador de velocidade de andar vindo do stat MoveSpeed (1.5 = +50%).
	MOVE_SPEED_CAP = 1.5,

	-- Eventos só visuais (dano, projéteis, avisos) vão só para jogadores a até esta distância
	-- (studs) de onde aconteceram. Bem maior que o que a câmera isométrica mostra.
	VFX_REPLICATION_RADIUS = 250,

	-- Itens e loot (Items/, Loot/).
	-- Células do inventário (1 item por célula). Cheio = o item fica no chão.
	INVENTORY_SIZE = 30,
	-- Potencial de forja rolado em cada item novo (inteiro, bordas inclusas).
	FORGE_POTENTIAL_MIN = 15,
	FORGE_POTENTIAL_MAX = 40,
	-- Teto de cada material de crafting (shards); o excedente se perde (save editado, bug).
	MATERIAL_STACK_MAX = 9999,
	-- Itens no chão somem depois disto (s). Só do dono; nunca salvos.
	GROUND_ITEM_LIFETIME = 300,
	-- Distância (studs) para pegar um item do chão ao chegar nele.
	PICKUP_RADIUS = 6,
	-- Folga (studs) do servidor ao checar a distância do pegar: o cliente decide "cheguei" com a
	-- posição dele, que pode estar um pouco à frente da replicada.
	PICKUP_TOLERANCE = 4,
	-- A caminhada automática até um item desiste depois disto (s): evita ficar preso numa parede.
	AUTOWALK_TIMEOUT = 15,
	-- Move-vector do jogador acima disto cancela a caminhada automática (analógico/teclas).
	AUTOWALK_CANCEL_INPUT = 0.1,
	-- Só itens a até esta distância (studs) mostram o rótulo clicável.
	LABEL_RADIUS = 60,
	-- Coleta automática de shards: o cliente pede no máximo 1 a cada AUTO_PICKUP_INTERVAL s
	-- (abaixo do rate limit do PickupLoot, sobra espaço para o clique) e repete um pedido sem
	-- resposta depois de AUTO_PICKUP_RETRY s.
	AUTO_PICKUP_INTERVAL = 0.15,
	AUTO_PICKUP_RETRY = 1,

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
