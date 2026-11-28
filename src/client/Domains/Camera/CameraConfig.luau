--!strict
-- Configuração da câmera isométrica. Os valores ficam no STUDIO, como Attributes de
-- ReplicatedStorage.Config.Camera (Properties → Attributes). Este módulo só define
-- nomes, tipos e faixas válidas, e converte os Attributes numa config pronta.
-- Ângulos em graus, distâncias em studs. FOV baixo + distância alta = visual quase ortográfico.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)

export type CameraConfig = {
	pitch: number, -- inclinação acima do horizonte
	yaw: number, -- rotação ao redor do personagem
	distance: number, -- distância inicial
	minDistance: number,
	maxDistance: number,
	zoomStep: number, -- studs por "clique" da roda do mouse
	fieldOfView: number,
}

local CameraConfig = {}

-- Defaults só valem se o asset estiver faltando ou com valor inválido.
CameraConfig.SPEC = table.freeze({
	-- 90 graus deixaria a câmera olhando reto para baixo, onde CFrame.lookAt perde a orientação.
	Pitch = { default = 55, min = 5, max = 89 },
	Yaw = { default = 45 },
	Distance = { default = 70, min = 1 },
	MinDistance = { default = 45, min = 1 },
	MaxDistance = { default = 100, min = 1 },
	ZoomStep = { default = 5, min = 0 },
	FieldOfView = { default = 30, min = 1, max = 120 },
}) :: Attributes.Spec

-- Pura: Attributes crus → config válida + problemas encontrados.
function CameraConfig.fromAttributes(raw: { [string]: any }): (CameraConfig, { string })
	local values, problems = Attributes.sanitize(raw, CameraConfig.SPEC)

	local minDistance: number = values.MinDistance
	local maxDistance: number = values.MaxDistance
	if minDistance > maxDistance then
		table.insert(problems, `MinDistance ({minDistance}) maior que MaxDistance ({maxDistance}); trocando`)
		minDistance, maxDistance = maxDistance, minDistance
	end

	return {
		pitch = values.Pitch,
		yaw = values.Yaw,
		distance = math.clamp(values.Distance, minDistance, maxDistance),
		minDistance = minDistance,
		maxDistance = maxDistance,
		zoomStep = values.ZoomStep,
		fieldOfView = values.FieldOfView,
	},
		problems
end

return CameraConfig
