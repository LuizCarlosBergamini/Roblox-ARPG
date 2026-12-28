--!strict
-- Contas puras dos efeitos pintados (traços com estágios: 1 = clarão, 2 = rasgado, 3 = fiapos).
-- Tempo em quadros de 30 fps desde o golpe, como no guia de arte.
local VfxRules = {}

export type Key = { at: number, stage: number, alpha: number, white: number } -- stage 0 = escondido
export type Detail = "Full" | "Reduced"

VfxRules.FPS = 30
-- Qualidade gráfica salva (1–21; 0 = automática) até a qual o efeito perde os enfeites.
VfxRules.LOW_QUALITY = 3

local HIDDEN: Key = table.freeze({ at = 0, stage = 0, alpha = 0, white = 0 })

-- Linhas { quadro, estágio, opacidade?, branco? } → chaves de um traço.
function VfxRules.keys(rows: { { number } }): { Key }
	local list: { Key } = {}
	for index, row in rows do
		list[index] = table.freeze({ at = row[1], stage = row[2], alpha = row[3] or 0, white = row[4] or 0 })
	end
	return table.freeze(list)
end

-- Traço que dura (projétil, feixe, carga): repete `keys` a cada `period` quadros.
function VfxRules.loopAt(keys: { Key }, t: number, period: number): Key
	return VfxRules.strokeAt(keys, if period > 0 and t >= 0 then t % period else t)
end

-- Avanço 0–1 que recomeça a cada `period` quadros; `phase` (0–1) desencontra os traços.
function VfxRules.cycle(t: number, period: number, phase: number): number
	return if period > 0 then (t / period + phase) % 1 else 0
end

-- Faixa que corre ao longo de `direction` (+Z da malha) com a face virada para a câmera.
-- Câmera na própria linha da faixa: usa o alto do mundo.
function VfxRules.stripFacing(origin: Vector3, direction: Vector3, toCamera: Vector3): CFrame
	local along = direction.Unit
	local side = along:Cross(toCamera)
	if side.Magnitude < 1e-3 then
		side = along:Cross(Vector3.yAxis)
	end
	if side.Magnitude < 1e-3 then
		side = along:Cross(Vector3.xAxis)
	end
	local up = side.Unit
	return CFrame.fromMatrix(origin, up:Cross(along), up, along)
end

-- Quadro do traço no instante `t`: a última chave já alcançada (animação em degraus).
function VfxRules.strokeAt(keys: { Key }, t: number): Key
	local current = HIDDEN
	for _, key in keys do
		if t < key.at then
			break
		end
		current = key
	end
	return current
end

-- Instante em que o traço some de vez.
function VfxRules.endsAt(keys: { Key }): number
	return if #keys > 0 then keys[#keys].at else 0
end

-- Estágio a mostrar quando o molde não tem o pedido: o próximo mais gasto, senão o mais
-- gasto que existir. nil = o traço não tem estágio nenhum.
function VfxRules.nearestStage(has: { [number]: any }, wanted: number): number?
	for stage = wanted, 3 do
		if has[stage] then
			return stage
		end
	end
	for stage = wanted - 1, 1, -1 do
		if has[stage] then
			return stage
		end
	end
	return nil
end

-- Avanço 0–1 que sai rápido e freia (quanto maior `power`, mais seco).
function VfxRules.easeOut(t: number, duration: number, power: number): number
	if duration <= 0 then
		return 1
	end
	return 1 - (1 - math.clamp(t / duration, 0, 1)) ^ power
end

-- Celular e qualidade gráfica baixa ficam só com os traços principais.
function VfxRules.detail(isTouch: boolean, savedQuality: number): Detail
	local low = savedQuality > 0 and savedQuality <= VfxRules.LOW_QUALITY
	return if isTouch or low then "Reduced" else "Full"
end

-- Pool cheio: índice do efeito mais antigo, que cede o lugar ao novo. nil = ainda cabe.
function VfxRules.recycleIndex(startedAt: { number }, cap: number): number?
	if #startedAt < math.max(1, cap) then
		return nil
	end
	local oldest = 1
	for index, started in startedAt do
		if started < startedAt[oldest] then
			oldest = index
		end
	end
	return oldest
end

return table.freeze(VfxRules)
