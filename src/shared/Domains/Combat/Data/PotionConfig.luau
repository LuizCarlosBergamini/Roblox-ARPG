--!strict
-- Poção de vida (Combat/PotionRules). Valores iniciais; a fase de balanceamento ajusta.
export type PotionConfig = {
	maxCharges: number,
	-- Fração da vida MÁXIMA (no instante do uso) curada, espalhada por `healDuration` segundos.
	healFraction: number,
	healDuration: number,
	-- Quanto de uma carga cada morte devolve (1 = uma carga inteira). Monstro raro e chefe pagam mais.
	refillNormal: number,
	refillRare: number,
	refillBoss: number,
}

local config: PotionConfig = {
	maxCharges = 3,
	healFraction = 0.4,
	healDuration = 2,
	refillNormal = 1 / 12,
	refillRare = 1 / 3,
	refillBoss = 1,
}

return table.freeze(config)
