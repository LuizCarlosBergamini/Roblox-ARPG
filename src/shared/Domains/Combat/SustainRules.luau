--!strict
-- Regras puras de sustento: regeneração de vida e roubo de vida (tempo `now` injetado).
-- Roubo de vida cura na hora uma fração do dano causado, com teto de LEECH_CAP_PER_SEC × vida
-- máxima por janela de LEECH_WINDOW segundos (a janela começa na primeira cura).
local Constants = require(script.Parent.Parent.Parent.Core.Constants)

export type LeechState = {
	windowStart: number, -- quando a janela atual começou
	healed: number, -- quanto já curou nesta janela
}

local SustainRules = {}

function SustainRules.newLeechState(): LeechState
	return { windowStart = -math.huge, healed = 0 }
end

-- Vida depois de `dt` segundos regenerando `regenPerSec`. Morto (vida ≤ 0) não regenera;
-- nunca passa da vida máxima.
function SustainRules.regen(health: number, maxHealth: number, regenPerSec: number, dt: number): number
	if health <= 0 then
		return health
	end
	local cap = math.max(0, maxHealth)
	if dt <= 0 or regenPerSec <= 0 then
		return math.min(health, cap)
	end
	return math.min(health + regenPerSec * dt, cap)
end

-- Quanto curar por um golpe de `damage` com `leechPct` de roubo, e o estado novo (o antigo
-- não é alterado). A cura respeita o que sobrou do teto da janela.
function SustainRules.leech(
	state: LeechState,
	damage: number,
	leechPct: number,
	maxHealth: number,
	now: number
): (number, LeechState)
	local windowStart, healed = state.windowStart, state.healed
	if now - windowStart >= Constants.LEECH_WINDOW then
		windowStart, healed = now, 0
	end
	local cap = math.max(0, maxHealth) * Constants.LEECH_CAP_PER_SEC
	local wanted = math.max(0, damage) * math.max(0, leechPct)
	local heal = math.clamp(wanted, 0, math.max(0, cap - healed))
	return heal, { windowStart = windowStart, healed = healed + heal }
end

return SustainRules
