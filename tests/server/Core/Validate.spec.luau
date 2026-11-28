--!strict
-- Regras de validação de payloads vindos do cliente (CLAUDE.md §8).
local ServerScriptService = game:GetService("ServerScriptService")
local Validate = require(ServerScriptService.Server.Core.Validate)

local SCHEMA = {
	amount = { type = "number", min = 0, max = 10 },
	count = { type = "integer", min = 1, max = 5 },
	label = { type = "string", maxLen = 4 },
	flag = { type = "boolean" },
	direction = { type = "Vector3", max = 2 },
	note = { type = "string", optional = true },
} :: any

local function validPayload(): { [string]: any }
	return { amount = 5, count = 3, label = "abc", flag = true, direction = Vector3.new(1, 0, 0) }
end

return function(t: any)
	local expect = t.expect

	local function rejects(payload: any)
		local ok = Validate.check(SCHEMA, payload)
		expect.falsy(ok)
	end

	local function withField(field: string, value: any): { [string]: any }
		local payload = validPayload()
		payload[field] = value
		return payload
	end

	-- Payload correto passa (com e sem o campo opcional).
	t.test("accepts a valid payload", function()
		expect.truthy(Validate.check(SCHEMA, validPayload()))
		expect.truthy(Validate.check(SCHEMA, withField("note", "hi")))
	end)

	-- Payload que não é tabela.
	t.test("rejects a non-table payload", function()
		rejects(nil)
		rejects(5)
		rejects("x")
	end)

	-- Tipos errados em cada campo.
	t.test("rejects wrong types", function()
		rejects(withField("amount", "5"))
		rejects(withField("count", "3"))
		rejects(withField("label", 1))
		rejects(withField("flag", 1))
		rejects(withField("direction", { X = 1, Y = 0, Z = 0 }))
	end)

	-- NaN e infinito em números e Vector3.
	t.test("rejects NaN and infinite numbers and vectors", function()
		rejects(withField("amount", 0 / 0))
		rejects(withField("amount", math.huge))
		rejects(withField("direction", Vector3.new(0 / 0, 0, 0)))
		rejects(withField("direction", Vector3.new(math.huge, 0, 0)))
	end)

	-- Campo obrigatório faltando.
	t.test("rejects a missing required field", function()
		rejects(withField("flag", nil))
	end)

	-- Campo que não está no schema.
	t.test("rejects an extra field", function()
		rejects(withField("hacked", true))
		local payload = validPayload() :: any
		payload[1] = "array part"
		rejects(payload)
	end)

	-- Limites de faixa, com as bordas aceitas.
	t.test("enforces min and max, edges included", function()
		expect.truthy(Validate.check(SCHEMA, withField("amount", 0)))
		expect.truthy(Validate.check(SCHEMA, withField("amount", 10)))
		rejects(withField("amount", -0.01))
		rejects(withField("amount", 10.01))
	end)

	-- integer recusa frações.
	t.test("rejects non-integer values for integer fields", function()
		rejects(withField("count", 2.5))
	end)

	-- String acima do maxLen.
	t.test("rejects strings over maxLen", function()
		expect.truthy(Validate.check(SCHEMA, withField("label", "abcd")))
		rejects(withField("label", "abcde"))
	end)

	-- String sem maxLen ainda tem um teto padrão.
	t.test("applies a default max length to strings without maxLen", function()
		rejects(withField("note", string.rep("a", 10000)))
	end)

	-- Vector3 acima da magnitude máxima.
	t.test("rejects Vector3 above max magnitude", function()
		rejects(withField("direction", Vector3.new(3, 0, 0)))
	end)
end
