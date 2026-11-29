--!strict
-- Regra única de casamento de tags (CLAUDE.md §9: TagMatcher decide compatibilidade).
-- `hasAll`: condição de modificadores. `hasAny`: compatibilidade suporte ↔ técnica — o
-- servidor, o SupportResolver e a UI do painel de suportes usam a MESMA função.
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

-- true se `tags` contém ao menos uma de `anyOf` (vazia/nil = qualquer técnica) e nenhuma de
-- `excluded`. É a regra "o suporte afeta esta técnica?".
function TagMatcher.hasAny(tags: { Types.Tag }, anyOf: { Types.Tag }?, excluded: { Types.Tag }?): boolean
	if excluded then
		for _, tag in excluded do
			if table.find(tags, tag) then
				return false
			end
		end
	end
	if anyOf == nil or #anyOf == 0 then
		return true
	end
	for _, tag in anyOf do
		if table.find(tags, tag) then
			return true
		end
	end
	return false
end

return TagMatcher
