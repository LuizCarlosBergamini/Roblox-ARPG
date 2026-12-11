--!strict
-- Quando o colisor local de um monstro pode ser sólido (contas puras; o MonsterRenderer aplica).
-- Os modelos dos monstros são movidos por CFrame, então a física não os afasta: um colisor sólido
-- com o personagem dentro o expulsa com violência (derruba, arremessa, atravessa paredes).
local MonsterCollision = {}

local function flatUnit(vector: Vector3): Vector3
	local flat = Vector3.new(vector.X, 0, vector.Z)
	return if flat.Magnitude > 1e-4 then flat.Unit else Vector3.xAxis
end

-- Meia extensão da caixa ao longo de `axis` (no plano).
local function reach(right: Vector3, back: Vector3, size: Vector3, axis: Vector3): number
	return math.abs(right:Dot(axis)) * size.X / 2 + math.abs(back:Dot(axis)) * size.Z / 2
end

-- Quanto duas caixas em pé (giradas só em Y) se sobrepõem: a menor distância que as separaria.
-- Zero ou negativo = separadas.
function MonsterCollision.penetration(frameA: CFrame, sizeA: Vector3, frameB: CFrame, sizeB: Vector3): number
	local delta = frameB.Position - frameA.Position
	local rightA, backA = flatUnit(frameA.XVector), flatUnit(frameA.ZVector)
	local rightB, backB = flatUnit(frameB.XVector), flatUnit(frameB.ZVector)
	local smallest = (sizeA.Y + sizeB.Y) / 2 - math.abs(delta.Y)
	for _, axis in { rightA, backA, rightB, backB } do
		local overlap = reach(rightA, backA, sizeA, axis)
			+ reach(rightB, backB, sizeB, axis)
			- math.abs(delta:Dot(axis))
		smallest = math.min(smallest, overlap)
	end
	return smallest
end

-- Desligado, só liga com o personagem todo fora. Ligado, aguenta a sobreposição rasa de quem
-- encosta, e desliga se passar de `release` (monstros espremendo o personagem).
function MonsterCollision.nextSolid(solid: boolean, penetration: number, release: number): boolean
	return penetration <= if solid then release else 0
end

return MonsterCollision
