--!strict
-- Materiais de crafting do realm (lógica pura). Ficam fora do inventário de itens e nunca são
-- negociáveis (CLAUDE.md §3). Chave = tipo do material; valor = quantidade inteira > 0.
-- Hoje só há shards de affix (`AffixShard:<affixId>`); glyphs e runes (P1) entram como novos
-- prefixos de chave, sem mudar o formato do save.
-- Toda função devolve uma tabela NOVA (o chamador troca o estado de uma vez: transação).
local Constants = require(script.Parent.Parent.Parent.Core.Constants)

export type Materials = { [string]: number }
-- Quantidades por chave (custo ou ganho de uma operação).
export type Amounts = { [string]: number }

local SHARD_PREFIX = "AffixShard:"

-- Grava a quantidade (zero some da tabela: o save só guarda o que existe).
local function setCount(map: Materials, key: string, value: number)
	if value > 0 then
		map[key] = value
	else
		(map :: { [string]: any })[key] = nil
	end
end

local Materials = {}

Materials.SHARD_PREFIX = SHARD_PREFIX

function Materials.shardKey(affixId: string): string
	return SHARD_PREFIX .. affixId
end

-- Id do affix de uma chave de shard; nil = não é shard.
function Materials.affixOfKey(key: string): string?
	if string.sub(key, 1, #SHARD_PREFIX) ~= SHARD_PREFIX then
		return nil
	end
	local affixId = string.sub(key, #SHARD_PREFIX + 1)
	return if affixId ~= "" then affixId else nil
end

function Materials.count(materials: Materials, key: string): number
	return materials[key] or 0
end

local function isCount(value: number): boolean
	return value == value and value >= 0 and value == math.floor(value) and value ~= math.huge
end

-- Soma `amounts` (inteiros ≥ 0), preso ao teto. Quantidade inválida é erro do chamador.
function Materials.add(materials: Materials, amounts: Amounts): Materials
	local result = table.clone(materials)
	for key, amount in amounts do
		assert(isCount(amount), `Materials.add: quantidade inválida para {key}`)
		setCount(result, key, math.min((result[key] or 0) + amount, Constants.MATERIAL_STACK_MAX))
	end
	return result
end

-- Tem tudo que `amounts` pede?
function Materials.has(materials: Materials, amounts: Amounts): boolean
	for key, amount in amounts do
		if (materials[key] or 0) < amount then
			return false
		end
	end
	return true
end

-- Tira `amounts`; nil se faltar algum (nada muda). Quantidade zerada some da tabela.
function Materials.spend(materials: Materials, amounts: Amounts): Materials?
	if not Materials.has(materials, amounts) then
		return nil
	end
	local result = table.clone(materials)
	for key, amount in amounts do
		assert(isCount(amount), `Materials.spend: quantidade inválida para {key}`)
		setCount(result, key, (result[key] or 0) - amount)
	end
	return result
end

-- Material cru do save → tabela limpa. Descarta chave desconhecida (shard de affix que saiu
-- dos dados) e quantidade que não é inteiro > 0; prende ao teto. Nunca falha.
-- Devolve (materiais, nº de correções).
function Materials.sanitize(raw: any, knownAffixes: { [string]: any }): (Materials, number)
	local result: Materials = {}
	local fixes = 0
	if type(raw) ~= "table" then
		return result, if raw == nil then 0 else 1
	end
	for key, value in raw do
		local affixId = if type(key) == "string" then Materials.affixOfKey(key) else nil
		local amount = tonumber(value)
		if not affixId or knownAffixes[affixId] == nil or amount == nil or amount ~= amount then
			fixes += 1
		else
			local clean = math.clamp(math.floor(amount), 0, Constants.MATERIAL_STACK_MAX)
			if clean ~= amount then
				fixes += 1
			end
			if clean > 0 then
				result[key] = clean
			end
		end
	end
	return result, fixes
end

return table.freeze(Materials)
