--!strict
-- VFX do Eco Fantasma: cada clone é uma cópia do avatar do lançador com o visual de
-- fantasma do template Assets.VFX.PhantomEcho (§16):
--   • Ghost (Highlight): contorno/brilho aplicado em cada clone;
--   • Attributes da pasta: transparência das peças e suavização do movimento.
-- As posições vêm de EchoRules (as MESMAS do servidor), então nada além de "apareceu" e
-- "sumiu" passa pela rede. Clonar o avatar é cópia do que já existe, não visual montado
-- em código (§16).
-- Os clones imitam o lançador: tocam as mesmas animações (andar, correr, golpear...) no
-- mesmo tempo, em vez de deslizarem parados atrás dele.
-- Traços pintados (guia de arte, seção 6): `Clap`, a onda de quem invoca, e `Puff`, a fumaça que
-- cobre cada clone quando ele aparece e quando some.
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local ElementPalette = require(ReplicatedStorage.Shared.Domains.Combat.Data.ElementPalette)
local EchoRules = require(ReplicatedStorage.Shared.Domains.Techniques.EchoRules)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local Core = script.Parent.Parent.Parent.Parent.Core
local PaintedEffect = require(Core.PaintedEffect)
local VfxRules = require(Core.VfxRules)
local VfxTemplates = require(Core.VfxTemplates)

local PhantomEcho = {
	-- Grupo de colisão criado no Studio (Collision Groups) que não colide com nenhum outro:
	-- o clone é um espectro e atravessa o lançador, os inimigos e os outros jogadores.
	COLLISION_GROUP = "Spectre",
	SPEC = table.freeze({
		PartTransparency = { default = 0.55, min = 0, max = 1 }, -- transparência das peças do clone
		FollowSharpness = { default = 12, min = 0.1 }, -- quão rápido o clone alcança a posição
		MaxPuffs = { default = 10, min = 1, max = 30 }, -- nuvens de fumaça ao mesmo tempo
	} :: Attributes.Spec),
	-- efeito → traços e âncoras do molde (conferido pelo StudioAssets.spec)
	TEMPLATES = table.freeze({
		Clap = { strokes = { "Ring", "Wave", "ArcA", "ArcB" }, anchors = { "AtHands" } },
		Puff = { strokes = { "Ring", "Swirl", "Wisp1", "Wisp2", "Wisp3" }, anchors = { "AtClone" } },
	} :: { [string]: { strokes: { string }, anchors: { string } } }),
}

-- Diferença de tempo (s) entre a animação do lançador e a do clone a partir da qual o clone
-- é ressincronizado. Detalhe técnico da cópia, não ajuste visual.
local RESYNC_TOLERANCE = 0.1

type Ghost = {
	model: Model,
	animator: Animator?,
	-- faixa do lançador → mesma animação tocando no clone
	tracks: { [AnimationTrack]: AnimationTrack },
	-- Enquanto `os.clock()` < isto, o clone fica parado onde um golpe o pôs (Passo Relâmpago).
	pinnedUntil: number?,
}

type Active = {
	ghosts: { [number]: Ghost },
	connection: RBXScriptConnection,
}

-- casterId → clones visíveis
local active: { [number]: Active } = {}

-- Tempos em quadros. A palma da animação bate no quadro 3.
local RING = VfxRules.keys({ { 0, 2, 1, 0.5 }, { 2, 2, 1 }, { 6, 2, 0.6 }, { 9, 0 } })
local ARC = VfxRules.keys({ { 0, 1, 1, 0.7 }, { 2, 2, 1 }, { 4, 3, 1 }, { 7, 3, 0.5 }, { 9, 0 } })
local WISP = VfxRules.keys({ { 1, 2, 1, 0.3 }, { 4, 3, 1 }, { 9, 3, 0.5 }, { 12, 0 } })
local CLAP_FRAME = 3
local EFFECT_TIME = 0.8 -- segundos, com a fumaça
local FEET = 3 -- do centro do personagem ao chão (studs)

local function tint(): Color3
	return ElementPalette.main(Techniques.PhantomEcho.damageType)
end

local function maxPuffs(): number
	local folder = VfxTemplates.get("PhantomEcho")
	return if folder then Attributes.read(folder, PhantomEcho.SPEC).MaxPuffs else 1
end

function PhantomEcho.preload()
	for name in PhantomEcho.TEMPLATES do
		local template = VfxTemplates.painted("PhantomEcho", name)
		if template then
			PaintedEffect.preload(template)
		end
	end
end

-- Fumaça que cobre um clone aparecendo ou sumindo em `position` (centro do corpo).
local function puff(position: Vector3)
	local template = VfxTemplates.painted("PhantomEcho", "Puff")
	if not template then
		return
	end
	local floor = CFrame.new(position - Vector3.new(0, FEET - 0.1, 0))
	local effect = PaintedEffect.play(
		template,
		tint(),
		EFFECT_TIME,
		maxPuffs(),
		function(playing: PaintedEffect.Effect, elapsed: number)
			local t = elapsed * VfxRules.FPS
			local open = VfxRules.easeOut(t, 7, 3)
			local ring = 0.8 + 2 * open
			PaintedEffect.stroke(playing, "Ring", VfxRules.strokeAt(RING, t), floor, Vector3.new(ring, 1, ring))
			-- Redemoinho em volta do corpo, subindo.
			local swirl = 0.28 + 0.16 * open
			PaintedEffect.stroke(
				playing,
				"Swirl",
				VfxRules.strokeAt(ARC, t - 1),
				floor * CFrame.new(0, 0.4 + 1.6 * open, 0) * CFrame.Angles(0, -3 * open, 0),
				Vector3.new(swirl, 0.5, swirl)
			)
			local camera = workspace.CurrentCamera
			local toCamera = if camera then -camera.CFrame.LookVector else Vector3.zAxis
			for index = 1, 3 do
				local angle = index * 2.1
				local side = Vector3.new(math.cos(angle), 0, math.sin(angle)) * (0.9 + 0.5 * open)
				local start = floor.Position + side + Vector3.new(0, 0.5 + 2.4 * open, 0)
				PaintedEffect.stroke(
					playing,
					"Wisp" .. index,
					VfxRules.strokeAt(WISP, t - index * 0.7),
					VfxRules.stripFacing(start, Vector3.yAxis + side * 0.15, toCamera),
					Vector3.new(1, 0.6, 3.2)
				)
			end
		end
	)
	PaintedEffect.anchor(effect, "AtClone", CFrame.new(position))
	PaintedEffect.emit(effect, 1)
end

-- Onda da palma de quem invoca.
function PhantomEcho.cast(payload: Remotes.TechniqueCastPayload)
	local template = VfxTemplates.painted("PhantomEcho", "Clap")
	if not template then
		return
	end
	local facing = CFrame.lookAlong(payload.origin, payload.direction)
	local floor = facing * CFrame.new(0, 0.1 - FEET, 0)
	local hands = facing * CFrame.new(0, 0.6, -1.9)
	local effect = PaintedEffect.play(
		template,
		tint(),
		EFFECT_TIME,
		maxPuffs(),
		function(playing: PaintedEffect.Effect, elapsed: number)
			local t = elapsed * VfxRules.FPS - CLAP_FRAME
			local open = VfxRules.easeOut(t, 7, 3)
			local ring = 1 + 4.5 * open
			PaintedEffect.stroke(playing, "Ring", VfxRules.strokeAt(RING, t), floor, Vector3.new(ring, 1, ring))
			local wave = 0.4 + 1.7 * open
			local upright = hands * CFrame.Angles(math.pi / 2, 0, 0)
			PaintedEffect.stroke(playing, "Wave", VfxRules.strokeAt(RING, t), upright, Vector3.new(wave, 1, wave))
			for index, name in { "ArcA", "ArcB" } do
				local scale = 0.25 + 0.6 * open
				PaintedEffect.stroke(
					playing,
					name,
					VfxRules.strokeAt(ARC, t - index * 0.5),
					floor * CFrame.new(0, 0.4, 0) * CFrame.Angles(0, math.pi * (index - 0.5) - 1.4 * open, 0),
					Vector3.new(scale, 0.4, scale)
				)
			end
		end
	)
	PaintedEffect.anchor(effect, "AtHands", hands)
	PaintedEffect.emit(effect, 1)
end

local function clear(casterId: number)
	local entry = active[casterId]
	if entry then
		active[casterId] = nil
		entry.connection:Disconnect()
		for _, ghost in entry.ghosts do
			puff(ghost.model:GetPivot().Position)
			ghost.model:Destroy()
		end
	end
end

local warnedGroup = false

local function spectreGroup(): string?
	if PhysicsService:IsCollisionGroupRegistered(PhantomEcho.COLLISION_GROUP) then
		return PhantomEcho.COLLISION_GROUP
	end
	if not warnedGroup then
		warnedGroup = true
		warn(`[VFX] grupo de colisão {PhantomEcho.COLLISION_GROUP} não existe no place; clones podem colidir`)
	end
	return nil
end

local function rootOf(model: Model): BasePart?
	local root = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function findAnimator(model: Model): Animator?
	local animator = model:FindFirstChildWhichIsA("Animator", true)
	return if animator and animator:IsA("Animator") then animator else nil
end

-- Cópia do avatar sem scripts nem física, com o visual do template. Pública para o teste.
-- Bug: o Humanoid da cópia religava CanCollide do tronco/membros a cada passo da física; o
-- clone ancorado, movido todo frame, empurrava o jogador (ex.: depois do Passo Relâmpago).
-- O Humanoid fica (roupas só aparecem com ele), mas sem a máquina de estados.
-- Bug 2: mesmo assim o Humanoid R15 liga CanCollide do UpperTorso/LowerTorso ao entrar no
-- mundo. O grupo de colisão Spectre (que o Humanoid não mexe) garante que nada colida.
-- Só a raiz fica ancorada: com os membros ancorados os Motor6D não giram e o clone não
-- anima. Os membros seguem a raiz pelas juntas, sem massa e sem colisão.
function PhantomEcho.makeGhost(character: Model, ghost: Instance?, transparency: number): Model?
	local wasArchivable = character.Archivable
	character.Archivable = true
	local clone = character:Clone()
	character.Archivable = wasArchivable
	if not clone then
		return nil
	end
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BaseScript") or descendant:IsA("ModuleScript") then
			descendant:Destroy()
		elseif descendant:IsA("BasePart") then
			descendant.Transparency = math.max(descendant.Transparency, transparency)
		elseif descendant:IsA("Humanoid") then
			descendant.EvaluateStateMachine = false
			descendant.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		end
	end
	VfxTemplates.prepare(clone)
	local group = spectreGroup()
	if group then
		for _, descendant in clone:GetDescendants() do
			if descendant:IsA("BasePart") then
				descendant.CollisionGroup = group
			end
		end
	end
	local root = rootOf(clone)
	if root then
		for _, descendant in clone:GetDescendants() do
			if descendant:IsA("BasePart") and descendant ~= root then
				descendant.Anchored = false
				descendant.Massless = true
			end
		end
	end
	clone:SetAttribute("CombatantId", nil)
	clone.Name = "PhantomEcho"
	if ghost then
		ghost:Clone().Parent = clone
	end
	return clone
end

-- Depois de pôr o clone no mundo: peça solta (sem junta até a raiz) cairia para sempre sem
-- colisão, então volta a ser ancorada. Pública para o teste.
function PhantomEcho.anchorLoose(clone: Model)
	local root = rootOf(clone)
	for _, descendant in clone:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.AssemblyRootPart ~= root then
			descendant.Anchored = true
		end
	end
end

-- Toca no clone as mesmas animações do lançador, com o mesmo peso, velocidade e tempo.
local function mirrorAnimations(source: Animator, ghost: Ghost)
	local target = ghost.animator
	if not target then
		return
	end
	local playing: { [AnimationTrack]: boolean } = {}
	for _, track in source:GetPlayingAnimationTracks() do
		playing[track] = true
		local copy = ghost.tracks[track]
		if not copy then
			local animation = track.Animation
			if not animation then
				continue
			end
			local loaded = target:LoadAnimation(animation)
			loaded.Priority = track.Priority
			loaded.Looped = track.Looped
			loaded:Play(0.1, track.WeightTarget, track.Speed)
			loaded.TimePosition = track.TimePosition
			ghost.tracks[track] = loaded
			copy = loaded
		end
		if copy.Speed ~= track.Speed then
			copy:AdjustSpeed(track.Speed)
		end
		if math.abs(copy.WeightTarget - track.WeightTarget) > 1e-3 then
			copy:AdjustWeight(track.WeightTarget)
		end
		if math.abs(copy.TimePosition - track.TimePosition) > RESYNC_TOLERANCE then
			copy.TimePosition = track.TimePosition
		end
	end
	for track, copy in ghost.tracks do
		if not playing[track] then
			copy:Stop()
			ghost.tracks[track] = nil
		end
	end
end

function PhantomEcho.echoSummoned(payload: Remotes.EchoSummonedPayload)
	clear(payload.casterId)
	local folder = VfxTemplates.get("PhantomEcho")
	local character = VfxTemplates.findCombatantModel(payload.casterId)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not folder or not character or not root or not root:IsA("BasePart") then
		return
	end
	local values = Attributes.read(folder, PhantomEcho.SPEC)
	local ghostTemplate = folder:FindFirstChild("Ghost")
	local sourceAnimator = findAnimator(character)
	local count = payload.count
	local radius = payload.formationRadius

	local function formationGoal(index: number): CFrame
		return CFrame.new(EchoRules.worldPosition(root.CFrame, index, count, radius)) * root.CFrame.Rotation
	end

	local ghosts: { [number]: Ghost } = {}
	for index = 1, count do
		local model = PhantomEcho.makeGhost(character, ghostTemplate, values.PartTransparency)
		if model then
			model:PivotTo(formationGoal(index))
			model.Parent = workspace
			PhantomEcho.anchorLoose(model)
			puff(model:GetPivot().Position)
			ghosts[index] = { model = model, animator = findAnimator(model), tracks = {}, pinnedUntil = nil }
		end
	end

	local expiresAt = EchoRules.expiresAt(os.clock(), payload.duration)
	local connection = RunService.RenderStepped:Connect(function(dt: number)
		-- Rede de segurança: some sozinho se o EchoEnded (confiável) atrasar ou o lançador sumir.
		local now = os.clock()
		if not root.Parent or not EchoRules.isActive(expiresAt + 1, now) then
			clear(payload.casterId)
			return
		end
		local alpha = 1 - math.exp(-values.FollowSharpness * dt)
		for index, ghost in ghosts do
			if sourceAnimator then
				mirrorAnimations(sourceAnimator, ghost)
			end
			local pinnedUntil = ghost.pinnedUntil
			if pinnedUntil and now < pinnedUntil then
				continue
			end
			if pinnedUntil then
				-- Fim do golpe: volta à formação num salto, como foi.
				ghost.pinnedUntil = nil
				ghost.model:PivotTo(formationGoal(index))
			else
				ghost.model:PivotTo(ghost.model:GetPivot():Lerp(formationGoal(index), alpha))
			end
		end
	end)
	active[payload.casterId] = { ghosts = ghosts, connection = connection }
end

-- Um clone golpeou (ex.: Passo Relâmpago): salta para `position` olhando `lookAt` e fica lá
-- por `hold` segundos antes de voltar à formação.
function PhantomEcho.strike(casterId: number, index: number, position: Vector3, lookAt: Vector3, hold: number)
	local entry = active[casterId]
	local ghost = entry and entry.ghosts[index]
	if not ghost then
		return
	end
	local facing = Vector3.new(lookAt.X, position.Y, lookAt.Z)
	local pivot = if (facing - position).Magnitude > 1e-3
		then CFrame.lookAt(position, facing)
		else CFrame.new(position) * ghost.model:GetPivot().Rotation
	ghost.model:PivotTo(pivot)
	ghost.pinnedUntil = os.clock() + hold
end

function PhantomEcho.echoEnded(payload: Remotes.EchoEndedPayload)
	clear(payload.casterId)
end

return PhantomEcho
