--!strict
-- Modo de controle: decide se aparece a barra do PC ou os botões de toque.
local StarterPlayer = game:GetService("StarterPlayer")
local InputMode = require(StarterPlayer.StarterPlayerScripts.Client.Domains.Input.InputMode)

return function(t: any)
	local expect = t.expect
	local Type = Enum.UserInputType

	t.test("touch device without other input is Touch", function()
		expect.equal(InputMode.fromLastInput(Type.Touch, true), "Touch")
		expect.equal(InputMode.fromLastInput(Type.None, true), "Touch")
	end)

	t.test("keyboard wins even on a touch device", function()
		expect.equal(InputMode.fromLastInput(Type.Keyboard, true), "MouseKeyboard")
		expect.equal(InputMode.fromLastInput(Type.Keyboard, false), "MouseKeyboard")
	end)

	t.test("any gamepad is Gamepad", function()
		expect.equal(InputMode.fromLastInput(Type.Gamepad1, true), "Gamepad")
		expect.equal(InputMode.fromLastInput(Type.Gamepad4, false), "Gamepad")
	end)

	t.test("mouse without touch screen is MouseKeyboard", function()
		expect.equal(InputMode.fromLastInput(Type.MouseMovement, false), "MouseKeyboard")
	end)

	-- Bug: no celular, apertar uma tecla mostrava a barra do PC mas os botões de toque
	-- continuavam na tela (o MobileControls só olhava TouchEnabled, uma vez).
	t.test("touch controls show only in Touch mode", function()
		expect.truthy(InputMode.showsTouchControls("Touch"))
		expect.falsy(InputMode.showsTouchControls("MouseKeyboard"))
		expect.falsy(InputMode.showsTouchControls("Gamepad"))
		expect.falsy(InputMode.showsTouchControls(InputMode.fromLastInput(Type.Keyboard, true)))
		expect.truthy(InputMode.showsTouchControls(InputMode.fromLastInput(Type.Touch, true)))
	end)

	-- A barra do PC some no toque e, em qualquer modo, na zona segura.
	t.test("the technique bar hides on touch and in a safe zone", function()
		expect.truthy(InputMode.showsTechniqueBar("MouseKeyboard", true))
		expect.truthy(InputMode.showsTechniqueBar("Gamepad", true))
		expect.falsy(InputMode.showsTechniqueBar("Touch", true))
		expect.falsy(InputMode.showsTechniqueBar("MouseKeyboard", false))
		expect.falsy(InputMode.showsTechniqueBar("Gamepad", false))
		expect.falsy(InputMode.showsTechniqueBar("Touch", false))
	end)
end
