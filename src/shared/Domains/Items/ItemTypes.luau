--!strict
-- Tipos de item (CLAUDE.md §9.9, §10). `ItemInstance` é o item do jogador (salvo, negociável no
-- futuro); bases, affixes, raridades e slots são dados fixos em Items/Data. Os dois nunca se
-- misturam: o item guarda só ids, tier e uma fração do roll, nunca o valor final (rebalancear um
-- tier não deixa itens antigos inválidos).
local Types = require(script.Parent.Parent.Parent.Core.Types)

-- Strings abertas: raridades (Exalted, Unique) e slots (offhand, anéis...) novos entram só
-- por dados (§3).
export type RarityId = string
export type SlotId = string

export type AffixSlotType = "Prefix" | "Suffix"

-- Um affix rolado: `tier` é o índice em AffixDef.tiers; `roll` é uma fração 0–1 entre o min e
-- o max do tier (valor = lerp(min, max, roll), arredondado ao `step` do affix).
export type AffixRoll = {
	id: string,
	tier: number,
	roll: number,
}

export type ItemInstance = {
	uid: string, -- único global, gerado no servidor (trade futuro)
	baseId: string,
	rarity: RarityId,
	itemLevel: number, -- nível do monstro que dropou; limita os tiers (e o forge)
	affixes: { AffixRoll },
	forgePotential: number,
	seed: number, -- seed do RNG que criou o item (§9.2: registrar a seed)
	-- Escopo futuro (§3): opcionais desde o schema 1.
	uniqueId: string?,
	sealedAffix: AffixRoll?,
	legendaryPotential: number?,
	appearanceId: string?,
}

-- Modificador fixo da base. `displayKey` aponta para a string que descreve o valor.
export type Implicit = {
	stat: Types.Stat,
	kind: Types.ModifierKind,
	value: number,
	conditionTags: { Types.Tag }?,
	displayKey: string,
}

export type ItemBaseDef = {
	id: string,
	slot: SlotId,
	displayNameKey: string,
	levelReq: number, -- requisito para equipar e nível mínimo de item para dropar
	implicits: { Implicit },
}

export type AffixTier = {
	min: number,
	max: number,
	levelReq: number, -- nível de item mínimo para rolar este tier e para equipar um item com ele
	weight: number?, -- peso no sorteio do drop (nil = 1)
	dropOnly: boolean?, -- tiers 6–7 (§10): reservados; o sorteio normal nunca os escolhe
}

export type AffixDef = {
	id: string,
	slotType: AffixSlotType,
	stat: Types.Stat,
	kind: Types.ModifierKind,
	conditionTags: { Types.Tag }?,
	-- Grão do MVP para o `allowedBases` do §10: qualquer base desses slots aceita o affix.
	allowedSlots: { SlotId },
	weight: number, -- peso relativo no sorteio
	-- Arredondamento do valor (1 = inteiro, 0.01 = 1%). nil = sem arredondar.
	step: number?,
	displayKey: string,
	tiers: { AffixTier },
}

export type RarityDef = {
	id: RarityId,
	displayNameKey: string,
	order: number, -- para ordenar/comparar (Normal < Magic < Rare)
	minAffixes: number,
	maxAffixes: number,
	maxPrefixes: number,
	maxSuffixes: number,
}

export type EquipmentSlotDef = {
	id: SlotId,
	displayNameKey: string,
	iconKey: string, -- Attribute em Config.ItemIcons com o id da imagem (fase E)
}

-- Conjunto de dados que a lógica pura recebe (injetável nos testes).
export type ItemDefs = {
	bases: { [string]: ItemBaseDef },
	affixes: { [string]: AffixDef },
	rarities: { [RarityId]: RarityDef },
}

local AFFIX_SLOT_TYPES = table.freeze({ "Prefix", "Suffix" } :: { AffixSlotType })

-- Stats que itens podem dar (os specs de dados checam contra esta lista). A fase B liga os
-- stats de defesa e sustento (Armor, resistências, MoveSpeed, HealthRegen, LifeLeech).
local ITEM_STATS = table.freeze({
	"Damage",
	"FireDamage",
	"LightningDamage",
	"MaxHealth",
	"MaxEnergy",
	"EnergyRegen",
	"Armor",
	"FireResistance",
	"IceResistance",
	"LightningResistance",
	"ShadowResistance",
	"CritChance",
	"CritMultiplier",
	"AttackSpeed",
	"MoveSpeed",
	"HealthRegen",
	"LifeLeech",
} :: { Types.Stat })

return table.freeze({
	AFFIX_SLOT_TYPES = AFFIX_SLOT_TYPES,
	ITEM_STATS = ITEM_STATS,
})
