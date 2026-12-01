--!strict
-- Lado do cliente das técnicas: decide a mira (cursor no PC, auto-mira no toque, frente no
-- gamepad, ou a direção arrastada no mobile), prevê recarga/energia só para a UI (com as
-- MESMAS TechniqueRules/SupportResolver do servidor) e pede ao servidor:
--   • instantâneas → `UseTechnique` ao apertar;
--   • carregadas (castType "Charge") → `TechniqueChargeStart` ao apertar e `TechniqueRelease`
--     ao soltar (ChargeRules decide se soltou cedo demais);
--   • suportes → `EquipSupport`/`UnequipSupport` (painel de suportes).
-- O servidor decide. VFX tocam a partir dos eventos do servidor (mesmo caminho para mim,
-- outros jogadores e clones do Eco Fantasma).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Signal = require(ReplicatedStorage.Shared.Core.Signal)
local Supports = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Supports)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local ChargeRules = require(ReplicatedStorage.Shared.Domains.Techniques.ChargeRules)
local SupportResolver = require(ReplicatedStorage.Shared.Domains.Techniques.SupportResolver)
local EffectGeometry = require(ReplicatedStorage.Shared.Domains.Techniques.EffectGeometry)
local TechniqueRules = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueRules)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)
local Monsters = require(ReplicatedStorage.Shared.Domains.World.Data.Monsters)
local MonsterRegistry = require(script.Parent.Parent.Parent.Core.MonsterRegistry)
local AimMath = require(script.Parent.AimMath)

-- Módulos de VFX por técnica (client/Domains/Techniques/VFX/<id>). Cada um define só o que usa:
-- cast, projectileFired, projectileEnded, chargeStarted, chargeEnded, beamFired,
-- flickerStruck, echoSummoned, echoEnded (todos recebem o payload do evento).
local VFX: { [string]: any } = {}
for _, child in script.Parent.VFX:GetChildren() do
	if child:IsA("ModuleScript") then
		VFX[child.Name] = require(child) :: any
	end
end

export type Charging = { slot: number, startedAt: number }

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
type InputController = typeof(require(script.Parent.Parent.Input.InputController))
type MovementController = typeof(require(script.Parent.Parent.Movement.MovementController))
local input: InputController
local movement: MovementController
local projectileTechnique: { [number]: string } = {}
local chargeTechnique: { [number]: string } = {}

function TechniqueController.getDef(slot: number): TechniqueTypes.TechniqueDef?
	local instance = TechniqueController.loadout[slot]
	return instance and Techniques[instance.techniqueId]
end

-- Técnica do slot resolvida com os suportes encaixados (sem os modificadores do jogador,
-- que o cliente não conhece; custo e recarga só dependem dos suportes hoje).
function TechniqueController.resolve(slot: number): SupportResolver.Resolved?
	local instance = TechniqueController.loadout[slot]
	local def = instance and Techniques[instance.techniqueId]
	return if instance and def then SupportResolver.resolve(def, instance, Supports) else nil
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
		local point = AimMath.groundPoint(ray.Origin, ray.Direction, from.Y)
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
		Supports
	)
end

-- Previsão só para a UI; TechniqueRejected desfaz.
local function predictUse(slot: number)
	local resolved = TechniqueController.resolve(slot)
	if not resolved then
		return
	end
	local cooldown = TechniqueRules.effectiveCooldown(resolved.def, resolved.stack, resolved.tags)
	TechniqueRules.commitUse(TechniqueController.cooldowns, slot, os.clock(), cooldown)
	TechniqueController.cooldownDurations[slot] = cooldown
	local cost = TechniqueRules.energyCost(resolved.def, resolved.costMultiplier)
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
		TechniqueController.charging = { slot = slot, startedAt = os.clock() }
		TechniqueController.changed:fire()
		ctx.net.fireServer(Remotes.events.TechniqueChargeStart, { slot = slot })
		return
	end
	local direction, aimOffset = resolveAim(root, def, dragged, fromTouch)
	face(root, direction)
	predictUse(slot)
	previewHits(slot, root, direction)
	ctx.net.fireServer(Remotes.events.UseTechnique, {
		slot = slot,
		direction = direction,
		aimOffset = aimOffset,
		renderTime = MonsterRegistry.renderTime(),
	})
end

local function release(slot: number, dragged: Vector3?, fromTouch: boolean)
	local charging = TechniqueController.charging
	if not charging or charging.slot ~= slot then
		return
	end
	TechniqueController.charging = nil
	local root = getRoot()
	local def = TechniqueController.getDef(slot)
	local charge = def and def.charge
	if not root or not def or not charge then
		TechniqueController.changed:fire()
		ctx.net.fireServer(Remotes.events.TechniqueRelease, { slot = slot, direction = Vector3.zero })
		return
	end
	local direction, aimOffset = resolveAim(root, def, dragged, fromTouch)
	local outcome = ChargeRules.release(charging.startedAt, os.clock(), charge)
	if outcome == "Fire" then
		face(root, direction)
		predictUse(slot)
		previewHits(slot, root, direction)
	else
		TechniqueController.changed:fire()
	end
	ctx.net.fireServer(Remotes.events.TechniqueRelease, {
		slot = slot,
		direction = direction,
		aimOffset = aimOffset,
		renderTime = MonsterRegistry.renderTime(),
	})
end

local function callVFX(techniqueId: string, method: string, payload: any)
	local module = VFX[techniqueId]
	local fn = module and module[method]
	if fn then
		task.spawn(fn, payload)
	end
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
	TechniqueController.energy = payload.energy
	TechniqueController.maxEnergy = payload.maxEnergy
	TechniqueController.changed:fire()
	TechniqueController.loadoutChanged:fire()
end

function TechniqueController:init(context)
	ctx = context
	local net = ctx.net

	net.onClient(Remotes.events.Loadout, onLoadout)

	net.onClient(Remotes.events.LoadoutRejected, function(payload: Remotes.LoadoutRejectedPayload)
		TechniqueController.loadoutRejected:fire(payload.reason)
	end)

	net.onClient(Remotes.events.Resources, function(payload: Remotes.ResourcesPayload)
		TechniqueController.energy = payload.energy
		TechniqueController.maxEnergy = payload.maxEnergy
		TechniqueController.changed:fire()
	end)

	net.onClient(Remotes.events.TechniqueRejected, function(payload: Remotes.TechniqueRejectedPayload)
		TechniqueController.cooldowns[payload.slot] = nil
		TechniqueController.cooldownDurations[payload.slot] = nil
		local charging = TechniqueController.charging
		if charging and charging.slot == payload.slot then
			TechniqueController.charging = nil
		end
		TechniqueController.rejected:fire(payload.slot, payload.reason)
		TechniqueController.changed:fire()
	end)

	net.onClient(Remotes.events.TechniqueCast, function(payload: Remotes.TechniqueCastPayload)
		callVFX(payload.techniqueId, "cast", payload)
	end)

	net.onClient(Remotes.events.ProjectileFired, function(payload: Remotes.ProjectileFiredPayload)
		projectileTechnique[payload.id] = payload.techniqueId
		callVFX(payload.techniqueId, "projectileFired", payload)
	end)

	net.onClient(Remotes.events.ProjectileEnded, function(payload: Remotes.ProjectileEndedPayload)
		local techniqueId = projectileTechnique[payload.id]
		projectileTechnique[payload.id] = nil
		if techniqueId then
			callVFX(techniqueId, "projectileEnded", payload)
		end
	end)

	net.onClient(Remotes.events.ChargeStarted, function(payload: Remotes.ChargeStartedPayload)
		chargeTechnique[payload.casterId] = payload.techniqueId
		callVFX(payload.techniqueId, "chargeStarted", payload)
	end)

	net.onClient(Remotes.events.ChargeEnded, function(payload: Remotes.ChargeEndedPayload)
		-- O servidor encerrou minha carga (rolei, morri): para de prever.
		if payload.casterId == myCombatantId() and TechniqueController.charging then
			TechniqueController.charging = nil
			TechniqueController.changed:fire()
		end
		local techniqueId = chargeTechnique[payload.casterId]
		chargeTechnique[payload.casterId] = nil
		if techniqueId then
			callVFX(techniqueId, "chargeEnded", payload)
		end
	end)

	net.onClient(Remotes.events.BeamFired, function(payload: Remotes.BeamFiredPayload)
		callVFX(payload.techniqueId, "beamFired", payload)
	end)

	net.onClient(Remotes.events.FlickerStruck, function(payload: Remotes.FlickerStruckPayload)
		callVFX(payload.techniqueId, "flickerStruck", payload)
	end)

	net.onClient(Remotes.events.EchoSummoned, function(payload: Remotes.EchoSummonedPayload)
		callVFX(payload.techniqueId, "echoSummoned", payload)
	end)

	net.onClient(Remotes.events.EchoEnded, function(payload: Remotes.EchoEndedPayload)
		callVFX(payload.techniqueId, "echoEnded", payload)
	end)
end

function TechniqueController:start()
	input = ctx.get("InputController")
	movement = ctx.get("MovementController")
	input.action:connect(function(action: string, value: number, direction: Vector3?, fromTouch: boolean?)
		if action == "Technique" then
			tryUse(value, direction, fromTouch == true)
		elseif action == "TechniqueRelease" then
			release(value, direction, fromTouch == true)
		end
	end)
	-- Rolar cancela a carga: quem decide é o servidor (avisa com ChargeEnded; se esse evento
	-- se perder, soltar a tecla recebe "NotCharging" e a previsão é desfeita).
end

return TechniqueController
