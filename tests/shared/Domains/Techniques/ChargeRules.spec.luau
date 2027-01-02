--!strict
-- Carga: soltar cedo cancela; dano interpolado entre mínimo e total; trava na carga cheia.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ChargeRules = require(ReplicatedStorage.Shared.Domains.Techniques.ChargeRules)

local PARAMS = {
	minTime = 0.25,
	fullTime = 1.25,
	minMultiplier = 0.5,
	maxMultiplier = 1.5,
	moveSpeedMultiplier = 0.5,
}

return function(t: any)
	local expect = t.expect

	-- Antes do mínimo: cancela, sem multiplicador.
	t.test("releasing before minTime is TooShort", function()
		local outcome, multiplier = ChargeRules.release(10, 10.2499, PARAMS)
		expect.equal(outcome, "TooShort")
		expect.equal(multiplier, 0)
	end)

	-- Exatamente no mínimo: dispara com o multiplicador mínimo.
	t.test("releasing exactly at minTime fires at the minimum multiplier", function()
		local outcome, multiplier = ChargeRules.release(10, 10.25, PARAMS)
		expect.equal(outcome, "Fire")
		expect.near(multiplier, 0.5)
	end)

	-- Servidor: mede pela chegada do começo e do fim (jitter); quem soltou no mínimo pelo relógio
	-- dele não é recusado. O dano segue o tempo medido (multiplicador mínimo).
	t.test("the server grace fires a release that arrives a little short", function()
		local outcome, multiplier = ChargeRules.release(10, 10.125, PARAMS, 0.125)
		expect.equal(outcome, "Fire")
		expect.near(multiplier, 0.5)
		local early = ChargeRules.release(10, 10.12, PARAMS, 0.125)
		expect.equal(early, "TooShort")
		local negative = ChargeRules.release(10, 10.2499, PARAMS, -1)
		expect.equal(negative, "TooShort")
	end)

	-- No meio do caminho: interpolação linear.
	t.test("the multiplier is linear between minTime and fullTime", function()
		local _, multiplier = ChargeRules.release(0, 0.75, PARAMS)
		expect.near(multiplier, 1)
	end)

	-- Depois da carga total, trava no máximo.
	t.test("the multiplier caps at fullTime", function()
		local _, atFull = ChargeRules.release(0, 1.25, PARAMS)
		local _, later = ChargeRules.release(0, 60, PARAMS)
		expect.near(atFull, 1.5)
		expect.near(later, 1.5)
	end)

	-- Fração da UI: 0 no início, 1 na carga total, nunca passa disso nem fica negativa.
	t.test("fraction goes from 0 to 1 and clamps", function()
		expect.equal(ChargeRules.fraction(5, 5, PARAMS), 0)
		expect.near(ChargeRules.fraction(5, 5.625, PARAMS), 0.5)
		expect.equal(ChargeRules.fraction(5, 99, PARAMS), 1)
		expect.equal(ChargeRules.fraction(5, 4, PARAMS), 0)
	end)

	-- O estágio sobe exatamente no limite; sem estágios, a carga tem um só.
	t.test("stage goes up exactly at each threshold", function()
		local stages = { 0.4, 0.75 }
		expect.equal(ChargeRules.stage(0, stages), 1)
		expect.equal(ChargeRules.stage(0.399, stages), 1)
		expect.equal(ChargeRules.stage(0.4, stages), 2)
		expect.equal(ChargeRules.stage(0.749, stages), 2)
		expect.equal(ChargeRules.stage(0.75, stages), 3)
		expect.equal(ChargeRules.stage(1, stages), 3)
		expect.equal(ChargeRules.stage(1, nil), 1)
		expect.equal(ChargeRules.stage(1, {}), 1)
	end)

	-- Dados degenerados (fullTime = minTime) não dividem por zero.
	t.test("degenerate params do not divide by zero", function()
		local params = table.clone(PARAMS)
		params.fullTime = params.minTime
		expect.near(ChargeRules.multiplier(params.minTime, params), 1.5)
		params.fullTime = 0
		expect.equal(ChargeRules.fraction(0, 0, params), 1)
	end)
end
