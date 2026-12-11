--!strict
-- Qual ponteiro é dono do arrastar: dedos de um aparelho real, toques do Device Simulator e mouse.
local StarterPlayer = game:GetService("StarterPlayer")
local DragPointer = require(StarterPlayer.StarterPlayerScripts.Client.Domains.Items.DragPointer)

local MOVE = Enum.UserInputType.MouseMovement
local RELEASE = Enum.UserInputType.MouseButton1

-- No lugar de um InputObject (não dá para criar um por código).
local function pointer(inputType: Enum.UserInputType): any
	return { UserInputType = inputType }
end

local function finger(): any
	return pointer(Enum.UserInputType.Touch)
end

local function hold(input: any): DragPointer.Held
	return { input = input, tracked = false }
end

return function(t: any)
	local expect = t.expect

	-- Bug: até o dedo que apertou mexer, o polegar no analógico arrastava e soltava o item.
	t.test("another finger never takes the drag, down before or after the press", function()
		local touches: DragPointer.Touches = {}
		local thumb, pressing, later = finger(), finger(), finger()
		DragPointer.began(touches, thumb)
		DragPointer.began(touches, pressing)
		local held = hold(pressing)
		DragPointer.began(touches, later)
		for _, other in { thumb, later } do
			expect.falsy(DragPointer.matches(held, touches, other, MOVE))
			expect.falsy(DragPointer.matches(held, touches, other, RELEASE))
		end
		expect.truthy(DragPointer.matches(held, touches, pressing, MOVE))
		expect.falsy(DragPointer.matches(held, touches, thumb, RELEASE))
		expect.truthy(DragPointer.matches(held, touches, pressing, RELEASE))
	end)

	-- Device Simulator: mover e soltar chegam em objetos que nunca começaram.
	t.test("simulator events, each in a new object, still match", function()
		local touches: DragPointer.Touches = {}
		local pressing = finger()
		DragPointer.began(touches, pressing)
		local held = hold(pressing)
		expect.truthy(DragPointer.matches(held, touches, finger(), MOVE))
		expect.truthy(DragPointer.matches(held, touches, finger(), MOVE))
		expect.truthy(DragPointer.matches(held, touches, finger(), RELEASE))
	end)

	-- O dedo certo já apareceu de novo: só ele vale, mesmo contra objetos desconhecidos.
	t.test("once the pressing finger is tracked only it matches", function()
		local touches: DragPointer.Touches = {}
		local pressing = finger()
		local held = hold(pressing)
		expect.truthy(DragPointer.matches(held, touches, pressing, MOVE))
		expect.falsy(DragPointer.matches(held, touches, finger(), MOVE))
	end)

	t.test("the mouse is matched by event type", function()
		local touches: DragPointer.Touches = {}
		local held = hold(pointer(RELEASE))
		expect.truthy(DragPointer.matches(held, touches, pointer(MOVE), MOVE))
		expect.truthy(DragPointer.matches(held, touches, pointer(RELEASE), RELEASE))
		expect.falsy(DragPointer.matches(held, touches, pointer(MOVE), RELEASE))
		expect.falsy(DragPointer.matches(held, touches, finger(), MOVE))
		-- E o mouse não mexe num arrastar por toque.
		expect.falsy(DragPointer.matches(hold(finger()), touches, pointer(MOVE), MOVE))
	end)

	-- Só toques são lembrados, e só enquanto estão na tela.
	t.test("only touches on screen are remembered", function()
		local touches: DragPointer.Touches = {}
		local thumb = finger()
		DragPointer.began(touches, thumb)
		DragPointer.began(touches, pointer(RELEASE))
		expect.deepEqual(touches, { [thumb] = true })
		DragPointer.ended(touches, thumb)
		expect.equal(next(touches), nil)
	end)
end
