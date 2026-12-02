--!strict
-- Estratégia de efeito "Projectile": dispara ProjectileCount projéteis em leque.
-- Count, Pierce, ProjectileSpeed e Spiral passam pelo ModifierStack (suportes como
-- Multiplicar e Espiral só adicionam Modifiers; nada muda aqui). O leque vem de
-- EffectGeometry.projectilePlan, a mesma conta que o cliente usa para desenhar o próprio
-- lançamento na hora.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local EffectGeometry = require(ReplicatedStorage.Shared.Domains.Techniques.EffectGeometry)
local EffectTypes = require(script.Parent.EffectTypes)
local ProjectileSim = require(script.Parent.Parent.ProjectileSim)

local function cast(context: EffectTypes.CastContext)
	local def = context.def
	local plan = EffectGeometry.projectilePlan(def, context.stack, context.direction)
	local hit = EffectTypes.hitSpec(context)
	local rewindLag = EffectTypes.rewindLag(context)
	for _, direction in plan.directions do
		ProjectileSim.launch(context.caster, def.id, hit, context.origin, direction, {
			speed = plan.speed,
			range = def.range,
			radius = plan.radius,
			pierce = plan.pierce,
			spiral = plan.spiral,
			rewindLag = rewindLag,
			castId = context.castId,
		})
	end
end

return { cast = cast } :: EffectTypes.Effect
