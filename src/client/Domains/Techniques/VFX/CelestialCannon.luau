--!strict
-- VFX do Canhão Celeste. Templates em Assets.VFX.CelestialCannon (§16):
--   • ChargeOrb (BasePart): esfera na frente do lançador que cresce enquanto carrega;
--   • Beam (BasePart): faixa do feixe, esticada até o comprimento/largura do disparo,
--     girando junto quando há Espiral, e some no fim.
-- Tamanhos e tempos de apresentação são Attributes da pasta do template.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local BeamRules = require(ReplicatedStorage.Shared.Domains.Combat.BeamRules)
local VfxTemplates = require(script.Parent.Parent.Parent.Parent.Core.VfxTemplates)

local CelestialCannon = {
	SPEC = table.freeze({
		OrbOffset = { default = 2.5, min = 0 }, -- distância do orbe à frente do lançador
		OrbMinScale = { default = 0.4, min = 0 }, -- escala do orbe ao começar a carregar
		OrbMaxScale = { default = 2.5, min = 0 }, -- escala do orbe na carga total
		FadeTime = { default = 0.15, min = 0 }, -- quanto o feixe leva para sumir depois do disparo
		BeamHeight = { default = 1.5, min = 0.1 }, -- espessura vertical da faixa (studs)
	} :: Attributes.Spec),
}

-- casterId → orbe que está carregando
local orbs: { [number]: { part: BasePart, connection: RBXScriptConnection } } = {}

local function templatePart(name: string): (BasePart?, { [string]: any })
	local folder = VfxTemplates.get("CelestialCannon")
	local part = folder and folder:FindFirstChild(name)
	local values = if folder then Attributes.read(folder, CelestialCannon.SPEC) else {}
	if part and part:IsA("BasePart") then
		return part, values
	end
	return nil, values
end

local function stopOrb(casterId: number)
	local orb = orbs[casterId]
	if orb then
		orbs[casterId] = nil
		orb.connection:Disconnect()
		orb.part:Destroy()
	end
end

function CelestialCannon.chargeStarted(payload: Remotes.ChargeStartedPayload)
	stopOrb(payload.casterId)
	local template, values = templatePart("ChargeOrb")
	local model = VfxTemplates.findCombatantModel(payload.casterId)
	local root = model and model:FindFirstChild("HumanoidRootPart")
	if not template or not root or not root:IsA("BasePart") then
		return
	end
	local orb = template:Clone()
	VfxTemplates.prepare(orb)
	local baseSize = template.Size
	orb.Parent = workspace
	local started = os.clock()
	local connection = RunService.RenderStepped:Connect(function()
		if not root.Parent then
			stopOrb(payload.casterId)
			return
		end
		local fraction = if payload.fullTime > 0 then math.clamp((os.clock() - started) / payload.fullTime, 0, 1) else 1
		local scale = values.OrbMinScale + (values.OrbMaxScale - values.OrbMinScale) * fraction
		orb.Size = baseSize * scale
		orb.CFrame = root.CFrame * CFrame.new(0, 0, -values.OrbOffset)
	end)
	orbs[payload.casterId] = { part = orb, connection = connection }
end

function CelestialCannon.chargeEnded(payload: Remotes.ChargeEndedPayload)
	stopOrb(payload.casterId)
end

function CelestialCannon.beamFired(payload: Remotes.BeamFiredPayload)
	local template, values = templatePart("Beam")
	if not template then
		return
	end
	local beam = template:Clone()
	VfxTemplates.prepare(beam)
	beam.Size = Vector3.new(payload.width, values.BeamHeight, payload.length)
	local function place(direction: Vector3)
		local middle = payload.origin + direction * (payload.length / 2)
		beam.CFrame = CFrame.lookAt(middle, middle + direction)
	end
	place(payload.direction)
	beam.Parent = workspace

	local started = os.clock()
	local total = payload.duration + values.FadeTime
	local connection: RBXScriptConnection
	connection = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - started
		if elapsed >= total then
			connection:Disconnect()
			beam:Destroy()
			return
		end
		if payload.sweepDegrees ~= 0 then
			place(BeamRules.sweepDirection(payload.direction, elapsed, payload.duration, payload.sweepDegrees))
		end
	end)
	task.delay(payload.duration, function()
		if beam.Parent then
			TweenService:Create(beam, TweenInfo.new(values.FadeTime), { Transparency = 1 }):Play()
		end
	end)
end

return CelestialCannon
