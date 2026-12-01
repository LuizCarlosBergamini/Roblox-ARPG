--!strict
-- Estratégia de efeito "Projectile": dispara ProjectileCount projéteis em leque.
-- Count, Pierce, ProjectileSpeed e Spiral passam pelo ModifierStack (suportes como
-- Multiplicar e Espiral só adicionam Modifiers; nada muda aqui).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ProjectileRules = require(ReplicatedStorage.Shared.Domains.Combat.ProjectileRules)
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

	-- Espiral: a intensidade do stat escala a amplitude definida pela técnica.
	local spiralIntensity = TechniqueRules.effectStat(stack, tags, "Spiral", 0)
	local spiral: ProjectileRules.Spiral? = if spiralIntensity > 0
		then {
			amplitude = (effect.spiralAmplitude or 0) * spiralIntensity,
			wavelength = effect.spiralWavelength or 1,
		}
		else nil

	local hit = EffectTypes.hitSpec(context)
	local rewindLag = EffectTypes.rewindLag(context)
	for index = 1, count do
		-- Leque centrado na direção da mira.
		local angle = (index - (count + 1) / 2) * spread
		local direction = CFrame.fromAxisAngle(Vector3.yAxis, angle):VectorToWorldSpace(context.direction)
		ProjectileSim.launch(context.caster, def.id, hit, context.origin, direction, {
			speed = speed,
			range = def.range,
			radius = effect.radius or 1,
			pierce = pierce,
			spiral = spiral,
			rewindLag = rewindLag,
		})
	end
end

return { cast = cast } :: EffectTypes.Effect
