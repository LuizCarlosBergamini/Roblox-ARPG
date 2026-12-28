--!strict
-- Barra de técnicas, suportes, energia e uso de técnica (autoridade; CLAUDE.md §9.1).
-- Intenções do cliente:
--   • `UseTechnique(slot, direction, aimOffset?, renderTime?, castId?, origin?)` — instantâneas;
--   • `TechniqueChargeStart(slot)` / `TechniqueRelease(slot, ...)` — técnicas carregadas;
--   • `EquipSupport` / `UnequipSupport` — painel de suportes.
-- O que o jogador possui muda só pelo ProgressionService (desbloqueios), via getKit/setKit.
-- Aqui se valida slot, rolamento, carga, recarga e energia (TechniqueRules/EnergyRules/
-- ChargeRules/SupportRules), resolve a técnica com seus suportes (SupportResolver) e dispara
-- a estratégia do efeito. A barra vem do save e volta para ele (PlayerDataService).
-- Origem: a posição que o cliente diz ter ao apertar (`origin`), se plausível contra o personagem
-- no servidor (mesma tolerância das poses, PoseRules.castOrigin) e sem parede no meio; senão a do
-- servidor, que está atrasada (~ida e volta + interpolação). `castId` volta nos eventos visuais e
-- no TechniqueRejected: o dono já desenhou o lançamento na hora e não desenha de novo.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Types = require(ReplicatedStorage.Shared.Core.Types)
local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local PlaceConfig = require(ReplicatedStorage.Shared.Core.PlaceConfig)
local RewindConfig = require(ReplicatedStorage.Shared.Domains.Combat.Data.RewindConfig)
local RewindRules = require(ReplicatedStorage.Shared.Domains.Combat.RewindRules)
local MovementConfig = require(ReplicatedStorage.Shared.Domains.Movement.Data.MovementConfig)
local PoseRules = require(ReplicatedStorage.Shared.Domains.Movement.PoseRules)
local SaveSchema = require(ReplicatedStorage.Shared.Domains.Player.SaveSchema)
local Classes = require(ReplicatedStorage.Shared.Domains.Progression.Data.Classes)
local ProgressionRules = require(ReplicatedStorage.Shared.Domains.Progression.ProgressionRules)
local UnlockRules = require(ReplicatedStorage.Shared.Domains.Progression.UnlockRules)
local Supports = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Supports)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local ChargeRules = require(ReplicatedStorage.Shared.Domains.Techniques.ChargeRules)
local EnergyRules = require(ReplicatedStorage.Shared.Domains.Techniques.EnergyRules)
local SupportResolver = require(ReplicatedStorage.Shared.Domains.Techniques.SupportResolver)
local SupportRules = require(ReplicatedStorage.Shared.Domains.Techniques.SupportRules)
local TechniqueModifiers = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueModifiers)
local TechniqueRules = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueRules)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)

local Combat = script.Parent.Parent.Combat
local BeamSim = require(Combat.BeamSim)
local CombatQuery = require(Combat.CombatQuery)
local ProjectileSim = require(Combat.ProjectileSim)
local CombatServiceModule = require(Combat.CombatService)
local EffectTypes = require(Combat.Effects.EffectTypes)
local EchoSystem = require(script.Parent.EchoSystem)

-- Estratégias registradas por EffectKind (nada de if gigante).
local EFFECTS: { [string]: EffectTypes.Effect } = {
	Projectile = require(Combat.Effects.Projectile),
	MeleeArea = require(Combat.Effects.MeleeArea),
	Beam = require(Combat.Effects.Beam),
	FlickerStrike = require(Combat.Effects.FlickerStrike),
	Summon = require(Combat.Effects.Summon),
}

-- Altura do lançamento acima do pé do HumanoidRootPart (projétil voa na altura do peito).
local CAST_HEIGHT = 0
local RESOURCES_INTERVAL = 0.1
-- Energia parada também é reenviada a cada tanto (EnergyRules.shouldSend).
local RESOURCES_KEYFRAME = 1
local CHARGE_SOURCE = "charge"

export type CastRequest = EchoSystem.CastRequest

type ChargeState = {
	slot: number,
	startedAt: number,
	def: TechniqueTypes.TechniqueDef,
	chargeId: number?, -- id do cliente (volta no ChargeEnded)
}

type PlayerState = {
	loadout: TechniqueTypes.Loadout,
	ownedTechniques: { string },
	ownedSupports: { string },
	baseStats: { [string]: number },
	cooldowns: TechniqueRules.Cooldowns,
	energy: number,
	maxEnergy: number,
	energyRegen: number,
	lastSentEnergy: number?,
	lastSentAt: number,
	lastCastId: number?, -- último lançamento do cliente já processado (aceito ou recusado)
	charging: ChargeState?,
}

local TechniqueService = {
	name = "TechniqueService",
}

local net: NetModule.Net
local getModule: (name: string) -> any
type CombatService = typeof(require(script.Parent.Parent.Combat.CombatService))
type MovementService = typeof(require(script.Parent.Parent.Movement.MovementService))
type PlayerDataService = typeof(require(script.Parent.Parent.Player.PlayerDataService))
local combat: CombatService
local movement: MovementService
local playerData: PlayerDataService
local states: { [Player]: PlayerState } = {}

local function sendLoadout(player: Player, state: PlayerState)
	local slots = {}
	for slot = 1, TechniqueTypes.BAR_SIZE do
		local instance = state.loadout[slot]
		slots[slot] = if instance
			then { techniqueId = instance.techniqueId, supports = table.clone(instance.supportSlots) }
			else { techniqueId = "", supports = {} }
	end
	net.fireClient(player, Remotes.events.Loadout, {
		slots = slots,
		ownedTechniques = table.clone(state.ownedTechniques),
		ownedSupports = table.clone(state.ownedSupports),
		energy = state.energy,
		maxEnergy = state.maxEnergy,
		lastCastId = state.lastCastId,
	})
end

local function sendResources(player: Player, state: PlayerState)
	state.lastSentEnergy = state.energy
	state.lastSentAt = os.clock()
	net.fireClient(
		player,
		Remotes.events.Resources,
		{ energy = state.energy, maxEnergy = state.maxEnergy, lastCastId = state.lastCastId }
	)
end

-- Energia máxima e regeneração pelo stack do jogador (base da classe + nível + itens...).
-- `source`: a fonte que mudou (subir de nível enche o ganho de energia; equipamento mantém a fração).
local function refreshStats(player: Player, state: PlayerState, source: string)
	local stack = combat.playerStack(player)
	local maxEnergy = stack:evaluate({ "MaxEnergy" }, {}, state.baseStats.MaxEnergy)
	state.energy = ProgressionRules.resourceAfter(source, state.energy, state.maxEnergy, maxEnergy)
	state.maxEnergy = maxEnergy
	state.energyRegen = stack:evaluate({ "EnergyRegen" }, {}, state.baseStats.EnergyRegen)
end

local function onDataLoaded(player: Player, character: SaveSchema.CharacterData)
	if states[player] or player.Parent ~= Players then
		return
	end
	local classDef = Classes.defs[character.classId] or Classes.defs[Classes.DEFAULT_CLASS]
	local state: PlayerState = {
		loadout = SaveSchema.toLoadout(character),
		ownedTechniques = table.clone(character.techniques.owned),
		ownedSupports = table.clone(character.ownedSupports),
		baseStats = classDef.baseStats,
		cooldowns = TechniqueRules.newCooldowns(),
		energy = 0,
		maxEnergy = 0,
		energyRegen = 0,
		lastSentEnergy = nil,
		lastSentAt = 0,
		lastCastId = nil,
		charging = nil,
	}
	refreshStats(player, state, ProgressionRules.LEVEL_SOURCE)
	state.energy = state.maxEnergy
	states[player] = state
	sendLoadout(player, state)
end

-- Ponto mirado: `aimOffset` (relativo ao lançador, limitado ao alcance) ou a frente da mira.
local function aimPointFor(origin: Vector3, direction: Vector3, aimOffset: Vector3?, range: number): Vector3
	if aimOffset then
		local flat = Vector3.new(aimOffset.X, 0, aimOffset.Z)
		if flat.Magnitude > range then
			flat = if flat.Magnitude > 0 then flat.Unit * range else flat
		end
		return origin + flat
	end
	return origin + direction * range
end

-- Lança uma técnica a partir de qualquer Combatant (jogador ou clone do Eco Fantasma).
-- Resolve suportes, roda a checagem do efeito e o efeito, replica o visual e deixa os
-- clones repetirem. Não gasta energia nem recarga (isso é do uso pelo jogador).
-- Devolve (lançou?, motivo da recusa?, técnica resolvida).
function TechniqueService.cast(request: CastRequest): (boolean, string?, SupportResolver.Resolved?)
	local caster = request.caster
	local instance = request.instance
	local def = Techniques[instance.techniqueId]
	local effect = def and EFFECTS[def.effect.kind]
	if not def or not effect then
		warn(`[TechniqueService] técnica sem efeito registrado: {instance.techniqueId}`)
		return false, "UnknownTechnique", nil
	end

	local baseModifiers: { Types.Modifier } = table.clone(caster.stack.modifiers)
	for _, modifier in (request.extraModifiers or {}) :: { Types.Modifier } do
		table.insert(baseModifiers, modifier)
	end
	local resolved = SupportResolver.resolve(def, instance, Supports, baseModifiers)
	local context: EffectTypes.CastContext = {
		caster = caster,
		def = def,
		instance = instance,
		resolved = resolved,
		origin = request.origin,
		direction = request.direction,
		aimPoint = request.aimPoint,
		stack = resolved.stack,
		damageType = resolved.damageType,
		echoIndex = request.echoIndex,
		rewindTime = request.rewindTime,
		castId = request.castId,
	}
	local check = effect.check
	if check then
		local ok, reason = check(context)
		if not ok then
			return false, reason, resolved
		end
	end
	effect.cast(context)
	net.fireNear(request.origin, Remotes.events.TechniqueCast, {
		casterId = caster.id,
		techniqueId = def.id,
		origin = request.origin,
		direction = request.direction,
		areaScale = math.max(0, TechniqueRules.effectStat(resolved.stack, resolved.tags, "AreaOfEffect", 1)),
		castId = request.castId,
		damageType = resolved.damageType,
	})
	EchoSystem.afterCast(request, resolved)
	return true, nil, resolved
end

-- Leva a energia do servidor: o cliente já descontou o custo na previsão, e com a energia cheia nada
-- mais a corrigiria logo.
local function reject(
	player: Player,
	state: PlayerState,
	slot: number,
	reason: string,
	castId: number?,
	chargeId: number?
)
	net.fireClient(player, Remotes.events.TechniqueRejected, {
		slot = slot,
		reason = reason,
		castId = castId,
		chargeId = chargeId,
		energy = state.energy,
		maxEnergy = state.maxEnergy,
		lastCastId = state.lastCastId,
	})
end

-- De onde a técnica sai: a posição do cliente ao apertar, se plausível e sem parede entre ela e o
-- personagem no servidor; senão a do servidor (PoseRules.castOrigin). Diagnóstico no personagem:
-- `CastOriginSource` (Client/Server).
local function castOrigin(player: Player, caster: CombatServiceModule.Combatant, claimed: Vector3?): Vector3
	local serverPosition = caster.getPosition()
	local speed, lag = movement.positionTolerance(player)
	local blocked = false
	if claimed then
		local delta = claimed - serverPosition
		local wall = CombatQuery.wallDistance(serverPosition, delta)
		blocked = wall ~= nil and wall < delta.Magnitude
	end
	local origin, trusted = PoseRules.castOrigin(claimed, serverPosition, speed, lag, MovementConfig.Pose, blocked)
	local model = caster.model
	if model then
		model:SetAttribute("CastOriginSource", if trusted then "Client" else "Server")
	end
	return origin + Vector3.new(0, CAST_HEIGHT, 0)
end

local function flatDirection(caster: CombatServiceModule.Combatant, direction: Vector3): Vector3
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude > 0.01 then
		return flat.Unit
	end
	local look = caster.getCFrame().LookVector
	return Vector3.new(look.X, 0, look.Z).Unit
end

local function castTypeOf(instance: TechniqueTypes.TechniqueInstance, def: TechniqueTypes.TechniqueDef)
	return SupportResolver.resolve(def, instance, Supports).castType
end

local function checkUse(
	player: Player,
	state: PlayerState,
	slot: number
): (TechniqueRules.UseResult, TechniqueTypes.TechniqueDef?)
	return TechniqueRules.canUse(
		state.loadout,
		state.cooldowns,
		slot,
		state.energy,
		os.clock(),
		movement.isRolling(player),
		Techniques,
		Supports,
		RewindConfig.ARRIVAL_GRACE,
		not PlaceConfig.current().allowsTechniques
	)
end

-- Lança pelo jogador e cobra energia/recarga só se lançou de verdade.
local function performUse(
	player: Player,
	state: PlayerState,
	caster: CombatServiceModule.Combatant,
	slot: number,
	rawDirection: Vector3,
	aimOffset: Vector3?,
	extraModifiers: { Types.Modifier }?,
	renderTime: number?,
	castId: number?,
	claimedOrigin: Vector3?
)
	local instance = state.loadout[slot]
	local def = Techniques[instance.techniqueId]
	local origin = castOrigin(player, caster, claimedOrigin)
	local direction = flatDirection(caster, rawDirection)
	local serverNow = workspace:GetServerTimeNow()
	-- O cliente diz que instante do mundo estava vendo; o servidor limita o recuo (anti-cheat).
	local rewindTime = RewindRules.clampTime(renderTime, serverNow, RewindConfig.MAX_REWIND)
	local model = caster.model
	if model and renderTime then
		-- Diagnóstico: idade do instante que o cliente via (antes do limite; ~ida e volta + buffer) e
		-- quantos lançamentos passaram do recuo máximo (julgados num mundo mais novo que o visto).
		local age = serverNow - renderTime
		model:SetAttribute("RewindMs", math.floor(age * 1000 + 0.5))
		if age > RewindConfig.MAX_REWIND then
			local count = model:GetAttribute("RewindClamped")
			model:SetAttribute("RewindClamped", (if type(count) == "number" then count else 0) + 1)
		end
	end
	local ok, reason, resolved = TechniqueService.cast({
		caster = caster,
		instance = instance,
		origin = origin,
		direction = direction,
		aimPoint = aimPointFor(origin, direction, aimOffset, def.range),
		extraModifiers = extraModifiers,
		echoIndex = nil,
		rewindTime = rewindTime,
		castId = castId,
	})
	if not ok or not resolved then
		reject(player, state, slot, reason or "Blocked", castId)
		return
	end
	local _, newEnergy = EnergyRules.spend(state.energy, TechniqueRules.energyCost(def, resolved.costMultiplier))
	state.energy = newEnergy
	local cooldown = TechniqueRules.effectiveCooldown(def, resolved.stack, resolved.tags)
	TechniqueRules.commitUse(state.cooldowns, slot, os.clock(), cooldown)
	sendResources(player, state)
end

local function onUseTechnique(player: Player, payload: Remotes.UseTechniquePayload)
	local state = states[player]
	if not state then
		return
	end
	local slot = payload.slot
	local castId = payload.castId
	state.lastCastId = castId or state.lastCastId
	local caster = combat.getByPlayer(player)
	if not caster or not caster.alive then
		return
	end
	if state.charging then
		reject(player, state, slot, "Busy", castId)
		return
	end
	local result, def = checkUse(player, state, slot)
	if result ~= "Ok" or not def then
		reject(player, state, slot, result, castId)
		return
	end
	if castTypeOf(state.loadout[slot], def) == "Charge" then
		reject(player, state, slot, "WrongCastType", castId)
		return
	end
	performUse(
		player,
		state,
		caster,
		slot,
		payload.direction,
		payload.aimOffset,
		nil,
		payload.renderTime,
		castId,
		payload.origin
	)
end

-- Fim da carga (disparou, cancelou, rolou ou morreu): volta a velocidade e avisa o visual.
local function endCharge(player: Player, state: PlayerState)
	local charging = state.charging
	if not charging then
		return
	end
	state.charging = nil
	movement.setSpeedMultiplier(player, CHARGE_SOURCE, nil)
	local caster = combat.getByPlayer(player)
	if caster then
		net.fireNear(
			caster.getPosition(),
			Remotes.events.ChargeEnded,
			{ casterId = caster.id, chargeId = charging.chargeId }
		)
	end
end

local function onChargeStart(player: Player, payload: Remotes.TechniqueChargeStartPayload)
	local state = states[player]
	local caster = combat.getByPlayer(player)
	if not state or not caster or not caster.alive then
		return
	end
	local slot = payload.slot
	local chargeId = payload.chargeId
	if state.charging then
		reject(player, state, slot, "Busy", nil, chargeId)
		return
	end
	local result, def = checkUse(player, state, slot)
	if result ~= "Ok" or not def then
		reject(player, state, slot, result, nil, chargeId)
		return
	end
	local charge = def.charge
	if castTypeOf(state.loadout[slot], def) ~= "Charge" or not charge then
		reject(player, state, slot, "WrongCastType", nil, chargeId)
		return
	end
	state.charging = { slot = slot, startedAt = os.clock(), def = def, chargeId = chargeId }
	movement.setSpeedMultiplier(player, CHARGE_SOURCE, charge.moveSpeedMultiplier)
	net.fireNear(caster.getPosition(), Remotes.events.ChargeStarted, {
		casterId = caster.id,
		techniqueId = def.id,
		fullTime = charge.fullTime,
		damageType = SupportResolver.resolve(def, state.loadout[slot], Supports).damageType,
	})
end

local function onRelease(player: Player, payload: Remotes.TechniqueReleasePayload)
	local state = states[player]
	if not state then
		return
	end
	local castId = payload.castId
	state.lastCastId = castId or state.lastCastId
	local charging = state.charging
	if not charging or charging.slot ~= payload.slot then
		-- O cliente acha que está carregando (o ChargeEnded se perdeu): desfaz a previsão dele.
		reject(player, state, payload.slot, "NotCharging", castId, payload.chargeId)
		return
	end
	local slot = payload.slot
	local charge = charging.def.charge :: TechniqueTypes.ChargeParams
	endCharge(player, state)

	local caster = combat.getByPlayer(player)
	if not caster or not caster.alive then
		return
	end
	local outcome, multiplier = ChargeRules.release(charging.startedAt, os.clock(), charge, RewindConfig.ARRIVAL_GRACE)
	if outcome ~= "Fire" then
		reject(player, state, slot, outcome, castId, payload.chargeId)
		return
	end
	-- Recarga/energia de novo: o estado pode ter mudado enquanto carregava.
	local result = checkUse(player, state, slot)
	if result ~= "Ok" then
		reject(player, state, slot, result, castId, payload.chargeId)
		return
	end
	local chargeModifier = TechniqueModifiers.charge(multiplier)
	performUse(
		player,
		state,
		caster,
		slot,
		payload.direction,
		payload.aimOffset,
		{ chargeModifier },
		payload.renderTime,
		castId,
		payload.origin
	)
end

local function onEquipSupport(player: Player, payload: Remotes.EquipSupportPayload)
	local state = states[player]
	if not state then
		return
	end
	local result = SupportRules.equip(
		state.loadout,
		state.ownedSupports,
		payload.techniqueSlot,
		payload.supportSlot,
		payload.supportId,
		Techniques,
		Supports
	)
	if result == "Ok" then
		playerData.setTechniqueBar(player, state.loadout)
	else
		net.fireClient(player, Remotes.events.LoadoutRejected, { reason = result })
	end
	sendLoadout(player, state)
end

local function onUnequipSupport(player: Player, payload: Remotes.UnequipSupportPayload)
	local state = states[player]
	if not state then
		return
	end
	local result = SupportRules.unequip(state.loadout, payload.techniqueSlot, payload.supportSlot)
	if result == "Ok" then
		playerData.setTechniqueBar(player, state.loadout)
	else
		net.fireClient(player, Remotes.events.LoadoutRejected, { reason = result })
	end
	sendLoadout(player, state)
end

local function cloneLoadout(loadout: TechniqueTypes.Loadout): TechniqueTypes.Loadout
	local copy: TechniqueTypes.Loadout = {}
	for slot, instance in loadout do
		copy[slot] = {
			techniqueId = instance.techniqueId,
			level = instance.level,
			xp = instance.xp,
			supportSlots = table.clone(instance.supportSlots),
			allocatedNodes = table.clone(instance.allocatedNodes),
		}
	end
	return copy
end

-- API pública: cópia do que o jogador possui e da barra (nil antes do save carregar).
-- Quem muda (ProgressionService) altera a cópia com UnlockRules e devolve por setKit.
function TechniqueService.getKit(player: Player): UnlockRules.Kit?
	local state = states[player]
	if not state then
		return nil
	end
	return {
		ownedTechniques = table.clone(state.ownedTechniques),
		ownedSupports = table.clone(state.ownedSupports),
		loadout = cloneLoadout(state.loadout),
	}
end

-- API pública: aplica um kit novo (desbloqueio/devolução). Limpa o que for inválido, grava
-- no save, encerra a carga se a técnica carregada saiu da barra e manda o Loadout.
function TechniqueService.setKit(player: Player, kit: UnlockRules.Kit)
	local state = states[player]
	if not state then
		return
	end
	local loadout = cloneLoadout(kit.loadout)
	for slot, instance in loadout do
		if not Techniques[instance.techniqueId] or not table.find(kit.ownedTechniques, instance.techniqueId) then
			loadout[slot] = nil
		end
	end
	SupportRules.sanitize(loadout, kit.ownedSupports, Techniques, Supports)
	state.ownedTechniques = table.clone(kit.ownedTechniques)
	state.ownedSupports = table.clone(kit.ownedSupports)
	local charging = state.charging
	local chargingBefore = charging and state.loadout[charging.slot]
	state.loadout = loadout
	if charging then
		local now = loadout[charging.slot]
		if not now or not chargingBefore or now.techniqueId ~= chargingBefore.techniqueId then
			endCharge(player, state)
		end
	end
	playerData.setOwned(player, state.ownedTechniques, state.ownedSupports)
	playerData.setTechniqueBar(player, state.loadout)
	sendLoadout(player, state)
end

local regenAccumulator = 0
local function onHeartbeat(dt: number)
	regenAccumulator += dt
	for player, state in states do
		state.energy = EnergyRules.regen(state.energy, state.maxEnergy, state.energyRegen, dt)
		if state.charging then
			local caster = combat.getByPlayer(player)
			if not caster or not caster.alive then
				endCharge(player, state)
			end
		end
	end
	if regenAccumulator < RESOURCES_INTERVAL then
		return
	end
	regenAccumulator = 0
	local now = os.clock()
	for player, state in states do
		if EnergyRules.shouldSend(state.energy, state.lastSentEnergy, now - state.lastSentAt, RESOURCES_KEYFRAME) then
			sendResources(player, state)
		end
	end
end

function TechniqueService:init(ctx: Lifecycle.Context)
	net = ctx.net
	getModule = ctx.get
	ProjectileSim.init(net)
	BeamSim.init(net)
	EchoSystem.init(net, TechniqueService.cast)
	net.onServer(Remotes.events.UseTechnique, onUseTechnique)
	net.onServer(Remotes.events.TechniqueChargeStart, onChargeStart)
	net.onServer(Remotes.events.TechniqueRelease, onRelease)
	net.onServer(Remotes.events.EquipSupport, onEquipSupport)
	net.onServer(Remotes.events.UnequipSupport, onUnequipSupport)
end

function TechniqueService:start()
	combat = getModule("CombatService")
	movement = getModule("MovementService")
	playerData = getModule("PlayerDataService")

	playerData.loaded:connect(onDataLoaded)
	-- Quem carregou antes deste start (o save pode carregar sem yield no Mock).
	for _, player in Players:GetPlayers() do
		local character = playerData.getCharacter(player)
		if character then
			onDataLoaded(player, character)
		end
	end
	combat.playerStatsChanged:connect(function(player: Player, source: string)
		local state = states[player]
		if state then
			refreshStats(player, state, source)
			sendResources(player, state)
		end
	end)
	movement.dodged:connect(function(player: Player)
		local state = states[player]
		if state then
			endCharge(player, state)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	RunService.Heartbeat:Connect(onHeartbeat)
end

return TechniqueService
