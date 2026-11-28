--!strict
-- Regras do Signal: entrega para todos, disconnect para a entrega, once dispara uma vez.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Signal = require(ReplicatedStorage.Shared.Core.Signal)

return function(t: any)
	local expect = t.expect

	-- fire entrega os argumentos a todas as conexões.
	t.test("fire reaches every connection with its arguments", function()
		local signal = Signal.new()
		local received: { any } = {}
		signal:connect(function(a, b)
			table.insert(received, { a, b })
		end)
		signal:connect(function(a, b)
			table.insert(received, { a, b })
		end)
		signal:fire("x", 2)
		expect.deepEqual(received, { { "x", 2 }, { "x", 2 } })
	end)

	-- Depois de disconnect, o handler não recebe mais nada.
	t.test("disconnect stops delivery", function()
		local signal = Signal.new()
		local count = 0
		local connection = signal:connect(function()
			count += 1
		end)
		signal:fire()
		connection:disconnect()
		signal:fire()
		expect.equal(count, 1)
		expect.falsy(connection.connected)
	end)

	-- once dispara só no primeiro fire.
	t.test("once fires exactly one time", function()
		local signal = Signal.new()
		local count = 0
		signal:once(function()
			count += 1
		end)
		signal:fire()
		signal:fire()
		expect.equal(count, 1)
	end)

	-- disconnectAll remove todos os handlers.
	t.test("disconnectAll removes every handler", function()
		local signal = Signal.new()
		local count = 0
		signal:connect(function()
			count += 1
		end)
		signal:connect(function()
			count += 1
		end)
		signal:disconnectAll()
		signal:fire()
		expect.equal(count, 0)
	end)
end
