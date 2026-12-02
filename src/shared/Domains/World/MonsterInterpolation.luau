--!strict
-- Interpolação pura dos snapshots no cliente. O cliente desenha um instante um pouco no passado
-- (tempo do servidor − atraso), sempre entre dois snapshots recebidos, então o movimento fica
-- suave mesmo com snapshots a 10 Hz e alguns pacotes perdidos.
export type Sample = { time: number, position: Vector3, yaw: number }

local MonsterInterpolation = {}

local TAU = 2 * math.pi

-- Acrescenta um snapshot em ordem de tempo. Snapshot repetido ou mais velho que o último
-- (pacote fora de ordem) é descartado. Mantém no máximo `maxSamples`. Devolve se aceitou.
--
-- `holdGap` (opcional): o servidor não reenvia monstro parado, então um silêncio maior que
-- `holdGap` seguido de uma posição nova quer dizer "ficou parado e acabou de andar". Sem nada,
-- a interpolação espalharia o primeiro passo por todo o silêncio (o monstro "desliza" antes de
-- andar). Por isso entra antes uma amostra de "segurar" na posição antiga, `holdGap/2` antes
-- da nova.
function MonsterInterpolation.push(samples: { Sample }, sample: Sample, maxSamples: number, holdGap: number?): boolean
	local last = samples[#samples]
	if last and sample.time <= last.time then
		return false
	end
	if last and holdGap and sample.time - last.time > holdGap and last.position ~= sample.position then
		table.insert(samples, { time = sample.time - holdGap / 2, position = last.position, yaw = last.yaw })
	end
	table.insert(samples, sample)
	while #samples > math.max(1, maxSamples) do
		table.remove(samples, 1)
	end
	return true
end

-- Estado discreto (animação) que mudou no instante `time` do servidor. Vai junto com a posição: o
-- cliente troca a animação quando o relógio dos monstros chega em `time`, não quando o pacote chega
-- (senão o golpe começava ~um buffer antes do aviso desenhado no mesmo relógio).
export type Change<T> = { time: number, value: T }

-- Registra uma mudança. Igual à última ou não mais nova que ela (pacote fora de ordem): ignorada.
-- Mantém no máximo `maxChanges`. Devolve se registrou.
function MonsterInterpolation.pushChange<T>(changes: { Change<T> }, time: number, value: T, maxChanges: number): boolean
	local last = changes[#changes]
	if last and (time <= last.time or last.value == value) then
		return false
	end
	table.insert(changes, { time = time, value = value })
	while #changes > math.max(1, maxChanges) do
		table.remove(changes, 1)
	end
	return true
end

-- Índice da mudança que vale em `renderTime`: a mais nova até ele. Antes da primeira, a primeira
-- (como a posição, nunca "inventa" um estado). Sem mudanças: nil. Devolve o índice (não o valor)
-- para quem chama ler `changes[i].value` com o tipo exato da lista.
function MonsterInterpolation.indexAt<T>(changes: { Change<T> }, renderTime: number): number?
	for index = #changes, 1, -1 do
		if changes[index].time <= renderTime then
			return index
		end
	end
	return if #changes > 0 then 1 else nil
end

-- Menor caminho entre dois ângulos (de 350° para 10° gira 20°, não 340°).
function MonsterInterpolation.lerpAngle(a: number, b: number, alpha: number): number
	local delta = (b - a) % TAU
	if delta > math.pi then
		delta -= TAU
	end
	return a + delta * alpha
end

-- Posição e yaw no instante `renderTime`. Antes do primeiro snapshot: o primeiro; depois do
-- último: o último (sem extrapolar — melhor parar um instante que atravessar uma parede).
-- Sem snapshots: nil.
function MonsterInterpolation.sample(samples: { Sample }, renderTime: number): (Vector3?, number?)
	local count = #samples
	if count == 0 then
		return nil, nil
	end
	local first = samples[1]
	if renderTime <= first.time then
		return first.position, first.yaw
	end
	local last = samples[count]
	if renderTime >= last.time then
		return last.position, last.yaw
	end
	for i = count - 1, 1, -1 do
		local a = samples[i]
		if a.time <= renderTime then
			local b = samples[i + 1]
			local alpha = (renderTime - a.time) / (b.time - a.time)
			return a.position:Lerp(b.position, alpha), MonsterInterpolation.lerpAngle(a.yaw, b.yaw, alpha)
		end
	end
	return first.position, first.yaw
end

return MonsterInterpolation
