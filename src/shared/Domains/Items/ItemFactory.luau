--!strict
-- Cria itens e traduz itens em Modifiers (lógica pura; §9.2: RNG só por seed injetada).
-- `create` usa `Random.new(params.seed)`: a mesma seed sempre gera o mesmo item, e a seed fica
-- gravada no item. `modifiers` é a mesma conta para o servidor (equipar) e a UI (tooltip).
local Constants = require(script.Parent.Parent.Parent.Core.Constants)
local Types = require(script.Parent.Parent.Parent.Core.Types)
local ItemTypes = require(script.Parent.ItemTypes)
local ItemBases = require(script.Parent.Data.ItemBases)
local Affixes = require(script.Parent.Data.Affixes)
local Rarities = require(script.Parent.Data.Rarities)

export type CreateParams = {
	uid: string,
	baseId: string?, -- nil = sorteia entre as bases com levelReq ≤ itemLevel
	rarity: ItemTypes.RarityId,
	itemLevel: number,
	seed: number,
}

local DEFAULT_DEFS: ItemTypes.ItemDefs = table.freeze({
	bases = ItemBases,
	affixes = Affixes,
	rarities = Rarities,
})

local ItemFactory = {}

ItemFactory.DEFAULT_DEFS = DEFAULT_DEFS

-- Chaves em ordem: iterar dicionário não tem ordem garantida, e o sorteio precisa ser
-- determinístico pela seed.
local function sortedKeys<T>(map: { [string]: T }): { string }
	local keys: { string } = {}
	for key in map do
		table.insert(keys, key)
	end
	table.sort(keys)
	return keys
end

local function normalizeLevel(itemLevel: number): number
	return math.max(1, math.floor(itemLevel))
end

-- Índices dos tiers que o sorteio normal pode escolher neste nível de item.
function ItemFactory.eligibleTiers(def: ItemTypes.AffixDef, itemLevel: number): { number }
	local level = normalizeLevel(itemLevel)
	local result: { number } = {}
	for index, tier in def.tiers do
		if not tier.dropOnly and tier.levelReq <= level then
			table.insert(result, index)
		end
	end
	return result
end

-- Valor de um affix: lerp(min, max, roll) do tier, arredondado ao `step`. Tier e roll fora da
-- faixa são presos aos limites (save antigo ou dado rebalanceado nunca quebra).
function ItemFactory.affixValue(def: ItemTypes.AffixDef, tier: number, roll: number): number
	local index = math.clamp(math.floor(tier), 1, #def.tiers)
	local t = def.tiers[index]
	local value = t.min + (t.max - t.min) * math.clamp(roll, 0, 1)
	local step = def.step
	if step and step > 0 then
		value = math.floor(value / step + 0.5) * step
	end
	return value
end

local function pickWeighted(pool: { ItemTypes.AffixDef }, rng: Random): ItemTypes.AffixDef?
	local total = 0
	for _, def in pool do
		total += math.max(0, def.weight)
	end
	if total <= 0 then
		return nil
	end
	local target = rng:NextNumber() * total
	for _, def in pool do
		target -= math.max(0, def.weight)
		if target < 0 then
			return def
		end
	end
	return pool[#pool]
end

local function pickTier(def: ItemTypes.AffixDef, tiers: { number }, rng: Random): number
	local total = 0
	for _, index in tiers do
		total += math.max(0, def.tiers[index].weight or 1)
	end
	local target = rng:NextNumber() * total
	for _, index in tiers do
		target -= math.max(0, def.tiers[index].weight or 1)
		if target < 0 then
			return index
		end
	end
	return tiers[#tiers]
end

local function pickBase(
	params: CreateParams,
	level: number,
	defs: ItemTypes.ItemDefs,
	rng: Random
): ItemTypes.ItemBaseDef
	if params.baseId then
		local base = defs.bases[params.baseId]
		if not base then
			error(`ItemFactory: base desconhecida {params.baseId}`)
		end
		return base
	end
	local candidates: { ItemTypes.ItemBaseDef } = {}
	for _, id in sortedKeys(defs.bases) do
		local base = defs.bases[id]
		if base.levelReq <= level then
			table.insert(candidates, base)
		end
	end
	if #candidates == 0 then
		error(`ItemFactory: nenhuma base para o nível de item {level}`)
	end
	return candidates[rng:NextInteger(1, #candidates)]
end

-- Affixes que a base aceita e que têm algum tier liberado neste nível.
local function affixPool(slot: ItemTypes.SlotId, level: number, defs: ItemTypes.ItemDefs): { ItemTypes.AffixDef }
	local pool: { ItemTypes.AffixDef } = {}
	for _, id in sortedKeys(defs.affixes) do
		local def = defs.affixes[id]
		if table.find(def.allowedSlots, slot) and #ItemFactory.eligibleTiers(def, level) > 0 then
			table.insert(pool, def)
		end
	end
	return pool
end

local function rollAffixes(
	rarity: ItemTypes.RarityDef,
	slot: ItemTypes.SlotId,
	level: number,
	defs: ItemTypes.ItemDefs,
	rng: Random
): { ItemTypes.AffixRoll }
	local result: { ItemTypes.AffixRoll } = {}
	local count = rng:NextInteger(rarity.minAffixes, math.max(rarity.minAffixes, rarity.maxAffixes))
	local caps = { Prefix = rarity.maxPrefixes, Suffix = rarity.maxSuffixes }
	local used: { [string]: boolean } = {}
	local pool = affixPool(slot, level, defs)
	for _ = 1, count do
		local open: { ItemTypes.AffixDef } = {}
		for _, def in pool do
			if not used[def.id] and caps[def.slotType] > 0 then
				table.insert(open, def)
			end
		end
		local def = pickWeighted(open, rng)
		if not def then
			break -- sem affix possível: o item sai com menos (nunca duplica nem fura o limite)
		end
		used[def.id] = true
		caps[def.slotType] -= 1
		local tier = pickTier(def, ItemFactory.eligibleTiers(def, level), rng)
		table.insert(result, { id = def.id, tier = tier, roll = rng:NextNumber() })
	end
	return result
end

function ItemFactory.create(params: CreateParams, defs: ItemTypes.ItemDefs?): ItemTypes.ItemInstance
	local d = defs or DEFAULT_DEFS
	local rarity = d.rarities[params.rarity]
	if not rarity then
		error(`ItemFactory: raridade desconhecida {params.rarity}`)
	end
	local level = normalizeLevel(params.itemLevel)
	local rng = Random.new(params.seed)
	local base = pickBase(params, level, d, rng)
	local affixes = rollAffixes(rarity, base.slot, level, d, rng)
	return {
		uid = params.uid,
		baseId = base.id,
		rarity = rarity.id,
		itemLevel = level,
		affixes = affixes,
		forgePotential = rng:NextInteger(Constants.FORGE_POTENTIAL_MIN, Constants.FORGE_POTENTIAL_MAX),
		seed = params.seed,
	}
end

-- Implicits + affixes do item como Modifiers com a `source` dada (o servidor usa uma fonte
-- única, "equipment", para todo o equipamento). Base ou affix desconhecido é ignorado.
function ItemFactory.modifiers(
	item: ItemTypes.ItemInstance,
	source: string,
	defs: ItemTypes.ItemDefs?
): { Types.Modifier }
	local d = defs or DEFAULT_DEFS
	local result: { Types.Modifier } = {}
	local base = d.bases[item.baseId]
	if base then
		for _, implicit in base.implicits do
			table.insert(result, {
				stat = implicit.stat,
				kind = implicit.kind,
				value = implicit.value,
				conditionTags = implicit.conditionTags,
				source = source,
			})
		end
	end
	for _, affix in item.affixes do
		local def = d.affixes[affix.id]
		if def then
			table.insert(result, {
				stat = def.stat,
				kind = def.kind,
				value = ItemFactory.affixValue(def, affix.tier, affix.roll),
				conditionTags = def.conditionTags,
				source = source,
			})
		end
	end
	return result
end

-- Modifiers de todo o equipamento (um item por slot), todos com a mesma `source`. É a lista
-- que o servidor põe no stack ao equipar/desequipar: uma fonte só, troca atômica.
function ItemFactory.equipmentModifiers(
	equipment: { [ItemTypes.SlotId]: ItemTypes.ItemInstance },
	source: string,
	defs: ItemTypes.ItemDefs?
): { Types.Modifier }
	local result: { Types.Modifier } = {}
	for _, item in equipment do
		for _, modifier in ItemFactory.modifiers(item, source, defs) do
			table.insert(result, modifier)
		end
	end
	return result
end

-- Affixes que uma base deste slot aceita, em ordem de id (sem olhar o nível: a forja põe T1 em
-- qualquer item, decisão do MVP).
function ItemFactory.allowedAffixes(slot: ItemTypes.SlotId, defs: ItemTypes.ItemDefs?): { ItemTypes.AffixDef }
	local d = defs or DEFAULT_DEFS
	local result: { ItemTypes.AffixDef } = {}
	for _, id in sortedKeys(d.affixes) do
		local def = d.affixes[id]
		if table.find(def.allowedSlots, slot) then
			table.insert(result, def)
		end
	end
	return result
end

-- Quantos prefixos e sufixos a lista tem (affix desconhecido não conta).
function ItemFactory.countAffixTypes(affixes: { ItemTypes.AffixRoll }, defs: ItemTypes.ItemDefs?): (number, number)
	local d = defs or DEFAULT_DEFS
	local prefixes, suffixes = 0, 0
	for _, roll in affixes do
		local def = d.affixes[roll.id]
		if def and def.slotType == "Prefix" then
			prefixes += 1
		elseif def then
			suffixes += 1
		end
	end
	return prefixes, suffixes
end

-- Raridade de um item com estes affixes, quando eles mudam (forja): a de menor `order` que
-- comporta a contagem e os limites de prefixo/sufixo, nunca abaixo da atual (uma raridade não
-- cai) e nunca acima de `maxRarityId` (a forja não cria Exalted/Unique). nil = nenhuma comporta.
-- `minAffixes` não conta: ele é do sorteio do drop; um Magic com 1 prefixo que ganha outro
-- prefixo vira Rare com 2 affixes (o Magic só aceita 1 prefixo).
function ItemFactory.rarityFor(
	affixes: { ItemTypes.AffixRoll },
	currentRarityId: ItemTypes.RarityId,
	maxRarityId: ItemTypes.RarityId,
	defs: ItemTypes.ItemDefs?
): ItemTypes.RarityId?
	local d = defs or DEFAULT_DEFS
	local current = d.rarities[currentRarityId]
	local ceiling = d.rarities[maxRarityId]
	if not current or not ceiling then
		return nil
	end
	local prefixes, suffixes = ItemFactory.countAffixTypes(affixes, d)
	local count = prefixes + suffixes
	local best: ItemTypes.RarityDef? = nil
	for _, id in sortedKeys(d.rarities) do
		local rarity = d.rarities[id]
		local inRange = rarity.order >= current.order and (rarity.order <= ceiling.order or rarity.id == current.id)
		local fits = count <= rarity.maxAffixes and prefixes <= rarity.maxPrefixes and suffixes <= rarity.maxSuffixes
		if inRange and fits and (best == nil or rarity.order < best.order) then
			best = rarity
		end
	end
	return if best then best.id else nil
end

-- Requisito para equipar = o maior levelReq entre a base e o tier de cada affix (affix fora dos
-- dados não conta). nil = base desconhecida.
function ItemFactory.levelReq(item: ItemTypes.ItemInstance, defs: ItemTypes.ItemDefs?): number?
	local d = defs or DEFAULT_DEFS
	local base = d.bases[item.baseId]
	if not base then
		return nil
	end
	local result = base.levelReq
	for _, affix in item.affixes do
		local def = d.affixes[affix.id]
		if def then
			local tier = def.tiers[math.clamp(math.floor(affix.tier), 1, #def.tiers)]
			result = math.max(result, tier.levelReq)
		end
	end
	return result
end

-- Slot de equipamento do item. nil = base desconhecida.
function ItemFactory.slotOf(item: ItemTypes.ItemInstance, defs: ItemTypes.ItemDefs?): ItemTypes.SlotId?
	local base = (defs or DEFAULT_DEFS).bases[item.baseId]
	return if base then base.slot else nil
end

return ItemFactory
