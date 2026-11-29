--!strict
-- Estratégia de efeito "Summon" (Eco Fantasma): invoca clones que repetem as técnicas do
-- lançador (EchoSystem). Quantidade e duração passam pelo ModifierStack ("MinionCount",
-- "Duration"); os suportes encaixados no Eco valem para o que os clones lançam.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TechniqueRules = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueRules)
local EchoSystem = require(script.Parent.Parent.Parent.Techniques.EchoSystem)
local EffectTypes = require(script.Parent.EffectTypes)

local function cast(context: EffectTypes.CastContext)
	local def = context.def
	local effect = def.effect
	local stack = context.stack
	local count =
		math.max(1, math.floor(TechniqueRules.effectStat(stack, def.tags, "MinionCount", effect.count or 1) + 0.5))
	local duration = math.max(0, TechniqueRules.effectStat(stack, def.tags, "Duration", effect.duration or 0))
	EchoSystem.summon(
		context.caster,
		def.id,
		count,
		duration,
		effect.formationRadius or 4,
		effect.damageMore or 0,
		context.resolved.supportModifiers
	)
end

return { cast = cast } :: EffectTypes.Effect
