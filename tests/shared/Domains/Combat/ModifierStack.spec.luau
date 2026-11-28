--!strict
-- Regras do sistema único de modificadores (CLAUDE.md §9.6).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ModifierStack = require(ReplicatedStorage.Shared.Domains.Combat.ModifierStack)

local function mod(stat: string, kind: any, value: number, source: string?, conditionTags: { any }?): any
	return { stat = stat, kind = kind, value = value, source = source or "test", conditionTags = conditionTags }
end

return function(t: any)
	local expect = t.expect

	-- Pilha vazia devolve o valor base.
	t.test("an empty stack returns the base value", function()
		expect.equal(ModifierStack.new():evaluate({ "Damage" }, {}, 10), 10)
	end)

	-- Flat soma ao base antes dos multiplicadores.
	t.test("Flat adds to the base before multipliers", function()
		local stack = ModifierStack.new({ mod("Damage", "Flat", 5), mod("Damage", "Increased", 1) })
		expect.near(stack:evaluate({ "Damage" }, {}, 10), 30)
	end)

	-- Increased soma entre si: 50% + 50% = ×2.
	t.test("Increased values add together", function()
		local stack = ModifierStack.new({ mod("Damage", "Increased", 0.5), mod("Damage", "Increased", 0.5) })
		expect.near(stack:evaluate({ "Damage" }, {}, 10), 20)
	end)

	-- More multiplica: 20% e 50% = ×1.8, não ×1.7.
	t.test("More values multiply (1.2 × 1.5, not 1.7)", function()
		local stack = ModifierStack.new({ mod("Damage", "More", 0.2), mod("Damage", "More", 0.5) })
		expect.near(stack:evaluate({ "Damage" }, {}, 10), 18)
	end)

	-- conditionTags: só conta se o contexto tem todas as tags.
	t.test("conditionTags only apply when the context has them", function()
		local stack = ModifierStack.new({ mod("Damage", "Increased", 1, nil, { "Projectile" }) })
		expect.near(stack:evaluate({ "Damage" }, { "Projectile", "Energy" }, 10), 20)
		expect.near(stack:evaluate({ "Damage" }, { "Melee" }, 10), 10)
	end)

	-- Modificadores de outros stats são ignorados; vários stats pedidos somam.
	t.test("ignores other stats and combines the requested ones", function()
		local stack = ModifierStack.new({
			mod("Damage", "Increased", 0.5),
			mod("FireDamage", "Increased", 0.5),
			mod("CritChance", "Increased", 10),
		})
		expect.near(stack:evaluate({ "Damage" }, {}, 10), 15)
		expect.near(stack:evaluate({ "Damage", "FireDamage" }, {}, 10), 20)
	end)

	-- removeBySource remove só a fonte pedida.
	t.test("removeBySource removes only that source", function()
		local stack = ModifierStack.new({
			mod("Damage", "Flat", 5, "item:1"),
			mod("Damage", "Flat", 7, "item:2"),
			mod("Damage", "Flat", 1, "item:1"),
		})
		stack:removeBySource("item:1")
		expect.equal(stack:evaluate({ "Damage" }, {}, 0), 7)
	end)

	-- Increased total abaixo de −100% vira zero, nunca negativo.
	t.test("total Increased below -100% clamps to zero", function()
		local stack = ModifierStack.new({ mod("Damage", "Increased", -1.5) })
		expect.equal(stack:evaluate({ "Damage" }, {}, 10), 0)
	end)

	-- More de −100% ou menos zera, nunca inverte o sinal.
	t.test("More of -100% or less clamps to zero", function()
		local stack = ModifierStack.new({ mod("Damage", "More", -2) })
		expect.equal(stack:evaluate({ "Damage" }, {}, 10), 0)
	end)

	-- sum devolve os totais separados.
	t.test("sum returns separate totals", function()
		local stack = ModifierStack.new({
			mod("Damage", "Flat", 3),
			mod("Damage", "Increased", 0.25),
			mod("Damage", "More", 1),
		})
		local totals = stack:sum({ "Damage" }, {})
		expect.equal(totals.flat, 3)
		expect.near(totals.increased, 0.25)
		expect.near(totals.more, 2)
	end)
end
