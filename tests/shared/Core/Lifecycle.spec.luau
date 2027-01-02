--!strict
-- Regras do ciclo de vida (CLAUDE.md §7).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)

local FAKE_NET = {} :: any

return function(t: any)
	local expect = t.expect

	local function makeModule(name: string, log: { string }): any
		return {
			name = name,
			init = function()
				table.insert(log, name .. ".init")
			end,
			start = function()
				table.insert(log, name .. ".start")
			end,
		}
	end

	-- Todos os init rodam antes de qualquer start, na ordem da lista.
	t.test("runs every init before any start, in list order", function()
		local log = {}
		Lifecycle.runModules({ makeModule("A", log), makeModule("B", log) }, { net = FAKE_NET })
		expect.deepEqual(log, { "A.init", "B.init", "A.start", "B.start" })
	end)

	-- Módulos sem init/start são aceitos.
	t.test("accepts modules without init or start", function()
		local ok, err = pcall(Lifecycle.runModules :: (any, any) -> any, { { name = "Bare" } }, { net = FAKE_NET })
		expect.truthy(ok, tostring(err))
	end)

	-- ctx.get devolve outros módulos e ctx.net é repassado.
	t.test("ctx.get returns modules and ctx.net is passed through", function()
		local captured: any = nil
		local b = { name = "B" }
		local a = {
			name = "A",
			init = function(_self, ctx)
				captured = ctx
			end,
		}
		Lifecycle.runModules({ a, b }, { net = FAKE_NET })
		expect.equal(captured.get("B"), b)
		expect.equal(captured.net, FAKE_NET)
	end)

	-- ctx.get com nome desconhecido falha com mensagem clara.
	t.test("ctx.get errors on an unknown name", function()
		local captured: any = nil
		Lifecycle.runModules({
			{
				name = "A",
				init = function(_self, ctx)
					captured = ctx
				end,
			},
		}, { net = FAKE_NET })
		expect.throws(function()
			captured.get("Missing")
		end, "Missing")
	end)

	-- Módulo sem name é rejeitado antes de qualquer init.
	t.test("rejects a module without a name", function()
		local log = {}
		expect.throws(function()
			Lifecycle.runModules({ makeModule("A", log), {} }, { net = FAKE_NET })
		end, "name")
		expect.equal(#log, 0)
	end)

	-- Dois módulos com o mesmo name são rejeitados.
	t.test("rejects duplicate names", function()
		expect.throws(function()
			Lifecycle.runModules({ { name = "A" }, { name = "A" } }, { net = FAKE_NET })
		end, "duplicado")
	end)

	-- Erro no init é relançado com o nome do módulo e a fase.
	t.test("re-throws an init error with the module name", function()
		local message = expect.throws(function()
			Lifecycle.runModules({
				{
					name = "Broken",
					init = function()
						error("boom")
					end,
				},
			}, { net = FAKE_NET })
		end)
		expect.truthy(string.find(message, "Broken.init", 1, true))
		expect.truthy(string.find(message, "boom", 1, true))
	end)
end
