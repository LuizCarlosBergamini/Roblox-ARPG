--!strict
-- Corpo do personagem que colide: caixa das peças com CanCollide, no espaço do root. Usado pelo
-- rolamento (varredura de obstáculos) e pelos colisores dos monstros (sobreposição).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DodgeRules = require(ReplicatedStorage.Shared.Domains.Movement.DodgeRules)

export type Body = { center: Vector3, size: Vector3 }

local CharacterBody = {}

function CharacterBody.measure(character: Instance, root: BasePart): Body
	local parts = {}
	for _, part in character:GetDescendants() do
		if part:IsA("BasePart") and part.CanCollide then
			table.insert(parts, { cframe = root.CFrame:ToObjectSpace(part.CFrame), size = part.Size })
		end
	end
	local center, size = DodgeRules.bodyBox(parts, root.Size)
	return { center = center, size = size }
end

return CharacterBody
