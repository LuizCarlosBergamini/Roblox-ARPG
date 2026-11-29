--!strict
-- Regra pura da velocidade de andar: multiplicadores por fonte ("charge", buffs, lentidão...)
-- se multiplicam. Uma fonte por chave: aplicar de novo substitui; nil remove.
export type Multipliers = { [string]: number }

local SpeedRules = {}

-- Produto de todos os multiplicadores, nunca negativo.
function SpeedRules.combine(multipliers: Multipliers): number
	local product = 1
	for _, value in multipliers do
		product *= math.max(0, value)
	end
	return product
end

function SpeedRules.walkSpeed(base: number, multipliers: Multipliers): number
	return math.max(0, base) * SpeedRules.combine(multipliers)
end

return SpeedRules
