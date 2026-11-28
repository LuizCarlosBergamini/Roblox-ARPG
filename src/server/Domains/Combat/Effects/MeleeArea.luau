--!strict
-- Estratégia de efeito "MeleeArea": acerta todos os inimigos numa esfera à frente do lançador.
-- O raio passa por "AreaOfEffect" no ModifierStack (suporte Área Ampliada só adiciona Modifier).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HitShapes = require(ReplicatedStorage.Shared.Domains.Combat.HitShapes)
local TechniqueRules = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueRules)
local CombatService = require(script.Parent.Parent.CombatService)
local EffectTypes = require(script.Parent.EffectTypes)

local function cast(context: EffectTypes.CastContext)
	local def = context.def
	local effect = def.effect
	local radius = math.max(0, TechniqueRules.effectStat(context.stack, def.tags, "AreaOfEffect", effect.radius or 5))
	local center = context.origin + context.direction * (effect.offset or 0)

	local hit = { baseDamage = def.baseDamage, damageType = def.damageType, tags = def.tags }
	for _, target in CombatService.hostilesOf(context.caster.team) do
		if HitShapes.inSphere(center, radius, target.root.Position, target.hitRadius) then
			CombatService.dealHit(context.caster, target, hit)
		end
	end
end

return cast
