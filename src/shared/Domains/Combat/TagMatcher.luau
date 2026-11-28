--!strict
-- Regra única de casamento de tags (CLAUDE.md §9: TagMatcher decide compatibilidade).
-- Hoje: condição de modificadores. Dias 5–6: compatibilidade suporte ↔ técnica, usando a mesma base.
local Types = require(script.Parent.Parent.Parent.Core.Types)

local TagMatcher = {}

-- true se `tags` contém todas as tags de `required` (requisito vazio/nil sempre casa).
function TagMatcher.hasAll(tags: { Types.Tag }, required: { Types.Tag }?): boolean
	if required == nil then
		return true
	end
	for _, tag in required do
		if not table.find(tags, tag) then
			return false
		end
	end
	return true
end

return TagMatcher
