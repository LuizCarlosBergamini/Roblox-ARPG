--!strict
-- VFX do Passo Relâmpago. Templates em Assets.VFX.FlashStep (§16):
--   • Streak (BasePart): rastro esticado de onde o lançador (ou clone) sumiu até onde apareceu;
--   • Burst (BasePart): explosão no ponto de chegada, crescendo até o raio da área.
-- Duração e crescimento são Attributes da pasta do template.
-- Golpe de um clone do Eco Fantasma: o clone salta até o alvo que ele acertou e volta à
-- formação depois de `CloneHoldTime` (PhantomEcho.strike).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local VfxTemplates = require(script.Parent.Parent.Parent.Parent.Core.VfxTemplates)
local PhantomEcho = require(script.Parent.PhantomEcho)

local FlashStep = {
	SPEC = table.freeze({
		Lifetime = { default = 0.3, min = 0.05 }, -- quanto o rastro e a explosão duram
		StreakWidth = { default = 0.8, min = 0.05 }, -- largura do rastro (studs)
		CloneHoldTime = { default = 0.35, min = 0 }, -- segundos que o clone fica no alvo antes de voltar
	} :: Attributes.Spec),
}

local function fadeAndDestroy(part: BasePart, info: TweenInfo, goal: { [string]: any })
	local tween = TweenService:Create(part, info, goal)
	tween.Completed:Connect(function()
		part:Destroy()
	end)
	tween:Play()
end

function FlashStep.flickerStruck(payload: Remotes.FlickerStruckPayload)
	local folder = VfxTemplates.get("FlashStep")
	if not folder then
		return
	end
	local values = Attributes.read(folder, FlashStep.SPEC)
	local info = TweenInfo.new(values.Lifetime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	if payload.echoIndex then
		PhantomEcho.strike(payload.casterId, payload.echoIndex, payload.to, payload.lookAt, values.CloneHoldTime)
	end

	local streakTemplate = folder:FindFirstChild("Streak")
	local delta = payload.to - payload.from
	if streakTemplate and streakTemplate:IsA("BasePart") and delta.Magnitude > 0.1 then
		local streak = streakTemplate:Clone()
		VfxTemplates.prepare(streak)
		local middle = payload.from + delta / 2
		streak.Size = Vector3.new(values.StreakWidth, values.StreakWidth, delta.Magnitude)
		streak.CFrame = CFrame.lookAt(middle, payload.to)
		streak.Parent = workspace
		fadeAndDestroy(streak, info, { Transparency = 1, Size = Vector3.new(0, 0, delta.Magnitude) })
	end

	local burstTemplate = folder:FindFirstChild("Burst")
	if burstTemplate and burstTemplate:IsA("BasePart") then
		local burst = burstTemplate:Clone()
		VfxTemplates.prepare(burst)
		local diameter = (Techniques.FlashStep.effect.splashRadius or 5) * 2
		burst.Size = burstTemplate.Size * 0.2
		burst.CFrame = CFrame.new(payload.to)
		burst.Parent = workspace
		fadeAndDestroy(burst, info, { Transparency = 1, Size = Vector3.new(diameter, diameter, diameter) })
	end
end

return FlashStep
