--!strict
-- Regras puras de "quem pensa agora": fatias de IA entre frames, sono por distância e coleira.
local HitShapes = require(script.Parent.Parent.Combat.HitShapes)

local MonsterScheduler = {}

-- Quantos monstros pensar neste frame para que cada um dos `total` pense uma vez a cada
-- `interval` segundos. `carry` guarda a fração que sobrou do frame anterior (sem ela, com muitos
-- frames curtos, o arredondamento para baixo nunca chegaria a 1).
-- Nunca passa de `total` (um frame longo não faz ninguém pensar duas vezes).
function MonsterScheduler.slice(total: number, dt: number, interval: number, carry: number): (number, number)
	if total <= 0 or dt <= 0 or interval <= 0 then
		return 0, 0
	end
	local exact = total * dt / interval + carry
	local count = math.floor(exact)
	if count >= total then
		return total, 0
	end
	return count, exact - count
end

-- Algum dos pontos está a até `radius` (no plano, borda incluída) de `center`?
function MonsterScheduler.anyWithin(center: Vector3, points: { Vector3 }, radius: number): boolean
	local flatCenter = HitShapes.flat(center)
	for _, point in points do
		if (HitShapes.flat(point) - flatCenter).Magnitude <= radius then
			return true
		end
	end
	return false
end

-- Longe demais de casa (estritamente além de `leashRadius`): desiste e volta.
function MonsterScheduler.beyondLeash(position: Vector3, home: Vector3, leashRadius: number): boolean
	return (HitShapes.flat(position) - HitShapes.flat(home)).Magnitude > leashRadius
end

return MonsterScheduler
