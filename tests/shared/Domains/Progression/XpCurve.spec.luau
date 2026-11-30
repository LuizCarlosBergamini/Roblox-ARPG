--!strict
-- Curva de XP: XP para o próximo nível, soma com vários níveis, teto no nível máximo.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local XpCurve = require(ReplicatedStorage.Shared.Domains.Progression.XpCurve)

-- Curva fixa do teste: 10, 20, 30... (independe do balanceamento em Constants).
local CURVE = { base = 10, linear = 10, quadratic = 0 }

return function(t: any)
	local expect = t.expect

	t.describe("xpToNext", function()
		-- Nível 1 usa a base; a curva cresce com o nível.
		t.test("level 1 is the base and the curve grows", function()
			expect.equal(XpCurve.xpToNext(1, CURVE, 100), 10)
			expect.equal(XpCurve.xpToNext(2, CURVE, 100), 20)
			expect.equal(XpCurve.xpToNext(5, CURVE, 100), 50)
		end)

		-- A curva real (Constants) bate com a tabela comentada: 30, 50, 80, 120, 170, 230.
		t.test("the real curve matches the documented values", function()
			local expected = { 30, 50, 80, 120, 170, 230 }
			for level, value in expected do
				expect.equal(XpCurve.xpToNext(level), value)
			end
		end)

		-- Curva real é estritamente crescente até o máximo e o máximo não tem próximo.
		t.test("the real curve strictly grows up to MAX_LEVEL, which has no next level", function()
			local previous = 0
			for level = 1, Constants.MAX_LEVEL - 1 do
				local need = XpCurve.xpToNext(level)
				if need <= previous then
					error(`xpToNext({level}) = {need} não cresceu`)
				end
				previous = need
			end
			expect.equal(XpCurve.xpToNext(Constants.MAX_LEVEL), 0)
		end)

		-- Nível fora da faixa é limitado (0/negativo vira 1; acima do máximo vira o máximo).
		t.test("out-of-range levels are clamped", function()
			expect.equal(XpCurve.xpToNext(0, CURVE, 100), 10)
			expect.equal(XpCurve.xpToNext(-5, CURVE, 100), 10)
			expect.equal(XpCurve.xpToNext(250, CURVE, 100), 0)
		end)
	end)

	t.describe("addXp", function()
		-- Abaixo do necessário: só acumula.
		t.test("below the threshold only accumulates", function()
			local level, xp, gained = XpCurve.addXp(1, 0, 9, CURVE, 100)
			expect.equal(level, 1)
			expect.equal(xp, 9)
			expect.equal(gained, 0)
		end)

		-- Exatamente o necessário sobe e zera.
		t.test("exactly the threshold levels up with 0 left", function()
			local level, xp, gained = XpCurve.addXp(1, 0, 10, CURVE, 100)
			expect.equal(level, 2)
			expect.equal(xp, 0)
			expect.equal(gained, 1)
		end)

		-- Muito XP de uma vez sobe vários níveis e sobra o resto.
		t.test("a large amount gains several levels and keeps the overflow", function()
			-- 10 + 20 + 30 = 60 → nível 4, sobram 5.
			local level, xp, gained = XpCurve.addXp(1, 0, 65, CURVE, 100)
			expect.equal(level, 4)
			expect.equal(xp, 5)
			expect.equal(gained, 3)
		end)

		-- 99 → 100 e para no teto, com XP zerado.
		t.test("99 to 100 caps and clears the XP", function()
			local level, xp, gained = XpCurve.addXp(99, 0, 1e12, CURVE, 100)
			expect.equal(level, 100)
			expect.equal(xp, 0)
			expect.equal(gained, 1)
			local again, againXp, againGained = XpCurve.addXp(100, 0, 500, CURVE, 100)
			expect.equal(again, 100)
			expect.equal(againXp, 0)
			expect.equal(againGained, 0)
		end)

		-- Zero, negativo e NaN não mudam nada (e XP negativo salvo vira 0).
		t.test("zero, negative and NaN amounts change nothing", function()
			for _, amount in { 0, -50, 0 / 0 } do
				local level, xp, gained = XpCurve.addXp(3, 7, amount, CURVE, 100)
				expect.equal(level, 3)
				expect.equal(xp, 7)
				expect.equal(gained, 0)
			end
			local _, xp = XpCurve.addXp(1, -20, 0, CURVE, 100)
			expect.equal(xp, 0)
		end)

		-- XP já guardado acima do necessário (curva mudou) é resolvido com quantia 0.
		t.test("stored XP above the threshold resolves with a zero amount", function()
			local level, xp, gained = XpCurve.addXp(1, 35, 0, CURVE, 100)
			expect.equal(level, 3)
			expect.equal(xp, 5)
			expect.equal(gained, 2)
		end)
	end)

	t.describe("fraction", function()
		-- Fração limitada a 0..1; sem próximo nível, cheia.
		t.test("is clamped to 0..1 and full when there is no next level", function()
			expect.equal(XpCurve.fraction(5, 10), 0.5)
			expect.equal(XpCurve.fraction(-1, 10), 0)
			expect.equal(XpCurve.fraction(20, 10), 1)
			expect.equal(XpCurve.fraction(0, 0), 1)
		end)
	end)
end
