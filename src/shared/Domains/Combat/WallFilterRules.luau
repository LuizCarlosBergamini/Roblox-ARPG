--!strict
-- Quais modelos o raycast de paredes ignora: os combatentes vivos E os personagens de todos os
-- jogadores, vivos ou não. O corpo de um jogador morto fica no mapa até ele renascer e não pode
-- virar parede para os tiros dos aliados. Sem repetição, na ordem em que aparecem.
local WallFilterRules = {}

function WallFilterRules.ignored(aliveModels: { Instance }, playerCharacters: { Instance }): { Instance }
	local seen: { [Instance]: boolean } = {}
	local result: { Instance } = {}
	for _, list in { aliveModels, playerCharacters } do
		for _, model in list do
			if not seen[model] then
				seen[model] = true
				table.insert(result, model)
			end
		end
	end
	return result
end

return WallFilterRules
