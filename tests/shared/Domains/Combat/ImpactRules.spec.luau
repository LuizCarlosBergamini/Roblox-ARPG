--!strict
-- Peso dos golpes: quem congela, quanto, de quanto em quanto tempo, e o tremor que sempre acaba em zero.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ImpactRules = require(ReplicatedStorage.Shared.Domains.Combat.ImpactRules)

local CONFIG: ImpactRules.Config = {
	bigHit = 0.3,
	fullHit = 0.8,
	critBonus = 0.5,
	hitstopMin = 0.06,
	hitstopMax = 0.1,
	cooldown = 0.35,
	shakeMin = 0.2,
	shakeMax = 0.4,
	touchShakeScale = 0.5,
}

local function with(changes: { [string]: number }): ImpactRules.Config
	local config: any = table.clone(CONFIG)
	for key, value in changes do
		config[key] = value
	end
	return config
end

return function(t: any)
	local expect = t.expect

	t.describe("hitstopSeconds", function()
		t.test("small hits do not freeze", function()
			expect.equal(ImpactRules.hitstopSeconds(10, 100, false, CONFIG), 0)
			expect.equal(ImpactRules.hitstopSeconds(29.9, 100, false, CONFIG), 0)
		end)
		t.test("starts at the minimum exactly on the threshold and grows with the hit", function()
			expect.near(ImpactRules.hitstopSeconds(30, 100, false, CONFIG), 0.06)
			expect.near(ImpactRules.hitstopSeconds(55, 100, false, CONFIG), 0.08)
		end)
		t.test("is capped for huge hits, even on a crit", function()
			expect.near(ImpactRules.hitstopSeconds(80, 100, false, CONFIG), 0.1)
			expect.near(ImpactRules.hitstopSeconds(1e9, 100, false, CONFIG), 0.1)
			expect.near(ImpactRules.hitstopSeconds(1e9, 100, true, CONFIG), 0.1)
		end)
		-- Num chefe (1500 de vida) nenhum golpe é "grande": o crítico é o que pesa.
		t.test("a crit always freezes, and adds to a big hit", function()
			expect.near(ImpactRules.hitstopSeconds(30, 1500, true, CONFIG), 0.08)
			expect.near(ImpactRules.hitstopSeconds(55, 100, true, CONFIG), 0.1)
			expect.truthy(
				ImpactRules.hitstopSeconds(35, 100, true, CONFIG) > ImpactRules.hitstopSeconds(35, 100, false, CONFIG)
			)
		end)
		t.test("no damage, no health or NaN never freezes", function()
			expect.equal(ImpactRules.hitstopSeconds(0, 100, true, CONFIG), 0)
			expect.equal(ImpactRules.hitstopSeconds(-5, 100, true, CONFIG), 0)
			expect.equal(ImpactRules.hitstopSeconds(50, 0, true, CONFIG), 0)
			expect.equal(ImpactRules.hitstopSeconds(0 / 0, 100, true, CONFIG), 0)
		end)
		-- Ajuste ao vivo no Studio pode deixar FullHit abaixo de BigHit: sem divisão por zero.
		t.test("survives fullHit at or below bigHit", function()
			for _, fullHit in { 0.3, 0.1 } do
				local config = with({ fullHit = fullHit })
				expect.equal(ImpactRules.hitstopSeconds(29, 100, false, config), 0)
				expect.near(ImpactRules.hitstopSeconds(30, 100, false, config), 0.1)
				expect.near(ImpactRules.hitstopSeconds(1, 100, true, config), 0.08)
			end
		end)
	end)

	t.describe("isReady", function()
		t.test("impacts do not stack inside the cooldown", function()
			expect.truthy(ImpactRules.isReady(nil, 10, 0.35))
			expect.falsy(ImpactRules.isReady(10, 10, 0.35)) -- outro alvo do mesmo golpe
			expect.falsy(ImpactRules.isReady(10, 10.34, 0.35))
			expect.truthy(ImpactRules.isReady(10, 10.36, 0.35))
			expect.truthy(ImpactRules.isReady(10, 10, 0))
		end)
	end)

	t.describe("shake", function()
		t.test("amplitude follows the same strength as the hitstop", function()
			expect.equal(ImpactRules.shakeAmplitude(10, 100, false, 1, CONFIG), 0)
			expect.near(ImpactRules.shakeAmplitude(30, 100, false, 1, CONFIG), 0.2)
			expect.near(ImpactRules.shakeAmplitude(1e9, 100, true, 1, CONFIG), 0.4)
			expect.near(ImpactRules.shakeAmplitude(1e9, 100, true, 0.5, CONFIG), 0.2)
		end)
		t.test("releasing a charge shakes more on each stage, and not at all on the first", function()
			expect.equal(ImpactRules.releaseAmplitude(1, 3, 1, CONFIG), 0)
			expect.near(ImpactRules.releaseAmplitude(2, 3, 1, CONFIG), 0.3)
			expect.near(ImpactRules.releaseAmplitude(3, 3, 1, CONFIG), 0.4)
			expect.near(ImpactRules.releaseAmplitude(9, 3, 1, CONFIG), 0.4)
			expect.near(ImpactRules.releaseAmplitude(3, 3, 0.5, CONFIG), 0.2)
			expect.equal(ImpactRules.releaseAmplitude(3, 3, 0, CONFIG), 0)
			expect.equal(ImpactRules.releaseAmplitude(1, 1, 1, CONFIG), 0) -- técnica sem estágios
		end)
		t.test("is weaker on touch and off when the device asks for less motion", function()
			expect.equal(ImpactRules.shakeScale(false, false, CONFIG), 1)
			expect.equal(ImpactRules.shakeScale(true, false, CONFIG), 0.5)
			expect.equal(ImpactRules.shakeScale(false, true, CONFIG), 0)
			expect.equal(ImpactRules.shakeScale(true, true, CONFIG), 0)
		end)
		t.test("decays to exactly zero and never leaves the amplitude", function()
			local early, late = 0, 0
			for step = 0, 200 do
				local elapsed = step / 1000
				local size = ImpactRules.shakeOffset(0.4, elapsed, 0.2).Magnitude
				expect.truthy(size <= 0.4)
				if elapsed < 0.05 then
					early = math.max(early, size)
				elseif elapsed >= 0.15 then
					late = math.max(late, size)
				end
			end
			expect.truthy(early > 0.2)
			expect.truthy(late < early * 0.1)
			expect.equal(ImpactRules.shakeOffset(0.4, 0.2, 0.2), Vector3.zero)
			expect.equal(ImpactRules.shakeOffset(0.4, 5, 0.2), Vector3.zero)
		end)
		t.test("no amplitude, no duration or a negative time is still", function()
			expect.equal(ImpactRules.shakeOffset(0, 0.01, 0.2), Vector3.zero)
			expect.equal(ImpactRules.shakeOffset(0.4, 0, 0), Vector3.zero)
			expect.equal(ImpactRules.shakeOffset(0.4, -0.1, 0.2), Vector3.zero)
		end)
		t.test("moves only in the screen plane", function()
			expect.equal(ImpactRules.shakeOffset(0.4, 0.03, 0.2).Z, 0)
		end)
	end)
end
