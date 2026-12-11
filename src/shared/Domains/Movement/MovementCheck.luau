--!strict
-- Regra pura da checagem de deslocamento no servidor (anti speed hack / teleporte).
-- No Roblox o personagem é movido pelo cliente; o servidor compara, a cada `interval`,
-- quanto o personagem andou no plano XZ com o máximo possível: andar (com tolerância) +
-- um rolamento inteiro, se houve rolamento nesse intervalo. Altura não conta (quedas).
-- O que deixou de ser andado vira crédito (bankCredit): depois de uma travada da rede, a distância
-- atrasada chega de uma vez e não é trapaça.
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
	dodge: DodgeConfig,
	credit: number?
): number
	local walking = math.max(0, walkSpeed) * math.max(0, dt) * cfg.speedTolerance
	return walking + cfg.slack + (if rolled then dodge.distance else 0) + math.max(0, credit or 0)
end

-- Crédito (studs) depois de um intervalo aceito: sobe com o que não foi andado na velocidade
-- normal (sem a tolerância), desce com o excesso, entre 0 e `catchUp` segundos de caminhada.
function MovementCheck.bankCredit(
	credit: number,
	from: Vector3,
	to: Vector3,
	dt: number,
	walkSpeed: number,
	cfg: ValidationConfig
): number
	local speed = math.max(0, walkSpeed)
	local walked = Vector3.new(to.X - from.X, 0, to.Z - from.Z).Magnitude
	return math.clamp(credit + speed * math.max(0, dt) - walked, 0, speed * cfg.catchUp)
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

-- Teleporte recente feito pelo servidor: de onde o personagem saiu e quando.
export type Teleport = { from: Vector3, at: number }

-- Ainda dentro da janela em que posições de antes do teleporte são aceitas? (borda inclusa)
function MovementCheck.inTeleportGrace(teleport: Teleport?, now: number, cfg: ValidationConfig): boolean
	return teleport ~= nil and now >= teleport.at and now <= teleport.at + cfg.teleportGrace
end

-- Pontos de partida aceitos agora: a última posição válida e, logo depois de um teleporte do
-- servidor, também o ponto de onde ele saiu (o cliente ainda não soube do teleporte).
function MovementCheck.origins(lastValid: Vector3, teleport: Teleport?, now: number, cfg: ValidationConfig): { Vector3 }
	if teleport and MovementCheck.inTeleportGrace(teleport, now, cfg) then
		return { lastValid, teleport.from }
	end
	return { lastValid }
end

-- Deslocamento aceito? (borda inclusa)
function MovementCheck.isValid(
	from: Vector3,
	to: Vector3,
	dt: number,
	walkSpeed: number,
	rolled: boolean,
	cfg: ValidationConfig,
	dodge: DodgeConfig,
	credit: number?
): boolean
	local flat = Vector3.new(to.X - from.X, 0, to.Z - from.Z).Magnitude
	return flat <= MovementCheck.allowedDistance(dt, walkSpeed, rolled, cfg, dodge, credit)
end

-- Aceito a partir de qualquer uma das origens (ver `origins`)?
function MovementCheck.isValidFromAny(
	origins: { Vector3 },
	to: Vector3,
	dt: number,
	walkSpeed: number,
	rolled: boolean,
	cfg: ValidationConfig,
	dodge: DodgeConfig,
	credit: number?
): boolean
	for _, from in origins do
		if MovementCheck.isValid(from, to, dt, walkSpeed, rolled, cfg, dodge, credit) then
			return true
		end
	end
	return false
end

return MovementCheck
