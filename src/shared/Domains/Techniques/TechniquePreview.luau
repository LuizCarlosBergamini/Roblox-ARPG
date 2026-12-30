--!strict
-- Prévia dos números de uma técnica com seus suportes, para os tooltips. NÃO tem conta própria:
-- resolve com o SupportResolver, calcula o dano com o DamageCalculator e a forma do efeito com o
-- EffectGeometry, as MESMAS funções que o servidor usa ao lançar (CLAUDE.md §9). Os
-- modificadores do próprio lançamento (carga, clones, explosão) vêm de TechniqueModifiers.
-- Dano é "antes das defesas do inimigo" (mitigação 0) e sem rolar crítico.
local Types = require(script.Parent.Parent.Parent.Core.Types)
local DamageCalculator = require(script.Parent.Parent.Combat.DamageCalculator)
local ModifierStack = require(script.Parent.Parent.Combat.ModifierStack)
local EffectGeometry = require(script.Parent.EffectGeometry)
local SupportResolver = require(script.Parent.SupportResolver)
local TechniqueModifiers = require(script.Parent.TechniqueModifiers)
local TechniqueRules = require(script.Parent.TechniqueRules)
local TechniqueTypes = require(script.Parent.TechniqueTypes)

export type ChargePreview = {
	minTime: number,
	fullTime: number,
	minDamage: number, -- dano por acerto com a carga mínima
	maxDamage: number, -- dano por acerto com a carga total
}

export type SplashPreview = { damage: number, radius: number }

export type EchoPreview = {
	count: number,
	duration: number,
	cloneDamage: number, -- fração do dano que cada clone causa (0.5 = metade)
	sharedSupports: { string }, -- suportes do Eco que os clones herdam
}

export type Preview = {
	techniqueId: string,
	kind: TechniqueTypes.EffectKind,
	castType: TechniqueTypes.CastType,
	damageType: Types.DamageType, -- já convertido pelos suportes
	hitDamage: number, -- por acerto, sem crítico (carga: sem carga extra, multiplicador 1)
	critDamage: number,
	critChance: number,
	hitCount: number, -- acertos num mesmo alvo se tudo acertar (0 = a técnica não causa dano)
	totalDamage: number, -- hitDamage × hitCount
	energyCost: number,
	cooldown: number,
	range: number,
	charge: ChargePreview?,
	radius: number?, -- MeleeArea: raio da esfera
	width: number?, -- Beam: largura de cada feixe ao disparar
	widthEnd: number?, -- Beam: largura no fim da janela (igual a `width` = não se alarga)
	beamCount: number?,
	beamRepeats: number?, -- disparos extras (Carga Dupla)
	sweepDegrees: number?, -- Beam com Espiral: giro total
	projectileCount: number?,
	pierce: number?,
	spiral: boolean?, -- Projectile com Espiral (anel orbitando)
	orbitRadius: number?, -- Projectile com Espiral: raio do anel (studs)
	orbitDuration: number?, -- Projectile com Espiral: tempo do anel (s)
	splash: SplashPreview?,
	echo: EchoPreview?,
	activeSupports: { string },
	inactiveSupports: { string },
}

export type SupportEffect = {
	compatible: boolean,
	before: Preview,
	after: Preview,
}

local TechniquePreview = {}

local function round(value: number): number
	return math.floor(value + 0.5)
end

local function hitPreview(
	def: TechniqueTypes.TechniqueDef,
	resolved: SupportResolver.Resolved,
	stack: ModifierStack.ModifierStack
): DamageCalculator.DamagePreview
	return DamageCalculator.preview({
		baseDamage = def.baseDamage,
		damageType = resolved.damageType,
		tags = def.tags,
		attackerStack = stack,
		mitigation = 0,
	})
end

local function withModifier(stack: ModifierStack.ModifierStack, modifier: Types.Modifier): ModifierStack.ModifierStack
	local copy = ModifierStack.new(stack.modifiers)
	copy:add(modifier)
	return copy
end

-- `baseModifiers`: nível + equipamento do jogador (PlayerModifiers.build). `chargeMultiplier`
-- (opcional, só técnica carregada): previa o dano com essa carga, como o servidor ao soltar.
function TechniquePreview.compute(
	def: TechniqueTypes.TechniqueDef,
	instance: TechniqueTypes.TechniqueInstance,
	supportDefs: SupportResolver.SupportDefs,
	baseModifiers: { Types.Modifier }?,
	chargeMultiplier: number?
): Preview
	local modifiers: { Types.Modifier } = table.clone(baseModifiers or {})
	if chargeMultiplier then
		table.insert(modifiers, TechniqueModifiers.charge(chargeMultiplier))
	end
	local resolved = SupportResolver.resolve(def, instance, supportDefs, modifiers)
	local stack = resolved.stack
	local effect = def.effect
	local hit = hitPreview(def, resolved, stack)

	local preview: Preview = {
		techniqueId = def.id,
		kind = effect.kind,
		castType = resolved.castType,
		damageType = resolved.damageType,
		hitDamage = hit.nonCrit,
		critDamage = hit.crit,
		critChance = hit.critChance,
		hitCount = 0,
		totalDamage = 0,
		energyCost = TechniqueRules.energyCost(def, resolved.costMultiplier),
		cooldown = TechniqueRules.effectiveCooldown(def, stack, resolved.tags),
		range = def.range,
		activeSupports = resolved.activeSupports,
		inactiveSupports = resolved.inactiveSupports,
	}

	if effect.kind == "Projectile" then
		local plan = EffectGeometry.projectilePlan(def, stack, Vector3.zAxis)
		preview.hitCount = #plan.directions
		preview.projectileCount = #plan.directions
		preview.pierce = plan.pierce
		preview.spiral = plan.orbit ~= nil
		if plan.orbit then
			preview.orbitRadius = plan.orbit.radius
			preview.orbitDuration = plan.orbit.duration
		end
	elseif effect.kind == "Beam" then
		local shape = EffectGeometry.beamShape(def, stack)
		preview.hitCount = shape.count * (shape.repeats + 1)
		preview.width = shape.width
		preview.widthEnd = shape.widthEnd
		preview.beamCount = shape.count
		preview.beamRepeats = shape.repeats
		preview.sweepDegrees = (effect.sweepDegrees or 0) * shape.spiral
	elseif effect.kind == "MeleeArea" then
		local _, radius = EffectGeometry.meleeSphere(def, stack, Vector3.zero, Vector3.zAxis)
		preview.hitCount = 1
		preview.radius = radius
	elseif effect.kind == "FlickerStrike" then
		preview.hitCount = 1
		local splashStack = withModifier(stack, TechniqueModifiers.flickerSplash(effect.splashDamageMore or 0))
		preview.splash = {
			damage = hitPreview(def, resolved, splashStack).nonCrit,
			radius = math.max(0, TechniqueRules.effectStat(stack, def.tags, "AreaOfEffect", effect.splashRadius or 0)),
		}
	elseif effect.kind == "Summon" then
		local damageMore = effect.damageMore or 0
		preview.echo = {
			count = math.max(1, round(TechniqueRules.effectStat(stack, def.tags, "MinionCount", effect.count or 1))),
			duration = math.max(0, TechniqueRules.effectStat(stack, def.tags, "Duration", effect.duration or 0)),
			cloneDamage = math.max(0, 1 + damageMore),
			sharedSupports = resolved.activeSupports,
		}
	end
	if def.baseDamage <= 0 then
		preview.hitCount = 0
	end
	preview.totalDamage = preview.hitDamage * preview.hitCount

	local charge = def.charge
	if charge and resolved.castType == "Charge" then
		-- Dano nas duas pontas da carga: o stack sem carga + o modificador de cada multiplicador.
		local base = if chargeMultiplier
			then SupportResolver.resolve(def, instance, supportDefs, baseModifiers)
			else resolved
		local low, high = TechniqueModifiers.chargeRange(charge)
		preview.charge = {
			minTime = charge.minTime,
			fullTime = charge.fullTime,
			minDamage = hitPreview(def, base, withModifier(base.stack, TechniqueModifiers.charge(low))).nonCrit,
			maxDamage = hitPreview(def, base, withModifier(base.stack, TechniqueModifiers.charge(high))).nonCrit,
		}
	end
	return preview
end

-- Dano total do golpe inteiro para comparar builds: na técnica carregada vale a carga total.
function TechniquePreview.headlineDamage(preview: Preview): number
	local charge = preview.charge
	if charge then
		return charge.maxDamage * preview.hitCount
	end
	return preview.totalDamage
end

local function withoutSupport(
	instance: TechniqueTypes.TechniqueInstance,
	supportId: string
): TechniqueTypes.TechniqueInstance
	local slots: { string | false } = {}
	for index, id in instance.supportSlots do
		if id == supportId then
			slots[index] = false
		else
			slots[index] = id :: string | false
		end
	end
	return {
		techniqueId = instance.techniqueId,
		level = instance.level,
		xp = instance.xp,
		supportSlots = slots,
		allocatedNodes = instance.allocatedNodes,
	}
end

-- Antes → depois de um suporte numa técnica da barra. "Antes" = a técnica sem ele; "depois" =
-- com ele (os outros suportes encaixados contam nos dois). Independe de o suporte já estar no
-- slot e de haver slot livre: é o que a técnica faria com ele.
function TechniquePreview.supportEffect(
	def: TechniqueTypes.TechniqueDef,
	instance: TechniqueTypes.TechniqueInstance,
	supportId: string,
	supportDefs: SupportResolver.SupportDefs,
	baseModifiers: { Types.Modifier }?
): SupportEffect?
	local support = supportDefs[supportId]
	if not support then
		return nil
	end
	local stripped = withoutSupport(instance, supportId)
	local with = withoutSupport(instance, supportId)
	table.insert(with.supportSlots, supportId)
	return {
		compatible = SupportResolver.isCompatible(support, def),
		before = TechniquePreview.compute(def, stripped, supportDefs, baseModifiers),
		after = TechniquePreview.compute(def, with, supportDefs, baseModifiers),
	}
end

return TechniquePreview
