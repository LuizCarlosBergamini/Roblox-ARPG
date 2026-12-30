--!strict
-- Peso do golpe na tela de quem o deu: congelada curta da animação (hitstop) e tremor da câmera. Só
-- visual: nenhum dano, movimento ou tempo do servidor depende daqui. Tudo puro, o tempo é injetado.
-- Só golpe grande ou crítico pesa; se todo golpe congelasse, nenhum pareceria forte.
export type Config = {
	bigHit: number, -- fração da vida máxima do alvo a partir da qual o golpe é "grande"
	fullHit: number, -- fração em que o peso chega ao máximo
	critBonus: number, -- peso (0–1) que o crítico soma
	hitstopMin: number, -- segundos, no golpe mais leve que ainda pesa
	hitstopMax: number,
	cooldown: number, -- segundos entre dois impactos (vários alvos no mesmo golpe contam uma vez)
	shakeMin: number, -- studs
	shakeMax: number,
	touchShakeScale: number, -- tremor no celular (tela pequena, perto do rosto)
}

local ImpactRules = {}

-- Voltas por segundo do tremor em cada eixo da tela. Diferentes entre si para não virar um vaivém, e
-- baixas o bastante para um celular a 30 fps ainda desenhar a ida e a volta.
local SHAKE_TURNS_X = 12
local SHAKE_TURNS_Y = 9
-- Com os dois eixos no máximo, o deslocamento ainda fica dentro da amplitude (0,7² + 0,7² < 1).
local SHAKE_AXIS = 0.7

-- Peso do golpe, 0–1; nil = leve demais para sentir.
function ImpactRules.strength(damage: number, maxHealth: number, isCrit: boolean, config: Config): number?
	if not (damage > 0 and maxHealth > 0) then
		return nil
	end
	local fraction = math.min(1, damage / maxHealth)
	if fraction < config.bigHit and not isCrit then
		return nil
	end
	local range = config.fullHit - config.bigHit
	local size = if range > 0
		then math.clamp((fraction - config.bigHit) / range, 0, 1)
		else (if fraction >= config.bigHit then 1 else 0)
	return math.min(1, size + (if isCrit then config.critBonus else 0))
end

-- Quanto a animação de quem golpeou congela (s). 0 = não congela.
function ImpactRules.hitstopSeconds(damage: number, maxHealth: number, isCrit: boolean, config: Config): number
	local strength = ImpactRules.strength(damage, maxHealth, isCrit, config)
	return if strength then config.hitstopMin + (config.hitstopMax - config.hitstopMin) * strength else 0
end

-- Quanto a câmera treme (studs). `scale`: ImpactRules.shakeScale.
function ImpactRules.shakeAmplitude(
	damage: number,
	maxHealth: number,
	isCrit: boolean,
	scale: number,
	config: Config
): number
	local strength = ImpactRules.strength(damage, maxHealth, isCrit, config)
	return if strength then (config.shakeMin + (config.shakeMax - config.shakeMin) * strength) * scale else 0
end

-- Tremor ao soltar uma carga (studs): cresce com o estágio alcançado (ChargeRules.stage). No primeiro
-- estágio não treme: um toque rápido não é um disparo forte.
function ImpactRules.releaseAmplitude(stage: number, stageCount: number, scale: number, config: Config): number
	if stage <= 1 or stageCount <= 1 then
		return 0
	end
	local strength = math.min(1, (stage - 1) / (stageCount - 1))
	return (config.shakeMin + (config.shakeMax - config.shakeMin) * strength) * scale
end

-- Já dá para sentir outro impacto? `lastAt` = instante do último (nil = nenhum).
function ImpactRules.isReady(lastAt: number?, now: number, cooldown: number): boolean
	return lastAt == nil or now - lastAt >= cooldown
end

-- Quem pediu menos movimento no aparelho (acessibilidade) não tem tremor nenhum.
function ImpactRules.shakeScale(isTouch: boolean, reducedMotion: boolean, config: Config): number
	if reducedMotion then
		return 0
	end
	return if isTouch then config.touchShakeScale else 1
end

-- Deslocamento da câmera no plano da tela (x, y), `elapsed` segundos depois do impacto. Cai até
-- exatamente zero em `duration`, então a câmera nunca termina fora do lugar.
function ImpactRules.shakeOffset(amplitude: number, elapsed: number, duration: number): Vector3
	if amplitude <= 0 or elapsed < 0 or elapsed >= duration then
		return Vector3.zero
	end
	local reach = amplitude * SHAKE_AXIS * (1 - elapsed / duration) ^ 2
	local turn = 2 * math.pi * elapsed
	return Vector3.new(reach * math.sin(turn * SHAKE_TURNS_X), reach * math.cos(turn * SHAKE_TURNS_Y), 0)
end

return table.freeze(ImpactRules)
