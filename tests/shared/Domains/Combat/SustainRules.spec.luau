--!strict
-- Regeneração de vida (teto na vida máxima, morto não regenera) e roubo de vida com teto de
-- LEECH_CAP_PER_SEC × vida máxima por janela de LEECH_WINDOW segundos.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Constants = require(ReplicatedStorage.Shared.Core.Constants)
local SustainRules = require(ReplicatedStorage.Shared.Domains.Combat.SustainRules)

return function(t: any)
	local expect = t.expect

	t.describe("regen", function()
		t.test("adds regenPerSec × dt", function()
			expect.near(SustainRules.regen(50, 100, 4, 0.25), 51)
		end)

		t.test("never exceeds max health", function()
			expect.equal(SustainRules.regen(99, 100, 10, 1), 100)
			expect.equal(SustainRules.regen(100, 100, 10, 1), 100)
		end)

		t.test("health above max is brought back to max", function()
			expect.equal(SustainRules.regen(120, 100, 0, 1), 100)
		end)

		t.test("dt 0 or negative changes nothing", function()
			expect.equal(SustainRules.regen(50, 100, 10, 0), 50)
			expect.equal(SustainRules.regen(50, 100, 10, -1), 50)
		end)

		t.test("zero or negative regen changes nothing", function()
			expect.equal(SustainRules.regen(50, 100, 0, 1), 50)
			expect.equal(SustainRules.regen(50, 100, -5, 1), 50)
		end)

		t.test("the dead do not regenerate", function()
			expect.equal(SustainRules.regen(0, 100, 10, 1), 0)
			expect.equal(SustainRules.regen(-5, 100, 10, 1), -5)
		end)
	end)

	t.describe("leech", function()
		local cap = 100 * Constants.LEECH_CAP_PER_SEC -- vida máxima 100

		t.test("heals damage × leech percent", function()
			local heal = SustainRules.leech(SustainRules.newLeechState(), 50, 0.1, 100, 0)
			expect.near(heal, 5)
		end)

		t.test("0% leech heals nothing", function()
			local heal = SustainRules.leech(SustainRules.newLeechState(), 1000, 0, 100, 0)
			expect.equal(heal, 0)
		end)

		t.test("negative damage or percent heals nothing", function()
			expect.equal((SustainRules.leech(SustainRules.newLeechState(), -50, 0.5, 100, 0)), 0)
			expect.equal((SustainRules.leech(SustainRules.newLeechState(), 50, -0.5, 100, 0)), 0)
		end)

		t.test("a single big hit is capped at LEECH_CAP_PER_SEC × max health", function()
			local heal = SustainRules.leech(SustainRules.newLeechState(), 1000, 1, 100, 0)
			expect.near(heal, cap)
		end)

		t.test("the cap is shared by every hit inside one window", function()
			local state = SustainRules.newLeechState()
			local total = 0
			for i = 0, 9 do
				local heal
				heal, state = SustainRules.leech(state, 30, 0.1, 100, i * 0.09) -- 3 por golpe
				total += heal
			end
			expect.near(total, cap)
		end)

		t.test("the window resets exactly LEECH_WINDOW seconds after it started", function()
			local heal1, state = SustainRules.leech(SustainRules.newLeechState(), 1000, 1, 100, 10)
			expect.near(heal1, cap)
			local heal2
			heal2, state = SustainRules.leech(state, 1000, 1, 100, 10 + Constants.LEECH_WINDOW - 0.001)
			expect.equal(heal2, 0)
			local heal3 = SustainRules.leech(state, 1000, 1, 100, 10 + Constants.LEECH_WINDOW)
			expect.near(heal3, cap)
		end)

		t.test("does not mutate the previous state", function()
			local state = SustainRules.newLeechState()
			SustainRules.leech(state, 100, 0.5, 100, 0)
			expect.equal(state.healed, 0)
		end)

		t.test("zero max health means zero cap", function()
			expect.equal((SustainRules.leech(SustainRules.newLeechState(), 100, 1, 0, 0)), 0)
		end)
	end)
end
