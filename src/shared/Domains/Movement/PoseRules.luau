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

-- Atraso da réplica do personagem no servidor para quem tem `rtt` de ida e volta (s): a rede mais a
-- interpolação da física do Roblox (`replicaDelay`), até `maxLag`. rtt inválido usa o teto.
function PoseRules.lagBound(rtt: number, cfg: PoseConfig): number
	if rtt ~= rtt or rtt == math.huge then
		return cfg.maxLag
	end
	return math.clamp(rtt + cfg.replicaDelay, cfg.replicaDelay, cfg.maxLag)
end

-- Velocidade que a tolerância usa: a maior vista no servidor, mas nunca menos que a de andar. O
-- servidor só vê o personagem começar a andar um atraso depois; um jogador honesto pode sempre
-- sair andando, então até `walkSpeed` × atraso de distância é possível sem o servidor saber.
function PoseRules.allowedSpeed(peakSpeed: number, walkSpeed: number): number
	return math.max(peakSpeed, walkSpeed, 0)
end

-- Quanto a pose pode se afastar do personagem no servidor: a réplica dele está atrasada (`lag`,
-- de lagBound; padrão `maxLag`); nesse tempo o personagem andou, no máximo, `speed` × atraso. O
-- atraso cabe dentro da idade da pose (`age` = serverNow − t) mas nunca passa de `lag` (o resto
-- da idade é buffer de desenho, que não mexe na posição).
function PoseRules.maxDrift(age: number, speed: number, cfg: PoseConfig, lag: number?): number
	local bound = math.clamp(lag or cfg.maxLag, 0, cfg.maxLag)
	return cfg.slack + math.clamp(speed, 0, cfg.maxSpeed) * math.clamp(age, 0, bound)
end

-- A pose é plausível? (distância ao personagem no servidor dentro do desvio honesto possível)
function PoseRules.plausible(
	position: Vector3,
	serverPosition: Vector3,
	age: number,
	speed: number,
	cfg: PoseConfig,
	lag: number?
): boolean
	return (position - serverPosition).Magnitude <= PoseRules.maxDrift(age, speed, cfg, lag)
end

-- De onde uma técnica sai: a posição que o cliente diz ter ao apertar (`claimed`), se plausível
-- contra o personagem no servidor (a mesma tolerância das poses, com o atraso todo da réplica:
-- `lag` de lagBound, `speed` de allowedSpeed) e sem parede entre as duas (`blocked`, raycast do
-- serviço); senão a do servidor. Devolve (origem, confiou no cliente?).
function PoseRules.castOrigin(
	claimed: Vector3?,
	serverPosition: Vector3,
	speed: number,
	lag: number,
	cfg: PoseConfig,
	blocked: boolean
): (Vector3, boolean)
	if claimed == nil or blocked then
		return serverPosition, false
	end
	local distance = (claimed - serverPosition).Magnitude
	-- NaN/inf: a distância também vira NaN/inf e não passa na comparação.
	if not (distance <= PoseRules.maxDrift(lag, speed, cfg, lag)) then
		return serverPosition, false
	end
	return claimed, true
end

-- Onde a IA dos monstros enxerga o jogador: a pose aceita mais nova (`posePosition`), se chegou ao
-- servidor há no máximo `aimFreshness` (`now - poseArrivedAt`, os.clock do servidor); senão a
-- posição do personagem no servidor. A pose chega meia ida e volta depois de o jogador estar lá; a
-- réplica do personagem, ida e volta + a interpolação da física (~0,3 s mais velha com 150 ms):
-- mirando nela, depois de um rolamento o monstro golpeava de novo onde o jogador estava.
function PoseRules.aimPosition(
	posePosition: Vector3?,
	poseArrivedAt: number?,
	serverPosition: Vector3,
	now: number,
	cfg: PoseConfig
): Vector3
	if posePosition and poseArrivedAt then
		local age = now - poseArrivedAt
		if age >= 0 and age <= cfg.aimFreshness then
			return posePosition
		end
	end
	return serverPosition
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
