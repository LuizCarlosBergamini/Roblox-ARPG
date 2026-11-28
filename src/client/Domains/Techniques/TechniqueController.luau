--!strict
-- Lado do cliente das técnicas: decide a direção (cursor no PC, auto-mira no toque,
-- frente no gamepad, ou a direção arrastada no mobile), prevê recarga/energia só para a UI
-- (com as MESMAS TechniqueRules do servidor) e pede `UseTechnique`. O servidor decide.
-- VFX tocam a partir dos eventos do servidor (mesmo caminho para mim, outros jogadores e clones).
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Signal = require(ReplicatedStorage.Shared.Core.Signal)
local Techniques = require(ReplicatedStorage.Shared.Domains.Techniques.Data.Techniques)
local TechniqueRules = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueRules)
local TechniqueTypes = require(ReplicatedStorage.Shared.Domains.Techniques.TechniqueTypes)
local AimMath = require(script.Parent.AimMath)

local MONSTER_TAG = "Monster"

-- Módulos de VFX por técnica (client/Domains/Techniques/VFX/<id>), cada um opcionalmente com
-- cast(payload), projectileFired(payload), projectileEnded(payload).
local VFX: { [string]: any } = {}
for _, child in script.Parent.VFX:GetChildren() do
	if child:IsA("ModuleScript") then
		VFX[child.Name] = require(child) :: any
	end
end

local TechniqueController = {
	name = "TechniqueController",
	-- Disparado quando barra, energia ou recargas mudam (HUD e botões de toque escutam).
	changed = Signal.new() :: Signal.Signal<>,
	-- (slot, motivo) — o cliente recusou o uso antes de pedir ao servidor (HUD mostra o aviso).
	rejected = Signal.new() :: Signal.Signal<number, TechniqueRules.UseResult>,
	loadout = {} :: TechniqueTypes.Loadout,
	cooldowns = TechniqueRules.newCooldowns(),
	energy = 0,
	maxEnergy = 0,
}

local ctx: Lifecycle.Context
type InputController = typeof(require(script.Parent.Parent.Input.InputController))
type MovementController = typeof(require(script.Parent.Parent.Movement.MovementController))
local input: InputController
local movement: MovementController
local projectileTechnique: { [number]: string } = {}

function TechniqueController.getDef(slot: number): TechniqueTypes.TechniqueDef?
	local instance = TechniqueController.loadout[slot]
	return instance and Techniques[instance.techniqueId]
end

-- Tem energia para o slot? Slot vazio conta como "pode" (não há o que desabilitar).
function TechniqueController.canAfford(slot: number): boolean
	local def = TechniqueController.getDef(slot)
	return def == nil or TechniqueRules.canAfford(def, TechniqueController.energy)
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

-- Posições dos monstros vivos (para a auto-mira do toque).
function TechniqueController.monsterPositions(): { Vector3 }
	local positions = {}
	for _, model in CollectionService:GetTagged(MONSTER_TAG) do
		local root = model:FindFirstChild("HumanoidRootPart")
		local health = model:GetAttribute("Health")
		if root and root:IsA("BasePart") and (type(health) ~= "number" or health > 0) then
			table.insert(positions, root.Position)
		end
	end
	return positions
end

local function resolveDirection(
	root: BasePart,
	def: TechniqueTypes.TechniqueDef,
	dragged: Vector3?,
	fromTouch: boolean
): Vector3
	local look = root.CFrame.LookVector
	if dragged then
		return AimMath.aimDirection(root.Position, root.Position + dragged, look)
	end
	local mode = input.getMode()
	if fromTouch or mode == "Touch" then
		-- Toque sem arrastar: inimigo mais próximo no alcance; senão, para frente.
		local _, target = AimMath.nearestInRange(root.Position, TechniqueController.monsterPositions(), def.range)
		return AimMath.aimDirection(root.Position, target, look)
	elseif mode == "MouseKeyboard" then
		local camera = workspace.CurrentCamera
		local mouse = UserInputService:GetMouseLocation()
		local ray = camera:ViewportPointToRay(mouse.X, mouse.Y)
		local point = AimMath.groundPoint(ray.Origin, ray.Direction, root.Position.Y)
		return AimMath.aimDirection(root.Position, point, look)
	end
	return AimMath.aimDirection(root.Position, nil, look)
end

local function tryUse(slot: number, dragged: Vector3?, fromTouch: boolean)
	local root = getRoot()
	if not root then
		return
	end
	local now = os.clock()
	local result: TechniqueRules.UseResult, def = TechniqueRules.canUse(
		TechniqueController.loadout,
		TechniqueController.cooldowns,
		slot,
		TechniqueController.energy,
		now,
		movement.isRolling(),
		Techniques
	)
	if result ~= "Ok" or not def then
		-- A UI mostra o motivo (ex.: "Energy" → aviso de energia insuficiente no botão).
		TechniqueController.rejected:fire(slot, result)
		return
	end
	local direction = resolveDirection(root, def, dragged, fromTouch)
	-- Virar o próprio personagem é permitido ao cliente (ele é dono da física dele).
	root.CFrame = CFrame.lookAt(root.Position, root.Position + direction)

	-- Previsão só para a UI; TechniqueRejected desfaz.
	TechniqueRules.commitUse(TechniqueController.cooldowns, slot, now, def.cooldown)
	TechniqueController.energy = math.max(0, TechniqueController.energy - TechniqueRules.energyCost(def))
	TechniqueController.changed:fire()

	ctx.net.fireServer(Remotes.events.UseTechnique, { slot = slot, direction = direction })
end

local function callVFX(techniqueId: string, method: string, payload: any)
	local module = VFX[techniqueId]
	local fn = module and module[method]
	if fn then
		task.spawn(fn, payload)
	end
end

function TechniqueController:init(context)
	ctx = context
	local net = ctx.net

	net.onClient(Remotes.events.Loadout, function(payload: Remotes.LoadoutPayload)
		local loadout: TechniqueTypes.Loadout = {}
		for slot, entry in payload.slots do
			if entry.techniqueId ~= "" then
				loadout[slot] = TechniqueTypes.newInstance(entry.techniqueId, entry.supportSlots)
			end
		end
		TechniqueController.loadout = loadout
		TechniqueController.energy = payload.energy
		TechniqueController.maxEnergy = payload.maxEnergy
		TechniqueController.changed:fire()
	end)

	net.onClient(Remotes.events.Resources, function(payload: Remotes.ResourcesPayload)
		TechniqueController.energy = payload.energy
		TechniqueController.maxEnergy = payload.maxEnergy
		TechniqueController.changed:fire()
	end)

	net.onClient(Remotes.events.TechniqueRejected, function(payload: Remotes.TechniqueRejectedPayload)
		TechniqueController.cooldowns[payload.slot] = nil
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
end

function TechniqueController:start()
	input = ctx.get("InputController")
	movement = ctx.get("MovementController")
	input.action:connect(function(action: string, value: number, direction: Vector3?, fromTouch: boolean?)
		if action == "Technique" then
			tryUse(value, direction, fromTouch == true)
		end
	end)
end

return TechniqueController
