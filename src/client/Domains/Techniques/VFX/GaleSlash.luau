--!strict
-- VFX do Corte Vendaval, em traços pintados (guia de arte, seção 6; moldes em Assets.VFX.GaleSlash, §16):
--   • Swing: o arco da espada em volta de quem lançou;
--   • Blade: a lâmina que voa com a velocidade recebida do servidor, até ProjectileEnded ou o fim do
--     alcance. Com o suporte Espiral vira uma lâmina do anel: gira em torno do lançador (o modelo
--     dele, como este cliente o vê) pela MESMA conta do servidor (ProjectileRules.orbitPosition);
--   • Impact: estrela onde a lâmina parou antes do fim do alcance.
-- A cor vem do elemento do golpe.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local ElementPalette = require(ReplicatedStorage.Shared.Domains.Combat.Data.ElementPalette)
local ProjectileRules = require(ReplicatedStorage.Shared.Domains.Combat.ProjectileRules)
local Core = script.Parent.Parent.Parent.Parent.Core
local PaintedEffect = require(Core.PaintedEffect)
local VfxRules = require(Core.VfxRules)
local VfxTemplates = require(Core.VfxTemplates)

-- Quanto adiante (s) a lâmina olha para se orientar pela tangente da órbita.
local ORBIT_LOOK_AHEAD = 0.05

local GaleSlash = {
	SPEC = table.freeze({
		BladeWidth = { default = 7.5, min = 0.5 }, -- largura da lâmina (studs)
		SwingScale = { default = 0.85, min = 0.1 }, -- tamanho do arco da espada
		ImpactTime = { default = 0.4, min = 0.05 }, -- segundos do impacto, com as faíscas
		MaxBlades = { default = 40, min = 1, max = 80 }, -- lâminas ao mesmo tempo (Multiplicar + clones)
		MaxActive = { default = 8, min = 1, max = 20 }, -- arcos e impactos ao mesmo tempo
	} :: Attributes.Spec),
	-- efeito → traços e âncoras do molde (conferido pelo StudioAssets.spec)
	TEMPLATES = table.freeze({
		Swing = { strokes = { "Arc", "ArcHair" }, anchors = {} },
		Blade = { strokes = { "Crescent", "Hair", "WakeL", "WakeR", "WakeMid" }, anchors = {} },
		Impact = { strokes = { "Cut" }, anchors = { "AtHit" } },
	} :: { [string]: { strokes: { string }, anchors: { string } } }),
}

local SWING = VfxRules.keys({ { 0, 1, 1, 0.8 }, { 2, 1, 1 }, { 3, 2, 1 }, { 4.5, 3, 0.9 }, { 6, 3, 0.4 }, { 7, 0 } })
local SWING_HAIR = VfxRules.keys({ { 1, 3, 1, 0.4 }, { 5, 3, 0.4 }, { 6.5, 0 } })
local SWING_FRAMES = 7
-- Lâmina: clarão ao sair, depois alterna cheia e rasgada enquanto voa.
local FLASH = VfxRules.keys({ { 0, 1, 1, 0.9 }, { 2, 1, 1, 0.3 } })
local FLASH_FRAMES = 3
local FLY = VfxRules.keys({ { 0, 1, 1 }, { 4, 2, 1 } })
local FLY_HAIR = VfxRules.keys({ { 0, 3, 1 }, { 2, 2, 0.8 } })
local WAKE = VfxRules.keys({ { 0, 2, 0.95 }, { 2, 3, 0.9 } })
local CUT = VfxRules.keys({ { 0, 1, 1, 1 }, { 2, 2, 1 }, { 3.5, 3, 1 }, { 5, 0 } })
-- A malha do arco tem 5.2 studs de raio e sobe de 1.7 a 5.1; aqui ela fica quase deitada.
local ARC_WIDTH = 10.4
local ARC_MIDDLE = 3.4
local BLADE_TILT = 0.16

type Live = { effect: PaintedEffect.Effect, run: number, endsAt: number, tint: Color3 }
local live: { [number]: Live } = {}
local endedEarly: { [number]: boolean } = {}

function GaleSlash.preload()
	for name in GaleSlash.TEMPLATES do
		local template = VfxTemplates.painted("GaleSlash", name)
		if template then
			PaintedEffect.preload(template)
		end
	end
end

local function read(): { [string]: any }?
	local folder = VfxTemplates.get("GaleSlash")
	return if folder then Attributes.read(folder, GaleSlash.SPEC) else nil
end

function GaleSlash.cast(payload: Remotes.TechniqueCastPayload)
	local values = read()
	local template = VfxTemplates.painted("GaleSlash", "Swing")
	if not values or not template then
		return
	end
	local base = CFrame.lookAlong(payload.origin - Vector3.new(0, 3, 0), payload.direction)
	PaintedEffect.play(
		template,
		ElementPalette.main(payload.damageType),
		SWING_FRAMES / VfxRules.FPS,
		values.MaxActive,
		function(effect: PaintedEffect.Effect, elapsed: number)
			local t = elapsed * VfxRules.FPS
			local scale = values.SwingScale * (1 + 0.03 * t)
			PaintedEffect.stroke(effect, "Arc", VfxRules.strokeAt(SWING, t), base, Vector3.new(scale, 0.9, scale))
			PaintedEffect.stroke(
				effect,
				"ArcHair",
				VfxRules.strokeAt(SWING_HAIR, t),
				base * CFrame.Angles(0, math.rad(-4 * t), 0),
				Vector3.new(scale * 1.15, 0.9, scale * 1.15)
			)
		end
	)
end

function GaleSlash.projectileFired(payload: Remotes.ProjectileFiredPayload)
	if endedEarly[payload.id] then
		endedEarly[payload.id] = nil
		return
	end
	local values = read()
	local template = VfxTemplates.painted("GaleSlash", "Blade")
	local speed = payload.velocity.Magnitude
	if not values or not template or speed <= 0 then
		return
	end
	local direction = payload.velocity / speed
	local orbit: ProjectileRules.Orbit? = if payload.orbitRadius
			and payload.orbitSpeed
			and payload.orbitDuration
		then { radius = payload.orbitRadius, angularSpeed = payload.orbitSpeed, duration = payload.orbitDuration }
		else nil
	local casterRoot: BasePart? = nil
	if orbit and payload.casterId then
		local model = VfxTemplates.findCombatantModel(payload.casterId)
		local root = model and model:FindFirstChild("HumanoidRootPart")
		casterRoot = if root and root:IsA("BasePart") then root else nil
	end

	local function frameAt(elapsed: number): CFrame
		if orbit then
			local center = if casterRoot and casterRoot.Parent then casterRoot.Position else payload.origin
			local position = ProjectileRules.orbitPosition(center, direction, orbit, elapsed)
			-- Olha para onde a lâmina vai (tangente da órbita).
			local ahead = ProjectileRules.orbitPosition(center, direction, orbit, elapsed + ORBIT_LOOK_AHEAD)
			return CFrame.lookAt(position, ahead)
		end
		local traveled = speed * elapsed
		local position = ProjectileRules.positionAt(payload.origin, direction, traveled)
		return CFrame.lookAt(position, ProjectileRules.positionAt(payload.origin, direction, traveled + 0.5))
	end

	local scale = values.BladeWidth / ARC_WIDTH
	local lifetime = if orbit then orbit.duration else payload.range / speed
	local tint = ElementPalette.main(payload.damageType)
	local id = payload.id
	local effect = PaintedEffect.play(
		template,
		tint,
		lifetime,
		values.MaxBlades,
		function(playing: PaintedEffect.Effect, elapsed: number)
			local t = elapsed * VfxRules.FPS
			local frame = frameAt(elapsed)
			-- Centro da curva um pouco atrás: a borda da frente fica no projétil.
			local back = frame * CFrame.new(0, -ARC_MIDDLE * BLADE_TILT, values.BladeWidth * 0.3)
			local key = if t < FLASH_FRAMES then VfxRules.strokeAt(FLASH, t) else VfxRules.loopAt(FLY, t, 5)
			PaintedEffect.stroke(playing, "Crescent", key, back, Vector3.new(scale, BLADE_TILT, scale * 0.8))
			PaintedEffect.stroke(
				playing,
				"Hair",
				VfxRules.loopAt(FLY_HAIR, t - 1, 4),
				back * CFrame.new(0, 0, 0.9),
				Vector3.new(scale * 1.08, BLADE_TILT, scale * 0.85)
			)
			-- Fiapos de vento saindo das pontas; crescem até o tamanho cheio no começo do voo.
			local grow = VfxRules.easeOut(t, 5, 1)
			local wake = VfxRules.loopAt(WAKE, t, 4)
			local half = values.BladeWidth * 0.42
			local wakes: { [string]: { number } } =
				{ WakeL = { -half, 5.4, 0.9 }, WakeR = { half, 4.6, 0.9 }, WakeMid = { 0.5, 6.4, 0.7 } }
			for name, row in wakes do
				PaintedEffect.stroke(
					playing,
					name,
					wake,
					frame * CFrame.new(row[1], 0, 0.4) * CFrame.Angles(0, 0, math.pi / 2),
					Vector3.new(1, row[3], row[2] * grow)
				)
			end
		end
	)
	live[id] = { effect = effect, run = effect.run, endsAt = os.clock() + lifetime, tint = tint }
	task.delay(lifetime + 1, function()
		live[id] = nil
	end)
end

local function impact(position: Vector3, tint: Color3)
	local values = read()
	local template = VfxTemplates.painted("GaleSlash", "Impact")
	if not values or not template then
		return
	end
	local effect = PaintedEffect.play(
		template,
		tint,
		values.ImpactTime,
		values.MaxActive,
		function(playing: PaintedEffect.Effect, elapsed: number)
			local camera = workspace.CurrentCamera
			if camera then
				-- Corte fino de frente para a câmera, atravessando o ponto do impacto.
				local along = camera.CFrame.RightVector * 0.8 + camera.CFrame.UpVector * 0.6
				local toCamera = -camera.CFrame.LookVector
				PaintedEffect.stroke(
					playing,
					"Cut",
					VfxRules.strokeAt(CUT, elapsed * VfxRules.FPS),
					VfxRules.stripFacing(position + toCamera * 2 - along * 3, along, toCamera),
					Vector3.new(1, 0.6, 6)
				)
			end
		end
	)
	PaintedEffect.anchor(effect, "AtHit", CFrame.new(position))
	PaintedEffect.emit(effect, 1)
end

function GaleSlash.projectileEnded(payload: Remotes.ProjectileEndedPayload)
	local entry = live[payload.id]
	if entry then
		live[payload.id] = nil
		local early = os.clock() < entry.endsAt - 0.03
		PaintedEffect.finish(entry.effect, entry.run)
		if early then
			impact(payload.position, entry.tint)
		end
	else
		-- Eventos não-confiáveis podem chegar fora de ordem.
		endedEarly[payload.id] = true
		task.delay(5, function()
			endedEarly[payload.id] = nil
		end)
	end
end

return GaleSlash
