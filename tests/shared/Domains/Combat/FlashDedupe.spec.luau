--!strict
-- Flash de acerto previsto não pisca de novo quando o servidor confirma.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local FlashDedupe = require(ReplicatedStorage.Shared.Domains.Combat.FlashDedupe)

return function(t: any)
	local expect = t.expect
	local WINDOW = 1

	t.test("a confirmation without a prediction flashes normally", function()
		expect.falsy(FlashDedupe.consume(FlashDedupe.new(), 7, 10, WINDOW))
	end)

	t.test("a confirmation inside the window is covered by the predicted flash", function()
		local state = FlashDedupe.new()
		FlashDedupe.mark(state, 7, 10)
		expect.truthy(FlashDedupe.consume(state, 7, 10.4, WINDOW))
	end)

	t.test("the window edge counts, just past it does not", function()
		local edge = FlashDedupe.new()
		FlashDedupe.mark(edge, 7, 10)
		expect.truthy(FlashDedupe.consume(edge, 7, 11, WINDOW))
		local past = FlashDedupe.new()
		FlashDedupe.mark(past, 7, 10)
		expect.falsy(FlashDedupe.consume(past, 7, 11.01, WINDOW))
	end)

	t.test("one prediction covers one confirmation: the next hit flashes again", function()
		local state = FlashDedupe.new()
		FlashDedupe.mark(state, 7, 10)
		expect.truthy(FlashDedupe.consume(state, 7, 10.3, WINDOW))
		expect.falsy(FlashDedupe.consume(state, 7, 10.4, WINDOW))
	end)

	t.test("predictions are per target", function()
		local state = FlashDedupe.new()
		FlashDedupe.mark(state, 7, 10)
		expect.falsy(FlashDedupe.consume(state, 8, 10.1, WINDOW))
		expect.truthy(FlashDedupe.consume(state, 7, 10.1, WINDOW))
	end)

	t.test("prune drops only old predictions", function()
		local state = FlashDedupe.new()
		FlashDedupe.mark(state, 1, 10)
		FlashDedupe.mark(state, 2, 11.5)
		FlashDedupe.prune(state, 12, WINDOW)
		expect.equal(state[1], nil)
		expect.equal(state[2], 11.5)
	end)
end
