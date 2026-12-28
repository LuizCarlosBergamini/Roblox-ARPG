--!strict
-- Toca no MEU personagem as animações das técnicas (Data/TechniqueAnimations), no mesmo instante em que
-- o OwnCastPredictor desenha o efeito. Só o meu: o Animator do personagem é do dono, então o Roblox já
-- replica as faixas para os outros jogadores, e os clones do Eco Fantasma copiam as faixas do lançador.
-- Só visual: nada de jogo depende daqui, e clipe faltando apenas não toca (StudioAssets.spec acusa).
--
-- Duas camadas por clipe: `<Clipe>` (tronco, cabeça, braços) toca sempre; `<Clipe>_Legs` (quadril e
-- pernas) anda junto com peso 0 ou 1 conforme o personagem está parado (AnimationRules.legsLayerPlays).
local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local AnimationRules = require(ReplicatedStorage.Shared.Domains.Techniques.AnimationRules)
local TechniqueAnimations = require(ReplicatedStorage.Shared.Domains.Techniques.Data.TechniqueAnimations)

local TechniqueAnimator = {
	-- Attributes de cada Animation do Studio (segundos de transição).
	SPEC = table.freeze({
		FadeIn = { default = 0.03, min = 0, max = 1 },
		FadeOut = { default = 0.1, min = 0, max = 1 }, -- quando é interrompida
	} :: Attributes.Spec),
}

local LEGS_FADE = 0.1 -- pernas do clipe ↔ caminhada
-- Peso das pernas "desligadas": quase nada, mas a faixa segue tocando no mesmo tempo do tronco.
local LEGS_OFF = 0.001

type Clip = { body: AnimationTrack, legs: AnimationTrack?, fadeIn: number, fadeOut: number }
type Hold = { seconds: number, speed: number }
type Current = {
	clip: Clip,
	castId: number?,
	legsOn: boolean,
	nextClip: (() -> ())?, -- entra sozinho quando este estiver acabando (ChargeStart → ChargeLoop)
	speed: number, -- AnimationRules.playbackSpeed; a congelada volta para ela, não para 1
	strikes: boolean, -- tem pose de impacto: pode congelar (a carga e o Dash não)
	hold: Hold?, -- congelada pedida, esperando a pose do impacto
	heldUntil: number?, -- congelado até este os.clock()
}

-- Faixas do personagem atual ("<Técnica>.<Clipe>" → faixas); refeitas a cada personagem.
local loadedFor: Animator? = nil
local clipsLoaded: { [string]: Clip } = {}
local lastVariant: { [string]: number } = {}
local current: Current? = nil
local connection: RBXScriptConnection? = nil

local function findAnimation(techniqueId: string, name: string): Animation?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	local root = assets and assets:FindFirstChild("Animations")
	local folder = root and root:FindFirstChild(techniqueId)
	local animation = folder and folder:FindFirstChild(name)
	if animation and animation:IsA("Animation") and animation.AnimationId ~= "" then
		return animation
	end
	return nil
end

local function body(): (Humanoid?, BasePart?, Animator?)
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local animator = humanoid and humanoid:FindFirstChildOfClass("Animator")
	if humanoid and humanoid.Health > 0 and animator and root and root:IsA("BasePart") then
		return humanoid, root, animator
	end
	return nil, nil, nil
end

local function load(animator: Animator, techniqueId: string, name: string): Clip?
	if loadedFor ~= animator then
		loadedFor = animator
		table.clear(clipsLoaded)
	end
	local key = `{techniqueId}.{name}`
	local known = clipsLoaded[key]
	if known then
		return known
	end
	local animation = findAnimation(techniqueId, name)
	if not animation then
		return nil
	end
	local looped = TechniqueAnimations[techniqueId].chargeLoop == name
	local function track(source: Animation): AnimationTrack
		local loaded = animator:LoadAnimation(source)
		loaded.Priority = Enum.AnimationPriority.Action
		loaded.Looped = looped
		return loaded
	end
	local legs = findAnimation(techniqueId, name .. AnimationRules.LEGS_SUFFIX)
	local values = Attributes.read(animation, TechniqueAnimator.SPEC)
	local clip: Clip = {
		body = track(animation),
		legs = if legs then track(legs) else nil,
		fadeIn = values.FadeIn,
		fadeOut = values.FadeOut,
	}
	clipsLoaded[key] = clip
	return clip
end

local function standing(humanoid: Humanoid, root: BasePart): boolean
	local velocity = root.AssemblyLinearVelocity
	return AnimationRules.legsLayerPlays(
		Vector3.new(velocity.X, 0, velocity.Z).Magnitude,
		humanoid.MoveDirection.Magnitude,
		humanoid.FloorMaterial ~= Enum.Material.Air
	)
end

local function setSpeed(clip: Clip, speed: number)
	clip.body:AdjustSpeed(speed)
	if clip.legs then
		clip.legs:AdjustSpeed(speed)
	end
end

local function endHold(playing: Current)
	if playing.heldUntil then
		playing.heldUntil = nil
		setSpeed(playing.clip, playing.speed)
	end
end

local function updateHold(playing: Current)
	local now = os.clock()
	if playing.heldUntil then
		if now >= playing.heldUntil then
			endHold(playing)
		end
		return
	end
	local hold = playing.hold
	if not hold or not playing.strikes then
		return
	end
	local phase = AnimationRules.holdPhase(playing.clip.body.Length, playing.clip.body.TimePosition)
	if phase == "Wait" then
		return
	end
	playing.hold = nil
	if phase == "Hold" then
		playing.heldUntil = now + hold.seconds
		setSpeed(playing.clip, hold.speed)
	end
end

-- A cada quadro enquanto um clipe toca: começa/acaba a congelada e liga/desliga as pernas quando o jogador para/anda.
local function update()
	local playing = current
	local nextClip = playing and playing.nextClip
	if playing and nextClip then
		local track = playing.clip.body
		if AnimationRules.handsOver(track.Length, track.TimePosition, track.IsPlaying) then
			nextClip()
			playing = current
		end
	end
	if not playing or not playing.clip.body.IsPlaying then
		current = nil
		if connection then
			connection:Disconnect()
			connection = nil
		end
		return
	end
	updateHold(playing)
	local legs = playing.clip.legs
	local humanoid, root = body()
	if not legs or not humanoid or not root then
		return
	end
	local on = standing(humanoid, root)
	if on ~= playing.legsOn then
		playing.legsOn = on
		legs:AdjustWeight(if on then 1 else LEGS_OFF, LEGS_FADE)
	end
end

local function play(techniqueId: string, name: string, strikes: boolean, castId: number?, cooldown: number?): Clip?
	local humanoid, root, animator = body()
	if not humanoid or not root or not animator then
		return nil
	end
	local clip = load(animator, techniqueId, name)
	if not clip then
		return nil
	end
	local previous = current
	if previous then
		endHold(previous)
	end
	if previous and previous.clip ~= clip then
		-- O novo entra por cima; o antigo sai no mesmo tempo.
		previous.clip.body:Stop(clip.fadeIn)
		if previous.clip.legs then
			previous.clip.legs:Stop(clip.fadeIn)
		end
	end
	local speed = if cooldown then AnimationRules.playbackSpeed(clip.body.Length, cooldown) else 1
	local legsOn = standing(humanoid, root)
	clip.body:Play(clip.fadeIn, 1, speed)
	clip.body.TimePosition = 0 -- o mesmo clipe de novo recomeça
	if clip.legs then
		clip.legs:Play(clip.fadeIn, if legsOn then 1 else LEGS_OFF, speed)
		clip.legs.TimePosition = 0
	end
	current = {
		clip = clip,
		castId = castId,
		legsOn = legsOn,
		nextClip = nil,
		speed = speed,
		strikes = strikes,
		hold = nil,
		heldUntil = nil,
	}
	if not connection then
		connection = RunService.RenderStepped:Connect(update)
	end
	return clip
end

-- Interrompe o clipe atual (carga cancelada, lançamento recusado).
function TechniqueAnimator.stop()
	local playing = current
	current = nil
	if playing then
		endHold(playing)
		playing.clip.body:Stop(playing.clip.fadeOut)
		if playing.clip.legs then
			playing.clip.legs:Stop(playing.clip.fadeOut)
		end
	end
end

-- Meu lançamento (instantâneo, ou a carga solta). `cooldown`: recarga efetiva, com velocidade de ataque.
function TechniqueAnimator.cast(techniqueId: string, castId: number, cooldown: number)
	local clips = TechniqueAnimations[techniqueId]
	if not clips then
		return
	end
	local variant = AnimationRules.pickVariant(lastVariant[techniqueId], #clips.cast)
	lastVariant[techniqueId] = variant
	-- Com `strike`, o golpe é o clipe seguinte; este só leva até ele.
	play(techniqueId, clips.cast[variant], clips.strike == nil, castId, cooldown)
end

-- O servidor recusou o lançamento: só para se ainda é o clipe dele que está tocando.
function TechniqueAnimator.cancel(castId: number)
	if current and current.castId == castId then
		TechniqueAnimator.stop()
	end
end

function TechniqueAnimator.chargeStarted(techniqueId: string)
	local clips = TechniqueAnimations[techniqueId]
	local loop = clips and clips.chargeLoop
	if not clips or not clips.chargeStart or not loop then
		return
	end
	if play(techniqueId, clips.chargeStart, false) and current then
		current.nextClip = function()
			play(techniqueId, loop, false)
		end
	end
end

-- O servidor confirmou o golpe do meu Passo Relâmpago (o Dash estava segurando a pose).
function TechniqueAnimator.struck(techniqueId: string)
	local clips = TechniqueAnimations[techniqueId]
	if clips and clips.strike then
		-- O dano (evento não confiável) pode chegar antes desta confirmação: a congelada pedida durante
		-- o Dash passa para o golpe.
		local hold = current and current.hold
		if play(techniqueId, clips.strike, true) and current then
			current.hold = hold
		end
	end
end

-- Congela por um instante o golpe que está tocando (ImpactFeel), na pose do impacto. Só a animação: o
-- personagem continua andando. Sem golpe tocando, não faz nada; congelado, não soma outra.
function TechniqueAnimator.hold(seconds: number, speed: number)
	if current and not current.heldUntil and seconds > 0 then
		current.hold = { seconds = seconds, speed = speed }
	end
end

-- Prepara todas as faixas do personagem: o primeiro uso de cada clipe já sai inteiro.
local function warm()
	local _, _, animator = body()
	if animator then
		for id in TechniqueAnimations do
			for _, name in AnimationRules.clipNames(id) do
				load(animator, id, name)
			end
		end
	end
end

-- Baixa os clipes na entrada, fora do combate (senão o primeiro golpe sai sem animação).
function TechniqueAnimator.preload()
	local animations: { Instance } = {}
	for id in TechniqueAnimations do
		for _, name in AnimationRules.clipNames(id) do
			for _, full in { name, name .. AnimationRules.LEGS_SUFFIX } do
				local animation = findAnimation(id, full)
				if animation then
					table.insert(animations, animation)
				end
			end
		end
	end
	if #animations > 0 then
		task.spawn(function()
			ContentProvider:PreloadAsync(animations)
			warm()
		end)
	end
	Players.LocalPlayer.CharacterAdded:Connect(function(character: Model)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:WaitForChild("Animator", 10) then
			warm()
		end
	end)
end

return TechniqueAnimator
