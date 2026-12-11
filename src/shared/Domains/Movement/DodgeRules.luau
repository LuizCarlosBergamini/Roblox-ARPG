--!strict
-- Regras puras do rolamento e da esquiva perfeita. Usadas pelo servidor (autoridade)
-- e pelo cliente (predição local), para que os dois decidam igual.
-- Esquiva perfeita: todo rolamento tem uma janela no início; golpe que cai nela é evitado.
local MovementConfig = require(script.Parent.Data.MovementConfig)

type DodgeConfig = MovementConfig.DodgeConfig

export type DodgeState = {
	lastStart: number?,
	-- Quando o próximo rolamento fica liberado: fim da recarga do anterior, contada do maior entre
	-- o início dele e o fim da recarga de antes (um rolamento aceito cedo pela folga não encurta a
	-- recarga média).
	readyAt: number?,
}

export type HitOutcome = "Hit" | "PerfectDodge"

-- Abaixo disso o vetor é considerado "parado" (ruído de analógico).
local MIN_DIRECTION_MAGNITUDE = 0.01
local DEFAULT_DIRECTION = Vector3.new(0, 0, -1)

local DodgeRules = {
	-- Rolamentos mais velhos que isto (s) não valem mais para julgar golpes (recordStart esquece):
	-- cobre JUDGE_TIMEOUT + MAX_REWIND com folga.
	MEMORY = 3,
}

function DodgeRules.newState(): DodgeState
	return { lastStart = nil, readyAt = nil }
end

-- A recarga acabou? `grace` (só no servidor, RewindConfig.ARRIVAL_GRACE): o pedido chega com o
-- jitter da rede, então um rolamento feito na hora certa pode chegar um pouco antes do fim da
-- recarga medida pela chegada do anterior. O cliente não passa folga.
function DodgeRules.canStart(state: DodgeState, now: number, _cfg: DodgeConfig, grace: number?): boolean
	local readyAt = state.readyAt
	return readyAt == nil or now >= readyAt - math.max(0, grace or 0)
end

-- Começa um rolamento em `now`. A próxima recarga conta do fim desta recarga se o rolamento entrou
-- antes dela (folga), senão de `now`: a folga absorve jitter mas não deixa rolar mais vezes.
function DodgeRules.start(state: DodgeState, now: number, cfg: DodgeConfig)
	state.lastStart = now
	state.readyAt = math.max(now, state.readyAt or now) + cfg.cooldown
end

-- Rolando durante [início, início + duration). `grace` (só no servidor) encurta o fim: o pedido
-- de técnica feito logo depois do rolamento pode chegar um pouco antes, pelo jitter da rede.
function DodgeRules.isRolling(state: DodgeState, now: number, cfg: DodgeConfig, grace: number?): boolean
	local lastStart = state.lastStart
	if lastStart == nil then
		return false
	end
	local elapsed = now - lastStart
	return elapsed >= 0 and elapsed < cfg.duration - math.max(0, grace or 0)
end

-- Atravessa monstros durante o rolamento e por mais `collisionGrace` depois:
-- [início, início + duration + collisionGrace). Só colisão; dano é decidido por resolveHitAt/resolveStrike.
function DodgeRules.passesThroughMonsters(state: DodgeState, now: number, cfg: DodgeConfig): boolean
	local lastStart = state.lastStart
	if lastStart == nil then
		return false
	end
	local elapsed = now - lastStart
	return elapsed >= 0 and elapsed < cfg.duration + cfg.collisionGrace
end

-- Esquiva perfeita pelo relógio do jogador: o rolamento começou no instante `dodgeT` e o golpe
-- aconteceu em `strikeT` (ambos no relógio dos monstros desenhados, o servidor guarda os dois).
-- Perfeita se strikeT ∈ [dodgeT, dodgeT + perfectWindow], bordas incluídas. Não depende de quando
-- cada pacote chegou ao servidor.
function DodgeRules.resolveHitAt(dodgeT: number?, strikeT: number, cfg: DodgeConfig): HitOutcome
	if dodgeT ~= nil then
		local elapsed = strikeT - dodgeT
		if elapsed >= 0 and elapsed <= cfg.perfectWindow then
			return "PerfectDodge"
		end
	end
	return "Hit"
end

-- Qualquer rolamento recente evita o golpe em `strikeT`? (o golpe é julgado ~RTT depois de
-- acontecer, então mais de um rolamento pode estar na lista)
function DodgeRules.resolveStrike(starts: { number }, strikeT: number, cfg: DodgeConfig): HitOutcome
	for _, dodgeT in starts do
		if DodgeRules.resolveHitAt(dodgeT, strikeT, cfg) == "PerfectDodge" then
			return "PerfectDodge"
		end
	end
	return "Hit"
end

-- Diagnóstico: quanto antes do golpe começou o rolamento mais próximo dele (s; negativo = depois
-- do golpe; nil = nenhum rolamento lembrado). A esquiva perfeita é 0 ≤ valor ≤ perfectWindow.
function DodgeRules.closestElapsed(starts: { number }, strikeT: number): number?
	local best: number? = nil
	for _, dodgeT in starts do
		local elapsed = strikeT - dodgeT
		if best == nil or math.abs(elapsed) < math.abs(best) then
			best = elapsed
		end
	end
	return best
end

-- Guarda o instante (relógio dos monstros) em que um rolamento começou e esquece os anteriores a
-- `keepFrom` (nenhum golpe mais velho que isso ainda será julgado).
function DodgeRules.recordStart(starts: { number }, dodgeT: number, keepFrom: number)
	table.insert(starts, dodgeT)
	for index = #starts, 1, -1 do
		if starts[index] < keepFrom then
			table.remove(starts, index)
		end
	end
end

-- Caixa (centro e tamanho, no espaço do root) que contém as peças do personagem que colidem. Não dá
-- para usar o tamanho do root: num personagem próprio ele pode ser bem menor que o tronco. O centro
-- fica no eixo do root (X e Z zero), então a caixa vale para qualquer direção de rolamento.
function DodgeRules.bodyBox(parts: { { cframe: CFrame, size: Vector3 } }, fallback: Vector3): (Vector3, Vector3)
	if #parts == 0 then
		return Vector3.zero, fallback
	end
	local halfX, halfZ, bottom, top = 0, 0, math.huge, -math.huge
	for _, part in parts do
		local position, half = part.cframe.Position, part.size / 2
		local right, up, look = part.cframe.XVector, part.cframe.YVector, part.cframe.ZVector
		-- Meia extensão da peça girada, em cada eixo do root.
		local extent = right:Abs() * half.X + up:Abs() * half.Y + look:Abs() * half.Z
		halfX = math.max(halfX, math.abs(position.X) + extent.X)
		halfZ = math.max(halfZ, math.abs(position.Z) + extent.Z)
		bottom = math.min(bottom, position.Y - extent.Y)
		top = math.max(top, position.Y + extent.Y)
	end
	return Vector3.new(0, (bottom + top) / 2, 0), Vector3.new(halfX * 2, top - bottom, halfZ * 2)
end

-- Tira da velocidade (plano XZ) a parte que entra numa superfície de normal `normal`; o resto
-- desliza ao longo dela. Chão e rampa (normal para cima) não freiam o rolamento.
function DodgeRules.slide(velocity: Vector3, normal: Vector3, walkableNormalY: number): Vector3
	local flat = Vector3.new(normal.X, 0, normal.Z)
	if normal.Y >= walkableNormalY or flat.Magnitude < MIN_DIRECTION_MAGNITUDE then
		return velocity
	end
	local wall = flat.Unit
	local into = velocity:Dot(wall)
	return if into < 0 then velocity - wall * into else velocity
end

-- Velocidade do rolamento neste passo. `sweep(v)` devolve a normal do obstáculo que o personagem
-- encontraria andando com `v` (nil = livre). Um obstáculo: desliza por ele. Um segundo (canto): para.
function DodgeRules.rollVelocity(
	desired: Vector3,
	sweep: (velocity: Vector3) -> Vector3?,
	walkableNormalY: number
): Vector3
	local normal = sweep(desired)
	if not normal then
		return desired
	end
	local slid = DodgeRules.slide(desired, normal, walkableNormalY)
	if slid == desired then
		return desired -- chão/rampa, ou já saindo do obstáculo
	end
	if slid.Magnitude < MIN_DIRECTION_MAGNITUDE then
		return Vector3.zero
	end
	local second = sweep(slid)
	if second and not DodgeRules.slide(slid, second, walkableNormalY):FuzzyEq(slid, 1e-3) then
		return Vector3.zero
	end
	return slid
end

-- Direção do rolamento no plano XZ: a do movimento; parado, para onde o personagem olha.
function DodgeRules.resolveDirection(moveDirection: Vector3, lookDirection: Vector3): Vector3
	local flatMove = Vector3.new(moveDirection.X, 0, moveDirection.Z)
	if flatMove.Magnitude >= MIN_DIRECTION_MAGNITUDE then
		return flatMove.Unit
	end
	local flatLook = Vector3.new(lookDirection.X, 0, lookDirection.Z)
	if flatLook.Magnitude >= MIN_DIRECTION_MAGNITUDE then
		return flatLook.Unit
	end
	return DEFAULT_DIRECTION
end

return DodgeRules
