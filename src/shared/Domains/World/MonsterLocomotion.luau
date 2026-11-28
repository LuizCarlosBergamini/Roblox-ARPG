--!strict
-- Regra pura de qual animação de locomoção o monstro toca e em que velocidade.
-- O servidor toca as animações (replicam para todos); aqui só a decisão, testável.
export type Locomotion = "Idle" | "Walk"

local MonsterLocomotion = {
	-- Abaixo disso (studs/s no plano) o monstro está parado: evita "andar" por empurrões da física.
	MIN_WALK_SPEED = 0.5,
	-- Velocidade para a qual a animação de andar padrão do R15 foi feita (WalkSpeed padrão).
	AUTHORED_WALK_SPEED = 16,
	-- Limites do ritmo da animação, para não ficar em câmera lenta nem acelerada demais.
	MIN_PLAYBACK = 0.5,
	MAX_PLAYBACK = 2,
}

function MonsterLocomotion.pick(flatSpeed: number): Locomotion
	if flatSpeed >= MonsterLocomotion.MIN_WALK_SPEED then
		return "Walk"
	end
	return "Idle"
end

-- Ritmo da animação de andar para os pés acompanharem o chão.
function MonsterLocomotion.walkPlaybackSpeed(flatSpeed: number): number
	return math.clamp(
		flatSpeed / MonsterLocomotion.AUTHORED_WALK_SPEED,
		MonsterLocomotion.MIN_PLAYBACK,
		MonsterLocomotion.MAX_PLAYBACK
	)
end

return MonsterLocomotion
