--!strict
-- Velocidade de andar: multiplicadores por fonte se multiplicam e nunca ficam negativos.
-- O stat MoveSpeed vira o multiplicador "stats", limitado a MOVE_SPEED_CAP.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local ModifierStack = require(ReplicatedStorage.Shared.Domains.Combat.ModifierStack)
local SpeedRules = require(ReplicatedStorage.Shared.Domains.Movement.SpeedRules)

local function moveSpeed(kind: any, value: number): any
	return { stat = "MoveSpeed", kind = kind, value = value, source = "test" }
end

return function(t: any)
	local expect = t.expect

	-- Sem fontes, velocidade base.
	t.test("no multipliers keeps the base speed", function()
		expect.equal(SpeedRules.walkSpeed(16, {}), 16)
	end)

	-- Fontes se multiplicam.
	t.test("multipliers from several sources multiply", function()
		expect.near(SpeedRules.walkSpeed(16, { charge = 0.5, chill = 0.5 }), 4)
	end)

	-- Negativo vira zero (nunca anda para trás).
	t.test("negative values clamp to zero", function()
		expect.equal(SpeedRules.walkSpeed(16, { bad = -2 }), 0)
		expect.equal(SpeedRules.walkSpeed(-5, {}), 0)
	end)

	t.describe("statMultiplier", function()
		-- Sem MoveSpeed no stack: velocidade normal.
		t.test("an empty stack gives 1", function()
			expect.equal(SpeedRules.statMultiplier(ModifierStack.new()), 1)
		end)

		-- 0% de MoveSpeed também é 1.
		t.test("zero increased move speed gives 1", function()
			expect.equal(SpeedRules.statMultiplier(ModifierStack.new({ moveSpeed("Increased", 0) })), 1)
		end)

		t.test("increased move speed adds to 1", function()
			local stack = ModifierStack.new({ moveSpeed("Increased", 0.05), moveSpeed("Increased", 0.1) })
			expect.near(SpeedRules.statMultiplier(stack), 1.15)
		end)

		t.test("is capped at MOVE_SPEED_CAP", function()
			local stack = ModifierStack.new({ moveSpeed("Increased", 10) })
			expect.equal(SpeedRules.statMultiplier(stack), Constants.MOVE_SPEED_CAP)
			local exact = ModifierStack.new({ moveSpeed("Increased", Constants.MOVE_SPEED_CAP - 1) })
			expect.near(SpeedRules.statMultiplier(exact), Constants.MOVE_SPEED_CAP)
		end)

		-- Lentidão maior que 100% para em 0 (nunca negativo).
		t.test("reduced move speed never goes below 0", function()
			local stack = ModifierStack.new({ moveSpeed("Increased", -3) })
			expect.equal(SpeedRules.statMultiplier(stack), 0)
		end)

		t.test("combined with other sources by walkSpeed", function()
			local stats = SpeedRules.statMultiplier(ModifierStack.new({ moveSpeed("Increased", 0.25) }))
			expect.near(SpeedRules.walkSpeed(16, { stats = stats, charge = 0.5 }), 10)
		end)
	end)
end
