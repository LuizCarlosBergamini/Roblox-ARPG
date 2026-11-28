--!strict
-- Barra de técnicas, energia e uso de técnica (autoridade; CLAUDE.md §9.1).
-- O cliente pede `UseTechnique(slot, direction)`; aqui se valida slot, rolamento,
-- recarga e energia (TechniqueRules/EnergyRules) e se dispara a estratégia do efeito.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Classes = require(ReplicatedStorage.Shared.Domains.Progression.Data.Classes)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local EnergyRules = require(ReplicatedStorage.Shared.Domains.Techniques.EnergyRules)
local TechniqueRules = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueRules)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)

local Combat = script.Parent.Parent.Combat
local ProjectileSim = require(Combat.ProjectileSim)
local CombatServiceModule = require(Combat.CombatService)
local EffectTypes = require(Combat.Effects.EffectTypes)

-- Estratégias registradas por EffectKind (nada de if gigante).
local EFFECTS: { [string]: EffectTypes.Effect } = {
	Projectile = require(Combat.Effects.Projectile) :: any,
	MeleeArea = require(Combat.Effects.MeleeArea) :: any,
}

-- Altura do lançamento acima do pé do HumanoidRootPart (projétil voa na altura do peito).
local CAST_HEIGHT = 0
local RESOURCES_INTERVAL = 0.1

type PlayerState = {
	loadout: TechniqueTypes.Loadout,
	cooldowns: TechniqueRules.Cooldowns,
	energy: number,
	maxEnergy: number,
	energyRegen: number,
	lastSentEnergy: number?,
}

local TechniqueService = {
	name = "TechniqueService",
}

local net: NetModule.Net
local getModule: (name: string) -> any
type CombatService = typeof(require(script.Parent.Parent.Combat.CombatService))
type MovementService = typeof(require(script.Parent.Parent.Movement.MovementService))
local combat: CombatService
local movement: MovementService
local states: { [Player]: PlayerState } = {}

local function buildLoadout(classDef: Classes.ClassDef): TechniqueTypes.Loadout
	local loadout: TechniqueTypes.Loadout = {}
	for slot, techniqueId in classDef.startingTechniques do
		if slot <= TechniqueTypes.BAR_SIZE then
			loadout[slot] = TechniqueTypes.newInstance(techniqueId, classDef.supportSlotsPerTechnique)
		end
	end
	return loadout
end

local function sendLoadout(player: Player, state: PlayerState)
	local slots = {}
	for slot = 1, TechniqueTypes.BAR_SIZE do
		local instance = state.loadout[slot]
		slots[slot] = if instance
			then { techniqueId = instance.techniqueId, supportSlots = #instance.supportSlots }
			else { techniqueId = "", supportSlots = 0 }
	end
	net.fireClient(player, Remotes.events.Loadout, {
		slots = slots,
		energy = state.energy,
		maxEnergy = state.maxEnergy,
	})
end

local function sendResources(player: Player, state: PlayerState)
	state.lastSentEnergy = state.energy
	net.fireClient(player, Remotes.events.Resources, { energy = state.energy, maxEnergy = state.maxEnergy })
end

local function onPlayerAdded(player: Player)
	local classDef = Classes.defs[Classes.DEFAULT_CLASS]
	local state: PlayerState = {
		loadout = buildLoadout(classDef),
		cooldowns = TechniqueRules.newCooldowns(),
		energy = classDef.baseStats.MaxEnergy,
		maxEnergy = classDef.baseStats.MaxEnergy,
		energyRegen = classDef.baseStats.EnergyRegen,
		lastSentEnergy = nil,
	}
	states[player] = state
	sendLoadout(player, state)
end

-- Lança uma técnica a partir de qualquer Combatant (jogador hoje; clones do Eco Fantasma depois).
function TechniqueService.cast(
	caster: CombatServiceModule.Combatant,
	instance: TechniqueTypes.TechniqueInstance,
	origin: Vector3,
	direction: Vector3
)
	local def = Techniques[instance.techniqueId]
	local effect = def and EFFECTS[def.effect.kind]
	if not def or not effect then
		warn(`[TechniqueService] técnica sem efeito registrado: {instance.techniqueId}`)
		return
	end
	effect({
		caster = caster,
		def = def,
		instance = instance,
		origin = origin,
		direction = direction,
		stack = caster.stack,
	})
	net.fireNear(origin, Remotes.events.TechniqueCast, {
		casterId = caster.id,
		techniqueId = def.id,
		origin = origin,
		direction = direction,
	})
end

local function reject(player: Player, slot: number, reason: string)
	net.fireClient(player, Remotes.events.TechniqueRejected, { slot = slot, reason = reason })
end

local function onUseTechnique(player: Player, payload: Remotes.UseTechniquePayload)
	local state = states[player]
	local caster = combat.getByPlayer(player)
	if not state or not caster or not caster.alive then
		return
	end
	local slot = payload.slot
	local now = os.clock()
	local result, def = TechniqueRules.canUse(
		state.loadout,
		state.cooldowns,
		slot,
		state.energy,
		now,
		movement.isRolling(player),
		Techniques
	)
	if result ~= "Ok" or not def then
		reject(player, slot, result)
		return
	end

	-- Direção achatada no plano; zero/ruim vira "para onde o personagem olha".
	local flat = Vector3.new(payload.direction.X, 0, payload.direction.Z)
	local direction = if flat.Magnitude > 0.01
		then flat.Unit
		else Vector3.new(caster.root.CFrame.LookVector.X, 0, caster.root.CFrame.LookVector.Z).Unit

	local _, newEnergy = EnergyRules.spend(state.energy, TechniqueRules.energyCost(def))
	state.energy = newEnergy
	TechniqueRules.commitUse(state.cooldowns, slot, now, def.cooldown)
	sendResources(player, state)

	TechniqueService.cast(caster, state.loadout[slot], caster.root.Position + Vector3.new(0, CAST_HEIGHT, 0), direction)
end

local regenAccumulator = 0
local function onHeartbeat(dt: number)
	regenAccumulator += dt
	for _, state in states do
		state.energy = EnergyRules.regen(state.energy, state.maxEnergy, state.energyRegen, dt)
	end
	if regenAccumulator < RESOURCES_INTERVAL then
		return
	end
	regenAccumulator = 0
	for player, state in states do
		if state.energy ~= state.lastSentEnergy then
			sendResources(player, state)
		end
	end
end

function TechniqueService:init(ctx: Lifecycle.Context)
	net = ctx.net
	getModule = ctx.get
	ProjectileSim.init(net)
	net.onServer(Remotes.events.UseTechnique, onUseTechnique)
end

function TechniqueService:start()
	combat = getModule("CombatService")
	movement = getModule("MovementService")
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
	RunService.Heartbeat:Connect(onHeartbeat)
end

return TechniqueService
