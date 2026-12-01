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
