--!strict
-- Histórico de posições (buffer circular com interpolação).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PositionHistory = require(ReplicatedStorage.Shared.Domains.Combat.PositionHistory)

return function(t: any)
	local expect = t.expect

	local function x(history: PositionHistory.History, time: number): number?
		local p = PositionHistory.sampleAt(history, time)
		return p and p.X
	end

	t.describe("empty and single sample", function()
		t.test("an empty history samples nil", function()
			local history = PositionHistory.new(4)
			expect.equal(PositionHistory.sampleAt(history, 5), nil)
			expect.equal(PositionHistory.oldestTime(history), nil)
			expect.equal(PositionHistory.newestTime(history), nil)
		end)

		t.test("one sample is returned for any time", function()
			local history = PositionHistory.new(4)
			PositionHistory.push(history, 10, Vector3.new(7, 0, 0))
			expect.equal(x(history, 0), 7)
			expect.equal(x(history, 10), 7)
			expect.equal(x(history, 99), 7)
		end)

		t.test("capacity below 2 is rejected", function()
			expect.throws(function()
				PositionHistory.new(1)
			end)
		end)
	end)

	t.describe("sampling", function()
		local function filled(): PositionHistory.History
			local history = PositionHistory.new(8)
			PositionHistory.push(history, 1, Vector3.new(0, 0, 0))
			PositionHistory.push(history, 2, Vector3.new(10, 0, 0))
			PositionHistory.push(history, 3, Vector3.new(30, 0, 0))
			return history
		end

		t.test("before the oldest clamps to the oldest", function()
			expect.equal(x(filled(), 0.2), 0)
		end)

		t.test("after the newest clamps to the newest (never extrapolates)", function()
			expect.equal(x(filled(), 4), 30)
		end)

		t.test("an exact sample time returns that sample", function()
			expect.equal(x(filled(), 2), 10)
			expect.equal(x(filled(), 1), 0)
			expect.equal(x(filled(), 3), 30)
		end)

		t.test("between two samples interpolates linearly", function()
			expect.near(x(filled(), 1.5) :: number, 5)
			expect.near(x(filled(), 2.25) :: number, 15)
		end)
	end)

	t.describe("push", function()
		t.test("a repeated or older time is ignored", function()
			local history = PositionHistory.new(4)
			PositionHistory.push(history, 5, Vector3.new(1, 0, 0))
			PositionHistory.push(history, 5, Vector3.new(99, 0, 0))
			PositionHistory.push(history, 4, Vector3.new(99, 0, 0))
			expect.equal(PositionHistory.size(history), 1)
			expect.equal(x(history, 5), 1)
		end)

		t.test("past the capacity the oldest samples are dropped", function()
			local history = PositionHistory.new(3)
			for i = 1, 5 do
				PositionHistory.push(history, i, Vector3.new(i * 10, 0, 0))
			end
			expect.equal(PositionHistory.size(history), 3)
			expect.equal(PositionHistory.oldestTime(history), 3)
			expect.equal(PositionHistory.newestTime(history), 5)
			-- Antes da mais velha que sobrou: ponta.
			expect.equal(x(history, 1), 30)
			-- Entre as que sobraram: interpola.
			expect.near(x(history, 3.5) :: number, 35)
			expect.near(x(history, 4.5) :: number, 45)
		end)

		t.test("keeps chronological order across many wraps", function()
			local history = PositionHistory.new(4)
			for i = 1, 103 do
				PositionHistory.push(history, i, Vector3.new(i, 0, 0))
			end
			expect.equal(PositionHistory.oldestTime(history), 100)
			expect.equal(PositionHistory.newestTime(history), 103)
			expect.near(x(history, 101.5) :: number, 101.5)
			expect.near(x(history, 102.25) :: number, 102.25)
		end)
	end)

	-- clear: o relógio de quem alimenta voltou no tempo; o histórico recomeça do zero.
	t.describe("clear", function()
		t.test("forgets everything and accepts older times afterwards", function()
			local history = PositionHistory.new(4)
			PositionHistory.push(history, 100, Vector3.new(1, 0, 0))
			PositionHistory.push(history, 101, Vector3.new(2, 0, 0))
			PositionHistory.clear(history)
			expect.equal(PositionHistory.size(history), 0)
			expect.equal(PositionHistory.sampleAt(history, 100), nil)
			PositionHistory.push(history, 5, Vector3.new(9, 0, 0))
			expect.equal(PositionHistory.newestTime(history), 5)
			expect.equal(x(history, 5), 9)
		end)
	end)
end
