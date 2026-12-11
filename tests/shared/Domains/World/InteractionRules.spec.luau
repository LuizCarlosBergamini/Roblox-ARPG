--!strict
-- Interações conhecidas e quem fica com a tecla: o prompt visível ou a técnica.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local InteractionRules = require(ReplicatedStorage.Shared.Domains.World.InteractionRules)

local E = Enum.KeyCode.E
local Q = Enum.KeyCode.Q
local X = Enum.KeyCode.ButtonX

return function(t: any)
	local expect = t.expect

	t.describe("parse", function()
		t.test("accepts every known interaction and nothing else", function()
			for _, name in InteractionRules.INTERACTIONS do
				expect.equal(InteractionRules.parse(name), name)
			end
			expect.equal(InteractionRules.parse("forge"), nil)
			expect.equal(InteractionRules.parse(""), nil)
			expect.equal(InteractionRules.parse(nil), nil)
			expect.equal(InteractionRules.parse(1), nil)
		end)
	end)

	t.describe("keyClaimedByPrompt", function()
		t.test("a visible prompt claims its keyboard and gamepad keys only", function()
			local shown = { { keyboard = E, gamepad = X } }
			expect.truthy(InteractionRules.keyClaimedByPrompt(shown, E))
			expect.truthy(InteractionRules.keyClaimedByPrompt(shown, X))
			expect.falsy(InteractionRules.keyClaimedByPrompt(shown, Q))
		end)

		t.test("a hidden prompt gives the key back", function()
			expect.falsy(InteractionRules.keyClaimedByPrompt({}, E))
		end)

		t.test("any of several visible prompts claims its key", function()
			local shown = { { keyboard = E, gamepad = X }, { keyboard = Q, gamepad = X } }
			expect.truthy(InteractionRules.keyClaimedByPrompt(shown, Q))
		end)

		-- Prompt sem tecla (None) não toma entradas sem KeyCode.
		t.test("an unset key claims nothing", function()
			local none = Enum.KeyCode.None
			expect.falsy(InteractionRules.keyClaimedByPrompt({ { keyboard = none, gamepad = none } }, none))
		end)
	end)

	t.describe("routeKey", function()
		t.test("a free key presses and releases the technique", function()
			local held = {}
			expect.equal(InteractionRules.routeKey(held, E, "Begin", false), "Press")
			expect.equal(InteractionRules.routeKey(held, E, "End", false), "Release")
			expect.equal(InteractionRules.routeKey(held, E, "End", false), "Pass")
		end)

		t.test("a claimed key goes to the prompt, press and release", function()
			local held = {}
			expect.equal(InteractionRules.routeKey(held, E, "Begin", true), "Pass")
			expect.equal(InteractionRules.routeKey(held, E, "End", true), "Pass")
		end)

		-- Carregando ao entrar no alcance do prompt: soltar ainda dispara a técnica.
		t.test("a prompt shown mid-charge does not swallow the release", function()
			local held = {}
			InteractionRules.routeKey(held, E, "Begin", false)
			expect.equal(InteractionRules.routeKey(held, E, "End", true), "Release")
		end)

		-- O prompt some com a tecla apertada: soltar não vira soltura de técnica.
		t.test("a prompt hidden before the release does not release a technique", function()
			local held = {}
			InteractionRules.routeKey(held, E, "Begin", true)
			expect.equal(InteractionRules.routeKey(held, E, "End", false), "Pass")
		end)

		t.test("keys are tracked independently", function()
			local held = {}
			InteractionRules.routeKey(held, Q, "Begin", false)
			InteractionRules.routeKey(held, E, "Begin", true)
			expect.equal(InteractionRules.routeKey(held, E, "End", false), "Pass")
			expect.equal(InteractionRules.routeKey(held, Q, "End", false), "Release")
		end)
	end)
end
