--!strict
-- Gesto de pinça (lógica pura): acompanha os dois primeiros dedos livres e diz quanto a distância
-- entre eles mudou a cada movimento. O InputController só entrega os dedos que não começaram num
-- botão nem no analógico, então andar e lançar técnica nunca viram zoom.

-- Mesmo dedo = mesmo id (no jogo, o InputObject do toque).
type Finger = { id: any, position: Vector2 }

export type State = { fingers: { Finger } }

local PinchTracker = {
	-- Pixels: dedos mais juntos que isto não contam (a razão entre distâncias minúsculas explode).
	MIN_DISTANCE = 20,
}

function PinchTracker.new(): State
	return { fingers = {} }
end

local function indexOf(state: State, id: any): number?
	for index, finger in state.fingers do
		if finger.id == id then
			return index
		end
	end
	return nil
end

-- Um terceiro dedo é ignorado.
function PinchTracker.began(state: State, id: any, position: Vector2)
	if #state.fingers < 2 and not indexOf(state, id) then
		table.insert(state.fingers, { id = id, position = position })
	end
end

-- Distância nova ÷ distância anterior (> 1 = dedos se afastando); nil = não é pinça.
function PinchTracker.moved(state: State, id: any, position: Vector2): number?
	local index = indexOf(state, id)
	if not index then
		return nil
	end
	local finger = state.fingers[index]
	local previous = finger.position
	finger.position = position
	local other = state.fingers[3 - index]
	if not other then
		return nil
	end
	local before = (previous - other.position).Magnitude
	local after = (position - other.position).Magnitude
	if before < PinchTracker.MIN_DISTANCE or after < PinchTracker.MIN_DISTANCE then
		return nil
	end
	return after / before
end

function PinchTracker.ended(state: State, id: any)
	local index = indexOf(state, id)
	if index then
		table.remove(state.fingers, index)
	end
end

-- O app perdeu o foco: os toques acabam sem aviso.
function PinchTracker.clear(state: State)
	table.clear(state.fingers)
end

return PinchTracker
