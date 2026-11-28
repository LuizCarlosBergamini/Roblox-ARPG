--!strict
-- Contrato das estratégias de efeito (um ModuleScript por TechniqueTypes.EffectKind,
-- com o mesmo nome). Cada uma devolve `function(context: CastContext)`.
-- O lançador é um Combatant qualquer: jogador hoje, clone do Eco Fantasma depois.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ModifierStack = require(ReplicatedStorage.Shared.Domains.Combat.ModifierStack)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)
local CombatService = require(script.Parent.Parent.CombatService)

export type CastContext = {
	caster: CombatService.Combatant,
	def: TechniqueTypes.TechniqueDef,
	instance: TechniqueTypes.TechniqueInstance,
	origin: Vector3,
	direction: Vector3, -- unitário, no plano XZ
	stack: ModifierStack.ModifierStack,
}

export type Effect = (context: CastContext) -> ()

return {}
