--!strict
-- Busca por tag do CollectionService (objetos posicionados no Studio, CLAUDE.md §16).
local CollectionService = game:GetService("CollectionService")

local Tagged = {}

-- O ancestral mais próximo de `instance` (sem contar ela mesma) com a tag, ou nil.
function Tagged.ancestor(instance: Instance, tag: string): Instance?
	local current = instance.Parent
	while current do
		if CollectionService:HasTag(current, tag) then
			return current
		end
		current = current.Parent
	end
	return nil
end

return Tagged
