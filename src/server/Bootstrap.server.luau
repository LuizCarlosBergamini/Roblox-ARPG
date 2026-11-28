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
	rateLimiter = RateLimiter.new(),
})

if RunService:IsStudio() then
	local tests = ServerStorage:FindFirstChild("Tests")
	local runner = tests and tests:FindFirstChild("TestRunner")
	if runner then
		require(runner :: ModuleScript).run()
	end
end

local Domains = script.Parent.Domains

Lifecycle.run({
	Domains.Movement.MovementService,
	Domains.Combat.CombatService,
	Domains.Techniques.TechniqueService,
	Domains.World.MonsterService,
	Domains.World.Spawner,
}, { net = Net })

print("[Server] pronto")
