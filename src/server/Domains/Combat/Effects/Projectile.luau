--!strict
-- Estratégia de efeito "Projectile": dispara ProjectileCount projéteis em leque.
-- Count, Pierce e ProjectileSpeed passam pelo ModifierStack (suportes como Multiplicar
-- só adicionam Modifiers; nada muda aqui).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TechniqueRules = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueRules)
local EffectTypes = require(script.Parent.EffectTypes)
local ProjectileSim = require(script.Parent.Parent.ProjectileSim)

local function cast(context: EffectTypes.CastContext)
	local def = context.def
	local effect = def.effect
	local stack = context.stack
	local tags = def.tags

	local count =
		math.max(1, math.floor(TechniqueRules.effectStat(stack, tags, "ProjectileCount", effect.count or 1) + 0.5))
	local pierce = math.max(0, math.floor(TechniqueRules.effectStat(stack, tags, "Pierce", effect.pierce or 0) + 0.5))
	local speed = math.max(1, TechniqueRules.effectStat(stack, tags, "ProjectileSpeed", effect.speed or 60))
	local spread = math.rad(effect.spread or 0)

	local hit = { baseDamage = def.baseDamage, damageType = def.damageType, tags = def.tags }
	for index = 1, count do
		-- Leque centrado na direção da mira.
		local angle = (index - (count + 1) / 2) * spread
		local direction = CFrame.fromAxisAngle(Vector3.yAxis, angle):VectorToWorldSpace(context.direction)
		ProjectileSim.launch(
			context.caster,
			def.id,
			hit,
			context.origin,
			direction,
			speed,
			def.range,
			effect.radius or 1,
			pierce
		)
	end
end

return cast
