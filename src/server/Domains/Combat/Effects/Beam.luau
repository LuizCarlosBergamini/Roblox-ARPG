--!strict
-- Estratégia de efeito "Beam" (Canhão Celeste): feixe em linha que acerta tudo no caminho.
-- Tudo passa pelo ModifierStack:
--   • "ProjectileCount" → feixes em leque (Multiplicar);
--   • "AreaOfEffect"    → largura (Área Ampliada);
--   • "Spiral"          → o feixe gira `sweepDegrees` durante a janela (Espiral);
--   • "RepeatCount"     → disparos extras a cada `repeatDelay` (Carga Dupla).
-- O multiplicador da carga já chegou como Modifier no stack do lançamento.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BeamRules = require(ReplicatedStorage.Shared.Domains.Combat.BeamRules)
local TechniqueRules = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueRules)
local BeamSim = require(script.Parent.Parent.BeamSim)
local EffectTypes = require(script.Parent.EffectTypes)

local function round(value: number): number
	return math.floor(value + 0.5)
end

local function cast(context: EffectTypes.CastContext)
	local def = context.def
	local effect = def.effect
	local stack = context.stack
	local tags = def.tags

	local count = math.max(1, round(TechniqueRules.effectStat(stack, tags, "ProjectileCount", 1)))
	local width = math.max(0, TechniqueRules.effectStat(stack, tags, "AreaOfEffect", effect.width or 1))
	local spiral = math.max(0, TechniqueRules.effectStat(stack, tags, "Spiral", 0))
	local repeats = math.max(0, round(TechniqueRules.effectStat(stack, tags, "RepeatCount", 0)))
	local duration = effect.duration or 0.3

	local hit = EffectTypes.hitSpec(context)
	for firing = 0, repeats do
		for _, direction in BeamRules.directions(context.direction, count, effect.spread or 0) do
			BeamSim.fire(context.caster, def.id, hit, {
				origin = context.origin,
				direction = direction,
				length = def.range,
				width = width,
				duration = duration,
				sweepDegrees = (effect.sweepDegrees or 0) * spiral,
				delay = firing * (effect.repeatDelay or duration),
			})
		end
	end
end

return { cast = cast } :: EffectTypes.Effect
