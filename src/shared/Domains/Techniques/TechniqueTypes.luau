--!strict
-- Tipos de técnica (CLAUDE.md §10). `TechniqueDef` é dado fixo; `TechniqueInstance` é do
-- jogador (nível, XP, slots de suporte, nós da mini-árvore). Os dois nunca se misturam (§3).
local Types = require(script.Parent.Parent.Parent.Core.Types)

export type CastType = "Instant" | "Channel" | "Charge"

-- Cada tipo de efeito tem uma estratégia no servidor (server/Domains/Combat/Effects/<kind>).
export type EffectKind = "Projectile" | "MeleeArea"

export type Effect = {
	kind: EffectKind,
	-- Projectile
	speed: number?,
	radius: number?,
	count: number?,
	pierce: number?,
	spread: number?, -- graus entre projéteis quando count > 1
	-- MeleeArea
	offset: number?,
}

export type TechniqueDef = {
	id: string,
	displayNameKey: string,
	tags: { Types.Tag },
	damageType: Types.DamageType,
	baseDamage: number,
	energyCost: number,
	cooldown: number,
	range: number, -- alcance de mira (auto-mira no mobile, distância do projétil)
	castType: CastType,
	effect: Effect,
	miniTreeId: string?, -- futuro (mini-árvore por técnica)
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
	EFFECT_KINDS = table.freeze({ "Projectile", "MeleeArea" } :: { EffectKind }),
	CAST_TYPES = table.freeze({ "Instant", "Channel", "Charge" } :: { CastType }),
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

return TechniqueTypes
