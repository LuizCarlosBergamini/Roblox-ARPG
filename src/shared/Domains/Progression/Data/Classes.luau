--!strict
-- Classes (dados). MVP: 1 classe provisória; o formato já suporta as 3 e os Despertares (§3).
-- Vida e energia são stats base da classe e passam pelo ModifierStack do jogador.
export type ClassDef = {
	id: string,
	displayNameKey: string,
	baseStats: { [string]: number }, -- MaxHealth, MaxEnergy, EnergyRegen...
	-- Kit inicial: já possuído, não gasta pontos e não pode ser devolvido (UnlockRules).
	startingTechniques: { string }, -- ids em Techniques, na ordem da barra
	startingSupports: { string },
	-- Pontos de desbloqueio no nível 1 (cada nível dá mais Constants.POINTS_PER_LEVEL).
	startingPoints: number,
	-- Ganho por nível acima do 1 (Flat, source "level"; ProgressionRules.levelModifiers).
	-- Flat soma na BASE: depois passa por todos os "increased"/"more" (itens, suportes...).
	--   • MaxHealth/MaxEnergy: base da classe + nível;
	--   • Damage: dano adicionado a CADA golpe, de qualquer tipo (DamageCalculator: base +
	--     adicionado, antes dos multiplicadores).
	-- Qualquer stat do ModifierStack serve: Destreza/Inteligência no futuro são só dados.
	perLevel: { [string]: number },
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
		startingTechniques = { "GaleSlash" },
		startingSupports = {},
		startingPoints = 1,
		-- Nível 10: +72 vida, +27 energia, +9 de dano por golpe (Corte Vendaval 12 → 21).
		perLevel = {
			MaxHealth = 8,
			MaxEnergy = 3,
			Damage = 1,
		},
		supportSlotsPerTechnique = 2,
		passiveTreeId = nil,
		awakenings = {},
	},
}

for _, def in Classes do
	table.freeze(def.baseStats)
	table.freeze(def.startingTechniques)
	table.freeze(def.startingSupports)
	table.freeze(def.perLevel)
	table.freeze(def.awakenings)
	table.freeze(def)
end

local module = {
	DEFAULT_CLASS = "Fighter",
	defs = table.freeze(Classes),
}

return table.freeze(module)
