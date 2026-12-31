--!strict
-- Texto do tooltip de um item (lógica pura). Usa as MESMAS contas do servidor
-- (ItemFactory.affixValue, os implicits da base), então o número na tela é o número aplicado.
-- Valores cuja string tem "{value}%" são frações mostradas ×100 (0.12 → "12"; ver pt-BR).
-- Item com base ou raridade fora dos dados (save antigo, fase C) vira "Item desconhecido",
-- sem slot nem requisito, e nunca quebra a UI.
local Strings = require(script.Parent.Parent.Parent.Core.Strings.Strings)
local ItemTypes = require(script.Parent.ItemTypes)
local ItemFactory = require(script.Parent.ItemFactory)
local EquipmentSlots = require(script.Parent.Data.EquipmentSlots)

export type AffixLine = {
	text: string,
	kind: "Implicit" | "Prefix" | "Suffix",
}

export type Description = {
	known: boolean, -- base conhecida (dá para equipar e mostrar o slot)
	name: string,
	rarity: ItemTypes.RarityId, -- raridade fora dos dados vira "Normal" (cor e texto)
	info: string, -- "Raro · Arma"
	requirement: string?, -- "Requer nível 3" (nil = base desconhecida)
	itemLevel: string,
	forgePotential: string,
	lines: { AffixLine }, -- implicits, depois prefixos, depois sufixos
}

local FALLBACK_RARITY = "Normal"

local ItemText = {}

local function slotName(slot: ItemTypes.SlotId): string
	for _, def in EquipmentSlots do
		if def.id == slot then
			return Strings.get(def.displayNameKey)
		end
	end
	return slot
end

-- Número curto: até 2 casas, sem zeros sobrando (12 → "12", 2.5 → "2.5", 0.333 → "0.33").
function ItemText.formatNumber(value: number): string
	local rounded = math.floor(value * 100 + 0.5) / 100
	if rounded == math.floor(rounded) then
		return string.format("%d", rounded)
	end
	local text = string.format("%.2f", rounded)
	return (string.gsub(text, "0$", ""))
end

-- Linha de um affix/implicit: preenche `{value}` da string; frações viram porcentagem quando a
-- string mostra "%".
function ItemText.formatLine(displayKey: string, value: number): string
	local template = Strings.get(displayKey)
	local shown = if string.find(template, "{value}%", 1, true) then value * 100 else value
	return Strings.format(displayKey, { value = ItemText.formatNumber(shown) })
end

-- Nome curto de um affix (shard no chão, lista da forja): `affixName.<id>`; affix fora dos
-- dados mostra a chave (Strings.get devolve a chave quando falta a string).
function ItemText.affixNameKey(affixId: string): string
	return `affixName.{affixId}`
end

function ItemText.shardLabel(affixId: string): string
	return Strings.format("loot.shard", { affix = Strings.get(ItemText.affixNameKey(affixId)) })
end

function ItemText.describe(item: ItemTypes.ItemInstance, defs: ItemTypes.ItemDefs?): Description
	local d = defs or ItemFactory.DEFAULT_DEFS
	local base = d.bases[item.baseId]
	local rarityDef = d.rarities[item.rarity] or d.rarities[FALLBACK_RARITY]
	local rarityName = if rarityDef then Strings.get(rarityDef.displayNameKey) else item.rarity
	local lines: { AffixLine } = {}
	if base then
		for _, implicit in base.implicits do
			table.insert(lines, { text = ItemText.formatLine(implicit.displayKey, implicit.value), kind = "Implicit" })
		end
	end
	for _, slotType in { "Prefix", "Suffix" } do
		for _, affix in item.affixes do
			local def = d.affixes[affix.id]
			if def and def.slotType == slotType then
				local value = ItemFactory.affixValue(def, affix.tier, affix.roll)
				table.insert(lines, { text = ItemText.formatLine(def.displayKey, value), kind = slotType :: any })
			end
		end
	end
	local levelReq = ItemFactory.levelReq(item, d)
	return {
		known = base ~= nil,
		name = if base then Strings.get(base.displayNameKey) else Strings.get("item.unknown"),
		rarity = if rarityDef then rarityDef.id else FALLBACK_RARITY,
		info = if base
			then Strings.format("item.info", { rarity = rarityName, slot = slotName(base.slot) })
			else rarityName,
		requirement = if levelReq then Strings.format("item.requirement", { level = tostring(levelReq) }) else nil,
		itemLevel = Strings.format("item.itemLevel", { level = tostring(item.itemLevel) }),
		forgePotential = Strings.format("item.forgePotential", { value = tostring(item.forgePotential) }),
		lines = lines,
	}
end

return ItemText
