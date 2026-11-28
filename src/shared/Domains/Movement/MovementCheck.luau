--!strict
-- Regra pura da checagem de deslocamento no servidor (anti speed hack / teleporte).
-- No Roblox o personagem é movido pelo cliente; o servidor compara, a cada `interval`,
-- quanto o personagem andou no plano XZ com o máximo possível: andar (com tolerância) +
-- um rolamento inteiro, se houve rolamento nesse intervalo. Altura não conta (quedas).
local MovementConfig = require(script.Parent.Data.MovementConfig)
local DodgeRules = require(script.Parent.DodgeRules)

type DodgeConfig = MovementConfig.DodgeConfig
type ValidationConfig = MovementConfig.ValidationConfig

local MovementCheck = {}

-- Distância horizontal máxima aceita em `dt` segundos.
function MovementCheck.allowedDistance(
	dt: number,
	walkSpeed: number,
	rolled: boolean,
	cfg: ValidationConfig,
	dodge: DodgeConfig
): number
	local walking = math.max(0, walkSpeed) * math.max(0, dt) * cfg.speedTolerance
	return walking + cfg.slack + (if rolled then dodge.distance else 0)
end

-- Houve (parte de) um rolamento entre `fromTime` e `toTime`? A folga de latência cobre o
-- servidor saber do rolamento ~meio ping depois de o cliente começar a se mover.
function MovementCheck.rolledDuring(
	state: DodgeRules.DodgeState,
	fromTime: number,
	toTime: number,
	dodge: DodgeConfig
): boolean
	local start = state.lastStart
	if start == nil then
		return false
	end
	local grace = dodge.latencyGrace
	return start <= toTime + grace and start + dodge.duration + grace >= fromTime
end

-- Deslocamento aceito? (borda inclusa)
function MovementCheck.isValid(
	from: Vector3,
	to: Vector3,
	dt: number,
	walkSpeed: number,
	rolled: boolean,
	cfg: ValidationConfig,
	dodge: DodgeConfig
): boolean
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z).Magnitude
	return flat <= MovementCheck.allowedDistance(dt, walkSpeed, rolled, cfg, dodge)
end

return MovementCheck
