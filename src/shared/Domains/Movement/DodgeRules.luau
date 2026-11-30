--!strict
-- Regras puras do rolamento e da esquiva perfeita. Usadas pelo servidor (autoridade)
-- e pelo cliente (predição local), para que os dois decidam igual.
-- Esquiva perfeita: todo rolamento tem uma janela no início; golpe que cai nela é evitado.
local MovementConfig = require(script.Parent.Data.MovementConfig)

type DodgeConfig = MovementConfig.DodgeConfig

export type DodgeState = {
	lastStart: number?,
}

export type HitOutcome = "Hit" | "PerfectDodge"

-- Abaixo disso o vetor é considerado "parado" (ruído de analógico).
local MIN_DIRECTION_MAGNITUDE = 0.01
local DEFAULT_DIRECTION = Vector3.new(0, 0, -1)

local DodgeRules = {}

function DodgeRules.newState(): DodgeState
	return { lastStart = nil }
end

function DodgeRules.canStart(state: DodgeState, now: number, cfg: DodgeConfig): boolean
	local lastStart = state.lastStart
	return lastStart == nil or now - lastStart >= cfg.cooldown
end

function DodgeRules.start(state: DodgeState, now: number)
	state.lastStart = now
end

-- Rolando durante [início, início + duration).
function DodgeRules.isRolling(state: DodgeState, now: number, cfg: DodgeConfig): boolean
	local lastStart = state.lastStart
	if lastStart == nil then
		return false
	end
	local elapsed = now - lastStart
	return elapsed >= 0 and elapsed < cfg.duration
end

-- Atravessa monstros durante o rolamento e por mais `collisionGrace` depois:
-- [início, início + duration + collisionGrace). Só colisão; dano é decidido por resolveHit.
function DodgeRules.passesThroughMonsters(state: DodgeState, now: number, cfg: DodgeConfig): boolean
	local lastStart = state.lastStart
	if lastStart == nil then
		return false
	end
	local elapsed = now - lastStart
	return elapsed >= 0 and elapsed < cfg.duration + cfg.collisionGrace
end

-- Dentro de [início, início + perfectWindow + grace], bordas incluídas.
function DodgeRules.isInPerfectWindow(state: DodgeState, now: number, cfg: DodgeConfig, grace: number?): boolean
	local lastStart = state.lastStart
	if lastStart == nil then
		return false
	end
	local elapsed = now - lastStart
	return elapsed >= 0 and elapsed <= cfg.perfectWindow + (grace or 0)
end

-- O que acontece com um golpe que chega em `now`.
function DodgeRules.resolveHit(state: DodgeState, now: number, cfg: DodgeConfig, grace: number?): HitOutcome
	if DodgeRules.isInPerfectWindow(state, now, cfg, grace) then
		return "PerfectDodge"
	end
	return "Hit"
end

-- Direção do rolamento no plano XZ: a do movimento; parado, para onde o personagem olha.
function DodgeRules.resolveDirection(moveDirection: Vector3, lookDirection: Vector3): Vector3
	local flatMove = Vector3.new(moveDirection.X, 0, moveDirection.Z)
	if flatMove.Magnitude >= MIN_DIRECTION_MAGNITUDE then
		return flatMove.Unit
	end
	local flatLook = Vector3.new(lookDirection.X, 0, lookDirection.Z)
	if flatLook.Magnitude >= MIN_DIRECTION_MAGNITUDE then
		return flatLook.Unit
	end
	return DEFAULT_DIRECTION
end

return DodgeRules
