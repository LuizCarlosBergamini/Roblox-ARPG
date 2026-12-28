--!strict
-- VFX do Núcleo Espiral, em traços pintados (guia de arte, seção 6; molde Assets.VFX.SpiralCore.Burst, §16):
-- lâminas de energia giram num núcleo à frente do personagem, apertam e estouram em espiral até o raio
-- REAL do golpe. A cor vem do elemento.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local ElementPalette = require(ReplicatedStorage.Shared.Domains.Combat.Data.ElementPalette)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local Core = script.Parent.Parent.Parent.Parent.Core
local PaintedEffect = require(Core.PaintedEffect)
local VfxRules = require(Core.VfxRules)
local VfxTemplates = require(Core.VfxTemplates)

local SpiralCore = {
	SPEC = table.freeze({
		TimeScale = { default = 1, min = 0.25, max = 4 }, -- 2 = duas vezes mais lento
		SpinSpeed = { default = 720, min = 0 }, -- graus por segundo do núcleo
		CoreScale = { default = 0.5, min = 0.05 }, -- tamanho do núcleo
		MaxActive = { default = 6, min = 1, max = 20 },
	} :: Attributes.Spec),
	TEMPLATES = table.freeze({
		Burst = {
			strokes = {
				"Orb",
				"Blade1",
				"Blade2",
				"Blade3",
				"SwirlA",
				"SwirlB",
				"SwirlHair",
				"Ring",
				"Ray1",
				"Ray2",
				"Ray3",
				"Ray4",
				"Ray5",
				"Ray6",
				"Ray7",
				"Ray8",
			},
			anchors = { "AtCore", "AtFloor" },
		},
	} :: { [string]: { strokes: { string }, anchors: { string } } }),
}

local ORB = VfxRules.keys({ { 0, 1, 1, 0.6 }, { 5.5, 0 } })
local BLADE = VfxRules.keys({ { 0, 1, 1, 0.5 }, { 1.5, 2, 1 }, { 3, 1, 1 }, { 4.5, 2, 1 }, { 6, 3, 1 }, { 8, 0 } })
local SWIRL =
	VfxRules.keys({ { 2.5, 1, 1, 0.85 }, { 4, 1, 1 }, { 5.5, 2, 1 }, { 7.5, 3, 0.95 }, { 9.5, 3, 0.5 }, { 11, 0 } })
local HAIR = VfxRules.keys({ { 4, 3, 1, 0.4 }, { 8, 3, 0.6 }, { 10, 0 } })
local RING = VfxRules.keys({ { 2.5, 2, 1, 0.6 }, { 5, 2, 1 }, { 8, 2, 0.6 }, { 11, 0 } })
local RAY = VfxRules.keys({ { 3.5, 2, 1, 0.5 }, { 5, 2, 1 }, { 7, 3, 1 }, { 10, 0 } })

local LAST_FRAME = 26
local BURST_FRAME = 2.5
local ARC_RADIUS = 5.6 -- raio da malha do arco até a borda de fora
local ARC_MIDDLE = 3.4
local RAYS = 8
local FLAT = CFrame.Angles(0, 0, math.pi / 2)

function SpiralCore.preload()
	local template = VfxTemplates.painted("SpiralCore", "Burst")
	if template then
		PaintedEffect.preload(template)
	end
end

function SpiralCore.cast(payload: Remotes.TechniqueCastPayload)
	local folder = VfxTemplates.get("SpiralCore")
	local template = VfxTemplates.painted("SpiralCore", "Burst")
	if not folder or not template then
		return
	end
	local values = Attributes.read(folder, SpiralCore.SPEC)
	local shape = Techniques.SpiralCore.effect
	local center = payload.origin + payload.direction * (shape.offset or 0)
	local radius = (shape.radius or 5) * payload.areaScale
	local ignore: { Instance } = {}
	local character = VfxTemplates.findCombatantModel(payload.casterId)
	if character then
		table.insert(ignore, character)
	end
	local core = CFrame.lookAlong(center, payload.direction)
	local floor =
		CFrame.lookAlong(Vector3.new(center.X, VfxTemplates.groundY(center, ignore), center.Z), payload.direction)
	local frames = VfxRules.FPS / values.TimeScale
	local spinPerFrame = math.rad(values.SpinSpeed) / VfxRules.FPS

	local function step(effect: PaintedEffect.Effect, elapsed: number)
		local t = elapsed * frames
		-- Núcleo: cresce em 2 quadros e some quando estoura.
		local size = values.CoreScale * (0.45 + 0.55 * VfxRules.easeOut(t, 2, 2))
		PaintedEffect.stroke(effect, "Orb", VfxRules.strokeAt(ORB, t), core, Vector3.one * size * 5.5)
		for index = 1, 3 do
			local tilt = CFrame.Angles(math.rad(60 * (index - 1)), 0, math.rad(35 * (index - 2)))
			local blade = core * tilt * CFrame.Angles(0, -t * spinPerFrame - index * 2.1, 0)
			PaintedEffect.stroke(
				effect,
				"Blade" .. index,
				VfxRules.strokeAt(BLADE, t - (index - 1) * 0.4),
				blade * CFrame.new(0, -ARC_MIDDLE * 0.3, 0),
				Vector3.new(size, 0.3, size)
			)
		end
		-- Espiral: dois braços opostos abrem girando até o raio do golpe.
		local open = VfxRules.easeOut(t - BURST_FRAME, 5, 3)
		local reach = (0.3 + 0.7 * open) * radius / ARC_RADIUS
		for index, name in { "SwirlA", "SwirlB" } do
			PaintedEffect.stroke(
				effect,
				name,
				VfxRules.strokeAt(SWIRL, t - (index - 1) * 0.5),
				floor * CFrame.new(0, 0.7, 0) * CFrame.Angles(0, math.pi * index - 1.9 * open - 0.05 * t, 0),
				Vector3.new(reach, 0.45, reach)
			)
		end
		PaintedEffect.stroke(
			effect,
			"SwirlHair",
			VfxRules.strokeAt(HAIR, t),
			floor * CFrame.new(0, 0.3, 0) * CFrame.Angles(0, 1.2 - 2.4 * open, 0),
			Vector3.new(reach * 0.72, 0.5, reach * 0.72)
		)
		local ring = 1 + (radius - 1) * open
		PaintedEffect.stroke(
			effect,
			"Ring",
			VfxRules.strokeAt(RING, t),
			floor * CFrame.new(0, 0.1, 0),
			Vector3.new(ring, 1, ring)
		)
		for index = 1, RAYS do
			local angle = 2 * math.pi * index / RAYS + 0.35 * (index % 2)
			local far = radius * (0.35 + 0.3 * VfxRules.easeOut(t - 3.5, 6, 2))
			local length = radius * (if index % 2 == 0 then 0.4 else 0.28)
			-- Inclinado em relação ao raio: os riscos seguem o giro da espiral.
			local ray = floor * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0.12, far) * CFrame.Angles(0, -0.7, 0) * FLAT
			PaintedEffect.stroke(effect, "Ray" .. index, VfxRules.strokeAt(RAY, t), ray, Vector3.new(1, 0.55, length))
		end
	end

	local tint = ElementPalette.main(payload.damageType)
	local effect = PaintedEffect.play(template, tint, LAST_FRAME / frames, values.MaxActive, step)
	PaintedEffect.anchor(effect, "AtCore", core)
	PaintedEffect.anchor(effect, "AtFloor", floor)
	PaintedEffect.emit(effect, values.TimeScale)
end

return SpiralCore
