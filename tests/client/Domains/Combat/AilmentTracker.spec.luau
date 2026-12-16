--!strict
-- AilmentTracker: o que a HUD mostra dos efeitos elementais do próprio jogador.
local StarterPlayer = game:GetService("StarterPlayer")
local AilmentTracker = require(StarterPlayer.StarterPlayerScripts.Client.Domains.Combat.AilmentTracker)

return function(t: any)
	local expect = t.expect

	t.test("a new tracker has nothing active", function()
		local tracker = AilmentTracker.new()
		expect.falsy(AilmentTracker.any(tracker, 0))
		expect.equal(AilmentTracker.remaining(tracker, "Burn", 0), 0)
	end)

	t.test("an applied effect lasts its duration and then is inactive", function()
		local tracker = AilmentTracker.new()
		AilmentTracker.apply(tracker, "Burn", 3, 10)
		expect.truthy(AilmentTracker.isActive(tracker, "Burn", 12.9))
		expect.near(AilmentTracker.remaining(tracker, "Burn", 11), 2)
		expect.falsy(AilmentTracker.isActive(tracker, "Burn", 13))
		expect.equal(AilmentTracker.remaining(tracker, "Burn", 99), 0)
	end)

	-- O servidor renova reenviando o aviso: o tempo volta ao total.
	t.test("applying again renews the time", function()
		local tracker = AilmentTracker.new()
		AilmentTracker.apply(tracker, "Chill", 2, 10)
		AilmentTracker.apply(tracker, "Chill", 2, 11.5)
		expect.near(AilmentTracker.remaining(tracker, "Chill", 12), 1.5)
	end)

	t.test("ended removes it right away, even with time left", function()
		local tracker = AilmentTracker.new()
		AilmentTracker.apply(tracker, "Shock", 3, 10)
		AilmentTracker.ended(tracker, "Shock")
		expect.falsy(AilmentTracker.isActive(tracker, "Shock", 10.1))
	end)

	t.test("effects are independent and any sees them", function()
		local tracker = AilmentTracker.new()
		AilmentTracker.apply(tracker, "Burn", 3, 10)
		AilmentTracker.apply(tracker, "Chill", 2, 10)
		expect.truthy(AilmentTracker.any(tracker, 11))
		expect.falsy(AilmentTracker.isActive(tracker, "Shock", 11))
		expect.truthy(AilmentTracker.any(tracker, 12.5))
		expect.falsy(AilmentTracker.any(tracker, 13))
	end)

	t.test("a zero or negative duration removes the effect", function()
		local tracker = AilmentTracker.new()
		AilmentTracker.apply(tracker, "Burn", 3, 10)
		AilmentTracker.apply(tracker, "Burn", 0, 10)
		expect.falsy(AilmentTracker.isActive(tracker, "Burn", 10.5))
	end)

	t.test("clear removes everything (new character)", function()
		local tracker = AilmentTracker.new()
		AilmentTracker.apply(tracker, "Burn", 3, 10)
		AilmentTracker.apply(tracker, "Shock", 3, 10)
		AilmentTracker.clear(tracker)
		expect.falsy(AilmentTracker.any(tracker, 10.5))
	end)

	t.test("the time text: empty, one decimal under 10 s, whole seconds from 10 s", function()
		expect.equal(AilmentTracker.remainingText(0), "")
		expect.equal(AilmentTracker.remainingText(-1), "")
		expect.equal(AilmentTracker.remainingText(2.44), "2.4")
		expect.equal(AilmentTracker.remainingText(9.96), "10.0")
		expect.equal(AilmentTracker.remainingText(10), "10")
		expect.equal(AilmentTracker.remainingText(11.2), "12")
	end)
end
