--!strict
-- Limite do recuo pedido pelo cliente (anti-cheat do rewind).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RewindRules = require(ReplicatedStorage.Shared.Domains.Combat.RewindRules)

return function(t: any)
	local expect = t.expect
	local NOW, MAX = 1000, 0.5

	t.describe("clampTime", function()
		t.test("a time inside the window is kept", function()
			expect.near(RewindRules.clampTime(999.8, NOW, MAX), 999.8)
		end)

		t.test("exactly at the limit is kept; just past it is clamped", function()
			expect.near(RewindRules.clampTime(NOW - MAX, NOW, MAX), NOW - MAX)
			expect.near(RewindRules.clampTime(NOW - MAX - 0.01, NOW, MAX), NOW - MAX)
		end)

		t.test("a far past time is clamped to the maximum rewind", function()
			expect.near(RewindRules.clampTime(0, NOW, MAX), NOW - MAX)
			expect.near(RewindRules.clampTime(-1e9, NOW, MAX), NOW - MAX)
		end)

		t.test("now stays now", function()
			expect.near(RewindRules.clampTime(NOW, NOW, MAX), NOW)
		end)

		t.test("a future time becomes now (no negative lag)", function()
			expect.near(RewindRules.clampTime(NOW + 0.001, NOW, MAX), NOW)
			expect.near(RewindRules.clampTime(NOW + 1e6, NOW, MAX), NOW)
		end)

		t.test("nil, NaN and infinities become now", function()
			expect.near(RewindRules.clampTime(nil, NOW, MAX), NOW)
			expect.near(RewindRules.clampTime(0 / 0, NOW, MAX), NOW)
			expect.near(RewindRules.clampTime(math.huge, NOW, MAX), NOW)
			expect.near(RewindRules.clampTime(-math.huge, NOW, MAX), NOW)
		end)

		t.test("a zero maximum disables the rewind", function()
			expect.near(RewindRules.clampTime(NOW - 0.3, NOW, 0), NOW)
		end)
	end)

	t.describe("lag", function()
		t.test("is the distance behind the server clock, never negative", function()
			expect.near(RewindRules.lag(NOW - 0.3, NOW), 0.3)
			expect.equal(RewindRules.lag(NOW, NOW), 0)
			expect.equal(RewindRules.lag(NOW + 2, NOW), 0)
		end)
	end)
end
