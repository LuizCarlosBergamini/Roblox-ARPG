--!strict
-- Contrato das estratégias de efeito (um ModuleScript por TechniqueTypes.EffectKind,
-- com o mesmo nome). Cada uma devolve `{ check?, cast }`:
--   • `check(context)` (opcional) roda ANTES de gastar energia/recarga; devolve (false, motivo)
--     para recusar (ex.: "NoTarget" no Passo Relâmpago);
--   • `cast(context)` aplica o efeito.
-- O lançador é um Combatant qualquer; clones do Eco Fantasma lançam como o jogador, a partir
-- da própria posição (`echoIndex` = número do clone; nil = o próprio lançador).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Core.Types)
local ModifierStack = require(ReplicatedStorage.Shared.Domains.Combat.ModifierStack)
local SupportResolver = require(ReplicatedStorage.Shared.Domains.Techniques.SupportResolver)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)
local CombatService = require(script.Parent.Parent.CombatService)

export type CastContext = {
	caster: CombatService.Combatant,
	def: TechniqueTypes.TechniqueDef,
	instance: TechniqueTypes.TechniqueInstance,
	resolved: SupportResolver.Resolved,
	origin: Vector3,
	direction: Vector3, -- unitário, no plano XZ
	aimPoint: Vector3, -- ponto mirado (já limitado ao alcance)
	stack: ModifierStack.ModifierStack, -- stack do lançamento (lançador + suportes + extras)
	damageType: Types.DamageType, -- já convertido (Selo do Fogo...)
	echoIndex: number?,
}

export type Effect = {
	check: ((context: CastContext) -> (boolean, string?))?,
	cast: (context: CastContext) -> (),
}

local EffectTypes = {}

-- Golpe padrão do lançamento: dano base da técnica, tipo convertido e stack do lançamento.
function EffectTypes.hitSpec(context: CastContext, stack: ModifierStack.ModifierStack?): CombatService.HitSpec
	return {
		baseDamage = context.def.baseDamage,
		damageType = context.damageType,
		tags = context.def.tags,
		stack = stack or context.stack,
	}
end

return EffectTypes
