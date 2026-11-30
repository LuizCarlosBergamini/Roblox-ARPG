--!strict
-- Regras puras do chefe: fase pela vida, avisos mais curtos em fúria e rotação de ataques.
-- A IA (MonsterAI) pergunta aqui qual é o próximo ataque; os números vêm de MonsterDef.boss.
local Monsters = require(script.Parent.Data.Monsters)

export type BossPhase = "Normal" | "Enraged"

local BossRules = {}

-- Fúria com vida ≤ limiar (borda incluída: exatamente 50% já é fúria).
function BossRules.phaseFor(healthFraction: number, config: Monsters.BossConfig): BossPhase
	return if healthFraction <= config.enrageThreshold then "Enraged" else "Normal"
end

function BossRules.windupMultiplier(phase: BossPhase, config: Monsters.BossConfig): number
	return if phase == "Enraged" then config.enrageWindupMultiplier else 1
end

function BossRules.rotationFor(phase: BossPhase, config: Monsters.BossConfig): { string }
	return if phase == "Enraged" then config.enragedRotation else config.rotation
end

-- Id do ataque na posição `index` (1, 2, 3... sem fim) da rotação da fase. Trocar de fase não
-- reinicia a contagem: segue do mesmo índice na rotação nova.
function BossRules.attackAt(index: number, phase: BossPhase, config: Monsters.BossConfig): string
	local rotation = BossRules.rotationFor(phase, config)
	return rotation[(math.max(1, index) - 1) % #rotation + 1]
end

return BossRules
