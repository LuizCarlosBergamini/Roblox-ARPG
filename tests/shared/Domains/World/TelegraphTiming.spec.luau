--!strict
-- Tempo do aviso do golpe de monstro no relógio dos monstros.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TelegraphTiming = require(ReplicatedStorage.Shared.Domains.World.TelegraphTiming)

return function(t: any)
	local expect = t.expect

	t.describe("plan", function()
		-- O pacote chega antes de o relógio alcançar o começo: espera a diferença.
		t.test("waits until the render clock reaches the windup start", function()
			local plan = TelegraphTiming.plan(10, 11, 9.85)
			expect.falsy(plan.expired)
			expect.near(plan.delay, 0.15)
			expect.equal(plan.progress, 0)
			expect.near(plan.remaining, 1)
		end)

		-- Borda: relógio exatamente no começo desenha já, do início.
		t.test("starts at once when the clock is exactly at the windup start", function()
			local plan = TelegraphTiming.plan(10, 11, 10)
			expect.equal(plan.delay, 0)
			expect.equal(plan.progress, 0)
			expect.near(plan.remaining, 1)
		end)

		-- Pacote atrasado: desenha já, mas do ponto em que o aviso devia estar.
		t.test("a late packet draws immediately at the right progress", function()
			local plan = TelegraphTiming.plan(10, 11, 10.25)
			expect.falsy(plan.expired)
			expect.equal(plan.delay, 0)
			expect.near(plan.progress, 0.25)
			expect.near(plan.remaining, 0.75)
		end)

		-- O aviso termina junto com o golpe: o relógio, depois de esperar `delay` e correr
		-- `remaining`, está exatamente em strikeAt (em qualquer chegada do pacote).
		t.test("the telegraph always ends exactly at the strike time", function()
			for _, renderTime in { 9.7, 10, 10.1, 10.6, 10.99 } do
				local plan = TelegraphTiming.plan(10, 11, renderTime)
				expect.near(renderTime + plan.delay + plan.remaining, 11)
			end
		end)

		-- O golpe já passou na tela: não há o que desenhar (strikeAt no passado).
		t.test("is expired once the clock reached the strike time", function()
			expect.truthy(TelegraphTiming.plan(10, 11, 11).expired)
			expect.truthy(TelegraphTiming.plan(10, 11, 12).expired)
			expect.falsy(TelegraphTiming.plan(10, 11, 10.99).expired)
		end)

		-- Sem relógio de desenho ainda (nenhum snapshot): desenha já, com a duração toda.
		t.test("without a render clock it draws immediately for the full duration", function()
			local plan = TelegraphTiming.plan(10, 11.5, nil)
			expect.falsy(plan.expired)
			expect.equal(plan.delay, 0)
			expect.equal(plan.progress, 0)
			expect.near(plan.remaining, 1.5)
		end)

		-- Aviso de duração zero (golpe instantâneo) nunca divide por zero.
		t.test("a zero-length windup is safe", function()
			local plan = TelegraphTiming.plan(10, 10, 9.9)
			expect.near(plan.delay, 0.1)
			expect.equal(plan.remaining, 0)
			expect.truthy(TelegraphTiming.plan(10, 10, 10).expired)
		end)
	end)

	t.describe("isDue", function()
		t.test("is due exactly when the clock reaches the strike time", function()
			expect.falsy(TelegraphTiming.isDue(11, 10.99))
			expect.truthy(TelegraphTiming.isDue(11, 11))
			expect.truthy(TelegraphTiming.isDue(11, 12))
		end)

		t.test("is never due without a render clock", function()
			expect.falsy(TelegraphTiming.isDue(11, nil))
		end)
	end)
end
