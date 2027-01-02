--!strict
-- Contas de uma partida de mapa gerado: nível da zona, grupo, monstros raros e o limite de loot
-- (dados em Data/RunScaling). Puro.
local Constants = require(script.Parent.Parent.Parent.Core.Constants)
local Types = require(script.Parent.Parent.Parent.Core.Types)
local RunScaling = require(script.Parent.Data.RunScaling)

local RunScalingRules = {}

local function clampLevel(level: number): number
	return math.clamp(math.floor(level), 1, Constants.MAX_LEVEL)
end

-- Nível da zona: o maior nível do grupo (sem nenhum save carregado, 1).
function RunScalingRules.zoneLevel(memberLevels: { number }): number
	local highest = 1
	for _, level in memberLevels do
		highest = math.max(highest, level)
	end
	return clampLevel(highest)
end

function RunScalingRules.partySize(members: number): number
	return math.clamp(math.floor(members), 1, RunScaling.maxParty)
end

-- Pode montar o mapa? Precisa de alguém; depois, de todos do roster (`expected`; 0 = sem roster)
-- com os saves, ou de desistir de esperar quem falta. Sem NENHUM save carregado nunca monta: o mapa
-- sairia no nível 1 para alguém de nível alto.
function RunScalingRules.rosterReady(expected: number, present: number, loaded: number, waited: number): boolean
	if present <= 0 or loaded <= 0 then
		return false
	end
	return (present >= expected and loaded >= present) or waited >= RunScaling.rosterTimeout
end

-- Modifiers do grupo para os monstros (sozinho: nenhum).
function RunScalingRules.partyModifiers(members: number): { Types.Modifier }
	local extra = RunScalingRules.partySize(members) - 1
	if extra == 0 then
		return {}
	end
	local value = RunScaling.partyHealthPerExtra * extra
	return { { stat = "MaxHealth", kind = "More", value = value, source = "party" } }
end

function RunScalingRules.rareChance(base: number, zoneLevel: number): number
	local chance = base + RunScaling.rareChancePerLevel * (clampLevel(zoneLevel) - 1)
	return math.min(chance, math.max(base, RunScaling.rareChanceCap))
end

-- Nível de item (e das chances de raridade) do loot DESTE jogador.
function RunScalingRules.lootLevel(monsterLevel: number, playerLevel: number): number
	return math.max(1, math.floor(math.min(monsterLevel, playerLevel + RunScaling.lootLevelMargin)))
end

return RunScalingRules
