--!strict
-- Acesso às tabelas de strings. Hoje só pt-BR; trocar de idioma = trocar a tabela.
local current: { [string]: string } = require(script.Parent["pt-BR"]) :: any

local Strings = {}

-- Chave ausente devolve a própria chave: a UI mostra algo legível em vez de quebrar.
function Strings.get(key: string): string
	return current[key] or key
end

-- Texto com campos: "Afeta: {list}" + { list = "Corte" } → "Afeta: Corte".
-- Campo sem valor fica como está (visível, em vez de sumir).
function Strings.format(key: string, values: { [string]: string }): string
	local text = Strings.get(key)
	return (
		string.gsub(text, "{(%w+)}", function(name: string): string
			return values[name] or ("{" .. name .. "}")
		end)
	)
end

return Strings
