--!strict
-- IA pura de monstro corpo a corpo: Idle → Chase → Windup → (Strike) → Recover → Chase/Idle.
-- O ponto do golpe é travado no início do aviso: rolar para fora do disco evita o golpe.
-- Só persegue quem chega a até `aggroRange`. Longe demais de casa (coleira), desiste e volta
-- (Return) sem aceitar alvo até chegar. Sem linha de visão até o alvo, pede um caminho (PathTo).
-- O serviço faz os efeitos (andar, avisar, causar dano); aqui só se decide a ação.
local HitShapes = require(script.Parent.Parent.Combat.HitShapes)
local MonsterConfig = require(script.Parent.Data.MonsterConfig)
local MonsterScheduler = require(script.Parent.MonsterScheduler)
local Monsters = require(script.Parent.Data.Monsters)

export type Phase = "Idle" | "Chase" | "Windup" | "Recover" | "Return"

export type AIState = {
	phase: Phase,
	phaseStart: number,
	targetId: number?,
	aimPoint: Vector3?,
	lastAttack: number?,
}

export type Perception = {
	alive: boolean,
	selfPosition: Vector3,
	targetId: number?,
	targetPosition: Vector3?,
	-- false = parede entre o monstro e o alvo (nil conta como true).
	hasLineOfSight: boolean?,
	-- Ponto de origem (coleira). nil = sem coleira.
	homePosition: Vector3?,
}

export type ActionKind = "Idle" | "MoveTo" | "PathTo" | "ReturnHome" | "BeginWindup" | "Strike" | "Hold"

export type Action = {
	kind: ActionKind,
	-- MoveTo/PathTo: para onde; ReturnHome: a casa; BeginWindup/Strike: centro do golpe
	position: Vector3?,
	targetId: number?,
}

local MonsterAI = {}

function MonsterAI.newState(now: number): AIState
	return { phase = "Idle", phaseStart = now, targetId = nil, aimPoint = nil, lastAttack = nil }
end

local function setPhase(state: AIState, phase: Phase, now: number)
	state.phase = phase
	state.phaseStart = now
end

function MonsterAI.step(state: AIState, perception: Perception, def: Monsters.MonsterDef, now: number): Action
	if not perception.alive then
		return { kind = "Hold" }
	end
	local attack = def.attack

	if state.phase == "Windup" then
		if now - state.phaseStart < attack.windup then
			return { kind = "Hold", position = state.aimPoint }
		end
		setPhase(state, "Recover", now)
		return { kind = "Strike", position = state.aimPoint, targetId = state.targetId }
	end

	if state.phase == "Recover" then
		if now - state.phaseStart < attack.recovery then
			return { kind = "Hold" }
		end
		setPhase(state, "Chase", now)
	end

	local home = perception.homePosition
	if state.phase == "Return" and home then
		if not MonsterScheduler.beyondLeash(perception.selfPosition, home, MonsterConfig.HOME_ARRIVE_RADIUS) then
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
	if perception.targetId == nil or targetPosition == nil or distance > def.aggroRange then
		if state.phase ~= "Idle" then
			setPhase(state, "Idle", now)
		end
		state.targetId = nil
		return { kind = "Idle" }
	end

	if state.phase ~= "Chase" then
		setPhase(state, "Chase", now)
	end
	state.targetId = perception.targetId

	if distance <= attack.range then
		local lastAttack = state.lastAttack
		if lastAttack == nil or now - lastAttack >= attack.cooldown then
			-- Golpe centrado no alvo, mas nunca além do alcance do ataque.
			local offset = HitShapes.flat(targetPosition) - HitShapes.flat(perception.selfPosition)
			local reach = math.min(offset.Magnitude, attack.range)
			local direction = if offset.Magnitude > 1e-6 then offset.Unit else Vector3.zero
			local selfFlat = HitShapes.flat(perception.selfPosition)
			state.aimPoint = selfFlat + direction * reach + Vector3.new(0, perception.selfPosition.Y, 0)
			state.lastAttack = now
			setPhase(state, "Windup", now)
			return { kind = "BeginWindup", position = state.aimPoint, targetId = state.targetId }
		end
		return { kind = "Hold", targetId = state.targetId }
	end

	local kind: ActionKind = if perception.hasLineOfSight == false then "PathTo" else "MoveTo"
	return { kind = kind, position = targetPosition, targetId = state.targetId }
end

return MonsterAI
