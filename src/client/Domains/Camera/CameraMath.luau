--!strict
-- Contas puras da câmera isométrica (testáveis; o controlador só aplica o resultado).
local CameraConfig = require(script.Parent.CameraConfig)

type CameraConfig = CameraConfig.CameraConfig

local CameraMath = {}

function CameraMath.clampDistance(distance: number, cfg: CameraConfig): number
	return math.clamp(distance, cfg.minDistance, cfg.maxDistance)
end

-- Roda para frente (delta > 0) aproxima.
function CameraMath.applyZoom(distance: number, wheelDelta: number, cfg: CameraConfig): number
	return CameraMath.clampDistance(distance - wheelDelta * cfg.zoomStep, cfg)
end

-- Pinça: `scale` = distância nova ÷ anterior entre os dedos. Afastar os dedos (> 1) aproxima na
-- mesma proporção, então o chão acompanha os dedos. Valor inválido não mexe no zoom.
function CameraMath.pinchZoom(distance: number, scale: number, cfg: CameraConfig): number
	if not (scale > 0 and scale < math.huge) then
		return CameraMath.clampDistance(distance, cfg)
	end
	return CameraMath.clampDistance(distance / scale, cfg)
end

-- Vetor do alvo até a câmera: sobe `pitch` graus e gira `yaw` graus ao redor de Y.
function CameraMath.offset(pitchDegrees: number, yawDegrees: number, distance: number): Vector3
	local pitch = math.rad(pitchDegrees)
	local yaw = math.rad(yawDegrees)
	local horizontal = distance * math.cos(pitch)
	return Vector3.new(horizontal * math.sin(yaw), distance * math.sin(pitch), horizontal * math.cos(yaw))
end

-- `shake`: deslocamento no plano da tela (ImpactRules.shakeOffset). Só desliza, nunca gira: o que está
-- sob o cursor continua sendo o que a técnica mira.
function CameraMath.cameraCFrame(target: Vector3, cfg: CameraConfig, distance: number, shake: Vector3?): CFrame
	local steady = CFrame.lookAt(target + CameraMath.offset(cfg.pitch, cfg.yaw, distance), target)
	return if shake then steady * CFrame.new(shake) else steady
end

-- Quanto o tremor tirou do lugar, no mundo, uma câmera com essa rotação. Quem transforma o cursor em
-- ponto do mundo desconta isto, senão o tremor empurraria a mira.
function CameraMath.shakeShift(cframe: CFrame, shake: Vector3): Vector3
	return cframe:VectorToWorldSpace(shake)
end

return CameraMath
