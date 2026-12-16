--!strict
-- Teclas do rolamento: Shift é do inventário (comparar itens) e não pode rolar o personagem.
local StarterPlayer = game:GetService("StarterPlayer")
local InputController = require(StarterPlayer.StarterPlayerScripts.Client.Domains.Input.InputController)

return function(t: any)
	local expect = t.expect

	t.test("dodge is on Space and gamepad B", function()
		expect.truthy(table.find(InputController.DODGE_KEYS, Enum.KeyCode.Space))
		expect.truthy(table.find(InputController.DODGE_KEYS, Enum.KeyCode.ButtonB))
	end)

	t.test("Shift does not dodge (regression: comparing items made the character roll)", function()
		expect.falsy(table.find(InputController.DODGE_KEYS, Enum.KeyCode.LeftShift))
		expect.falsy(table.find(InputController.DODGE_KEYS, Enum.KeyCode.RightShift))
	end)

	t.test("no dodge key is also a technique key", function()
		for _, key in InputController.DODGE_KEYS do
			expect.falsy(table.find(InputController.TECHNIQUE_KEYS, key))
		end
	end)
end
