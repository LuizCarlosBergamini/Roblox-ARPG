--!strict
-- Relógio de reprodução adaptativo dos snapshots (buffer de jitter).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SnapshotClock = require(ReplicatedStorage.Shared.Domains.World.SnapshotClock)

local CONFIG: SnapshotClock.Config = {
	sendInterval = 0.1,
	sampleAge = 0,
	minBuffer = 0.1,
	maxBuffer = 0.5,
	smoothing = 0.1,
	gapWindow = 20,
	slew = 0.1,
	snap = 0.5,
}

-- `count` pacotes a cada 0,1 s do servidor, chegando com `latency` (+ `extra(i)`) num relógio
-- local que começa em 5 (outro "zero" que o do servidor, que começa em 100).
local function feed(clock: SnapshotClock.Clock, count: number, latency: number, extra: ((number) -> number)?)
	local lastArrival = 0
	for i = 0, count - 1 do
		local serverTime = 100 + i * 0.1
		lastArrival = 5 + i * 0.1 + latency + (if extra then extra(i) else 0)
		SnapshotClock.onPacket(clock, serverTime, lastArrival, CONFIG)
	end
	return lastArrival
end

return function(t: any)
	local expect = t.expect

	t.describe("onPacket", function()
		-- Sem pacote não há relógio; o primeiro inicializa no tempo dele menos o buffer.
		t.test("advance is nil before the first packet, which initializes the clock", function()
			local clock = SnapshotClock.new()
			expect.equal(SnapshotClock.advance(clock, 5, 0.016, CONFIG), nil)
			expect.truthy(SnapshotClock.onPacket(clock, 100, 5, CONFIG))
			expect.near(SnapshotClock.advance(clock, 5, 0, CONFIG) :: number, 100 - CONFIG.minBuffer, 1e-9)
		end)

		-- Conexão estável: o buffer assenta no mínimo e o jitter fica em zero.
		t.test("steady arrivals settle the buffer at the minimum", function()
			local clock = SnapshotClock.new()
			feed(clock, 40, 0.05)
			expect.near(clock.buffer, CONFIG.minBuffer, 1e-6)
			expect.near(clock.jitter, 0, 1e-6)
		end)

		-- Chegada irregular: o buffer cresce (mas não passa do máximo).
		t.test("jittery arrivals grow the buffer", function()
			local clock = SnapshotClock.new()
			feed(clock, 40, 0.05, function(i)
				return if i % 2 == 0 then 0 else 0.08
			end)
			expect.truthy(clock.jitter > 0.01)
			expect.truthy(clock.buffer > 0.15)
			expect.truthy(clock.buffer <= CONFIG.maxBuffer)
		end)

		-- Buraco enorme (perda/travada): buffer preso no máximo.
		t.test("huge gaps clamp the buffer to the maximum", function()
			local clock = SnapshotClock.new()
			SnapshotClock.onPacket(clock, 100, 5, CONFIG)
			SnapshotClock.onPacket(clock, 100.1, 7, CONFIG)
			expect.equal(clock.buffer, CONFIG.maxBuffer)
		end)

		-- A idade das entradas (tick da IA) soma no buffer.
		t.test("sample age adds to the buffer", function()
			local clock = SnapshotClock.new()
			local aged = table.clone(CONFIG)
			aged.sampleAge = 0.1
			for i = 0, 39 do
				SnapshotClock.onPacket(clock, 100 + i * 0.1, 5 + i * 0.1, aged)
			end
			expect.near(clock.buffer, 0.2, 1e-6)
		end)

		-- O bug do buffer preso no máximo: com monstros parados o servidor não manda nada por até
		-- 1 s (KEYFRAME_INTERVAL). Esse silêncio aparece igual nos tempos do servidor e nas
		-- chegadas, então não é atraso de rede e o buffer continua no mínimo.
		t.test("server silence (nothing moved) does not grow the buffer", function()
			local clock = SnapshotClock.new()
			local serverTime, arrival = 100, 5
			for i = 1, 30 do
				local spacing = if i % 3 == 0 then 1 else 0.1
				serverTime += spacing
				arrival += spacing
				SnapshotClock.onPacket(clock, serverTime, arrival, CONFIG)
			end
			expect.near(clock.buffer, CONFIG.minBuffer, 1e-6)
		end)

		-- Um pacote que chega atrasado em relação ao anterior aumenta o buffer pelo atraso.
		t.test("a late packet grows the buffer by its delay", function()
			local clock = SnapshotClock.new()
			SnapshotClock.onPacket(clock, 100, 5, CONFIG)
			SnapshotClock.onPacket(clock, 100.1, 5.1, CONFIG)
			SnapshotClock.onPacket(clock, 100.2, 5.35, CONFIG) -- 0,15 s atrasado
			expect.truthy(clock.buffer >= CONFIG.sendInterval + 0.15 - 1e-6)
			expect.truthy(clock.buffer <= CONFIG.maxBuffer)
		end)

		-- Pacote repetido (pedaços do mesmo envio) ou mais velho: ignorado, sem mexer nas médias.
		t.test("duplicate or older packets are ignored", function()
			local clock = SnapshotClock.new()
			SnapshotClock.onPacket(clock, 100, 5, CONFIG)
			expect.falsy(SnapshotClock.onPacket(clock, 100, 5.3, CONFIG))
			expect.falsy(SnapshotClock.onPacket(clock, 99, 5.4, CONFIG))
			expect.equal(#clock.delays, 0)
			expect.equal(clock.jitter, 0)
			expect.equal(clock.lastServerTime, 100)
		end)

		-- Só os últimos `gapWindow` buracos contam (um buraco antigo deixa de inflar o buffer).
		t.test("keeps only the last gapWindow gaps", function()
			local clock = SnapshotClock.new()
			SnapshotClock.onPacket(clock, 100, 5, CONFIG)
			SnapshotClock.onPacket(clock, 100.1, 6, CONFIG) -- buraco de 1 s
			for i = 2, 30 do
				SnapshotClock.onPacket(clock, 100 + i * 0.1, 6 + (i - 1) * 0.1, CONFIG)
			end
			expect.equal(#clock.delays, CONFIG.gapWindow)
			expect.truthy(clock.buffer < CONFIG.maxBuffer)
		end)
	end)

	t.describe("advance", function()
		-- O bug original: latência de celular. O relógio mede a chegada, então desenha sempre
		-- antes do snapshot mais novo (nunca "passa" dele numa conexão estável).
		t.test("absorbs latency: renders behind the newest snapshot", function()
			for _, latency in { 0, 0.15, 0.4 } do
				local clock = SnapshotClock.new()
				local lastArrival = feed(clock, 40, latency)
				local renderTime = SnapshotClock.advance(clock, lastArrival, 0, CONFIG) :: number
				local newest = 100 + 39 * 0.1
				expect.near(renderTime, newest - clock.buffer, 1e-6)
				expect.truthy(renderTime <= newest - CONFIG.minBuffer + 1e-6)
			end
		end)

		-- Atrasado em relação ao alvo: acelera no máximo `slew`; adiantado: freia no máximo `slew`.
		t.test("catches up or slows down within the slew limit", function()
			local clock = SnapshotClock.new()
			local now = feed(clock, 20, 0.05)
			local start = SnapshotClock.advance(clock, now, 0, CONFIG) :: number
			clock.renderTime = start - 0.3
			local behind = SnapshotClock.advance(clock, now + 0.1, 0.1, CONFIG) :: number
			expect.near(behind - (start - 0.3), 0.1 * (1 + CONFIG.slew), 1e-9)

			clock.renderTime = start + 0.3
			local ahead = SnapshotClock.advance(clock, now, 0.1, CONFIG) :: number
			expect.near(ahead - (start + 0.3), 0.1 * (1 - CONFIG.slew), 1e-9)
		end)

		-- No alvo: anda exatamente com o tempo.
		t.test("plays at normal speed when on target", function()
			local clock = SnapshotClock.new()
			local now = feed(clock, 20, 0.05)
			local start = SnapshotClock.advance(clock, now, 0, CONFIG) :: number
			local nextTime = SnapshotClock.advance(clock, now + 0.016, 0.016, CONFIG) :: number
			expect.near(nextTime - start, 0.016, 1e-9)
		end)

		-- Muito atrás (app em segundo plano): pula para o alvo. Muito à frente: espera (nunca volta).
		t.test("snaps when far behind and never goes backwards", function()
			local clock = SnapshotClock.new()
			local now = feed(clock, 20, 0.05)
			local target = SnapshotClock.advance(clock, now, 0, CONFIG) :: number
			clock.renderTime = target - 2
			expect.near(SnapshotClock.advance(clock, now, 0.016, CONFIG) :: number, target, 1e-9)

			clock.renderTime = target + 2
			expect.equal(SnapshotClock.advance(clock, now, 0.016, CONFIG), target + 2)
		end)

		-- Bug: ao entrar, o buffer começa no máximo (pacotes aos trancos enquanto carrega) e o
		-- relógio levava ~5 s a 10% de velocidade para alcançar o alvo; as poses do jogador chegavam
		-- velhas demais e eram recusadas. No aquecimento, segue o alvo direto (sem nunca voltar).
		t.test("follows the target directly during the warm-up", function()
			local warm = table.clone(CONFIG)
			warm.warmup = 3
			local clock = SnapshotClock.new()
			local now = feed(clock, 5, 0.05)
			local target = SnapshotClock.advance(clock, now, 0, warm) :: number
			clock.renderTime = target - 0.3
			expect.near(SnapshotClock.advance(clock, now + 0.1, 0.1, warm) :: number, target + 0.1, 1e-9)

			clock.renderTime = target + 0.3
			expect.equal(SnapshotClock.advance(clock, now + 0.1, 0.1, warm), target + 0.3)
		end)

		-- Passado o aquecimento (contado da chegada do primeiro pacote), volta ao `slew`.
		t.test("uses the slew limit again after the warm-up", function()
			local warm = table.clone(CONFIG)
			warm.warmup = 3
			local clock = SnapshotClock.new()
			feed(clock, 5, 0.05)
			local later = clock.startedAt + 3
			local target = SnapshotClock.advance(clock, later, 0, warm) :: number
			clock.renderTime = target - 0.3
			local slewed = SnapshotClock.advance(clock, later + 0.1, 0.1, warm) :: number
			expect.near(slewed - (target - 0.3), 0.1 * (1 + CONFIG.slew), 1e-9)
		end)

		-- dt zero (ou negativo): não anda.
		t.test("zero or negative dt does not move the clock", function()
			local clock = SnapshotClock.new()
			local now = feed(clock, 20, 0.05)
			local start = SnapshotClock.advance(clock, now, 0, CONFIG) :: number
			expect.equal(SnapshotClock.advance(clock, now, 0, CONFIG), start)
			expect.equal(SnapshotClock.advance(clock, now, -1, CONFIG), start)
		end)
	end)
end
