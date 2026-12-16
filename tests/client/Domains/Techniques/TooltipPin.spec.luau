--!strict
-- TooltipPin: hover mostra, clique/toque fixa, redesenho solta o que sumiu.
local StarterPlayer = game:GetService("StarterPlayer")
local TooltipPin = require(StarterPlayer.StarterPlayerScripts.Client.Domains.Techniques.TooltipPin)

return function(t: any)
	local expect = t.expect

	t.test("nothing hovered or pinned shows nothing", function()
		expect.equal(TooltipPin.resolve(TooltipPin.new()), nil)
	end)

	t.test("hover shows and leaving hides", function()
		local state = TooltipPin.hover(TooltipPin.new(), "a")
		expect.equal(TooltipPin.resolve(state), "a")
		expect.equal(TooltipPin.resolve(TooltipPin.leave(state, "a")), nil)
	end)

	t.test("a late leave of the old card does not clear the new hover", function()
		local state = TooltipPin.hover(TooltipPin.new(), "a")
		state = TooltipPin.hover(state, "b")
		state = TooltipPin.leave(state, "a")
		expect.equal(TooltipPin.resolve(state), "b")
	end)

	t.test("tapping pins, tapping again releases, no hover needed (touch)", function()
		local state = TooltipPin.toggle(TooltipPin.new(), "a")
		expect.equal(TooltipPin.resolve(state), "a")
		expect.equal(TooltipPin.resolve(TooltipPin.toggle(state, "a")), nil)
	end)

	t.test("tapping another card moves the pin", function()
		local state = TooltipPin.toggle(TooltipPin.new(), "a")
		expect.equal(TooltipPin.resolve(TooltipPin.toggle(state, "b")), "b")
	end)

	t.test("hover over another card wins over the pin, then the pin returns", function()
		local state = TooltipPin.toggle(TooltipPin.new(), "a")
		state = TooltipPin.hover(state, "b")
		expect.equal(TooltipPin.resolve(state), "b")
		expect.equal(TooltipPin.resolve(TooltipPin.leave(state, "b")), "a")
	end)

	t.test("prune drops ids that no longer exist and keeps the others", function()
		local state = TooltipPin.hover(TooltipPin.toggle(TooltipPin.new(), "a"), "b")
		local kept = TooltipPin.prune(state, { a = true, b = true })
		expect.equal(kept.pinned, "a")
		expect.equal(kept.hovered, "b")
		local pruned = TooltipPin.prune(state, { a = true })
		expect.equal(pruned.pinned, "a")
		expect.equal(pruned.hovered, nil)
		expect.equal(TooltipPin.resolve(TooltipPin.prune(state, {})), nil)
	end)

	t.test("functions never mutate the state they receive", function()
		local state = TooltipPin.new()
		TooltipPin.hover(state, "a")
		TooltipPin.toggle(state, "a")
		expect.equal(state.hovered, nil)
		expect.equal(state.pinned, nil)
	end)
end
