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

-- Vetor do alvo até a câmera: sobe `pitch` graus e gira `yaw` graus ao redor de Y.
function CameraMath.offset(pitchDegrees: number, yawDegrees: number, distance: number): Vector3
	local pitch = math.rad(pitchDegrees)
	local yaw = math.rad(yawDegrees)
	local horizontal = distance * math.cos(pitch)
	return Vector3.new(horizontal * math.sin(yaw), distance * math.sin(pitch), horizontal * math.cos(yaw))
end

function CameraMath.cameraCFrame(target: Vector3, cfg: CameraConfig, distance: number): CFrame
	return CFrame.lookAt(target + CameraMath.offset(cfg.pitch, cfg.yaw, distance), target)
end

return CameraMath
