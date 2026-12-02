--!strict
-- Relógio de reprodução dos snapshots no cliente (buffer de jitter adaptativo, como num vídeo
-- que carrega um pouco antes de tocar). Decide QUE instante do servidor o cliente desenha agora.
--
-- Por que não um atraso fixo: o snapshot chega com a latência da rede já "dentro" dele. Com
-- atraso fixo pequeno e latência de celular, o cliente passa do último snapshot recebido, o
-- monstro para e depois pula. Aqui o relógio é medido pela CHEGADA dos pacotes:
--   • offset ≈ tempoDoServidor − chegada (média móvel): já inclui a latência;
--   • jitter = média móvel de |amostra − offset| (quanto a chegada varia);
--   • atraso de um pacote = (buraco entre chegadas) − (buraco entre os tempos do servidor): quanto
--     ele chegou mais tarde que o anterior. NÃO é o buraco entre chegadas: o servidor não manda
--     pacote quando nenhum monstro mexeu (até KEYFRAME_INTERVAL), e esse silêncio não é rede
--     ruim. Medir o buraco cru prendia o buffer no máximo com monstros parados;
--   • buffer = clamp(intervalo de envio + maior atraso recente + idade + 2 × jitter, MIN, MAX)
--     (fórmula da biblioteca Chrono + `sampleAge`: cada entrada pode ser até um tick da IA mais
--     velha que o pacote, porque o monstro só anda quando pensa);
--   • renderTime anda com o tempo, acelerando/freando no máximo `slew` para alcançar
--     `agora + offset − buffer` sem pular; erro maior que `snap` (app em segundo plano) pula;
--   • aquecimento (`warmup` s depois do primeiro pacote): segue o alvo direto, sem `slew`. Ao
--     entrar, os pacotes chegam aos trancos enquanto o cliente carrega: o buffer começa no máximo e
--     o offset atrasado; só com `slew` o relógio levava ~5 s para alcançar o alvo, e nesse tempo
--     as poses do jogador chegavam velhas demais (recusadas, RewindConfig.MAX_REWIND).
-- Tudo puro: o tempo (`arrival`, `now`) é injetado.
export type Config = {
	sendInterval: number,
	sampleAge: number, -- quanto uma entrada pode ser mais velha que o pacote (tick da IA)
	minBuffer: number,
	maxBuffer: number,
	smoothing: number, -- alfa das médias móveis (0..1)
	gapWindow: number, -- quantos atrasos (entre pacotes seguidos) lembrar
	slew: number, -- variação máxima da velocidade de reprodução (0.1 = ±10%)
	snap: number, -- erro (s) a partir do qual pula direto para o alvo
	gain: number?, -- quanto o erro (s) vira correção de velocidade (padrão 1)
	warmup: number?, -- s depois do primeiro pacote em que segue o alvo sem `slew` (padrão 0)
}

export type Clock = {
	initialized: boolean,
	offset: number,
	jitter: number,
	buffer: number,
	lastServerTime: number,
	lastArrival: number,
	startedAt: number, -- chegada do primeiro pacote (relógio local)
	delays: { number },
	renderTime: number?,
}

local SnapshotClock = {}

function SnapshotClock.new(): Clock
	return {
		initialized = false,
		offset = 0,
		jitter = 0,
		buffer = 0,
		lastServerTime = -math.huge,
		lastArrival = -math.huge,
		startedAt = 0,
		delays = {},
		renderTime = nil,
	}
end

local function computeBuffer(clock: Clock, config: Config): number
	local largestDelay = 0
	for _, delay in clock.delays do
		if delay > largestDelay then
			largestDelay = delay
		end
	end
	return math.clamp(
		config.sendInterval + largestDelay + config.sampleAge + 2 * clock.jitter,
		config.minBuffer,
		config.maxBuffer
	)
end

-- Registra a chegada de um pacote com tempo `serverTime` no instante local `arrival`.
-- Pacote repetido ou mais velho (fora de ordem; os pedaços de um mesmo envio têm o mesmo tempo)
-- é ignorado. Devolve se o pacote contou.
function SnapshotClock.onPacket(clock: Clock, serverTime: number, arrival: number, config: Config): boolean
	if serverTime <= clock.lastServerTime then
		return false
	end
	local sample = serverTime - arrival
	if not clock.initialized then
		clock.initialized = true
		clock.offset = sample
		clock.jitter = 0
		clock.startedAt = arrival
	else
		local alpha = config.smoothing
		clock.jitter += (math.abs(sample - clock.offset) - clock.jitter) * alpha
		clock.offset += (sample - clock.offset) * alpha
		table.insert(clock.delays, (arrival - clock.lastArrival) - (serverTime - clock.lastServerTime))
		while #clock.delays > math.max(1, config.gapWindow) do
			table.remove(clock.delays, 1)
		end
	end
	clock.lastServerTime = serverTime
	clock.lastArrival = arrival
	clock.buffer = computeBuffer(clock, config)
	return true
end

-- Instante do servidor que deve ser desenhado em `now` (tempo local), andando `dt`.
-- nil antes do primeiro pacote. Nunca anda para trás.
function SnapshotClock.advance(clock: Clock, now: number, dt: number, config: Config): number?
	if not clock.initialized then
		return nil
	end
	local target = now + clock.offset - clock.buffer
	local current = clock.renderTime
	if current == nil then
		clock.renderTime = target
		return target
	end
	local step = math.max(0, dt)
	-- Quanto ficaria atrás (+) ou à frente (−) do alvo andando em velocidade normal.
	local lag = target - (current + step)
	local warming = now - clock.startedAt < (config.warmup or 0)
	local nextTime
	if warming or math.abs(lag) > config.snap then
		nextTime = math.max(current, target)
	else
		local scale = math.clamp(1 + lag * (config.gain or 1), 1 - config.slew, 1 + config.slew)
		nextTime = current + step * scale
	end
	clock.renderTime = nextTime
	return nextTime
end

return SnapshotClock
