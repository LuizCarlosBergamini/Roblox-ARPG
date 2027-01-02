--!strict
-- Baús do mapa gerado (ChestRules). O InstanceService põe os modelos, o AreaService diz quando o
-- pacote de cada um morreu e o LootService rola o conteúdo (fonte "Chest", só para quem abriu).
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local NetModule = require(ReplicatedStorage.Shared.Core.Net.Net)
local Remotes = require(ReplicatedStorage.Shared.Core.Net.Remotes)
local Tagged = require(ReplicatedStorage.Shared.Core.Tagged)
local ChestRules = require(ReplicatedStorage.Shared.Domains.World.ChestRules)
local InteractionRules = require(ReplicatedStorage.Shared.Domains.World.InteractionRules)

type CombatService = typeof(require(script.Parent.Parent.Combat.CombatService))
type LootService = typeof(require(script.Parent.Parent.Loot.LootService))

-- Require só pelo tipo (o módulo já foi carregado pelo Bootstrap).
local InstanceServiceModule = require(script.Parent.InstanceService)
type ChestSpec = InstanceServiceModule.ChestSpec
type Chest = { spec: ChestSpec, state: ChestRules.State }

local ChestService = {
	name = "ChestService",
}

local net: NetModule.Net
local getModule: (name: string) -> any
local combat: CombatService
local loot: LootService
local chests: { Chest } = {}

function ChestService.register(specs: { ChestSpec })
	for _, spec in specs do
		table.insert(chests, { spec = spec, state = ChestRules.new() })
	end
end

-- O pacote `packId` morreu inteiro.
function ChestService.unlock(packId: string)
	for _, chest in chests do
		if chest.spec.packId == packId then
			chest.state.unlocked = true
		end
	end
end

local function onPromptTriggered(prompt: ProximityPrompt, player: Player)
	local model = Tagged.ancestor(prompt, InteractionRules.TAG)
	for _, chest in chests do
		if chest.spec.model == model then
			local position = chest.spec.model:GetPivot().Position
			local combatant = combat.getByPlayer(player)
			local result = ChestRules.open(chest.state, {
				userId = player.UserId,
				alive = combatant ~= nil and combatant.alive,
				distance = if combatant then (combatant.getPosition() - position).Magnitude else math.huge,
				reach = prompt.MaxActivationDistance,
			})
			if result == "Ok" then
				loot.reward(player, "Chest", chest.spec.level, position)
			end
			if result == "Ok" or result == "Locked" or result == "AlreadyOpened" then
				net.fireClient(player, Remotes.events.ChestStatus, { status = result })
			end
			return
		end
	end
end

function ChestService:init(ctx: Lifecycle.Context)
	net = ctx.net
	getModule = ctx.get
end

function ChestService:start()
	combat = getModule("CombatService")
	loot = getModule("LootService")
	ProximityPromptService.PromptTriggered:Connect(onPromptTriggered)
end

return ChestService
