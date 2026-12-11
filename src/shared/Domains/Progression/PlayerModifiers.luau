--!strict
-- Modifiers do jogador fora dos suportes: nível da classe + equipamento. Fonte única: o servidor põe
-- cada fonte no stack do CombatService (setPlayerModifiers) e o cliente monta a mesma lista do nível
-- e do equipamento que já conhece, para prever recarga e efeitos com os números do servidor.
local Types = require(script.Parent.Parent.Parent.Core.Types)
local ItemFactory = require(script.Parent.Parent.Items.ItemFactory)
local ItemTypes = require(script.Parent.Parent.Items.ItemTypes)
local ProgressionRules = require(script.Parent.ProgressionRules)

export type Equipment = { [ItemTypes.SlotId]: ItemTypes.ItemInstance }

local PlayerModifiers = {
	LEVEL_SOURCE = ProgressionRules.LEVEL_SOURCE,
	-- Fonte única de todo o equipamento (trocar de item é uma troca atômica).
	EQUIPMENT_SOURCE = "equipment",
}

function PlayerModifiers.fromLevel(classDef: ProgressionRules.LevelGrowth, level: number): { Types.Modifier }
	return ProgressionRules.levelModifiers(classDef, level)
end

function PlayerModifiers.fromEquipment(equipment: Equipment, defs: ItemTypes.ItemDefs?): { Types.Modifier }
	return ItemFactory.equipmentModifiers(equipment, PlayerModifiers.EQUIPMENT_SOURCE, defs)
end

-- Todas as fontes juntas, como no stack do servidor.
function PlayerModifiers.build(
	classDef: ProgressionRules.LevelGrowth,
	level: number,
	equipment: Equipment,
	defs: ItemTypes.ItemDefs?
): { Types.Modifier }
	local modifiers = PlayerModifiers.fromLevel(classDef, level)
	for _, modifier in PlayerModifiers.fromEquipment(equipment, defs) do
		table.insert(modifiers, modifier)
	end
	return modifiers
end

return PlayerModifiers
