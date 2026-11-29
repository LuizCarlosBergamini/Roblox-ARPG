--!strict
-- Regra pura do Eco Fantasma: formação dos clones, duração e o que eles repetem.
-- Servidor e cliente calculam as MESMAS posições a partir do CFrame do lançador, então
-- nenhuma posição de clone precisa ir pela rede.
local HitShapes = require(script.Parent.Parent.Combat.HitShapes)
local TechniqueTypes = require(script.Parent.TechniqueTypes)

local EchoRules = {}

-- Deslocamento local (espaço do lançador: +X direita, +Z atrás) do clone `index` de `count`,
-- num semicírculo atrás do lançador a `radius` studs.
function EchoRules.formationOffset(index: number, count: number, radius: number): Vector3
	local angle = math.pi * index / (math.max(1, count) + 1)
	return Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
end

-- Posição no mundo do clone, na altura do lançador.
function EchoRules.worldPosition(casterCFrame: CFrame, index: number, count: number, radius: number): Vector3
	return casterCFrame:PointToWorldSpace(EchoRules.formationOffset(index, count, radius))
end

function EchoRules.expiresAt(now: number, duration: number): number
	return now + math.max(0, duration)
end

function EchoRules.isActive(expiresAt: number?, now: number): boolean
	return expiresAt ~= nil and now < expiresAt
end

-- Os clones repetem esta técnica? Só no modo "Mirror" e nunca o próprio Eco.
function EchoRules.shouldRepeat(def: TechniqueTypes.TechniqueDef, echoMode: TechniqueTypes.EchoMode): boolean
	return echoMode == "Mirror" and TechniqueTypes.isRepeatableByEcho(def)
end

-- Direção do clone até o ponto mirado pelo lançador (no plano). Se o clone está em cima
-- do ponto, usa a direção do lançador.
function EchoRules.aimDirection(clonePosition: Vector3, aimPoint: Vector3, fallback: Vector3): Vector3
	local delta = HitShapes.flat(aimPoint - clonePosition)
	if delta.Magnitude < 1e-3 then
		return HitShapes.flat(fallback).Unit
	end
	return delta.Unit
end

return EchoRules
