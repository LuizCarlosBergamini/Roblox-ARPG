--!strict
-- Poção de vida: cargas com fração, cura em 2 s, recusas sem gasto, enchimento por mortes.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PotionConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.PotionConfig)
local PotionRules = require(ReplicatedStorage.Shared.Domains.Combat.PotionRules)

-- Config fixa do teste: independe do balanceamento em Data/.
local CONFIG: PotionConfig.PotionConfig = {
	maxCharges = 3,
	healFraction = 0.4,
	healDuration = 2,
	refillNormal = 1 / 12,
	refillRare = 1 / 3,
	refillBoss = 1,
}

return function(t: any)
	local expect = t.expect

	t.describe("data", function()
		t.test("the real config is sane", function()
			expect.truthy(PotionConfig.maxCharges >= 1)
			expect.truthy(PotionConfig.healFraction > 0 and PotionConfig.healFraction <= 1)
			expect.truthy(PotionConfig.healDuration > 0)
			expect.truthy(PotionConfig.refillNormal > 0)
			-- Raro e chefe pagam mais que o normal.
			expect.truthy(PotionConfig.refillRare > PotionConfig.refillNormal)
			expect.truthy(PotionConfig.refillBoss >= PotionConfig.refillRare)
			-- Uma morte nunca enche mais que uma carga inteira.
			expect.truthy(PotionConfig.refillBoss <= 1)
		end)
	end)

	t.describe("canUse", function()
		-- Entra-se no jogo com tudo.
		t.test("a new state has every charge", function()
			local state = PotionRules.newState(CONFIG)
			expect.equal(state.charges, 3)
			expect.equal(PotionRules.wholeCharges(state.charges), 3)
		end)

		t.test("ok with a charge, hurt and alive", function()
			local state = PotionRules.newState(CONFIG)
			expect.equal(PotionRules.canUse(state, 10, 50, 100, true), "Ok")
		end)

		t.test("refuses when dead, before anything else", function()
			local state = PotionRules.newState(CONFIG)
			state.charges = 0
			expect.equal(PotionRules.canUse(state, 10, 0, 100, false), "Dead")
		end)

		t.test("refuses with no whole charge, even with a fraction", function()
			local state = PotionRules.newState(CONFIG)
			state.charges = 0.99
			expect.equal(PotionRules.canUse(state, 10, 50, 100, true), "NoCharge")
			state.charges = 0
			expect.equal(PotionRules.canUse(state, 10, 50, 100, true), "NoCharge")
		end)

		-- Não desperdiça uma carga com a vida cheia.
		t.test("refuses at full health", function()
			local state = PotionRules.newState(CONFIG)
			expect.equal(PotionRules.canUse(state, 10, 100, 100, true), "FullHealth")
			expect.equal(PotionRules.canUse(state, 10, 120, 100, true), "FullHealth")
		end)

		-- Sem empilhar: três toques seguidos não curam 120%.
		t.test("refuses while a heal is running, accepts the instant it ends", function()
			local state = PotionRules.newState(CONFIG)
			PotionRules.use(state, 10, 100, CONFIG)
			expect.equal(PotionRules.canUse(state, 11, 50, 100, true), "Busy")
			expect.equal(PotionRules.canUse(state, 11.999, 50, 100, true), "Busy")
			expect.equal(PotionRules.canUse(state, 12, 50, 100, true), "Ok")
		end)
	end)

	t.describe("use and step", function()
		t.test("using spends exactly one charge", function()
			local state = PotionRules.newState(CONFIG)
			PotionRules.use(state, 0, 100, CONFIG)
			expect.near(state.charges, 2)
			state.charges = 1.5
			PotionRules.use(state, 100, 100, CONFIG)
			expect.near(state.charges, 0.5)
		end)

		-- 40% de 200 de vida = 80, em ritmo constante de 40/s por 2 s.
		t.test("the heal is the fraction of max health, evenly over the duration", function()
			local state = PotionRules.newState(CONFIG)
			PotionRules.use(state, 0, 200, CONFIG)
			expect.near(state.healPerSecond, 40)
			expect.near(PotionRules.step(state, 0.5), 20)
			expect.near(PotionRules.step(state, 1), 20)
		end)

		-- A soma de passos irregulares fecha em healFraction × vida máxima, nem mais nem menos.
		t.test("uneven steps always add up to the whole heal", function()
			local state = PotionRules.newState(CONFIG)
			PotionRules.use(state, 5, 150, CONFIG)
			local total = 0
			for _, now in { 5.016, 5.1, 5.1, 5.7, 6.3, 6.9, 7, 7.5, 12 } do
				total += PotionRules.step(state, now)
			end
			expect.near(total, 60, 1e-9)
			expect.falsy(PotionRules.isHealing(state, 8))
		end)

		-- Servidor atrasado: um passo gigante não cura além do que resta.
		t.test("a late step is capped at the end of the heal", function()
			local state = PotionRules.newState(CONFIG)
			PotionRules.use(state, 0, 100, CONFIG)
			expect.near(PotionRules.step(state, 100), 40)
			expect.near(PotionRules.step(state, 101), 0)
		end)

		t.test("stepping with no heal or no time elapsed gives nothing", function()
			local state = PotionRules.newState(CONFIG)
			expect.equal(PotionRules.step(state, 50), 0)
			PotionRules.use(state, 10, 100, CONFIG)
			expect.equal(PotionRules.step(state, 10), 0)
			expect.equal(PotionRules.step(state, 9), 0)
		end)

		-- A vida máxima vale a do INSTANTE do uso (subir de nível depois não muda a cura em curso).
		t.test("the heal uses the max health at the moment of use", function()
			local state = PotionRules.newState(CONFIG)
			PotionRules.use(state, 0, 100, CONFIG)
			expect.near(PotionRules.step(state, 2), 40)
		end)

		t.test("cancelling stops the heal", function()
			local state = PotionRules.newState(CONFIG)
			PotionRules.use(state, 0, 100, CONFIG)
			PotionRules.cancelHealing(state)
			expect.falsy(PotionRules.isHealing(state, 0.5))
			expect.equal(PotionRules.step(state, 1), 0)
		end)
	end)

	t.describe("refill", function()
		-- 12 mortes normais fecham UMA carga, mesmo com o erro do ponto flutuante.
		t.test("twelve normal kills make one charge", function()
			local state = PotionRules.newState(CONFIG)
			state.charges = 0
			local normal = PotionRules.killRefill(false, false, CONFIG)
			for _ = 1, 11 do
				PotionRules.refill(state, normal, CONFIG)
			end
			expect.equal(PotionRules.wholeCharges(state.charges), 0)
			PotionRules.refill(state, normal, CONFIG)
			expect.equal(PotionRules.wholeCharges(state.charges), 1)
		end)

		t.test("three rare kills make one charge", function()
			local state = PotionRules.newState(CONFIG)
			state.charges = 0
			local rare = PotionRules.killRefill(true, false, CONFIG)
			for _ = 1, 3 do
				PotionRules.refill(state, rare, CONFIG)
			end
			expect.equal(PotionRules.wholeCharges(state.charges), 1)
		end)

		t.test("the boss beats rare, and rare beats normal", function()
			expect.near(PotionRules.killRefill(false, true, CONFIG), 1)
			expect.near(PotionRules.killRefill(true, true, CONFIG), 1)
			expect.near(PotionRules.killRefill(true, false, CONFIG), 1 / 3)
			expect.near(PotionRules.killRefill(false, false, CONFIG), 1 / 12)
		end)

		t.test("charges never pass the maximum", function()
			local state = PotionRules.newState(CONFIG)
			PotionRules.refill(state, 5, CONFIG)
			expect.equal(state.charges, 3)
			state.charges = 2.9
			PotionRules.refill(state, 1, CONFIG)
			expect.equal(state.charges, 3)
		end)

		t.test("a zero or negative refill changes nothing", function()
			local state = PotionRules.newState(CONFIG)
			state.charges = 1.25
			PotionRules.refill(state, 0, CONFIG)
			PotionRules.refill(state, -2, CONFIG)
			expect.near(state.charges, 1.25)
		end)

		t.test("refillFull restores every charge (checkpoint, respawn)", function()
			local state = PotionRules.newState(CONFIG)
			state.charges = 0.2
			PotionRules.refillFull(state, CONFIG)
			expect.equal(state.charges, 3)
		end)
	end)

	t.describe("display", function()
		t.test("the partial fraction is the progress of the next charge", function()
			expect.near(PotionRules.partialFraction(2.25, CONFIG), 0.25)
			expect.near(PotionRules.partialFraction(0, CONFIG), 0)
			expect.near(PotionRules.partialFraction(0.5, CONFIG), 0.5)
		end)

		t.test("a full potion shows no partial bar", function()
			expect.equal(PotionRules.partialFraction(3, CONFIG), 0)
		end)

		-- 11/12 + 1/12 em ponto flutuante dá 0.99999…: mostra 1 carga, não 0.
		t.test("whole charges tolerate float error", function()
			local charges = 0
			for _ = 1, 12 do
				charges += 1 / 12
			end
			expect.equal(PotionRules.wholeCharges(charges), 1)
		end)
	end)
end
