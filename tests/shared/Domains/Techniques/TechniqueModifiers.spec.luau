--!strict
-- TechniqueModifiers: os modificadores do lançamento que o servidor e a prévia compartilham.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local ModifierStack = require(Shared.Domains.Combat.ModifierStack)
local Techniques = require(Shared.Domains.Techniques.Data.Techniques)
local TechniqueModifiers = require(Shared.Domains.Techniques.TechniqueModifiers)

return function(t: any)
	local expect = t.expect

	t.test("charge turns the multiplier into a More modifier", function()
		local modifier = TechniqueModifiers.charge(1.5)
		expect.equal(modifier.stat, "Damage")
		expect.equal(modifier.kind, "More")
		expect.near(modifier.value, 0.5)
		expect.equal(modifier.source, TechniqueModifiers.CHARGE_SOURCE)
		-- Carga mínima (0.5x) reduz o dano.
		expect.near(TechniqueModifiers.charge(0.5).value, -0.5)
		-- Multiplicador 1 não muda nada.
		local stack = ModifierStack.new({ TechniqueModifiers.charge(1) })
		expect.near(stack:evaluate({ "Damage" }, {}, 10), 10)
	end)

	t.test("the charge modifier scales the stack's damage by the multiplier", function()
		local stack = ModifierStack.new({ TechniqueModifiers.charge(1.5) })
		expect.near(stack:evaluate({ "Damage" }, {}, 20), 30)
	end)

	t.test("the echo set is the clone penalty followed by the support modifiers", function()
		local support: any = { stat = "Damage", kind = "More", value = 0.5, source = "support:Heavy" }
		local set = TechniqueModifiers.echoCloneSet(-0.5, { support })
		expect.equal(#set, 2)
		expect.equal(set[1].source, TechniqueModifiers.ECHO_SOURCE)
		expect.near(set[1].value, -0.5)
		expect.equal(set[2], support)
		-- Sem suportes, só o dano reduzido.
		expect.equal(#TechniqueModifiers.echoCloneSet(-0.5, {}), 1)
	end)

	t.test("the flicker splash modifier carries the technique's own reduction", function()
		local effect = Techniques.FlashStep.effect
		local modifier = TechniqueModifiers.flickerSplash(effect.splashDamageMore or 0)
		expect.equal(modifier.source, TechniqueModifiers.SPLASH_SOURCE)
		expect.near(modifier.value, effect.splashDamageMore or 0)
	end)

	t.test("the charge range is the technique's minimum and maximum multiplier", function()
		local params = Techniques.CelestialCannon.charge :: any
		local low, high = TechniqueModifiers.chargeRange(params)
		expect.near(low, params.minMultiplier)
		expect.near(high, params.maxMultiplier)
	end)
end
