--!strict
-- Regras puras das animações das técnicas (só visual: o golpe é sempre do servidor).
local TechniqueAnimations = require(script.Parent.Data.TechniqueAnimations)

local AnimationRules = {}

AnimationRules.LEGS_SUFFIX = "_Legs"
-- Abaixo disto (studs/s) o personagem conta como parado.
AnimationRules.STILL_SPEED = 1
-- Acima disto o clipe viraria um borrão; prefere ser cortado pelo próximo lançamento.
AnimationRules.MAX_SPEED = 2.5
-- Quanto antes do fim (s) um clipe passa para o seguinte.
AnimationRules.HAND_OVER = 0.05
-- Onde um clipe de golpe pode congelar (hitstop): da pose do impacto, que em todo clipe chega até o
-- quadro 3 (art/tools/clip.py garante), até a recuperação começar (fração da duração).
AnimationRules.HIT_POSE = 0.1
AnimationRules.RECOVERY = 0.7

export type HoldPhase = "Wait" | "Hold" | "Late"

-- Próxima variante de um golpe repetido: 1, 2, 1, 2... `last` = a última tocada (nil = nenhuma).
function AnimationRules.pickVariant(last: number?, count: number): number
	if count <= 0 then
		return 0
	end
	return (last or 0) % count + 1
end

-- Velocidade para o clipe caber na recarga (velocidade de ataque encurta a recarga). Nunca mais lento
-- que o normal: a pose de impacto tem que chegar na hora.
function AnimationRules.playbackSpeed(length: number, cooldown: number): number
	if length <= 0 or cooldown <= 0 then
		return 1
	end
	return math.clamp(length / cooldown, 1, AnimationRules.MAX_SPEED)
end

-- As pernas do clipe só tocam com o personagem parado no chão; andando, a caminhada fica com os pés.
-- `moveInput` (0–1): já conta como andar no quadro em que o jogador empurra o analógico.
function AnimationRules.legsLayerPlays(flatSpeed: number, moveInput: number, grounded: boolean): boolean
	return grounded and flatSpeed <= AnimationRules.STILL_SPEED and moveInput <= 0.05
end

-- Hora de passar para o clipe seguinte (ChargeStart → ChargeLoop): um pouco antes do fim, para o
-- personagem não voltar à pose parada no meio. Duração 0 = clipe ainda carregando: espera.
function AnimationRules.handsOver(length: number, position: number, playing: boolean): boolean
	return not playing or (length > 0 and position >= length - AnimationRules.HAND_OVER)
end

-- A congelada pedida agora: espera a pose do impacto ("Wait"), começa ("Hold"), ou já não vale, porque
-- parar no meio da volta parece engasgo ("Late"). Duração 0 = clipe ainda carregando: espera.
function AnimationRules.holdPhase(length: number, position: number): HoldPhase
	if length <= 0 or position < AnimationRules.HIT_POSE then
		return "Wait"
	end
	return if position <= length * AnimationRules.RECOVERY then "Hold" else "Late"
end

-- Todos os clipes da técnica, sem as parceiras das pernas (pré-carga e contrato do Studio).
function AnimationRules.clipNames(techniqueId: string): { string }
	local clips = TechniqueAnimations[techniqueId]
	if not clips then
		return {}
	end
	local names = table.clone(clips.cast)
	for _, name in { clips.chargeStart or "", clips.chargeLoop or "", clips.strike or "" } do
		if name ~= "" then
			table.insert(names, name)
		end
	end
	return names
end

return AnimationRules
