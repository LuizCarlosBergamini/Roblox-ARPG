--!strict
-- Confirmação de golpes em jogadores (a favor do jogador): medida de latência, espera, fila e
-- decisão de acertar.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local HitConfirmRules = require(ReplicatedStorage.Shared.Domains.Combat.HitConfirmRules)
local HitShapes = require(ReplicatedStorage.Shared.Domains.Combat.HitShapes)

-- Config fixa do teste: independe do balanceamento em Data/.
local CFG = {
	MIN_GRACE = 0.05,
	MAX_GRACE = 0.4,
	REPLICATION_DELAY = 0.1,
	PROBE_INTERVAL = 1,
	PROBE_TIMEOUT = 2,
	RTT_SMOOTHING = 0.25,
}

local function check(overrides: { [string]: boolean }?): HitConfirmRules.LandCheck
	local base: HitConfirmRules.LandCheck = {
		attackerAlive = true,
		targetAlive = true,
		sameTarget = true,
		insideAtStrike = true,
		insideNow = true,
	}
	if overrides then
		for key, value in overrides do
			(base :: any)[key] = value
		end
	end
	return base
end

return function(t: any)
	local expect = t.expect

	t.describe("probes", function()
		-- Primeira sonda na hora; depois só a cada PROBE_INTERVAL (borda incluída).
		t.test("probe is due at start and then every interval", function()
			local state = HitConfirmRules.newLatency()
			expect.truthy(HitConfirmRules.probeDue(state, 0, CFG))
			HitConfirmRules.startProbe(state, 0, CFG)
			expect.falsy(HitConfirmRules.probeDue(state, 0.99, CFG))
			expect.truthy(HitConfirmRules.probeDue(state, 1, CFG))
		end)

		-- Eco de id enviado mede a ida e volta; repetido ou inventado é ignorado.
		t.test("echo measures once per sent id; unknown ids are ignored", function()
			local state = HitConfirmRules.newLatency()
			local id = HitConfirmRules.startProbe(state, 10, CFG)
			expect.near(HitConfirmRules.onEcho(state, id, 10.2, CFG) :: number, 0.2)
			expect.near(state.rtt :: number, 0.2)
			expect.equal(HitConfirmRules.onEcho(state, id, 10.3, CFG), nil)
			expect.equal(HitConfirmRules.onEcho(state, 999, 10.3, CFG), nil)
			expect.near(state.rtt :: number, 0.2)
		end)

		-- Sondas sem eco além do prazo são esquecidas (a tabela não cresce para sempre).
		t.test("stale probes are forgotten and a late echo does not count", function()
			local state = HitConfirmRules.newLatency()
			local old = HitConfirmRules.startProbe(state, 0, CFG)
			HitConfirmRules.startProbe(state, 2.5, CFG)
			expect.equal(state.sent[old], nil)
			expect.equal(HitConfirmRules.onEcho(state, old, 2.6, CFG), nil)
			expect.equal(state.rtt, nil)
		end)

		-- Eco que chega depois do prazo (mas antes de ser esquecido) não entra na média.
		t.test("echo slower than the timeout is not a sample", function()
			local state = HitConfirmRules.newLatency()
			local id = HitConfirmRules.startProbe(state, 0, CFG)
			expect.equal(HitConfirmRules.onEcho(state, id, 2.5, CFG), nil)
			expect.equal(state.rtt, nil)
		end)
	end)

	t.describe("rtt average", function()
		-- Primeira medida vale inteira; depois média com peso RTT_SMOOTHING.
		t.test("first sample sets, later samples smooth", function()
			local state = HitConfirmRules.newLatency()
			expect.truthy(HitConfirmRules.addSample(state, 0.2, CFG))
			expect.truthy(HitConfirmRules.addSample(state, 0.6, CFG))
			expect.near(state.rtt :: number, 0.3) -- 0.2 + (0.6 − 0.2) × 0.25
		end)

		-- NaN, negativa ou além do prazo: ignorada, a média não muda.
		t.test("invalid samples are ignored", function()
			local state = HitConfirmRules.newLatency()
			HitConfirmRules.addSample(state, 0.1, CFG)
			expect.falsy(HitConfirmRules.addSample(state, 0 / 0, CFG))
			expect.falsy(HitConfirmRules.addSample(state, -0.01, CFG))
			expect.falsy(HitConfirmRules.addSample(state, 2.01, CFG))
			expect.near(state.rtt :: number, 0.1)
			-- Zero é uma medida válida (mesma máquina).
			expect.truthy(HitConfirmRules.addSample(state, 0, CFG))
		end)
	end)

	t.describe("grace", function()
		-- Espera = RTT + atraso de réplica.
		t.test("grace is rtt plus the replication delay", function()
			expect.near(HitConfirmRules.graceFor(0.15, CFG), 0.25)
		end)

		-- Sem medida (ou medida inválida): só o atraso de réplica.
		t.test("without a measurement it uses only the replication delay", function()
			expect.near(HitConfirmRules.graceFor(nil, CFG), 0.1)
			expect.near(HitConfirmRules.graceFor(0 / 0, CFG), 0.1)
			expect.near(HitConfirmRules.graceFor(-1, CFG), 0.1)
		end)

		-- Presa nas duas pontas: ping enorme não vira espera enorme; zero não fica abaixo do mínimo.
		t.test("grace is clamped to [MIN_GRACE, MAX_GRACE]", function()
			expect.near(HitConfirmRules.graceFor(5, CFG), 0.4)
			expect.near(HitConfirmRules.graceFor(0.3, CFG), 0.4) -- 0.3 + 0.1 = no limite
			local noDelay = table.clone(CFG)
			noDelay.REPLICATION_DELAY = 0
			expect.near(HitConfirmRules.graceFor(0, noDelay), 0.05)
		end)

		-- Config torta (máximo abaixo do mínimo) não inverte a faixa.
		t.test("a max below the min falls back to the min", function()
			local broken = table.clone(CFG)
			broken.MAX_GRACE = 0.01
			expect.near(HitConfirmRules.graceFor(1, broken), 0.05)
		end)
	end)

	t.describe("queue", function()
		-- Só sai o que venceu (borda incluída); o resto fica, na mesma ordem.
		t.test("takeDue returns only due entries and keeps the rest", function()
			local queue = {}
			HitConfirmRules.enqueue(queue, "a", 1)
			HitConfirmRules.enqueue(queue, "b", 3)
			HitConfirmRules.enqueue(queue, "c", 2)
			expect.deepEqual(HitConfirmRules.takeDue(queue, 2), { "a", "c" })
			expect.equal(#queue, 1)
			expect.equal(queue[1].value, "b")
			expect.deepEqual(HitConfirmRules.takeDue(queue, 2.5), {})
			expect.deepEqual(HitConfirmRules.takeDue(queue, 3), { "b" })
			expect.equal(#queue, 0)
		end)

		-- Em ordem de vencimento; empate mantém a ordem de chegada.
		t.test("due entries come out by due time, ties in arrival order", function()
			local queue = {}
			HitConfirmRules.enqueue(queue, "late", 2)
			HitConfirmRules.enqueue(queue, "first", 1)
			HitConfirmRules.enqueue(queue, "second", 1)
			HitConfirmRules.enqueue(queue, "third", 1)
			expect.deepEqual(HitConfirmRules.takeDue(queue, 5), { "first", "second", "third", "late" })
		end)

		t.test("empty queue returns nothing", function()
			expect.deepEqual(HitConfirmRules.takeDue({}, 100), {})
		end)
	end)

	t.describe("shouldLand", function()
		t.test("lands when everything holds", function()
			expect.truthy(HitConfirmRules.shouldLand(check()))
		end)

		-- Cada condição sozinha impede o golpe (na dúvida, a favor do jogador).
		t.test("each failed condition alone prevents the hit", function()
			for _, key in { "attackerAlive", "targetAlive", "sameTarget", "insideAtStrike", "insideNow" } do
				if HitConfirmRules.shouldLand(check({ [key] = false })) then
					error(`{key} = false ainda acerta`)
				end
			end
		end)

		-- Bug reportado: o servidor via o jogador dentro do aviso (posição atrasada), mas na tela
		-- dele ele já tinha saído. Com a posição mais nova (fora), o golpe não acerta.
		t.test("inside on the stale view, outside on the fresh one: no damage", function()
			local center, radius, playerRadius = Vector3.new(0, 0, 0), 6, 1.5
			local stale = Vector3.new(5, 0, 0) -- o servidor ainda vê aqui: dentro
			local fresh = Vector3.new(9, 0, 0) -- na tela do jogador ele já está aqui: fora
			local insideAtStrike = HitShapes.inSphere(center, radius, stale, playerRadius)
			local insideNow = HitShapes.inSphere(center, radius, fresh, playerRadius)
			expect.truthy(insideAtStrike)
			expect.falsy(insideNow)
			expect.falsy(HitConfirmRules.shouldLand(check({ insideAtStrike = insideAtStrike, insideNow = insideNow })))
		end)
	end)
end
