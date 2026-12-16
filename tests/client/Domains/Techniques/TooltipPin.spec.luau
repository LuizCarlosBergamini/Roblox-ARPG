--!strict
-- TooltipPin: hover mostra, clique/toque fixa, redesenho solta o que sumiu.
local StarterPlayer = game:GetService("StarterPlayer")
local TooltipConfig = require(StarterPlayer.StarterPlayerScripts.Client.Domains.Techniques.TooltipConfig)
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

	-- Toque longo (celular): segurar mostra, soltar esconde; não deixa nada fixado.
	t.test("holding shows the card and releasing hides it, leaving nothing pinned", function()
		local state = TooltipPin.hold(TooltipPin.new(), "a")
		expect.equal(TooltipPin.resolve(state), "a")
		state = TooltipPin.release(state)
		expect.equal(TooltipPin.resolve(state), nil)
		expect.equal(state.pinned, nil)
	end)

	t.test("hover wins over a held card, which returns when the mouse leaves", function()
		local state = TooltipPin.hover(TooltipPin.hold(TooltipPin.new(), "a"), "b")
		expect.equal(TooltipPin.resolve(state), "b")
		expect.equal(TooltipPin.resolve(TooltipPin.leave(state, "b")), "a")
	end)

	-- Regressão: o redesenho depois de escolher o suporte recria o cartão com o mesmo id; um toque
	-- longo solto não pode sobrar (o tooltip ficava na tela). Só o cartão que sumiu é solto no prune.
	t.test("prune drops a held card that disappeared", function()
		local state = TooltipPin.hold(TooltipPin.new(), "a")
		expect.equal(TooltipPin.prune(state, { a = true }).held, "a")
		expect.equal(TooltipPin.resolve(TooltipPin.prune(state, {})), nil)
	end)

	-- Limites do toque longo: tempo e movimento valem na borda; passar de um deles é toque curto/rolagem.
	t.test("holdDue needs the full time and a nearly still finger", function()
		local time, tolerance = TooltipConfig.HOLD_TIME, TooltipConfig.MOVE_TOLERANCE
		expect.truthy(TooltipPin.holdDue(time, time, 0, tolerance))
		expect.falsy(TooltipPin.holdDue(time - 0.01, time, 0, tolerance))
		expect.truthy(TooltipPin.holdDue(time, time, tolerance, tolerance))
		expect.falsy(TooltipPin.holdDue(time, time, tolerance + 0.01, tolerance))
	end)

	t.test("the hold config is sane", function()
		expect.truthy(TooltipConfig.HOLD_TIME > 0)
		expect.truthy(TooltipConfig.MOVE_TOLERANCE > 0)
		expect.truthy(TooltipConfig.CLICK_GUARD > 0)
	end)

	t.test("hold and release never mutate the state they receive", function()
		local state = TooltipPin.new()
		TooltipPin.hold(state, "a")
		TooltipPin.release(TooltipPin.hold(state, "a"))
		expect.equal(state.held, nil)
	end)
end
