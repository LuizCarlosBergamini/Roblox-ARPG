--!strict
-- IA pura de monstro: Idle → Chase → Windup → (Strike) → Recover → Chase/Idle.
-- O golpe é travado no início do aviso (origem, direção e ponto): sair da área avisada evita o
-- golpe. Só persegue quem chega a até `aggroRange` ou o acertou há pouco (canTarget). Longe demais
-- de casa (coleira), desiste e volta (Return); no caminho só volta a perceber um jogador quando
-- monstro e jogador estão dentro da coleira (canResumeFromReturn). Sem alvo há RETURN_HOME_DELAY e
-- fora de casa, também volta, aceitando qualquer alvo no caminho. Sem linha de visão até
-- o alvo, não ataca e pede um caminho (PathTo).
-- Escolha do ataque (MonsterDef.attacks, em ordem de prioridade): o primeiro pronto (recarga) e
-- no alcance. Ranged mantém `preferredRange` (foge se o alvo chega perto e não pode atacar).
-- Boss segue a rotação de BossRules (fúria: avisos mais curtos e rotação própria).
-- O serviço faz os efeitos (andar, avisar, causar dano, avançar); aqui só se decide a ação.
local HitShapes = require(script.Parent.Parent.Combat.HitShapes)
local BossRules = require(script.Parent.BossRules)
local MonsterConfig = require(script.Parent.Data.MonsterConfig)
local MonsterScheduler = require(script.Parent.MonsterScheduler)
local Monsters = require(script.Parent.Data.Monsters)

export type Phase = "Idle" | "Chase" | "Windup" | "Recover" | "Return"

export type AIState = {
	phase: Phase,
	phaseStart: number,
	targetId: number?,
	-- Golpe travado no início do aviso. aimPoint: centro (Circle) ou fim da faixa/trajetória.
	aimPoint: Vector3?,
	aimOrigin: Vector3?,
	aimDirection: Vector3?,
	attackIndex: number?, -- ataque em andamento (Windup/Recover)
	windup: number, -- duração do aviso em andamento (fúria do chefe encurta)
	lastUse: { [number]: number }, -- índice do ataque → início do último uso
	rotationIndex: number, -- chefe: posição na rotação (BossRules.attackAt)
}

export type Perception = {
	alive: boolean,
	selfPosition: Vector3,
	targetId: number?,
	targetPosition: Vector3?,
	-- Último acerto do alvo neste monstro (canTarget). nil = nunca acertou.
	targetLastHitAt: number?,
	-- false = parede entre o monstro e o alvo (nil conta como true).
	hasLineOfSight: boolean?,
	-- Ponto de origem (coleira). nil = sem coleira.
	homePosition: Vector3?,
	-- Vida atual / máxima (fúria do chefe). nil = vida cheia.
	healthFraction: number?,
	-- Multiplicador de velocidade de ataque (mods): recarga efetiva = cooldown / attackSpeed.
	attackSpeed: number?,
}

export type ActionKind = "Idle" | "MoveTo" | "PathTo" | "ReturnHome" | "BeginWindup" | "Strike" | "Hold"

export type Action = {
	kind: ActionKind,
	-- MoveTo/PathTo: para onde; ReturnHome: a casa; BeginWindup/Strike: centro (Circle) ou fim
	-- da faixa/trajetória (Line/Projectile/Nova)
	position: Vector3?,
	targetId: number?,
	-- MoveTo/PathTo: parar a esta distância do destino
	stop: number?,
	-- BeginWindup/Strike: qual ataque, de onde e para onde
	attackIndex: number?,
	origin: Vector3?,
	direction: Vector3?,
	-- BeginWindup: duração do aviso
	duration: number?,
}

local EPSILON = 1e-6
-- Direção quando o alvo está exatamente em cima do monstro (qualquer uma serve).
local FALLBACK_DIRECTION = Vector3.new(0, 0, -1)

local MonsterAI = {}

function MonsterAI.newState(now: number): AIState
	return {
		phase = "Idle",
		phaseStart = now,
		targetId = nil,
		aimPoint = nil,
		aimOrigin = nil,
		aimDirection = nil,
		attackIndex = nil,
		windup = 0,
		lastUse = {},
		rotationIndex = 1,
	}
end

-- O monstro pode ter como alvo um jogador a `distance`? Sim se ele está no aggro ou acertou o monstro
-- há até AGGRO_MEMORY (bordas incluídas). `lastHitAt` no mesmo relógio de `now`.
function MonsterAI.canTarget(distance: number, aggroRange: number, lastHitAt: number?, now: number): boolean
	if distance <= aggroRange then
		return true
	end
	return lastHitAt ~= nil and now - lastHitAt <= MonsterConfig.AGGRO_MEMORY
end

-- O monstro que está voltando para casa (fase Return) pode aceitar este alvo? Só quando ele já está
-- dentro da coleira e o alvo também (a coleira de casa vale para os dois): sem isso um jogador longe
-- de casa arrastaria o monstro para sempre. Dentro disso vale a regra normal (aggro ou memória).
function MonsterAI.canResumeFromReturn(perception: Perception, def: Monsters.MonsterDef, now: number): boolean
	local home, targetPosition = perception.homePosition, perception.targetPosition
	if not home or not targetPosition or perception.targetId == nil then
		return false
	end
	local leash = MonsterConfig.LEASH_RADIUS
	if
		MonsterScheduler.beyondLeash(perception.selfPosition, home, leash)
		or MonsterScheduler.beyondLeash(targetPosition, home, leash)
	then
		return false
	end
	local distance = (HitShapes.flat(targetPosition) - HitShapes.flat(perception.selfPosition)).Magnitude
	return MonsterAI.canTarget(distance, def.aggroRange, perception.targetLastHitAt, now)
end

local function setPhase(state: AIState, phase: Phase, now: number)
	state.phase = phase
	state.phaseStart = now
end

local function indexOf(def: Monsters.MonsterDef, attackId: string): number?
	for index, attack in def.attacks do
		if attack.id == attackId then
			return index
		end
	end
	return nil
end

local function bossPhase(def: Monsters.MonsterDef, healthFraction: number?): BossRules.BossPhase
	local boss = def.boss
	if def.behavior ~= "Boss" or not boss then
		return "Normal"
	end
	return BossRules.phaseFor(healthFraction or 1, boss)
end

-- Recarga do ataque `index` terminou (borda incluída).
function MonsterAI.isReady(
	state: AIState,
	def: Monsters.MonsterDef,
	index: number,
	now: number,
	attackSpeed: number?
): boolean
	local last = state.lastUse[index]
	if last == nil then
		return true
	end
	local speed = math.max(EPSILON, attackSpeed or 1)
	return now - last >= def.attacks[index].cooldown / speed
end

-- (ataque para começar agora, ou nil; ataque cujo alcance guia a perseguição).
function MonsterAI.chooseAttack(
	state: AIState,
	def: Monsters.MonsterDef,
	distance: number,
	now: number,
	attackSpeed: number?,
	healthFraction: number?
): (number?, number)
	local boss = def.boss
	if def.behavior == "Boss" and boss then
		local id = BossRules.attackAt(state.rotationIndex, bossPhase(def, healthFraction), boss)
		local index = indexOf(def, id) or 1
		local ready = distance <= def.attacks[index].range and MonsterAI.isReady(state, def, index, now, attackSpeed)
		return if ready then index else nil, index
	end
	for index, attack in def.attacks do
		if distance <= attack.range and MonsterAI.isReady(state, def, index, now, attackSpeed) then
			return index, index
		end
	end
	return nil, 1
end

-- Trava o golpe: origem no monstro, direção para o alvo, ponto conforme a forma.
local function aim(
	attack: Monsters.MonsterAttack,
	selfPosition: Vector3,
	targetPosition: Vector3
): (Vector3, Vector3, Vector3)
	local selfFlat = HitShapes.flat(selfPosition)
	local offset = HitShapes.flat(targetPosition) - selfFlat
	local direction = if offset.Magnitude > EPSILON then offset.Unit else FALLBACK_DIRECTION
	local height = Vector3.new(0, selfPosition.Y, 0)
	local reach = if attack.shape == "Circle"
		then math.min(offset.Magnitude, attack.range) -- centrado no alvo, nunca além do alcance
		else attack.length or attack.range
	return selfPosition, direction, selfFlat + direction * reach + height
end

local function beginWindup(
	state: AIState,
	def: Monsters.MonsterDef,
	index: number,
	perception: Perception,
	targetPosition: Vector3,
	now: number
): Action
	local attack = def.attacks[index]
	local origin, direction, point = aim(attack, perception.selfPosition, targetPosition)
	state.aimOrigin, state.aimDirection, state.aimPoint = origin, direction, point
	state.attackIndex = index
	state.lastUse[index] = now
	local multiplier = 1
	local boss = def.boss
	if def.behavior == "Boss" and boss then
		multiplier = BossRules.windupMultiplier(bossPhase(def, perception.healthFraction), boss)
		state.rotationIndex += 1
	end
	state.windup = attack.windup * multiplier
	setPhase(state, "Windup", now)
	return {
		kind = "BeginWindup",
		position = point,
		origin = origin,
		direction = direction,
		attackIndex = index,
		targetId = state.targetId,
		duration = state.windup,
	}
end

-- Ponto a `distance` do alvo, do lado oposto (fugir para manter distância).
local function retreatPoint(selfPosition: Vector3, targetPosition: Vector3, distance: number): Vector3
	local away = HitShapes.flat(selfPosition) - HitShapes.flat(targetPosition)
	local direction = if away.Magnitude > EPSILON then away.Unit else -FALLBACK_DIRECTION
	return HitShapes.flat(targetPosition) + direction * distance + Vector3.new(0, selfPosition.Y, 0)
end

function MonsterAI.step(state: AIState, perception: Perception, def: Monsters.MonsterDef, now: number): Action
	if not perception.alive then
		return { kind = "Hold" }
	end

	if state.phase == "Windup" then
		if now - state.phaseStart < state.windup then
			return { kind = "Hold", position = state.aimPoint }
		end
		setPhase(state, "Recover", now)
		return {
			kind = "Strike",
			position = state.aimPoint,
			origin = state.aimOrigin,
			direction = state.aimDirection,
			attackIndex = state.attackIndex,
			targetId = state.targetId,
		}
	end

	if state.phase == "Recover" then
		local attack = def.attacks[state.attackIndex or 1]
		if now - state.phaseStart < attack.recovery then
			return { kind = "Hold" }
		end
		state.attackIndex = nil
		setPhase(state, "Chase", now)
	end

	local home = perception.homePosition
	if state.phase == "Return" and home then
		-- Chegou em casa, ou tem um jogador ao alcance dentro da coleira (volta a perceber mesmo no
		-- caminho de casa): sai do Return e segue para a escolha de alvo abaixo.
		if
			not MonsterScheduler.beyondLeash(perception.selfPosition, home, MonsterConfig.HOME_ARRIVE_RADIUS)
			or MonsterAI.canResumeFromReturn(perception, def, now)
		then
			setPhase(state, "Idle", now)
		else
			return { kind = "ReturnHome", position = home }
		end
	end
	if home and MonsterScheduler.beyondLeash(perception.selfPosition, home, MonsterConfig.LEASH_RADIUS) then
		setPhase(state, "Return", now)
		state.targetId = nil
		return { kind = "ReturnHome", position = home }
	end

	local targetPosition = perception.targetPosition
	local distance = if targetPosition
		then (HitShapes.flat(targetPosition) - HitShapes.flat(perception.selfPosition)).Magnitude
		else math.huge
	if
		perception.targetId == nil
		or targetPosition == nil
		or not MonsterAI.canTarget(distance, def.aggroRange, perception.targetLastHitAt, now)
	then
		if state.phase ~= "Idle" then
			setPhase(state, "Idle", now)
		end
		state.targetId = nil
		-- Parado fora de casa sem alvo há um tempo: volta. A fase continua Idle, então um alvo novo
		-- no caminho é aceito na hora (diferente da fuga da coleira, a fase Return).
		if
			home
			and now - state.phaseStart >= MonsterConfig.RETURN_HOME_DELAY
			and MonsterScheduler.beyondLeash(perception.selfPosition, home, MonsterConfig.HOME_ARRIVE_RADIUS)
		then
			return { kind = "ReturnHome", position = home }
		end
		return { kind = "Idle" }
	end

	if state.phase ~= "Chase" then
		setPhase(state, "Chase", now)
	end
	state.targetId = perception.targetId

	local canAttack = perception.hasLineOfSight ~= false
	local start, approach =
		MonsterAI.chooseAttack(state, def, distance, now, perception.attackSpeed, perception.healthFraction)
	if start and canAttack then
		return beginWindup(state, def, start, perception, targetPosition, now)
	end

	local approachRange = def.attacks[approach].range
	local stop = approachRange * MonsterConfig.ATTACK_STOP_FRACTION
	local preferred = def.preferredRange
	if def.behavior == "Ranged" and preferred then
		if distance < preferred then
			return {
				kind = "MoveTo",
				position = retreatPoint(perception.selfPosition, targetPosition, preferred),
				stop = 0,
				targetId = state.targetId,
			}
		end
		stop = preferred
	end

	if distance <= approachRange and canAttack then
		return { kind = "Hold", targetId = state.targetId }
	end
	local kind: ActionKind = if canAttack then "MoveTo" else "PathTo"
	return { kind = kind, position = targetPosition, stop = stop, targetId = state.targetId }
end

return MonsterAI
