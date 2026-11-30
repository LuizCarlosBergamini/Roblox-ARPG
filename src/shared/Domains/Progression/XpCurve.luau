--!strict
-- Curva de XP (CLAUDE.md §3: até o nível 100). Parâmetros em Constants.XP_CURVE.
-- O XP guardado é o XP DENTRO do nível atual (zera a cada nível ganho).
local Constants = require(script.Parent.Parent.Parent.Core.Constants)

export type Curve = { base: number, linear: number, quadratic: number }

local XpCurve = {}

local function clampLevel(level: number, maxLevel: number): number
	return math.clamp(math.floor(level), 1, maxLevel)
end

-- XP para ir do nível `level` ao próximo. No nível máximo não há próximo: 0.
function XpCurve.xpToNext(level: number, curve: Curve?, maxLevel: number?): number
	local cap = maxLevel or Constants.MAX_LEVEL
	local current = clampLevel(level, cap)
	if current >= cap then
		return 0
	end
	local c = curve or Constants.XP_CURVE
	local steps = current - 1
	return math.max(1, math.floor(c.base + c.linear * steps + c.quadratic * steps * steps + 0.5))
end

-- Soma XP e sobe quantos níveis couberem. Devolve (nível, XP no nível, níveis ganhos).
-- Quantia ≤ 0 (ou NaN) não muda nada; no nível máximo o XP fica em 0.
function XpCurve.addXp(
	level: number,
	xp: number,
	amount: number,
	curve: Curve?,
	maxLevel: number?
): (number, number, number)
	local cap = maxLevel or Constants.MAX_LEVEL
	local current = clampLevel(level, cap)
	local start = current
	local total = math.max(0, xp)
	if amount == amount and amount > 0 then
		total += amount
	end
	while current < cap do
		local need = XpCurve.xpToNext(current, curve, cap)
		if total < need then
			break
		end
		total -= need
		current += 1
	end
	if current >= cap then
		total = 0
	end
	return current, total, current - start
end

-- Fração do nível atual já feita (0..1), para a barra de XP. Sem próximo nível: cheia.
function XpCurve.fraction(xp: number, xpToNext: number): number
	if xpToNext <= 0 then
		return 1
	end
	return math.clamp(xp / xpToNext, 0, 1)
end

return XpCurve
