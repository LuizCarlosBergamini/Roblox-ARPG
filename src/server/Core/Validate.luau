--!strict
-- Checa payloads vindos do cliente contra o schema declarado em Remotes (CLAUDE.md §8).
-- Nunca confie no cliente: tipo errado, NaN/inf, campo faltando ou sobrando = rejeitado.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)

-- Strings sem maxLen explícito ainda têm um teto, para ninguém mandar megabytes.
local DEFAULT_MAX_STRING_LEN = 256

local Validate = {}

Validate.KNOWN_TYPES = table.freeze({
	number = true,
	integer = true,
	string = true,
	boolean = true,
	Vector3 = true,
})

local function isFinite(n: number): boolean
	return n == n and n ~= math.huge and n ~= -math.huge
end

local function checkRange(value: number, spec: Remotes.FieldSchema): (boolean, string?)
	if spec.min and value < spec.min then
		return false, `abaixo do mínimo {spec.min}`
	end
	if spec.max and value > spec.max then
		return false, `acima do máximo {spec.max}`
	end
	return true
end

local function checkField(spec: Remotes.FieldSchema, value: any): (boolean, string?)
	local fieldType = spec.type
	if fieldType == "number" or fieldType == "integer" then
		if type(value) ~= "number" or not isFinite(value) then
			return false, "não é um número finito"
		end
		if fieldType == "integer" and math.floor(value) ~= value then
			return false, "não é inteiro"
		end
		return checkRange(value, spec)
	elseif fieldType == "string" then
		if type(value) ~= "string" then
			return false, "não é string"
		end
		if #value > (spec.maxLen or DEFAULT_MAX_STRING_LEN) then
			return false, "string longa demais"
		end
		return true
	elseif fieldType == "boolean" then
		if type(value) ~= "boolean" then
			return false, "não é boolean"
		end
		return true
	elseif fieldType == "Vector3" then
		if typeof(value) ~= "Vector3" then
			return false, "não é Vector3"
		end
		if not (isFinite(value.X) and isFinite(value.Y) and isFinite(value.Z)) then
			return false, "Vector3 com NaN/inf"
		end
		if spec.max and value.Magnitude > spec.max then
			return false, `magnitude acima de {spec.max}`
		end
		return true
	end
	return false, `tipo de schema desconhecido: {tostring(fieldType)}`
end

function Validate.check(schema: Remotes.Schema, payload: any): (boolean, string?)
	if type(payload) ~= "table" then
		return false, "payload não é tabela"
	end
	for key in payload do
		if type(key) ~= "string" or schema[key] == nil then
			return false, `campo inesperado: {tostring(key)}`
		end
	end
	for fieldName, spec in schema do
		local value = payload[fieldName]
		if value == nil then
			if not spec.optional then
				return false, `campo faltando: {fieldName}`
			end
		else
			local ok, reason = checkField(spec, value)
			if not ok then
				return false, `{fieldName}: {reason}`
			end
		end
	end
	return true
end

return Validate
