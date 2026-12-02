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

local DodgeRules = {
	-- Rolamentos mais velhos que isto (s) não valem mais para julgar golpes (recordStart esquece):
	-- cobre JUDGE_TIMEOUT + MAX_REWIND com folga.
	MEMORY = 3,
}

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

-- Esquiva perfeita pelo relógio do jogador: o rolamento começou no instante `dodgeT` e o golpe
-- aconteceu em `strikeT` (ambos no relógio dos monstros desenhados, o servidor guarda os dois).
-- Perfeita se strikeT ∈ [dodgeT, dodgeT + perfectWindow], bordas incluídas. Não depende de quando
-- cada pacote chegou ao servidor.
function DodgeRules.resolveHitAt(dodgeT: number?, strikeT: number, cfg: DodgeConfig): HitOutcome
	if dodgeT ~= nil then
		local elapsed = strikeT - dodgeT
		if elapsed >= 0 and elapsed <= cfg.perfectWindow then
			return "PerfectDodge"
		end
	end
	return "Hit"
end

-- Qualquer rolamento recente evita o golpe em `strikeT`? (o golpe é julgado ~RTT depois de
-- acontecer, então mais de um rolamento pode estar na lista)
function DodgeRules.resolveStrike(starts: { number }, strikeT: number, cfg: DodgeConfig): HitOutcome
	for _, dodgeT in starts do
		if DodgeRules.resolveHitAt(dodgeT, strikeT, cfg) == "PerfectDodge" then
			return "PerfectDodge"
		end
	end
	return "Hit"
end

-- Guarda o instante (relógio dos monstros) em que um rolamento começou e esquece os anteriores a
-- `keepFrom` (nenhum golpe mais velho que isso ainda será julgado).
function DodgeRules.recordStart(starts: { number }, dodgeT: number, keepFrom: number)
	table.insert(starts, dodgeT)
	for index = #starts, 1, -1 do
		if starts[index] < keepFrom then
			table.remove(starts, index)
		end
	end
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
