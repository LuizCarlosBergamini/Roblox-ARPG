--!strict
-- De qual ponteiro é um evento enquanto uma célula do inventário está apertada (arrastar e soltar).
--   • mouse: pelo tipo do evento (mover e soltar vêm em objetos diferentes);
--   • toque num aparelho real: cada dedo mantém o mesmo InputObject do começo ao fim;
--   • toque no Device Simulator: cada evento vem num InputObject novo, então um objeto que nunca
--     vimos começar é o próprio toque apertado.
-- Por isso recusamos só os dedos que vimos COMEÇAR à parte (ex.: o do analógico). Comparar só a
-- identidade travava o arrastar no simulador; aceitar qualquer toque deixava o outro dedo roubá-lo.
-- Os objetos são InputObject no jogo e tabelas com `UserInputType` nos testes.

-- Toques na tela, pelo objeto com que começaram.
export type Touches = { [any]: true }

-- O aperto em andamento. `tracked`: já veio um evento com o mesmo objeto (aparelho real); daí em
-- diante só ele vale.
export type Held = { input: any, tracked: boolean }

local DragPointer = {}

function DragPointer.began(touches: Touches, input: any)
	if input.UserInputType == Enum.UserInputType.Touch then
		touches[input] = true
	end
end

-- Chame depois de `matches` no mesmo evento (senão o dedo que acabou de sair pareceria desconhecido).
function DragPointer.ended(touches: Touches, input: any)
	touches[input] = nil
end

-- O evento é do ponteiro que apertou? `mouseType`: o tipo do evento quando é o mouse (MouseMovement ao
-- mover, MouseButton1 ao soltar). Marca `held.tracked`.
function DragPointer.matches(held: Held, touches: Touches, input: any, mouseType: Enum.UserInputType): boolean
	if held.input.UserInputType ~= Enum.UserInputType.Touch then
		return input.UserInputType == mouseType
	end
	if input.UserInputType ~= Enum.UserInputType.Touch then
		return false
	end
	if input == held.input then
		held.tracked = true
		return true
	end
	return not held.tracked and touches[input] == nil
end

return table.freeze(DragPointer)
