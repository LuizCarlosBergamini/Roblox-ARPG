--!strict
-- Raridades de monstro (dados). A raridade dá Modifiers (ex.: Rare = ×3 de vida, como "More"
-- de +200%) que entram no ModifierStack do monstro, um número de mods sorteados de
-- MonsterMods (MonsterRoller) e um multiplicador de XP (usado na fase de XP).
local Types = require(script.Parent.Parent.Parent.Parent.Core.Types)

export type RarityDef = {
	id: string,
	displayNameKey: string,
	modCount: number,
	xpMultiplier: number,
	modifiers: { Types.Modifier },
}

local defs: { [string]: RarityDef } = {
	Normal = {
		id = "Normal",
		displayNameKey = "monsterRarity.Normal.name",
		modCount = 0,
		xpMultiplier = 1,
		modifiers = {},
	},
	Rare = {
		id = "Rare",
		displayNameKey = "monsterRarity.Rare.name",
		modCount = 2,
		xpMultiplier = 5,
		modifiers = {
			{ stat = "MaxHealth", kind = "More", value = 2, source = "rarity:Rare" },
		},
	},
}

return table.freeze({
	NORMAL = "Normal",
	RARE = "Rare",
	-- Chance de raro quando quem cria o monstro não diz outra (a AreaDef de cada pacote diz).
	DEFAULT_RARE_CHANCE = 0.2,
	defs = table.freeze(defs),
})
