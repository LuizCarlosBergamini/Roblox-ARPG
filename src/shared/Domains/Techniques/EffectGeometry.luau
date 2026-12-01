--!strict
-- Geometria dos efeitos instantâneos (MeleeArea e Beam), fonte única para o servidor (que julga o
-- golpe) e o cliente (que mostra o acerto na hora, antes da confirmação — CLAUDE.md §15). Tudo
-- puro e sem rede. O servidor sempre decide; o cliente só usa isto para o feedback imediato.
local BeamRules = require(script.Parent.Parent.Combat.BeamRules)
local HitShapes = require(script.Parent.Parent.Combat.HitShapes)
local ModifierStack = require(script.Parent.Parent.Combat.ModifierStack)
local TechniqueRules = require(script.Parent.TechniqueRules)
local TechniqueTypes = require(script.Parent.TechniqueTypes)

export type Target = { id: number, position: Vector3, radius: number }

-- Forma de um feixe já com os suportes aplicados (Multiplicar, Área Ampliada, Espiral, Carga Dupla).
export type BeamShape = {
	count: number,
	width: number,
	spiral: number,
	repeats: number,
	duration: number,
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
	return {
		count = math.max(1, round(TechniqueRules.effectStat(stack, tags, "ProjectileCount", 1))),
		width = math.max(0, TechniqueRules.effectStat(stack, tags, "AreaOfEffect", effect.width or 1)),
		spiral = math.max(0, TechniqueRules.effectStat(stack, tags, "Spiral", 0)),
		repeats = math.max(0, round(TechniqueRules.effectStat(stack, tags, "RepeatCount", 0))),
		duration = effect.duration or 0.3,
	}
end

-- Ids dos alvos que o primeiro instante do lançamento acerta (MeleeArea: a esfera; Beam: cada
-- feixe do leque, sem o giro da Espiral e sem corte por parede — o cliente não tem a parede
-- do servidor). Outros efeitos (projétil, salto, invocação) devolvem vazio: dependem do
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
