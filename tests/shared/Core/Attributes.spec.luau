--!strict
-- Regras de leitura de Attributes do Studio: tipo, faixa, valores permitidos e reserva.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)

local SPEC = {
	Speed = { default = 10, min = 0, max = 100 },
	Label = { default = "a", oneOf = { "a", "b" } },
	Enabled = { default = true },
	Tint = { default = Color3.new(1, 0, 0) },
} :: any

local function validRaw(): { [string]: any }
	return { Speed = 50, Label = "b", Enabled = false, Tint = Color3.new(0, 1, 0) }
end

return function(t: any)
	local expect = t.expect

	-- Valores válidos passam intactos e sem problemas.
	t.test("valid values pass through with no problems", function()
		local raw = validRaw()
		local values, problems = Attributes.sanitize(raw, SPEC)
		expect.equal(#problems, 0)
		expect.equal(values.Speed, 50)
		expect.equal(values.Label, "b")
		expect.equal(values.Enabled, false)
		expect.equal(values.Tint, raw.Tint)
	end)

	-- Attribute faltando usa o default e registra o problema.
	t.test("a missing attribute uses the default and reports it", function()
		local raw = validRaw()
		raw.Speed = nil
		local values, problems = Attributes.sanitize(raw, SPEC)
		expect.equal(values.Speed, 10)
		expect.equal(#problems, 1)
	end)

	-- Tipo errado usa o default e registra o problema.
	t.test("a wrong type uses the default and reports it", function()
		local raw = validRaw()
		raw.Speed = "fast"
		raw.Enabled = 1
		local values, problems = Attributes.sanitize(raw, SPEC)
		expect.equal(values.Speed, 10)
		expect.equal(values.Enabled, true)
		expect.equal(#problems, 2)
	end)

	-- Fora da faixa é limitado ao mínimo/máximo; as bordas são aceitas.
	t.test("out-of-range numbers are clamped, edges accepted", function()
		local low = validRaw()
		low.Speed = -5
		local high = validRaw()
		high.Speed = 500
		local edge = validRaw()
		edge.Speed = 100
		local lowValues, lowProblems = Attributes.sanitize(low, SPEC)
		local highValues = Attributes.sanitize(high, SPEC)
		local edgeValues, edgeProblems = Attributes.sanitize(edge, SPEC)
		expect.equal(lowValues.Speed, 0)
		expect.equal(#lowProblems, 1)
		expect.equal(highValues.Speed, 100)
		expect.equal(edgeValues.Speed, 100)
		expect.equal(#edgeProblems, 0)
	end)

	-- NaN nunca passa.
	t.test("NaN uses the default", function()
		local raw = validRaw()
		raw.Speed = 0 / 0
		local values = Attributes.sanitize(raw, SPEC)
		expect.equal(values.Speed, 10)
	end)

	-- String fora da lista permitida usa o default.
	t.test("a string outside oneOf uses the default", function()
		local raw = validRaw()
		raw.Label = "z"
		local values, problems = Attributes.sanitize(raw, SPEC)
		expect.equal(values.Label, "a")
		expect.equal(#problems, 1)
	end)

	-- Attributes extras (não pedidos) são ignorados.
	t.test("extra attributes are ignored", function()
		local raw = validRaw()
		raw.Unrelated = 123
		local values, problems = Attributes.sanitize(raw, SPEC)
		expect.equal(values.Unrelated, nil)
		expect.equal(#problems, 0)
	end)
end
