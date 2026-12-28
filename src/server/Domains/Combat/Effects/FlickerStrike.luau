--!strict
-- Estratégia de efeito "FlickerStrike" (Passo Relâmpago): some, reaparece atrás do inimigo
-- mais perto da mira (FlickerRules), golpeia ele e explode em área ao redor (dano reduzido).
--   • sem inimigo no alcance → `check` recusa com "NoTarget" (nada é gasto);
--   • clone do Eco Fantasma (`echoIndex`) pega outro alvo e não move o personagem;
--   • o raio da explosão passa por "AreaOfEffect" (Área Ampliada).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local HitShapes = require(ReplicatedStorage.Shared.Domains.Combat.HitShapes)
local ModifierStack = require(ReplicatedStorage.Shared.Domains.Combat.ModifierStack)
local FlickerRules = require(ReplicatedStorage.Shared.Domains.Techniques.FlickerRules)
local TechniqueModifiers = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueModifiers)
local TechniqueRules = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueRules)
local CombatQuery = require(script.Parent.Parent.CombatQuery)
local CombatService = require(script.Parent.Parent.CombatService)
local MovementService = require(script.Parent.Parent.Parent.Movement.MovementService)
local EffectTypes = require(script.Parent.EffectTypes)

-- Distância mínima da parede ao reaparecer (não entrar nela).
local WALL_MARGIN = 1.5
-- Caixa testada no ponto de chegada, centrada no HumanoidRootPart: o "miolo" do corpo (tronco),
-- sem encostar no chão (~HipHeight abaixo). Braços raspando não arremessam; tronco dentro, sim.
local BODY_CHECK_SIZE = Vector3.new(2.5, 3, 2.5)

local function pickTarget(context: EffectTypes.CastContext): CombatQuery.Target?
	-- Clone n pega o (n+1)º mais perto da mira: o 1º é do lançador.
	local nth = (context.echoIndex or 0) + 1
	local picked = FlickerRules.pickTargets(
		context.aimPoint,
		context.origin,
		CombatQuery.targets(context.caster.team, context.rewindTime),
		context.def.range,
		nth
	)
	return picked[nth]
end

local function check(context: EffectTypes.CastContext): (boolean, string?)
	if pickTarget(context) == nil then
		return false, "NoTarget"
	end
	return true
end

-- Encosta antes de uma parede entre o alvo e o ponto.
local function clampToWall(targetPosition: Vector3, spot: Vector3): Vector3
	local fromTarget = Vector3.new(targetPosition.X, spot.Y, targetPosition.Z)
	local delta = spot - fromTarget
	local wall = CombatQuery.wallDistance(fromTarget, delta)
	if wall and delta.Magnitude > 0 then
		return fromTarget + delta.Unit * math.max(0, wall - WALL_MARGIN)
	end
	return spot
end

-- Algum corpo sólido (monstro, outro jogador, objeto) ocupa o lugar do personagem em `spot`?
local function occupied(character: Instance, spot: Vector3, size: Vector3): boolean
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	params.RespectCanCollide = true
	params.MaxParts = 1
	return #workspace:GetPartBoundsInBox(CFrame.new(spot), size, params) > 0
end

-- Onde reaparecer: atrás do alvo, ou no primeiro ponto livre em volta dele (FlickerRules).
-- Clones não ocupam espaço, então ficam sempre com o ponto de trás.
local function landingSpot(context: EffectTypes.CastContext, targetPosition: Vector3): Vector3
	local offset = context.def.effect.behindOffset or 0
	local candidates = FlickerRules.landingCandidates(context.origin, targetPosition, offset, context.direction)
	local character = context.caster.model
	if context.echoIndex ~= nil or not character then
		return clampToWall(targetPosition, candidates[1])
	end
	for _, candidate in candidates do
		local spot = clampToWall(targetPosition, candidate)
		if not occupied(character, spot, BODY_CHECK_SIZE) then
			return spot
		end
	end
	return clampToWall(targetPosition, candidates[1])
end

local function cast(context: EffectTypes.CastContext)
	local picked = pickTarget(context)
	local target = picked and CombatService.get(picked.id)
	if not picked or not target then
		return
	end
	local def = context.def
	local effect = def.effect
	local caster = context.caster
	-- Quem e o que acerta vem do mundo que o jogador via (`picked.position`, com rewind); onde o
	-- personagem de verdade aparece é junto do monstro de agora, para não cair no vazio nem
	-- dentro de outro corpo onde o monstro já não está.
	local landingTarget = target.getPosition()
	local destination = landingSpot(context, landingTarget)

	-- Só o personagem de verdade se move; o clone "salta" só no visual (FlickerStruck).
	local player = caster.player
	local lookAt = Vector3.new(landingTarget.X, destination.Y, landingTarget.Z)
	local root = caster.root
	if context.echoIndex == nil and root then
		local from = root.Position
		root.CFrame = CFrame.lookAt(destination, lookAt)
		root.AssemblyLinearVelocity = Vector3.zero
		if player then
			MovementService.teleported(player, from)
		end
	end

	-- Golpe principal no alvo; explosão menor ao redor dele.
	CombatService.dealHit(caster, target, EffectTypes.hitSpec(context))
	local splashStack = ModifierStack.new(context.stack.modifiers)
	splashStack:add(TechniqueModifiers.flickerSplash(effect.splashDamageMore or 0))
	local splashHit = EffectTypes.hitSpec(context, splashStack)
	local radius =
		math.max(0, TechniqueRules.effectStat(context.stack, def.tags, "AreaOfEffect", effect.splashRadius or 0))
	for _, other in CombatService.hostilesOf(caster.team) do
		if
			other ~= target
			and HitShapes.inSphere(picked.position, radius, EffectTypes.positionOf(context, other), other.hitRadius)
		then
			CombatService.dealHit(caster, other, splashHit)
		end
	end

	Net.fireNear(destination, Remotes.events.FlickerStruck, {
		casterId = caster.id,
		techniqueId = def.id,
		echoIndex = context.echoIndex,
		from = context.origin,
		to = destination,
		lookAt = lookAt,
		damageType = context.damageType,
	})
end

return { check = check, cast = cast } :: EffectTypes.Effect
