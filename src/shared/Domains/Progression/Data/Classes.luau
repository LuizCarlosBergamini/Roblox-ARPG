--!strict
-- Classes (dados). MVP: 1 classe provisória; o formato já suporta as 3 e os Despertares (§3).
-- Vida e energia são stats base da classe e passam pelo ModifierStack do jogador.
export type ClassDef = {
	id: string,
	displayNameKey: string,
	baseStats: { [string]: number }, -- MaxHealth, MaxEnergy, EnergyRegen...
	startingTechniques: { string }, -- ids em Techniques, na ordem da barra
	supportSlotsPerTechnique: number,
	passiveTreeId: string?,
	awakenings: { string },
}

local Classes: { [string]: ClassDef } = {
	Fighter = {
		id = "Fighter",
		displayNameKey = "class.Fighter.name",
		baseStats = {
			MaxHealth = 100,
			MaxEnergy = 100,
			EnergyRegen = 12, -- por segundo
		},
		startingTechniques = { "GaleSlash", "SpiralCore" },
		supportSlotsPerTechnique = 2,
		passiveTreeId = nil,
		awakenings = {},
	},
}

local module = {
	DEFAULT_CLASS = "Fighter",
	defs = Classes,
}

return table.freeze(module)
