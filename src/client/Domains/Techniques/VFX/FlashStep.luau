--!strict
-- VFX do Passo Relâmpago: traços pintados (guia de arte, seção 6) no molde
-- Assets.VFX.FlashStep.Strike (§16), tocado pelo PaintedEffect:
--   • rastro de onde o lançador (ou clone) sumiu até onde apareceu;
--   • corte em arco em volta dele, impacto no alvo e anel no chão com o raio da explosão;
--   • enfeites (riscos no chão, segundo corte, partículas) que o celular dispensa.
-- Traços e âncoras do molde estão em STROKES e ANCHORS. A cor vem do elemento do golpe.
-- Golpe de um clone do Eco Fantasma: o clone salta até o alvo que ele acertou e volta à
-- formação depois de `CloneHoldTime` (PhantomEcho.strike).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local ElementPalette = require(ReplicatedStorage.Shared.Domains.Combat.Data.ElementPalette)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local Core = script.Parent.Parent.Parent.Parent.Core
local PaintedEffect = require(Core.PaintedEffect)
local VfxRules = require(Core.VfxRules)
local VfxTemplates = require(Core.VfxTemplates)
local PhantomEcho = require(script.Parent.PhantomEcho)

local FlashStep = {
	SPEC = table.freeze({
		TimeScale = { default = 1, min = 0.25, max = 4 }, -- 2 = efeito duas vezes mais lento
		TrailWidth = { default = 1.5, min = 0.05 }, -- largura do rastro (studs)
		ArcScale = { default = 1, min = 0.1 }, -- tamanho do corte em arco
		MaxActive = { default = 5, min = 1, max = 20 }, -- efeitos ao mesmo tempo na tela
		CloneHoldTime = { default = 0.35, min = 0 }, -- segundos que o clone fica no alvo antes de voltar
	} :: Attributes.Spec),
	STROKES = table.freeze({
		"Trail",
		"TrailFlat",
		"TrailThin1",
		"TrailThin2",
		"Arc",
		"ArcInner",
		"ArcHair",
		"Ring",
		"Cut",
		"Scar",
		"Ray1",
		"Ray2",
		"Ray3",
		"Ray4",
		"Ray5",
		"Ray6",
		"Kick1",
		"Kick2",
		"Kick3",
	}),
	ANCHORS = table.freeze({ "AtStart", "AtLanding", "AtHit" }),
}

local keys = VfxRules.keys

-- { quadro, estágio, opacidade, branco }: clarão branco → cor → rasgado → fiapos → some.
local TRAIL = keys({ { 0, 1, 1, 0.8 }, { 1.5, 2, 1, 0.3 }, { 3, 3, 1 }, { 5.5, 3, 0.5 }, { 7, 0 } })
local ARC = keys({ { 0.5, 1, 1, 0.85 }, { 2.5, 1, 1 }, { 3.5, 2, 1 }, { 5.5, 3, 0.95 }, { 7.5, 3, 0.5 }, { 9, 0 } })
local HAIR = keys({ { 1.5, 3, 1, 0.5 }, { 3.5, 3, 1 }, { 6, 3, 0.5 }, { 7.5, 0 } })
local RING = keys({ { 1, 2, 1, 0.6 }, { 3, 2, 1 }, { 5, 2, 0.6 }, { 7.5, 0 } })
local CUT = keys({ { 3.5, 1, 1, 1 }, { 5.5, 2, 1 }, { 7, 3, 1 }, { 8.5, 0 } })
local SCAR = keys({ { 1.5, 2, 0.9 }, { 9, 3, 0.8 }, { 13, 3, 0.4 }, { 16, 0 } })
local MARK = keys({ { 0, 2, 1, 0.6 }, { 1.5, 2, 1 }, { 3, 3, 1 }, { 5.5, 0 } })

local LAST_FRAME = 24 -- o último traço some no 16; o resto é o tempo das partículas
local HIT_FRAME = 1
local CHEST = Vector3.new(0, 3, 0)
local FLAT = CFrame.Angles(0, 0, math.pi / 2) -- deita um traço no chão

-- Riscos: ângulo (graus), distância inicial, comprimento, largura, atraso (quadros).
local RAYS = {
	{ -12, 2.6, 3.6, 0.55, 0 },
	{ 48, 3.0, 2.4, 0.4, 0.6 },
	{ 118, 2.5, 3.9, 0.6, 0.2 },
	{ 171, 2.9, 2.7, 0.45, 0.8 },
	{ 238, 2.6, 3.4, 0.5, 0.3 },
	{ 301, 3.1, 2.2, 0.4, 0.5 },
}
local KICKS = { { -30, 0.9, 3.0, 0.45, 0 }, { 4, 0.9, 4.8, 0.7, 0 }, { 36, 0.9, 3.2, 0.5, 0 } }
-- Rastros finos: lado, altura, largura relativa, atraso, começo e fim (fração do caminho).
local THIN = { { 1.1, 4.1, 0.4, 0.5, 0.2, 0.93 }, { -1.0, 1.2, 0.47, 0.5, 0.04, 0.7 } }

-- Origem no chão, virada (com -Z) para `target` na horizontal.
local function groundFrame(position: Vector3, groundY: number, target: Vector3, fallback: Vector3): CFrame
	local origin = Vector3.new(position.X, groundY, position.Z)
	local flat = Vector3.new(target.X - position.X, 0, target.Z - position.Z)
	return CFrame.lookAlong(origin, if flat.Magnitude > 0.05 then flat.Unit else fallback)
end

local function marks(effect: PaintedEffect.Effect, prefix: string, rows: { { number } }, base: CFrame, t: number)
	for index, row in rows do
		local q = t - row[5]
		local far = row[2] + 2.2 * VfxRules.easeOut(q, 5, 2.5)
		local cframe = base * CFrame.Angles(0, math.rad(row[1]), 0) * CFrame.new(0, 0.12, far) * FLAT
		PaintedEffect.stroke(
			effect,
			prefix .. index,
			VfxRules.strokeAt(MARK, q),
			cframe,
			Vector3.new(1, row[4], row[3])
		)
	end
end

-- Chamado uma vez na entrada, fora do combate.
function FlashStep.preload()
	local template = VfxTemplates.painted("FlashStep", "Strike")
	if template then
		PaintedEffect.preload(template)
	end
end

function FlashStep.flickerStruck(payload: Remotes.FlickerStruckPayload)
	local folder = VfxTemplates.get("FlashStep")
	if not folder then
		return
	end
	local values = Attributes.read(folder, FlashStep.SPEC)
	if payload.echoIndex then
		PhantomEcho.strike(payload.casterId, payload.echoIndex, payload.to, payload.lookAt, values.CloneHoldTime)
	end
	local template = folder:FindFirstChild("Strike")
	if not template or not template:IsA("Model") then
		return
	end

	local ignore: { Instance } = {}
	local character = VfxTemplates.findCombatantModel(payload.casterId)
	if character then
		table.insert(ignore, character)
	end
	local landingY = VfxTemplates.groundY(payload.to, ignore)
	local startY = VfxTemplates.groundY(payload.from, ignore)
	local start = groundFrame(payload.from, startY, payload.to, Vector3.zAxis)
	local landing = groundFrame(payload.to, landingY, payload.lookAt, start.LookVector)
	local hit = landing.Rotation + Vector3.new(payload.lookAt.X, landingY, payload.lookAt.Z)
	-- As malhas do rastro crescem em +Z: a origem fica no começo, com +Z apontando para a chegada.
	local distance = (landing.Position - start.Position).Magnitude
	local along = if distance > 0.1
		then CFrame.lookAt(start.Position, landing.Position) * CFrame.Angles(0, math.pi, 0)
		else nil
	local radius = Techniques.FlashStep.effect.splashRadius or 5
	local frames = VfxRules.FPS / values.TimeScale

	local function step(effect: PaintedEffect.Effect, elapsed: number)
		local t = elapsed * frames
		if along then
			local width = values.TrailWidth * math.max(0.35, 1 - 0.09 * math.max(0, t - 1))
			local key = VfxRules.strokeAt(TRAIL, t)
			local middle = along * CFrame.new(0, 2.7, 0)
			PaintedEffect.stroke(effect, "Trail", key, middle, Vector3.new(1, width, distance))
			PaintedEffect.stroke(effect, "TrailFlat", key, middle * FLAT, Vector3.new(1, width * 0.75, distance))
			for index, thin in THIN do
				PaintedEffect.stroke(
					effect,
					"TrailThin" .. index,
					VfxRules.strokeAt(TRAIL, t - thin[4]),
					along * CFrame.new(thin[1], thin[2], distance * thin[5]),
					Vector3.new(1, width * thin[3], distance * (thin[6] - thin[5]))
				)
			end
			marks(effect, "Kick", KICKS, start, t)
		end

		local grow = values.ArcScale * (1 + 0.025 * math.max(0, t - 1))
		PaintedEffect.stroke(effect, "Arc", VfxRules.strokeAt(ARC, t), landing, Vector3.new(grow, 1, grow))
		PaintedEffect.stroke(
			effect,
			"ArcInner",
			VfxRules.strokeAt(ARC, t - 1),
			landing * CFrame.new(0, 1.5, 0) * CFrame.Angles(0, math.rad(-14), 0),
			Vector3.new(0.74 * grow, 0.6, 0.74 * grow)
		)
		PaintedEffect.stroke(
			effect,
			"ArcHair",
			VfxRules.strokeAt(HAIR, t),
			landing * CFrame.new(0, 0.3, 0) * CFrame.Angles(0, math.rad(-3 * t), 0),
			Vector3.new(1.2 * grow, 1, 1.2 * grow)
		)

		local ring = 1.5 + (radius - 1.5) * VfxRules.easeOut(t - HIT_FRAME, 5, 3)
		PaintedEffect.stroke(
			effect,
			"Ring",
			VfxRules.strokeAt(RING, t),
			hit + Vector3.new(0, 0.1, 0),
			Vector3.new(ring, 1, ring)
		)
		PaintedEffect.stroke(
			effect,
			"Scar",
			VfxRules.strokeAt(SCAR, t),
			hit * CFrame.Angles(0, math.rad(72), 0) * CFrame.new(0, 0.06, -3.75) * FLAT,
			Vector3.new(1, 1, 7.5)
		)
		marks(effect, "Ray", RAYS, hit, t - HIT_FRAME - 0.5)

		-- Segundo corte, fino, sempre de frente para a câmera e à frente do alvo.
		local cutKey = VfxRules.strokeAt(CUT, t)
		local camera = workspace.CurrentCamera
		if camera then
			local view = camera.CFrame.Rotation
			local centre = hit.Position + CHEST - camera.CFrame.LookVector * 3
			local cut = CFrame.new(centre) * view * CFrame.Angles(0, 0, math.rad(38)) * CFrame.Angles(0, math.pi / 2, 0)
			local thickness = 0.55 * math.max(0.3, 1 - 0.12 * math.max(0, t - 4))
			PaintedEffect.stroke(effect, "Cut", cutKey, cut * CFrame.new(0, 0, -4.25), Vector3.new(1, thickness, 8.5))
		end
	end

	local tint = ElementPalette.main(payload.damageType)
	local effect = PaintedEffect.play(template, tint, LAST_FRAME / frames, values.MaxActive, step)
	PaintedEffect.anchor(effect, "AtStart", start)
	PaintedEffect.anchor(effect, "AtLanding", landing)
	PaintedEffect.anchor(effect, "AtHit", hit)
	PaintedEffect.emit(effect, values.TimeScale)
end

return FlashStep
