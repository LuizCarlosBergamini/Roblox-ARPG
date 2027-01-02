--!strict
-- Regra pura de técnicas carregadas (castType "Charge"): segurar carrega, soltar dispara.
--   • soltar antes de `minTime` cancela sem custo ("TooShort");
--   • o dano vai de `minMultiplier` (em minTime) a `maxMultiplier` (em fullTime), linear;
--   • depois de fullTime a carga fica cheia até soltar.
-- Tempo (`now`) sempre injetado (§9.11).
local TechniqueTypes = require(script.Parent.TechniqueTypes)

export type ReleaseOutcome = "TooShort" | "Fire"

local ChargeRules = {}

-- Fração da barra de carga (0..1) para a UI: 0 ao começar, 1 na carga total.
function ChargeRules.fraction(startedAt: number, now: number, params: TechniqueTypes.ChargeParams): number
	if params.fullTime <= 0 then
		return 1
	end
	return math.clamp((now - startedAt) / params.fullTime, 0, 1)
end

-- Estágio da carga (1, 2, 3...) na fração `fraction`: sobe ao alcançar cada limite de `stages`.
-- Sem estágios, é sempre 1.
function ChargeRules.stage(fraction: number, stages: { number }?): number
	local stage = 1
	if not stages then
		return stage
	end
	for _, threshold in stages do
		if fraction >= threshold then
			stage += 1
		end
	end
	return stage
end

-- Multiplicador de dano para um tempo segurado (antes do mínimo = multiplicador mínimo).
function ChargeRules.multiplier(heldFor: number, params: TechniqueTypes.ChargeParams): number
	local span = params.fullTime - params.minTime
	local progress = if span <= 0 then 1 else math.clamp((heldFor - params.minTime) / span, 0, 1)
	return params.minMultiplier + (params.maxMultiplier - params.minMultiplier) * progress
end

-- Ao soltar: dispara (com o multiplicador) ou cancela por ter soltado cedo demais. `grace` (só no
-- servidor, RewindConfig.ARRIVAL_GRACE): o servidor mede pela chegada do começo e do fim, que varia
-- com a rede; quem soltou no mínimo pelo relógio dele não é recusado. O dano segue o tempo medido.
function ChargeRules.release(
	startedAt: number,
	now: number,
	params: TechniqueTypes.ChargeParams,
	grace: number?
): (ReleaseOutcome, number)
	local heldFor = now - startedAt
	if heldFor + math.max(0, grace or 0) < params.minTime then
		return "TooShort", 0
	end
	return "Fire", ChargeRules.multiplier(heldFor, params)
end

return ChargeRules
