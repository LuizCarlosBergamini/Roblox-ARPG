--!strict
-- Regras puras de uma área de combate: luta do chefe, região da arena e formação dos pacotes.
--
-- Máquina de estados (uma por área):
--   Idle ──(chefe pegou um alvo e há jogador vivo na arena)──▶ BossEngaged
--   Idle/BossEngaged ──(chefe morreu)──▶ BossDefeated ──(resetDelay)──▶ Idle (área reinicia)
--   BossEngaged ──(nenhum participante vivo)──▶ Idle (chefe reinicia)
-- Participantes = quem estava vivo na arena no início + quem entra depois. Quem morre ou sai do
-- jogo deixa de ser participante (renasce na entrada e pode voltar como alguém de fora).
-- O portão é de mão única: participantes não saem; os de fora entram e viram participantes.
-- O serviço aplica os efeitos (spawn, teleporte, réplica); aqui só se decide.
local AreaRules = {}

export type AreaPhase = "Idle" | "BossEngaged" | "BossDefeated"

-- Engaged: a luta começou. Joined: participante novo. BossReset: todos os participantes caíram.
-- Victory: o chefe morreu. AreaReset: hora de reiniciar a área (pacotes e chefe).
export type AreaEvent = "Engaged" | "Joined" | "BossReset" | "Victory" | "AreaReset"

export type AreaState = {
	phase: AreaPhase,
	phaseStart: number,
	participants: { [number]: true }, -- UserId → true
}

export type AreaInput = {
	bossEngaged: boolean, -- a IA do chefe tem um alvo
	bossDead: boolean,
	inside: { number }, -- UserIds dos jogadores vivos dentro da arena
}

export type AreaConfig = {
	resetDelay: number,
}

local function setPhase(state: AreaState, phase: AreaPhase, now: number)
	state.phase = phase
	state.phaseStart = now
end

local function setParticipants(state: AreaState, userIds: { number })
	table.clear(state.participants)
	for _, userId in userIds do
		state.participants[userId] = true
	end
end

function AreaRules.newState(now: number): AreaState
	return { phase = "Idle", phaseStart = now, participants = {} }
end

-- Avança a área um passo. Devolve o evento que aconteceu (no máximo um por passo), ou nil.
function AreaRules.step(state: AreaState, input: AreaInput, config: AreaConfig, now: number): AreaEvent?
	if state.phase == "BossDefeated" then
		if now - state.phaseStart >= config.resetDelay then
			setPhase(state, "Idle", now)
			table.clear(state.participants)
			return "AreaReset"
		end
		return nil
	end

	if input.bossDead then
		-- Inclui o chefe morto sem nunca ter pego alvo (Idle).
		if state.phase == "Idle" then
			setParticipants(state, input.inside)
		end
		setPhase(state, "BossDefeated", now)
		return "Victory"
	end

	if state.phase == "Idle" then
		-- A luta só começa com alguém dentro (o alvo do chefe pode ter saído neste passo).
		if input.bossEngaged and #input.inside > 0 then
			setParticipants(state, input.inside)
			setPhase(state, "BossEngaged", now)
			return "Engaged"
		end
		return nil
	end

	-- BossEngaged
	if next(state.participants) == nil then
		setPhase(state, "Idle", now)
		return "BossReset"
	end
	local joined = false
	for _, userId in input.inside do
		if not state.participants[userId] then
			state.participants[userId] = true
			joined = true
		end
	end
	return if joined then "Joined" else nil
end

-- O jogador morreu ou saiu do jogo: deixa de ser participante.
function AreaRules.leave(state: AreaState, userId: number)
	state.participants[userId] = nil
end

function AreaRules.isParticipant(state: AreaState, userId: number): boolean
	return state.participants[userId] == true
end

-- Participantes em ordem (para a réplica).
function AreaRules.participantList(state: AreaState): { number }
	local list = {}
	for userId in state.participants do
		table.insert(list, userId)
	end
	table.sort(list)
	return list
end

-- Participantes vivos fora da arena durante a luta (passaram pelo portão): voltam para dentro.
function AreaRules.escapees(state: AreaState, inside: { number }): { number }
	local list = {}
	if state.phase ~= "BossEngaged" then
		return list
	end
	for userId in state.participants do
		if not table.find(inside, userId) then
			table.insert(list, userId)
		end
	end
	table.sort(list)
	return list
end

-- Portão visto por um cliente: fechado (visual) durante a luta para todos; sólido só para quem é
-- participante (os de fora entram, os de dentro não saem).
-- `sealed`: o portão ainda não abriu (mapa gerado sem pacotes mortos suficientes): fechado para todos.
function AreaRules.gateFor(
	phase: string,
	participants: { number },
	userId: number,
	sealed: boolean?
): (boolean, boolean)
	if sealed then
		return true, true
	end
	local locked = phase == "BossEngaged"
	return locked, locked and table.find(participants, userId) ~= nil
end

-- Quantos pacotes precisam morrer para o portão do chefe abrir.
function AreaRules.packsRequired(total: number, fraction: number): number
	-- A folga absorve o erro de ponto flutuante (10 × 0.7 não pode virar 8).
	return math.clamp(math.ceil(total * fraction - 1e-9), 0, math.max(0, total))
end

-- O portal da arena (volta ao hub) só existe entre a vitória e o reinício da área.
function AreaRules.bossPortalOpen(phase: AreaPhase): boolean
	return phase == "BossDefeated"
end

-- O ponto está dentro da caixa (CFrame + Size) no plano XZ? Bordas contam como dentro; a altura
-- é ignorada (pular não tira ninguém da arena).
function AreaRules.isInsideRegion(regionCFrame: CFrame, regionSize: Vector3, point: Vector3): boolean
	local localPoint = regionCFrame:PointToObjectSpace(point)
	return math.abs(localPoint.X) <= regionSize.X / 2 and math.abs(localPoint.Z) <= regionSize.Z / 2
end

-- Quem pode ferir o chefe (e ser alvo dele): participante da luta ou quem está dentro da arena. De
-- fora dela as técnicas alcançam o chefe, mas ele não deve sair para alcançar ninguém.
function AreaRules.canDamageBoss(
	isParticipant: boolean,
	arenaCFrame: CFrame,
	arenaSize: Vector3,
	position: Vector3
): boolean
	return isParticipant or AreaRules.isInsideRegion(arenaCFrame, arenaSize, position)
end

-- Ponto mais perto de `point` dentro da caixa, a `margin` das bordas (no plano XZ; mantém a
-- altura de `point`). Com margem maior que a caixa, vai para o centro naquele eixo.
function AreaRules.clampInside(regionCFrame: CFrame, regionSize: Vector3, point: Vector3, margin: number): Vector3
	local localPoint = regionCFrame:PointToObjectSpace(point)
	local halfX = math.max(0, regionSize.X / 2 - margin)
	local halfZ = math.max(0, regionSize.Z / 2 - margin)
	local clamped =
		Vector3.new(math.clamp(localPoint.X, -halfX, halfX), localPoint.Y, math.clamp(localPoint.Z, -halfZ, halfZ))
	return regionCFrame:PointToWorldSpace(clamped)
end

-- Posições de `count` corpos em volta de `center`: 1 fica no centro; mais de 1 formam um anel
-- de raio `radius`, igualmente espaçados (determinístico, sem RNG).
function AreaRules.formation(center: Vector3, count: number, radius: number): { Vector3 }
	local positions = {}
	if count <= 0 then
		return positions
	end
	if count == 1 then
		return { center }
	end
	for index = 0, count - 1 do
		local angle = index * 2 * math.pi / count
		table.insert(positions, center + Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius))
	end
	return positions
end

-- Renascimento de pacotes. `alive` = monstros do pacote ainda vivos; `clearedAt` = quando o último
-- morreu (nil enquanto há vivos ou antes do primeiro spawn).
export type PackState = { alive: number, clearedAt: number? }

function AreaRules.newPack(alive: number): PackState
	return { alive = math.max(0, alive), clearedAt = nil }
end

-- Um monstro do pacote morreu em `now`. O último que cai marca o instante de limpeza.
function AreaRules.packKilled(state: PackState, now: number)
	if state.alive <= 0 then
		return
	end
	state.alive -= 1
	if state.alive == 0 then
		state.clearedAt = now
	end
end

-- O pacote foi (re)criado com `alive` monstros: o relógio de renascimento zera.
function AreaRules.packSpawned(state: PackState, alive: number)
	state.alive = math.max(0, alive)
	state.clearedAt = nil
end

-- Algum jogador vivo a até `radius` studs do centro (no plano XZ, borda inclusa)?
function AreaRules.anyoneNear(center: Vector3, positions: { Vector3 }, radius: number): boolean
	for _, position in positions do
		local delta = Vector3.new(position.X - center.X, 0, position.Z - center.Z)
		if delta.Magnitude <= radius then
			return true
		end
	end
	return false
end

-- Hora de renascer? Pacote inteiro morto, o atraso passou (borda inclusa) e ninguém por perto. Quem
-- está perto só ADIA: o renascimento sai no primeiro passo depois que a pessoa se afasta.
function AreaRules.packReady(state: PackState, now: number, delay: number, playerNear: boolean): boolean
	local clearedAt = state.clearedAt
	if state.alive > 0 or clearedAt == nil then
		return false
	end
	return now - clearedAt >= delay and not playerNear
end

-- Ids dos monstros de um pacote, na ordem dos dados (um por monstro).
function AreaRules.packRoster(monsters: { { id: string, count: number } }): { string }
	local roster = {}
	for _, entry in monsters do
		for _ = 1, entry.count do
			table.insert(roster, entry.id)
		end
	end
	return roster
end

return AreaRules
