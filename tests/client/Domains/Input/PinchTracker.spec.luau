--!strict
-- Gesto de pinça: razão entre distâncias dos dois primeiros dedos livres.
local StarterPlayer = game:GetService("StarterPlayer")
local PinchTracker = require(StarterPlayer.StarterPlayerScripts.Client.Domains.Input.PinchTracker)

return function(t: any)
	local expect = t.expect

	local function twoFingers(): PinchTracker.State
		local state = PinchTracker.new()
		PinchTracker.began(state, "a", Vector2.new(100, 100))
		PinchTracker.began(state, "b", Vector2.new(200, 100))
		return state
	end

	t.test("one finger never pinches", function()
		local state = PinchTracker.new()
		PinchTracker.began(state, "a", Vector2.new(100, 100))
		expect.equal(PinchTracker.moved(state, "a", Vector2.new(300, 100)), nil)
	end)

	-- Afastar dá > 1; a próxima medida parte da distância nova.
	t.test("moving a finger returns new distance over previous distance", function()
		local state = twoFingers()
		expect.near(PinchTracker.moved(state, "b", Vector2.new(300, 100)) :: number, 2, 1e-6)
		expect.near(PinchTracker.moved(state, "a", Vector2.new(200, 100)) :: number, 0.5, 1e-6)
	end)

	t.test("a still finger changes nothing", function()
		expect.near(PinchTracker.moved(twoFingers(), "b", Vector2.new(200, 100)) :: number, 1, 1e-6)
	end)

	-- Dedos no mesmo ponto (distância zero) não dividem por zero nem dão salto de zoom.
	t.test("fingers closer than the minimum distance are ignored", function()
		local state = twoFingers()
		expect.equal(PinchTracker.moved(state, "b", Vector2.new(100, 100)), nil)
		expect.equal(PinchTracker.moved(state, "b", Vector2.new(200, 100)), nil)
		expect.near(PinchTracker.moved(state, "b", Vector2.new(250, 100)) :: number, 1.5, 1e-6)
	end)

	-- Dedo que o chamador não entregou (começou num botão ou no analógico) e terceiro dedo.
	t.test("unknown and third fingers are ignored", function()
		local state = twoFingers()
		expect.equal(PinchTracker.moved(state, "button", Vector2.new(500, 500)), nil)
		PinchTracker.began(state, "c", Vector2.new(400, 400))
		expect.equal(PinchTracker.moved(state, "c", Vector2.new(0, 0)), nil)
		expect.near(PinchTracker.moved(state, "b", Vector2.new(300, 100)) :: number, 2, 1e-6)
	end)

	t.test("lifting a finger ends the pinch and a new one can start", function()
		local state = twoFingers()
		PinchTracker.ended(state, "a")
		expect.equal(PinchTracker.moved(state, "b", Vector2.new(300, 100)), nil)
		PinchTracker.began(state, "c", Vector2.new(400, 100))
		expect.near(PinchTracker.moved(state, "c", Vector2.new(350, 100)) :: number, 0.5, 1e-6)
	end)

	t.test("clear forgets every finger", function()
		local state = twoFingers()
		PinchTracker.clear(state)
		expect.equal(PinchTracker.moved(state, "a", Vector2.new(0, 0)), nil)
	end)
end
