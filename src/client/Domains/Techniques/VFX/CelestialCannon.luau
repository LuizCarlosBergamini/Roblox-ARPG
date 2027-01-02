--!strict
-- VFX da Onda Celeste, em traços pintados (guia de arte, seção 6; moldes em Assets.VFX.CelestialCannon, §16):
--   • Charge: esfera à frente do lançador que cresce enquanto carrega, com lâminas girando em volta e
--     riscos que correm para dentro. Cada estágio (charge.stages) dá um tranco e fica mais intenso;
--     carga cheia solta uma estrela e acelera tudo;
--   • Shot: o feixe, no comprimento do disparo e na largura do golpe a cada quadro, girando junto quando há Espiral,
--     com anéis de choque na saída e estrela na ponta.
-- A cor vem do elemento. Tamanhos e tempos de apresentação são Attributes da pasta do molde.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local BeamRules = require(ReplicatedStorage.Shared.Domains.Combat.BeamRules)
local ChargeRules = require(ReplicatedStorage.Shared.Domains.Techniques.ChargeRules)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local ElementPalette = require(ReplicatedStorage.Shared.Domains.Combat.Data.ElementPalette)
local Core = script.Parent.Parent.Parent.Parent.Core
local PaintedEffect = require(Core.PaintedEffect)
local VfxRules = require(Core.VfxRules)
local VfxTemplates = require(Core.VfxTemplates)

local CelestialCannon = {
	SPEC = table.freeze({
		OrbOffset = { default = 2.5, min = 0 }, -- distância do orbe à frente do lançador
		OrbMinScale = { default = 0.4, min = 0 }, -- diâmetro do orbe ao começar a carregar (studs)
		OrbMaxScale = { default = 2.5, min = 0 }, -- diâmetro do orbe na carga total
		FadeTime = { default = 0.15, min = 0 }, -- quanto o feixe leva para rasgar depois do disparo
		BeamSwell = { default = 1.7, min = 0.5 }, -- a pincelada afina nas pontas: largura do meio ÷ largura do golpe
		MaxActive = { default = 12, min = 1, max = 30 }, -- feixes ao mesmo tempo (Multiplicar + clones)
	} :: Attributes.Spec),
	TEMPLATES = table.freeze({
		Charge = {
			strokes = { "Orb", "Shell1", "Shell2", "Ring", "In1", "In2", "In3", "In4", "In5", "In6" },
			anchors = { "AtOrb", "AtFull" },
		},
		Shot = {
			strokes = { "Beam", "BeamHeart", "Floor", "Coil1", "Coil2", "Shock1", "Shock2", "Line1", "Line2" },
			anchors = { "AtMuzzle", "AtEnd" },
		},
	} :: { [string]: { strokes: { string }, anchors: { string } } }),
}

local ORB = VfxRules.keys({ { 0, 1, 1, 0 }, { 2, 1, 1, 0.25 } })
local SHELL = VfxRules.keys({ { 0, 1, 1, 0.1 }, { 2, 2, 1 } })
local FLOOR_RING = VfxRules.keys({ { 0, 2, 0.9 } })
local BEAM_START = VfxRules.keys({ { 0, 1, 1, 0.95 }, { 2, 1, 1, 0.3 } })
local BEAM_LOOP = VfxRules.keys({ { 0, 1, 1 }, { 2, 2, 1, 0.15 } })
local BEAM_END = VfxRules.keys({ { 0, 3, 1 }, { 2, 3, 0.6 }, { 4, 0 } })
local COIL = VfxRules.keys({ { 0, 2, 1 }, { 2, 3, 1 } })
local SHOCK = VfxRules.keys({ { 0, 2, 1, 0.7 }, { 2, 2, 1 }, { 5, 2, 0.6 }, { 7, 0 } })

-- Ao subir de estágio: as lâminas clareiam e a carga dá um tranco em degraus de 2 quadros.
local SHELL_POP = VfxRules.keys({ { 0, 1, 1, 0.9 }, { 2, 1, 1, 0.4 } })
local POP = { 1.4, 1.2, 1.08 }
local POP_STEP = 2
-- Quanto cada estágio acima do primeiro acrescenta, para continuar visível depois do tranco.
local STAGE_SPIN = 6 -- graus por quadro
local STAGE_SHELL = 0.15 -- tamanho das lâminas
local STAGE_LINE = 0.35 -- espessura dos riscos

local START_FRAMES = 3
local PARTICLE_TIME = 0.45 -- segundos a mais para as partículas terminarem
local CHARGE_LIMIT = 30 -- segundos: rede de segurança se o ChargeEnded se perder
local ARC_WIDTH = 10.4
local ARC_MIDDLE = 3.4
local INWARD = 6
local MOTE_EVERY = 0.16 -- segundos entre as faíscas da carga
local FLAT = CFrame.Angles(0, 0, math.pi / 2)

-- casterId → efeito da carga em andamento
local charges: { [number]: { effect: PaintedEffect.Effect, run: number } } = {}

function CelestialCannon.preload()
	for name in CelestialCannon.TEMPLATES do
		local template = VfxTemplates.painted("CelestialCannon", name)
		if template then
			PaintedEffect.preload(template)
		end
	end
end

local function read(): { [string]: any }?
	local folder = VfxTemplates.get("CelestialCannon")
	return if folder then Attributes.read(folder, CelestialCannon.SPEC) else nil
end

local function stopCharge(casterId: number)
	local charge = charges[casterId]
	if charge then
		charges[casterId] = nil
		PaintedEffect.finish(charge.effect, charge.run)
	end
end

function CelestialCannon.chargeStarted(payload: Remotes.ChargeStartedPayload)
	stopCharge(payload.casterId)
	local values = read()
	local template = VfxTemplates.painted("CelestialCannon", "Charge")
	local model = VfxTemplates.findCombatantModel(payload.casterId)
	local found = model and model:FindFirstChild("HumanoidRootPart")
	if not values or not template or not model or not found or not found:IsA("BasePart") then
		return
	end
	local root: BasePart = found
	local floorBelowRoot = root.Position.Y - VfxTemplates.groundY(root.Position, { model :: Instance })
	local nextMote = 0
	local wasFull = false
	local def = Techniques[payload.techniqueId]
	local stages: { number } = def and def.charge and def.charge.stages or {}
	local lastStage = 1

	local function step(effect: PaintedEffect.Effect, elapsed: number)
		if not root.Parent then
			stopCharge(payload.casterId)
			return
		end
		local t = elapsed * VfxRules.FPS
		local fraction = if payload.fullTime > 0 then math.clamp(elapsed / payload.fullTime, 0, 1) else 1
		local size = values.OrbMinScale + (values.OrbMaxScale - values.OrbMinScale) * fraction
		-- Pulsa em degraus de 2 quadros, mais forte com a carga cheia.
		size *= 1 + (if fraction >= 1 then 0.12 else 0.05) * (math.floor(t / 2) % 2)
		local chargeStage = ChargeRules.stage(fraction, stages)
		local above = chargeStage - 1
		local sinceStage = if above > 0 then t - stages[above] * payload.fullTime * VfxRules.FPS else math.huge
		local pop = POP[math.floor(sinceStage / POP_STEP) + 1] or 1
		size *= pop
		local orb = root.CFrame * CFrame.new(0, 0.5, -values.OrbOffset)
		PaintedEffect.stroke(effect, "Orb", VfxRules.loopAt(ORB, t, 4), orb, Vector3.one * size)

		local spin = t * math.rad(14 + 16 * fraction + STAGE_SPIN * above)
		local shell = (size + 0.9) / ARC_WIDTH * 1.35 * (1 + STAGE_SHELL * above)
		for index, name in { "Shell1", "Shell2" } do
			local tilt =
				CFrame.Angles(math.rad(if index == 1 then 20 else -65), 0, math.rad(if index == 1 then 25 else 10))
			PaintedEffect.stroke(
				effect,
				name,
				if pop > 1 then VfxRules.strokeAt(SHELL_POP, sinceStage) else VfxRules.loopAt(SHELL, t + index, 4),
				orb
					* tilt
					* CFrame.Angles(0, -spin * (if index == 1 then 1 else -1), 0)
					* CFrame.new(0, -ARC_MIDDLE * 0.12, 0),
				Vector3.new(shell, 0.12, shell)
			)
		end
		local floor = CFrame.new(root.Position - Vector3.new(0, floorBelowRoot - 0.1, 0))
		local ring = (1.6 + 1.8 * fraction) * pop
		PaintedEffect.stroke(effect, "Ring", VfxRules.strokeAt(FLOOR_RING, t), floor, Vector3.new(ring, 1, ring))

		-- Riscos para dentro: nascem longe e correm até o orbe, cada um no seu tempo.
		local camera = workspace.CurrentCamera
		local toCamera = if camera then -camera.CFrame.LookVector else Vector3.yAxis
		for index = 1, INWARD do
			local progress = VfxRules.cycle(t, 12 - 5 * fraction, index / INWARD)
			local angle = 2 * math.pi * index / INWARD + 0.6 * math.floor(t / 12)
			local out = Vector3.new(math.cos(angle), 0.55 * math.sin(angle * 2 + 1), math.sin(angle)).Unit
			local near = size * 0.5 + (1 - progress) * (2.6 + 1.6 * fraction)
			local stage = if progress < 0.12 then 0 elseif progress < 0.6 then 2 else 3
			local key: VfxRules.Key = { at = 0, stage = stage, alpha = 0.95, white = 0.25 }
			PaintedEffect.stroke(
				effect,
				"In" .. index,
				key,
				VfxRules.stripFacing(orb.Position + out * near, out, toCamera),
				Vector3.new(1, 0.32 * (1 + STAGE_LINE * above), 1.1 + 1.2 * (1 - progress))
			)
		end

		PaintedEffect.anchor(effect, "AtOrb", orb)
		PaintedEffect.anchor(effect, "AtFull", orb)
		if chargeStage > lastStage then
			lastStage = chargeStage
			nextMote = elapsed -- o tranco solta faíscas já
		end
		if elapsed >= nextMote then
			nextMote = elapsed + MOTE_EVERY
			PaintedEffect.emit(effect, 1, "AtOrb")
		end
		if fraction >= 1 and not wasFull then
			wasFull = true
			PaintedEffect.emit(effect, 1, "AtFull")
		end
	end

	local tint = ElementPalette.main(payload.damageType)
	local effect = PaintedEffect.play(template, tint, CHARGE_LIMIT, values.MaxActive, step)
	charges[payload.casterId] = { effect = effect, run = effect.run }
end

function CelestialCannon.chargeEnded(payload: Remotes.ChargeEndedPayload)
	stopCharge(payload.casterId)
end

function CelestialCannon.beamFired(payload: Remotes.BeamFiredPayload)
	local values = read()
	local template = VfxTemplates.painted("CelestialCannon", "Shot")
	if not values or not template then
		return
	end
	local origin = payload.origin + Vector3.new(0, 0.5, 0)
	local floorY = VfxTemplates.groundY(
		payload.origin,
		(function(): { Instance }
			local model = VfxTemplates.findCombatantModel(payload.casterId)
			return if model then { model } else {}
		end)()
	)
	local fireFrames = payload.duration * VfxRules.FPS
	local fadeRate = 4 / math.max(0.01, values.FadeTime * VfxRules.FPS) -- BEAM_END cabe no FadeTime
	local ended = false

	local function step(effect: PaintedEffect.Effect, elapsed: number)
		local t = elapsed * VfxRules.FPS
		local direction = payload.direction
		if payload.sweepDegrees ~= 0 then
			local inside = math.min(elapsed, payload.duration)
			direction = BeamRules.sweepDirection(payload.direction, inside, payload.duration, payload.sweepDegrees)
		end
		local fading = t >= fireFrames
		local key = if fading
			then VfxRules.strokeAt(BEAM_END, (t - fireFrames) * fadeRate)
			elseif t < START_FRAMES then VfxRules.strokeAt(BEAM_START, t)
			else VfxRules.loopAt(BEAM_LOOP, t, 4)
		-- Começa um pouco atrás e passa um pouco da ponta: a pincelada é fina nas extremidades.
		local shoot = VfxRules.easeOut(t, 2, 2)
		local length = math.max(1, payload.length * (0.45 + 0.55 * shoot))
		local tail = math.min(3, length * 0.15)
		local start = origin + direction * (1.5 - tail)
		local camera = workspace.CurrentCamera
		local toCamera = if camera then -camera.CFrame.LookVector else Vector3.yAxis
		-- A largura do golpe neste instante, pela mesma conta do servidor.
		local hitWidth = BeamRules.widthAt(payload.width, payload.widthEnd, elapsed, payload.duration)
		local width = hitWidth * values.BeamSwell * (1 + 0.08 * (math.floor(t / 2) % 2))
		local strip = VfxRules.stripFacing(start, direction, toCamera)
		PaintedEffect.stroke(effect, "Beam", key, strip, Vector3.new(1, width, length + tail * 2))
		PaintedEffect.stroke(
			effect,
			"BeamHeart",
			key,
			strip + toCamera * 0.3,
			Vector3.new(1, width * 0.5, length + tail)
		)
		-- Marca no chão com a largura do golpe.
		local along = CFrame.lookAlong(Vector3.new(origin.X, floorY + 0.1, origin.Z), -direction)
		PaintedEffect.stroke(
			effect,
			"Floor",
			if fading then key else VfxRules.loopAt(COIL, t, 4),
			along * FLAT,
			Vector3.new(1, hitWidth * 1.15, length)
		)
		-- Fitas que serpenteiam ao longo do feixe.
		for index, name in { "Coil1", "Coil2" } do
			local side = if index == 1 then 1 else -1
			local run = VfxRules.cycle(t, 7, index * 0.5)
			local swing = side * math.sin(t * 0.9 + index) * hitWidth * 0.55
			PaintedEffect.stroke(
				effect,
				name,
				if fading then key else VfxRules.loopAt(COIL, t + index, 4),
				strip * CFrame.new(-0.4, swing, length * run * 0.6) * CFrame.Angles(side * 0.05, 0, 0),
				Vector3.new(1, 0.9, length * 0.4)
			)
		end
		for index, name in { "Line1", "Line2" } do
			local side = if index == 1 then 1 else -1
			PaintedEffect.stroke(
				effect,
				name,
				if fading then key else VfxRules.loopAt(COIL, t, 4),
				strip * CFrame.new(-0.2, side * hitWidth * 0.95, length * (0.1 + 0.25 * index)),
				Vector3.new(1, 0.4, length * 0.35)
			)
		end
		-- Anéis de choque em pé, atravessados pelo feixe.
		local across = CFrame.lookAlong(origin, direction) * CFrame.Angles(math.pi / 2, 0, 0)
		for index, name in { "Shock1", "Shock2" } do
			local q = t - (index - 1) * 2.5
			local size = hitWidth * (0.5 + (if index == 1 then 0.95 else 0.6) * VfxRules.easeOut(q, 5, 3))
			PaintedEffect.stroke(
				effect,
				name,
				VfxRules.strokeAt(SHOCK, q),
				across + direction * (2 + (index - 1) * 5),
				Vector3.new(size, 1, size)
			)
		end
		PaintedEffect.anchor(effect, "AtEnd", CFrame.new(origin + direction * payload.length))
		if t >= 2 and not ended then
			ended = true
			PaintedEffect.emit(effect, 1, "AtEnd")
		end
	end

	local tint = ElementPalette.main(payload.damageType)
	local total = payload.duration + math.max(values.FadeTime, PARTICLE_TIME)
	local effect = PaintedEffect.play(template, tint, total, values.MaxActive, step)
	PaintedEffect.anchor(effect, "AtMuzzle", CFrame.lookAlong(origin + payload.direction * 2, payload.direction))
	PaintedEffect.emit(effect, 1, "AtMuzzle")
end

return CelestialCannon
