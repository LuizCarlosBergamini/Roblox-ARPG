--!strict
-- Estratégia de efeito "Beam" (Onda Celeste): feixe em linha que acerta tudo no caminho.
-- Tudo passa pelo ModifierStack:
--   • "ProjectileCount" → feixes em leque (Multiplicar);
--   • "AreaOfEffect"    → largura, do disparo ao fim (Área Ampliada);
--   • "Spiral"          → o feixe gira `sweepDegrees` durante a janela (Espiral);
--   • "RepeatCount"     → disparos extras a cada `repeatDelay` (Carga Dupla).
-- O multiplicador da carga já chegou como Modifier no stack do lançamento.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BeamRules = require(ReplicatedStorage.Shared.Domains.Combat.BeamRules)
local EffectGeometry = require(ReplicatedStorage.Shared.Domains.Techniques.EffectGeometry)
local BeamSim = require(script.Parent.Parent.BeamSim)
local EffectTypes = require(script.Parent.EffectTypes)

local function cast(context: EffectTypes.CastContext)
	local def = context.def
	local effect = def.effect
	local shape = EffectGeometry.beamShape(def, context.stack)

	local hit = EffectTypes.hitSpec(context)
	local rewindLag = EffectTypes.rewindLag(context)
	for firing = 0, shape.repeats do
		for _, direction in BeamRules.directions(context.direction, shape.count, effect.spread or 0) do
			BeamSim.fire(context.caster, def.id, hit, {
				origin = context.origin,
				direction = direction,
				length = def.range,
				width = shape.width,
				widthEnd = shape.widthEnd,
				duration = shape.duration,
				sweepDegrees = (effect.sweepDegrees or 0) * shape.spiral,
				delay = firing * (effect.repeatDelay or shape.duration),
				rewindLag = rewindLag,
				castId = context.castId,
			})
		end
	end
end

return { cast = cast } :: EffectTypes.Effect
