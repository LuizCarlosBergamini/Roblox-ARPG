--!strict
-- Acesso às tabelas de strings. Hoje só pt-BR; trocar de idioma = trocar a tabela.
local current: { [string]: string } = require(script.Parent["pt-BR"]) :: any

local Strings = {}

-- Chave ausente devolve a própria chave: a UI mostra algo legível em vez de quebrar.
function Strings.get(key: string): string
	return current[key] or key
end

return Strings
