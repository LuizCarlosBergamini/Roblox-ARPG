--!strict
-- Único Script do servidor. Ordem: rede → testes (só Studio) → módulos.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Lifecycle = require(ReplicatedStorage.Shared.Core.Lifecycle)
local Net = require(ReplicatedStorage.Shared.Core.Net.Net)
local Validate = require(script.Parent.Core.Validate)
local RateLimiter = require(script.Parent.Core.RateLimiter)

Net.initServer({
	validate = Validate.check,
	-- Net é compartilhado e não conhece o tipo do servidor; o formato é checado por Net.spec.
	rateLimiter = RateLimiter.new() :: any,
})

if RunService:IsStudio() then
	local tests = ServerStorage:FindFirstChild("Tests")
	if tests and tests:FindFirstChild("TestRunner") then
		require(ServerStorage.Tests.TestRunner).run()
	end
end

local Domains = script.Parent.Domains

Lifecycle.run({
	Domains.Player.PlayerDataService,
	Domains.Movement.MovementService,
	Domains.Combat.CombatService,
	Domains.Combat.AilmentService,
	Domains.Techniques.TechniqueService,
	Domains.World.MonsterService,
	Domains.Progression.ProgressionService,
	Domains.Combat.PotionService,
	Domains.Items.InventoryService,
	Domains.Forge.ForgeService,
	Domains.Loot.LootService,
	Domains.Party.PartyService,
	Domains.World.InstanceService,
	Domains.World.ChestService,
	Domains.World.AreaService,
	Domains.World.RespawnService,
	Domains.World.TravelService,
	Domains.World.MonsterStressTest,
}, { net = Net })

print("[Server] pronto")
