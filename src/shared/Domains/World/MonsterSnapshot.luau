--!strict
-- Formato binário dos snapshots de monstros (servidor → cliente, UnreliableRemoteEvent) e as
-- regras puras de o que mandar para quem. Compacto porque vai a ~10 Hz para cada jogador.
--
-- Pacote: [f64 tempo do servidor][u8 quantidade] + N × entrada de 19 bytes:
--   [u32 id][f32 x][f32 z][i16 y × 8][u8 yaw][u8 animação][u8 vida][u16 idade em ms]
-- x/z em f32 (mapa de qualquer tamanho); y com 1/8 de stud (±4095 studs de altura);
-- yaw em 256 passos; vida em 255 passos (vida > 0 nunca vira 0).
-- Idade = quanto antes do envio a posição foi calculada (o monstro só anda quando a IA pensa,
-- não no instante do envio). O cliente interpola pelo tempo real do passo, sem trancos.
export type AnimState = "Idle" | "Move" | "Windup" | "Recover"

export type Entry = {
	id: number,
	position: Vector3,
	yaw: number, -- radianos
	anim: AnimState,
	hp: number, -- fração 0..1
	-- Tempo do servidor em que a posição foi calculada. nil = o tempo do pacote (idade 0).
	-- Sempre preenchido no decode.
	time: number?,
}

export type Packet = { time: number, entries: { Entry } }

local ANIM_STATES: { AnimState } = { "Idle" :: AnimState, "Move", "Windup", "Recover" }
local ANIM_INDEX: { [string]: number } = {}
for index, name in ANIM_STATES do
	ANIM_INDEX[name] = index - 1
end

local HEADER_BYTES = 9
local ENTRY_BYTES = 19
local MAX_AGE_MS = 65535
local Y_SCALE = 8
local Y_LIMIT = 32767 / Y_SCALE
local TAU = 2 * math.pi

local MonsterSnapshot = {
	ANIM_STATES = table.freeze(ANIM_STATES),
	HEADER_BYTES = HEADER_BYTES,
	ENTRY_BYTES = ENTRY_BYTES,
	Y_LIMIT = Y_LIMIT,
	MAX_ENTRIES_PER_PACKET = 255,
}

function MonsterSnapshot.quantizeYaw(yaw: number): number
	return math.floor((yaw % TAU) / TAU * 256 + 0.5) % 256
end

function MonsterSnapshot.dequantizeYaw(value: number): number
	local yaw = value / 256 * TAU
	return if yaw > math.pi then yaw - TAU else yaw
end

-- Vida > 0 sempre fica ≥ 1 (um monstro quase morto não aparece com a barra vazia).
function MonsterSnapshot.quantizeHp(fraction: number): number
	if fraction ~= fraction or fraction <= 0 then
		return 0
	end
	return math.clamp(math.floor(fraction * 255 + 0.5), 1, 255)
end

function MonsterSnapshot.dequantizeHp(value: number): number
	return value / 255
end

local function quantizeY(y: number): number
	return math.floor(math.clamp(y, -Y_LIMIT, Y_LIMIT) * Y_SCALE + 0.5)
end

-- Idade (ms) de uma entrada calculada em `entryTime` num pacote enviado em `packetTime`.
-- Tempo no futuro vira 0; mais velho que ~65 s fica no máximo do u16.
function MonsterSnapshot.quantizeAge(packetTime: number, entryTime: number?): number
	if entryTime == nil or entryTime ~= entryTime then
		return 0
	end
	return math.clamp(math.floor((packetTime - entryTime) * 1000 + 0.5), 0, MAX_AGE_MS)
end

-- Quantas entradas cabem num pacote de até `maxBytes`.
function MonsterSnapshot.capacity(maxBytes: number): number
	return math.clamp(math.floor((maxBytes - HEADER_BYTES) / ENTRY_BYTES), 0, MonsterSnapshot.MAX_ENTRIES_PER_PACKET)
end

-- Um pacote com entries[first .. first+count-1].
function MonsterSnapshot.encode(time: number, entries: { Entry }, first: number?, count: number?): buffer
	local from = first or 1
	local n = count or (#entries - from + 1)
	assert(n >= 0 and n <= MonsterSnapshot.MAX_ENTRIES_PER_PACKET, "[MonsterSnapshot] entradas demais num pacote")
	local buf = buffer.create(HEADER_BYTES + n * ENTRY_BYTES)
	buffer.writef64(buf, 0, time)
	buffer.writeu8(buf, 8, n)
	local offset = HEADER_BYTES
	for i = from, from + n - 1 do
		local entry = entries[i]
		buffer.writeu32(buf, offset, entry.id)
		buffer.writef32(buf, offset + 4, entry.position.X)
		buffer.writef32(buf, offset + 8, entry.position.Z)
		buffer.writei16(buf, offset + 12, quantizeY(entry.position.Y))
		buffer.writeu8(buf, offset + 14, MonsterSnapshot.quantizeYaw(entry.yaw))
		buffer.writeu8(buf, offset + 15, ANIM_INDEX[entry.anim] or 0)
		buffer.writeu8(buf, offset + 16, MonsterSnapshot.quantizeHp(entry.hp))
		buffer.writeu16(buf, offset + 17, MonsterSnapshot.quantizeAge(time, entry.time))
		offset += ENTRY_BYTES
	end
	return buf
end

-- Divide as entradas em pacotes de até `maxBytes` (todos com o mesmo tempo).
function MonsterSnapshot.encodeAll(time: number, entries: { Entry }, maxBytes: number): { buffer }
	local per = MonsterSnapshot.capacity(maxBytes)
	assert(per > 0, "[MonsterSnapshot] maxBytes pequeno demais para uma entrada")
	local packets = {}
	local first = 1
	while first <= #entries do
		local count = math.min(per, #entries - first + 1)
		table.insert(packets, MonsterSnapshot.encode(time, entries, first, count))
		first += count
	end
	return packets
end

-- Pacote só com o tempo (nenhuma entrada): mandado quando nenhum monstro mexeu. O relógio do
-- cliente (SnapshotClock) mede latência e jitter pela chegada dos pacotes; sem essa batida, com
-- monstros parados ele recebia ~1 pacote por segundo e levava dezenas de segundos para esquecer
-- a bagunça da entrada no jogo (buffer preso no máximo).
function MonsterSnapshot.heartbeat(time: number): buffer
	return MonsterSnapshot.encode(time, {}, 1, 0)
end

-- Lê um pacote. Pacote malformado (tamanho errado) devolve nil em vez de quebrar o cliente.
function MonsterSnapshot.decode(buf: buffer): Packet?
	local length = buffer.len(buf)
	if length < HEADER_BYTES then
		return nil
	end
	local n = buffer.readu8(buf, 8)
	if length ~= HEADER_BYTES + n * ENTRY_BYTES then
		return nil
	end
	local time = buffer.readf64(buf, 0)
	local entries = table.create(n)
	local offset = HEADER_BYTES
	for i = 1, n do
		entries[i] = {
			id = buffer.readu32(buf, offset),
			position = Vector3.new(
				buffer.readf32(buf, offset + 4),
				buffer.readi16(buf, offset + 12) / Y_SCALE,
				buffer.readf32(buf, offset + 8)
			),
			yaw = MonsterSnapshot.dequantizeYaw(buffer.readu8(buf, offset + 14)),
			anim = (ANIM_STATES[buffer.readu8(buf, offset + 15) + 1] or "Idle") :: AnimState,
			hp = MonsterSnapshot.dequantizeHp(buffer.readu8(buf, offset + 16)),
			time = time - buffer.readu16(buf, offset + 17) / 1000,
		}
		offset += ENTRY_BYTES
	end
	return { time = time, entries = entries }
end

-- Vale mandar esta entrada de novo para um jogador? Sim se nunca mandou, se algo visível mudou
-- (animação, vida/yaw no nível quantizado, posição além de `epsilon`) ou se já passou
-- `keyframe` segundos desde o último envio (cobre pacotes perdidos de monstros parados).
function MonsterSnapshot.shouldSend(
	last: Entry?,
	lastSentAt: number,
	current: Entry,
	now: number,
	keyframe: number,
	epsilon: number
): boolean
	if last == nil or now - lastSentAt >= keyframe then
		return true
	end
	if last.anim ~= current.anim then
		return true
	end
	if MonsterSnapshot.quantizeHp(last.hp) ~= MonsterSnapshot.quantizeHp(current.hp) then
		return true
	end
	if MonsterSnapshot.quantizeYaw(last.yaw) ~= MonsterSnapshot.quantizeYaw(current.yaw) then
		return true
	end
	return (last.position - current.position).Magnitude > epsilon
end

-- Quem entrou e quem saiu do conjunto de interesse de um jogador (listas ordenadas).
function MonsterSnapshot.diffInterest(known: { [number]: any }, visible: { number }): ({ number }, { number })
	local visibleSet: { [number]: boolean } = {}
	local added: { number } = {}
	for _, id in visible do
		visibleSet[id] = true
		if known[id] == nil then
			table.insert(added, id)
		end
	end
	local removed: { number } = {}
	for id in known do
		if not visibleSet[id] then
			table.insert(removed, id)
		end
	end
	table.sort(added)
	table.sort(removed)
	return added, removed
end

-- Estado de animação a partir da fase da IA e de quanto andou (para o cliente escolher a
-- animação sem conhecer a IA).
function MonsterSnapshot.animFor(phase: string, flatSpeed: number, minWalkSpeed: number): AnimState
	if phase == "Windup" then
		return "Windup"
	elseif phase == "Recover" then
		return "Recover"
	end
	return if flatSpeed >= minWalkSpeed then "Move" else "Idle"
end

return MonsterSnapshot
