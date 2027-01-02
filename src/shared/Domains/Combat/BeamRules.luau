--!strict
-- Geometria pura de feixes (Onda Celeste). Tudo no plano XZ (HitShapes).
--   • `directions`: N feixes em leque centrados na mira (suporte Multiplicar);
--   • `sweepDirection`: feixe girando durante a janela de disparo (suporte Espiral);
--   • `widthAt`: largura do feixe em cada instante (ele se alarga enquanto dispara);
--   • `hitsAt`: quem o feixe toca num instante, com o giro e a largura dele. É o que o servidor julga
--     (BeamSim) e o que o cliente mostra na hora (OwnCastPredictor);
--   • `hits`: alvos dentro da faixa do feixe, cortada pela parede; cada alvo uma vez.
local HitShapes = require(script.Parent.HitShapes)

export type Target = { id: number, position: Vector3, radius: number }

export type Beam = {
	origin: Vector3,
	direction: Vector3, -- unitário, plano XZ; no instante do disparo
	length: number,
	width: number, -- largura total ao disparar (studs)
	widthEnd: number, -- largura total no fim da janela; igual a `width` = não muda
	duration: number,
	sweepDegrees: number,
}

local BeamRules = {}

local function rotateY(direction: Vector3, radians: number): Vector3
	return CFrame.fromAxisAngle(Vector3.yAxis, radians):VectorToWorldSpace(direction)
end

-- Direções de `count` feixes separados por `spreadDegrees`, centrados em `aim` (unitário, XZ).
function BeamRules.directions(aim: Vector3, count: number, spreadDegrees: number): { Vector3 }
	local result: { Vector3 } = {}
	local n = math.max(1, math.floor(count))
	local spread = math.rad(spreadDegrees)
	for index = 1, n do
		table.insert(result, rotateY(aim, (index - (n + 1) / 2) * spread))
	end
	return result
end

-- Direção do feixe `elapsed` segundos após o disparo, girando `sweepDegrees` ao longo de
-- `duration` (0 graus = não gira). Antes de 0 e depois do fim, fica nas pontas.
function BeamRules.sweepDirection(base: Vector3, elapsed: number, duration: number, sweepDegrees: number): Vector3
	if sweepDegrees == 0 or duration <= 0 then
		return base
	end
	local progress = math.clamp(elapsed / duration, 0, 1)
	return rotateY(base, math.rad(sweepDegrees) * progress)
end

-- Largura total do feixe `elapsed` segundos após o disparo: de `width` a `widthEnd` ao longo de
-- `duration`. Antes de 0 e depois do fim, fica nas pontas.
function BeamRules.widthAt(width: number, widthEnd: number, elapsed: number, duration: number): number
	local progress = if duration > 0 then math.clamp(elapsed / duration, 0, 1) else 1
	return math.max(0, width + (widthEnd - width) * progress)
end

-- Alvos tocados pelo feixe de `origin` na `direction` por `length` (ou até `wallDistance`),
-- com largura total `width`. Ignora e marca os ids em `alreadyHit` (um acerto por alvo).
function BeamRules.hits(
	origin: Vector3,
	direction: Vector3,
	length: number,
	width: number,
	targets: { Target },
	wallDistance: number?,
	alreadyHit: { [number]: boolean }
): { number }
	local reach = math.max(0, if wallDistance then math.min(length, wallDistance) else length)
	local a = HitShapes.flat(origin)
	local b = a + HitShapes.flat(direction).Unit * reach
	local halfWidth = math.max(0, width) / 2
	local result: { number } = {}
	for _, target in targets do
		if not alreadyHit[target.id] then
			if HitShapes.segmentHitsSphere(a, b, target.position, halfWidth + target.radius) then
				alreadyHit[target.id] = true
				table.insert(result, target.id)
			end
		end
	end
	return result
end

-- Alvos que o feixe passa a tocar `elapsed` segundos após o disparo. `wallDistance`: parede na direção
-- dele NESSE instante (sweepDirection). Marca em `alreadyHit`, como `hits`.
function BeamRules.hitsAt(
	beam: Beam,
	elapsed: number,
	targets: { Target },
	wallDistance: number?,
	alreadyHit: { [number]: boolean }
): { number }
	return BeamRules.hits(
		beam.origin,
		BeamRules.sweepDirection(beam.direction, elapsed, beam.duration, beam.sweepDegrees),
		beam.length,
		BeamRules.widthAt(beam.width, beam.widthEnd, elapsed, beam.duration),
		targets,
		wallDistance,
		alreadyHit
	)
end

return BeamRules
