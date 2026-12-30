--!strict
-- Lado do cliente das técnicas: decide a mira (cursor no PC, auto-mira no toque, frente no
-- gamepad, ou a direção arrastada no mobile), prevê recarga/energia só para a UI (com as
-- MESMAS TechniqueRules/SupportResolver do servidor) e pede ao servidor:
--   • instantâneas → `UseTechnique` ao apertar;
--   • carregadas (castType "Charge") → `TechniqueChargeStart` ao apertar e `TechniqueRelease`
--     ao soltar (ChargeRules decide se soltou cedo demais);
--   • suportes → `EquipSupport`/`UnequipSupport` (painel de suportes).
-- O servidor decide. VFX dos outros jogadores e dos clones do Eco Fantasma tocam a partir dos
-- eventos do servidor. O MEU lançamento é desenhado na hora (OwnCastPredictor), saindo do meu
-- personagem como eu o vejo: o pedido leva `castId` e `origin`, e os eventos do servidor que
-- voltam com o meu castId não são desenhados de novo. A carga (orbe) também começa e acaba na hora.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local PlaceConfig = require(ReplicatedStorage.Shared.Core.PlaceConfig)
local Signal = require(ReplicatedStorage.Shared.Core.Signal)
local Types = require(ReplicatedStorage.Shared.Core.Types)
local PlayerModifiers = require(ReplicatedStorage.Shared.Domains.Progression.PlayerModifiers)
local Supports = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Supports)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local ChargeRules = require(ReplicatedStorage.Shared.Domains.Techniques.ChargeRules)
local PredictionConfig = require(ReplicatedStorage.Shared.Domains.Techniques.Data.PredictionConfig)
local PredictionRules = require(ReplicatedStorage.Shared.Domains.Techniques.PredictionRules)
local SupportResolver = require(ReplicatedStorage.Shared.Domains.Techniques.SupportResolver)
local EffectGeometry = require(ReplicatedStorage.Shared.Domains.Techniques.EffectGeometry)
local TechniqueRules = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueRules)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)
local MonsterRegistry = require(script.Parent.Parent.Parent.Core.MonsterRegistry)
local ImpactFeel = require(script.Parent.Parent.Combat.ImpactFeel)
local AimMath = require(script.Parent.AimMath)
local OwnCastPredictor = require(script.Parent.OwnCastPredictor)
local TechniqueAnimator = require(script.Parent.TechniqueAnimator)

-- Módulos de VFX por técnica (client/Domains/Techniques/VFX/<id>). Cada um define só o que usa:
-- cast, projectileFired, projectileEnded, chargeStarted, chargeEnded, beamFired,
-- flickerStruck, echoSummoned, echoEnded (todos recebem o payload do evento).
local VFX: { [string]: any } = {}
for _, child in script.Parent.VFX:GetChildren() do
	if child:IsA("ModuleScript") then
		VFX[child.Name] = require(child) :: any
	end
end

-- chargeId: id desta carga (PredictionRules.nextChargeId); o fim/recusa de outra carga não a encerra.
export type Charging = { slot: number, startedAt: number, chargeId: number }

local TechniqueController = {
	name = "TechniqueController",
	-- Disparado quando barra, suportes, energia, carga ou recargas mudam (HUD/painel escutam).
	changed = Signal.new() :: Signal.Signal<>,
	-- (id do alvo) — o golpe que acabei de lançar acerta este monstro NA TELA (mesma geometria
	-- do servidor, contra os monstros como desenhados). O servidor confirma depois; o
	-- CombatFeedbackController pisca na hora.
	predictedHit = Signal.new() :: Signal.Signal<number>,
	-- (slot, motivo) — uso recusado (pelo cliente antes de pedir, ou pelo servidor).
	rejected = Signal.new() :: Signal.Signal<number, string>,
	-- Barra/suportes mudaram (o servidor mandou um Loadout novo). Painel de suportes escuta.
	loadoutChanged = Signal.new() :: Signal.Signal<>,
	-- (motivo) — o servidor recusou uma troca de suporte.
	loadoutRejected = Signal.new() :: Signal.Signal<string>,
	loadout = {} :: TechniqueTypes.Loadout,
	ownedTechniques = {} :: { string },
	ownedSupports = {} :: { string },
	cooldowns = TechniqueRules.newCooldowns(),
	-- slot → recarga efetiva do último uso (a HUD desenha a fração em cima dela)
	cooldownDurations = {} :: { [number]: number },
	energy = 0,
	maxEnergy = 0,
	charging = nil :: Charging?,
}

local ctx: Lifecycle.Context
type CameraController = typeof(require(script.Parent.Parent.Camera.CameraController))
type InputController = typeof(require(script.Parent.Parent.Input.InputController))
type MovementController = typeof(require(script.Parent.Parent.Movement.MovementController))
type InventoryController = typeof(require(script.Parent.Parent.Items.InventoryController))
type ProgressionController = typeof(require(script.Parent.Parent.Progression.ProgressionController))
local cameraController: CameraController
local input: InputController
local movement: MovementController
-- Resolvidos no start (a barra pode chegar antes).
local inventory: InventoryController? = nil
local progression: ProgressionController? = nil
-- Modifiers do jogador (PlayerModifiers), refeitos quando o nível ou o equipamento mudam.
local playerModifiers: { Types.Modifier }? = nil
local projectileTechnique: { [number]: string } = {}
local chargeTechnique: { [number]: string } = {}
-- Custos previstos que o servidor ainda não processou.
local energyLedger: PredictionRules.EnergyLedger = {}

local function callVFX(techniqueId: string, method: string, payload: any)
	local module = VFX[techniqueId]
	local fn = module and module[method]
	if fn then
		task.spawn(fn, payload)
	end
end

function TechniqueController.getDef(slot: number): TechniqueTypes.TechniqueDef?
	local instance = TechniqueController.loadout[slot]
	return instance and Techniques[instance.techniqueId]
end

local function getPlayerModifiers(): { Types.Modifier }
	local cached = playerModifiers
	if cached then
		return cached
	end
	if not inventory or not progression then
		return {}
	end
	local built = PlayerModifiers.build(progression.classDef, progression.level, inventory.state.equipment)
	playerModifiers = built
	return built
end

local function forgetPlayerModifiers()
	playerModifiers = nil
end

-- Técnica do slot resolvida como no servidor: modificadores do jogador (nível e equipamento) +
-- suportes encaixados.
function TechniqueController.resolve(slot: number): SupportResolver.Resolved?
	local instance = TechniqueController.loadout[slot]
	local def = instance and Techniques[instance.techniqueId]
	return if instance and def then SupportResolver.resolve(def, instance, Supports, getPlayerModifiers()) else nil
end

-- Modificadores do jogador (nível + equipamento) para os tooltips: refeitos na hora, sem depender da
-- ordem em que os painéis e este controlador escutam as mudanças de nível e de equipamento.
function TechniqueController.currentModifiers(): { Types.Modifier }
	forgetPlayerModifiers()
	return getPlayerModifiers()
end

-- Custo de energia do slot com suportes (o número do botão). Slot vazio custa 0.
function TechniqueController.energyCost(slot: number): number
	local resolved = TechniqueController.resolve(slot)
	return if resolved then TechniqueRules.energyCost(resolved.def, resolved.costMultiplier) else 0
end

function TechniqueController.castType(slot: number): TechniqueTypes.CastType?
	local resolved = TechniqueController.resolve(slot)
	return resolved and resolved.castType
end

-- Tem energia para o slot? Slot vazio conta como "pode" (não há o que desabilitar).
function TechniqueController.canAfford(slot: number): boolean
	return TechniqueController.energy >= TechniqueController.energyCost(slot)
end

-- Fração da carga atual (0..1) ou nil se não está carregando.
function TechniqueController.chargeFraction(now: number): number?
	local charging = TechniqueController.charging
	local def = charging and TechniqueController.getDef(charging.slot)
	local charge = def and def.charge
	if not charging or not charge then
		return nil
	end
	return ChargeRules.fraction(charging.startedAt, now, charge)
end

-- Pedidos do painel de suportes (o servidor valida e devolve o Loadout).
function TechniqueController.equipSupport(techniqueSlot: number, supportSlot: number, supportId: string)
	ctx.net.fireServer(Remotes.events.EquipSupport, {
		techniqueSlot = techniqueSlot,
		supportSlot = supportSlot,
		supportId = supportId,
	})
end

function TechniqueController.unequipSupport(techniqueSlot: number, supportSlot: number)
	ctx.net.fireServer(Remotes.events.UnequipSupport, { techniqueSlot = techniqueSlot, supportSlot = supportSlot })
end

local function getRoot(): (BasePart?, Humanoid?)
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and root:IsA("BasePart") and humanoid and humanoid.Health > 0 then
		return root, humanoid
	end
	return nil, nil
end

local function myCombatantId(): number?
	local character = Players.LocalPlayer.Character
	local id = character and character:GetAttribute("CombatantId")
	return if type(id) == "number" then id else nil
end

-- Posições dos monstros vivos (para a auto-mira do toque).
function TechniqueController.monsterPositions(): { Vector3 }
	return MonsterRegistry.alivePositions()
end

-- Direção da mira e, quando há, o ponto mirado (relativo ao personagem → `aimOffset`).
local function resolveAim(
	root: BasePart,
	def: TechniqueTypes.TechniqueDef,
	dragged: Vector3?,
	fromTouch: boolean
): (Vector3, Vector3?)
	local look = root.CFrame.LookVector
	local from = root.Position
	if dragged then
		local direction = AimMath.aimDirection(from, from + dragged, look)
		return direction, direction * def.range
	end
	local mode = input.getMode()
	if fromTouch or mode == "Touch" then
		-- Toque sem arrastar: inimigo mais próximo no alcance; senão, para frente.
		local _, target = AimMath.nearestInRange(from, TechniqueController.monsterPositions(), def.range)
		return AimMath.aimDirection(from, target, look), target and (target - from)
	elseif mode == "MouseKeyboard" then
		local camera = workspace.CurrentCamera
		local mouse = UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
		local point = AimMath.groundPoint(cameraController.aimOrigin(ray.Origin), ray.Direction, from.Y)
		return AimMath.aimDirection(from, point, look), point and (point - from)
	end
	return AimMath.aimDirection(from, nil, look), nil
end

local function check(slot: number): (TechniqueRules.UseResult, TechniqueTypes.TechniqueDef?)
	return TechniqueRules.canUse(
		TechniqueController.loadout,
		TechniqueController.cooldowns,
		slot,
		TechniqueController.energy,
		os.clock(),
		movement.isRolling() or TechniqueController.charging ~= nil,
		Techniques,
		Supports,
		nil,
		not PlaceConfig.current().allowsTechniques
	)
end

-- Energia que veio do servidor, descontando os lançamentos ainda a caminho dele.
local function adoptEnergy(energy: number, maxEnergy: number, lastCastId: number?)
	TechniqueController.energy = PredictionRules.reconcileEnergy(energyLedger, energy, lastCastId, os.clock())
	TechniqueController.maxEnergy = maxEnergy
end

-- Previsão só para a UI; TechniqueRejected desfaz.
local function predictUse(slot: number, castId: number)
	local resolved = TechniqueController.resolve(slot)
	if not resolved then
		return
	end
	local cooldown = TechniqueRules.effectiveCooldown(resolved.def, resolved.stack, resolved.tags)
	TechniqueRules.commitUse(TechniqueController.cooldowns, slot, os.clock(), cooldown)
	TechniqueController.cooldownDurations[slot] = cooldown
	local cost = TechniqueRules.energyCost(resolved.def, resolved.costMultiplier)
	PredictionRules.spendEnergy(energyLedger, castId, cost, os.clock(), PredictionConfig)
	TechniqueController.energy = math.max(0, TechniqueController.energy - cost)
	TechniqueController.changed:fire()
end

-- Monstros vivos como desenhados agora (posição interpolada + raio do corpo), como alvos das
-- regras puras de acerto.
local function drawnTargets(): { EffectGeometry.Target }
	local targets: { EffectGeometry.Target } = {}
	for id, entry in MonsterRegistry.all() do
		local def = Monsters[entry.defId]
		if def and entry.alive and entry.hp > 0 then
			table.insert(targets, { id = id, position = entry.position, radius = def.bodyRadius })
		end
	end
	return targets
end

-- Acerto imediato na tela: roda a MESMA geometria do servidor contra os monstros desenhados.
-- Só feedback — o dano e a decisão continuam do servidor (um erro aqui é corrigido por ele).
local function previewHits(slot: number, root: BasePart, direction: Vector3)
	local resolved = TechniqueController.resolve(slot)
	if not resolved then
		return
	end
	for _, id in EffectGeometry.previewHits(resolved.def, resolved.stack, root.Position, direction, drawnTargets()) do
		TechniqueController.predictedHit:fire(id)
	end
end

local function face(root: BasePart, direction: Vector3)
	-- Virar o próprio personagem é permitido ao cliente (ele é dono da física dele).
	root.CFrame = CFrame.lookAt(root.Position, root.Position + direction)
end

-- Desenha o meu lançamento na hora, saindo de onde meu personagem está na minha tela.
local function predictCast(slot: number, root: BasePart, direction: Vector3): (number, Vector3)
	local castId = OwnCastPredictor.begin()
	local origin = root.Position
	local resolved = TechniqueController.resolve(slot)
	if resolved then
		OwnCastPredictor.play(castId, resolved, origin, direction, myCombatantId())
		local cooldown = TechniqueRules.effectiveCooldown(resolved.def, resolved.stack, resolved.tags)
		TechniqueAnimator.cast(resolved.def.id, castId, cooldown)
	end
	return castId, origin
end

-- Orbe da carga na hora (o ChargeStarted do servidor para mim é ignorado enquanto ela vale).
local localChargeUntil = 0
local lastChargeId = 0
local function startLocalCharge(slot: number, def: TechniqueTypes.TechniqueDef)
	local myId = myCombatantId()
	local charge = def.charge
	if not myId or not charge then
		return
	end
	chargeTechnique[myId] = def.id
	localChargeUntil = os.clock() + PredictionConfig.ttl
	local resolved = TechniqueController.resolve(slot)
	local payload: Remotes.ChargeStartedPayload = {
		casterId = myId,
		techniqueId = def.id,
		fullTime = charge.fullTime,
		damageType = if resolved then resolved.damageType else def.damageType,
	}
	callVFX(def.id, "chargeStarted", payload)
	TechniqueAnimator.chargeStarted(def.id)
end

local function endLocalCharge()
	TechniqueAnimator.stop()
	local myId = myCombatantId()
	local techniqueId = myId and chargeTechnique[myId]
	if myId and techniqueId then
		local payload: Remotes.ChargeEndedPayload = { casterId = myId }
		callVFX(techniqueId, "chargeEnded", payload)
	end
end

local function tryUse(slot: number, dragged: Vector3?, fromTouch: boolean)
	local root = getRoot()
	if not root then
		return
	end
	local result, def = check(slot)
	if result ~= "Ok" or not def then
		-- A UI mostra o motivo (ex.: "Energy" → aviso de energia insuficiente no botão).
		TechniqueController.rejected:fire(slot, result)
		return
	end
	if TechniqueController.castType(slot) == "Charge" then
		lastChargeId = PredictionRules.nextChargeId(lastChargeId, PredictionConfig)
		TechniqueController.charging = { slot = slot, startedAt = os.clock(), chargeId = lastChargeId }
		TechniqueController.changed:fire()
		startLocalCharge(slot, def)
		ctx.net.fireServer(Remotes.events.TechniqueChargeStart, { slot = slot, chargeId = lastChargeId })
		return
	end
	local direction, aimOffset = resolveAim(root, def, dragged, fromTouch)
	face(root, direction)
	previewHits(slot, root, direction)
	local castId, origin = predictCast(slot, root, direction)
	predictUse(slot, castId)
	ctx.net.fireServer(Remotes.events.UseTechnique, {
		slot = slot,
		direction = direction,
		aimOffset = aimOffset,
		renderTime = MonsterRegistry.renderTime(),
		castId = castId,
		origin = origin,
	})
end

local function release(slot: number, dragged: Vector3?, fromTouch: boolean)
	local charging = TechniqueController.charging
	if not charging or charging.slot ~= slot then
		return
	end
	TechniqueController.charging = nil
	endLocalCharge()
	local root = getRoot()
	local def = TechniqueController.getDef(slot)
	local charge = def and def.charge
	if not root or not def or not charge then
		TechniqueController.changed:fire()
		ctx.net.fireServer(
			Remotes.events.TechniqueRelease,
			{ slot = slot, direction = Vector3.zero, chargeId = charging.chargeId }
		)
		return
	end
	local direction, aimOffset = resolveAim(root, def, dragged, fromTouch)
	local now = os.clock()
	local outcome = ChargeRules.release(charging.startedAt, now, charge)
	local castId: number? = nil
	if outcome == "Fire" then
		face(root, direction)
		previewHits(slot, root, direction)
		local newCastId = predictCast(slot, root, direction)
		castId = newCastId
		predictUse(slot, newCastId)
		local stage = ChargeRules.stage(ChargeRules.fraction(charging.startedAt, now, charge), charge.stages)
		ImpactFeel.released(stage, #(charge.stages or {}) + 1)
	else
		TechniqueController.changed:fire()
	end
	ctx.net.fireServer(Remotes.events.TechniqueRelease, {
		slot = slot,
		direction = direction,
		aimOffset = aimOffset,
		renderTime = MonsterRegistry.renderTime(),
		castId = castId,
		origin = root.Position,
		chargeId = charging.chargeId,
	})
end

local function onLoadout(payload: Remotes.LoadoutPayload)
	local loadout: TechniqueTypes.Loadout = {}
	for slot, entry in payload.slots do
		if entry.techniqueId ~= "" then
			local instance = TechniqueTypes.newInstance(entry.techniqueId, #entry.supports)
			instance.supportSlots = table.clone(entry.supports)
			loadout[slot] = instance
		end
	end
	TechniqueController.loadout = loadout
	TechniqueController.ownedTechniques = table.clone(payload.ownedTechniques)
	TechniqueController.ownedSupports = table.clone(payload.ownedSupports)
	adoptEnergy(payload.energy, payload.maxEnergy, payload.lastCastId)
	TechniqueController.changed:fire()
	TechniqueController.loadoutChanged:fire()
end

function TechniqueController:init(context)
	ctx = context
	local net = ctx.net
	OwnCastPredictor.init(VFX, function(targetId: number)
		TechniqueController.predictedHit:fire(targetId)
	end, drawnTargets)

	net.onClient(Remotes.events.Loadout, onLoadout)

	net.onClient(Remotes.events.LoadoutRejected, function(payload: Remotes.LoadoutRejectedPayload)
		TechniqueController.loadoutRejected:fire(payload.reason)
	end)

	net.onClient(Remotes.events.Resources, function(payload: Remotes.ResourcesPayload)
		adoptEnergy(payload.energy, payload.maxEnergy, payload.lastCastId)
		TechniqueController.changed:fire()
	end)

	net.onClient(Remotes.events.TechniqueRejected, function(payload: Remotes.TechniqueRejectedPayload)
		TechniqueController.cooldowns[payload.slot] = nil
		TechniqueController.cooldownDurations[payload.slot] = nil
		adoptEnergy(payload.energy, payload.maxEnergy, payload.lastCastId)
		-- Só a recusa DESTA carga a encerra: a de uma carga já solta chega depois de a próxima começar.
		local charging = TechniqueController.charging
		if
			charging
			and charging.slot == payload.slot
			and PredictionRules.endsCurrentCharge(charging.chargeId, payload.chargeId)
		then
			TechniqueController.charging = nil
			endLocalCharge()
		end
		if payload.castId then
			OwnCastPredictor.cancel(payload.castId)
			TechniqueAnimator.cancel(payload.castId)
		end
		TechniqueController.rejected:fire(payload.slot, payload.reason)
		TechniqueController.changed:fire()
	end)

	net.onClient(Remotes.events.TechniqueCast, function(payload: Remotes.TechniqueCastPayload)
		if OwnCastPredictor.isOwnEcho(payload.castId, payload.casterId, myCombatantId()) then
			return -- já desenhado na hora
		end
		callVFX(payload.techniqueId, "cast", payload)
	end)

	net.onClient(Remotes.events.ProjectileFired, function(payload: Remotes.ProjectileFiredPayload)
		if OwnCastPredictor.adoptProjectile(payload, myCombatantId()) then
			return -- o previsto já está voando; o fim do servidor encerra ele
		end
		projectileTechnique[payload.id] = payload.techniqueId
		callVFX(payload.techniqueId, "projectileFired", payload)
	end)

	net.onClient(Remotes.events.ProjectileEnded, function(payload: Remotes.ProjectileEndedPayload)
		if OwnCastPredictor.projectileEnded(payload) then
			return
		end
		local techniqueId = projectileTechnique[payload.id]
		projectileTechnique[payload.id] = nil
		if techniqueId then
			callVFX(techniqueId, "projectileEnded", payload)
		end
	end)

	net.onClient(Remotes.events.ChargeStarted, function(payload: Remotes.ChargeStartedPayload)
		chargeTechnique[payload.casterId] = payload.techniqueId
		if payload.casterId == myCombatantId() and os.clock() < localChargeUntil then
			return -- o orbe já começou na hora (startLocalCharge)
		end
		callVFX(payload.techniqueId, "chargeStarted", payload)
	end)

	net.onClient(Remotes.events.ChargeEnded, function(payload: Remotes.ChargeEndedPayload)
		if payload.casterId == myCombatantId() then
			-- Minha carga: o orbe já acabou na hora em que soltei. Só o fim da carga ATUAL vale (o
			-- servidor a encerrou: rolei, morri); o eco do fim de uma carga já solta chega ~uma ida e
			-- volta depois e não pode encerrar a seguinte.
			local charging = TechniqueController.charging
			if charging and PredictionRules.endsCurrentCharge(charging.chargeId, payload.chargeId) then
				TechniqueController.charging = nil
				TechniqueController.changed:fire()
				endLocalCharge()
			end
			return
		end
		local techniqueId = chargeTechnique[payload.casterId]
		chargeTechnique[payload.casterId] = nil
		if techniqueId then
			callVFX(techniqueId, "chargeEnded", payload)
		end
	end)

	net.onClient(Remotes.events.BeamFired, function(payload: Remotes.BeamFiredPayload)
		if OwnCastPredictor.isOwnEcho(payload.castId, payload.casterId, myCombatantId()) then
			return -- já desenhado na hora
		end
		callVFX(payload.techniqueId, "beamFired", payload)
	end)

	net.onClient(Remotes.events.FlickerStruck, function(payload: Remotes.FlickerStruckPayload)
		callVFX(payload.techniqueId, "flickerStruck", payload)
		if payload.casterId == myCombatantId() and not payload.echoIndex then
			TechniqueAnimator.struck(payload.techniqueId)
		end
	end)

	net.onClient(Remotes.events.EchoSummoned, function(payload: Remotes.EchoSummonedPayload)
		callVFX(payload.techniqueId, "echoSummoned", payload)
	end)

	net.onClient(Remotes.events.EchoEnded, function(payload: Remotes.EchoEndedPayload)
		callVFX(payload.techniqueId, "echoEnded", payload)
	end)
end

function TechniqueController:start()
	cameraController = ctx.get("CameraController")
	input = ctx.get("InputController")
	movement = ctx.get("MovementController")
	local inventoryController: InventoryController = ctx.get("InventoryController")
	local progressionController: ProgressionController = ctx.get("ProgressionController")
	inventory = inventoryController
	progression = progressionController
	inventoryController.changed:connect(forgetPlayerModifiers)
	progressionController.changed:connect(forgetPlayerModifiers)
	input.action:connect(function(action: string, value: number, direction: Vector3?, fromTouch: boolean?)
		if action == "Technique" then
			tryUse(value, direction, fromTouch == true)
		elseif action == "TechniqueRelease" then
			release(value, direction, fromTouch == true)
		end
	end)
	for techniqueId in VFX do
		callVFX(techniqueId, "preload", nil)
	end
	TechniqueAnimator.preload()
	-- Rolar cancela a carga: quem decide é o servidor (avisa com ChargeEnded; se esse evento
	-- se perder, soltar a tecla recebe "NotCharging" e a previsão é desfeita).
end

return TechniqueController
