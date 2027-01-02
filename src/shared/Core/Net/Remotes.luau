--!strict
-- ÚNICA lista de eventos de rede (CLAUDE.md §8).
-- Todo evento ToServer precisa de `schema` (checado por server/Core/Validate)
-- e `rateLimit` (checado por server/Core/RateLimiter). Remotes.spec garante isso.
--
-- Cada evento é declarado UMA vez com `define(nome, def) :: Event<Payload>`:
--   • `Remotes.defs[nome]` guarda a definição (Net cria as instâncias, Validate usa o schema);
--   • `Remotes.events.<Nome>` é o handle tipado que se passa ao Net. Assim o checador de tipos
--     garante que o payload enviado/recebido é o do evento (campo errado = erro de tipo).

local ItemTypes = require(script.Parent.Parent.Parent.Domains.Items.ItemTypes)
local PredictionConfig = require(script.Parent.Parent.Parent.Domains.Techniques.Data.PredictionConfig)

-- Maior id de lançamento que o cliente pode mandar (PredictionRules).
local MAX_CAST_ID = PredictionConfig.maxCastId

export type Direction = "ToServer" | "ToClient"

export type FieldType = "number" | "integer" | "string" | "boolean" | "Vector3"

export type FieldSchema = {
	type: FieldType,
	min: number?, -- number/integer: valor mínimo
	max: number?, -- number/integer: valor máximo; Vector3: magnitude máxima
	maxLen: number?, -- string: tamanho máximo
	optional: boolean?,
}

export type Schema = { [string]: FieldSchema }

export type RateLimit = {
	count: number, -- chamadas permitidas...
	window: number, -- ...a cada `window` segundos
}

export type RemoteDef = {
	direction: Direction,
	reliable: boolean, -- false = UnreliableRemoteEvent (só visual)
	schema: Schema?,
	rateLimit: RateLimit?,
}

-- Handle tipado de um evento. `__payload` só carrega o tipo (nunca é lido em runtime).
export type Event<T> = { name: string, __payload: T }

-- Payloads ------------------------------------------------------------------

-- `t` (opcional): instante dos monstros desenhados (relógio do servidor, MonsterRegistry.renderTime)
-- em que o rolamento começou; a esquiva perfeita é julgada com ele (DodgeRules.resolveHitAt).
export type DodgePayload = { direction: Vector3, t: number? }
-- Pose do jogador ~20 Hz: `position` é onde ele estava enquanto desenhava os monstros no instante
-- `t` (o servidor julga os golpes de monstro contra ela, StrikeJudgeRules).
export type PlayerPosePayload = { t: number, position: Vector3 }
export type PerfectDodgePayload = {}
-- Efeito elemental (Burn/Chill/Shock) começou ou acabou num combatente (jogador ou monstro): o
-- cliente desenha o VFX nele e, se for o próprio, o ícone da HUD. `magnitude` = força (Burn: dano/s).
export type AilmentAppliedPayload = { targetId: number, kind: string, duration: number, magnitude: number }
export type AilmentEndedPayload = { targetId: number, kind: string }
-- Intenção: beber a poção (sem dados; o servidor decide). Estado: cargas (com fração, 2.5 = duas e
-- meia) e se uma cura está em andamento.
export type UsePotionPayload = {}
export type PotionStatePayload = { charges: number, maxCharges: number, healing: boolean }

-- `aimOffset` (opcional): ponto mirado relativo ao personagem (o servidor limita ao alcance).
-- Usado por quem mira num ponto (Passo Relâmpago, clones do Eco Fantasma).
-- `renderTime` (opcional): instante do servidor que o cliente estava desenhando (relógio dos
-- monstros); o servidor limita o recuo (RewindRules) e julga o golpe nesse instante.
-- castId: id que o cliente deu ao lançamento (volta nos eventos visuais; PredictionRules).
-- origin: posição do personagem no cliente ao apertar (o servidor confere, PoseRules.castOrigin).
export type UseTechniquePayload = {
	slot: number,
	direction: Vector3,
	aimOffset: Vector3?,
	renderTime: number?,
	castId: number?,
	origin: Vector3?,
}
-- chargeId: id que o cliente deu à carga (volta no ChargeEnded e no TechniqueRejected, para o
-- fim de uma carga já solta não encerrar a seguinte; PredictionRules.endsCurrentCharge).
export type TechniqueChargeStartPayload = { slot: number, chargeId: number? }
export type TechniqueReleasePayload = {
	slot: number,
	direction: Vector3,
	aimOffset: Vector3?,
	renderTime: number?,
	castId: number?,
	origin: Vector3?,
	chargeId: number?,
}
export type EquipSupportPayload = { techniqueSlot: number, supportSlot: number, supportId: string }
export type UnequipSupportPayload = { techniqueSlot: number, supportSlot: number }
-- Barra do jogador: slot → id da técnica ("" = vazio) e seus slots de suporte (false = vazio;
-- o tamanho da lista é o número de slots). Leva as técnicas e suportes possuídos e a energia
-- (Resources é não-confiável e pode se perder no join).
export type LoadoutPayload = {
	slots: { [number]: { techniqueId: string, supports: { string | false } } },
	ownedTechniques: { string },
	ownedSupports: { string },
	energy: number,
	maxEnergy: number,
	lastCastId: number?,
}
export type LoadoutRejectedPayload = { reason: string }
-- `energy`: a do servidor, para desfazer o gasto previsto. `lastCastId`: último lançamento que ele já
-- processou; o cliente só desconta os seguintes (PredictionRules.reconcileEnergy).
export type TechniqueRejectedPayload = {
	slot: number,
	reason: string,
	castId: number?,
	chargeId: number?,
	energy: number,
	maxEnergy: number,
	lastCastId: number?,
}
export type ResourcesPayload = { energy: number, maxEnergy: number, lastCastId: number? }
export type TechniqueCastPayload = {
	casterId: number,
	techniqueId: string,
	origin: Vector3,
	direction: Vector3,
	areaScale: number, -- multiplicador de AreaOfEffect (Área Ampliada) para o VFX acompanhar
	castId: number?, -- lançamento do próprio jogador (o dono já desenhou; PredictionRules)
	damageType: string, -- já convertido pelos suportes (cor do efeito)
}
export type ProjectileFiredPayload = {
	id: number,
	techniqueId: string,
	origin: Vector3,
	velocity: Vector3,
	range: number,
	-- Suporte Espiral: o projétil orbita o lançador (ProjectileRules.orbitPosition); `velocity`
	-- aponta a direção em que a lâmina nasce. Sem órbita: nil.
	orbitRadius: number?,
	orbitSpeed: number?, -- rad/s
	orbitDuration: number?,
	-- Projéteis de monstro: instante do servidor em que saiu (o cliente voa no relógio dos
	-- monstros) e raio (previsão do acerto no próprio personagem). Projéteis de jogador: nil.
	launchedAt: number?,
	radius: number?,
	-- Quem lançou e o id do lançamento (projétil de jogador): o dono reconhece o que já desenhou.
	casterId: number?,
	castId: number?,
	damageType: string, -- já convertido pelos suportes (cor do efeito)
}
export type ChargeStartedPayload = {
	casterId: number,
	techniqueId: string,
	fullTime: number,
	damageType: string, -- já convertido pelos suportes (cor do efeito)
}
export type ChargeEndedPayload = { casterId: number, chargeId: number? }
export type BeamFiredPayload = {
	casterId: number,
	techniqueId: string,
	origin: Vector3,
	direction: Vector3,
	length: number,
	width: number,
	duration: number,
	sweepDegrees: number,
	castId: number?,
	damageType: string, -- já convertido pelos suportes (cor do efeito)
}
export type FlickerStruckPayload = {
	casterId: number,
	techniqueId: string,
	echoIndex: number?,
	from: Vector3,
	to: Vector3,
	lookAt: Vector3, -- ponto do alvo, na altura de `to` (para onde quem chegou fica virado)
	splashRadius: number, -- raio que o servidor usou na explosão (com Área Ampliada): o anel do VFX
	damageType: string, -- já convertido pelos suportes (cor do efeito)
}
export type EchoSummonedPayload = {
	casterId: number,
	techniqueId: string,
	count: number,
	duration: number,
	formationRadius: number,
}
export type EchoEndedPayload = { casterId: number, techniqueId: string }
-- `at` (opcional): instante do servidor em que terminou; projéteis de monstro somem quando o
-- relógio dos monstros alcança `at` (sem ele, somem ao chegar o evento).
export type ProjectileEndedPayload = { id: number, position: Vector3, at: number? }
-- Golpe recusado pela regra do alvo (chefe fora da arena): o cliente mostra "Imune".
export type HitImmunePayload = { targetId: number, position: Vector3 }
export type DamageDealtPayload = {
	targetId: number, -- Attribute CombatantId do Model atingido
	position: Vector3,
	amount: number,
	isCrit: boolean,
	damageType: string,
	-- Quem golpeou (id de combatente; os clones do Eco contam como o dono). nil = dano contínuo
	-- (queimadura): não é um golpe, então não tem peso na tela (ImpactFeel).
	attackerId: number?,
	targetMaxHealth: number,
}
-- Aviso do golpe (World/MonsterAttacks.telegraph). `shape`:
--   • "Circle": disco de raio `radius` centrado em `position`;
--   • "Line"/"Projectile": faixa de meia-largura `radius` e comprimento `length`, saindo de
--     `position` na `direction`;
--   • "Nova": `count` faixas em anel saindo de `position`, a primeira na `direction`.
export type MonsterTelegraphPayload = {
	monsterId: number,
	shape: string,
	position: Vector3,
	direction: Vector3?,
	radius: number,
	length: number?,
	count: number?,
	duration: number,
	-- Relógio do servidor: quando o aviso começa e quando o golpe acontece. O cliente desenha o
	-- aviso no relógio dos monstros, então acaba junto com o golpe do monstro desenhado.
	windupStart: number,
	strikeAt: number,
}
-- Monstros são só dados no servidor; o cliente desenha os que estão no seu raio de interesse.
-- Entrar no raio manda o "cadastro" (confiável); posição/vida seguem nos snapshots.
export type MonsterSpawnInfo = {
	id: number, -- id do combatente (o mesmo de DamageDealt.targetId)
	defId: string,
	level: number,
	rarity: string,
	mods: { string },
	position: Vector3,
	yaw: number,
	hp: number, -- fração 0..1
	-- Tempo do SERVIDOR em que `position` foi calculada (o mesmo relógio dos snapshots). O
	-- cliente não pode usar o próprio relógio aqui: ele está atrasado pela latência.
	time: number,
}
export type MonsterSpawnedPayload = { monsters: { MonsterSpawnInfo } }
export type MonsterDespawnedPayload = { ids: { number } }
export type MonsterDiedPayload = { id: number }
-- Binário (World/MonsterSnapshot): várias entradas por pacote, até ~900 bytes.
export type MonsterSnapshotPayload = buffer
-- Estado da luta do chefe de uma área (World/AreaRules). `phase`: "Idle" | "BossEngaged" |
-- "BossDefeated". `participants`: UserIds presos na arena (o portão bloqueia só eles).
-- `bossMonsterId`: o chefe desta área. `sealed`: o portão ainda não abriu (mapa gerado).
export type BossFightPayload = {
	areaId: string,
	phase: string,
	participants: { number },
	bossMonsterId: string,
	sealed: boolean,
}
-- Morte (World/RespawnRules): opções oferecidas na tela "Você morreu" ("Checkpoint",
-- "ArenaEntrance"); o cliente devolve a escolhida. O servidor só aceita uma das oferecidas.
export type PlayerDiedPayload = { options: { string } }
export type RespawnRequestPayload = { option: string }
-- Último checkpoint ativado pelo jogador: um só em todas as áreas ("" = esta área reiniciou; quem
-- tinha um dela renasce na entrada dela).
export type CheckpointReachedPayload = { areaId: string, checkpointId: string }
-- Viagem por um portal. `destination`: chave de World/Data/Places; `status`: "Started" (o
-- teleporte foi pedido) | "Failed" (desistiu; o jogador continua aqui e pode tentar de novo).
export type TravelStatusPayload = { destination: string, status: string }

-- Resposta a abrir um baú: "Ok" | "Locked" (o pacote dele ainda vive) | "AlreadyOpened".
export type ChestStatusPayload = { status: string }

-- Progresso do jogador (Progression): nível, XP dentro do nível, XP para o próximo (0 no
-- nível máximo) e pontos de desbloqueio livres (derivados; podem ser negativos).
-- `xpGained`: XP que motivou esta mensagem (0 no join e em desbloqueios).
export type ProgressPayload = { level: number, xp: number, xpToNext: number, points: number, xpGained: number }
-- Intenções da tela de desbloqueios. `kind`: "Technique" | "Support" (UnlockRules.KINDS).
export type UnlockPayload = { kind: string, id: string }
export type RefundPayload = { kind: string, id: string }
export type RefundAllPayload = {}
-- O servidor recusou um desbloqueio/devolução (motivo de UnlockRules).
export type UnlockRejectedPayload = { reason: string }

-- Ficha de atributos do jogador (Progression/StatAggregator.Sheet; mesmos campos, plana).
-- Frações para mitigação/resistências/crítico/roubo; MoveSpeed e AttackSpeed são multiplicadores.
export type CharacterStatsPayload = {
	MaxHealth: number,
	MaxEnergy: number,
	EnergyRegen: number,
	HealthRegen: number,
	Armor: number,
	PhysicalMitigation: number,
	FireResistance: number,
	IceResistance: number,
	LightningResistance: number,
	ShadowResistance: number,
	MoveSpeed: number,
	CritChance: number,
	CritMultiplier: number,
	LifeLeech: number,
	AttackSpeed: number,
}

-- Inventário (Items): snapshot completo, só do dono. Células vazias são `false`.
export type InventoryPayload = {
	inventory: { ItemTypes.ItemInstance | false },
	equipment: { [string]: ItemTypes.ItemInstance },
}
export type EquipItemPayload = { uid: string }
-- `cell` 0 = primeira célula livre.
export type UnequipItemPayload = { slot: string, cell: number }
export type MoveItemPayload = { uid: string, cell: number }
export type DropItemPayload = { uid: string }
-- Motivo da recusa: código de InventoryRules (string `inventory.error.<code>`) ou do serviço.
export type InventoryRejectedPayload = { code: string }

-- Materiais de crafting do realm (Items/Materials): snapshot completo, só do dono.
export type MaterialsPayload = { materials: { [string]: number } }

-- Forja (Forge): `op` é um id de ForgeOps; `affixId` = shard escolhido (AddAffix); `affixIndex` =
-- affix do item (UpgradeAffix). O servidor valida tudo (ForgeRules) e sorteia com seed própria.
export type ForgeCraftPayload = { uid: string, op: string, affixId: string?, affixIndex: number? }
-- Craft aceito. `potentialCost` = potencial gasto; `gained` = materiais ganhos (desmanchar);
-- `destroyed` = o item sumiu. `seed` = seed do craft (registro, §9.2).
export type ForgeResultPayload = {
	uid: string,
	op: string,
	potentialCost: number,
	gained: { [string]: number },
	destroyed: boolean,
	seed: number,
}
-- Motivo da recusa: ForgeTypes.ForgeError ou do serviço (string `forge.error.<code>`).
export type ForgeRejectedPayload = { uid: string, code: string }

-- Loot no chão (Loot): só o dono recebe. `dropId` é único no servidor.
-- Um drop no chão é um item (vai para a grade) OU um stack de shards (vai para os materiais).
export type GroundShard = { affixId: string, amount: number }
export type GroundDrop = {
	dropId: number,
	item: ItemTypes.ItemInstance?,
	shard: GroundShard?,
	position: Vector3,
}
export type LootDroppedPayload = { drops: { GroundDrop } }
export type LootRemovedPayload = { dropIds: { number } }
export type PickupLootPayload = { dropId: number }
-- Motivo da recusa: "InventoryFull" | "TooFar" | "Unknown" | "NotReady" (string `loot.error.<code>`).
export type PickupRejectedPayload = { dropId: number, code: string }

-- Eventos -------------------------------------------------------------------

local defs: { [string]: RemoteDef } = {}

local function define(name: string, def: RemoteDef): any
	assert(defs[name] == nil, `[Remotes] evento duplicado: {name}`)
	defs[name] = table.freeze(def)
	return table.freeze({ name = name })
end

local events = {
	-- Intenção do cliente: rolar na direção dada. O servidor decide se aceita.
	Dodge = define("Dodge", {
		direction = "ToServer",
		reliable = true,
		schema = {
			direction = { type = "Vector3" },
			t = { type = "number", min = 0, max = 1e10, optional = true },
		},
		rateLimit = { count = 4, window = 1 },
	}) :: Event<DodgePayload>,

	-- Visual/HUD: um efeito elemental entrou (ou renovou) em `targetId`. Só para quem está perto.
	AilmentApplied = define("AilmentApplied", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<AilmentAppliedPayload>,

	-- Visual/HUD: o efeito acabou (ou o alvo morreu).
	AilmentEnded = define("AilmentEnded", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<AilmentEndedPayload>,
	-- Intenção do cliente: beber a poção (tecla 1 / botão). Sem dados: o servidor confere cargas,
	-- vida e cura em andamento (PotionRules).
	UsePotion = define("UsePotion", {
		direction = "ToServer",
		reliable = true,
		schema = {},
		rateLimit = { count = 4, window = 1 },
	}) :: Event<UsePotionPayload>,

	-- Estado da poção do próprio jogador: ao entrar, ao usar, ao encher e quando a cura acaba.
	PotionState = define("PotionState", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<PotionStatePayload>,

	-- Pose do jogador (~20 Hz), não-confiável: perder uma só deixa um buraco que a próxima cobre.
	-- O servidor limita o tempo (PoseRules) e confere a posição contra o personagem dele.
	PlayerPose = define("PlayerPose", {
		direction = "ToServer",
		reliable = false,
		schema = {
			t = { type = "number", min = 0, max = 1e10 },
			position = { type = "Vector3", max = 1e5 },
		},
		rateLimit = { count = 40, window = 1 },
	}) :: Event<PlayerPosePayload>,

	-- Feedback visual: um golpe foi evitado pela esquiva perfeita.
	PerfectDodge = define("PerfectDodge", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<PerfectDodgePayload>,

	-- Intenção do cliente: usar a técnica do slot na direção dada.
	-- slot max = TechniqueTypes.BAR_SIZE (Remotes.spec garante que batem).
	UseTechnique = define("UseTechnique", {
		direction = "ToServer",
		reliable = true,
		schema = {
			slot = { type = "integer", min = 1, max = 5 },
			direction = { type = "Vector3", max = 1.01 },
			aimOffset = { type = "Vector3", max = 500, optional = true },
			renderTime = { type = "number", min = 0, max = 1e10, optional = true },
			castId = { type = "integer", min = 1, max = MAX_CAST_ID, optional = true },
			origin = { type = "Vector3", max = 1e5, optional = true },
		},
		rateLimit = { count = 12, window = 1 },
	}) :: Event<UseTechniquePayload>,

	-- Intenção: começar a carregar a técnica do slot (castType "Charge").
	TechniqueChargeStart = define("TechniqueChargeStart", {
		direction = "ToServer",
		reliable = true,
		schema = {
			slot = { type = "integer", min = 1, max = 5 },
			chargeId = { type = "integer", min = 1, max = MAX_CAST_ID, optional = true },
		},
		rateLimit = { count = 8, window = 1 },
	}) :: Event<TechniqueChargeStartPayload>,

	-- Intenção: soltar a técnica carregada (dispara se carregou o mínimo).
	TechniqueRelease = define("TechniqueRelease", {
		direction = "ToServer",
		reliable = true,
		schema = {
			slot = { type = "integer", min = 1, max = 5 },
			direction = { type = "Vector3", max = 1.01 },
			aimOffset = { type = "Vector3", max = 500, optional = true },
			renderTime = { type = "number", min = 0, max = 1e10, optional = true },
			castId = { type = "integer", min = 1, max = MAX_CAST_ID, optional = true },
			origin = { type = "Vector3", max = 1e5, optional = true },
			chargeId = { type = "integer", min = 1, max = MAX_CAST_ID, optional = true },
		},
		rateLimit = { count = 8, window = 1 },
	}) :: Event<TechniqueReleasePayload>,

	-- Intenção: encaixar um suporte (move se já estiver em outra técnica).
	-- supportSlot max = TechniqueTypes.MAX_SUPPORT_SLOTS (Remotes.spec garante que batem).
	EquipSupport = define("EquipSupport", {
		direction = "ToServer",
		reliable = true,
		schema = {
			techniqueSlot = { type = "integer", min = 1, max = 5 },
			supportSlot = { type = "integer", min = 1, max = 4 },
			supportId = { type = "string", maxLen = 32 },
		},
		rateLimit = { count = 10, window = 1 },
	}) :: Event<EquipSupportPayload>,

	-- Intenção: tirar o suporte de um slot.
	UnequipSupport = define("UnequipSupport", {
		direction = "ToServer",
		reliable = true,
		schema = {
			techniqueSlot = { type = "integer", min = 1, max = 5 },
			supportSlot = { type = "integer", min = 1, max = 4 },
		},
		rateLimit = { count = 10, window = 1 },
	}) :: Event<UnequipSupportPayload>,

	-- Estado: a barra de técnicas do jogador (no join e quando muda).
	Loadout = define("Loadout", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<LoadoutPayload>,

	-- O servidor recusou uma troca de suporte (o Loadout seguinte traz o estado certo).
	LoadoutRejected = define("LoadoutRejected", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<LoadoutRejectedPayload>,

	-- O servidor recusou um uso; o cliente desfaz a recarga prevista.
	TechniqueRejected = define("TechniqueRejected", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<TechniqueRejectedPayload>,

	-- Energia atual (só exibição; até 10 por segundo, e 1 por segundo mesmo sem mudar).
	Resources = define("Resources", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<ResourcesPayload>,

	-- Visual: alguém usou uma técnica (animação/área). Só para jogadores perto (Net.fireNear).
	TechniqueCast = define("TechniqueCast", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<TechniqueCastPayload>,

	-- Visual: projétil criado / terminou. Só para jogadores perto (Net.fireNear).
	ProjectileFired = define("ProjectileFired", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<ProjectileFiredPayload>,
	ProjectileEnded = define("ProjectileEnded", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<ProjectileEndedPayload>,

	-- Visual: alguém começou/parou de carregar uma técnica. Só para jogadores perto.
	ChargeStarted = define("ChargeStarted", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<ChargeStartedPayload>,
	ChargeEnded = define("ChargeEnded", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<ChargeEndedPayload>,

	-- Visual: um feixe disparou (um evento por feixe). Só para jogadores perto.
	BeamFired = define("BeamFired", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<BeamFiredPayload>,

	-- Visual: Passo Relâmpago (do lançador ou de um clone) foi de `from` a `to`.
	FlickerStruck = define("FlickerStruck", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<FlickerStruckPayload>,

	-- Clones do Eco Fantasma apareceram/sumiram. Confiável: o cliente desenha os clones o
	-- tempo todo enquanto durarem (perder o "sumiram" deixaria fantasmas na tela).
	EchoSummoned = define("EchoSummoned", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<EchoSummonedPayload>,
	EchoEnded = define("EchoEnded", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<EchoEndedPayload>,

	-- Visual: número de dano. Só para jogadores perto (Net.fireNear).
	DamageDealt = define("DamageDealt", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<DamageDealtPayload>,

	-- Visual: o golpe não valeu (alvo imune naquele momento). Só para jogadores perto.
	HitImmune = define("HitImmune", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<HitImmunePayload>,

	-- Visual: aviso do golpe de um monstro (disco/faixas). Só para jogadores perto (Net.fireNear).
	MonsterTelegraph = define("MonsterTelegraph", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<MonsterTelegraphPayload>,

	-- Monstros entraram/saíram do raio de interesse do jogador. Confiáveis: perder um deles
	-- deixaria um monstro fantasma (ou invisível) na tela.
	MonsterSpawned = define("MonsterSpawned", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<MonsterSpawnedPayload>,
	MonsterDespawned = define("MonsterDespawned", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<MonsterDespawnedPayload>,

	-- Um monstro morreu (o cliente toca o sumiço). Confiável e só para quem está perto.
	MonsterDied = define("MonsterDied", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<MonsterDiedPayload>,

	-- Posição, rotação, animação e vida dos monstros perto do jogador (~10 Hz).
	MonsterSnapshot = define("MonsterSnapshot", {
		direction = "ToClient",
		reliable = false,
	}) :: Event<MonsterSnapshotPayload>,

	-- A luta do chefe começou/mudou de participantes/terminou (portão e faixa de vitória).
	-- Confiável e para todos: quem chega depois precisa saber se o portão está fechado.
	BossFight = define("BossFight", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<BossFightPayload>,

	-- Aviso da viagem entre places (TravelService): começou ou falhou.
	TravelStatus = define("TravelStatus", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<TravelStatusPayload>,

	-- Resposta do baú (ChestService).
	ChestStatus = define("ChestStatus", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<ChestStatusPayload>,

	-- O jogador morreu: abre a tela de morte com as opções de renascimento.
	PlayerDied = define("PlayerDied", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<PlayerDiedPayload>,

	-- Intenção do cliente: renascer na opção escolhida (validada contra as oferecidas).
	RespawnRequest = define("RespawnRequest", {
		direction = "ToServer",
		reliable = true,
		schema = {
			option = { type = "string", maxLen = 32 },
		},
		rateLimit = { count = 5, window = 1 },
	}) :: Event<RespawnRequestPayload>,

	-- Estado: nível, XP e pontos (no join, ao ganhar XP e ao desbloquear/devolver).
	Progress = define("Progress", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<ProgressPayload>,

	-- Intenção: desbloquear uma técnica ou suporte (nível e pontos checados no servidor).
	Unlock = define("Unlock", {
		direction = "ToServer",
		reliable = true,
		schema = {
			kind = { type = "string", maxLen = 16 },
			id = { type = "string", maxLen = 32 },
		},
		rateLimit = { count = 6, window = 1 },
	}) :: Event<UnlockPayload>,

	-- Intenção: devolver um desbloqueio (respec gratuito; o kit inicial não sai).
	Refund = define("Refund", {
		direction = "ToServer",
		reliable = true,
		schema = {
			kind = { type = "string", maxLen = 16 },
			id = { type = "string", maxLen = 32 },
		},
		rateLimit = { count = 6, window = 1 },
	}) :: Event<RefundPayload>,

	-- Intenção: devolver tudo (fica só o kit inicial).
	RefundAll = define("RefundAll", {
		direction = "ToServer",
		reliable = true,
		schema = {},
		rateLimit = { count = 2, window = 1 },
	}) :: Event<RefundAllPayload>,

	-- O servidor recusou um desbloqueio/devolução.
	UnlockRejected = define("UnlockRejected", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<UnlockRejectedPayload>,

	-- O checkpoint ativo do jogador mudou (o cliente acende o marcador só para ele).
	CheckpointReached = define("CheckpointReached", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<CheckpointReachedPayload>,

	-- Estado: inventário e equipamento do jogador (no join e a cada mudança).
	Inventory = define("Inventory", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<InventoryPayload>,

	-- Intenção: equipar um item do inventário (o slot vem da base; nível checado no servidor).
	EquipItem = define("EquipItem", {
		direction = "ToServer",
		reliable = true,
		schema = {
			uid = { type = "string", maxLen = 64 },
		},
		rateLimit = { count = 10, window = 1 },
	}) :: Event<EquipItemPayload>,

	-- Intenção: tirar o item de um slot de equipamento.
	UnequipItem = define("UnequipItem", {
		direction = "ToServer",
		reliable = true,
		schema = {
			slot = { type = "string", maxLen = 32 },
			cell = { type = "integer", min = 0, max = 200 },
		},
		rateLimit = { count = 10, window = 1 },
	}) :: Event<UnequipItemPayload>,

	-- Intenção: mover um item para outra célula (troca se ocupada).
	MoveItem = define("MoveItem", {
		direction = "ToServer",
		reliable = true,
		schema = {
			uid = { type = "string", maxLen = 64 },
			cell = { type = "integer", min = 1, max = 200 },
		},
		rateLimit = { count = 20, window = 1 },
	}) :: Event<MoveItemPayload>,

	-- Intenção: jogar um item no chão.
	DropItem = define("DropItem", {
		direction = "ToServer",
		reliable = true,
		schema = {
			uid = { type = "string", maxLen = 64 },
		},
		rateLimit = { count = 5, window = 1 },
	}) :: Event<DropItemPayload>,

	-- O servidor recusou uma operação de inventário.
	InventoryRejected = define("InventoryRejected", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<InventoryRejectedPayload>,

	-- Estado: materiais de crafting do jogador (no join e a cada mudança).
	Materials = define("Materials", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<MaterialsPayload>,

	-- Intenção: forjar (adicionar/subir affix, desmanchar) um item do inventário.
	ForgeCraft = define("ForgeCraft", {
		direction = "ToServer",
		reliable = true,
		schema = {
			uid = { type = "string", maxLen = 64 },
			op = { type = "string", maxLen = 32 },
			affixId = { type = "string", maxLen = 64, optional = true },
			affixIndex = { type = "integer", min = 1, max = 16, optional = true },
		},
		rateLimit = { count = 4, window = 1 },
	}) :: Event<ForgeCraftPayload>,

	-- Resultado de um craft aceito (o item novo chega pelo snapshot `Inventory`).
	ForgeResult = define("ForgeResult", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<ForgeResultPayload>,

	-- O servidor recusou o craft (nada mudou).
	ForgeRejected = define("ForgeRejected", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<ForgeRejectedPayload>,

	-- Estado: ficha de atributos do jogador (ao entrar em combate e quando os Modifiers mudam).
	CharacterStats = define("CharacterStats", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<CharacterStatsPayload>,

	-- Itens que caíram no chão para o jogador (só ele os vê).
	LootDropped = define("LootDropped", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<LootDroppedPayload>,

	-- Itens saíram do chão (pegos, expirados ou fim da sessão).
	LootRemoved = define("LootRemoved", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<LootRemovedPayload>,

	-- Intenção: pegar o item do chão (dono, distância e espaço checados no servidor).
	PickupLoot = define("PickupLoot", {
		direction = "ToServer",
		reliable = true,
		schema = {
			dropId = { type = "integer", min = 1, max = 2 ^ 31 },
		},
		rateLimit = { count = 10, window = 1 },
	}) :: Event<PickupLootPayload>,

	-- O servidor recusou o pegar (o item continua no chão, salvo `Unknown`).
	PickupRejected = define("PickupRejected", {
		direction = "ToClient",
		reliable = true,
	}) :: Event<PickupRejectedPayload>,
}

return table.freeze({
	defs = table.freeze(defs),
	events = table.freeze(events),
})
