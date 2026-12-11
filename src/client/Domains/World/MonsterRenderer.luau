--!strict
-- Desenha os monstros perto do jogador. No servidor eles são só dados; aqui cada um vira um
-- modelo local tirado de um pool por template (ReplicatedStorage.Assets.Monsters.<templateName>,
-- feito no Studio, §16), movido pela interpolação dos snapshots (MonsterInterpolation).
--
-- Contrato do template (testado em StudioAssets.spec):
--   • PrimaryPart "Root" com o pivot no centro do corpo (MonsterConfig.ROOT_HEIGHT acima do
--     chão); as outras partes presas a ela (Motor6D/Weld), soltas (o código ancora só a Root);
--   • AnimationController > Animator e a pasta Animations (Idle, Walk; Attack opcional);
--   • HealthBar (BillboardGui) > Fill;
--   • Collider: parte invisível que bloqueia só o personagem deste cliente (o servidor não a
--     conhece; a IA do servidor já desvia dos jogadores para o colisor não empurrar ninguém).
--     Desligado enquanto o jogador rola (setCollidersEnabled), em monstros morrendo e enquanto o
--     personagem está dentro dele (MonsterCollision).
-- Monstro raro ganha um clone de Assets.VFX.RareHighlight (cor no Attribute Color).
-- O pool e as faixas de animação vivem com o modelo; nada é montado em código.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Attributes = require(ReplicatedStorage.Shared.Core.Attributes)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local HitShapes = require(ReplicatedStorage.Shared.Domains.Combat.HitShapes)
local MonsterConfig = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterConfig)
local MonsterRarity = require(ReplicatedStorage.Shared.Domains.World.Data.MonsterRarity)
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)
local MonsterInterpolation = require(ReplicatedStorage.Shared.Domains.World.MonsterInterpolation)
local MonsterLocomotion = require(ReplicatedStorage.Shared.Domains.World.MonsterLocomotion)
local MonsterSnapshot = require(ReplicatedStorage.Shared.Domains.World.MonsterSnapshot)
local SnapshotClock = require(ReplicatedStorage.Shared.Domains.World.SnapshotClock)
local CharacterBody = require(script.Parent.Parent.Parent.Core.CharacterBody)
local MonsterRegistry = require(script.Parent.Parent.Parent.Core.MonsterRegistry)
local MonsterCollision = require(script.Parent.MonsterCollision)
local MonsterFade = require(script.Parent.MonsterFade)
local VfxTemplates = require(script.Parent.Parent.Parent.Core.VfxTemplates)

-- Um modelo do pool, com o que foi preparado uma vez só (faixas, transparências originais).
type Body = {
	templateName: string,
	model: Model,
	root: BasePart,
	tracks: { [string]: AnimationTrack },
	fill: GuiObject?,
	collider: BasePart?,
	colliderOffset: CFrame, -- do root até o colisor
	transparency: { [BasePart]: number },
	fades: { Tween }, -- sumiço da morte em andamento (cancelado ao voltar ao pool)
	highlight: Highlight?, -- só enquanto desenha um monstro raro
}

type Monster = {
	id: number,
	def: Monsters.MonsterDef,
	body: Body?,
	samples: { MonsterInterpolation.Sample },
	-- Animação por instante do servidor: troca no relógio dos monstros, junto com a posição.
	anims: { MonsterInterpolation.Change<MonsterSnapshot.AnimState> },
	entry: MonsterRegistry.Entry,
	anim: MonsterSnapshot.AnimState,
	track: MonsterLocomotion.Locomotion?,
	lastPosition: Vector3?,
	-- Tempo do último pacote cuja vida foi aplicada (a vida vale na chegada: o número de dano já
	-- veio). Separado da interpolação: um golpe entre dois pensares da IA muda a vida sem mudar o
	-- tempo da posição (amostra repetida).
	lastPacketTime: number,
	dying: boolean,
}

local COLLIDER = "Collider"

local MonsterRenderer = {
	name = "MonsterRenderer",
	-- Attributes na pasta ReplicatedStorage.Assets.Monsters.
	SPEC = table.freeze({
		CorpseTime = { default = 1, min = 0 },
		AnimationFade = { default = 0.2, min = 0 },
	} :: Attributes.Spec),
	TEMPLATE_PARTS = table.freeze({ "Root", "AnimationController", "Animations", "HealthBar", COLLIDER }),
	-- Attributes do Highlight Assets.VFX.RareHighlight.
	RARE_HIGHLIGHT_SPEC = table.freeze({
		Color = { default = Color3.fromRGB(255, 200, 40) },
	} :: Attributes.Spec),
}

local monsters: { [number]: Monster } = {}
local pools: { [string]: { Body } } = {}
local folder: Folder
local settings: { [string]: any } = { CorpseTime = 1, AnimationFade = 0.2 }
local warned: { [string]: boolean } = {}
local collidersEnabled = true
-- Corpo do personagem local, medido de novo a cada BODY_INTERVAL (a aparência carrega aos poucos).
local BODY_INTERVAL = 1
local playerBody: CharacterBody.Body? = nil
local playerBodyRoot: BasePart? = nil
local playerBodyAge = 0
-- Buffers reaproveitados para mover todos os modelos numa chamada só (BulkMoveTo).
local moveParts: { BasePart } = {}
local moveFrames: { CFrame } = {}

-- Relógio de reprodução único (todos os monstros chegam nos mesmos pacotes): o atraso de desenho
-- se adapta à latência e ao jitter da conexão deste cliente (SnapshotClock).
local CLOCK_CONFIG: SnapshotClock.Config = table.freeze({
	sendInterval = MonsterConfig.SNAPSHOT_INTERVAL,
	sampleAge = MonsterConfig.AI_TICK,
	minBuffer = MonsterConfig.MIN_BUFFER,
	maxBuffer = MonsterConfig.MAX_BUFFER,
	smoothing = MonsterConfig.JITTER_SMOOTHING,
	gapWindow = MonsterConfig.GAP_WINDOW,
	slew = MonsterConfig.CLOCK_SLEW,
	snap = MonsterConfig.CLOCK_SNAP,
	warmup = MonsterConfig.CLOCK_WARMUP,
})
local clock = SnapshotClock.new()
-- Diagnóstico (Attributes na pasta ClientMonsters, para medir com o Network Simulator):
-- RenderBuffer/Jitter em segundos; StarvedFrames = frames em que algum monstro andando ficou sem
-- snapshot à frente (parou e vai pular). Escrito a cada DIAGNOSTICS_INTERVAL.
local DIAGNOSTICS_INTERVAL = 0.5
local diagnosticsTimer = 0
local starvedFrames = 0

local function templatesFolder(): Instance?
	local assets = ReplicatedStorage:FindFirstChild("Assets")
	return assets and assets:FindFirstChild("Monsters")
end

local function loadTracks(model: Model): { [string]: AnimationTrack }
	local tracks: { [string]: AnimationTrack } = {}
	local controller = model:FindFirstChildOfClass("AnimationController")
	local animator = controller and controller:FindFirstChildOfClass("Animator")
	local animations = model:FindFirstChild("Animations")
	if not animator or not animations then
		return tracks
	end
	for _, name: MonsterLocomotion.Locomotion in { "Idle", "Walk", "Attack" } :: { MonsterLocomotion.Locomotion } do
		local animation = animations:FindFirstChild(name)
		if animation and animation:IsA("Animation") then
			local track = animator:LoadAnimation(animation)
			track.Looped = name ~= "Attack"
			tracks[name] = track
		end
	end
	return tracks
end

-- Prepara um clone novo uma vez: só a Root ancorada (o resto vai junto pelas juntas), nada
-- consultável (raycasts de mira/câmera atravessam) e só o Collider colide.
local function createBody(templateName: string): Body?
	local templates = templatesFolder()
	local template = templates and templates:FindFirstChild(templateName)
	if not template or not template:IsA("Model") then
		if not warned[templateName] then
			warned[templateName] = true
			warn(`[MonsterRenderer] template ReplicatedStorage.Assets.Monsters.{templateName} não encontrado`)
		end
		return nil
	end
	local model = template:Clone()
	local root = model:FindFirstChild("Root")
	if not root or not root:IsA("BasePart") then
		warn(`[MonsterRenderer] {template:GetFullName()} precisa de uma parte Root`)
		model:Destroy()
		return nil
	end
	local transparency: { [BasePart]: number } = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = part == root
			part.CanQuery = false
			part.CanTouch = false
			part.CanCollide = part.Name == COLLIDER
			part.Massless = true
			transparency[part] = part.Transparency
		end
	end
	model.PrimaryPart = root
	local bar = model:FindFirstChild("HealthBar", true)
	local fill = bar and bar:FindFirstChild("Fill", true)
	local collider = model:FindFirstChild(COLLIDER)
	return {
		templateName = templateName,
		model = model,
		root = root,
		tracks = loadTracks(model),
		fill = if fill and fill:IsA("GuiObject") then fill else nil,
		collider = if collider and collider:IsA("BasePart") then collider else nil,
		colliderOffset = if collider and collider:IsA("BasePart")
			then root.CFrame:ToObjectSpace(collider.CFrame)
			else CFrame.identity,
		transparency = transparency,
		fades = {},
		highlight = nil,
	}
end

local function acquire(templateName: string): Body?
	local pool = pools[templateName]
	local body = pool and table.remove(pool)
	return body or createBody(templateName)
end

local function release(body: Body)
	if body.highlight then
		body.highlight:Destroy()
		body.highlight = nil
	end
	for _, track in body.tracks do
		track:Stop(0)
	end
	MonsterFade.restore(body.fades, body.transparency)
	body.model.Parent = nil
	local pool = pools[body.templateName]
	if not pool then
		pool = {}
		pools[body.templateName] = pool
	end
	table.insert(pool, body)
end

-- Contorno colorido nos raros (Highlight sem Adornee destaca o pai).
local function applyRarity(body: Body, rarity: string)
	if rarity == MonsterRarity.NORMAL then
		return
	end
	local template = VfxTemplates.get("RareHighlight")
	if not template or not template:IsA("Highlight") then
		return
	end
	local values = Attributes.read(template, MonsterRenderer.RARE_HIGHLIGHT_SPEC)
	local highlight = template:Clone()
	highlight.FillColor = values.Color
	highlight.OutlineColor = values.Color
	highlight.Parent = body.model
	body.highlight = highlight
end

local function setHealth(monster: Monster, hp: number)
	monster.entry.hp = hp
	local fill = monster.body and monster.body.fill
	if fill then
		fill.Size = UDim2.new(math.clamp(hp, 0, 1), 0, fill.Size.Y.Scale, fill.Size.Y.Offset)
	end
end

local function playTrack(monster: Monster, wanted: MonsterLocomotion.Locomotion)
	local body = monster.body
	if not body or wanted == monster.track then
		return
	end
	local fade = settings.AnimationFade
	local previous = monster.track and body.tracks[monster.track]
	if previous then
		previous:Stop(fade)
	end
	local nextTrack = body.tracks[wanted]
	if nextTrack then
		nextTrack:Play(fade)
	end
	monster.track = wanted
end

local function setSolid(monster: Monster, solid: boolean)
	local collider = monster.body and monster.body.collider
	if collider and collider.CanCollide ~= solid then
		collider.CanCollide = solid
	end
end

-- Onde está o corpo do personagem local e o tamanho dele (nil sem personagem).
local function playerBox(dt: number): (CFrame?, Vector3)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not root or not root:IsA("BasePart") then
		return nil, Vector3.zero
	end
	playerBodyAge += dt
	local body = playerBody
	if not body or playerBodyRoot ~= root or playerBodyAge >= BODY_INTERVAL then
		body = CharacterBody.measure(character, root)
		playerBody, playerBodyRoot, playerBodyAge = body, root, 0
	end
	local measured = body :: CharacterBody.Body
	return root.CFrame * CFrame.new(measured.center), measured.size
end

-- Bloqueia só com o jogador fora do rolamento, o monstro vivo (corpo não prende) e o personagem fora
-- do colisor. `frame` = onde o root do monstro vai ficar neste quadro.
local function updateCollision(monster: Monster, frame: CFrame, playerFrame: CFrame?, playerSize: Vector3)
	local body = monster.body
	local collider = body and body.collider
	if not body or not collider then
		return
	end
	local solid = collidersEnabled and not monster.dying
	if solid and playerFrame then
		local penetration =
			MonsterCollision.penetration(playerFrame, playerSize, frame * body.colliderOffset, collider.Size)
		solid = MonsterCollision.nextSolid(collider.CanCollide, penetration, MonsterConfig.COLLIDER_RELEASE)
	end
	setSolid(monster, solid)
end

local function remove(monster: Monster)
	monsters[monster.id] = nil
	MonsterRegistry.remove(monster.id)
	if monster.body then
		release(monster.body)
	end
end

local function add(info: Remotes.MonsterSpawnInfo)
	local existing = monsters[info.id]
	if existing then
		remove(existing)
	end
	local def = Monsters[info.defId]
	if not def then
		warn(`[MonsterRenderer] monstro desconhecido: {info.defId}`)
		return
	end
	local body = acquire(def.templateName)
	local entry: MonsterRegistry.Entry = {
		id = info.id,
		defId = info.defId,
		model = body and body.model,
		position = info.position,
		hp = info.hp,
		alive = true,
	}
	local monster: Monster = {
		id = info.id,
		def = def,
		body = body,
		samples = {},
		anims = {},
		entry = entry,
		anim = "Idle",
		track = nil,
		lastPosition = nil,
		lastPacketTime = -math.huge,
		dying = false,
	}
	-- Tempo do servidor que veio no cadastro (o relógio do cliente estaria atrasado pela latência
	-- e faria os próximos snapshots parecerem "velhos" e serem descartados).
	MonsterInterpolation.push(
		monster.samples,
		{ time = info.time, position = info.position, yaw = info.yaw },
		MonsterConfig.MAX_SAMPLES
	)
	local idle: MonsterSnapshot.AnimState = "Idle"
	MonsterInterpolation.pushChange(monster.anims, info.time, idle, MonsterConfig.MAX_SAMPLES)
	monsters[info.id] = monster
	MonsterRegistry.set(entry)
	if body then
		body.model:PivotTo(CFrame.new(info.position) * CFrame.Angles(0, info.yaw, 0))
		applyRarity(body, info.rarity)
		body.model.Parent = folder
	end
	setHealth(monster, info.hp)
	setSolid(monster, false) -- pode nascer em cima do jogador: o próximo quadro liga se estiver livre
	playTrack(monster, "Idle")
end

local function onSnapshot(buf: buffer)
	local packet = MonsterSnapshot.decode(buf)
	if not packet then
		return
	end
	SnapshotClock.onPacket(clock, packet.time, os.clock(), CLOCK_CONFIG)
	for _, item in packet.entries do
		local monster = monsters[item.id]
		if monster and not monster.dying then
			-- Posição e animação: pelo instante em que o servidor as calculou (repetidas: descartadas);
			-- o render aplica as duas quando o relógio dos monstros chega lá.
			local sampledAt = item.time or packet.time
			MonsterInterpolation.push(
				monster.samples,
				{ time = sampledAt, position = item.position, yaw = item.yaw },
				MonsterConfig.MAX_SAMPLES,
				MonsterConfig.HOLD_GAP
			)
			MonsterInterpolation.pushChange(monster.anims, sampledAt, item.anim, MonsterConfig.MAX_SAMPLES)
			-- Vida: de qualquer pacote mais novo, mesmo que a posição não tenha mudado.
			if packet.time > monster.lastPacketTime then
				monster.lastPacketTime = packet.time
				if item.hp ~= monster.entry.hp then
					setHealth(monster, item.hp)
				end
			end
		end
	end
end

-- Morreu: some aos poucos e volta para o pool.
local function onDied(payload: Remotes.MonsterDiedPayload)
	local monster = monsters[payload.id]
	if not monster or monster.dying then
		return
	end
	monster.dying = true
	monster.entry.alive = false
	setHealth(monster, 0)
	setSolid(monster, false)
	local body = monster.body
	if not body then
		remove(monster)
		return
	end
	if body.highlight then
		body.highlight:Destroy()
		body.highlight = nil
	end
	for _, track in body.tracks do
		track:Stop(settings.AnimationFade)
	end
	body.fades = MonsterFade.out(body.transparency, settings.CorpseTime)
	task.delay(settings.CorpseTime, function()
		if monsters[monster.id] == monster then
			remove(monster)
		end
	end)
end

local function onDespawned(payload: Remotes.MonsterDespawnedPayload)
	for _, id in payload.ids do
		local monster = monsters[id]
		-- Quem está tocando a morte termina o sumiço sozinho.
		if monster and not monster.dying then
			remove(monster)
		end
	end
end

local function writeDiagnostics(dt: number)
	diagnosticsTimer += dt
	if diagnosticsTimer < DIAGNOSTICS_INTERVAL then
		return
	end
	diagnosticsTimer = 0
	folder:SetAttribute("RenderBuffer", clock.buffer)
	folder:SetAttribute("Jitter", clock.jitter)
	folder:SetAttribute("StarvedFrames", starvedFrames)
end

local function render(dt: number)
	-- Antes do primeiro snapshot: desenha a última amostra de cada um (a do cadastro).
	local renderTime = SnapshotClock.advance(clock, os.clock(), dt, CLOCK_CONFIG) or math.huge
	MonsterRegistry.setRenderTime(if renderTime == math.huge then nil else renderTime)
	local starved = false
	table.clear(moveParts)
	table.clear(moveFrames)
	local playerFrame, playerSize = playerBox(dt)
	for _, monster in monsters do
		local animIndex = MonsterInterpolation.indexAt(monster.anims, renderTime)
		if animIndex then
			monster.anim = monster.anims[animIndex].value
		end
		local newest = monster.samples[#monster.samples]
		if newest and monster.anim == "Move" and renderTime ~= math.huge and renderTime > newest.time then
			starved = true
		end
		local position, yaw = MonsterInterpolation.sample(monster.samples, renderTime)
		if position and yaw then
			monster.entry.position = position
			local body = monster.body
			if body and not monster.dying then
				table.insert(moveParts, body.root)
				local frame = CFrame.new(position) * CFrame.Angles(0, yaw, 0)
				table.insert(moveFrames, frame)
				updateCollision(monster, frame, playerFrame, playerSize)
				local last = monster.lastPosition
				local flatSpeed = if last and dt > 0 then HitShapes.flat(position - last).Magnitude / dt else 0
				local hasAttack = if body.tracks.Attack then true else false
				local wanted: MonsterLocomotion.Locomotion = MonsterLocomotion.trackFor(monster.anim, hasAttack)
				playTrack(monster, wanted)
				local walk = body.tracks.Walk
				if wanted == "Walk" and walk then
					walk:AdjustSpeed(MonsterLocomotion.walkPlaybackSpeed(flatSpeed))
				end
			end
			monster.lastPosition = position
		end
	end
	if #moveParts > 0 then
		workspace:BulkMoveTo(moveParts, moveFrames, Enum.BulkMoveMode.FireCFrameChanged)
	end
	if starved then
		starvedFrames += 1
	end
	writeDiagnostics(dt)
end

local function readSettings()
	local templates = templatesFolder()
	if templates then
		settings = Attributes.read(templates, MonsterRenderer.SPEC)
	end
end

-- O MovementController desliga durante o rolamento (+ collisionGrace) para o jogador sair
-- de um cerco. Só afeta o personagem deste cliente: os colisores só existem aqui.
-- Desligar vale na hora; religar é por monstro, no próximo quadro em que o personagem estiver fora dele.
function MonsterRenderer.setCollidersEnabled(enabled: boolean)
	if enabled == collidersEnabled then
		return
	end
	collidersEnabled = enabled
	if not enabled then
		for _, monster in monsters do
			setSolid(monster, false)
		end
	end
end

function MonsterRenderer:init(ctx: Lifecycle.Context)
	folder = Instance.new("Folder") -- pasta de organização (exceção da §16)
	folder.Name = "ClientMonsters"
	folder.Parent = workspace
	ctx.net.onClient(Remotes.events.MonsterSpawned, function(payload: Remotes.MonsterSpawnedPayload)
		for _, info in payload.monsters do
			add(info)
		end
	end)
	ctx.net.onClient(Remotes.events.MonsterDespawned, onDespawned)
	ctx.net.onClient(Remotes.events.MonsterDied, onDied)
	ctx.net.onClient(Remotes.events.MonsterSnapshot, onSnapshot)
end

function MonsterRenderer:start()
	readSettings()
	local templates = templatesFolder()
	if templates then
		templates.AttributeChanged:Connect(readSettings)
	end
	RunService.RenderStepped:Connect(render)
end

return MonsterRenderer
