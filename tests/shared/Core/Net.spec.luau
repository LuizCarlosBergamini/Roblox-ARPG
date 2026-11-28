--!strict
-- Regra do pipeline do servidor: RateLimiter → Validate → handler.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Net = require(ReplicatedStorage.Shared.Core.Net.Net)

local DEF = {
	direction = "ToServer",
	reliable = true,
	schema = { value = { type = "number" } },
	rateLimit = { count = 1, window = 1 },
} :: any

local FAKE_PLAYER = { Name = "Tester" } :: any

return function(t: any)
	local expect = t.expect

	-- Guarda falsa que registra as chamadas.
	local function makeGuard(allow: boolean, valid: boolean)
		local calls = { allow = 0, validate = 0, rejects = {} :: { string } }
		local guard = {
			rateLimiter = {
				allow = function()
					calls.allow += 1
					return allow
				end,
				clear = function() end,
			},
			validate = function()
				calls.validate += 1
				return valid, if valid then nil else "bad"
			end,
			now = function()
				return 0
			end,
			onReject = function(_player, _name, reason)
				table.insert(calls.rejects, reason)
			end,
		}
		return guard :: any, calls
	end

	-- Chamada barrada no rate limit nem chega ao Validate nem ao handler.
	t.test("a rate-limited call never reaches validate or the handler", function()
		local guard, calls = makeGuard(false, true)
		local handled = 0
		Net.makeServerHandler("Test", DEF, guard, function()
			handled += 1
		end)(FAKE_PLAYER, { value = 1 })
		expect.equal(calls.validate, 0)
		expect.equal(handled, 0)
		expect.equal(calls.rejects[1], "rate limit")
	end)

	-- Payload inválido nunca chega ao handler.
	t.test("an invalid payload never reaches the handler", function()
		local guard, calls = makeGuard(true, false)
		local handled = 0
		Net.makeServerHandler("Test", DEF, guard, function()
			handled += 1
		end)(FAKE_PLAYER, { value = "x" })
		expect.equal(calls.validate, 1)
		expect.equal(handled, 0)
		expect.equal(calls.rejects[1], "bad")
	end)

	-- Payload válido chega com (player, payload).
	t.test("a valid call reaches the handler with player and payload", function()
		local guard = makeGuard(true, true)
		local gotPlayer, gotPayload = nil, nil
		local payload = { value = 1 }
		Net.makeServerHandler("Test", DEF, guard, function(player, p)
			gotPlayer, gotPayload = player, p
		end)(FAKE_PLAYER, payload)
		expect.equal(gotPlayer, FAKE_PLAYER)
		expect.equal(gotPayload, payload)
	end)

	-- Remote ToServer sem schema/rateLimit não pode virar handler.
	t.test("refuses a definition without schema or rateLimit", function()
		local guard = makeGuard(true, true)
		expect.throws(function()
			Net.makeServerHandler("Test", { direction = "ToServer", reliable = true } :: any, guard, function() end)
		end, "schema")
	end)

	t.describe("selectNear", function()
		-- Dentro do raio (inclusive a borda) entra; fora, não.
		t.test("keeps keys within the radius, edge included", function()
			local positions = {
				a = Vector3.new(0, 0, 0),
				b = Vector3.new(10, 0, 0),
				c = Vector3.new(10.01, 0, 0),
			}
			local selected = Net.selectNear(positions, Vector3.zero, 10)
			table.sort(selected)
			expect.deepEqual(selected, { "a", "b" })
		end)

		-- Distância é 3D (altura conta) e lista vazia devolve vazio.
		t.test("uses 3D distance and handles empty input", function()
			expect.deepEqual(Net.selectNear({ a = Vector3.new(0, 20, 0) }, Vector3.zero, 10), {})
			expect.deepEqual(Net.selectNear({}, Vector3.zero, 10), {})
		end)

		-- Raio zero só pega quem está exatamente no centro.
		t.test("radius zero only keeps the exact center", function()
			expect.deepEqual(Net.selectNear({ a = Vector3.zero, b = Vector3.new(0.1, 0, 0) }, Vector3.zero, 0), { "a" })
		end)
	end)
end
