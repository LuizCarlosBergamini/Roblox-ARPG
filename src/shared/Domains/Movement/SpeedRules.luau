--!strict
-- Regra pura da velocidade de andar: multiplicadores por fonte ("charge", buffs, lentidão...)
-- se multiplicam. Uma fonte por chave: aplicar de novo substitui; nil remove.
local Types = require(script.Parent.Parent.Parent.Core.Types)
local Constants = require(script.Parent.Parent.Parent.Core.Constants)
local ModifierStack = require(script.Parent.Parent.Combat.ModifierStack)

export type Multipliers = { [string]: number }

local NO_TAGS: { Types.Tag } = table.freeze({})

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

-- Multiplicador da fonte "stats" vindo do stat MoveSpeed do stack (base 1: +10% increased =
-- 1.1), entre 0 e MOVE_SPEED_CAP.
function SpeedRules.statMultiplier(stack: ModifierStack.ModifierStack): number
	return math.clamp(stack:evaluate({ "MoveSpeed" }, NO_TAGS, 1), 0, Constants.MOVE_SPEED_CAP)
end

return SpeedRules
