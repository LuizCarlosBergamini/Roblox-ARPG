--!strict
-- Configuração do peso dos golpes. Os valores ficam no STUDIO, como Attributes de
-- ReplicatedStorage.Config.ImpactFeel; este módulo só define nomes, faixas e reservas (§16).
-- Tempos em segundos (1 quadro de animação = 1/30 s), tremor em studs.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local ImpactRules = require(ReplicatedStorage.Shared.Domains.Combat.ImpactRules)

export type ImpactConfig = {
	rules: ImpactRules.Config,
	hitstopSpeed: number, -- velocidade do clipe durante a congelada (0 = parado de vez)
	shakeDuration: number,
}

local ImpactConfig = {}

ImpactConfig.SPEC = table.freeze({
	BigHit = { default = 0.3, min = 0, max = 1 },
	FullHit = { default = 0.8, min = 0, max = 1 },
	CritBonus = { default = 0.5, min = 0, max = 1 },
	-- 6 quadros, clipe parado: com 2 a 3 quadros a congelada não se notava com a câmera longe (teste no
	-- Studio). O teto existe porque uma congelada longa parece travamento.
	HitstopMin = { default = 0.2, min = 0, max = 0.2 },
	HitstopMax = { default = 0.2, min = 0, max = 0.2 },
	HitstopSpeed = { default = 0, min = 0, max = 1 },
	Cooldown = { default = 0.35, min = 0, max = 5 },
	ShakeMin = { default = 0.6, min = 0, max = 2 },
	ShakeMax = { default = 1.5, min = 0, max = 2 },
	ShakeDuration = { default = 0.3, min = 0, max = 1 },
	TouchShakeScale = { default = 0.5, min = 0, max = 1 },
} :: Attributes.Spec)

-- Pura: Attributes crus → config válida + problemas encontrados.
function ImpactConfig.fromAttributes(raw: { [string]: any }): (ImpactConfig, { string })
	local values, problems = Attributes.sanitize(raw, ImpactConfig.SPEC)

	-- Um mínimo acima do máximo faria o golpe mais forte pesar menos: troca e avisa.
	local function ordered(lowName: string, highName: string): (number, number)
		local low, high = values[lowName], values[highName]
		if low > high then
			table.insert(problems, `{lowName} ({low}) maior que {highName} ({high}); trocando`)
			return high, low
		end
		return low, high
	end
	local bigHit, fullHit = ordered("BigHit", "FullHit")
	local hitstopMin, hitstopMax = ordered("HitstopMin", "HitstopMax")
	local shakeMin, shakeMax = ordered("ShakeMin", "ShakeMax")

	return {
		rules = {
			bigHit = bigHit,
			fullHit = fullHit,
			critBonus = values.CritBonus,
			hitstopMin = hitstopMin,
			hitstopMax = hitstopMax,
			cooldown = values.Cooldown,
			shakeMin = shakeMin,
			shakeMax = shakeMax,
			touchShakeScale = values.TouchShakeScale,
		},
		hitstopSpeed = values.HitstopSpeed,
		shakeDuration = values.ShakeDuration,
	},
		problems
end

return ImpactConfig
