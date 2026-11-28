--!strict
-- Regras puras de combate: aplicar dano, quem pode acertar quem, fração de vida.
export type Team = "Players" | "Monsters"

local CombatRules = {}

-- Devolve (vida nova, morreu neste golpe). Quem já está morto não morre de novo.
function CombatRules.applyDamage(health: number, amount: number): (number, boolean)
	if health <= 0 then
		return 0, false
	end
	local newHealth = math.max(0, health - math.max(0, amount))
	return newHealth, newHealth <= 0
end

-- Sem PvP e sem fogo amigo: só times diferentes se acertam.
function CombatRules.canHit(attackerTeam: Team, targetTeam: Team): boolean
	return attackerTeam ~= targetTeam
end

function CombatRules.healthFraction(health: number, maxHealth: number): number
	if maxHealth <= 0 then
		return 0
	end
	return math.clamp(health / maxHealth, 0, 1)
end

return CombatRules
