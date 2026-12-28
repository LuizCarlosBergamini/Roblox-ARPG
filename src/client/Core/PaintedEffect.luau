--!strict
-- Toca efeitos pintados feitos no Studio: um Model com
--   • traços: Models com peças (malha; bola lisa sem SurfaceAppearance também vale) Stage1/Stage2/Stage3 (e, opcional, Core1/Core2, o miolo branco
--     que fica um pouco à frente). O PivotOffset da malha é a origem do desenho;
--   • âncoras: BaseParts invisíveis com Attachments e ParticleEmitters (Attributes EmitCount,
--     EmitDelay em segundos e TintRole = "Main" para pegar a cor do elemento).
-- Attribute DesktopOnly = true: não aparece no celular nem com gráficos baixos.
-- Os Models são reaproveitados (pool com teto por molde), e um só RenderStepped move todos.
local ContentProvider = game:GetService("ContentProvider")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local VfxRules = require(script.Parent.VfxRules)
local VfxTemplates = require(script.Parent.VfxTemplates)

local PaintedEffect = {}

local WHITE = Color3.new(1, 1, 1)
-- Acima de 0 o motor mistura as bordas do traço suavemente; em 0 ele as recorta serrilhadas.
local SOFT_EDGE = 0.02
-- Quanto o miolo branco fica à frente do traço, na direção da câmera (studs).
local CORE_OFFSET = 0.12

type Piece = {
	part: BasePart,
	surface: SurfaceAppearance?,
	size: Vector3,
	center: Vector3,
	shown: boolean,
	color: Color3?,
}
type Stroke = { stages: { [number]: Piece }, cores: { [number]: Piece }, desktopOnly: boolean }

export type Effect = {
	model: Model,
	strokes: { [string]: Stroke },
	emitters: { ParticleEmitter },
	template: Instance,
	tint: Color3,
	reduced: boolean,
	startedAt: number,
	run: number, -- muda a cada uso: partículas agendadas por um uso antigo não saem no novo
	step: (Effect, number) -> (),
	duration: number, -- segundos
}

local live: { Effect } = {}
local idle: { [Instance]: { Effect } } = {}
local connection: RBXScriptConnection? = nil

local function hide(piece: Piece)
	if piece.shown then
		piece.shown = false
		piece.part.Transparency = 1
	end
end

local function readPieces(model: Instance, prefix: string): { [number]: Piece }
	local pieces: { [number]: Piece } = {}
	for stage = 1, 3 do
		local part = model:FindFirstChild(prefix .. stage)
		if part and part:IsA("BasePart") then
			part.Transparency = 1
			pieces[stage] = {
				part = part,
				surface = part:FindFirstChildOfClass("SurfaceAppearance"),
				size = part.Size,
				center = -part.PivotOffset.Position,
				shown = false,
				color = nil,
			}
		end
	end
	return pieces
end

local function build(template: Model): Effect
	local model = template:Clone()
	VfxTemplates.prepare(model)
	local strokes: { [string]: Stroke } = {}
	local emitters: { ParticleEmitter } = {}
	for _, child in model:GetChildren() do
		if child:IsA("Model") then
			strokes[child.Name] = {
				stages = readPieces(child, "Stage"),
				cores = readPieces(child, "Core"),
				desktopOnly = child:GetAttribute("DesktopOnly") == true,
			}
		end
	end
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("ParticleEmitter") then
			descendant.Enabled = false
			table.insert(emitters, descendant)
		end
	end
	return {
		model = model,
		strokes = strokes,
		emitters = emitters,
		template = template,
		tint = WHITE,
		reduced = false,
		startedAt = 0,
		run = 0,
		step = function() end,
		duration = 0,
	}
end

local function stop(index: number)
	local effect = table.remove(live, index) :: Effect
	effect.run += 1
	for _, stroke in effect.strokes do
		for _, pieces in { stroke.stages, stroke.cores } do
			for _, piece in pieces do
				hide(piece)
			end
		end
	end
	for _, emitter in effect.emitters do
		emitter:Clear()
	end
	effect.model.Parent = nil
	local pool = idle[effect.template] or {}
	idle[effect.template] = pool
	table.insert(pool, effect)
end

local function update()
	local now = os.clock()
	for index = #live, 1, -1 do
		local effect = live[index]
		local elapsed = now - effect.startedAt
		if elapsed >= effect.duration then
			stop(index)
		else
			effect.step(effect, elapsed)
		end
	end
	if #live == 0 and connection then
		connection:Disconnect()
		connection = nil
	end
end

local function place(piece: Piece, cframe: CFrame, scale: Vector3, transparency: number, color: Color3?)
	local part = piece.part
	part.Size = piece.size * scale
	part.CFrame = cframe * CFrame.new(piece.center * scale)
	part.Transparency = transparency
	piece.shown = true
	if color and piece.color ~= color then
		piece.color = color
		if piece.surface then
			piece.surface.Color = color
		else
			part.Color = color
		end
	end
end

-- Desenha o traço `name` como na chave `key`. `cframe` é a origem do desenho no mundo.
function PaintedEffect.stroke(effect: Effect, name: string, key: VfxRules.Key, cframe: CFrame, scale: Vector3)
	local stroke = effect.strokes[name]
	if not stroke then
		return
	end
	local visible = key.stage > 0 and key.alpha > 0 and not (effect.reduced and stroke.desktopOnly)
	local stage = if visible then VfxRules.nearestStage(stroke.stages, key.stage) else nil
	for number, piece in stroke.stages do
		if number ~= stage then
			hide(piece)
		end
	end
	for number, piece in stroke.cores do
		if number ~= stage then
			hide(piece)
		end
	end
	if not stage then
		return
	end
	local transparency = math.max(SOFT_EDGE, 1 - key.alpha)
	place(stroke.stages[stage], cframe, scale, transparency, effect.tint:Lerp(WHITE, key.white))
	local core = stroke.cores[stage]
	if core then
		local camera = workspace.CurrentCamera
		local toCamera = if camera then -camera.CFrame.LookVector * CORE_OFFSET else Vector3.zero
		place(core, cframe + toCamera, scale, transparency, nil)
	end
end

-- Põe uma âncora de partículas no mundo (antes de `emit`).
function PaintedEffect.anchor(effect: Effect, name: string, cframe: CFrame)
	local part = effect.model:FindFirstChild(name)
	if part and part:IsA("BasePart") then
		part.CFrame = cframe
	end
end

-- Solta as partículas do efeito, cada emissor com a quantidade e o atraso feitos no Studio.
-- `timeScale` 2 = duas vezes mais lento (o motor não acelera partículas: abaixo de 1 só o atraso muda).
-- `anchorName`: só os emissores dessa âncora (efeito que dura solta partículas aos poucos).
function PaintedEffect.emit(effect: Effect, timeScale: number, anchorName: string?)
	local run = effect.run
	for _, emitter in effect.emitters do
		if effect.reduced and emitter:GetAttribute("DesktopOnly") == true then
			continue
		end
		local anchor = if anchorName then effect.model:FindFirstChild(anchorName) else nil
		if anchorName and not (anchor and emitter:IsDescendantOf(anchor)) then
			continue
		end
		if emitter:GetAttribute("TintRole") == "Main" then
			emitter.Color = ColorSequence.new(effect.tint)
		end
		emitter.TimeScale = math.min(1, 1 / timeScale)
		local count = emitter:GetAttribute("EmitCount")
		local delay = emitter:GetAttribute("EmitDelay")
		local amount = if type(count) == "number" then count else 1
		task.delay(if type(delay) == "number" then delay * timeScale else 0, function()
			if effect.run == run then
				emitter:Emit(amount)
			end
		end)
	end
end

-- Baixa malhas e imagens antes do primeiro uso (senão o primeiro golpe sai como chapa lisa)
-- e deixa um efeito pronto no pool. Espera o download: chame em task.spawn.
function PaintedEffect.preload(template: Model)
	local effect = build(template)
	local pool = idle[template] or {}
	idle[template] = pool
	table.insert(pool, effect)
	ContentProvider:PreloadAsync({ effect.model })
end

-- Encerra antes da hora o uso `run` do efeito (projétil que acertou, carga solta). Se o modelo já
-- voltou ao pool e está noutro uso, não faz nada.
function PaintedEffect.finish(effect: Effect, run: number)
	if effect.run == run then
		effect.duration = 0
	end
end

local function isReduced(): boolean
	local ok, saved = pcall(function()
		return UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value
	end)
	local isTouch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	return VfxRules.detail(isTouch, if ok then saved else 0) == "Reduced"
end

-- Começa um efeito do molde. `step` é chamado a cada quadro com os segundos desde o começo.
-- Com `cap` efeitos deste molde já na tela, o mais antigo é cortado.
function PaintedEffect.play(
	template: Model,
	tint: Color3,
	duration: number,
	cap: number,
	step: (Effect, number) -> ()
): Effect
	local indices: { number } = {}
	local started: { number } = {}
	for index, effect in live do
		if effect.template == template then
			table.insert(indices, index)
			table.insert(started, effect.startedAt)
		end
	end
	local oldest = VfxRules.recycleIndex(started, cap)
	if oldest then
		stop(indices[oldest])
	end
	local pool = idle[template]
	local effect = if pool and #pool > 0 then table.remove(pool) :: Effect else build(template)
	effect.run += 1
	effect.tint = tint
	effect.reduced = isReduced()
	effect.startedAt = os.clock()
	effect.duration = duration
	effect.step = step
	effect.model.Parent = workspace
	table.insert(live, effect)
	step(effect, 0)
	if not connection then
		connection = RunService.RenderStepped:Connect(update)
	end
	return effect
end

return PaintedEffect
