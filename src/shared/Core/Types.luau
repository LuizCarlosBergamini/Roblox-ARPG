--!strict
-- Tipos globais do jogo (CLAUDE.md §10). Só tipos; valores de runtime ficam em Constants.

export type Tag =
	"Projectile"
	| "Area"
	| "Melee"
	| "Energy"
	| "Minion"
	| "Duration"
	| "Channelled"
	| "Beam"
	| "Movement"
	| "Buff"
	| "Defense"
	| "Conversion"
	| "Transformation"
	| "Zone"
	| "Attack"

export type DamageType = "Physical" | "Fire" | "Ice" | "Lightning" | "Shadow"

export type ModifierKind = "Flat" | "Increased" | "More"

-- Stat é string aberta para que stats novos entrem só por dados
-- (ex.: "Damage", "FireDamage", "CritChance", "CritMultiplier").
export type Stat = string

-- Um único formato de modificador para todas as fontes (suporte, passiva, item, nó, área).
-- Valores de Increased/More são frações: 0.5 = 50%.
export type Modifier = {
	stat: Stat,
	kind: ModifierKind,
	value: number,
	conditionTags: { Tag }?,
	source: string, -- ex.: "support:Overload", "item:<uid>", "area:<id>"
}

return {}
