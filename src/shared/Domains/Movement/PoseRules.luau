--!strict
-- Regras da pose do jogador (`PlayerPose`): "enquanto eu via os monstros no instante `t`, estava em
-- `position`". O servidor guarda as poses num PositionHistory e julga os golpes de monstro contra
-- elas. O cliente é dono da física, então a pose é checada contra o personagem no servidor.
-- Tudo puro: tempo e posições são injetados (CLAUDE.md §9.11).
local MovementConfig = require(script.Parent.Data.MovementConfig)

type PoseConfig = MovementConfig.PoseConfig

-- Maior velocidade (studs/s, plano XZ) do personagem NO SERVIDOR vista nos últimos `maxLag`
-- segundos: o quanto a pose do cliente pode ter se adiantado à réplica. Parado, é ~0.
export type SpeedPeak = { speed: number, at: number }

local PoseRules = {}

function PoseRules.newSpeedPeak(): SpeedPeak
	return { speed = 0, at = -math.huge }
end

-- Registra uma velocidade vista em `now` (velocidade do personagem, ou a do rolamento quando o
-- servidor fica sabendo dele). O pico só cai quando passa `maxLag` sem ser superado.
function PoseRules.trackSpeed(peak: SpeedPeak, speed: number, now: number, cfg: PoseConfig)
	local clamped = math.clamp(speed, 0, cfg.maxSpeed)
	if clamped >= peak.speed or now - peak.at > cfg.maxLag then
		peak.speed = clamped
		peak.at = now
	end
end

-- Instante em que a pose vale, no relógio do servidor.
--   • NaN/inf → nil (rejeita); no futuro → `serverNow` (relógio do cliente adiantado alguns ms);
--   • mais velho que `serverNow - maxRewind` → nil (fora do recuo aceito: o golpe cai na posição
--     do servidor em vez de acreditar numa pose velha demais).
function PoseRules.resolveTime(claimed: number, serverNow: number, maxRewind: number): number?
	if claimed ~= claimed or claimed == math.huge or claimed == -math.huge then
		return nil
	end
	if claimed >= serverNow then
		return serverNow
	end
	if claimed < serverNow - maxRewind then
		return nil
	end
	return claimed
end

-- Quanto a pose pode se afastar do personagem no servidor: a réplica dele está atrasada em ~meia
-- ida e volta; nesse tempo o personagem andou, no máximo, `peakSpeed` × atraso. O atraso cabe
-- dentro da idade da pose (`age` = serverNow − t) mas nunca passa de `maxLag` (o resto da idade é
-- buffer de desenho, que não mexe na posição). Parado no servidor, só sobra a folga da física:
-- quem fica parado não consegue "esquivar" mandando uma pose longe de onde está.
function PoseRules.maxDrift(age: number, peakSpeed: number, cfg: PoseConfig): number
	return cfg.slack + math.clamp(peakSpeed, 0, cfg.maxSpeed) * math.clamp(age, 0, cfg.maxLag)
end

-- A pose é plausível? (distância ao personagem no servidor dentro do desvio honesto possível)
function PoseRules.plausible(
	position: Vector3,
	serverPosition: Vector3,
	age: number,
	peakSpeed: number,
	cfg: PoseConfig
): boolean
	return (position - serverPosition).Magnitude <= PoseRules.maxDrift(age, peakSpeed, cfg)
end

-- Pose cedo demais depois da anterior (metade do intervalo): descartada. Impede que um cliente
-- mande mais que ~20 Hz e encurte, com amostras demais, o tempo que o histórico cobre.
function PoseRules.tooSoon(newestTime: number?, t: number, cfg: PoseConfig): boolean
	return newestTime ~= nil and t - newestTime < cfg.interval / 2
end

-- O relógio do cliente voltou muito (app em segundo plano, snap do SnapshotClock): o histórico
-- antigo não serve mais e é recomeçado.
function PoseRules.needsReset(newestTime: number?, t: number, cfg: PoseConfig): boolean
	return newestTime ~= nil and t < newestTime - cfg.resetGap
end

return PoseRules
