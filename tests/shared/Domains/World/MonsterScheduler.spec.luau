--!strict
-- Fatias da IA entre frames, sono por distância e coleira.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MonsterScheduler = require(ReplicatedStorage.Shared.Domains.World.MonsterScheduler)

return function(t: any)
	local expect = t.expect

	t.describe("slice", function()
		-- Ao longo de um intervalo inteiro, cada monstro pensa exatamente uma vez.
		-- (Valores binários exatos: 5 × (1/64) / 0,25 = 0,3125 por frame, 16 frames = 5.)
		t.test("every monster thinks once per interval across many frames", function()
			local total, carry, thought = 5, 0, 0
			for _ = 1, 16 do
				local count
				count, carry = MonsterScheduler.slice(total, 1 / 64, 0.25, carry)
				thought += count
			end
			expect.equal(thought, total)
		end)

		-- Frames curtos: a fração acumula até virar um monstro (sem `carry` nunca pensaria).
		t.test("short frames accumulate the remainder", function()
			local count, carry = MonsterScheduler.slice(3, 0.01, 0.1, 0)
			expect.equal(count, 0)
			expect.near(carry, 0.3)
			count, carry = MonsterScheduler.slice(3, 0.03, 0.1, carry)
			expect.equal(count, 1)
			expect.near(carry, 0.2)
		end)

		-- Frame longo (travada): no máximo todos, uma vez cada.
		t.test("a long frame never exceeds the total", function()
			local count, carry = MonsterScheduler.slice(10, 5, 0.1, 0)
			expect.equal(count, 10)
			expect.equal(carry, 0)
		end)

		-- Ninguém, dt ou intervalo inválido: zero.
		t.test("zero total, dt or interval gives zero", function()
			expect.equal((MonsterScheduler.slice(0, 1, 0.1, 0)), 0)
			expect.equal((MonsterScheduler.slice(5, 0, 0.1, 0)), 0)
			expect.equal((MonsterScheduler.slice(5, 1, 0, 0)), 0)
		end)
	end)

	t.describe("tick", function()
		-- Sem deriva: a sobra é guardada, então 10 s a 64 fps dão os 100 envios de 10 Hz
		-- (zerar o acumulador daria um envio a cada 7 frames = ~91).
		t.test("keeps the rate without drift", function()
			local accumulator, fired = 0, 0
			for _ = 1, 640 do
				local fire
				fire, accumulator = MonsterScheduler.tick(accumulator, 1 / 64, 0.1)
				if fire then
					fired += 1
				end
			end
			expect.truthy(fired >= 99 and fired <= 100)
		end)

		-- Travada de 1 s: dispara agora e no máximo mais uma vez para recuperar, sem rajada.
		t.test("a long frame fires once plus at most one catch-up", function()
			local fire, accumulator = MonsterScheduler.tick(0, 1, 0.1)
			expect.truthy(fire)
			expect.equal(accumulator, 0.1)
			fire, accumulator = MonsterScheduler.tick(accumulator, 1 / 64, 0.1)
			expect.truthy(fire)
			fire, accumulator = MonsterScheduler.tick(accumulator, 1 / 64, 0.1)
			expect.falsy(fire)
		end)

		-- dt zero/negativo só não soma; intervalo inválido nunca dispara.
		t.test("zero dt or invalid interval", function()
			local fire, accumulator = MonsterScheduler.tick(0.05, 0, 0.1)
			expect.falsy(fire)
			expect.equal(accumulator, 0.05)
			fire, accumulator = MonsterScheduler.tick(0.05, -1, 0.1)
			expect.falsy(fire)
			expect.equal(accumulator, 0.05)
			fire, accumulator = MonsterScheduler.tick(5, 1, 0)
			expect.falsy(fire)
			expect.equal(accumulator, 0)
		end)
	end)

	t.describe("anyWithin", function()
		-- Borda incluída, altura ignorada, lista vazia = ninguém.
		t.test("edge included, height ignored, empty list is false", function()
			local center = Vector3.zero
			expect.truthy(MonsterScheduler.anyWithin(center, { Vector3.new(10, 99, 0) }, 10))
			expect.falsy(MonsterScheduler.anyWithin(center, { Vector3.new(10.01, 0, 0) }, 10))
			expect.truthy(MonsterScheduler.anyWithin(center, { Vector3.new(50, 0, 0), Vector3.new(0, 0, 3) }, 10))
			expect.falsy(MonsterScheduler.anyWithin(center, {}, 10))
		end)
	end)

	t.describe("beyondLeash", function()
		-- Só estritamente além do raio.
		t.test("only strictly beyond the radius", function()
			local home = Vector3.new(5, 0, 5)
			expect.falsy(MonsterScheduler.beyondLeash(Vector3.new(5, 0, 75), home, 70))
			expect.truthy(MonsterScheduler.beyondLeash(Vector3.new(5, 0, 75.01), home, 70))
			expect.falsy(MonsterScheduler.beyondLeash(Vector3.new(5, 100, 5), home, 70))
		end)
	end)
end
