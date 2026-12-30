--!strict
-- Tipos de técnica e suporte (CLAUDE.md §10). `TechniqueDef`/`SupportDef` são dados fixos;
-- `TechniqueInstance` é do jogador (nível, XP, slots de suporte, nós da mini-árvore).
-- Os dois nunca se misturam (§3).
local Types = require(script.Parent.Parent.Parent.Core.Types)

export type CastType = "Instant" | "Channel" | "Charge"

-- Cada tipo de efeito tem uma estratégia no servidor (server/Domains/Combat/Effects/<kind>).
export type EffectKind = "Projectile" | "MeleeArea" | "Beam" | "FlickerStrike" | "Summon"

-- Como os clones do Eco Fantasma agem. MVP: só "Mirror" (repetem suas técnicas);
-- os outros modos entram por suportes com `overrides.echoMode` (escopo futuro).
export type EchoMode = "Mirror" | "ReplayLast" | "Autonomous"

export type Effect = {
	kind: EffectKind,
	-- Projectile
	speed: number?,
	radius: number?,
	count: number?, -- Projectile: projéteis; Summon: clones
	pierce: number?,
	spread: number?, -- graus entre projéteis/feixes quando count > 1
	-- Projectile com o stat "Spiral": o disparo vira um anel que orbita o lançador.
	orbitRadius: number?, -- distância ao lançador (studs); escala com "AreaOfEffect"
	orbitTurnsPerSecond: number?, -- voltas por segundo
	orbitDuration: number?, -- tempo de vida do anel (s); escala com "Duration"
	-- MeleeArea
	offset: number?,
	-- Beam (comprimento = def.range)
	width: number?, -- largura do feixe (studs), escala com "AreaOfEffect"
	widthEndMultiplier: number?, -- a largura no fim da janela ÷ ao disparar (nil = 1: não se alarga)
	duration: number?, -- Beam: janela de disparo (s); Summon: vida dos clones (s)
	sweepDegrees: number?, -- Beam com o stat "Spiral": giro total durante a janela
	repeatDelay: number?, -- intervalo entre disparos extras ("RepeatCount")
	-- FlickerStrike
	behindOffset: number?, -- distância atrás do alvo onde o lançador aparece
	splashRadius: number?, -- raio do golpe em área ao redor do alvo, escala com "AreaOfEffect"
	splashDamageMore: number?, -- "More" de dano do respingo (−0.5 = metade)
	-- Summon
	formationRadius: number?, -- distância dos clones ao lançador
	damageMore: number?, -- "More" de dano das técnicas repetidas pelos clones
}

-- Desbloqueio por pontos (Progression/UnlockRules): nível mínimo e custo em pontos.
-- O kit inicial da classe já vem possuído e não gasta pontos.
export type UnlockReq = {
	level: number,
	cost: number,
}

-- Carga (castType "Charge"): segurar carrega, soltar dispara (§ plano dias 5–6).
export type ChargeParams = {
	minTime: number, -- soltar antes disso cancela sem custo
	fullTime: number, -- carga total (segura no máximo depois disso)
	minMultiplier: number, -- dano com carga mínima
	maxMultiplier: number, -- dano com carga total
	moveSpeedMultiplier: number, -- velocidade de andar enquanto carrega
	-- Frações da carga total em que ela sobe de estágio ({ 0.4, 0.75 } = 3 estágios), em ordem. Só para
	-- desenhar e tremer a câmera: o dano segue contínuo (ChargeRules.multiplier).
	stages: { number }?,
}

export type TechniqueDef = {
	id: string,
	displayNameKey: string,
	descriptionKey: string,
	tags: { Types.Tag },
	damageType: Types.DamageType,
	baseDamage: number,
	energyCost: number,
	cooldown: number,
	range: number, -- alcance de mira (auto-mira no mobile, distância do projétil/feixe/salto)
	castType: CastType,
	effect: Effect,
	charge: ChargeParams?, -- obrigatório quando castType = "Charge"
	unlock: UnlockReq,
	repeatableByEcho: boolean?, -- nil = true; o próprio Eco Fantasma é false
	miniTreeId: string?, -- futuro (mini-árvore por técnica)
}

-- Suportes que mudam o COMPORTAMENTO da técnica (ex.: Canhão vira canalização contínua).
-- MVP: só o formato e a fusão no SupportResolver; nenhum suporte usa ainda.
export type SupportOverrides = {
	castType: CastType?,
	echoMode: EchoMode?,
}

export type SupportDef = {
	id: string,
	displayNameKey: string,
	descriptionKey: string,
	requiredTags: { Types.Tag }, -- basta UMA (TagMatcher.hasAny); vazio = qualquer técnica
	excludedTags: { Types.Tag }?,
	modifiers: { Types.Modifier }, -- entram no ModifierStack da técnica suportada
	costMultiplier: number, -- multiplica o custo de energia
	unlock: UnlockReq,
	overrides: SupportOverrides?,
}

-- `false` = slot de suporte vazio (arrays com nil não são confiáveis nem serializáveis).
export type TechniqueInstance = {
	techniqueId: string,
	level: number,
	xp: number,
	supportSlots: { string | false },
	allocatedNodes: { string },
}

-- Barra de técnicas: slot (1..BAR_SIZE) → instância. Slots vazios ficam nil.
export type Loadout = { [number]: TechniqueInstance }

local TechniqueTypes = {
	BAR_SIZE = 5,
	-- Máximo de slots de suporte que uma técnica pode ter (§3: 2 a 4).
	MAX_SUPPORT_SLOTS = 4,
	EFFECT_KINDS = table.freeze({ "Projectile", "MeleeArea", "Beam", "FlickerStrike", "Summon" } :: { EffectKind }),
	CAST_TYPES = table.freeze({ "Instant", "Channel", "Charge" } :: { CastType }),
	ECHO_MODES = table.freeze({ "Mirror", "ReplayLast", "Autonomous" } :: { EchoMode }),
}

function TechniqueTypes.newInstance(techniqueId: string, supportSlotCount: number): TechniqueInstance
	local supportSlots: { string | false } = {}
	for index = 1, supportSlotCount do
		supportSlots[index] = false
	end
	return {
		techniqueId = techniqueId,
		level = 1,
		xp = 0,
		supportSlots = supportSlots,
		allocatedNodes = {},
	}
end

-- A técnica pode ser repetida pelos clones do Eco Fantasma?
function TechniqueTypes.isRepeatableByEcho(def: TechniqueDef): boolean
	return def.repeatableByEcho ~= false
end

return TechniqueTypes
