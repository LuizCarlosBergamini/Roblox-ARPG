--!strict
-- Contas puras de mira (testáveis): cursor no chão (PC), auto-mira no inimigo mais
-- próximo (toque sem arrastar) e joystick de mira na tela (toque com arrasto).
local AimMath = {}

local MIN_LENGTH = 1e-3
local DEFAULT_DIRECTION = Vector3.new(0, 0, -1)

-- Vetor no plano XZ, unitário; nil se curto demais.
function AimMath.flatUnit(v: Vector3): Vector3?
	local flat = Vector3.new(v.X, 0, v.Z)
	if flat.Magnitude < MIN_LENGTH then
		return nil
	end
	return flat.Unit
end

-- Onde o raio (origem, direção) cruza o plano horizontal y = planeY; nil se nunca cruza.
function AimMath.groundPoint(rayOrigin: Vector3, rayDirection: Vector3, planeY: number): Vector3?
	if math.abs(rayDirection.Y) < 1e-6 then
		return nil
	end
	local t = (planeY - rayOrigin.Y) / rayDirection.Y
	if t < 0 then
		return nil
	end
	return rayOrigin + rayDirection * t
end

-- Direção de `from` até `point`; sem ponto útil, para onde o personagem olha; nunca NaN.
function AimMath.aimDirection(from: Vector3, point: Vector3?, fallbackLook: Vector3): Vector3
	if point then
		local direction = AimMath.flatUnit(point - from)
		if direction then
			return direction
		end
	end
	return AimMath.flatUnit(fallbackLook) or DEFAULT_DIRECTION
end

-- Índice e posição do candidato mais próximo (no plano) dentro de `range`.
function AimMath.nearestInRange(from: Vector3, candidates: { Vector3 }, range: number): (number?, Vector3?)
	local bestIndex, bestPosition, bestDistance = nil, nil, math.huge
	for index, position in candidates do
		local offset = position - from
		local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
		if distance <= range and distance < bestDistance then
			bestIndex, bestPosition, bestDistance = index, position, distance
		end
	end
	return bestIndex, bestPosition
end

-- Joystick de mira: deslocamento do dedo desde onde apertou, limitado ao anel.
-- Devolve (deslocamento do knob em pixels, está mirando?). Dentro da zona morta = toque simples.
function AimMath.stickVector(
	pressPosition: Vector2,
	currentPosition: Vector2,
	maxRadius: number,
	deadZone: number
): (Vector2, boolean)
	local offset = currentPosition - pressPosition
	local length = offset.Magnitude
	local aiming = length >= deadZone and length > 0
	if length > maxRadius and length > 0 then
		offset = offset.Unit * maxRadius
	end
	return offset, aiming
end

-- Converte o joystick (x para a direita, y para BAIXO, como na tela) numa direção no mundo,
-- relativa à câmera: "para cima na tela" = para frente da câmera, achatado no chão.
-- `cameraYaw` em graus, mesma convenção de CameraMath.offset.
function AimMath.stickToWorld(stick: Vector2, cameraYaw: number): Vector3
	local yaw = math.rad(cameraYaw)
	local forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	local right = Vector3.new(-forward.Z, 0, forward.X)
	local world = right * stick.X + forward * -stick.Y
	return AimMath.flatUnit(world) or forward
end

-- O que fazer ao encerrar uma mira por toque. Carga: sempre solta (o servidor encerra a carga, mesmo
-- cancelada). Instantânea: lança ao soltar o dedo; cancelada (morreu, voltou do app, janela sem
-- foco) não lança nada.
export type AimEnd = "Release" | "Cast" | "None"

function AimMath.aimEnd(charging: boolean, cancelled: boolean): AimEnd
	if charging then
		return "Release"
	end
	return if cancelled then "None" else "Cast"
end

return AimMath
