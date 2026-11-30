--!strict
-- Geometria pura de acerto. O jogo é visto de cima, então tudo é medido no plano XZ
-- (diferença de altura entre personagens/monstros não faz um golpe errar).
local HitShapes = {}

function HitShapes.flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Ponto (com raio próprio) dentro da esfera, borda incluída.
function HitShapes.inSphere(center: Vector3, radius: number, point: Vector3, pointRadius: number?): boolean
	local distance = (HitShapes.flat(point) - HitShapes.flat(center)).Magnitude
	return distance <= radius + (pointRadius or 0)
end

-- Ponto (com raio próprio) dentro da faixa de meia-largura `radius` ao longo do segmento a→b
-- (cápsula no plano), borda incluída. Segmento de comprimento zero = círculo em `a`.
function HitShapes.inSegment(a: Vector3, b: Vector3, radius: number, point: Vector3, pointRadius: number?): boolean
	local start = HitShapes.flat(a)
	local d = HitShapes.flat(b) - start
	local p = HitShapes.flat(point) - start
	local lengthSquared = d:Dot(d)
	local t = if lengthSquared > 0 then math.clamp(p:Dot(d) / lengthSquared, 0, 1) else 0
	return (p - d * t).Magnitude <= radius + (pointRadius or 0)
end

-- Primeiro contato do segmento a→b com a esfera: fração t ∈ [0, 1], ou nil.
-- Se `a` já está dentro, o contato é imediato (t = 0).
function HitShapes.segmentHitsSphere(a: Vector3, b: Vector3, center: Vector3, radius: number): number?
	local start = HitShapes.flat(a)
	local d = HitShapes.flat(b) - start
	local f = start - HitShapes.flat(center)
	local c = f:Dot(f) - radius * radius
	if c <= 0 then
		return 0
	end
	local aa = d:Dot(d)
	if aa == 0 then
		return nil
	end
	local bq = 2 * f:Dot(d)
	local discriminant = bq * bq - 4 * aa * c
	if discriminant < 0 then
		return nil
	end
	local t = (-bq - math.sqrt(discriminant)) / (2 * aa)
	if t >= 0 and t <= 1 then
		return t
	end
	return nil
end

return HitShapes
