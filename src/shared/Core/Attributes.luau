--!strict
-- Leitura segura de Attributes do Studio (o equivalente às "variáveis públicas" do Unity).
-- Designers mudam valores no painel Properties; o código lê por aqui, com tipo, faixa e
-- valor de reserva. O valor do Studio sempre vence; o `default` só cobre asset faltando ou errado.

export type AttributeSpec = {
	default: any, -- também define o tipo esperado (number, string, boolean, Color3...)
	min: number?,
	max: number?,
	oneOf: { string }?, -- strings: valores permitidos
}

export type Spec = { [string]: AttributeSpec }

local Attributes = {}

-- Pura: valida valores crus contra o spec. Devolve os valores prontos e a lista de problemas.
function Attributes.sanitize(raw: { [string]: any }, spec: Spec): ({ [string]: any }, { string })
	local values: { [string]: any } = {}
	local problems: { string } = {}

	for name, attributeSpec in spec do
		local value = raw[name]
		local default = attributeSpec.default

		if value == nil then
			table.insert(problems, `{name}: faltando (usando {tostring(default)})`)
			value = default
		elseif typeof(value) ~= typeof(default) then
			table.insert(
				problems,
				`{name}: esperado {typeof(default)}, veio {typeof(value)} (usando {tostring(default)})`
			)
			value = default
		elseif type(value) == "number" then
			if value ~= value then
				table.insert(problems, `{name}: NaN (usando {tostring(default)})`)
				value = default
			elseif attributeSpec.min and value < attributeSpec.min then
				table.insert(problems, `{name}: {value} abaixo do mínimo {attributeSpec.min}`)
				value = attributeSpec.min
			elseif attributeSpec.max and value > attributeSpec.max then
				table.insert(problems, `{name}: {value} acima do máximo {attributeSpec.max}`)
				value = attributeSpec.max
			end
		elseif attributeSpec.oneOf and not table.find(attributeSpec.oneOf, value) then
			table.insert(
				problems,
				`{name}: "{tostring(value)}" não é um valor permitido (usando {tostring(default)})`
			)
			value = default
		end

		values[name] = value
	end

	return values, problems
end

-- Runtime: lê os Attributes de uma instância e avisa no Output o que estiver errado.
function Attributes.read(instance: Instance, spec: Spec): { [string]: any }
	local values, problems = Attributes.sanitize(instance:GetAttributes(), spec)
	for _, problem in problems do
		warn(`[Attributes] {instance:GetFullName()}.{problem}`)
	end
	return values
end

return Attributes
