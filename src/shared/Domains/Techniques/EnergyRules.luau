--!strict
-- Regras puras de energia: regeneração com teto e gasto que nunca deixa negativo.
local EnergyRules = {}

function EnergyRules.regen(current: number, max: number, ratePerSecond: number, dt: number): number
	if dt <= 0 or ratePerSecond <= 0 then
		return math.clamp(current, 0, math.max(0, max))
	end
	return math.clamp(current + ratePerSecond * dt, 0, math.max(0, max))
end

-- Devolve (conseguiu, energia nova). Sem energia suficiente, nada muda.
function EnergyRules.spend(current: number, cost: number): (boolean, number)
	local price = math.max(0, cost)
	if current < price then
		return false, current
	end
	return true, current - price
end

-- Mandar a energia ao dono agora? Quando ela mudou, e de qualquer forma a cada `keyframe` segundos
-- (`sinceSent` = tempo desde o último envio): o evento é não-confiável e o cliente também gasta por
-- previsão, então energia parada no servidor não quer dizer que o cliente tem o número certo.
function EnergyRules.shouldSend(energy: number, lastSent: number?, sinceSent: number, keyframe: number): boolean
	return energy ~= lastSent or sinceSent >= keyframe
end

return EnergyRules
