--!strict
-- Qual conjunto de controles está em uso (conta pura; o InputController só lê o input).
-- A HUD (barra do PC) e o MobileControls seguem a MESMA resposta, senão um troca e o outro não.

export type InputMode = "MouseKeyboard" | "Touch" | "Gamepad"

local InputMode = {}

-- `last` = UserInputService:GetLastInputType(); `touchEnabled` = o aparelho tem tela de toque.
function InputMode.fromLastInput(last: Enum.UserInputType, touchEnabled: boolean): InputMode
	if string.find(last.Name, "Gamepad") then
		return "Gamepad"
	elseif last == Enum.UserInputType.Keyboard then
		return "MouseKeyboard"
	elseif touchEnabled then
		-- Aparelho de toque (inclui o Device Emulator, onde o mouse faz papel de dedo):
		-- é sessão mobile até o jogador usar teclado ou gamepad.
		return "Touch"
	end
	return "MouseKeyboard"
end

-- Os botões de toque (StarterGui.MobileControls) aparecem só no modo toque.
function InputMode.showsTouchControls(mode: InputMode): boolean
	return mode == "Touch"
end

-- A barra de técnicas do PC: some no toque (os botões fazem o papel dela) e na zona segura.
function InputMode.showsTechniqueBar(mode: InputMode, allowsTechniques: boolean): boolean
	return allowsTechniques and not InputMode.showsTouchControls(mode)
end

return InputMode
