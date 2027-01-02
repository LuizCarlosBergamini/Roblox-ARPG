--!strict
-- Geometria dos efeitos instantâneos (MeleeArea e Beam), fonte única para o servidor (que julga o
-- golpe) e o cliente (que mostra o acerto na hora, antes da confirmação — CLAUDE.md §15). Tudo
-- puro e sem rede. O servidor sempre decide; o cliente só usa isto para o feedback imediato.
local BeamRules = require(script.Parent.Parent.Combat.BeamRules)
local HitShapes = require(script.Parent.Parent.Combat.HitShapes)
local ModifierStack = require(script.Parent.Parent.Combat.ModifierStack)
local ProjectileRules = require(script.Parent.Parent.Combat.ProjectileRules)
local TechniqueRules = require(script.Parent.TechniqueRules)
local TechniqueTypes = require(script.Parent.TechniqueTypes)

export type Target = { id: number, position: Vector3, radius: number }

-- Forma de um feixe já com os suportes aplicados (Multiplicar, Área Ampliada, Espiral, Carga Dupla).
export type BeamShape = {
	count: number,
	width: number, -- studs, ao disparar
	widthEnd: number, -- studs, no fim da janela (BeamRules.widthAt)
	spiral: number,
	repeats: number,
	duration: number,
}

-- Projéteis já com os suportes (Multiplicar, Espiral, perfuração, velocidade): o servidor lança
-- estes e o cliente desenha os mesmos na hora (previsão do próprio lançamento). Em leque, ou, com
-- Espiral, em anel: as lâminas nascem espaçadas em 360°/N e giram em torno do lançador.
export type ProjectilePlan = {
	speed: number,
	pierce: number,
	radius: number,
	orbit: ProjectileRules.Orbit?, -- só com Espiral (raio e duração passam por AreaOfEffect e Duration)
	directions: { Vector3 }, -- unitárias: leque centrado na mira, ou ponto de partida de cada lâmina do anel
}

local EffectGeometry = {}

local function round(value: number): number
	return math.floor(value + 0.5)
end

-- Esfera do golpe em área à frente do lançador: centro e raio (raio passa por "AreaOfEffect").
function EffectGeometry.meleeSphere(
	def: TechniqueTypes.TechniqueDef,
	stack: ModifierStack.ModifierStack,
	origin: Vector3,
	direction: Vector3
): (Vector3, number)
	local effect = def.effect
	local radius = math.max(0, TechniqueRules.effectStat(stack, def.tags, "AreaOfEffect", effect.radius or 5))
	return origin + direction * (effect.offset or 0), radius
end

function EffectGeometry.beamShape(def: TechniqueTypes.TechniqueDef, stack: ModifierStack.ModifierStack): BeamShape
	local effect = def.effect
	local tags = def.tags
	local width = math.max(0, TechniqueRules.effectStat(stack, tags, "AreaOfEffect", effect.width or 1))
	return {
		count = math.max(1, round(TechniqueRules.effectStat(stack, tags, "ProjectileCount", 1))),
		width = width,
		widthEnd = width * math.max(0, effect.widthEndMultiplier or 1),
		spiral = math.max(0, TechniqueRules.effectStat(stack, tags, "Spiral", 0)),
		repeats = math.max(0, round(TechniqueRules.effectStat(stack, tags, "RepeatCount", 0))),
		duration = effect.duration or 0.3,
	}
end

function EffectGeometry.projectilePlan(
	def: TechniqueTypes.TechniqueDef,
	stack: ModifierStack.ModifierStack,
	direction: Vector3
): ProjectilePlan
	local effect = def.effect
	local tags = def.tags
	local count = math.max(1, round(TechniqueRules.effectStat(stack, tags, "ProjectileCount", effect.count or 1)))
	local spread = math.rad(effect.spread or 0)
	-- Espiral (stat > 0): o leque vira um anel orbitando o lançador. Raio e duração são stats, então
	-- Área Ampliada, passivas e itens futuros mexem neles pelo ModifierStack.
	local spiral = TechniqueRules.effectStat(stack, tags, "Spiral", 0) > 0
	local directions: { Vector3 } = {}
	for index = 1, count do
		local angle = if spiral then (index - 1) * 2 * math.pi / count else (index - (count + 1) / 2) * spread
		table.insert(directions, CFrame.fromAxisAngle(Vector3.yAxis, angle):VectorToWorldSpace(direction))
	end
	return {
		speed = math.max(1, TechniqueRules.effectStat(stack, tags, "ProjectileSpeed", effect.speed or 60)),
		pierce = math.max(0, round(TechniqueRules.effectStat(stack, tags, "Pierce", effect.pierce or 0))),
		radius = effect.radius or 1,
		orbit = if spiral
			then {
				radius = math.max(0, TechniqueRules.effectStat(stack, tags, "AreaOfEffect", effect.orbitRadius or 0)),
				angularSpeed = 2 * math.pi * (effect.orbitTurnsPerSecond or 0),
				duration = math.max(0, TechniqueRules.effectStat(stack, tags, "Duration", effect.orbitDuration or 0)),
			}
			else nil,
		directions = directions,
	}
end

-- Ids dos alvos que o primeiro instante do lançamento acerta (MeleeArea: a esfera; Beam: cada
-- feixe do leque na largura do disparo, sem corte por parede; o que o giro e o alargamento alcançam
-- depois é do OwnCastPredictor). Outros efeitos (projétil, salto, invocação) devolvem vazio: dependem do
-- percurso ou do alvo escolhido pelo servidor.
function EffectGeometry.previewHits(
	def: TechniqueTypes.TechniqueDef,
	stack: ModifierStack.ModifierStack,
	origin: Vector3,
	direction: Vector3,
	targets: { Target }
): { number }
	local kind = def.effect.kind
	local ids: { number } = {}
	if kind == "MeleeArea" then
		local center, radius = EffectGeometry.meleeSphere(def, stack, origin, direction)
		for _, target in targets do
			if HitShapes.inSphere(center, radius, target.position, target.radius) then
				table.insert(ids, target.id)
			end
		end
	elseif kind == "Beam" then
		local shape = EffectGeometry.beamShape(def, stack)
		local alreadyHit: { [number]: boolean } = {}
		for _, beamDirection in BeamRules.directions(direction, shape.count, def.effect.spread or 0) do
			for _, id in BeamRules.hits(origin, beamDirection, def.range, shape.width, targets, nil, alreadyHit) do
				table.insert(ids, id)
			end
		end
	end
	return ids
end

return EffectGeometry
