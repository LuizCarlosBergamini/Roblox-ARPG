--!strict
-- Peso dos MEUS golpes: congelada curta da animação e tremor da câmera quando o servidor confirma um
-- golpe grande ou crítico (ImpactRules). O CombatFeedbackController chama `landed`.
-- Sai do DamageDealt e não da previsão do acerto: só o servidor sabe o dano e o crítico. Chega junto
-- com o número de dano, uma ida e volta depois do golpe.
-- Os efeitos pintados não congelam: o desenho deles acompanha o acerto de verdade (feixe, projétil), e o
-- mesmo relógio move os efeitos dos outros jogadores.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local ImpactRules = require(ReplicatedStorage.Shared.Domains.Combat.ImpactRules)
local TechniqueAnimator = require(script.Parent.Parent.Techniques.TechniqueAnimator)
local ImpactConfig = require(script.Parent.ImpactConfig)

local ImpactFeel = {}

-- Sem o asset, valem as reservas do SPEC.
local CONFIG_TIMEOUT = 10

type ShakeCamera = (amplitude: number, duration: number) -> ()

local config: ImpactConfig.ImpactConfig = (ImpactConfig.fromAttributes({}))
local shakeCamera: ShakeCamera? = nil
local lastImpactAt: number? = nil

-- Espera a config do Studio (pode parar a thread) e passa a seguir os ajustes ao vivo.
function ImpactFeel.start(shake: ShakeCamera)
	shakeCamera = shake
	local folder = ReplicatedStorage:WaitForChild("Config", CONFIG_TIMEOUT)
	local instance = folder and folder:WaitForChild("ImpactFeel", CONFIG_TIMEOUT)
	if not instance then
		warn("[ImpactFeel] falta ReplicatedStorage.Config.ImpactFeel; usando os valores de reserva")
		return
	end
	local function reload()
		local loaded, problems = ImpactConfig.fromAttributes(instance:GetAttributes())
		for _, problem in problems do
			warn(`[ImpactFeel] {instance:GetFullName()}.{problem}`)
		end
		config = loaded
	end
	reload()
	instance.AttributeChanged:Connect(reload)
end

-- Um golpe meu causou `damage` num alvo de `maxHealth` de vida máxima.
function ImpactFeel.landed(damage: number, maxHealth: number, isCrit: boolean)
	local rules = config.rules
	local now = os.clock()
	if
		ImpactRules.strength(damage, maxHealth, isCrit, rules) == nil
		or not ImpactRules.isReady(lastImpactAt, now, rules.cooldown)
	then
		return -- golpe leve não gasta a espera: o grande logo depois ainda pesa
	end
	lastImpactAt = now

	TechniqueAnimator.hold(ImpactRules.hitstopSeconds(damage, maxHealth, isCrit, rules), config.hitstopSpeed)

	local isTouch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	local scale = ImpactRules.shakeScale(isTouch, GuiService.ReducedMotionEnabled, rules)
	local amplitude = ImpactRules.shakeAmplitude(damage, maxHealth, isCrit, scale, rules)
	if shakeCamera and amplitude > 0 then
		shakeCamera(amplitude, config.shakeDuration)
	end
end

return ImpactFeel
