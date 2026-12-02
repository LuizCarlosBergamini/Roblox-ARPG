--!strict
-- Estratégia de efeito "MeleeArea": acerta todos os inimigos numa esfera à frente do lançador.
-- O raio passa por "AreaOfEffect" no ModifierStack (suporte Área Ampliada só adiciona Modifier).
-- A esfera vem de EffectGeometry (a mesma conta do feedback imediato do cliente); cada alvo é
-- julgado onde o jogador o via (rewind, EffectTypes.positionOf).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HitShapes = require(ReplicatedStorage.Shared.Domains.Combat.HitShapes)
local EffectGeometry = require(ReplicatedStorage.Shared.Domains.Techniques.EffectGeometry)
local CombatService = require(script.Parent.Parent.CombatService)
local EffectTypes = require(script.Parent.EffectTypes)

local function cast(context: EffectTypes.CastContext)
	local center, radius = EffectGeometry.meleeSphere(context.def, context.stack, context.origin, context.direction)

	local hit = EffectTypes.hitSpec(context)
	for _, target in CombatService.hostilesOf(context.caster.team) do
		if HitShapes.inSphere(center, radius, EffectTypes.positionOf(context, target), target.hitRadius) then
			CombatService.dealHit(context.caster, target, hit)
		end
	end
end

return { cast = cast } :: EffectTypes.Effect
